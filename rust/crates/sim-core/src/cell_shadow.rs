use crate::{
    cell::*,
    confined,
    em::*,
    fields,
    projector::{DipoleSource, Projector},
    scaling, *,
};
use std::collections::BTreeMap;
pub fn standoff(c: &SimulationConfig, pressure: f64) -> f64 {
    let p = &c.physics;
    let moment = p.planet_b_t * p.radius_m.powf(3.0) * 4.0 * std::f64::consts::PI / MU0;
    confined::balance_radius(
        &[DipoleSource {
            offset: [0.0; 3],
            moment: mul(
                direction(p.planet_angle_deg, p.planet_elevation_deg),
                moment,
            ),
            radius: p.radius_m,
        }],
        p.radius_m,
        pressure,
    )
}
pub fn effective_pressure(
    c: &SimulationConfig,
    row: &CellMeasurements,
) -> Result<Pressure, CellFailure> {
    let (off_p, on_p, off_n, on_n) = (
        row.off_probe_momentum_flux_pa,
        row.on_probe_momentum_flux_pa,
        row.off_probe_number_flux_m2_s,
        row.on_probe_number_flux_m2_s,
    );
    if ![off_p, on_p, off_n, on_n].iter().all(|x| x.is_finite())
        || off_p <= 0.0
        || off_n <= 0.0
        || on_p < 0.0
        || on_n < 0.0
    {
        return Err(CellFailure::new(
            "압력 탐침의 OFF 표본이 없거나 플럭스가 유효하지 않습니다.",
        ));
    }
    let u = scaling::upstream(&c.physics);
    let momentum_ratio = on_p / off_p;
    let number_ratio = on_n / off_n;
    let pressure = momentum_ratio * u.dynamic_pressure_pa
        + number_ratio * u.thermal_pressure_pa
        + u.magnetic_pressure_pa;
    if !pressure.is_finite() || pressure <= 0.0 {
        return Err(CellFailure::new("유효 압력을 계산할 수 없습니다."));
    }
    Ok(Pressure {
        effective_pressure_pa: pressure,
        momentum_ratio,
        number_ratio,
        upstream_dynamic_pa: u.dynamic_pressure_pa,
        upstream_thermal_pa: u.thermal_pressure_pa,
        upstream_magnetic_pa: u.magnetic_pressure_pa,
    })
}
pub fn probe(
    c: &SimulationConfig,
    planet_r0: f64,
    table: Projector,
) -> Result<ProbeGeometry, CellFailure> {
    c.validate()?;
    table.validate()?;
    if !planet_r0.is_finite() || planet_r0 <= 0.0 {
        return Err(CellFailure::new("행성 자기권 경계를 계산할 수 없습니다."));
    }
    let p = &c.physics;
    let domain = fields::domain(p);
    let model = confined::Confined::new(p, domain.clone(), table);
    let sat = fields::satellite_position(p, 0.0);
    if confined::contains(sat, planet_r0) {
        let mut e = CellFailure::new("위성이 행성 자기권계면 안쪽에 있어 이 칸을 제외합니다.");
        e.overlap = Some(true);
        return Err(e);
    }
    let x = -(planet_r0 + 2.0 * p.radius_m);
    let half = 0.5 * planet_r0;
    if x <= domain.xmin || x >= domain.xmax || half > domain.height {
        return Err(CellFailure::new("압력 탐침이 계산 영역 밖입니다."));
    }
    if planet_r0 * 2.0_f64.powf(0.58) + 0.3 * p.radius_m > domain.height {
        return Err(CellFailure::new(
            "변경된 자기권 노출면이 계산 영역을 벗어납니다.",
        ));
    }
    let satellite_r0 = model.satellite_radii()[0];
    let mut previous_inside = false;
    let mut first = true;
    let mut near_boundary = false;
    let spacing = 2.0 * half / 256.0;
    for i in 0..257 {
        let y = -half + i as f64 * spacing;
        let point = [x, y, 0.0];
        if confined::contains(point, planet_r0) {
            return Err(CellFailure::new("압력 탐침이 행성 경계 안쪽과 겹칩니다."));
        }
        if satellite_r0 <= 0.0 || !satellite_r0.is_finite() {
            continue;
        }
        let local = add(point, mul(sat, -1.0));
        let radial = (local[0] * local[0] + local[1] * local[1]).sqrt();
        let gap = radial - confined::boundary_radius(local, satellite_r0, 0.0);
        let inside = gap <= 0.0;
        if gap.abs() < 2.0 * spacing {
            near_boundary = true
        }
        if !first && inside != previous_inside {
            return Err(CellFailure::new(
                "압력 탐침이 위성 자기권 경계와 교차합니다.",
            ));
        }
        first = false;
        previous_inside = inside;
    }
    if near_boundary {
        return Err(CellFailure::new(
            "압력 탐침이 위성 경계에 너무 가까워 교차 여부를 구분할 수 없습니다.",
        ));
    }
    Ok(ProbeGeometry {
        x_m: x,
        halfheight_m: half,
        satellite_tail_inside: !first && previous_inside,
    })
}
fn ratio(n: f64, d: f64) -> f64 {
    if d > 0.0 {
        n / d
    } else {
        f64::NAN
    }
}
fn reduction(off: f64, on: f64) -> f64 {
    if off.is_finite() && off > 0.0 && on.is_finite() {
        (1.0 - on / off) * 100.0
    } else {
        f64::NAN
    }
}
pub fn apply_entry_metrics(row: &mut CellMeasurements) {
    let off = &row.off_entry;
    let on = &row.on_entry;
    let a = ratio(off.shell_weight, off.exposure_weight);
    let b = ratio(on.shell_weight, on.exposure_weight);
    let mut regions = BTreeMap::new();
    for name in [
        RegionName::PolarDay,
        RegionName::PolarNight,
        RegionName::MidDay,
        RegionName::MidNight,
        RegionName::LowDay,
        RegionName::LowNight,
    ] {
        let x = off.regions.get(&name).map_or(0.0, |r| r.weight);
        let y = on.regions.get(&name).map_or(0.0, |r| r.weight);
        let off_ratio = ratio(x, off.exposure_weight);
        let on_ratio = ratio(y, on.exposure_weight);
        regions.insert(
            name,
            RegionReduction {
                off_weight: x,
                on_weight: y,
                off_ratio,
                on_ratio,
                eta_pct: reduction(off_ratio, on_ratio),
                eta_weight_pct: if x > 0.0 {
                    (1.0 - y / x) * 100.0
                } else {
                    f64::NAN
                },
            },
        );
    }
    row.off_entry_ratio = Some(a);
    row.on_entry_ratio = Some(b);
    row.eta_entry_pct = Some(reduction(a, b));
    row.eta_entry_weight_pct = Some(if off.shell_weight > 0.0 {
        (1.0 - on.shell_weight / off.shell_weight) * 100.0
    } else {
        f64::NAN
    });
    row.entry_region_reductions = Some(regions);
}
pub fn run_shadow_with<F>(
    c: &SimulationConfig,
    timing: CellTiming,
    table: Projector,
    control: &mut dyn HostControl,
    mut attempt: F,
) -> CellRunResult
where
    F: FnMut(&SimulationConfig, CellTiming, &mut dyn HostControl) -> CellRunResult,
{
    c.validate()?;
    table.validate()?;
    timing.validate()?;
    if c.physics.field_model != FieldModel::Confined {
        return Err(CellFailure::new("shadow pressure requires confined fields"));
    }
    let mut settings = c.clone();
    settings.physics.planet_effective_pressure_pa = None;
    let off_r0 = confined::Confined::new(
        &settings.physics,
        fields::domain(&settings.physics),
        table.clone(),
    )
    .planet_radii()[0];
    if off_r0 <= 0.0 || !off_r0.is_finite() {
        return Err(CellFailure::new("행성 자기권 경계를 계산할 수 없습니다."));
    }
    let mut history = vec![];
    let mut total_work = 0u64;
    let mut total_wall = None;
    let mut converged = false;
    let mut all_reliable = true;
    let mut final_row = None;
    let mut progress = CellProgress::default();
    for i in 0..3 {
        if control.cancelled() {
            let mut e = CellFailure::new("cancelled");
            e.shadow_iterations = Some(history);
            e.progress = progress;
            return Err(e);
        }
        let current = standoff(
            &settings,
            settings
                .physics
                .planet_effective_pressure_pa
                .unwrap_or_else(|| scaling::upstream(&settings.physics).total_pressure_pa),
        );
        let enrich = |mut e: CellFailure, history: &Vec<ShadowIteration>| {
            e.shadow_iterations = Some(history.clone());
            e.wall_s = total_wall;
            e.particle_steps = Some(total_work);
            failure_with_prefix(e, &progress)
        };
        let geometry = probe(&settings, current, table.clone()).map_err(|e| enrich(e, &history))?;
        settings.physics.pressure_probe_enabled = true;
        settings.physics.pressure_probe_x_m = geometry.x_m;
        settings.physics.pressure_probe_halfheight_m = geometry.halfheight_m;
        let row = attempt(&settings, timing, control).map_err(|e| enrich(e, &history))?;
        let mut boundary = row.execution.clone();
        boundary.particle_steps = row.particle_steps;
        merge_progress(&mut progress, &boundary)?;
        all_reliable = all_reliable && row.numerically_reliable;
        total_work = total_work
            .checked_add(row.particle_steps)
            .ok_or_else(|| CellFailure::new("particle work overflow"))?;
        if let Some(w) = row.wall_s {
            total_wall = Some(total_wall.unwrap_or(0.0) + w);
        }
        let pressure = effective_pressure(&settings, &row).map_err(|mut e| {
            e.shadow_iterations = Some(history.clone());
            e.wall_s = total_wall;
            e.particle_steps = Some(total_work);
            e.progress = progress.clone();
            e
        })?;
        let proposed = standoff(&settings, pressure.effective_pressure_pa);
        if !proposed.is_finite() || proposed <= 0.0 {
            let mut e = CellFailure::new("유효 압력에서 행성 경계를 계산할 수 없습니다.");
            e.shadow_iterations = Some(history);
            e.progress = progress;
            return Err(e);
        }
        let change = (proposed - current).abs() / current;
        let effective = pressure.effective_pressure_pa;
        history.push(ShadowIteration {
            index: i + 1,
            r0_m: current,
            proposed_r0_m: proposed,
            relative_change: change,
            probe: geometry,
            pressure,
            off_probe_crossings: row.off_probe_crossings,
            on_probe_crossings: row.on_probe_crossings,
            numerically_reliable: row.numerically_reliable,
            overflow_retired: row.overflow_retired,
            retry_count: row.retry_count,
        });
        progress.completed_shadow_iterations = progress
            .completed_shadow_iterations
            .checked_add(1)
            .ok_or_else(|| CellFailure::new("shadow progress overflow"))?;
        progress
            .shadow_history
            .push(history.last().unwrap().clone());
        final_row = Some(row);
        if i >= 1 && change < 0.02 {
            converged = true;
            break;
        }
        settings.physics.planet_effective_pressure_pa = Some(effective);
    }
    let mut row = final_row.unwrap();
    row.shadow_iterations = Some(history);
    row.shadow_converged = Some(converged);
    row.shadow_status = Some(
        if converged {
            "수렴"
        } else {
            "3회 반복 후 미수렴"
        }
        .into(),
    );
    row.numerically_reliable = all_reliable;
    if !all_reliable {
        row.numerical_status = "수치 신뢰 부족 · 반복 단계 포함".into();
    }
    row.off_standoff_m = off_r0;
    row.standoff_change_m = Some(row.on_standoff_m - off_r0);
    row.off_geo_exposed = Some(off_r0 < 6.6 * c.physics.radius_m);
    row.on_geo_exposed = Some(row.on_standoff_m < 6.6 * c.physics.radius_m);
    apply_entry_metrics(&mut row);
    row.wall_s = total_wall;
    row.particle_steps = total_work;
    row.execution = progress;
    Ok(row)
}
