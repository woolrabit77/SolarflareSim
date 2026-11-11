use crate::{em::*, solar, Domain, Geometry, PhysicsConfig, Placement, Vector3};
#[derive(Clone, Copy, Debug)]
pub enum Layer {
    Combined,
    Planet,
    Satellite,
}
pub struct FieldContext {
    config: PhysicsConfig,
    domain: Domain,
    confinement: Option<crate::confined::Confined>,
}
impl FieldContext {
    /// Match ParticleEngine's branch initialization, including OFF pressure removal.
    pub fn for_branch(
        config: &crate::SimulationConfig,
        artificial_field: bool,
        projector: Option<crate::projector::Projector>,
    ) -> Result<Self, crate::DataError> {
        let mut c = config.clone();
        if !artificial_field {
            c.physics.planet_effective_pressure_pa = None;
        }
        Self::new(&c, projector)
    }
    pub fn new(
        config: &crate::SimulationConfig,
        projector: Option<crate::projector::Projector>,
    ) -> Result<Self, crate::DataError> {
        Self::with_domain(config, domain(&config.physics), projector)
    }
    pub fn with_domain(
        config: &crate::SimulationConfig,
        d: Domain,
        projector: Option<crate::projector::Projector>,
    ) -> Result<Self, crate::DataError> {
        config.validate()?;
        if !d.xmin.is_finite()
            || !d.xmax.is_finite()
            || !d.height.is_finite()
            || d.xmin >= d.xmax
            || d.height <= 0.0
            || !(d.xmax - d.xmin).is_finite()
        {
            return Err(crate::DataError::new("domain", "invalid fixed domain"));
        }
        let c = config.physics.clone();
        let confinement = if c.field_model == crate::FieldModel::Confined {
            Some(crate::confined::Confined::new(
                &c,
                d.clone(),
                projector.ok_or_else(|| {
                    crate::DataError::new("projector", "required for confined field")
                })?,
            ))
        } else {
            None
        };
        Ok(Self {
            config: c,
            domain: d,
            confinement,
        })
    }
    pub fn wind(&self, t: f64, x: f64, y: f64, shield: bool) -> Wind {
        let mut w = wind_vacuum(&self.config, &self.domain, t, x);
        if self
            .confinement
            .as_ref()
            .is_some_and(|c| c.inside([x, y, 0.0], t, shield))
        {
            w.b = [0.0; 3];
            w.e = [0.0; 3];
        }
        w
    }
    pub fn magnetic(&self, p: Vector3, t: f64, shield: bool, layer: Layer) -> Vector3 {
        if let Some(c) = &self.confinement {
            return c.magnetic(
                p,
                t,
                shield,
                wind_vacuum(&self.config, &self.domain, t, p[0]).b,
                layer,
            );
        }
        match layer {
            Layer::Planet => planet_field(&self.config, p),
            Layer::Satellite => {
                if shield {
                    satellite_field(&self.config, p, t)
                } else {
                    [0.0; 3]
                }
            }
            Layer::Combined => {
                let b = add(
                    planet_field(&self.config, p),
                    self.wind(t, p[0], 0.0, shield).b,
                );
                if shield {
                    add(b, satellite_field(&self.config, p, t))
                } else {
                    b
                }
            }
        }
    }
    pub fn boundary_length_scale(&self, p: Vector3, t: f64, shield: bool) -> f64 {
        self.confinement
            .as_ref()
            .map_or(f64::INFINITY, |c| c.length_scale(p, t, shield))
    }
    pub fn domain(&self) -> &Domain {
        &self.domain
    }
    pub fn exposure_length(&self, time: f64) -> Option<f64> {
        self.confinement.as_ref().map(|c| c.exposure(time).length_m)
    }
    pub fn confinement(&self) -> Option<&crate::confined::Confined> {
        self.confinement.as_ref()
    }
    pub fn estimates(&self, t: f64) -> Estimates {
        let w = self.wind(t, 0.0, 0.0, true);
        if w.density <= 0.0 {
            return Estimates {
                magnetopause_m: f64::NAN,
                bow_shock_m: f64::NAN,
                mach_fast_upper: f64::NAN,
                collapsed: false,
            };
        }
        let pressure = w.dynamic_pressure + w.thermal_pressure + magnetic_pressure(length(w.b));
        let surface_b = length(planet_field(
            &self.config,
            [-self.config.radius_m, 0.0, 0.0],
        ));
        let rm = self.config.radius_m
            * (magnetic_pressure(surface_b) / pressure.max(1e-30)).powf(1.0 / 6.0);
        let va2 = length(w.b).powf(2.0) / (MU0 * w.density * self.config.ion_mass_kg);
        let cs2 = (5.0 / 3.0) * w.thermal_pressure / (w.density * self.config.ion_mass_kg);
        let mach = w.speed / (va2 + cs2).max(1e-30).sqrt();
        let gamma = 5.0 / 3.0;
        let rb = if rm >= self.config.radius_m && mach > 1.05 {
            rm * (1.0
                + 0.81 * ((gamma - 1.0) * mach * mach + 2.0)
                    / ((gamma + 1.0) * (mach * mach - 1.0)))
        } else {
            f64::NAN
        };
        Estimates {
            magnetopause_m: if rm >= self.config.radius_m {
                rm
            } else {
                f64::NAN
            },
            bow_shock_m: rb,
            mach_fast_upper: mach,
            collapsed: rm > 0.0 && rm < self.config.radius_m,
        }
    }
    pub fn satellite_estimate(&self, t: f64) -> f64 {
        let c = &self.config;
        if !c.satellite_enabled || c.geometry != Geometry::Dipole {
            return f64::NAN;
        }
        let pos = satellite_position(c, t);
        let w = self.wind(t, pos[0], 0.0, true);
        if !w.present {
            return f64::NAN;
        }
        let pressure = w.dynamic_pressure + w.thermal_pressure + magnetic_pressure(length(w.b));
        let b = satellite_field(c, add(pos, [-c.sat_radius_m, 0.0, 0.0]), t);
        let distance =
            c.sat_radius_m * (magnetic_pressure(length(b)) / pressure.max(1e-30)).powf(1.0 / 6.0);
        if distance >= c.sat_radius_m {
            distance
        } else {
            f64::NAN
        }
    }
}
#[derive(Clone, Debug, serde::Serialize, serde::Deserialize)]
pub struct Estimates {
    pub magnetopause_m: f64,
    pub bow_shock_m: f64,
    pub mach_fast_upper: f64,
    pub collapsed: bool,
}
#[derive(Clone, Debug, serde::Deserialize, serde::Serialize)]
pub struct Wind {
    pub density: f64,
    pub speed: f64,
    pub temperature: f64,
    pub electron_temperature: f64,
    pub u: Vector3,
    pub b: Vector3,
    pub e: Vector3,
    pub dynamic_pressure: f64,
    pub thermal_pressure: f64,
    pub storm: bool,
    pub present: bool,
}
pub fn domain(c: &PhysicsConfig) -> Domain {
    let distance = match c.placement {
        Placement::FixedAxis => c.sat_distance_m,
        Placement::L1Region => 1.5e9,
        Placement::GEOOrbit => 42164000.0,
    };
    Domain {
        xmin: (-c.domain_upstream_r * c.radius_m).min(-distance - 3.0 * c.radius_m),
        xmax: c.domain_downstream_r * c.radius_m,
        height: c.domain_halfheight_r * c.radius_m,
    }
}
pub fn satellite_position(c: &PhysicsConfig, t: f64) -> Vector3 {
    match c.placement {
        Placement::L1Region => [-1.5e9, 0.0, 0.0],
        Placement::GEOOrbit => {
            let omega = (G * c.mass_kg / 42164000.0_f64.powf(3.0)).sqrt();
            mul(
                direction(
                    c.orbit_phase_deg + omega * t * (180.0 / std::f64::consts::PI),
                    0.0,
                ),
                42164000.0,
            )
        }
        Placement::FixedAxis => [-c.sat_distance_m, c.sat_y_m, 0.0],
    }
}
pub fn wind_vacuum(c: &PhysicsConfig, d: &Domain, t: f64, x: f64) -> Wind {
    let arrival = if solar::enabled(c) {
        solar::storm_arrival(c, x)
    } else {
        c.storm_start_s + (x - d.xmin) / c.storm_speed_m_s
    };
    let storm = c.storm_enabled && t >= arrival && t < arrival + c.storm_duration_s;
    let present = !solar::enabled(c) || t >= solar::quiet_arrival(c, x) || storm;
    let distance = c.distance_au;
    let factor = if storm { c.storm_density_factor } else { 1.0 };
    let speed = if storm {
        c.storm_speed_m_s
    } else {
        c.speed_m_s
    };
    let mut density = c.density_1au_m3 / (distance * distance) * factor;
    if !present {
        density = 0.0
    }
    let temp_factor = if storm {
        c.storm_temperature_factor
    } else {
        1.0
    };
    let temperature = c.temperature_1au_k * distance.powf(-0.7) * temp_factor;
    let electron_temperature = c.electron_temperature_1au_k * distance.powf(-0.7) * temp_factor;
    let u = mul(direction(c.wind_angle_deg, 0.0), speed);
    let b1 = mul(
        direction(
            if storm {
                c.storm_imf_angle_deg
            } else {
                c.imf_angle_deg
            },
            c.imf_elevation_deg,
        ),
        c.imf_1au_t * if storm { c.storm_b_factor } else { 1.0 },
    );
    let b = if present {
        [
            b1[0] / (distance * distance),
            b1[1] / distance,
            b1[2] / distance,
        ]
    } else {
        [0.0; 3]
    };
    Wind {
        density,
        speed,
        temperature,
        electron_temperature,
        u,
        b,
        e: mul(cross(u, b), -1.0),
        dynamic_pressure: density * c.ion_mass_kg * speed * speed,
        thermal_pressure: density * KB * (temperature + electron_temperature * c.ion_charge_c / QE),
        storm,
        present,
    }
}
pub fn planet_field(c: &PhysicsConfig, p: Vector3) -> Vector3 {
    if !c.planet_field_enabled {
        return [0.0; 3];
    }
    let m = c.planet_b_t * c.radius_m.powf(3.0) * 4.0 * std::f64::consts::PI / MU0;
    dipole(
        p,
        mul(direction(c.planet_angle_deg, c.planet_elevation_deg), m),
        c.radius_m,
    )
}
pub fn satellite_field(c: &PhysicsConfig, p: Vector3, t: f64) -> Vector3 {
    if !c.satellite_enabled {
        return [0.0; 3];
    }
    let r = add(p, mul(satellite_position(c, t), -1.0));
    let axis = direction(c.sat_angle_deg, c.sat_elevation_deg);
    let m = mul(axis, c.sat_moment_am2);
    match c.geometry {
        Geometry::Dipole => dipole(r, m, c.sat_radius_m),
        Geometry::Toroidal => toroid(
            r,
            axis,
            c.sat_radius_m,
            c.sat_radius_m * 0.25,
            c.sat_ampere_turns,
        ),
        Geometry::Multipole => {
            let offset = mul(axis, c.sat_radius_m * 1.5);
            add(
                dipole(add(r, offset), m, c.sat_radius_m * 0.5),
                dipole(
                    add(r, mul(offset, -1.0)),
                    mul(m, -1.0),
                    c.sat_radius_m * 0.5,
                ),
            )
        }
        Geometry::Custom => c.custom_sources.iter().fold([0.0; 3], |sum, s| {
            add(
                sum,
                dipole(
                    add(r, [-s.x_m, -s.y_m, 0.0]),
                    mul(direction(s.angle_deg, s.elevation_deg), s.moment_am2),
                    s.radius_m,
                ),
            )
        }),
    }
}
