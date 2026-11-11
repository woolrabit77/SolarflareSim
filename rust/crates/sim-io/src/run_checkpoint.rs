//! Self-contained, checksummed, immutable simulation checkpoints.
use crate::wire;
use serde_json::{json, Value};
use sha2::{Digest, Sha256};
use sim_core::{
    paired::{PairedCheckpoint, PairedRun},
    DataError,
};
use std::{
    fs::{self, OpenOptions},
    io::Write,
    path::Path,
    sync::atomic::{AtomicU64, Ordering},
};
const SCHEMA: &str = "solar-wind-run-checkpoint/1";
static SEQUENCE: AtomicU64 = AtomicU64::new(0);
fn digest(payload: &Value) -> Result<String, DataError> {
    let bytes =
        serde_json::to_vec(payload).map_err(|e| DataError::new("payload", e.to_string()))?;
    Ok(format!("{:x}", Sha256::digest(bytes)))
}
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
    let file =
        std::fs::File::open(path).map_err(|e| DataError::new("checkpoint.open", e.to_string()))?;
    if file
        .metadata()
        .map_err(|e| DataError::new("checkpoint.metadata", e.to_string()))?
        .len()
        > 268435456
    {
        return Err(DataError::new("checkpoint", "file exceeds 256 MiB"));
    }
    use std::io::Read;
    let mut data = Vec::new();
    file.take(268435457)
        .read_to_end(&mut data)
        .map_err(|e| DataError::new("checkpoint.read", e.to_string()))?;
    if data.len() > 268435456 {
        return Err(DataError::new("checkpoint", "file exceeds 256 MiB"));
    }
    let json = serde_json::from_slice(&data)
        .map_err(|e| DataError::new("checkpoint.json", e.to_string()))?;
    decode_run_checkpoint(&json)
}
/// Publish a complete new file. Existing checkpoints always remain intact.
pub fn save_run_checkpoint(path: &Path, checkpoint: &PairedCheckpoint) -> Result<(), DataError> {
    let envelope = encode_run_checkpoint(checkpoint)?;
    let bytes = serde_json::to_vec(&envelope)
        .map_err(|e| DataError::new("checkpoint.encode", e.to_string()))?;
    if bytes.len() > 268435456 {
        return Err(DataError::new("checkpoint", "file exceeds 256 MiB"));
    }
    let name = path
        .file_name()
        .ok_or_else(|| DataError::new("checkpoint.path", "expected file name"))?
        .to_string_lossy();
    let temp = path.with_file_name(format!(
        ".{}.{}-{}.tmp",
        name,
        std::process::id(),
        SEQUENCE.fetch_add(1, Ordering::Relaxed)
    ));
    let mut file = OpenOptions::new()
        .write(true)
        .create_new(true)
        .open(&temp)
        .map_err(|e| DataError::new("checkpoint.temp", e.to_string()))?;
    let result = (|| {
        file.write_all(&bytes)?;
        file.sync_all()?;
        drop(file);
        // Creating a hard link atomically publishes the completed inode and fails if the destination exists.
        fs::hard_link(&temp, path)
    })();
    let _ = fs::remove_file(&temp);
    result.map_err(|e| DataError::new("checkpoint.publish", e.to_string()))
}
