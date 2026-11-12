use crate::*;
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum Metric {
    #[serde(rename = "eta_particle_pct")]
    Particle,
    #[serde(rename = "eta_energy_pct")]
    Energy,
    #[serde(rename = "eta_disk_particle_pct")]
    DiskParticle,
    #[serde(rename = "eta_surface_energy_pct")]
    SurfaceEnergy,
    #[serde(rename = "eta_entry_pct")]
    Entry,
    #[serde(rename = "eta_entry_weight_pct")]
    EntryWeight,
}
fn earth() -> Planet {
    Planet::Earth
}
fn radius() -> f64 {
    6371000.0
}
fn one_float() -> f64 {
    1.0
}
fn one() -> u64 {
    1
}
fn vacuum() -> FieldModel {
    FieldModel::Vacuum
}
fn gate() -> MeasurementKind {
    MeasurementKind::Gate
}
fn off() -> Reconnection {
    Reconnection::Off
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct SummaryCondition {
    pub geometry: Geometry,
    pub distance_m: f64,
    pub level: String,
    #[serde(default = "earth")]
    pub planet: Planet,
    #[serde(default = "radius")]
    pub planet_radius_m: f64,
    #[serde(default = "one_float")]
    pub distance_au: f64,
    #[serde(default = "vacuum")]
    pub field_model: FieldModel,
    #[serde(default = "gate")]
    pub measurement_kind: MeasurementKind,
    #[serde(default = "off")]
    pub reconnection_entry: Reconnection,
    #[serde(default)]
    pub shadow_pressure_enabled: bool,
    #[serde(default)]
    pub omni_utc_s: f64,
    #[serde(default)]
    pub planet_field_enabled: bool,
    #[serde(default)]
    pub comparison: bool,
}
impl From<&CellMeta> for SummaryCondition {
    fn from(m: &CellMeta) -> Self {
        Self {
            geometry: m.geometry.clone(),
            distance_m: m.distance_m,
            level: m.level.clone(),
            planet: m.planet.clone(),
            planet_radius_m: m.planet_radius_m,
            distance_au: m.distance_au,
            field_model: m.field_model.clone(),
            measurement_kind: m.measurement_kind.clone(),
            reconnection_entry: m.reconnection_entry.clone(),
            shadow_pressure_enabled: m.shadow_pressure_enabled,
            omni_utc_s: m.omni_utc_s,
            planet_field_enabled: m.planet_field_enabled,
            comparison: m.comparison.unwrap_or(false),
        }
    }
}
/// Only scientific columns consumed by aggregation; seed identity remains explicit.
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct SummaryInput {
    #[serde(flatten)]
    pub condition: SummaryCondition,
    pub moment: f64,
    #[serde(deserialize_with = "crate::integer::unsigned")]
    pub seed: u64,
    #[serde(default, deserialize_with = "crate::integer::optional_unsigned")]
    pub cell_index: Option<u64>,
    #[serde(default, deserialize_with = "crate::integer::optional_unsigned")]
    pub seed_index: Option<u64>,
    #[serde(default = "one", deserialize_with = "crate::integer::unsigned")]
    pub expected_seeds: u64,
    #[serde(default)]
    pub sample_label: String,
    #[serde(default)]
    pub preview: bool,
    #[serde(default)]
    pub error: Option<String>,
    #[serde(default)]
    pub numerically_reliable: Option<bool>,
    #[serde(default)]
    pub shadow_converged: Option<bool>,
    #[serde(default, deserialize_with = "crate::integer::unsigned")]
    pub off_crossings: u64,
    #[serde(default, deserialize_with = "crate::integer::unsigned")]
    pub on_crossings: u64,
    #[serde(default, deserialize_with = "crate::integer::unsigned")]
    pub off_surface_samples: u64,
    #[serde(default, deserialize_with = "crate::integer::unsigned")]
    pub on_surface_samples: u64,
    #[serde(default)]
    pub eta_particle_pct: Option<f64>,
    #[serde(default)]
    pub eta_energy_pct: Option<f64>,
    #[serde(default)]
    pub eta_disk_particle_pct: Option<f64>,
    #[serde(default)]
    pub eta_surface_energy_pct: Option<f64>,
    #[serde(default)]
    pub eta_entry_pct: Option<f64>,
    #[serde(default)]
    pub eta_entry_weight_pct: Option<f64>,
}
impl SummaryInput {
    pub fn from_cell(cell: &CellResult) -> Self {
        let (meta, measurements, error) = match cell {
            CellResult::Completed(c) => (&c.meta, Some(&c.measurements), None),
            CellResult::Failed(c) => (&c.meta, None, Some(c.error.clone())),
        };
        Self {
            condition: SummaryCondition::from(meta),
            moment: meta.moment,
            seed: meta.seed,
            cell_index: Some(meta.cell_index),
            seed_index: Some(meta.seed_index),
            expected_seeds: meta.expected_seeds,
            sample_label: meta.sample_label.clone(),
            preview: meta.preview,
            error,
            numerically_reliable: measurements.map(|m| m.numerically_reliable),
            shadow_converged: measurements.and_then(|m| m.shadow_converged),
            off_crossings: measurements.map_or(0, |m| m.off_crossings),
            on_crossings: measurements.map_or(0, |m| m.on_crossings),
            off_surface_samples: measurements.map_or(0, |m| m.off_surface_samples),
            on_surface_samples: measurements.map_or(0, |m| m.on_surface_samples),
            eta_particle_pct: measurements.map(|m| m.eta_particle_pct),
            eta_energy_pct: measurements.map(|m| m.eta_energy_pct),
            eta_disk_particle_pct: measurements.map(|m| m.eta_disk_particle_pct),
            eta_surface_energy_pct: measurements.map(|m| m.eta_surface_energy_pct),
            eta_entry_pct: measurements.and_then(|m| m.eta_entry_pct),
            eta_entry_weight_pct: measurements.and_then(|m| m.eta_entry_weight_pct),
        }
    }
    pub(crate) fn value(&self, key: Metric) -> f64 {
        match key {
            Metric::Particle => self.eta_particle_pct,
            Metric::Energy => self.eta_energy_pct,
            Metric::DiskParticle => self.eta_disk_particle_pct,
            Metric::SurfaceEnergy => self.eta_surface_energy_pct,
            Metric::Entry => self.eta_entry_pct,
            Metric::EntryWeight => self.eta_entry_weight_pct,
        }
        .unwrap_or(f64::NAN)
    }
}
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct Aggregate {
    #[serde(flatten)]
    pub condition: SummaryCondition,
    pub moment: f64,
    pub metric_key: Metric,
    #[serde(deserialize_with = "crate::integer::unsigned")]
    pub expected_seeds: u64,
    pub sample_label: String,
    pub preview: bool,
    pub off_crossings: u64,
    pub on_crossings: u64,
    pub excluded_numerical_cells: u64,
    pub error_cells: u64,
    pub seeds: u64,
    pub mean_pct: f64,
    pub ci_low_pct: f64,
    pub ci_high_pct: f64,
    pub counting_ci_low_pct: f64,
    pub counting_ci_high_pct: f64,
    pub display_ci_low_pct: f64,
    pub display_ci_high_pct: f64,
    pub eligible_minimum: bool,
    pub ci_method: String,
}
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct MinimumMoment {
    #[serde(flatten)]
    pub condition: SummaryCondition,
    pub target_pct: f64,
    pub excluded_points: u64,
    pub min_moment_ci: f64,
    pub min_moment_mean: f64,
    pub max_tested: f64,
    pub status: String,
    pub metric_key: Metric,
}
