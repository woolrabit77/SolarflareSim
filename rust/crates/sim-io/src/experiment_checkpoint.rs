//! Versioned Rust experiment files, distinct from Godot Variant and particle state files.
use crate::{checkpoint_file::*, wire};
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use sim_core::{experiment_run::*, plan::*, projector::Projector, DataError};
use std::{
    collections::BTreeMap,
    path::{Path, PathBuf},
};
const SCHEMA: &str = "solar-wind-experiment-checkpoint/1";
pub type SourceFingerprints = BTreeMap<String, String>;
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ExperimentIdentity {
    pub source_sha256: SourceFingerprints,
    pub plan_sha256: String,
    pub projector_sha256: String,
}
fn validate_sources(hashes: &SourceFingerprints) -> Result<(), DataError> {
    if hashes.is_empty()
        || hashes.iter().any(|(p, h)| {
            p.is_empty()
                || h.len() != 64
                || !h
                    .bytes()
                    .all(|c| c.is_ascii_digit() || (b'a'..=b'f').contains(&c))
        })
    {
        return Err(DataError::new(
            "source_sha256",
            "expected named lowercase SHA-256 fingerprints",
        ));
    }
    Ok(())
}
/// Hash required files; missing files are errors rather than an 'unavailable' identity.
pub fn fingerprint_files(
    paths: &BTreeMap<String, PathBuf>,
) -> Result<SourceFingerprints, DataError> {
    use sha2::{Digest, Sha256};
    use std::io::Read;
    let mut hashes = BTreeMap::new();
    for (key, path) in paths {
        let mut file = std::fs::File::open(path).map_err(|e| DataError::new(key, e.to_string()))?;
        let mut hash = Sha256::new();
        let mut buffer = [0; 65536];
        loop {
            let n = file
                .read(&mut buffer)
                .map_err(|e| DataError::new(key, e.to_string()))?;
            if n == 0 {
                break;
            }
            hash.update(&buffer[..n]);
        }
        hashes.insert(key.clone(), format!("{:x}", hash.finalize()));
    }
    validate_sources(&hashes)?;
    Ok(hashes)
}
pub fn experiment_identity(
    plan: &ExperimentPlan,
    projector: &Option<Projector>,
    source_sha256: SourceFingerprints,
) -> Result<ExperimentIdentity, DataError> {
    validate_sources(&source_sha256)?;
    if let Some(p) = projector {
        p.validate()?;
    }
    Ok(ExperimentIdentity {
        source_sha256,
        plan_sha256: digest(&wire::encode(plan)?)?,
        projector_sha256: digest(&wire::encode(projector)?)?,
    })
}
#[derive(Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
struct Archive {
    identity: ExperimentIdentity,
    snapshot: ExperimentSnapshot,
}
pub struct LoadedExperiment {
    pub run: ExperimentRun,
    pub sequence: u64,
    pub next_sequence: u64,
    pub elapsed_s: f64,
    pub saved_status: ExperimentStatus,
}
pub fn encode_experiment_checkpoint(
    snapshot: &ExperimentSnapshot,
    hashes: &SourceFingerprints,
) -> Result<Value, DataError> {
    let run = ExperimentRun::restore(snapshot.clone())?;
    let identity = experiment_identity(run.plan(), &snapshot.projector, hashes.clone())?;
    let payload = wire::encode(&Archive {
        identity,
        snapshot: snapshot.clone(),
    })?;
    Ok(json!({"schema":SCHEMA,"sha256":digest(&payload)?,"payload":payload}))
}
pub fn decode_experiment_checkpoint(
    value: &Value,
    expected: &ExperimentIdentity,
) -> Result<LoadedExperiment, DataError> {
    let obj = value
        .as_object()
        .ok_or_else(|| DataError::new("experiment", "expected object"))?;
    if obj.len() != 3 || value["schema"] != SCHEMA {
        return Err(DataError::new(
            "schema",
            "unsupported experiment checkpoint",
        ));
    }
    if value["sha256"].as_str() != Some(&digest(&value["payload"])?) {
        return Err(DataError::new("sha256", "experiment checksum mismatch"));
    }
    let archive: Archive = wire::decode(&value["payload"], "experiment")?;
    if &archive.identity != expected {
        return Err(DataError::new(
            "identity",
            "current source, input plan or projector fingerprint differs",
        ));
    }
    let s = archive.snapshot;
    let run = ExperimentRun::restore(s.clone())?;
    if experiment_identity(run.plan(), &s.projector, archive.identity.source_sha256)? != *expected {
        return Err(DataError::new(
            "plan_sha256",
            "stored inputs do not reproduce the expected plan/projector",
        ));
    }
    let next_sequence = s
        .sequence
        .checked_add(1)
        .filter(|v| *v <= i64::MAX as u64)
        .ok_or_else(|| DataError::new("sequence", "checkpoint sequence exhausted"))?;
    Ok(LoadedExperiment {
        run,
        sequence: s.sequence,
        next_sequence,
        elapsed_s: s.elapsed_s,
        saved_status: s.status,
    })
}
/// Publish a new numbered file. A collision leaves both the previous file and run unchanged.
pub fn save_experiment_checkpoint(
    base: &Path,
    snapshot: &ExperimentSnapshot,
    hashes: &SourceFingerprints,
) -> Result<PathBuf, DataError> {
    let name = base
        .file_name()
        .ok_or_else(|| DataError::new("checkpoint.path", "expected base file name"))?;
    let mut filename = name.to_os_string();
    filename.push(format!("-{:08}.json", snapshot.sequence));
    let path = base.with_file_name(filename);
    let envelope = encode_experiment_checkpoint(snapshot, hashes)?;
    publish_json(&path, &envelope)?;
    Ok(path)
}
pub fn load_experiment_checkpoint(
    path: &Path,
    expected: &ExperimentIdentity,
) -> Result<LoadedExperiment, DataError> {
    let loaded = decode_experiment_checkpoint(&load_json(path)?, expected)?;
    let suffix = format!("-{:08}.json", loaded.sequence);
    if !path
        .file_name()
        .is_some_and(|name| name.to_string_lossy().ends_with(&suffix))
    {
        return Err(DataError::new(
            "sequence",
            "checkpoint file name and sequence differ",
        ));
    }
    Ok(loaded)
}
