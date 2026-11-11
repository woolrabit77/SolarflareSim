use crate::{em::*, DataError, Vector3};
#[derive(Clone, Debug)]
pub struct DipoleSource {
    pub offset: Vector3,
    pub moment: Vector3,
    pub radius: f64,
}
/// Validated geometry and least-squares table, supplied by the I/O layer.
#[derive(Clone, Debug, serde::Serialize, serde::Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Projector {
    positions: Vec<[f64; 2]>,
    samples: Vec<[f64; 2]>,
    normals: Vec<[f64; 2]>,
    matrix: Vec<Vec<f64>>,
    coefficients_x: Vec<[f64; 2]>,
    coefficients_y: Vec<[f64; 2]>,
}
impl Projector {
    pub fn validate(&self) -> Result<(), DataError> {
        Self::new(
            self.positions.clone(),
            self.samples.clone(),
            self.normals.clone(),
            self.matrix.clone(),
            self.coefficients_x.clone(),
            self.coefficients_y.clone(),
        )
        .map(|_| ())
    }
    pub fn new(
        positions: Vec<[f64; 2]>,
        samples: Vec<[f64; 2]>,
        normals: Vec<[f64; 2]>,
        matrix: Vec<Vec<f64>>,
        coefficients_x: Vec<[f64; 2]>,
        coefficients_y: Vec<[f64; 2]>,
    ) -> Result<Self, DataError> {
        let lengths = positions.len() == 17
            && samples.len() == 128
            && normals.len() == 128
            && matrix.len() == 34
            && matrix.iter().all(|r| r.len() == 128)
            && coefficients_x.len() == 17
            && coefficients_y.len() == 17;
        let finite = positions
            .iter()
            .chain(&samples)
            .chain(&normals)
            .chain(&coefficients_x)
            .chain(&coefficients_y)
            .flatten()
            .chain(matrix.iter().flatten())
            .all(|x| x.is_finite());
        if !lengths || !finite {
            return Err(DataError::new(
                "projector",
                "wrong dimensions or non-finite table",
            ));
        }
        Ok(Self {
            positions,
            samples,
            normals,
            matrix,
            coefficients_x,
            coefficients_y,
        })
    }
    pub fn coefficients(&self, sources: &[DipoleSource], r0: f64) -> [Vector3; 17] {
        let mut result = [[0.0; 3]; 17];
        if sources.is_empty() || r0 <= 0.0 || !r0.is_finite() {
            return result;
        }
        let mut moment = [0.0; 3];
        let mut centered = true;
        for s in sources {
            centered = centered && length(s.offset) < 1e-14 * r0 && s.radius <= r0;
            moment = add(moment, s.moment);
        }
        if centered {
            for (i, m) in result.iter_mut().enumerate() {
                m[0] =
                    self.coefficients_x[i][0] * moment[0] + self.coefficients_y[i][0] * moment[1];
                m[1] =
                    self.coefficients_x[i][1] * moment[0] + self.coefficients_y[i][1] * moment[1];
            }
        } else {
            let mut rhs = [0.0; 128];
            for (j, r) in rhs.iter_mut().enumerate() {
                let p = [self.samples[j][0], self.samples[j][1], 0.0];
                let b = sources.iter().fold([0.0; 3], |b, s| {
                    add(
                        b,
                        dipole(add(p, mul(s.offset, -1.0 / r0)), s.moment, s.radius / r0),
                    )
                });
                *r = -(b[0] * self.normals[j][0] + b[1] * self.normals[j][1])
                    * (4.0 * std::f64::consts::PI / MU0);
            }
            for (i, m) in result.iter_mut().enumerate() {
                for (component, v) in m.iter_mut().enumerate().take(2) {
                    for (j, r) in rhs.iter().enumerate() {
                        *v += self.matrix[2 * i + component][j] * r;
                    }
                }
            }
        }
        result[8][2] = moment[2];
        result
    }
    pub fn field(&self, p: Vector3, center: Vector3, r0: f64, moments: &[Vector3; 17]) -> Vector3 {
        if r0 <= 0.0 || !r0.is_finite() {
            return [0.0; 3];
        }
        self.positions
            .iter()
            .zip(moments)
            .fold([0.0; 3], |b, (offset, m)| {
                let origin = [
                    center[0] + r0 * offset[0],
                    center[1] + r0 * offset[1],
                    center[2],
                ];
                add(b, dipole(add(p, mul(origin, -1.0)), *m, 1.0))
            })
    }
    pub fn reconnection(
        &self,
        sources: &[DipoleSource],
        r0: f64,
        closed: [Vector3; 17],
        factor: f64,
    ) -> [Vector3; 17] {
        if factor <= 0.0 || r0 <= 0.0 || !r0.is_finite() {
            return closed;
        }
        let mut rhs = [0.0; 128];
        for (j, r) in rhs.iter_mut().enumerate() {
            let p = [r0 * self.samples[j][0], r0 * self.samples[j][1], 0.0];
            if p[1].atan2(-p[0]).abs() > std::f64::consts::PI / 6.0 {
                continue;
            }
            let source = sources.iter().fold([0.0; 3], |b, s| {
                add(b, dipole(add(p, mul(s.offset, -1.0)), s.moment, s.radius))
            });
            let field = add(source, self.field(p, [0.0; 3], r0, &closed));
            *r = 0.1 * factor * length(field) * r0.powf(3.0) * (4.0 * std::f64::consts::PI / MU0);
        }
        let mut result = closed;
        for (i, m) in result.iter_mut().enumerate() {
            for (component, v) in m.iter_mut().enumerate().take(2) {
                let mut correction = 0.0;
                for (j, r) in rhs.iter().enumerate() {
                    correction += self.matrix[2 * i + component][j] * r;
                }
                *v += correction;
            }
        }
        result
    }
}
