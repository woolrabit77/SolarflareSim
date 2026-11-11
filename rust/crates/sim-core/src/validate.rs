use super::*;
use crate::em::{AU, MP, QE, RSUN};
use std::{collections::HashSet, fmt};

#[derive(Debug, PartialEq)]
pub struct DataError {
    pub field: String,
    pub reason: String,
}
impl DataError {
    pub fn new(field: impl Into<String>, reason: impl Into<String>) -> Self {
        Self {
            field: field.into(),
            reason: reason.into(),
        }
    }
}
impl fmt::Display for DataError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "{}: {}", self.field, self.reason)
    }
}
impl std::error::Error for DataError {}
fn ensure(ok: bool, field: &str, reason: &str) -> Result<(), DataError> {
    if ok {
        Ok(())
    } else {
        Err(DataError::new(field, reason))
    }
}
fn range(key: &str, value: f64, low: f64, high: f64) -> Result<(), DataError> {
    ensure(
        (low..=high).contains(&value),
        key,
        "outside supported range or non-finite",
    )
}
impl SimulationConfig {
    pub fn validate(&self) -> Result<(), DataError> {
        let p = &self.physics;
        let n = &self.numerical;
        range("sat_y_m", p.sat_y_m, -1e11, 1e11)?;
        range("radius_m", p.radius_m, 1e3, 1e9)?;
        range("mass_kg", p.mass_kg, 1e15, 1e30)?;
        range("distance_au", p.distance_au, 0.1, 100.0)?;
        range("planet_b_t", p.planet_b_t, 0.0, 0.1)?;
        range("density_1au_m3", p.density_1au_m3, 1.0, 1e12)?;
        range("speed_m_s", p.speed_m_s, 1e3, 5e6)?;
        range("temperature_1au_k", p.temperature_1au_k, 1.0, 1e8)?;
        range(
            "electron_temperature_1au_k",
            p.electron_temperature_1au_k,
            1.0,
            1e7,
        )?;
        range("imf_1au_t", p.imf_1au_t, 0.0, 1e-4)?;
        range("ion_mass_kg", p.ion_mass_kg, MP * 0.1, MP * 100.0)?;
        range("ion_charge_c", p.ion_charge_c, QE * 0.1, QE * 30.0)?;
        range("sat_distance_m", p.sat_distance_m, 1e3, 1e11)?;
        range("sat_radius_m", p.sat_radius_m, 1.0, 1e9)?;
        range("sat_moment_am2", p.sat_moment_am2, 0.0, 1e30)?;
        range("sat_ampere_turns", p.sat_ampere_turns, -1e15, 1e15)?;
        range("dt_s", n.dt_s, 1e-8, 10.0)?;
        range("gyro_limit_rad", n.gyro_limit_rad, 0.01, 0.5)?;
        range("domain_upstream_r", p.domain_upstream_r, 3.0, 1000.0)?;
        range("domain_downstream_r", p.domain_downstream_r, 2.0, 1000.0)?;
        range("domain_halfheight_r", p.domain_halfheight_r, 3.0, 1000.0)?;
        range("measurement_x_r", p.measurement_x_r, -999.0, 999.0)?;
        range(
            "measurement_halfheight_r",
            p.measurement_halfheight_r,
            0.01,
            1000.0,
        )?;
        range("storm_start_s", p.storm_start_s, 0.0, 1e9)?;
        range("storm_duration_s", p.storm_duration_s, 0.01, 1e9)?;
        range("storm_speed_m_s", p.storm_speed_m_s, 1e3, 5e6)?;
        range("storm_density_factor", p.storm_density_factor, 0.01, 100.0)?;
        range("storm_b_factor", p.storm_b_factor, 0.0, 100.0)?;
        range(
            "storm_temperature_factor",
            p.storm_temperature_factor,
            0.01,
            100.0,
        )?;
        ensure(
            n.seed <= i32::MAX as u64,
            "seed",
            "outside Godot seed range",
        )?;
        ensure(
            (16..=2000).contains(&n.tracers),
            "tracers",
            "outside 16..2000",
        )?;
        ensure(
            (8..=if n.experiment_mode { 65536 } else { 8192 }).contains(&n.max_substeps),
            "max_substeps",
            "outside integration budget",
        )?;
        for (key, value) in [
            ("planet_angle_deg", p.planet_angle_deg),
            ("planet_elevation_deg", p.planet_elevation_deg),
            ("imf_angle_deg", p.imf_angle_deg),
            ("imf_elevation_deg", p.imf_elevation_deg),
            ("sat_angle_deg", p.sat_angle_deg),
            ("sat_elevation_deg", p.sat_elevation_deg),
            ("orbit_phase_deg", p.orbit_phase_deg),
            ("storm_imf_angle_deg", p.storm_imf_angle_deg),
            ("pressure_probe_x_m", p.pressure_probe_x_m),
            ("pressure_probe_halfheight_m", p.pressure_probe_halfheight_m),
        ] {
            ensure(value.is_finite(), key, "expected finite value")?;
        }
        range("wind_angle_deg", p.wind_angle_deg, -75.0, 75.0)?;
        let distance = match p.placement {
            Placement::FixedAxis => p.sat_distance_m,
            Placement::L1Region => 1.5e9,
            Placement::GEOOrbit => 42164000.0,
        };
        ensure(
            distance > p.radius_m + p.sat_radius_m,
            "placement",
            "satellite intersects planet",
        )?;
        ensure(
            p.placement == Placement::FixedAxis || p.planet == Planet::Earth,
            "placement",
            "Earth-only preset",
        )?;
        let xmin = (-p.domain_upstream_r * p.radius_m).min(-distance - 3.0 * p.radius_m);
        ensure(
            p.measurement_halfheight_r <= p.domain_halfheight_r
                && p.measurement_x_r * p.radius_m > xmin
                && p.measurement_x_r < p.domain_downstream_r,
            "measurement_x_r",
            "gate outside domain",
        )?;
        ensure(
            p.source_mode != SourceMode::SolarLaunch || p.distance_au * AU + xmin > RSUN,
            "source_mode",
            "inlet inside sun",
        )?;
        let confined = p.planet_field_enabled && p.field_model == FieldModel::Confined;
        ensure(
            p.reconnection_entry == Reconnection::Off || confined,
            "reconnection_entry",
            "requires confined planetary field",
        )?;
        ensure(
            p.measurement_kind != MeasurementKind::PlanetExposure
                || (confined && p.planet_b_t > 0.0),
            "measurement_kind",
            "exposure requires planetary field",
        )?;
        ensure(
            !p.shadow_pressure_enabled
                || (confined
                    && !p.storm_enabled
                    && p.measurement_kind == MeasurementKind::PlanetExposure),
            "shadow_pressure_enabled",
            "incompatible field, storm or metric",
        )?;
        ensure(
            !p.pressure_probe_enabled
                || (p.pressure_probe_x_m > xmin
                    && p.pressure_probe_x_m < p.domain_downstream_r * p.radius_m
                    && p.pressure_probe_halfheight_m > 0.0
                    && p.pressure_probe_halfheight_m <= p.domain_halfheight_r * p.radius_m),
            "pressure_probe_enabled",
            "outside domain",
        )?;
        ensure(
            p.planet_effective_pressure_pa
                .is_none_or(|x| x.is_finite() && x > 0.0),
            "planet_effective_pressure_pa",
            "expected positive finite pressure",
        )?;
        ensure(
            p.custom_sources.len() <= 32,
            "custom_sources",
            "more than 32 sources",
        )?;
        for src in &p.custom_sources {
            range("custom_sources.radius_m", src.radius_m, 1.0, 1e9)?;
            range("custom_sources.x_m", src.x_m, -1e11, 1e11)?;
            range("custom_sources.y_m", src.y_m, -1e11, 1e11)?;
            range("custom_sources.moment_am2", src.moment_am2, -1e30, 1e30)?;
            ensure(
                src.angle_deg.is_finite() && src.elevation_deg.is_finite(),
                "custom_sources.angle",
                "non-finite",
            )?;
        }
        Ok(())
    }
}
impl Particle {
    pub fn validate(&self) -> Result<(), DataError> {
        ensure(
            self.p
                .iter()
                .chain(&self.v)
                .chain(&self.initial_v)
                .all(|v| v.is_finite())
                && self.p[2] == 0.0,
            "particle.p/v",
            "requires finite 2D position and 3D velocity",
        )?;
        ensure(
            self.id <= i64::MAX as u64,
            "particle.id",
            "outside Godot integer range",
        )?;
        ensure(
            self.mass.is_finite()
                && self.mass > 0.0
                && self.charge.is_finite()
                && self.weight.is_finite()
                && self.weight >= 0.0,
            "particle.mass/charge/weight",
            "invalid particle properties",
        )?;
        ensure(
            self.born_time_s.is_finite()
                && self.born_time_s >= 0.0
                && self.source_y_m.is_none_or(f64::is_finite)
                && [
                    self.entry_boundary_theta_deg,
                    self.entry_boundary_bn_ratio,
                    self.entry_boundary_vz_fraction,
                ]
                .iter()
                .all(|v| v.is_none_or(f64::is_finite)),
            "particle.birth",
            "invalid birth position/time",
        )
    }
}
impl BranchState {
    pub fn validate(&self) -> Result<(), DataError> {
        ensure(
            self.time_s.is_finite() && (0.0..1.0).contains(&self.emission_remainder),
            "branch.time/remainder",
            "invalid clock or fractional emission",
        )?;
        ensure(
            self.time_s >= 0.0 && self.next_id <= i64::MAX as u64,
            "branch.time/id",
            "outside supported range",
        )?;
        let m = &self.measurement;
        ensure(
            self.particles.len() <= 10000,
            "particles",
            "population exceeds supported budget",
        )?;
        for event in &m.entry_events {
            ensure(
                event.latitude_deg.is_finite()
                    && event.weight.is_finite()
                    && event.weight >= 0.0
                    && [
                        event.boundary_theta_deg,
                        event.boundary_bn_ratio,
                        event.boundary_vz_fraction,
                    ]
                    .iter()
                    .all(|v| v.is_none_or(f64::is_finite)),
                "entry_event",
                "invalid recorded event",
            )?;
        }
        for (key, value) in [
            ("injected", self.injected),
            ("expired", self.expired_tracers),
            ("crossings", m.crossings),
            ("impacts", m.impacts),
            ("satellite_impacts", m.satellite_impacts),
            ("overflow_retired", m.overflow_retired),
            (
                "satellite_boundary_overflows",
                m.satellite_boundary_overflows,
            ),
            (
                "satellite_boundary_unmeasured_overflows",
                m.satellite_boundary_unmeasured_overflows,
            ),
            ("entry_exposure_tracers", m.entry_exposure_tracers),
            ("pressure_probe_crossings", m.pressure_probe_crossings),
        ] {
            ensure(
                value <= i64::MAX as u64,
                key,
                "counter exceeds legacy signed integer range",
            )?;
        }
        ensure(
            m.latitude_samples.iter().all(|&n| n <= i32::MAX as u32),
            "latitude_samples",
            "counter exceeds packed signed integer range",
        )?;
        for (key, value) in [
            ("measurement_epoch_s", m.measurement_epoch_s),
            ("number", m.number),
            ("energy_j", m.energy_j),
            ("measured_number_sq", m.measured_number_sq),
            ("measured_energy_sq", m.measured_energy_sq),
            ("measured_area_time", m.measured_area_time),
            ("max_gyro", m.max_gyro),
            ("deflection_sum", m.deflection_sum),
            ("entry_exposure_weight", m.entry_exposure_weight),
            ("entry_shell_weight", m.entry_shell_weight),
            ("pressure_probe_number", m.pressure_probe_number),
            ("pressure_probe_momentum", m.pressure_probe_momentum),
        ] {
            ensure(
                value.is_finite() && value >= 0.0,
                key,
                "expected nonnegative finite accumulator",
            )?;
        }
        ensure(
            m.latitude_number
                .iter()
                .chain(&m.latitude_energy)
                .all(|x| x.is_finite() && *x >= 0.0),
            "latitude",
            "invalid bin",
        )?;
        ensure(
            m.impact_points.len() <= 256
                && m.impact_points.iter().flatten().all(|x| x.is_finite())
                && m.satellite_overflow_samples.len() <= 100,
            "samples",
            "invalid sample buffer",
        )?;
        let mut ids = HashSet::new();
        for p in &self.particles {
            p.validate()?;
            ensure(
                p.id < self.next_id && ids.insert(p.id),
                "particle.id",
                "duplicate or exceeds generator cursor",
            )?;
        }
        for p in &self.particles {
            ensure(
                p.born_time_s <= self.time_s,
                "particle.born_time_s",
                "future birth",
            )?;
        }
        for s in &self.measurement.satellite_overflow_samples {
            s.particle.validate()?;
            ensure(
                s.time_s.is_finite()
                    && s.time_s >= 0.0
                    && s.time_s <= self.time_s
                    && s.particle.born_time_s <= s.time_s,
                "overflow.time",
                "future or non-finite sample",
            )?;
        }
        Ok(())
    }
}
impl SimulationState {
    pub fn validate(&self) -> Result<(), DataError> {
        self.config.validate()?;
        self.off.validate()?;
        self.on.validate()?;
        ensure(
            self.step_index <= i64::MAX as u64 && self.analytical_segments <= i64::MAX as u64,
            "simulation counters",
            "outside signed integer range",
        )?;
        ensure(
            self.live_events.len() <= 1024,
            "live_events",
            "history exceeds supported budget",
        )?;
        let mut previous = (0.0, 0);
        for event in &self.live_events {
            ensure(
                event.time_s.is_finite()
                    && event.time_s >= previous.0
                    && event.time_s <= self.on.time_s
                    && event.step_index >= previous.1
                    && event.step_index <= self.step_index
                    && event.measurement_epoch_s.is_finite()
                    && event.measurement_epoch_s >= 0.0,
                "live_events",
                "invalid event chronology",
            )?;
            previous = (event.time_s, event.step_index);
        }
        let d = &self.fixed_domain;
        ensure(
            d.xmin.is_finite()
                && d.xmax.is_finite()
                && d.height.is_finite()
                && d.xmin < d.xmax
                && d.height > 0.0,
            "fixed_domain",
            "invalid physical bounds",
        )?;
        ensure(
            self.off.time_s == self.on.time_s,
            "paired.time_s",
            "branches differ",
        )
    }
    pub fn display(&self, revision: u64) -> DisplaySnapshot {
        let points = |b: &BranchState| b.particles.iter().map(|p| [p.p[0], p.p[1]]).collect();
        DisplaySnapshot {
            revision,
            step_index: self.step_index,
            time_s: self.on.time_s,
            off_positions_m: points(&self.off),
            on_positions_m: points(&self.on),
        }
    }
}
impl ExperimentCheckpoint {
    pub fn validate(&self) -> Result<(), DataError> {
        self.spec.base.validate()?;
        let mut ids = HashSet::new();
        for row in &self.results {
            let meta = match row {
                CellResult::Completed(c) => &c.meta,
                CellResult::Failed(c) => &c.meta,
            };
            ensure(
                meta.cell_index < self.total && ids.insert(meta.cell_index),
                "cell_index",
                "duplicate or outside plan",
            )?;
        }
        Ok(())
    }
}
