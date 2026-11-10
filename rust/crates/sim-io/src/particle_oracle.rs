use serde::Deserialize;
use sim_core::{
    particle::ParticleEvent, DataError, Domain, Particle, SimulationConfig, StepOutcome,
};
#[derive(Deserialize)]
pub struct ParticleOracle {
    pub schema: String,
    pub godot: String,
    pub cases: Vec<ParticleCase>,
    pub residence: Vec<ResidenceCase>,
}
#[derive(Deserialize)]
pub struct ParticleCase {
    pub reverse_frames: Vec<usize>,
    pub name: String,
    pub config: SimulationConfig,
    pub shield: bool,
    pub domain: Domain,
    pub frames: Vec<ParticleFrame>,
}
#[derive(Deserialize)]
pub struct ParticleFrame {
    pub input: Particle,
    pub time_s: f64,
    pub dt: f64,
    pub output: StepOutcome,
    pub events: Vec<ParticleEvent>,
    pub substeps: Vec<f64>,
    pub retries: Vec<u64>,
    pub inside_satellite: bool,
}
#[derive(Deserialize)]
pub struct ResidenceCase {
    pub config: SimulationConfig,
    pub domain: Domain,
    pub particle: Particle,
    pub time_s: f64,
    pub expired: bool,
}
pub fn decode_particle_oracle(text: &str) -> Result<ParticleOracle, DataError> {
    let j: serde_json::Value =
        serde_json::from_str(text).map_err(|e| DataError::new("particle json", e.to_string()))?;
    if j["schema"] != "solar-wind-particle/1" {
        return Err(DataError::new("schema", "unsupported particle oracle"));
    }
    super::wire::decode(&j, "particle_oracle")
}
