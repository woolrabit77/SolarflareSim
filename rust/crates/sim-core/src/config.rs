use serde::{Deserialize, Serialize};

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub enum SourceMode {
    #[serde(rename = "Solar launch")]
    SolarLaunch,
    #[serde(rename = "Local boundary")]
    LocalBoundary,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub enum FieldModel {
    #[serde(rename = "vacuum")]
    Vacuum,
    #[serde(rename = "confined")]
    Confined,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub enum Population {
    #[serde(rename = "Protons")]
    Protons,
    #[serde(rename = "Electrons")]
    Electrons,
    #[serde(rename = "Both")]
    Both,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub enum MeasurementKind {
    #[serde(rename = "gate")]
    Gate,
    #[serde(rename = "planet_disk")]
    PlanetDisk,
    #[serde(rename = "planet_exposure")]
    PlanetExposure,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub enum Geometry {
    #[serde(rename = "Dipole")]
    Dipole,
    #[serde(rename = "Toroidal")]
    Toroidal,
    #[serde(rename = "Multipole")]
    Multipole,
    #[serde(rename = "Custom")]
    Custom,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub enum Placement {
    #[serde(rename = "Fixed axis")]
    FixedAxis,
    #[serde(rename = "L1 region")]
    L1Region,
    #[serde(rename = "GEO orbit")]
    GEOOrbit,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub enum Planet {
    #[serde(rename = "Mercury")]
    Mercury,
    #[serde(rename = "Venus")]
    Venus,
    #[serde(rename = "Earth")]
    Earth,
    #[serde(rename = "Mars")]
    Mars,
    #[serde(rename = "Jupiter")]
    Jupiter,
    #[serde(rename = "Saturn")]
    Saturn,
    #[serde(rename = "Uranus")]
    Uranus,
    #[serde(rename = "Neptune")]
    Neptune,
    #[serde(rename = "Custom")]
    Custom,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub enum Reconnection {
    #[serde(rename = "off")]
    Off,
    #[serde(rename = "literature")]
    Literature,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub enum Backend {
    #[serde(rename = "Auto")]
    Auto,
    #[serde(rename = "CUDA GPU")]
    CUDAGPU,
    #[serde(rename = "Native CPU")]
    NativeCPU,
    #[serde(rename = "GDScript")]
    GDScript,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub enum OverflowPolicy {
    #[serde(rename = "error")]
    Error,
    #[serde(rename = "retire")]
    Retire,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct CustomSource {
    pub x_m: f64,
    pub y_m: f64,
    pub radius_m: f64,
    pub moment_am2: f64,
    pub angle_deg: f64,
    pub elevation_deg: f64,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct PhysicsConfig {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub comparison: Option<bool>,
    pub custom_sources: Vec<CustomSource>,
    pub density_1au_m3: f64,
    pub distance_au: f64,
    pub domain_downstream_r: f64,
    pub domain_halfheight_r: f64,
    pub domain_upstream_r: f64,
    pub electron_temperature_1au_k: f64,
    pub field_model: FieldModel,
    pub geometry: Geometry,
    pub imf_1au_t: f64,
    pub imf_angle_deg: f64,
    pub imf_elevation_deg: f64,
    pub ion_charge_c: f64,
    pub ion_mass_kg: f64,
    pub mass_kg: f64,
    pub measurement_halfheight_r: f64,
    pub measurement_kind: MeasurementKind,
    pub measurement_x_r: f64,
    pub orbit_phase_deg: f64,
    pub placement: Placement,
    pub planet: Planet,
    pub planet_angle_deg: f64,
    pub planet_b_t: f64,
    pub planet_elevation_deg: f64,
    pub planet_field_enabled: bool,
    pub pressure_probe_enabled: bool,
    pub pressure_probe_halfheight_m: f64,
    pub pressure_probe_x_m: f64,
    pub radius_m: f64,
    pub reconnection_entry: Reconnection,
    pub sat_ampere_turns: f64,
    pub sat_angle_deg: f64,
    pub sat_distance_m: f64,
    pub sat_elevation_deg: f64,
    pub sat_moment_am2: f64,
    pub sat_radius_m: f64,
    pub sat_y_m: f64,
    pub satellite_absorbing: bool,
    pub satellite_enabled: bool,
    pub shadow_pressure_enabled: bool,
    pub shield_on: bool,
    pub source_mode: SourceMode,
    pub species: Population,
    pub speed_m_s: f64,
    pub start_at_arrival: bool,
    pub storm_b_factor: f64,
    pub storm_density_factor: f64,
    pub storm_duration_s: f64,
    pub storm_enabled: bool,
    pub storm_imf_angle_deg: f64,
    pub storm_speed_m_s: f64,
    pub storm_start_s: f64,
    pub storm_temperature_factor: f64,
    pub temperature_1au_k: f64,
    pub wind_angle_deg: f64,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub planet_effective_pressure_pa: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub omni_selected_utc_s: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub omni_utc_s: Option<f64>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct NumericalConfig {
    pub dt_s: f64,
    pub experiment_mode: bool,
    pub gyro_limit_rad: f64,
    pub max_substeps: u64,
    pub seed: u64,
    pub tracers: u64,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub substep_overflow: Option<OverflowPolicy>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub collect_trapped_candidates: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub validate_trapped_candidates: Option<bool>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct ExecutionConfig {
    pub compute_backend: Backend,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub profile_multi: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub batch_native_enabled: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub batch_discard_on_error: Option<bool>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct SimulationConfig {
    #[serde(flatten)]
    pub physics: PhysicsConfig,
    #[serde(flatten)]
    pub numerical: NumericalConfig,
    #[serde(flatten)]
    pub execution: ExecutionConfig,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Domain {
    pub xmin: f64,
    pub xmax: f64,
    pub height: f64,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct SatellitePatch {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub planet_field_enabled: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub satellite_enabled: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub sat_distance_m: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub sat_y_m: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub sat_radius_m: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub sat_moment_am2: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub sat_angle_deg: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub sat_elevation_deg: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub sat_ampere_turns: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub geometry: Option<Geometry>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub placement: Option<Placement>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub orbit_phase_deg: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub custom_sources: Option<Vec<CustomSource>>,
}
