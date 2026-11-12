use serde::Deserialize;
use sim_core::{
    omni::{OmniData, OmniFlags, OmniRow},
    DataError,
};
#[derive(Deserialize)]
struct OmniDataset {
    schema: String,
    kind: String,
    rows: Vec<serde_json::Value>,
}
pub fn decode_omni_dataset(text: &str) -> Result<OmniData, DataError> {
    let data: OmniDataset =
        serde_json::from_str(text).map_err(|e| DataError::new("omni.json", e.to_string()))?;
    if data.schema != "solar-wind-research/1" || data.kind != "observations" {
        return Err(DataError::new(
            "omni.schema",
            "expected retained observation dataset",
        ));
    }
    let mut rows = vec![];
    for raw in data.rows {
        let flags: OmniFlags = serde_json::from_value(raw.clone())
            .map_err(|e| DataError::new("omni.flags", e.to_string()))?;
        // Rejected observations retain null missing-value markers in the original file.
        // Examine their quality first; never deserialize null physical values as zero.
        if flags.is_valid() {
            let row: OmniRow = serde_json::from_value(raw)
                .map_err(|e| DataError::new("omni.row", e.to_string()))?;
            rows.push(row);
        }
    }
    OmniData::new(rows)
}
