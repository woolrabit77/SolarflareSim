mod cell_oracle;
mod field_oracle;
mod oracle;
mod paired_oracle;
mod particle_oracle;
mod plan_oracle;
mod summary_oracle;
pub use cell_oracle::*;
pub use field_oracle::*;
pub use oracle::*;
pub use paired_oracle::*;
pub use particle_oracle::*;
pub use plan_oracle::*;
pub use summary_oracle::*;

use crate::{native, schema, wire};
use serde::Deserialize;
use serde_json::Value;
use sim_core::*;

#[derive(Deserialize)]
pub struct SourceOracle {
    pub config: SimulationConfig,
    pub initial: Vec<Draw>,
    pub frames: Vec<SourceFrame>,
}
#[derive(Deserialize)]
pub struct SourceFrame {
    pub time_s: f64,
    pub draws: Vec<Draw>,
    pub rng_state: RngState,
    pub next_id: u64,
    pub remainder: f64,
}
#[derive(Deserialize)]
pub struct RngOracleSample {
    pub before: RngState,
    pub after_normal: RngState,
    pub after_range: RngState,
    pub normal: f64,
    pub range: f64,
}
pub fn decode_rng_oracle(text: &str) -> Result<Vec<RngOracleSample>, DataError> {
    let j: Value =
        serde_json::from_str(text).map_err(|e| DataError::new("rng json", e.to_string()))?;
    wire::decode(&j, "rng_oracle")
}
pub fn decode_source_oracle(text: &str) -> Result<Vec<SourceOracle>, DataError> {
    let json: Value =
        serde_json::from_str(text).map_err(|e| DataError::new("json", e.to_string()))?;
    wire::decode(&json, "source_oracle")
}
pub fn decode_oracle(text: &str) -> Result<Oracle, DataError> {
    let j: Value = serde_json::from_str(text).map_err(|e| DataError::new("json", e.to_string()))?;
    schema(&j, "solar-wind-oracle/1")?;
    let o: Oracle = wire::decode(&j, "oracle")?;
    o.paired.validate()?;
    o.experiment.validate()?;
    for case in &o.cases {
        case.config.validate()?;
        case.initial.validate()?;
        native::constants(&case.constants)?;
        if !case.batch_particle.is_empty() {
            native::batch_particle(&case.batch_particle)?;
        }
        for d in case
            .initial_draws
            .iter()
            .chain(case.frames.iter().flat_map(|f| &f.draws))
        {
            d.particle.validate()?;
        }
        for f in &case.frames {
            f.state.validate()?;
            for item in &f.outcomes {
                item.input.validate()?;
                if let StepOutcome::Advanced(out) = &item.output {
                    out.particle.validate()?;
                }
            }
        }
    }
    Ok(o)
}
pub fn encode_oracle(o: &Oracle) -> Result<Value, DataError> {
    wire::encode(o)
}
