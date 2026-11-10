use crate::{
    em::*,
    fields,
    projector::{DipoleSource, Projector},
    solar, Domain, Geometry, PhysicsConfig, Reconnection, Vector3,
};
#[derive(Clone, Debug)]
pub struct Confined {
    c: PhysicsConfig,
    domain: Domain,
    projector: Projector,
    planet_r0: [f64; 3],
    satellite_r0: [f64; 3],
    exposures: [Exposure; 3],
    planet_sources: Vec<DipoleSource>,
    satellite_sources: Vec<DipoleSource>,
    planet_images: [[Vector3; 17]; 3],
    satellite_images: [[Vector3; 17]; 3],
}
pub fn source_sum(sources: &[DipoleSource], p: Vector3) -> Vector3 {
    sources.iter().fold([0.0; 3], |b, s| {
        add(b, dipole(add(p, mul(s.offset, -1.0)), s.moment, s.radius))
    })
}
pub fn balance_radius(sources: &[DipoleSource], radius: f64, pressure: f64) -> f64 {
    if sources.is_empty() {
        return 0.0;
    }
    let target = (2.0 * MU0 * pressure.max(0.0)).sqrt() / 2.0;
    let inner = radius.max(1.0);
    if target <= 0.0 {
        return f64::INFINITY;
    }
    if length(source_sum(sources, [-inner, 0.0, 0.0])) < target {
        return 0.0;
    }
    let mut hi = inner;
    for _ in 0..80 {
        hi *= 2.0;
        if length(source_sum(sources, [-hi, 0.0, 0.0])) < target {
            break;
        }
    }
    let mut lo = hi * 0.5;
    for _ in 0..60 {
        let mid = (lo * hi).sqrt();
        if length(source_sum(sources, [-mid, 0.0, 0.0])) >= target {
            lo = mid
        } else {
            hi = mid
        }
    }
    (lo * hi).sqrt()
}
pub fn boundary_radius(p: Vector3, r0: f64, offset: f64) -> f64 {
    if r0 <= 0.0 {
        return 0.0;
    }
    if r0.is_infinite() {
        return f64::INFINITY;
    }
    let r = (p[0] * p[0] + p[1] * p[1]).sqrt();
    let cosine = -p[0] / r.max(1e-30);
    r0 * (2.0 / (1.0 + cosine).max(1e-12)).powf(0.58) + offset
}
pub fn contains(p: Vector3, r0: f64) -> bool {
    r0 > 0.0 && r0.is_finite() && (p[0] * p[0] + p[1] * p[1]).sqrt() <= boundary_radius(p, r0, 0.0)
}
impl Confined {
    pub fn new(c: &PhysicsConfig, domain: Domain, projector: Projector) -> Self {
        let pm = c.planet_b_t * c.radius_m.powf(3.0) * 4.0 * std::f64::consts::PI / MU0;
        let planet_sources = vec![DipoleSource {
            offset: [0.0; 3],
            moment: mul(direction(c.planet_angle_deg, c.planet_elevation_deg), pm),
            radius: c.radius_m,
        }];
        let axis = direction(c.sat_angle_deg, c.sat_elevation_deg);
        let moment = mul(axis, c.sat_moment_am2);
        let satellite_sources = match c.geometry {
            Geometry::Dipole => vec![DipoleSource {
                offset: [0.0; 3],
                moment,
                radius: c.sat_radius_m,
            }],
            Geometry::Multipole => {
                let offset = mul(axis, c.sat_radius_m * 1.5);
                vec![
                    DipoleSource {
                        offset: mul(offset, -1.0),
                        moment,
                        radius: c.sat_radius_m * 0.5,
                    },
                    DipoleSource {
                        offset,
                        moment: mul(moment, -1.0),
                        radius: c.sat_radius_m * 0.5,
                    },
                ]
            }
            Geometry::Custom => c
                .custom_sources
                .iter()
                .map(|s| DipoleSource {
                    offset: [s.x_m, s.y_m, 0.0],
                    moment: mul(direction(s.angle_deg, s.elevation_deg), s.moment_am2),
                    radius: s.radius_m,
                })
                .collect(),
            Geometry::Toroidal => vec![],
        };
        let mut planet_r0 = [f64::INFINITY; 3];
        let mut satellite_r0 = [f64::INFINITY; 3];
        let mut planet_images = [[[0.0; 3]; 17]; 3];
        let mut satellite_images = [[[0.0; 3]; 17]; 3];
        for storm in [false, true] {
            let i = usize::from(storm);
            let mut upstream = c.clone();
            upstream.source_mode = crate::SourceMode::LocalBoundary;
            upstream.storm_enabled = storm;
            // Sample the prescribed quiet or storm state directly at its local front.
            let time = if storm {
                upstream.storm_start_s + (0.0 - domain.xmin) / upstream.storm_speed_m_s
            } else {
                0.0
            };
            let w = fields::wind_vacuum(&upstream, &domain, time, 0.0);
            let pressure = w.dynamic_pressure + w.thermal_pressure + magnetic_pressure(length(w.b));
            planet_r0[i] = if c.planet_field_enabled {
                balance_radius(
                    &planet_sources,
                    c.radius_m,
                    c.planet_effective_pressure_pa.unwrap_or(pressure),
                )
            } else {
                0.0
            };
            satellite_r0[i] = if c.satellite_enabled && c.geometry != Geometry::Toroidal {
                balance_radius(&satellite_sources, c.sat_radius_m, pressure)
            } else {
                0.0
            };
        }
        for i in 0..3 {
            let mut fitted = projector.coefficients(&planet_sources, planet_r0[i]);
            if i < 2 && c.reconnection_entry == Reconnection::Literature {
                let angle = if i == 1 {
                    c.storm_imf_angle_deg
                } else {
                    c.imf_angle_deg
                };
                let d = direction(angle, c.imf_elevation_deg);
                let transverse = (d[1] * d[1] + d[2] * d[2]).sqrt();
                let factor = if c.imf_1au_t <= 0.0
                    || (i == 1 && c.storm_b_factor <= 0.0)
                    || transverse <= 1e-15
                {
                    0.0
                } else {
                    (0.5 * (1.0 - d[1] / transverse)).clamp(0.0, 1.0)
                };
                fitted = projector.reconnection(&planet_sources, planet_r0[i], fitted, factor);
            }
            planet_images[i] = fitted;
            satellite_images[i] = projector.coefficients(&satellite_sources, satellite_r0[i]);
        }
        let exposures = std::array::from_fn(|i| {
            let r = planet_r0[i];
            if r.is_finite() && r > 0.0 {
                exposure_geometry(r, 0.3 * c.radius_m)
            } else {
                Exposure {
                    length_m: f64::NAN,
                    projected_width_m: f64::NAN,
                    points_m: vec![],
                }
            }
        });
        Self {
            exposures,
            c: c.clone(),
            domain,
            projector,
            planet_r0,
            satellite_r0,
            planet_sources,
            satellite_sources,
            planet_images,
            satellite_images,
        }
    }
    fn phase(&self, t: f64, origin: f64, radii: [f64; 3]) -> usize {
        let front = |radius: f64| origin - if radius.is_finite() { radius } else { 0.0 };
        let storm_x = front(radii[1]);
        let arrival = if solar::enabled(&self.c) {
            solar::storm_arrival(&self.c, storm_x)
        } else {
            self.c.storm_start_s + (storm_x - self.domain.xmin) / self.c.storm_speed_m_s
        };
        if self.c.storm_enabled && t >= arrival && t < arrival + self.c.storm_duration_s {
            return 1;
        }
        if !solar::enabled(&self.c) || t >= solar::quiet_arrival(&self.c, front(radii[0])) {
            0
        } else {
            2
        }
    }
    pub fn radii_at(&self, t: f64) -> [f64; 2] {
        let pos = fields::satellite_position(&self.c, t);
        [
            self.planet_r0[self.phase(t, 0.0, self.planet_r0)],
            self.satellite_r0[self.phase(t, pos[0], self.satellite_r0)],
        ]
    }
    pub fn nested(&self, sat: Vector3, radii: [f64; 2]) -> bool {
        self.c.planet_field_enabled
            && radii[0].is_finite()
            && radii[1].is_finite()
            && radii[1] > 0.0
            && contains(add(sat, [-radii[1], 0.0, 0.0]), radii[0])
    }
    pub fn inside(&self, p: Vector3, t: f64, shield: bool) -> bool {
        let radii = self.radii_at(t);
        let sat = fields::satellite_position(&self.c, t);
        (self.c.planet_field_enabled && contains(p, radii[0]))
            || (shield
                && self.c.satellite_enabled
                && !self.nested(sat, radii)
                && contains(add(p, mul(sat, -1.0)), radii[1]))
    }
    pub fn magnetic(
        &self,
        p: Vector3,
        t: f64,
        shield: bool,
        imf: Vector3,
        layer: crate::fields::Layer,
    ) -> Vector3 {
        let radii = self.radii_at(t);
        let sat = fields::satellite_position(&self.c, t);
        let planet_inside = self.c.planet_field_enabled && contains(p, radii[0]);
        let embedded = self.nested(sat, radii);
        let local = add(p, mul(sat, -1.0));
        let sat_on = shield && self.c.satellite_enabled;
        let sat_inside = sat_on && !embedded && contains(local, radii[1]);
        let mut bp = [0.0; 3];
        let mut bs = [0.0; 3];
        if self.c.planet_field_enabled {
            if planet_inside {
                bp = add(
                    source_sum(&self.planet_sources, p),
                    self.projector.field(
                        p,
                        [0.0; 3],
                        radii[0],
                        &self.planet_images[self.phase(t, 0.0, self.planet_r0)],
                    ),
                )
            } else if radii[0].is_infinite() {
                bp = source_sum(&self.planet_sources, p)
            }
        }
        if sat_on {
            if self.c.geometry == Geometry::Toroidal {
                bs = toroid(
                    local,
                    direction(self.c.sat_angle_deg, self.c.sat_elevation_deg),
                    self.c.sat_radius_m,
                    self.c.sat_radius_m * 0.25,
                    self.c.sat_ampere_turns,
                )
            } else if embedded {
                if planet_inside {
                    bs = source_sum(&self.satellite_sources, local)
                }
            } else if sat_inside {
                bs = add(
                    source_sum(&self.satellite_sources, local),
                    self.projector.field(
                        p,
                        sat,
                        radii[1],
                        &self.satellite_images[self.phase(t, sat[0], self.satellite_r0)],
                    ),
                )
            } else if radii[1].is_infinite() {
                bs = source_sum(&self.satellite_sources, local)
            }
        }
        match layer {
            crate::fields::Layer::Planet => bp,
            crate::fields::Layer::Satellite => bs,
            crate::fields::Layer::Combined => add(
                add(bp, bs),
                if planet_inside || sat_inside {
                    [0.0; 3]
                } else {
                    imf
                },
            ),
        }
    }
    pub fn length_scale(&self, p: Vector3, t: f64, shield: bool) -> f64 {
        let radii = self.radii_at(t);
        let sat = fields::satellite_position(&self.c, t);
        let mut entries = vec![(p, radii[0])];
        if shield && self.c.satellite_enabled && !self.nested(sat, radii) {
            entries.push((add(p, mul(sat, -1.0)), radii[1]));
        }
        let mut smallest = f64::INFINITY;
        for (v, radius) in entries {
            if !radius.is_finite() || radius <= 0.0 {
                continue;
            }
            let r = (v[0] * v[0] + v[1] * v[1]).sqrt();
            let cosine = -v[0] / r.max(1e-30);
            let slope = 0.58 * v[1] / (r * (1.0 + cosine)).max(1e-12);
            let distance =
                (r - boundary_radius(v, radius, 0.0)).abs() / (1.0 + slope * slope).sqrt();
            smallest = smallest.min(distance.max(1e-6 * radius));
        }
        smallest
    }
    pub fn planet_radii(&self) -> [f64; 3] {
        self.planet_r0
    }
    pub fn satellite_radii(&self) -> [f64; 3] {
        self.satellite_r0
    }
    pub fn exposure(&self, t: f64) -> &Exposure {
        &self.exposures[self.phase(t, 0.0, self.planet_r0)]
    }
    pub fn exposure_value(&self, p: Vector3, t: f64) -> f64 {
        let r0 = self.planet_r0[self.phase(t, 0.0, self.planet_r0)];
        if r0 <= 0.0 || !r0.is_finite() {
            return f64::INFINITY;
        }
        (p[0] * p[0] + p[1] * p[1]).sqrt() - boundary_radius(p, r0, 0.3 * self.c.radius_m)
    }
    pub fn crossing_fraction(&self, a: Vector3, b: Vector3, t: f64, h: f64) -> f64 {
        if self.exposure_value(a, t) <= 0.0 || self.exposure_value(b, t + h) > 0.0 {
            return 2.0;
        }
        let mut lo = 0.0;
        let mut hi = 1.0;
        for _ in 0..32 {
            let mid = (lo + hi) * 0.5;
            let p = add(a, mul(add(b, mul(a, -1.0)), mid));
            if self.exposure_value(p, t + h * mid) > 0.0 {
                lo = mid
            } else {
                hi = mid
            }
        }
        let fraction = (lo + hi) * 0.5;
        if a[0] + fraction * (b[0] - a[0]) < 0.0 {
            fraction
        } else {
            2.0
        }
    }
    pub fn boundary_crossing_fraction(&self, a: Vector3, b: Vector3, t: f64, h: f64) -> f64 {
        let ra = self.planet_r0[self.phase(t, 0.0, self.planet_r0)];
        let rb = self.planet_r0[self.phase(t + h, 0.0, self.planet_r0)];
        if ra <= 0.0
            || rb <= 0.0
            || !ra.is_finite()
            || !rb.is_finite()
            || contains(a, ra)
            || !contains(b, rb)
        {
            return 2.0;
        }
        let mut lo = 0.0;
        let mut hi = 1.0;
        let delta = add(b, mul(a, -1.0));
        for _ in 0..32 {
            let mid = (lo + hi) * 0.5;
            let radius = self.planet_r0[self.phase(t + h * mid, 0.0, self.planet_r0)];
            if contains(add(a, mul(delta, mid)), radius) {
                hi = mid
            } else {
                lo = mid
            }
        }
        (lo + hi) * 0.5
    }
}
#[derive(Clone, Debug, serde::Serialize, serde::Deserialize)]
pub struct Exposure {
    pub length_m: f64,
    pub projected_width_m: f64,
    pub points_m: Vec<[f64; 2]>,
}
pub fn exposure_geometry(r0: f64, offset: f64) -> Exposure {
    let mut points = Vec::with_capacity(1025);
    let mut length = 0.0;
    let mut previous: Option<[f64; 2]> = None;
    for i in 0..1025 {
        let theta = -std::f64::consts::PI * 0.5 + std::f64::consts::PI * i as f64 / 1024.0;
        let r = r0 * (2.0 / (1.0 + theta.cos())).powf(0.58) + offset;
        let p = [-r * theta.cos(), r * theta.sin()];
        if let Some(old) = previous {
            length += ((p[0] - old[0]).powf(2.0) + (p[1] - old[1]).powf(2.0)).sqrt();
        }
        previous = Some(p);
        points.push(p);
    }
    Exposure {
        length_m: length,
        projected_width_m: 2.0 * (r0 * 2.0_f64.powf(0.58) + offset),
        points_m: points,
    }
}
pub fn boundary_normal(p: Vector3) -> Vector3 {
    let r = (p[0] * p[0] + p[1] * p[1]).sqrt();
    let cosine = -p[0] / r.max(1e-30);
    let sine = p[1] / r.max(1e-30);
    let slope = 0.58 * sine / (1.0 + cosine).max(1e-12);
    let normal = [-cosine - slope * sine, sine - slope * cosine, 0.0];
    mul(normal, 1.0 / length(normal).max(1e-30))
}
