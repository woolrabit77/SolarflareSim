use super::*;

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub enum ParticleSpecies {
    #[serde(rename = "Protons")]
    Protons,
    #[serde(rename = "Electrons")]
    Electrons,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Particle {
    pub born_time_s: f64,
    pub charge: f64,
    pub id: u64,
    pub initial_v: Vector3,
    pub kind: ParticleSpecies,
    pub mass: f64,
    pub measured: bool,
    pub p: Vector3,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub source_y_m: Option<f64>,
    pub v: Vector3,
    pub weight: f64,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub entry_shell_seen: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub entry_boundary_seen: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub entry_exposure_seen: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub entry_boundary_theta_deg: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub entry_boundary_bn_ratio: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub entry_boundary_vz_fraction: Option<f64>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct EntryEvent {
    pub latitude_deg: f64,
    pub day: bool,
    pub weight: f64,
    pub boundary_theta_deg: Option<f64>,
    pub boundary_bn_ratio: Option<f64>,
    pub boundary_vz_fraction: Option<f64>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct OverflowSample {
    pub time_s: f64,
    pub particle: Particle,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct MeasurementState {
    pub crossings: u64,
    pub deflection_sum: f64,
    pub energy_j: f64,
    pub entry_events: Vec<EntryEvent>,
    pub entry_exposure_tracers: u64,
    pub entry_exposure_weight: f64,
    pub entry_shell_weight: f64,
    pub impact_points: Vec<[f64; 2]>,
    pub impacts: u64,
    pub latitude_energy: [f64; 18],
    pub latitude_number: [f64; 18],
    pub latitude_samples: [u32; 18],
    pub max_gyro: f64,
    pub measured_area_time: f64,
    pub measured_energy_sq: f64,
    pub measured_number_sq: f64,
    pub measurement_epoch_s: f64,
    pub number: f64,
    pub overflow_retired: u64,
    pub pressure_probe_crossings: u64,
    pub pressure_probe_momentum: f64,
    pub pressure_probe_number: f64,
    pub satellite_boundary_overflows: u64,
    pub satellite_boundary_unmeasured_overflows: u64,
    pub satellite_impacts: u64,
    pub satellite_overflow_samples: Vec<OverflowSample>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct BranchState {
    pub compute_backend_actual: String,
    pub emission_remainder: f64,
    pub expired_tracers: u64,
    pub injected: u64,
    pub next_id: u64,
    pub particles: Vec<Particle>,
    pub rng_state: RngState,
    pub time_s: f64,
    #[serde(flatten)]
    pub measurement: MeasurementState,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct LiveEvent {
    pub time_s: f64,
    pub measurement_epoch_s: f64,
    pub step_index: u64,
    pub patch: SatellitePatch,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct SimulationState {
    pub config: SimulationConfig,
    pub fixed_domain: Domain,
    pub off: BranchState,
    pub on: BranchState,
    pub step_index: u64,
    pub analytical_segments: u64,
    pub live_events: Vec<LiveEvent>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct SimulationCheckpoint {
    pub schema: String,
    pub state: SimulationState,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct DisplaySnapshot {
    pub revision: u64,
    pub step_index: u64,
    pub time_s: f64,
    pub off_positions_m: Vec<[f64; 2]>,
    pub on_positions_m: Vec<[f64; 2]>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ParticleAdvance {
    pub alive: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub overflow: Option<bool>,
    pub count: u64,
    pub deflection: f64,
    pub elapsed: f64,
    pub energy: f64,
    pub entry_event: CrossingEvent,
    pub exposure_event: bool,
    pub gyro: f64,
    pub hit: bool,
    pub number: f64,
    pub particle: Particle,
    pub probe_count: u64,
    pub probe_momentum: f64,
    pub probe_number: f64,
    pub satellite_hit: bool,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct NoEvent {}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(untagged)]
pub enum CrossingEvent {
    Recorded(EntryEvent),
    None(NoEvent),
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct SimulationError {
    pub error: String,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(untagged)]
pub enum StepOutcome {
    Advanced(ParticleAdvance),
    Failed(SimulationError),
}
