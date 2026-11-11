use serde::Deserialize;
use sim_core::{DataError, SatellitePatch, SimulationState};
#[derive(Deserialize)]
pub struct PairedOracle {
    pub schema: String,
    pub godot: String,
    pub godot_restart_exact: bool,
    pub cases: Vec<PairedCase>,
}
#[derive(Deserialize)]
pub struct PairedCase {
    pub name: String,
    pub fresh: bool,
    pub initial: SimulationState,
    pub frames: Vec<PairedFrame>,
}
#[derive(Deserialize)]
pub struct PairedFrame {
    pub action: PairedAction,
    pub ok: bool,
    pub error: String,
    pub state: SimulationState,
}
#[derive(Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case", deny_unknown_fields)]
pub enum PairedAction {
    Step { count: u64 },
    Measurement { epoch: f64 },
    Patch { patch: SatellitePatch },
    Transit { target: f64 },
}
pub fn decode_paired_oracle(text: &str) -> Result<PairedOracle, DataError> {
    let json: serde_json::Value =
        serde_json::from_str(text).map_err(|e| DataError::new("paired json", e.to_string()))?;
    if json["schema"] != "solar-wind-paired-oracle/1" {
        return Err(DataError::new("schema", "unsupported paired oracle"));
    }
    let oracle: PairedOracle = super::wire::decode(&json, "paired oracle")?;
    for case in &oracle.cases {
        case.initial.validate()?;
        for frame in &case.frames {
            frame.state.validate()?;
        }
    }
    Ok(oracle)
}
