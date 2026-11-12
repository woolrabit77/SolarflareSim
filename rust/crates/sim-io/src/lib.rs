//! Legacy data boundary.
mod checkpoint_file;
mod experiment_checkpoint;
/// Decoders for frozen Godot oracle fixtures. Test support, not product API.
#[cfg(feature = "oracle")]
mod fixtures;
pub mod native;
mod omni_io;
mod projector_io;
mod run_checkpoint;
mod wire;
pub use experiment_checkpoint::*;
#[cfg(feature = "oracle")]
pub use fixtures::*;
pub use omni_io::*;
pub use projector_io::*;
pub use run_checkpoint::*;
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use sim_core::*;

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ImportProvenance {
    pub input_sha256: String,
    pub godot_hash: String,
    pub selection: String,
}
#[derive(Clone, Debug)]
pub struct Imported<T> {
    pub data: T,
    pub provenance: ImportProvenance,
}
pub fn decode_imported_state(j: &Value) -> Result<Imported<SimulationState>, DataError> {
    Ok(Imported {
        data: decode_checkpoint(j)?,
        provenance: serde_json::from_value(j["provenance"].clone())
            .map_err(|e| DataError::new("provenance", e.to_string()))?,
    })
}
pub fn encode_imported_state(x: &Imported<SimulationState>) -> Result<Value, DataError> {
    let mut j = encode_checkpoint(&x.data)?;
    j["provenance"] = serde_json::to_value(&x.provenance)
        .map_err(|e| DataError::new("provenance", e.to_string()))?;
    Ok(j)
}
pub fn decode_imported_experiment(j: &Value) -> Result<Imported<ExperimentCheckpoint>, DataError> {
    Ok(Imported {
        data: decode_experiment(j)?,
        provenance: serde_json::from_value(j["provenance"].clone())
            .map_err(|e| DataError::new("provenance", e.to_string()))?,
    })
}
pub fn encode_imported_experiment(x: &Imported<ExperimentCheckpoint>) -> Result<Value, DataError> {
    let mut j = encode_experiment(&x.data)?;
    j["provenance"] = serde_json::to_value(&x.provenance)
        .map_err(|e| DataError::new("provenance", e.to_string()))?;
    Ok(j)
}

fn schema(j: &Value, expected: &str) -> Result<(), DataError> {
    if j.get("schema").and_then(Value::as_str) == Some(expected) {
        Ok(())
    } else {
        Err(DataError::new("schema", format!("expected {expected}")))
    }
}
pub fn encode_checkpoint(state: &SimulationState) -> Result<Value, DataError> {
    state.validate()?;
    Ok(json!({"schema":"solar-wind-state/1","state":wire::encode(state)?}))
}
pub fn decode_checkpoint(j: &Value) -> Result<SimulationState, DataError> {
    schema(j, "solar-wind-state/1")?;
    let state: SimulationState = wire::decode(&j["state"], "state")?;
    state.validate()?;
    Ok(state)
}
pub fn encode_experiment(e: &ExperimentCheckpoint) -> Result<Value, DataError> {
    e.validate()?;
    Ok(json!({"schema":"solar-wind-cells/1","checkpoint":wire::encode(e)?}))
}
pub fn decode_experiment(j: &Value) -> Result<ExperimentCheckpoint, DataError> {
    schema(j, "solar-wind-cells/1")?;
    let e: ExperimentCheckpoint = wire::decode(&j["checkpoint"], "checkpoint")?;
    e.validate()?;
    Ok(e)
}
/// The legacy defaults here deliberately mirror Config.migrate, which predates solar launch.
pub fn decode_legacy_config(mut value: Value) -> Result<SimulationConfig, DataError> {
    let obj = value
        .as_object_mut()
        .ok_or_else(|| DataError::new("config", "expected object"))?;
    for (key, default) in [
        ("field_model", json!("vacuum")),
        ("measurement_kind", json!("gate")),
        ("reconnection_entry", json!("off")),
        ("source_mode", json!("Local boundary")),
        ("start_at_arrival", json!(false)),
        ("compute_backend", json!("GDScript")),
        ("planet_field_enabled", json!(true)),
        ("satellite_enabled", json!(true)),
        ("satellite_absorbing", json!(false)),
        ("experiment_mode", json!(false)),
        ("pressure_probe_enabled", json!(false)),
        ("shadow_pressure_enabled", json!(false)),
        ("pressure_probe_x_m", json!("f:0000000000000000")),
        ("pressure_probe_halfheight_m", json!("f:0000000000000000")),
    ] {
        obj.entry(key).or_insert(default);
    }
    let c: SimulationConfig = wire::decode(&value, "config")?;
    c.validate()?;
    Ok(c)
}
