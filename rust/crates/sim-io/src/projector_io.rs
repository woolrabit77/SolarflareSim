use serde::Deserialize;
use sim_core::{projector::Projector, DataError};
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
