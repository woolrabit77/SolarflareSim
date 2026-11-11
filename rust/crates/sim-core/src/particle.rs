//! Single-particle updates. All outputs are provisional until the caller commits a step.
use crate::{
    confined,
    em::*,
    fields::{FieldContext, Layer},
    projector::Projector,
    *,
};
use serde::{Deserialize, Serialize};

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum EventKind {
    Probe,
    Exposure,
    Boundary,
    Shell,
    Measurement,
    PlanetImpact,
    SatelliteImpact,
    DomainExit,
    SubstepRetired,
    Error,
}
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct ParticleEvent {
    pub kind: EventKind,
    pub time_s: f64,
    pub fraction: f64,
    pub substep: u64,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum RetirementReason {
    DomainExit,
    SubstepBudget,
    ResidenceTime,
}
#[derive(Clone, Debug)]
pub struct AdvanceReport {
    pub outcome: StepOutcome,
    pub events: Vec<ParticleEvent>,
    pub retirement: Option<RetirementReason>,
    pub substeps: Vec<f64>,
    pub midpoint_attempts: Vec<u64>,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ImpactKind {
    Planet,
    Satellite,
}
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Impact {
    pub kind: ImpactKind,
    pub fraction: f64,
}
/// Fractions use the legacy 2.0 sentinel. The planet wins an exact tie.
pub fn first_impact(planet_fraction: f64, satellite_fraction: f64) -> Option<Impact> {
    let fraction = planet_fraction.min(satellite_fraction);
    if fraction > 1.0 {
        return None;
    }
    Some(Impact {
        fraction,
        kind: if satellite_fraction < planet_fraction {
            ImpactKind::Satellite
        } else {
            ImpactKind::Planet
        },
    })
}
pub struct ParticleIntegrator {
    config: SimulationConfig,
    fields: FieldContext,
    shield: bool,
    active_artificial: bool,
}
fn circle_root(qb: f64, qc: f64, denom: f64) -> f64 {
    ((-qb - (qb * qb - 4.0 * denom * qc).max(0.0).sqrt()) / (2.0 * denom).max(1e-30))
        .clamp(0.0, 1.0)
}
pub fn satellite_hit_fraction(
    old: Vector3,
    next: Vector3,
    center_old: Vector3,
    center_next: Vector3,
    radius: f64,
) -> f64 {
    let a = add(old, mul(center_old, -1.0));
    let b = add(next, mul(center_next, -1.0));
    if (a[0] > radius && b[0] > radius)
        || (a[0] < -radius && b[0] < -radius)
        || (a[1] > radius && b[1] > radius)
        || (a[1] < -radius && b[1] < -radius)
    {
        return 2.0;
    }
    let dx = b[0] - a[0];
    let dy = b[1] - a[1];
    let denom = dx * dx + dy * dy;
    let nearest = (-(a[0] * dx + a[1] * dy) / denom.max(1e-30)).clamp(0.0, 1.0);
    let closest = ((a[0] + nearest * dx).powf(2.0) + (a[1] + nearest * dy).powf(2.0)).sqrt();
    if closest > radius {
        return 2.0;
    }
    circle_root(
        2.0 * (a[0] * dx + a[1] * dy),
        a[0] * a[0] + a[1] * a[1] - radius * radius,
        denom,
    )
}
impl ParticleIntegrator {
    pub fn exposure_length(&self, epoch: f64) -> Option<f64> {
        self.fields.exposure_length(epoch)
    }
    pub fn new(
        config: &SimulationConfig,
        shield: bool,
        table: Option<Projector>,
    ) -> Result<Self, DataError> {
        Self::with_domain(config, fields::domain(&config.physics), shield, table)
    }
    pub fn with_domain(
        config: &SimulationConfig,
        domain: Domain,
        shield: bool,
        table: Option<Projector>,
    ) -> Result<Self, DataError> {
        let mut config = config.clone();
        if !shield {
            config.physics.planet_effective_pressure_pa = None;
        }
        let c = &config.physics;
        let active_artificial = shield
            && c.satellite_enabled
            && match c.geometry {
                Geometry::Dipole | Geometry::Multipole => c.sat_moment_am2 != 0.0,
                Geometry::Toroidal => c.sat_ampere_turns != 0.0,
                Geometry::Custom => c.custom_sources.iter().any(|s| s.moment_am2 != 0.0),
            };
        let fields = FieldContext::with_domain(&config, domain, table)?;
        Ok(Self {
            config,
            fields,
            shield,
            active_artificial,
        })
    }
    pub fn residence_limit_s(&self) -> f64 {
        let d = self.fields.domain();
        3.0 * (d.xmax - d.xmin) / self.config.physics.speed_m_s
    }
    pub fn retirement_before_advance(&self, p: &Particle, time_s: f64) -> Option<RetirementReason> {
        if time_s - p.born_time_s >= self.residence_limit_s() {
            Some(RetirementReason::ResidenceTime)
        } else {
            None
        }
    }
    pub fn inside_satellite_boundary(&self, p: Vector3, time: f64) -> bool {
        let Some(c) = self.fields.confinement() else {
            return false;
        };
        if !self.shield || !self.config.physics.satellite_enabled {
            return false;
        }
        let center = fields::satellite_position(&self.config.physics, time);
        let radii = c.radii_at(time);
        !c.nested(center, radii) && confined::contains(add(p, mul(center, -1.0)), radii[1])
    }
    pub fn advance(&self, input: &Particle, time_s: f64, dt: f64) -> AdvanceReport {
        let mut events = Vec::new();
        let mut chosen_steps = Vec::new();
        let mut midpoint_attempts = Vec::new();
        let c = &self.config.physics;
        let numeric = &self.config.numerical;
        let error = |message: String,
                     events: Vec<ParticleEvent>,
                     substeps: Vec<f64>,
                     midpoint_attempts: Vec<u64>| AdvanceReport {
            outcome: StepOutcome::Failed(SimulationError { error: message }),
            events,
            retirement: None,
            substeps,
            midpoint_attempts,
        };
        if let Err(e) = input.validate() {
            return error(e.to_string(), events, chosen_steps, midpoint_attempts);
        }
        if !time_s.is_finite() || time_s < 0.0 || !dt.is_finite() || dt < 0.0 {
            return error(
                "Invalid particle time or dt".into(),
                events,
                chosen_steps,
                midpoint_attempts,
            );
        }
        let mut p = input.clone();
        let mut remaining = dt;
        let mut elapsed = 0.0;
        let mut substeps = 0;
        let mut out = ParticleAdvance {
            alive: true,
            overflow: None,
            count: 0,
            deflection: 0.0,
            elapsed: 0.0,
            energy: 0.0,
            entry_event: CrossingEvent::None(NoEvent {}),
            exposure_event: false,
            gyro: 0.0,
            hit: false,
            number: 0.0,
            particle: p.clone(),
            probe_count: 0,
            probe_momentum: 0.0,
            probe_number: 0.0,
            satellite_hit: false,
        };
        let d = self.fields.domain();
        let qm = p.charge / p.mass;
        while remaining > dt * 1e-12 {
            if substeps >= numeric.max_substeps {
                if numeric.substep_overflow == Some(OverflowPolicy::Retire) {
                    events.push(ParticleEvent {
                        kind: EventKind::SubstepRetired,
                        time_s: time_s + elapsed,
                        fraction: 0.0,
                        substep: substeps,
                    });
                    out.particle = p;
                    out.alive = false;
                    out.overflow = Some(true);
                    out.elapsed = elapsed;
                    return AdvanceReport {
                        outcome: StepOutcome::Advanced(out),
                        events,
                        retirement: Some(RetirementReason::SubstepBudget),
                        substeps: chosen_steps,
                        midpoint_attempts,
                    };
                }
                let species = match p.kind {
                    ParticleSpecies::Protons => "Protons",
                    ParticleSpecies::Electrons => "Electrons",
                };
                events.push(ParticleEvent {
                    kind: EventKind::Error,
                    time_s: time_s + elapsed,
                    fraction: 0.0,
                    substep: substeps,
                });
                return error(format!("Substep budget exceeded (particle {}, {}). Reduce dt or field strength; state was rolled back.",p.id,species),events,chosen_steps,midpoint_attempts);
            }
            let now = time_s + elapsed;
            let b = self.fields.magnetic(p.p, now, self.shield, Layer::Combined);
            let gyro = qm.abs() * length(b);
            let mut length_scale = length(p.p).max(c.radius_m);
            if self.active_artificial {
                let sr = add(p.p, mul(fields::satellite_position(c, now), -1.0));
                length_scale = length_scale.min(length(sr).max(c.sat_radius_m * 0.25));
                if c.geometry == Geometry::Custom {
                    for source in &c.custom_sources {
                        let rr = add(sr, [-source.x_m, -source.y_m, 0.0]);
                        length_scale = length_scale.min(length(rr).max(source.radius_m));
                    }
                }
            }
            let mut h = remaining.min(numeric.gyro_limit_rad / gyro.max(1e-30));
            length_scale =
                length_scale.min(self.fields.boundary_length_scale(p.p, now, self.shield));
            h = h.min(0.08 * length_scale / length(p.v).max(1.0));
            let mut midpoint = [0.0; 3];
            let mut electric = [0.0; 3];
            let mut bm = [0.0; 3];
            let mut attempts = 0;
            for retry in 0..12 {
                attempts = retry + 1;
                midpoint = add(p.p, mul(p.v, h * 0.5));
                midpoint[2] = 0.0;
                electric = self
                    .fields
                    .wind(now + h * 0.5, midpoint[0], midpoint[1], self.shield)
                    .e;
                bm = self
                    .fields
                    .magnetic(midpoint, now + h * 0.5, self.shield, Layer::Combined);
                let midgyro = qm.abs() * length(bm);
                if midgyro * h <= numeric.gyro_limit_rad * 1.001 {
                    break;
                }
                h = (h * 0.5).min(numeric.gyro_limit_rad / midgyro.max(1e-30));
            }
            chosen_steps.push(h);
            midpoint_attempts.push(attempts);
            if h < 1e-16 || !h.is_finite() {
                events.push(ParticleEvent {
                    kind: EventKind::Error,
                    time_s: now,
                    fraction: 0.0,
                    substep: substeps,
                });
                return error(
                    "Numerical step underflow. State was rolled back.".into(),
                    events,
                    chosen_steps,
                    midpoint_attempts,
                );
            }
            let old = p.p;
            let velocity = boris_velocity(p.v, electric, bm, qm, h);
            let mut position = add(midpoint, mul(velocity, h * 0.5));
            position[2] = 0.0;
            if !length(velocity).is_finite() || length(velocity) > 0.1 * 299792458.0 {
                events.push(ParticleEvent {
                    kind: EventKind::Error,
                    time_s: now,
                    fraction: 0.0,
                    substep: substeps,
                });
                return error("Nonrelativistic validity limit (v > 0.1 c) or non-finite state. Reduce temperature/field/dt.".into(),events,chosen_steps,midpoint_attempts);
            }
            out.gyro = out.gyro.max(qm.abs() * length(bm) * h);
            let dx = position[0] - old[0];
            let dy = position[1] - old[1];
            let denom = dx * dx + dy * dy;
            let nearest = (-(old[0] * dx + old[1] * dy) / denom.max(1e-30)).clamp(0.0, 1.0);
            let minimum_r =
                ((old[0] + nearest * dx).powf(2.0) + (old[1] + nearest * dy).powf(2.0)).sqrt();
            let planet_fraction = if minimum_r <= c.radius_m {
                circle_root(
                    2.0 * (old[0] * dx + old[1] * dy),
                    length(old).powf(2.0) - c.radius_m * c.radius_m,
                    denom,
                )
            } else {
                2.0
            };
            let satellite_fraction = if c.satellite_enabled && c.satellite_absorbing {
                satellite_hit_fraction(
                    old,
                    position,
                    fields::satellite_position(c, now),
                    fields::satellite_position(c, now + h),
                    c.sat_radius_m,
                )
            } else {
                2.0
            };
            let impact = first_impact(planet_fraction, satellite_fraction);
            let hit_fraction = impact.map_or(2.0, |hit| hit.fraction);
            if c.pressure_probe_enabled
                && old[0] < c.pressure_probe_x_m
                && position[0] >= c.pressure_probe_x_m
                && dx > 0.0
            {
                let f = (c.pressure_probe_x_m - old[0]) / dx;
                let y = old[1] + f * dy;
                if f <= hit_fraction && y.abs() <= c.pressure_probe_halfheight_m {
                    out.probe_number += p.weight;
                    out.probe_momentum +=
                        p.weight * p.mass * (p.v[0] + (velocity[0] - p.v[0]) * f).max(0.0);
                    out.probe_count += 1;
                    events.push(ParticleEvent {
                        kind: EventKind::Probe,
                        time_s: now + f * h,
                        fraction: f,
                        substep: substeps,
                    });
                }
            }
            if let Some(boundary) = self.fields.confinement().filter(|_| c.planet_field_enabled) {
                if !p.entry_exposure_seen.unwrap_or(false) {
                    let f = boundary.crossing_fraction(old, position, now, h);
                    if f <= hit_fraction && f <= 1.0 {
                        p.entry_exposure_seen = Some(true);
                        out.exposure_event = true;
                        events.push(ParticleEvent {
                            kind: EventKind::Exposure,
                            time_s: now + f * h,
                            fraction: f,
                            substep: substeps,
                        });
                    }
                }
                if !p.entry_boundary_seen.unwrap_or(false) {
                    let f = boundary.boundary_crossing_fraction(old, position, now, h);
                    if f <= hit_fraction && f <= 1.0 {
                        let cross = [old[0] + f * dx, old[1] + f * dy, 0.0];
                        let normal = confined::boundary_normal(cross);
                        let inside = add(cross, mul(normal, -1e-8 * c.radius_m));
                        let field =
                            self.fields
                                .magnetic(inside, now + f * h, self.shield, Layer::Combined);
                        p.entry_boundary_seen = Some(true);
                        p.entry_boundary_theta_deg =
                            Some(cross[1].atan2(-cross[0]) * (180.0 / std::f64::consts::PI));
                        p.entry_boundary_bn_ratio =
                            Some(dot(field, normal).abs() / length(field).max(1e-30));
                        p.entry_boundary_vz_fraction =
                            Some(velocity[2].abs() / length(velocity).max(1e-30));
                        events.push(ParticleEvent {
                            kind: EventKind::Boundary,
                            time_s: now + f * h,
                            fraction: f,
                            substep: substeps,
                        });
                    }
                }
                if !p.entry_shell_seen.unwrap_or(false)
                    && length(old) > 1.5 * c.radius_m
                    && minimum_r <= 1.5 * c.radius_m
                {
                    let f = circle_root(
                        2.0 * (old[0] * dx + old[1] * dy),
                        length(old).powf(2.0) - (1.5 * c.radius_m).powf(2.0),
                        denom,
                    );
                    if f <= hit_fraction {
                        let crossing = [old[0] + f * dx, old[1] + f * dy, 0.0];
                        let axis = direction(c.planet_angle_deg, c.planet_elevation_deg);
                        p.entry_shell_seen = Some(true);
                        out.entry_event = CrossingEvent::Recorded(EntryEvent {
                            latitude_deg: (dot(crossing, axis) / length(crossing).max(1e-30))
                                .clamp(-1.0, 1.0)
                                .asin()
                                * (180.0 / std::f64::consts::PI),
                            day: crossing[0] < 0.0,
                            weight: p.weight,
                            boundary_theta_deg: p.entry_boundary_theta_deg,
                            boundary_bn_ratio: p.entry_boundary_bn_ratio,
                            boundary_vz_fraction: p.entry_boundary_vz_fraction,
                        });
                        events.push(ParticleEvent {
                            kind: EventKind::Shell,
                            time_s: now + f * h,
                            fraction: f,
                            substep: substeps,
                        });
                    }
                }
            }
            let plane = c.measurement_x_r * c.radius_m;
            let measurement =
                if !p.measured && c.measurement_kind == MeasurementKind::PlanetExposure {
                    self.fields
                        .confinement()
                        .map(|b| b.crossing_fraction(old, position, now, h))
                        .filter(|&f| f <= hit_fraction && f <= 1.0)
                } else if !p.measured && old[0] < plane && position[0] >= plane && dx > 0.0 {
                    let f = (plane - old[0]) / dx;
                    if f <= hit_fraction
                        && (old[1] + f * dy).abs() <= c.measurement_halfheight_r * c.radius_m
                    {
                        Some(f)
                    } else {
                        None
                    }
                } else {
                    None
                };
            if let Some(f) = measurement {
                p.measured = true;
                if p.kind == ParticleSpecies::Protons || c.species == Population::Electrons {
                    out.number += p.weight;
                    out.energy += p.weight * 0.5 * p.mass * dot(velocity, velocity);
                    out.deflection = (dot(p.initial_v, velocity)
                        / (length(p.initial_v) * length(velocity)).max(1e-30))
                    .clamp(-1.0, 1.0)
                    .acos()
                        * (180.0 / std::f64::consts::PI);
                    out.count += 1;
                }
                events.push(ParticleEvent {
                    kind: EventKind::Measurement,
                    time_s: now + f * h,
                    fraction: f,
                    substep: substeps,
                });
            }
            p.p = position;
            p.v = velocity;
            if hit_fraction <= 1.0 {
                p.p = [old[0] + hit_fraction * dx, old[1] + hit_fraction * dy, 0.0];
                out.satellite_hit = impact.unwrap().kind == ImpactKind::Satellite;
                out.hit = !out.satellite_hit;
                events.push(ParticleEvent {
                    kind: if out.satellite_hit {
                        EventKind::SatelliteImpact
                    } else {
                        EventKind::PlanetImpact
                    },
                    time_s: now + hit_fraction * h,
                    fraction: hit_fraction,
                    substep: substeps,
                });
                break;
            }
            remaining -= h;
            elapsed += h;
            substeps += 1;
            if position[0] < d.xmin || position[0] > d.xmax || position[1].abs() > d.height {
                break;
            }
        }
        let outside = p.p[0] < d.xmin || p.p[0] > d.xmax || p.p[1].abs() > d.height;
        let domain_retired = outside && !out.hit && !out.satellite_hit;
        if domain_retired {
            events.push(ParticleEvent {
                kind: EventKind::DomainExit,
                time_s: time_s + elapsed,
                fraction: 1.0,
                substep: substeps.saturating_sub(1),
            });
        }
        out.alive = !out.hit && !out.satellite_hit && !outside;
        out.elapsed = elapsed;
        out.particle = p;
        AdvanceReport {
            outcome: StepOutcome::Advanced(out),
            events,
            retirement: if domain_retired {
                Some(RetirementReason::DomainExit)
            } else {
                None
            },
            substeps: chosen_steps,
            midpoint_attempts,
        }
    }
}
