//! Shared bounded reads and immutable atomic publication for checkpoint files.
use serde_json::Value;
use sha2::{Digest, Sha256};
use sim_core::DataError;
use std::{
    fs::{self, OpenOptions},
    io::Write,
    path::Path,
    sync::atomic::{AtomicU64, Ordering},
};
static SEQUENCE: AtomicU64 = AtomicU64::new(0);
pub(crate) fn digest(payload: &Value) -> Result<String, DataError> {
    let bytes =
        serde_json::to_vec(payload).map_err(|e| DataError::new("payload", e.to_string()))?;
    Ok(format!("{:x}", Sha256::digest(bytes)))
}
pub(crate) fn load_json(path: &Path) -> Result<Value, DataError> {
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
    Ok(json)
}
pub(crate) fn publish_json(path: &Path, envelope: &Value) -> Result<(), DataError> {
    let bytes = serde_json::to_vec(envelope)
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
