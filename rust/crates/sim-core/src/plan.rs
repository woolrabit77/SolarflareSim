//! Deterministic experiment planning; no engine, clock, filesystem or workers.
use crate::{cell::CellTiming, cell_shadow, fields, omni::*, scaling, *};

#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct PlanInput {
    pub spec: ExperimentSpec,
    pub observations: Vec<OmniRow>,
}
#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct PlannedTiming {
    pub warm_s: f64,
    pub measure_s: f64,
    pub expected_off_crossings: f64,
    pub steps: u64,
    pub particle_steps: f64,
}
impl PlannedTiming {
    pub fn window(&self) -> CellTiming {
        CellTiming {
            warm_s: self.warm_s,
            measure_s: self.measure_s,
        }
    }
}
#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct PlannedCell {
    pub config: SimulationConfig,
    pub timing: PlannedTiming,
    pub meta: CellMeta,
    pub error: String,
}
#[derive(Clone, Debug, Serialize)]
pub struct ExperimentPlan {
    input: PlanInput,
    cells: Vec<PlannedCell>,
}
impl ExperimentPlan {
    pub fn input(&self) -> &PlanInput {
        &self.input
    }
    pub fn cells(&self) -> &[PlannedCell] {
        &self.cells
    }
}
pub fn is_preview(s: &ExperimentSpec) -> bool {
    let seeds = s.seeds.unwrap_or(5);
    s.preview.unwrap_or(false)
        || (seeds < 5 && !(s.reference_budget_reduced_seeds.unwrap_or(false) && seeds == 4))
        || s.target_crossings.unwrap_or(400) < 400
        || s.tracers.unwrap_or(300) < 300
}
pub fn sample_label(s: &ExperimentSpec) -> &'static str {
    if is_preview(s) {
        "미리보기 · 정량 사용 불가"
    } else if s.reference_budget_reduced_seeds.unwrap_or(false) && s.seeds.unwrap_or(5) == 4 {
        "기준 실행 시간 제약 · seed 4개"
    } else {
        "정량 설정"
    }
}
fn quiet_radius(c: &SimulationConfig) -> f64 {
    if !c.physics.planet_field_enabled {
        return 0.0;
    }
    cell_shadow::standoff(
        c,
        c.physics
            .planet_effective_pressure_pa
            .unwrap_or_else(|| scaling::upstream(&c.physics).total_pressure_pa),
    )
}
fn cell_config(
    mut c: SimulationConfig,
    geometry: &Geometry,
    distance: f64,
    level: &str,
    moment: f64,
    s: &ExperimentSpec,
    omni: &OmniData,
) -> Result<SimulationConfig, DataError> {
    if level == "Storm2015" {
        let selected = if let Some(t) = c.physics.omni_selected_utc_s {
            omni.select_times(&[t])?.into_iter().next()
        } else {
            omni.peak().cloned()
        };
        let row = selected.ok_or_else(|| DataError::new("omni", "no retained observation"))?;
        let applied = apply_row(&c, &row)?;
        c = applied.config;
        c.physics.omni_utc_s = Some(applied.utc_s);
    } else {
        let wind = match level {
            "Quiet" => Some([3e6, 3e5, 7e4, 3e-9]),
            "Moderate" => Some([5e6, 4e5, 1e5, 5e-9]),
            "Severe" => Some([20e6, 8e5, 5e5, 20e-9]),
            "Extreme" => Some([60e6, 1.8e6, 1e6, 60e-9]),
            _ => None,
        };
        if let Some(w) = wind {
            c.physics.density_1au_m3 = w[0];
            c.physics.speed_m_s = w[1];
            c.physics.temperature_1au_k = w[2];
            c.physics.imf_1au_t = w[3];
        }
    }
    let p = &mut c.physics;
    p.source_mode = SourceMode::SolarLaunch;
    p.start_at_arrival = true;
    p.species = Population::Protons;
    p.storm_enabled = false;
    p.shield_on = true;
    p.satellite_enabled = true;
    p.placement = Placement::FixedAxis;
    p.geometry = geometry.clone();
    p.sat_distance_m = distance;
    p.sat_y_m = 0.0;
    match geometry {
        Geometry::Toroidal => {
            p.sat_ampere_turns = moment / (std::f64::consts::PI * p.sat_radius_m * p.sat_radius_m)
        }
        Geometry::Custom => {
            let scale = moment / scaling::reference_moment(p).max(1e-300);
            for source in &mut p.custom_sources {
                source.moment_am2 *= scale;
            }
        }
        _ => p.sat_moment_am2 = moment,
    }
    c.execution.compute_backend = Backend::NativeCPU;
    c.numerical.tracers = s.tracers.unwrap_or(300);
    c.numerical.dt_s = 0.5;
    c.numerical.experiment_mode = true;
    c.numerical.max_substeps = 65536;
    c.numerical.collect_trapped_candidates = Some(true);
    c.numerical.validate_trapped_candidates = Some(true);
    c.numerical.substep_overflow = Some(OverflowPolicy::Retire);
    p.satellite_absorbing = true;
    p.measurement_x_r = if p.measurement_kind == MeasurementKind::PlanetDisk {
        -1.05
    } else {
        -1.1
    };
    p.measurement_halfheight_r = if p.measurement_kind == MeasurementKind::PlanetDisk {
        1.0
    } else {
        s.gate_halfheight_r
    };
    let r = p.radius_m;
    p.domain_upstream_r = 8.0_f64.max(distance / r + 4.0);
    p.domain_downstream_r = 4.0;
    let w = scaling::upstream(p);
    let bubble = scaling::bubble_radius(p, w.total_pressure_pa);
    let bubble_r = if bubble.is_finite() { bubble / r } else { 0.0 };
    if p.field_model == FieldModel::Confined {
        p.domain_upstream_r = p.domain_upstream_r.max(distance / r + bubble_r + 4.0);
    }
    let spread =
        (p.domain_upstream_r + p.domain_downstream_r) * r * w.thermal_speed_m_s / w.speed_m_s / r;
    p.domain_halfheight_r = (s.gate_halfheight_r + (3.0 * spread).max(2.0) + bubble_r)
        .clamp(s.gate_halfheight_r + 2.0, 1000.0);
    if c.physics.measurement_kind == MeasurementKind::PlanetExposure {
        let mp = quiet_radius(&c);
        if mp.is_finite() && mp > 0.0 {
            let p = &mut c.physics;
            p.domain_upstream_r = p.domain_upstream_r.max(mp / r + 4.3);
            let spread = (p.domain_upstream_r + p.domain_downstream_r) * r * w.thermal_speed_m_s
                / w.speed_m_s
                / r;
            p.domain_halfheight_r =
                (mp * 2.0_f64.powf(0.58) / r + 0.3 + (3.0 * spread).max(2.0) + bubble_r)
                    .min(1000.0);
        }
    }
    c.validate()?;
    Ok(c)
}
fn timing_for(c: &SimulationConfig, target: u64) -> Result<PlannedTiming, DataError> {
    let p = &c.physics;
    let dom = fields::domain(p);
    let length = dom.xmax - dom.xmin;
    let u = p.speed_m_s;
    let warm = 1.2 * (p.measurement_x_r * p.radius_m - dom.xmin) / u;
    let mut rate =
        c.numerical.tracers as f64 * u / length * p.measurement_halfheight_r * p.radius_m
            / dom.height;
    if p.measurement_kind == MeasurementKind::PlanetExposure {
        let r0 = quiet_radius(c);
        let width = if r0.is_finite() && r0 > 0.0 {
            2.0 * (r0 * 2.0_f64.powf(0.58) + 0.3 * p.radius_m)
        } else {
            f64::NAN
        };
        rate = c.numerical.tracers as f64 * u / length * width / (2.0 * dom.height);
    }
    let measure = (target as f64 / rate.max(1e-12)).max(0.5 * length / u);
    let steps = ((warm + measure) / c.numerical.dt_s).ceil();
    if !warm.is_finite()
        || warm < 0.0
        || !measure.is_finite()
        || !rate.is_finite()
        || rate < 0.0
        || steps > 9007199254740991.0
    {
        return Err(DataError::new(
            "timing",
            "invalid or unrepresentable measurement window",
        ));
    }
    Ok(PlannedTiming {
        warm_s: warm,
        measure_s: measure,
        expected_off_crossings: rate * measure,
        steps: steps as u64,
        particle_steps: 2.0 * c.numerical.tracers as f64 * steps,
    })
}
/// Invalid configurations fail before any cell is executed. The maximum bounds allocation.
pub fn build_plan(
    spec: ExperimentSpec,
    observations: &[OmniRow],
) -> Result<ExperimentPlan, DataError> {
    spec.base.validate()?;
    let seeds = spec.seeds.unwrap_or(5);
    if seeds == 0
        || seeds > 1_000_000
        || spec.target_crossings.unwrap_or(400) == 0
        || spec.target_crossings.unwrap_or(400) > 9007199254740991
        || !spec.gate_halfheight_r.is_finite()
        || !(0.01..=998.0).contains(&spec.gate_halfheight_r)
        || spec.distances_m.iter().any(|v| !v.is_finite() || *v <= 0.0)
        || spec.moments.iter().any(|v| !v.is_finite() || *v < 0.0)
        || spec.levels.iter().any(|s| s.is_empty())
    {
        return Err(DataError::new(
            "plan",
            "invalid count, gate, distance, level or moment",
        ));
    }
    let omni = OmniData::new(observations.to_vec())?;
    if spec.exclude.as_ref().is_some_and(|v| {
        v.iter()
            .any(|e| e.distance_m.is_some_and(|d| !d.is_finite() || d <= 0.0))
    }) {
        return Err(DataError::new(
            "exclude.distance_m",
            "expected a finite positive distance",
        ));
    }
    let conditions = spec
        .conditions
        .clone()
        .filter(|v| !v.is_empty())
        .unwrap_or_else(|| {
            let models = if spec.both_models.unwrap_or(false) {
                vec![FieldModel::Vacuum, FieldModel::Confined]
            } else {
                vec![spec.base.physics.field_model.clone()]
            };
            models
                .into_iter()
                .map(|model| Condition {
                    field_model: Some(model),
                    measurement_kind: Some(spec.base.physics.measurement_kind.clone()),
                    planet_field_enabled: Some(spec.base.physics.planet_field_enabled),
                    satellite_absorbing: None,
                    reconnection_entry: None,
                    shadow_pressure_enabled: None,
                    comparison: None,
                })
                .collect()
        });
    let mut moments = vec![];
    for m in &spec.moments {
        if !moments.contains(m) {
            moments.push(*m);
        }
    }
    let mut cells = vec![];
    for geometry in &spec.geometries {
        for distance in &spec.distances_m {
            for level in &spec.levels {
                for moment in &moments {
                    if spec.exclude.as_ref().is_some_and(|list| {
                        list.iter().any(|e| {
                            e.geometry.as_ref().is_none_or(|v| v == geometry)
                                && e.distance_m.is_none_or(|v| v == *distance)
                                && e.level.as_ref().is_none_or(|v| v == level)
                        })
                    }) {
                        continue;
                    }
                    let times = if level == "Storm2015" {
                        spec.event_times
                            .clone()
                            .filter(|v| !v.is_empty())
                            .map(|v| v.into_iter().map(Some).collect())
                            .unwrap_or(vec![None])
                    } else {
                        vec![None]
                    };
                    for condition in &conditions {
                        for time in &times {
                            let mut base = spec.base.clone();
                            let p = &mut base.physics;
                            if let Some(v) = &condition.field_model {
                                p.field_model = v.clone();
                            }
                            if let Some(v) = &condition.measurement_kind {
                                p.measurement_kind = v.clone();
                            }
                            if let Some(v) = condition.planet_field_enabled {
                                p.planet_field_enabled = v;
                            }
                            if let Some(v) = condition.satellite_absorbing {
                                p.satellite_absorbing = v;
                            }
                            if let Some(v) = &condition.reconnection_entry {
                                p.reconnection_entry = v.clone();
                            }
                            if let Some(v) = condition.shadow_pressure_enabled {
                                p.shadow_pressure_enabled = v;
                            }
                            if let Some(v) = condition.comparison {
                                p.comparison = Some(v);
                            }
                            if let Some(v) = time {
                                p.omni_selected_utc_s = Some(*v);
                            }
                            let template = cell_config(
                                base, geometry, *distance, level, *moment, &spec, &omni,
                            )
                            .map_err(|e| {
                                DataError::new(format!("plan.cell[{}]", cells.len()), e.to_string())
                            })?;
                            let timing =
                                timing_for(&template, spec.target_crossings.unwrap_or(400))?;
                            let p = &template.physics;
                            let utc = if level == "Storm2015" {
                                p.omni_utc_s.unwrap_or(0.0)
                            } else {
                                0.0
                            };
                            let shue = if level == "Storm2015" {
                                shue_1998_rp(&omni.select_times(&[utc])?[0])
                            } else {
                                f64::NAN
                            };
                            if cells
                                .len()
                                .checked_add(seeds as usize)
                                .is_none_or(|n| n > 1_000_000)
                            {
                                return Err(DataError::new("plan", "exceeds one million cells"));
                            }
                            for k in 0..seeds {
                                let seed = (spec.base.numerical.seed + 7919 * k) % 2147483648;
                                let mut config = template.clone();
                                config.numerical.seed = seed;
                                let meta = CellMeta {
                                    cell_index: cells.len() as u64,
                                    geometry: geometry.clone(),
                                    distance_m: *distance,
                                    level: level.clone(),
                                    moment: *moment,
                                    seed,
                                    seed_index: k,
                                    expected_seeds: seeds,
                                    planet: p.planet.clone(),
                                    planet_radius_m: p.radius_m,
                                    distance_au: p.distance_au,
                                    field_model: p.field_model.clone(),
                                    measurement_kind: p.measurement_kind.clone(),
                                    reconnection_entry: p.reconnection_entry.clone(),
                                    shadow_pressure_enabled: p.shadow_pressure_enabled,
                                    omni_utc_s: utc,
                                    shue_rp: shue,
                                    planet_field_enabled: p.planet_field_enabled,
                                    preview: is_preview(&spec),
                                    sample_label: sample_label(&spec).into(),
                                    comparison: None,
                                };
                                // Legacy build_cells does not copy the comparison hint into result metadata.
                                cells.push(PlannedCell {
                                    config,
                                    timing: timing.clone(),
                                    meta,
                                    error: String::new(),
                                });
                            }
                        }
                    }
                }
            }
        }
    }
    if cells.is_empty() {
        return Err(DataError::new("plan", "조건을 하나 이상 선택하세요."));
    }
    Ok(ExperimentPlan {
        input: PlanInput {
            spec,
            observations: omni.rows().to_vec(),
        },
        cells,
    })
}
