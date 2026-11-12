//! Retained, already rotated OMNI observations as independent steady conditions.
use crate::{em, DataError, Planet, SimulationConfig};
use serde::{Deserialize, Serialize};
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct OmniFlags {
    #[serde(default)]
    pub valid: bool,
    #[serde(default, deserialize_with = "crate::integer::signed")]
    pub imf_flag: i64,
    #[serde(default, deserialize_with = "crate::integer::signed")]
    pub sw_flag: i64,
}
impl OmniFlags {
    pub fn is_valid(&self) -> bool {
        self.valid && self.imf_flag == 1 && self.sw_flag == 1
    }
}
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct OmniRow {
    #[serde(flatten)]
    pub flags: OmniFlags,
    #[serde(default)]
    pub utc_s: f64,
    #[serde(default)]
    pub quality: String,
    #[serde(default)]
    pub n_m3: f64,
    #[serde(default)]
    pub speed_m_s: f64,
    #[serde(default)]
    pub temperature_k: f64,
    #[serde(default)]
    pub b_t: Vec<f64>,
}
#[derive(Clone, Debug)]
pub struct OmniData {
    rows: Vec<OmniRow>,
}
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct OmniApplied {
    pub config: SimulationConfig,
    pub utc_s: f64,
    pub dynamic_pressure_pa: f64,
    pub assumed_electron_temperature_k: f64,
    pub scope: String,
}
pub fn dynamic_pressure(row: &OmniRow) -> f64 {
    row.n_m3 * em::MP * row.speed_m_s * row.speed_m_s
}
fn valid_time(t: f64) -> bool {
    t.is_finite() && t >= 0.0 && t <= 9007199254740991.0 && t.fract() == 0.0
}
fn validate_row(r: &OmniRow) -> Result<(), DataError> {
    if !valid_time(r.utc_s)
        || ![r.n_m3, r.speed_m_s, r.temperature_k]
            .iter()
            .all(|x| x.is_finite() && *x > 0.0)
        || r.b_t.len() != 3
        || !r.b_t.iter().all(|x| x.is_finite())
        || !dynamic_pressure(r).is_finite()
    {
        return Err(DataError::new(
            "omni",
            "invalid timestamp, vector or SI observation",
        ));
    }
    Ok(())
}
impl OmniData {
    pub fn new(input: Vec<OmniRow>) -> Result<Self, DataError> {
        let mut rows = vec![];
        for row in input {
            if !row.flags.is_valid() {
                continue;
            }
            if !valid_time(row.utc_s) {
                return Err(DataError::new(
                    "omni.utc_s",
                    "expected a nonnegative exact integer UTC second",
                ));
            }
            if ![row.utc_s, row.n_m3, row.speed_m_s, row.temperature_k]
                .iter()
                .all(|x| x.is_finite())
                || !row.b_t.iter().all(|x| x.is_finite())
            {
                return Err(DataError::new(
                    "omni",
                    "non-finite value in a quality-checked observation",
                ));
            }
            if row.n_m3 > 0.0 && row.speed_m_s > 0.0 && row.b_t.len() == 3 {
                validate_row(&row)?;
                rows.push(row);
            }
        }
        rows.sort_by(|a, b| a.utc_s.total_cmp(&b.utc_s));
        if rows.windows(2).any(|r| r[0].utc_s == r[1].utc_s) {
            return Err(DataError::new("omni.utc_s", "duplicate observed timestamp"));
        }
        Ok(Self { rows })
    }
    pub fn rows(&self) -> &[OmniRow] {
        &self.rows
    }
    pub fn peak(&self) -> Option<&OmniRow> {
        let mut selected = None;
        for row in &self.rows {
            if selected.is_none_or(|s| dynamic_pressure(row) > dynamic_pressure(s)) {
                selected = Some(row);
            }
        }
        selected
    }
    pub fn select_times(&self, times: &[f64]) -> Result<Vec<OmniRow>, DataError> {
        let mut selected: Vec<OmniRow> = vec![];
        for &time in times {
            if !valid_time(time) {
                return Err(DataError::new(
                    "omni.utc_s",
                    "expected a nonnegative exact integer UTC second",
                ));
            }
            let row = self.rows.iter().find(|r| r.utc_s == time).ok_or_else(|| {
                DataError::new(
                    "omni.utc_s",
                    format!("품질 확인된 OMNI 시각이 아닙니다: {time:.1}"),
                )
            })?;
            if !selected.iter().any(|r| r.utc_s == row.utc_s) {
                selected.push(row.clone());
            }
        }
        selected.sort_by(|a, b| a.utc_s.total_cmp(&b.utc_s));
        Ok(selected)
    }
    pub fn representatives(&self) -> Result<Vec<OmniRow>, DataError> {
        let Some(first) = self.rows.first() else {
            return Ok(vec![]);
        };
        let last = self.rows.last().unwrap().utc_s as i64;
        let mut t = ((first.utc_s / 10800.0).ceil() as i64) * 10800;
        if (last - t).max(0) / 10800 > 1_000_000 {
            return Err(DataError::new(
                "omni.utc_s",
                "representative interval exceeds work budget",
            ));
        }
        let mut selected: Vec<OmniRow> = vec![];
        while t <= last {
            let mut nearest = None;
            let mut distance = f64::INFINITY;
            for row in &self.rows {
                let delta = (row.utc_s - t as f64).abs();
                if delta < distance {
                    nearest = Some(row);
                    distance = delta;
                }
            }
            if let Some(row) = nearest {
                if distance <= 5400.0 && !selected.iter().any(|r| r.utc_s == row.utc_s) {
                    selected.push(row.clone());
                }
            }
            t += 10800;
        }
        if let Some(row) = self.peak() {
            if !selected.iter().any(|r| r.utc_s == row.utc_s) {
                selected.push(row.clone());
            }
        }
        selected.sort_by(|a, b| a.utc_s.total_cmp(&b.utc_s));
        Ok(selected)
    }
}
pub fn apply_row(config: &SimulationConfig, row: &OmniRow) -> Result<OmniApplied, DataError> {
    if config.physics.planet != Planet::Earth || (config.physics.distance_au - 1.0).abs() > 1e-9 {
        return Err(DataError::new(
            "omni",
            "OMNI 사건 입력은 지구·1 AU 조건에서만 사용할 수 있습니다.",
        ));
    }
    if !row.flags.is_valid() {
        return Err(DataError::new(
            "omni",
            "품질 확인된 OMNI 시각만 사용할 수 있습니다.",
        ));
    }
    validate_row(row)?;
    let b = [row.b_t[0], row.b_t[1], row.b_t[2]];
    let magnitude = em::length(b);
    let horizontal = (b[0] * b[0] + b[1] * b[1]).sqrt();
    let mut c = config.clone();
    let p = &mut c.physics;
    p.density_1au_m3 = row.n_m3;
    p.speed_m_s = row.speed_m_s;
    p.temperature_1au_k = row.temperature_k;
    p.imf_1au_t = magnitude;
    p.imf_angle_deg = if magnitude > 0.0 {
        b[1].atan2(b[0]).to_degrees()
    } else {
        0.0
    };
    p.imf_elevation_deg = if magnitude > 0.0 {
        b[2].atan2(horizontal).to_degrees()
    } else {
        0.0
    };
    p.storm_enabled = false;
    let te = p.electron_temperature_1au_k;
    c.validate()?;
    Ok(OmniApplied{config:c,utc_s:row.utc_s,dynamic_pressure_pa:dynamic_pressure(row),assumed_electron_temperature_k:te,scope:"One observed upstream timestamp treated as an independent steady state; no time-dependent response or inferred electron temperature.".into()})
}
pub fn shue_1998_rp(row: &OmniRow) -> f64 {
    let pressure = dynamic_pressure(row) * 1e9;
    if pressure <= 0.0 || row.b_t.len() != 3 {
        return f64::NAN;
    }
    let bz = row.b_t[1] * 1e9;
    (10.22 + 1.29 * (0.184 * (bz + 8.14)).tanh()) * pressure.powf(-1.0 / 6.6)
}
