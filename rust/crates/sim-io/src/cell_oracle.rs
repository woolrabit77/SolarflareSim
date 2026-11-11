use serde::{Deserialize, Serialize};
use sim_core::*;
#[derive(Deserialize)]
pub struct CellOracle {
    pub schema: String,
    pub godot: String,
    pub assessments: Vec<AssessmentCase>,
    pub cells: Vec<CellCase>,
    pub retries: Vec<RetryCase>,
    pub shadows: Vec<ShadowCase>,
    pub traces: Vec<TraceCase>,
}
#[derive(Deserialize)]
pub struct AssessmentCase {
    pub total: u64,
    pub completed: u64,
    pub reached: u64,
    pub output: TrappedAssessment,
}
#[derive(Deserialize)]
pub struct OracleTiming {
    pub warm_s: f64,
    pub measure_s: f64,
}
#[derive(Clone, Deserialize, Serialize)]
#[serde(untagged)]
pub enum CellOracleOutcome {
    Measured(Box<CellMeasurements>),
    Failed(OracleFailure),
}
#[derive(Clone, Deserialize, Serialize)]
pub struct OracleFailure {
    pub error: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub attempts: Option<Vec<Retry>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub shadow_iterations: Option<Vec<ShadowIteration>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub overlap: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub particle_steps: Option<u64>,
}
#[derive(Deserialize)]
pub struct CellCase {
    pub name: String,
    pub config: SimulationConfig,
    pub timing: OracleTiming,
    pub output: CellOracleOutcome,
}
#[derive(Deserialize)]
pub struct RetryCase {
    pub name: String,
    pub config: SimulationConfig,
    pub inputs: Vec<CellOracleOutcome>,
    pub seen_dt: Vec<f64>,
    pub output: CellOracleOutcome,
}
#[derive(Deserialize)]
pub struct ShadowCase {
    pub name: String,
    pub config: SimulationConfig,
    pub inputs: Vec<CellOracleOutcome>,
    pub seen_configs: Vec<SimulationConfig>,
    pub output: CellOracleOutcome,
}
#[derive(Deserialize)]
pub struct TraceCase {
    pub name: String,
    pub config: SimulationConfig,
    pub samples: Vec<OverflowSample>,
    pub wall_limit_s: f64,
    pub output: TrappedAssessment,
}
pub fn decode_cell_oracle(text: &str) -> Result<CellOracle, DataError> {
    let json: serde_json::Value =
        serde_json::from_str(text).map_err(|e| DataError::new("cell json", e.to_string()))?;
    if json["schema"] != "solar-wind-cell-oracle/1" {
        return Err(DataError::new("schema", "unsupported cell oracle"));
    }
    for case in json["cells"]
        .as_array()
        .ok_or_else(|| DataError::new("cells", "expected array"))?
    {
        if case["output"].get("error").is_none() {
            for key in [
                "field_model",
                "measurement_kind",
                "reconnection_entry",
                "planet_field_enabled",
                "shadow_pressure_enabled",
            ] {
                if case["output"][key] != case["config"][key] {
                    return Err(DataError::new(
                        key,
                        "cell condition label differs from its input",
                    ));
                }
            }
        }
    }
    super::wire::decode(&json, "cell oracle")
}
/// Exact scientific codec for cell policy/measurement comparison and downstream I/O.
pub fn encode_cell_value<T: Serialize>(value: &T) -> Result<serde_json::Value, DataError> {
    super::wire::encode(value)
}
#[derive(Deserialize)]
pub struct CellEntryOracle {
    pub summaries: Vec<EntrySummaryCase>,
    pub reductions: Vec<EntryReductionCase>,
}
#[derive(Deserialize)]
pub struct EntrySummaryCase {
    pub name: String,
    pub events: Vec<EntryEvent>,
    pub exposure: f64,
    pub shell: f64,
    pub output: EntrySummary,
}
#[derive(Deserialize)]
pub struct EntryReductionCase {
    pub name: String,
    pub off: EntrySummary,
    pub on: EntrySummary,
    pub output: EntryReductionOutput,
}
#[derive(Serialize, Deserialize)]
pub struct EntryReductionOutput {
    pub off_entry_ratio: f64,
    pub on_entry_ratio: f64,
    pub eta_entry_pct: f64,
    pub eta_entry_weight_pct: f64,
    pub entry_region_reductions: std::collections::BTreeMap<RegionName, RegionReduction>,
}
pub fn decode_cell_entry_oracle(text: &str) -> Result<CellEntryOracle, DataError> {
    let mut value: serde_json::Value =
        serde_json::from_str(text).map_err(|e| DataError::new("entry json", e.to_string()))?;
    if value["schema"] != "solar-wind-cell-entry/1" {
        return Err(DataError::new("schema", "unsupported entry fixture"));
    }
    value.as_object_mut().unwrap().remove("schema");
    super::wire::decode(&value, "entry oracle")
}
