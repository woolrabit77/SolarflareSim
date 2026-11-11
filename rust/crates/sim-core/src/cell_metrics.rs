use crate::{
    cell::{CellFailure, CellTiming},
    fields::FieldContext,
    projector::Projector,
    *,
};
use std::collections::BTreeMap;
struct BranchMetrics {
    elapsed: f64,
    area: f64,
    number_flux: f64,
    energy_flux: f64,
    probe_number: f64,
    probe_momentum: f64,
    standoff: f64,
    latitudes: [LatitudeBin; 18],
    entry: EntrySummary,
}
fn divide(n: f64, d: f64) -> f64 {
    if d > 0.0 {
        n / d
    } else {
        f64::NAN
    }
}
fn reduction(off: f64, on: f64) -> f64 {
    if off > 0.0 {
        (1.0 - on / off) * 100.0
    } else {
        f64::NAN
    }
}
fn metrics(
    c: &SimulationConfig,
    b: &BranchState,
    shield: bool,
    table: Option<Projector>,
) -> Result<BranchMetrics, DataError> {
    let f = FieldContext::for_branch(c, shield, table)?;
    let m = &b.measurement;
    let elapsed = (b.time_s - m.measurement_epoch_s).max(0.0);
    let area = if c.physics.measurement_kind == MeasurementKind::PlanetExposure {
        f.exposure_length(b.time_s).unwrap_or(f64::NAN)
    } else {
        2.0 * c.physics.measurement_halfheight_r * c.physics.radius_m
    };
    let normalization = if c.physics.measurement_kind == MeasurementKind::PlanetExposure {
        m.measured_area_time
    } else {
        area * elapsed
    };
    let probe_time = 2.0 * c.physics.pressure_probe_halfheight_m * elapsed;
    let bin_area = 2.0 * c.physics.radius_m * std::f64::consts::PI / 18.0;
    let latitudes = std::array::from_fn(|i| LatitudeBin {
        latitude_deg: -85.0 + i as f64 * 10.0,
        samples: m.latitude_samples[i] as u64,
        number: m.latitude_number[i],
        energy_j: m.latitude_energy[i],
        particle_flux_m2_s: divide(m.latitude_number[i], bin_area * elapsed),
        energy_flux_w_m2: divide(m.latitude_energy[i], bin_area * elapsed),
    });
    Ok(BranchMetrics {
        elapsed,
        area,
        number_flux: divide(m.number, normalization),
        energy_flux: divide(m.energy_j, normalization),
        probe_number: divide(m.pressure_probe_number, probe_time),
        probe_momentum: divide(m.pressure_probe_momentum, probe_time),
        standoff: f
            .confinement()
            .map_or(f64::NAN, |x| x.radii_at(b.time_s)[0]),
        latitudes,
        entry: summarize_entry(m),
    })
}
/// Weighted first-shell events, classified by magnetic latitude and day/night.
pub fn summarize_entry(m: &MeasurementState) -> EntrySummary {
    let mut regions = BTreeMap::new();
    for name in [
        RegionName::PolarDay,
        RegionName::PolarNight,
        RegionName::MidDay,
        RegionName::MidNight,
        RegionName::LowDay,
        RegionName::LowNight,
    ] {
        regions.insert(
            name,
            Region {
                count: 0,
                weight: 0.0,
            },
        );
    }
    for event in &m.entry_events {
        let name = match (event.latitude_deg.abs(), event.day) {
            (lat, true) if lat >= 60.0 => RegionName::PolarDay,
            (lat, false) if lat >= 60.0 => RegionName::PolarNight,
            (lat, true) if lat >= 45.0 => RegionName::MidDay,
            (lat, false) if lat >= 45.0 => RegionName::MidNight,
            (_, true) => RegionName::LowDay,
            (_, false) => RegionName::LowNight,
        };
        let region = regions.get_mut(&name).unwrap();
        region.count += 1;
        region.weight += event.weight;
    }
    EntrySummary {
        events: m.entry_events.clone(),
        exposure_tracers: m.entry_exposure_tracers,
        exposure_weight: m.entry_exposure_weight,
        ratio: divide(m.entry_shell_weight, m.entry_exposure_weight),
        regions,
        shell_tracers: m.entry_events.len() as u64,
        shell_weight: m.entry_shell_weight,
    }
}
fn surface(m: &BranchMetrics, radius: f64) -> (f64, u64, f64) {
    let (energy, samples) = m.latitudes.iter().fold((0.0, 0), |(energy, samples), b| {
        (energy + b.energy_j, samples + b.samples)
    });
    (
        energy,
        samples,
        divide(energy, 2.0 * std::f64::consts::PI * radius * m.elapsed),
    )
}
pub(crate) fn summarize(
    state: &SimulationState,
    timing: CellTiming,
    work: u64,
    table: Option<Projector>,
    validation: TrappedAssessment,
) -> Result<CellMeasurements, CellFailure> {
    let c = &state.config;
    let off = &state.off.measurement;
    let on = &state.on.measurement;
    let a = metrics(c, &state.off, false, table.clone())?;
    let b = metrics(c, &state.on, true, table)?;
    let off_surface = surface(&a, c.physics.radius_m);
    let on_surface = surface(&b, c.physics.radius_m);
    let raw = off
        .overflow_retired
        .checked_add(on.overflow_retired)
        .ok_or_else(|| CellFailure::new("retirement count overflow"))?;
    let trapped = if validation.accepted {
        on.satellite_boundary_unmeasured_overflows
    } else {
        0
    };
    let retired = raw
        .checked_sub(trapped)
        .ok_or_else(|| CellFailure::new("trapped count exceeds raw retirements"))?;
    let row = CellMeasurements {
        execution: CellProgress::default(),
        area_time_m2_s: off.measured_area_time,
        attempts: vec![],
        backend: crate::paired::BACKEND.into(),
        domain_halfheight_r: c.physics.domain_halfheight_r,
        eta_disk_particle_pct: if c.physics.measurement_kind == MeasurementKind::PlanetDisk {
            reduction(a.number_flux, b.number_flux)
        } else {
            f64::NAN
        },
        eta_energy_pct: if c.physics.shadow_pressure_enabled {
            reduction(a.energy_flux, b.energy_flux)
        } else {
            reduction(off.energy_j, on.energy_j)
        },
        eta_particle_pct: if c.physics.shadow_pressure_enabled {
            reduction(a.number_flux, b.number_flux)
        } else {
            reduction(off.number, on.number)
        },
        eta_surface_energy_pct: reduction(off_surface.2, on_surface.2),
        final_dt_s: c.numerical.dt_s,
        measure_s: timing.measure_s,
        measurement_area_m2: a.area,
        numerical_status: String::new(),
        numerically_reliable: false,
        off_crossings: off.crossings,
        off_energy_flux_w_m2: a.energy_flux,
        off_energy_j: off.energy_j,
        off_entry: a.entry,
        off_impacts: off.impacts,
        off_number: off.number,
        off_number_sq: off.measured_number_sq,
        off_particle_flux_m2_s: a.number_flux,
        off_probe_crossings: off.pressure_probe_crossings,
        off_probe_momentum_flux_pa: a.probe_momentum,
        off_probe_number_flux_m2_s: a.probe_number,
        off_satellite_impacts: off.satellite_impacts,
        off_standoff_m: a.standoff,
        off_surface_energy_flux_w_m2: off_surface.2,
        off_surface_energy_j: off_surface.0,
        off_surface_latitudes: a.latitudes,
        off_surface_samples: off_surface.1,
        on_area_time_m2_s: on.measured_area_time,
        on_crossings: on.crossings,
        on_energy_flux_w_m2: b.energy_flux,
        on_energy_j: on.energy_j,
        on_entry: b.entry,
        on_impacts: on.impacts,
        on_number: on.number,
        on_number_sq: on.measured_number_sq,
        on_particle_flux_m2_s: b.number_flux,
        on_probe_crossings: on.pressure_probe_crossings,
        on_probe_momentum_flux_pa: b.probe_momentum,
        on_probe_number_flux_m2_s: b.probe_number,
        on_satellite_impacts: on.satellite_impacts,
        on_standoff_m: b.standoff,
        on_surface_energy_flux_w_m2: on_surface.2,
        on_surface_energy_j: on_surface.0,
        on_surface_latitudes: b.latitudes,
        on_surface_samples: on_surface.1,
        overflow_retired: retired,
        overflow_retired_raw: raw,
        particle_steps: work,
        retirement_ratio: f64::NAN,
        retry_count: 0,
        satellite_boundary_overflows: on.satellite_boundary_overflows,
        satellite_trapped: trapped,
        trapped_validation: validation,
        trapped_validation_samples: on.satellite_overflow_samples.clone(),
        warm_s: timing.warm_s,
        wall_s: None,
        profile_kernel_s: None,
        standoff_change_m: None,
        off_entry_ratio: None,
        on_entry_ratio: None,
        eta_entry_pct: None,
        eta_entry_weight_pct: None,
        off_geo_exposed: None,
        on_geo_exposed: None,
        shadow_converged: None,
        shadow_status: None,
        shadow_iterations: None,
        entry_region_reductions: None,
    };
    Ok(row)
}
