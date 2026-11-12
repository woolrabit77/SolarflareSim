//! Engine-independent simulation data.
pub mod cell;
mod cell_metrics;
pub mod cell_shadow;
pub mod confined;
pub mod em;
pub mod fields;
pub mod injection;
pub mod omni;
pub mod paired;
pub mod particle;
pub mod plan;
pub mod projector;
pub mod rng;
pub mod scaling;
pub mod solar;
pub mod summary;
use serde::{Deserialize, Serialize};
mod config;
pub mod entry_assessment;
mod experiment;
pub mod experiment_run;
mod integer;
mod state;
mod summary_types;
mod validate;
pub use config::*;
pub use experiment::*;
pub use state::*;
pub use validate::*;

/// Cartesian xyz in the planet frame. Physical positions have z = 0.
pub type Vector3 = [f64; 3];

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(try_from = "String", into = "String")]
pub struct RngState(pub i64);

impl TryFrom<String> for RngState {
    type Error = std::num::ParseIntError;
    fn try_from(value: String) -> Result<Self, Self::Error> {
        value.parse().map(Self)
    }
}
impl From<RngState> for String {
    fn from(value: RngState) -> String {
        value.0.to_string()
    }
}
