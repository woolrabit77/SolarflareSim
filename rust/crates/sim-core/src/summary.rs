//! Seed summaries and minimum tested moments. No filesystem or engine calls.
pub use crate::summary_types::*;
use crate::*;
#[derive(Clone, Copy, Debug, serde::Serialize, serde::Deserialize)]
pub struct CountingInterval {
    pub low_pct: f64,
    pub high_pct: f64,
}
pub fn t95(df: i64) -> f64 {
    const T: [f64; 30] = [
        12.706, 4.303, 3.182, 2.776, 2.571, 2.447, 2.365, 2.306, 2.262, 2.228, 2.201, 2.179, 2.160,
        2.145, 2.131, 2.120, 2.110, 2.101, 2.093, 2.086, 2.080, 2.074, 2.069, 2.064, 2.060, 2.056,
        2.052, 2.048, 2.045, 2.042,
    ];
    if df <= 0 {
        f64::NAN
    } else {
        T[df.min(30) as usize - 1]
    }
}
pub fn counting_interval(eta: f64, off: u64, on: u64) -> CountingInterval {
    if !eta.is_finite() || off == 0 {
        return CountingInterval {
            low_pct: f64::NAN,
            high_pct: f64::NAN,
        };
    }
    let ratio = 1.0 - eta / 100.0;
    let half = 196.0
        * ((on.max(1) as f64) / ((off as f64) * off as f64) + ratio * ratio / off as f64).sqrt();
    CountingInterval {
        low_pct: eta - half,
        high_pct: eta + half,
    }
}
fn validate_condition(c: &SummaryCondition) -> Result<(), DataError> {
    if ![c.distance_m, c.planet_radius_m, c.distance_au]
        .iter()
        .all(|x| x.is_finite() && *x > 0.0)
        || !c.omni_utc_s.is_finite()
        || c.omni_utc_s < 0.0
        || c.omni_utc_s.fract() != 0.0
        || c.omni_utc_s > 9007199254740991.0
    {
        return Err(DataError::new(
            "summary.condition",
            "invalid SI condition or exact UTC",
        ));
    }
    if !["Quiet", "Moderate", "Severe", "Extreme", "Storm2015", "Custom wind"].contains(&c.level.as_str()) {
        return Err(DataError::new("summary.level", "unknown steady wind level"));
    }
    Ok(())
}
fn valid_moment(m: f64) -> Result<(), DataError> {
    // Zero is the planned no-shield point; Godot keeps it in summaries.
    if !m.is_finite() || m < 0.0 {
        Err(DataError::new("moment", "expected non-negative finite A m2"))
    } else {
        Ok(())
    }
}
fn add_count(a: u64, b: u64) -> Result<u64, DataError> {
    a.checked_add(b)
        .filter(|x| *x <= i64::MAX as u64)
        .ok_or_else(|| DataError::new("summary.count", "signed count range exceeded"))
}
fn geometry_name(g: &Geometry) -> &str {
    match g {
        Geometry::Custom => "Custom",
        Geometry::Dipole => "Dipole",
        Geometry::Multipole => "Multipole",
        Geometry::Toroidal => "Toroidal",
    }
}
fn model_name(g: &FieldModel) -> &str {
    match g {
        FieldModel::Confined => "confined",
        FieldModel::Vacuum => "vacuum",
    }
}
fn measurement_name(g: &MeasurementKind) -> &str {
    match g {
        MeasurementKind::Gate => "gate",
        MeasurementKind::PlanetDisk => "planet_disk",
        MeasurementKind::PlanetExposure => "planet_exposure",
    }
}
fn sort_rows(a: &Aggregate, b: &Aggregate) -> std::cmp::Ordering {
    let x = &a.condition;
    let y = &b.condition;
    let levels = ["Quiet", "Moderate", "Severe", "Extreme", "Storm2015", "Custom wind"];
    geometry_name(&x.geometry)
        .cmp(geometry_name(&y.geometry))
        .then_with(|| x.distance_m.total_cmp(&y.distance_m))
        .then_with(|| {
            levels
                .iter()
                .position(|v| *v == x.level)
                .cmp(&levels.iter().position(|v| *v == y.level))
        })
        .then_with(|| model_name(&x.field_model).cmp(model_name(&y.field_model)))
        .then_with(|| {
            measurement_name(&x.measurement_kind).cmp(measurement_name(&y.measurement_kind))
        })
        .then_with(|| a.moment.total_cmp(&b.moment))
}
pub fn aggregate(rows: &[SummaryInput], metric: Metric) -> Result<Vec<Aggregate>, DataError> {
    use std::collections::HashSet;
    struct Group {
        row: Aggregate,
        values: Vec<f64>,
        seeds: HashSet<u64>,
        indices: HashSet<u64>,
    }
    let mut groups: Vec<Group> = vec![];
    let mut cell_ids = HashSet::new();
    for input in rows {
        validate_condition(&input.condition)?;
        valid_moment(input.moment)?;
        for count in [
            input.off_crossings,
            input.on_crossings,
            input.off_surface_samples,
            input.on_surface_samples,
        ] {
            if count > i64::MAX as u64 {
                return Err(DataError::new(
                    "summary.count",
                    "signed count range exceeded",
                ));
            }
        }
        if input.seed > i64::MAX as u64
            || input.expected_seeds == 0
            || input.expected_seeds > i64::MAX as u64
            || input.seed_index.is_some_and(|i| i >= input.expected_seeds)
        {
            return Err(DataError::new(
                "seed",
                "invalid seed identity or expected seed count",
            ));
        }
        if let Some(id) = input.cell_index {
            if id > i64::MAX as u64 || !cell_ids.insert(id) {
                return Err(DataError::new(
                    "cell_index",
                    "duplicate or unsupported cell identity",
                ));
            }
        }
        let index = if let Some(i) = groups
            .iter()
            .position(|g| g.row.condition == input.condition && g.row.moment == input.moment)
        {
            i
        } else {
            groups.push(Group {
                row: Aggregate {
                    condition: input.condition.clone(),
                    moment: input.moment,
                    metric_key: metric,
                    expected_seeds: input.expected_seeds,
                    sample_label: input.sample_label.clone(),
                    preview: false,
                    off_crossings: 0,
                    on_crossings: 0,
                    excluded_numerical_cells: 0,
                    error_cells: 0,
                    seeds: 0,
                    mean_pct: f64::NAN,
                    ci_low_pct: f64::NAN,
                    ci_high_pct: f64::NAN,
                    counting_ci_low_pct: f64::NAN,
                    counting_ci_high_pct: f64::NAN,
                    display_ci_low_pct: f64::NAN,
                    display_ci_high_pct: f64::NAN,
                    eligible_minimum: false,
                    ci_method: String::new(),
                },
                values: vec![],
                seeds: HashSet::new(),
                indices: HashSet::new(),
            });
            groups.len() - 1
        };
        let group = &mut groups[index];
        let g = &mut group.row;
        if g.expected_seeds != input.expected_seeds {
            return Err(DataError::new(
                "expected_seeds",
                "inconsistent seed plan within one condition",
            ));
        }
        if !group.seeds.insert(input.seed)
            || input.seed_index.is_some_and(|i| !group.indices.insert(i))
        {
            return Err(DataError::new(
                "seed",
                "duplicate seed in one condition and moment",
            ));
        }
        if group.seeds.len() as u64 > g.expected_seeds {
            return Err(DataError::new(
                "expected_seeds",
                "more seed identities than the declared plan",
            ));
        }
        if input.error.is_some() {
            g.error_cells = add_count(g.error_cells, 1)?;
            continue;
        }
        let quality =
            input.numerically_reliable.unwrap_or(true) && input.shadow_converged.unwrap_or(true);
        if !quality {
            g.excluded_numerical_cells = add_count(g.excluded_numerical_cells, 1)?;
        }
        g.preview |= input.preview;
        if quality {
            let value = input.value(metric);
            if value.is_finite() {
                group.values.push(value);
            }
            let (off, on) = if metric == Metric::SurfaceEnergy {
                (input.off_surface_samples, input.on_surface_samples)
            } else {
                (input.off_crossings, input.on_crossings)
            };
            g.off_crossings = add_count(g.off_crossings, off)?;
            g.on_crossings = add_count(g.on_crossings, on)?;
        }
    }
    let mut out = vec![];
    for Group {
        mut row, values, ..
    } in groups
    {
        let n = values.len();
        let mut mean = f64::NAN;
        let mut half = f64::NAN;
        let mut count_half = f64::NAN;
        if n > 0 {
            mean = 0.0;
            for value in &values {
                mean += value;
            }
            mean /= n as f64;
        }
        if n >= 2 {
            let mut ss = 0.0;
            for value in &values {
                ss += (value - mean) * (value - mean);
            }
            half = t95(n as i64 - 1) * (ss / (n as f64 - 1.0)).sqrt() / (n as f64).sqrt();
        }
        if n >= 1 && row.off_crossings > 0 {
            let ratio = 1.0 - mean / 100.0;
            let off = row.off_crossings as f64;
            count_half = 196.0
                * ((row.on_crossings.max(1) as f64) / (off * off) + ratio * ratio / off).sqrt();
            if n == 1 {
                half = count_half;
            }
        }
        row.seeds = n as u64;
        row.mean_pct = mean;
        row.ci_low_pct = mean - half;
        row.ci_high_pct = mean + half;
        row.counting_ci_low_pct = mean - count_half;
        row.counting_ci_high_pct = mean + count_half;
        row.display_ci_low_pct = mean - half;
        row.display_ci_high_pct = mean + half;
        row.eligible_minimum = !row.preview
            && row.excluded_numerical_cells == 0
            && row.error_cells == 0
            && row.seeds >= row.expected_seeds;
        row.ci_method = if n >= 2 {
            "Student t over seeds"
        } else {
            "counting (Poisson) approximation"
        }
        .into();
        out.push(row);
    }
    out.sort_by(sort_rows);
    Ok(out)
}
pub fn aggregate_cells(rows: &[CellResult], metric: Metric) -> Result<Vec<Aggregate>, DataError> {
    aggregate(
        &rows.iter().map(SummaryInput::from_cell).collect::<Vec<_>>(),
        metric,
    )
}
pub fn minimum_moments(
    agg: &[Aggregate],
    target_pct: f64,
) -> Result<Vec<MinimumMoment>, DataError> {
    if !target_pct.is_finite() {
        return Err(DataError::new("target_pct", "non-finite target"));
    }
    let mut groups: Vec<Vec<&Aggregate>> = vec![];
    for row in agg {
        validate_condition(&row.condition)?;
        valid_moment(row.moment)?;
        if agg.first().is_some_and(|a| a.metric_key != row.metric_key) {
            return Err(DataError::new(
                "metric_key",
                "mixed metrics cannot share a minimum search",
            ));
        }
        if let Some(g) = groups.iter_mut().find(|g| g[0].condition == row.condition) {
            if g.iter().any(|a| a.moment == row.moment) {
                return Err(DataError::new("moment", "duplicate summary point"));
            }
            g.push(row);
        } else {
            groups.push(vec![row]);
        }
    }
    let mut out = vec![];
    for mut rows in groups {
        rows.sort_by(|a, b| a.moment.total_cmp(&b.moment));
        let mut conservative = f64::NAN;
        let mut interpolated = f64::NAN;
        let mut valid = 0;
        let mut excluded = 0;
        let mut mean_reached = false;
        for (i, row) in rows.iter().enumerate() {
            if !row.eligible_minimum {
                excluded += 1;
                continue;
            }
            if row.mean_pct.is_finite() {
                valid += 1;
            }
            if row.mean_pct.is_finite() && row.mean_pct >= target_pct {
                mean_reached = true;
            }
            if conservative.is_nan() && row.ci_low_pct.is_finite() && row.ci_low_pct >= target_pct {
                conservative = row.moment;
            }
            if interpolated.is_nan() && row.mean_pct.is_finite() && row.mean_pct >= target_pct {
                if i == 0 {
                    interpolated = row.moment;
                } else if rows[i - 1].eligible_minimum && rows[i - 1].mean_pct.is_finite() {
                    let a = rows[i - 1];
                    let fraction = ((target_pct - a.mean_pct)
                        / (row.mean_pct - a.mean_pct).max(1e-12))
                    .clamp(0.0, 1.0);
                    let x = a.moment.ln();
                    interpolated = (x + (row.moment.ln() - x) * fraction).exp();
                }
            }
        }
        let mut status = if conservative.is_finite() {
            "도달"
        } else if interpolated.is_finite() {
            "평균만 도달 · 불확실"
        } else {
            "시험 범위에서 미도달"
        }
        .to_owned();
        if mean_reached && !conservative.is_finite() && !interpolated.is_finite() {
            status = "평균만 도달 · 보간 불가".into();
        }
        if valid == 0 {
            status = "기준 통과 없음 · N/A".into();
        }
        if excluded > 0 {
            status += &format!(" · {excluded}점 제외(수치/표본/미리보기)");
        }
        out.push(MinimumMoment {
            condition: rows[0].condition.clone(),
            metric_key: rows[0].metric_key,
            target_pct,
            excluded_points: excluded,
            min_moment_ci: conservative,
            min_moment_mean: interpolated,
            max_tested: rows.last().unwrap().moment,
            status,
        });
    }
    Ok(out)
}
