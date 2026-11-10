use serde::Deserialize;
use sim_core::{fields::Wind, projector::Projector, DataError, Domain, SimulationConfig, Vector3};
#[derive(Deserialize)]
pub struct FieldOracle {
    pub schema: String,
    pub godot: String,
    pub cases: Vec<FieldCase>,
}
#[derive(Deserialize)]
pub struct FieldCase {
    pub branch: Option<bool>,
    pub config: SimulationConfig,
    pub domain: Domain,
    pub first_arrival: f64,
    pub samples: Vec<FieldSample>,
    pub summary: Option<sim_core::scaling::Summary>,
    pub curve: Option<Vec<[f64; 2]>>,
}
#[derive(Deserialize)]
pub struct FieldSample {
    pub p: Vector3,
    pub t: f64,
    pub shield: bool,
    pub wind: Wind,
    pub b: Vector3,
    pub planet: Vector3,
    pub satellite: Vector3,
    pub length_scale: f64,
    pub estimates: Option<sim_core::fields::Estimates>,
    pub satellite_estimate: Option<f64>,
    pub next_inflow: Option<f64>,
    pub remaining: Option<f64>,
    pub radii: Option<[f64; 2]>,
    pub inside: Option<bool>,
    pub exposure_value: Option<f64>,
    pub exposure_length: Option<f64>,
    pub exposure_width: Option<f64>,
    pub normal: Option<Vector3>,
}
pub fn decode_field_oracle(text: &str) -> Result<FieldOracle, DataError> {
    let mut json: serde_json::Value =
        serde_json::from_str(text).map_err(|e| DataError::new("field json", e.to_string()))?;
    if json["schema"] != "solar-wind-fields/1" {
        return Err(DataError::new("schema", "unsupported fields"));
    }
    json.as_object_mut().unwrap().remove("constants");
    super::wire::decode(&json, "field_oracle")
}
#[derive(Deserialize)]
struct Table {
    image_positions: Vec<[f64; 2]>,
    sample_positions: Vec<[f64; 2]>,
    sample_normals: Vec<[f64; 2]>,
    projector: Vec<Vec<f64>>,
    coefficients_x: Vec<[f64; 2]>,
    coefficients_y: Vec<[f64; 2]>,
}
pub fn decode_projector(text: &str) -> Result<Projector, DataError> {
    let t: Table =
        serde_json::from_str(text).map_err(|e| DataError::new("projector", e.to_string()))?;
    Projector::new(
        t.image_positions,
        t.sample_positions,
        t.sample_normals,
        t.projector,
        t.coefficients_x,
        t.coefficients_y,
    )
}
