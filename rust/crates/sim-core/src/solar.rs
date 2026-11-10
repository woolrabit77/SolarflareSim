use crate::em::{AU, RSUN};
use crate::{PhysicsConfig, SourceMode};
pub fn enabled(c: &PhysicsConfig) -> bool {
    c.source_mode == SourceMode::SolarLaunch
}
pub fn flight_distance(c: &PhysicsConfig, x: f64) -> f64 {
    (c.distance_au * AU + x - RSUN).max(0.0)
}
pub fn quiet_arrival(c: &PhysicsConfig, x: f64) -> f64 {
    if enabled(c) {
        flight_distance(c, x) / c.speed_m_s
    } else {
        0.0
    }
}
pub fn storm_arrival(c: &PhysicsConfig, x: f64) -> f64 {
    c.storm_start_s
        + if enabled(c) {
            flight_distance(c, x) / c.storm_speed_m_s
        } else {
            0.0
        }
}
pub fn first_arrival(c: &PhysicsConfig, x: f64) -> f64 {
    let quiet = quiet_arrival(c, x);
    if !enabled(c) {
        0.0
    } else if c.storm_enabled {
        quiet.min(storm_arrival(c, x))
    } else {
        quiet
    }
}
pub fn next_inflow(c: &PhysicsConfig, now: f64, x: f64) -> f64 {
    if !enabled(c) {
        return now;
    }
    let quiet = quiet_arrival(c, x);
    if now >= quiet {
        return now;
    }
    if c.storm_enabled {
        let storm = storm_arrival(c, x);
        if now >= storm && now < storm + c.storm_duration_s {
            return now;
        }
        if storm > now {
            return quiet.min(storm);
        }
    }
    quiet
}
pub fn remaining(c: &PhysicsConfig, now: f64, x: f64) -> f64 {
    (first_arrival(c, x) - now).max(0.0)
}
