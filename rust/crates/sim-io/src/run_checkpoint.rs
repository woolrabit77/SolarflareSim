//! Self-contained, checksummed, immutable simulation checkpoints.
use crate::checkpoint_file::{digest, load_json, publish_json};
use crate::wire;
use serde_json::{json, Value};
use sim_core::{
    paired::{PairedCheckpoint, PairedRun},
    DataError,
};
use std::path::Path;
const SCHEMA: &str = "solar-wind-run-checkpoint/1";
pub fn encode_run_checkpoint(c: &PairedCheckpoint) -> Result<Value, DataError> {
    PairedRun::restore(c.clone())?;
    let payload = wire::encode(c)?;
    Ok(json!({"schema":SCHEMA,"sha256":digest(&payload)?,"payload":payload}))
}
pub fn decode_run_checkpoint(value: &Value) -> Result<PairedCheckpoint, DataError> {
    let obj = value
        .as_object()
        .ok_or_else(|| DataError::new("checkpoint", "expected object"))?;
    if obj.len() != 3 || value["schema"] != SCHEMA {
        return Err(DataError::new("schema", "unsupported run checkpoint"));
    }
    if value["sha256"].as_str() != Some(&digest(&value["payload"])?) {
        return Err(DataError::new("sha256", "checkpoint checksum mismatch"));
    }
    let checkpoint: PairedCheckpoint = wire::decode(&value["payload"], "checkpoint")?;
    PairedRun::restore(checkpoint.clone())?;
    Ok(checkpoint)
}
pub fn load_run_checkpoint(path: &Path) -> Result<PairedCheckpoint, DataError> {
    decode_run_checkpoint(&load_json(path)?)
}
/// Publish a complete new file. Existing checkpoints always remain intact.
pub fn save_run_checkpoint(path: &Path, checkpoint: &PairedCheckpoint) -> Result<(), DataError> {
    publish_json(path, &encode_run_checkpoint(checkpoint)?)
}
