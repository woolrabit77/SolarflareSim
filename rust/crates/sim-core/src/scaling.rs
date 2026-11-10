//! Pressure-balance theory, supplied with engine-independent physical settings.
use crate::{em::*, fields, Geometry, PhysicsConfig};
use serde::{Deserialize, Serialize};
const GAMMA: f64 = 5.0 / 3.0;
const COMPRESSION: f64 = 2.0;
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct Upstream {
    pub density_m3: f64,
    pub speed_m_s: f64,
    pub ion_temperature_k: f64,
    pub electron_temperature_k: f64,
    pub imf_t: f64,
    pub dynamic_pressure_pa: f64,
    pub thermal_pressure_pa: f64,
    pub magnetic_pressure_pa: f64,
    pub total_pressure_pa: f64,
    pub sound_speed_m_s: f64,
    pub thermal_speed_m_s: f64,
}
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct Shadow {
    pub length_m: f64,
    pub half_width_at_planet_m: f64,
    pub slope: f64,
}
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct Regime {
    pub id: RegimeId,
    pub ion_inertial_m: f64,
    pub boundary_gyroradius_m: f64,
    pub upstream_gyroradius_m: f64,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum RegimeId {
    None,
    Fluid,
    Kinetic,
    Transition,
}
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct Summary {
    pub wind: Upstream,
    pub balance_field_t: f64,
    pub boundary_field_t: f64,
    pub distance_m: f64,
    pub bubble_m: f64,
    pub shadow: Shadow,
    pub required_radius_m: f64,
    pub required_moment: f64,
    pub earth_moment_ratio: f64,
    pub planet_standoff_m: f64,
    pub bow_shock_m: f64,
    pub inside_planet_magnetosphere: bool,
    pub regime: Regime,
}
pub fn upstream(c: &PhysicsConfig) -> Upstream {
    let d = c.distance_au;
    let n = c.density_1au_m3 / (d * d);
    let ti = c.temperature_1au_k * d.powf(-0.7);
    let te = c.electron_temperature_1au_k * d.powf(-0.7);
    let b1 = mul(direction(c.imf_angle_deg, c.imf_elevation_deg), c.imf_1au_t);
    let b = length([b1[0] / (d * d), b1[1] / d, b1[2] / d]);
    let pdyn = n * c.ion_mass_kg * c.speed_m_s * c.speed_m_s;
    let pth = n * KB * (ti + te * c.ion_charge_c / QE);
    let pb = magnetic_pressure(b);
    Upstream {
        density_m3: n,
        speed_m_s: c.speed_m_s,
        ion_temperature_k: ti,
        electron_temperature_k: te,
        imf_t: b,
        dynamic_pressure_pa: pdyn,
        thermal_pressure_pa: pth,
        magnetic_pressure_pa: pb,
        total_pressure_pa: pdyn + pth + pb,
        sound_speed_m_s: (GAMMA * KB * (ti + te) / c.ion_mass_kg).sqrt(),
        thermal_speed_m_s: (KB * ti / c.ion_mass_kg).sqrt(),
    }
}
pub fn balance_field(pressure: f64) -> f64 {
    (2.0 * MU0 * pressure.max(0.0)).sqrt() / COMPRESSION
}
pub fn satellite_config(c: &PhysicsConfig, scale: f64) -> PhysicsConfig {
    let mut s = c.clone();
    s.shield_on = true;
    s.satellite_enabled = true;
    s.planet_field_enabled = false;
    s.sat_moment_am2 *= scale;
    s.sat_ampere_turns *= scale;
    for source in &mut s.custom_sources {
        source.moment_am2 *= scale;
    }
    s
}
pub fn sunward_field(c: &PhysicsConfig, r: f64) -> f64 {
    let center = fields::satellite_position(c, 0.0);
    length(fields::satellite_field(
        c,
        [center[0] - r, center[1], 0.0],
        0.0,
    ))
}
pub fn bubble_radius(c: &PhysicsConfig, pressure: f64) -> f64 {
    if c.geometry == Geometry::Toroidal {
        return f64::NAN;
    }
    let target = balance_field(pressure);
    let s = satellite_config(c, 1.0);
    let inner = s.sat_radius_m.max(1.0);
    if target <= 0.0 || sunward_field(&s, inner) < target {
        return f64::NAN;
    }
    let mut outer = inner;
    for _ in 0..80 {
        outer *= 2.0;
        if sunward_field(&s, outer) < target {
            break;
        }
    }
    if sunward_field(&s, outer) >= target {
        return f64::INFINITY;
    }
    let mut lo = outer * 0.5;
    let mut hi = outer;
    for _ in 0..60 {
        let mid = (lo * hi).sqrt();
        if sunward_field(&s, mid) >= target {
            lo = mid
        } else {
            hi = mid
        }
    }
    (lo * hi).sqrt()
}
pub fn reference_moment(c: &PhysicsConfig) -> f64 {
    match c.geometry {
        Geometry::Toroidal => c.sat_ampere_turns,
        Geometry::Custom => c
            .custom_sources
            .iter()
            .fold(0.0_f64, |m, s| m.max(s.moment_am2.abs())),
        _ => c.sat_moment_am2,
    }
}
pub fn required_moment(c: &PhysicsConfig, radius: f64, pressure: f64) -> f64 {
    if c.geometry == Geometry::Toroidal {
        return f64::INFINITY;
    }
    let reference = reference_moment(c).abs();
    if reference == 0.0 && c.geometry == Geometry::Custom {
        return f64::INFINITY;
    }
    let mut unit = satellite_config(
        c,
        if reference > 0.0 {
            1.0 / reference
        } else {
            1.0
        },
    );
    if reference == 0.0 {
        unit.sat_moment_am2 = 1.0
    }
    let b = sunward_field(&unit, radius.max(unit.sat_radius_m * 1.0001));
    if b > 0.0 {
        balance_field(pressure) / b
    } else {
        f64::INFINITY
    }
}
pub fn planet_standoff(c: &PhysicsConfig, pressure: f64) -> f64 {
    if !c.planet_field_enabled || c.planet_b_t <= 0.0 {
        return f64::NAN;
    }
    let target = balance_field(pressure);
    let r = c.radius_m;
    if length(fields::planet_field(c, [-r, 0.0, 0.0])) < target {
        return f64::NAN;
    }
    let mut lo = r;
    let mut hi = r * 2.0;
    while length(fields::planet_field(c, [-hi, 0.0, 0.0])) >= target && hi < r * 1e4 {
        hi *= 2.0
    }
    for _ in 0..60 {
        let mid = (lo * hi).sqrt();
        if length(fields::planet_field(c, [-mid, 0.0, 0.0])) >= target {
            lo = mid
        } else {
            hi = mid
        }
    }
    (lo * hi).sqrt()
}
pub fn bow_shock(c: &PhysicsConfig, w: &Upstream, magnetopause: f64) -> f64 {
    let fast2 =
        (w.imf_t * w.imf_t / MU0 + GAMMA * w.thermal_pressure_pa) / (w.density_m3 * c.ion_mass_kg);
    let mach2 = w.speed_m_s * w.speed_m_s / fast2.max(1e-30);
    if !magnetopause.is_finite() || mach2 <= 1.05 * 1.05 {
        return f64::NAN;
    }
    magnetopause * (1.0 + 0.81 * ((GAMMA - 1.0) * mach2 + 2.0) / ((GAMMA + 1.0) * (mach2 - 1.0)))
}
pub fn refill_slope(w: &Upstream) -> f64 {
    w.sound_speed_m_s / w.speed_m_s.max(1.0)
}
pub fn required_radius(w: &Upstream, half_width: f64, distance: f64) -> f64 {
    half_width + distance * refill_slope(w)
}
pub fn shadow(w: &Upstream, bubble: f64, distance: f64) -> Shadow {
    let slope = refill_slope(w);
    if !bubble.is_finite() {
        return Shadow {
            length_m: if bubble.is_nan() { 0.0 } else { f64::INFINITY },
            half_width_at_planet_m: 0.0,
            slope,
        };
    }
    Shadow {
        length_m: bubble / slope.max(1e-12),
        half_width_at_planet_m: (bubble - distance * slope).max(0.0),
        slope,
    }
}
pub fn ion_inertial_length(w: &Upstream, c: &PhysicsConfig) -> f64 {
    let omega = (w.density_m3 * c.ion_charge_c * c.ion_charge_c
        / (8.8541878128e-12 * c.ion_mass_kg))
        .sqrt();
    299792458.0 / omega.max(1e-30)
}
pub fn gyroradius(c: &PhysicsConfig, speed: f64, b: f64) -> f64 {
    if b > 0.0 {
        c.ion_mass_kg * speed / (c.ion_charge_c * b)
    } else {
        f64::INFINITY
    }
}
pub fn regime(c: &PhysicsConfig, w: &Upstream, bubble: f64, pressure: f64) -> Regime {
    let di = ion_inertial_length(w, c);
    let rb = gyroradius(c, w.speed_m_s, balance_field(pressure) * COMPRESSION);
    let id = if c.geometry == Geometry::Toroidal || bubble.is_nan() {
        RegimeId::None
    } else if bubble >= 10.0 * di && bubble >= 10.0 * rb {
        RegimeId::Fluid
    } else if bubble < di && bubble < rb {
        RegimeId::Kinetic
    } else {
        RegimeId::Transition
    };
    Regime {
        id,
        ion_inertial_m: di,
        boundary_gyroradius_m: rb,
        upstream_gyroradius_m: gyroradius(c, w.speed_m_s, w.imf_t),
    }
}
pub fn summary(c: &PhysicsConfig, half_width: f64) -> Summary {
    let w = upstream(c);
    let p = w.total_pressure_pa;
    let distance = -fields::satellite_position(c, 0.0)[0];
    let bubble = bubble_radius(c, p);
    let need_r = required_radius(&w, half_width, distance);
    let need_m = required_moment(c, need_r, p);
    let mut planet = c.clone();
    planet.planet_field_enabled = true;
    let mp = planet_standoff(&planet, p);
    Summary {
        balance_field_t: balance_field(p),
        boundary_field_t: balance_field(p) * COMPRESSION,
        distance_m: distance,
        bubble_m: bubble,
        shadow: shadow(&w, bubble, distance),
        required_radius_m: need_r,
        required_moment: need_m,
        earth_moment_ratio: if c.geometry != Geometry::Toroidal {
            need_m / 8e22
        } else {
            f64::INFINITY
        },
        planet_standoff_m: mp,
        bow_shock_m: bow_shock(c, &w, mp),
        inside_planet_magnetosphere: c.planet_field_enabled && mp.is_finite() && distance < mp,
        regime: regime(c, &w, bubble, p),
        wind: w,
    }
}
/// Scientific f64 points. The Godot display adapter may round these to Vector2.
pub fn requirement_curve(
    c: &PhysicsConfig,
    half_width: f64,
    d_min: f64,
    d_max: f64,
    count: usize,
) -> Result<Vec<[f64; 2]>, crate::DataError> {
    if count < 2
        || !half_width.is_finite()
        || half_width < 0.0
        || !d_min.is_finite()
        || !d_max.is_finite()
        || d_min <= 0.0
        || d_max < d_min
    {
        return Err(crate::DataError::new("curve", "invalid log spacing"));
    }
    let w = upstream(c);
    let mut points = Vec::new();
    for i in 0..count {
        let d = d_min * (d_max / d_min).powf(i as f64 / (count - 1) as f64);
        let m = required_moment(c, required_radius(&w, half_width, d), w.total_pressure_pa);
        if m.is_finite() && m > 0.0 {
            points.push([d, m]);
        }
    }
    Ok(points)
}
