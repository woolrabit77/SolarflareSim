use serde::Deserialize;
use sim_core::{omni::OmniRow, plan::PlannedCell, *};
#[derive(Deserialize)]
pub struct PlanOracle {
    pub schema: String,
    pub godot: String,
    pub observations: Vec<OmniRow>,
    pub cases: Vec<PlanCase>,
    pub actual_results: Vec<CellResult>,
}
#[derive(Deserialize)]
pub struct PlanCase {
    pub name: String,
    pub spec: ExperimentSpec,
    pub cells: Vec<PlannedCell>,
}
pub fn decode_plan_oracle(text: &str) -> Result<PlanOracle, DataError> {
    let value =
        serde_json::from_str(text).map_err(|e| DataError::new("plan.json", e.to_string()))?;
    crate::wire::decode(&value, "plan.oracle")
}
#[derive(Deserialize)]
pub struct PlanSummaryOracle { pub cases:Vec<crate::SummaryCase> }
pub fn decode_plan_summary_oracle(text:&str)->Result<PlanSummaryOracle,DataError>{
    let value=serde_json::from_str(text).map_err(|e|DataError::new("plan.summary.json",e.to_string()))?;
    crate::wire::decode(&value,"plan.summary.oracle")
}
