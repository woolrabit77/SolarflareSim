use serde::Deserialize;
use sim_core::{omni::*, summary::*, DataError, SimulationConfig};
#[derive(Deserialize)]
pub struct SummaryOracle {
    pub cases: Vec<SummaryCase>,
    pub critical: Vec<CriticalCase>,
    pub counting: Vec<CountingCase>,
    pub omni: OmniOracle,
}
#[derive(Deserialize)]
pub struct SummaryCase {
    pub name: String,
    pub rows: Vec<SummaryInput>,
    pub metric: Metric,
    pub target: f64,
    pub summary: Vec<Aggregate>,
    pub minimum: Vec<MinimumMoment>,
}
#[derive(Deserialize)]
pub struct CriticalCase {
    pub df: i64,
    pub output: f64,
}
#[derive(Deserialize)]
pub struct CountingCase {
    pub eta: f64,
    pub off: u64,
    pub on: u64,
    pub output: CountingInterval,
}
pub fn decode_summary_oracle(text: &str) -> Result<SummaryOracle, DataError> {
    let j: serde_json::Value =
        serde_json::from_str(text).map_err(|e| DataError::new("summary json", e.to_string()))?;
    if j["schema"] != "solar-wind-summary-oracle/1" {
        return Err(DataError::new("schema", "unsupported summary fixture"));
    }
    super::wire::decode(&j, "summary oracle")
}
#[derive(Deserialize)]
pub struct OmniOracle {
    pub config: SimulationConfig,
    pub rows: Vec<OmniRow>,
    pub peak: OmniRow,
    pub representatives: Vec<OmniRow>,
    pub selections: Vec<OmniSelection>,
    pub applies: Vec<OmniApplied>,
    pub errors: Vec<OmniErrorCase>,
    pub shue: Vec<f64>,
    pub tables: Vec<OmniTableCase>,
    pub synthetic_apply: Vec<OmniApplyCase>,
}
#[derive(Deserialize)]
pub struct OmniSelection {
    pub times: Vec<f64>,
    pub output: OmniSelectionResult,
}
#[derive(Deserialize)]
#[serde(untagged)]
pub enum OmniSelectionResult {
    Selected { rows: Vec<OmniRow> },
    Failed { error: String },
}
#[derive(Deserialize)]
pub struct OmniErrorCase {
    pub config: SimulationConfig,
    pub row: OmniRow,
    pub output: ErrorMessage,
}
#[derive(Deserialize)]
pub struct ErrorMessage {
    pub error: String,
}
#[derive(Deserialize)]
pub struct OmniTableCase {
    pub name: String,
    pub input: Vec<OmniRow>,
    pub rows: Vec<OmniRow>,
    pub representatives: Vec<OmniRow>,
    pub peak: OmniPeak,
}
#[derive(Deserialize)]
#[serde(untagged)]
pub enum OmniPeak {
    Empty(EmptyObject),
    Row(OmniRow),
}
#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct EmptyObject {}
#[derive(Deserialize)]
pub struct OmniApplyCase {
    pub row: OmniRow,
    pub output: OmniApplied,
}
#[derive(Deserialize)]
pub struct EntryAssessmentCase {
    pub name: String,
    pub north: sim_core::entry_assessment::EntryDirection,
    pub south: sim_core::entry_assessment::EntryDirection,
    pub output: sim_core::entry_assessment::EntryAssessment,
}
#[derive(Deserialize)]
struct EntryAssessmentOracle {
    cases: Vec<EntryAssessmentCase>,
}
pub fn decode_entry_assessment_oracle(text: &str) -> Result<Vec<EntryAssessmentCase>, DataError> {
    let j: serde_json::Value =
        serde_json::from_str(text).map_err(|e| DataError::new("entry json", e.to_string()))?;
    if j["schema"] != "solar-wind-entry-assessment/1" {
        return Err(DataError::new("schema", "unsupported entry assessment"));
    }
    let data: EntryAssessmentOracle = super::wire::decode(&j, "entry assessment")?;
    Ok(data.cases)
}
