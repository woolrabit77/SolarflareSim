use serde::{Deserialize, Serialize};
use sim_core::*;

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Draw {
    pub particle: Particle,
    pub accepted: bool,
    pub before: RngState,
    pub after: RngState,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Observation {
    pub input: Particle,
    pub output: StepOutcome,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Frame {
    pub before: RngState,
    pub draws: Vec<Draw>,
    pub outcomes: Vec<Observation>,
    pub ok: bool,
    pub error: String,
    pub state: BranchState,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Scenario {
    pub name: String,
    pub config: SimulationConfig,
    pub initial_draws: Vec<Draw>,
    pub initial: BranchState,
    pub frames: Vec<Frame>,
    pub constants: Vec<f64>,
    pub batch_particle: Vec<f64>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Oracle {
    pub schema: String,
    pub godot: String,
    pub cases: Vec<Scenario>,
    pub paired: SimulationState,
    pub experiment: ExperimentCheckpoint,
}
