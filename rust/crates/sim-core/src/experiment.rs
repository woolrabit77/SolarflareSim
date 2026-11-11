use super::*;
use std::collections::BTreeMap;

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ExperimentSpec {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub experiment_kind: Option<u64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub metric_key: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub export_base: Option<String>,
    pub base: SimulationConfig,
    pub geometries: Vec<Geometry>,
    pub distances_m: Vec<f64>,
    pub levels: Vec<String>,
    pub moments: Vec<f64>,
    pub gate_halfheight_r: f64,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub tracers: Option<u64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub target_crossings: Option<u64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub seeds: Option<u64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub target_pct: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub conditions: Option<Vec<Condition>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub event_times: Option<Vec<f64>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub exclude: Option<Vec<Exclusion>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub both_models: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub preview: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub reference_budget_reduced_seeds: Option<bool>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Condition {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub field_model: Option<FieldModel>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub measurement_kind: Option<MeasurementKind>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub planet_field_enabled: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub satellite_absorbing: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub reconnection_entry: Option<Reconnection>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub shadow_pressure_enabled: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub comparison: Option<bool>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Exclusion {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub geometry: Option<Geometry>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub level: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub distance_m: Option<f64>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct TraceEnd {
    pub id: u64,
    pub start_s: f64,
    pub end_s: f64,
    pub outcome: String,
}
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum TraceStopReason {
    Reached,
    SatelliteAbsorption,
    PlanetAbsorption,
    DomainExit,
    InvalidOrigin,
    ResidenceLimit,
    TimeLimit,
    SubstepBudget,
    IntegrationError,
    Cancelled,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct TrappedAssessment {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub stop_reasons: Option<Vec<TraceStopReason>>,
    pub accepted: bool,
    pub completed: u64,
    pub reach_fraction: f64,
    pub reached: u64,
    pub samples: u64,
    pub status: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub dt_s: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub wall_s: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub wall_limit_s: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub max_substeps: Option<u64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub scope: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub outcomes: Option<Vec<TraceEnd>>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Retry {
    pub crossings: u64,
    pub dt_s: f64,
    pub raw_retired: u64,
    pub retired: u64,
    pub retirement_ratio: f64,
    pub satellite_boundary_overflows: u64,
    pub satellite_trapped: u64,
    pub trapped_validation: TrappedAssessment,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub trapped_validation_samples: Option<Vec<OverflowSample>>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct LatitudeBin {
    pub energy_flux_w_m2: f64,
    pub energy_j: f64,
    pub latitude_deg: f64,
    pub number: f64,
    pub particle_flux_m2_s: f64,
    pub samples: u64,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Region {
    pub count: u64,
    pub weight: f64,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct EntrySummary {
    pub events: Vec<EntryEvent>,
    pub exposure_tracers: u64,
    pub exposure_weight: f64,
    pub ratio: f64,
    pub regions: BTreeMap<RegionName, Region>,
    pub shell_tracers: u64,
    pub shell_weight: f64,
}

#[derive(Clone, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum RegionName {
    LowDay,
    LowNight,
    MidDay,
    MidNight,
    PolarDay,
    PolarNight,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ProbeGeometry {
    pub x_m: f64,
    pub halfheight_m: f64,
    pub satellite_tail_inside: bool,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Pressure {
    pub effective_pressure_pa: f64,
    pub momentum_ratio: f64,
    pub number_ratio: f64,
    pub upstream_dynamic_pa: f64,
    pub upstream_thermal_pa: f64,
    pub upstream_magnetic_pa: f64,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ShadowIteration {
    pub index: u64,
    pub r0_m: f64,
    pub proposed_r0_m: f64,
    pub relative_change: f64,
    pub probe: ProbeGeometry,
    pub pressure: Pressure,
    pub off_probe_crossings: u64,
    pub on_probe_crossings: u64,
    pub overflow_retired: u64,
    pub retry_count: u64,
    pub numerically_reliable: bool,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct RegionReduction {
    pub off_weight: f64,
    pub on_weight: f64,
    pub off_ratio: f64,
    pub on_ratio: f64,
    pub eta_pct: f64,
    pub eta_weight_pct: f64,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct CellMeta {
    pub cell_index: u64,
    pub geometry: Geometry,
    pub distance_m: f64,
    pub level: String,
    pub moment: f64,
    pub seed: u64,
    pub seed_index: u64,
    pub expected_seeds: u64,
    pub planet: Planet,
    pub planet_radius_m: f64,
    pub distance_au: f64,
    pub field_model: FieldModel,
    pub measurement_kind: MeasurementKind,
    pub reconnection_entry: Reconnection,
    pub shadow_pressure_enabled: bool,
    pub omni_utc_s: f64,
    pub shue_rp: f64,
    pub planet_field_enabled: bool,
    pub preview: bool,
    pub sample_label: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub comparison: Option<bool>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct CellMeasurements {
    /// Host progress is separate from the legacy scientific row/JSON.
    #[serde(skip)]
    pub execution: CellProgress,
    pub area_time_m2_s: f64,
    pub attempts: Vec<Retry>,
    pub backend: String,
    pub domain_halfheight_r: f64,
    pub eta_disk_particle_pct: f64,
    pub eta_energy_pct: f64,
    pub eta_particle_pct: f64,
    pub eta_surface_energy_pct: f64,
    pub final_dt_s: f64,
    pub measure_s: f64,
    pub measurement_area_m2: f64,
    pub numerical_status: String,
    pub numerically_reliable: bool,
    pub off_crossings: u64,
    pub off_energy_flux_w_m2: f64,
    pub off_energy_j: f64,
    pub off_entry: EntrySummary,
    pub off_impacts: u64,
    pub off_number: f64,
    pub off_number_sq: f64,
    pub off_particle_flux_m2_s: f64,
    pub off_probe_crossings: u64,
    pub off_probe_momentum_flux_pa: f64,
    pub off_probe_number_flux_m2_s: f64,
    pub off_satellite_impacts: u64,
    pub off_standoff_m: f64,
    pub off_surface_energy_flux_w_m2: f64,
    pub off_surface_energy_j: f64,
    pub off_surface_latitudes: [LatitudeBin; 18],
    pub off_surface_samples: u64,
    pub on_area_time_m2_s: f64,
    pub on_crossings: u64,
    pub on_energy_flux_w_m2: f64,
    pub on_energy_j: f64,
    pub on_entry: EntrySummary,
    pub on_impacts: u64,
    pub on_number: f64,
    pub on_number_sq: f64,
    pub on_particle_flux_m2_s: f64,
    pub on_probe_crossings: u64,
    pub on_probe_momentum_flux_pa: f64,
    pub on_probe_number_flux_m2_s: f64,
    pub on_satellite_impacts: u64,
    pub on_standoff_m: f64,
    pub on_surface_energy_flux_w_m2: f64,
    pub on_surface_energy_j: f64,
    pub on_surface_latitudes: [LatitudeBin; 18],
    pub on_surface_samples: u64,
    pub overflow_retired: u64,
    pub overflow_retired_raw: u64,
    pub particle_steps: u64,
    pub retirement_ratio: f64,
    pub retry_count: u64,
    pub satellite_boundary_overflows: u64,
    pub satellite_trapped: u64,
    pub trapped_validation: TrappedAssessment,
    pub trapped_validation_samples: Vec<OverflowSample>,
    pub warm_s: f64,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub wall_s: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub profile_kernel_s: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub standoff_change_m: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub off_entry_ratio: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub on_entry_ratio: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub eta_entry_pct: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub eta_entry_weight_pct: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub off_geo_exposed: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub on_geo_exposed: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub shadow_converged: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub shadow_status: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub shadow_iterations: Option<Vec<ShadowIteration>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub entry_region_reductions: Option<BTreeMap<RegionName, RegionReduction>>,
}
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct CellProgress {
    pub completed_steps: u64,
    pub analytical_segments: u64,
    pub final_time_s: Option<f64>,
    pub particle_steps: u64,
    pub completed_attempts: u64,
    pub completed_shadow_iterations: u64,
    pub retry_history: Vec<Retry>,
    pub shadow_history: Vec<ShadowIteration>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct CompletedCell {
    #[serde(flatten)]
    pub meta: CellMeta,
    #[serde(flatten)]
    pub measurements: CellMeasurements,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct FailedCell {
    #[serde(flatten)]
    pub meta: CellMeta,
    pub error: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub attempts: Option<Vec<Retry>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub shadow_iterations: Option<Vec<ShadowIteration>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub overlap: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub wall_s: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub particle_steps: Option<u64>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(untagged)]
pub enum CellResult {
    Completed(Box<CompletedCell>),
    Failed(Box<FailedCell>),
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ExperimentCheckpoint {
    pub spec: ExperimentSpec,
    pub results: Vec<CellResult>,
    pub total: u64,
    pub sequence: u64,
    pub status: String,
    pub source_sha256: BTreeMap<String, String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub elapsed_s: Option<f64>,
}
