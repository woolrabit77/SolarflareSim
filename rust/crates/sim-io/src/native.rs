//! Godot's legacy Float64 ABI. Index arithmetic stays inside this adapter.
use sim_core::{DataError, Particle, ParticleSpecies};

pub fn custom_sources(s: &[f64]) -> Result<Vec<sim_core::CustomSource>, DataError> {
    if s.len() % 6 != 0 || s.len() / 6 > 32 {
        return Err(DataError::new(
            "sources",
            "expected up to 32 six-slot sources",
        ));
    }
    s.chunks_exact(6)
        .map(|v| {
            let source = sim_core::CustomSource {
                x_m: finite(v, 0)?,
                y_m: finite(v, 1)?,
                radius_m: finite(v, 2)?,
                moment_am2: finite(v, 3)?,
                angle_deg: finite(v, 4)?,
                elevation_deg: finite(v, 5)?,
            };
            if !(1.0..=1e9).contains(&source.radius_m)
                || source.x_m.abs() > 1e11
                || source.y_m.abs() > 1e11
                || source.moment_am2.abs() > 1e30
            {
                return Err(DataError::new("sources", "outside supported source range"));
            }
            Ok(source)
        })
        .collect()
}

fn length(s: &[f64], n: usize) -> Result<(), DataError> {
    if s.len() == n {
        Ok(())
    } else {
        Err(DataError::new(
            "slots",
            format!("expected {n}, got {}", s.len()),
        ))
    }
}
fn finite(s: &[f64], i: usize) -> Result<f64, DataError> {
    if s[i].is_finite() {
        Ok(s[i])
    } else {
        Err(DataError::new(
            format!("slots[{i}]"),
            "expected finite value",
        ))
    }
}
fn integer(s: &[f64], i: usize, max: u64) -> Result<u64, DataError> {
    let x = finite(s, i)?;
    if x >= 0.0 && x <= max as f64 && x.fract() == 0.0 {
        Ok(x as u64)
    } else {
        Err(DataError::new(
            format!("slots[{i}]"),
            "invalid integer or enum code",
        ))
    }
}
fn flag(s: &[f64], i: usize) -> Result<bool, DataError> {
    Ok(integer(s, i, 1)? == 1)
}
#[derive(Debug, Clone, PartialEq)]
pub struct Constants {
    pub radius_m: f64,
    pub planet_b_t: f64,
    pub planet_angle_deg: f64,
    pub planet_elevation_deg: f64,
    pub distance_au: f64,
    pub speed_m_s: f64,
    pub density_1au_m3: f64,
    pub temperature_1au_k: f64,
    pub electron_temperature_1au_k: f64,
    pub imf_1au_t: f64,
    pub imf_angle_deg: f64,
    pub imf_elevation_deg: f64,
    pub wind_angle_deg: f64,
    pub ion_mass_kg: f64,
    pub ion_charge_c: f64,
    pub sat_moment_am2: f64,
    pub sat_angle_deg: f64,
    pub sat_elevation_deg: f64,
    pub sat_radius_m: f64,
    pub sat_ampere_turns: f64,
    pub sat_distance_m: f64,
    pub sat_y_m: f64,
    pub placement: u64,
    pub orbit_phase_deg: f64,
    pub mass_kg: f64,
    pub geometry: u64,
    pub planet_field_enabled: bool,
    pub satellite_enabled: bool,
    pub artificial_field: bool,
    pub solar_launch: bool,
    pub storm_enabled: bool,
    pub storm_start_s: f64,
    pub storm_duration_s: f64,
    pub storm_speed_m_s: f64,
    pub storm_density_factor: f64,
    pub storm_b_factor: f64,
    pub storm_temperature_factor: f64,
    pub storm_imf_angle_deg: f64,
    pub xmin: f64,
    pub xmax: f64,
    pub height: f64,
    pub time_s: f64,
    pub dt_s: f64,
    pub gyro_limit_rad: f64,
    pub max_substeps: u64,
    pub measurement_x_r: f64,
    pub measurement_halfheight_r: f64,
    pub electrons_only: bool,
    pub active_count: u64,
    pub source_count: u64,
    pub confined: bool,
    pub shue_alpha: f64,
    pub exposure_enabled: bool,
    pub exposure_offset_m: f64,
    pub probe_enabled: bool,
    pub probe_x_m: f64,
    pub probe_halfheight_m: f64,
    pub satellite_absorbing: bool,
    /// quiet, storm and absent phase for each body. Positive infinity means unbounded.
    pub standoff_m: [[f64; 3]; 2],
    pub image_positions: [[f64; 2]; 17],
    pub image_moments: [[[f64; 3]; 17]; 4],
}

pub fn constants(s: &[f64]) -> Result<Constants, DataError> {
    length(s, 302)?;
    for (i, &x) in s.iter().enumerate().take(57).skip(51) {
        if x.is_nan() || x < 0.0 {
            return Err(DataError::new(
                format!("slots[{i}]"),
                "invalid standoff radius",
            ));
        }
    }
    for i in 60..298 {
        finite(s, i)?;
    }
    Ok(Constants {
        radius_m: finite(s, 0)?,
        planet_b_t: finite(s, 1)?,
        planet_angle_deg: finite(s, 2)?,
        planet_elevation_deg: finite(s, 3)?,
        distance_au: finite(s, 4)?,
        speed_m_s: finite(s, 5)?,
        density_1au_m3: finite(s, 6)?,
        temperature_1au_k: finite(s, 7)?,
        electron_temperature_1au_k: finite(s, 8)?,
        imf_1au_t: finite(s, 9)?,
        imf_angle_deg: finite(s, 10)?,
        imf_elevation_deg: finite(s, 11)?,
        wind_angle_deg: finite(s, 12)?,
        ion_mass_kg: finite(s, 13)?,
        ion_charge_c: finite(s, 14)?,
        sat_moment_am2: finite(s, 15)?,
        sat_angle_deg: finite(s, 16)?,
        sat_elevation_deg: finite(s, 17)?,
        sat_radius_m: finite(s, 18)?,
        sat_ampere_turns: finite(s, 19)?,
        sat_distance_m: finite(s, 20)?,
        sat_y_m: finite(s, 21)?,
        placement: integer(s, 22, 2)?,
        orbit_phase_deg: finite(s, 23)?,
        mass_kg: finite(s, 24)?,
        geometry: integer(s, 25, 3)?,
        planet_field_enabled: flag(s, 26)?,
        satellite_enabled: flag(s, 27)?,
        artificial_field: flag(s, 28)?,
        solar_launch: flag(s, 29)?,
        storm_enabled: flag(s, 30)?,
        storm_start_s: finite(s, 31)?,
        storm_duration_s: finite(s, 32)?,
        storm_speed_m_s: finite(s, 33)?,
        storm_density_factor: finite(s, 34)?,
        storm_b_factor: finite(s, 35)?,
        storm_temperature_factor: finite(s, 36)?,
        storm_imf_angle_deg: finite(s, 37)?,
        xmin: finite(s, 38)?,
        xmax: finite(s, 39)?,
        height: finite(s, 40)?,
        time_s: finite(s, 41)?,
        dt_s: finite(s, 42)?,
        gyro_limit_rad: finite(s, 43)?,
        max_substeps: integer(s, 44, 65536)?,
        measurement_x_r: finite(s, 45)?,
        measurement_halfheight_r: finite(s, 46)?,
        electrons_only: flag(s, 47)?,
        active_count: integer(s, 48, 10000)?,
        source_count: integer(s, 49, 32)?,
        confined: flag(s, 50)?,
        shue_alpha: finite(s, 57)?,
        exposure_enabled: flag(s, 58)?,
        exposure_offset_m: finite(s, 59)?,
        probe_enabled: flag(s, 298)?,
        probe_x_m: finite(s, 299)?,
        probe_halfheight_m: finite(s, 300)?,
        satellite_absorbing: flag(s, 301)?,
        standoff_m: std::array::from_fn(|i| std::array::from_fn(|j| s[51 + 3 * i + j])),
        image_positions: std::array::from_fn(|i| [s[60 + 2 * i], s[61 + 2 * i]]),
        image_moments: std::array::from_fn(|b| {
            std::array::from_fn(|i| std::array::from_fn(|j| s[94 + 51 * b + 3 * i + j]))
        }),
    })
}
impl Constants {
    pub fn slots(&self) -> [f64; 302] {
        let mut out = [0.0; 302];
        out[0] = self.radius_m;
        out[1] = self.planet_b_t;
        out[2] = self.planet_angle_deg;
        out[3] = self.planet_elevation_deg;
        out[4] = self.distance_au;
        out[5] = self.speed_m_s;
        out[6] = self.density_1au_m3;
        out[7] = self.temperature_1au_k;
        out[8] = self.electron_temperature_1au_k;
        out[9] = self.imf_1au_t;
        out[10] = self.imf_angle_deg;
        out[11] = self.imf_elevation_deg;
        out[12] = self.wind_angle_deg;
        out[13] = self.ion_mass_kg;
        out[14] = self.ion_charge_c;
        out[15] = self.sat_moment_am2;
        out[16] = self.sat_angle_deg;
        out[17] = self.sat_elevation_deg;
        out[18] = self.sat_radius_m;
        out[19] = self.sat_ampere_turns;
        out[20] = self.sat_distance_m;
        out[21] = self.sat_y_m;
        out[22] = self.placement as f64;
        out[23] = self.orbit_phase_deg;
        out[24] = self.mass_kg;
        out[25] = self.geometry as f64;
        out[26] = self.planet_field_enabled as u8 as f64;
        out[27] = self.satellite_enabled as u8 as f64;
        out[28] = self.artificial_field as u8 as f64;
        out[29] = self.solar_launch as u8 as f64;
        out[30] = self.storm_enabled as u8 as f64;
        out[31] = self.storm_start_s;
        out[32] = self.storm_duration_s;
        out[33] = self.storm_speed_m_s;
        out[34] = self.storm_density_factor;
        out[35] = self.storm_b_factor;
        out[36] = self.storm_temperature_factor;
        out[37] = self.storm_imf_angle_deg;
        out[38] = self.xmin;
        out[39] = self.xmax;
        out[40] = self.height;
        out[41] = self.time_s;
        out[42] = self.dt_s;
        out[43] = self.gyro_limit_rad;
        out[44] = self.max_substeps as f64;
        out[45] = self.measurement_x_r;
        out[46] = self.measurement_halfheight_r;
        out[47] = self.electrons_only as u8 as f64;
        out[48] = self.active_count as f64;
        out[49] = self.source_count as f64;
        out[50] = self.confined as u8 as f64;
        out[57] = self.shue_alpha;
        out[58] = self.exposure_enabled as u8 as f64;
        out[59] = self.exposure_offset_m;
        out[298] = self.probe_enabled as u8 as f64;
        out[299] = self.probe_x_m;
        out[300] = self.probe_halfheight_m;
        out[301] = self.satellite_absorbing as u8 as f64;
        for (i, point) in self.standoff_m.iter().enumerate() {
            out[51 + i * 3..54 + i * 3].copy_from_slice(point);
        }
        for (i, point) in self.image_positions.iter().enumerate() {
            out[60 + i * 2..62 + i * 2].copy_from_slice(point);
        }
        for (b, block) in self.image_moments.iter().enumerate() {
            for (i, point) in block.iter().enumerate() {
                let start = 94 + b * 51 + i * 3;
                out[start..start + 3].copy_from_slice(point);
            }
        }
        out
    }
}
#[derive(Debug, Clone, PartialEq)]
pub struct ParticleRecord {
    pub px: f64,
    pub py: f64,
    pub pz: f64,
    pub vx: f64,
    pub vy: f64,
    pub vz: f64,
    pub initial_vx: f64,
    pub initial_vy: f64,
    pub initial_vz: f64,
    pub mass: f64,
    pub charge: f64,
    pub weight: f64,
    pub electron: bool,
    pub measured: bool,
    pub id: u64,
    pub error_code: u64,
    pub alive: bool,
    pub hit: bool,
    pub number: f64,
    pub energy_j: f64,
    pub crossings: u64,
    pub deflection_deg: f64,
    pub max_gyro_rad: f64,
    pub elapsed_s: f64,
    pub entry_shell_seen: bool,
    pub entry_boundary_seen: bool,
    pub boundary_theta_deg: f64,
    pub boundary_bn_ratio: f64,
    pub boundary_vz_fraction: f64,
    pub shell_event: bool,
    pub latitude_deg: f64,
    pub day: bool,
    pub entry_exposure_seen: bool,
    pub exposure_event: bool,
    pub reserved: f64,
    pub probe_number: f64,
    pub probe_momentum: f64,
    pub probe_count: u64,
    pub satellite_hit: bool,
}

pub fn particle_record(s: &[f64]) -> Result<ParticleRecord, DataError> {
    length(s, 39)?;
    if s[2] != 0.0 || s[34] != 0.0 {
        return Err(DataError::new("position/reserved", "expected zero"));
    }
    Ok(ParticleRecord {
        px: finite(s, 0)?,
        py: finite(s, 1)?,
        pz: finite(s, 2)?,
        vx: finite(s, 3)?,
        vy: finite(s, 4)?,
        vz: finite(s, 5)?,
        initial_vx: finite(s, 6)?,
        initial_vy: finite(s, 7)?,
        initial_vz: finite(s, 8)?,
        mass: finite(s, 9)?,
        charge: finite(s, 10)?,
        weight: finite(s, 11)?,
        electron: flag(s, 12)?,
        measured: flag(s, 13)?,
        id: integer(s, 14, 9007199254740991)?,
        error_code: integer(s, 15, 4)?,
        alive: flag(s, 16)?,
        hit: flag(s, 17)?,
        number: finite(s, 18)?,
        energy_j: finite(s, 19)?,
        crossings: integer(s, 20, 9007199254740991)?,
        deflection_deg: finite(s, 21)?,
        max_gyro_rad: finite(s, 22)?,
        elapsed_s: finite(s, 23)?,
        entry_shell_seen: flag(s, 24)?,
        entry_boundary_seen: flag(s, 25)?,
        boundary_theta_deg: finite(s, 26)?,
        boundary_bn_ratio: finite(s, 27)?,
        boundary_vz_fraction: finite(s, 28)?,
        shell_event: flag(s, 29)?,
        latitude_deg: finite(s, 30)?,
        day: flag(s, 31)?,
        entry_exposure_seen: flag(s, 32)?,
        exposure_event: flag(s, 33)?,
        reserved: finite(s, 34)?,
        probe_number: finite(s, 35)?,
        probe_momentum: finite(s, 36)?,
        probe_count: integer(s, 37, 9007199254740991)?,
        satellite_hit: flag(s, 38)?,
    })
}
impl ParticleRecord {
    pub fn slots(&self) -> [f64; 39] {
        let mut out = [0.0; 39];
        out[0] = self.px;
        out[1] = self.py;
        out[2] = self.pz;
        out[3] = self.vx;
        out[4] = self.vy;
        out[5] = self.vz;
        out[6] = self.initial_vx;
        out[7] = self.initial_vy;
        out[8] = self.initial_vz;
        out[9] = self.mass;
        out[10] = self.charge;
        out[11] = self.weight;
        out[12] = self.electron as u8 as f64;
        out[13] = self.measured as u8 as f64;
        out[14] = self.id as f64;
        out[15] = self.error_code as f64;
        out[16] = self.alive as u8 as f64;
        out[17] = self.hit as u8 as f64;
        out[18] = self.number;
        out[19] = self.energy_j;
        out[20] = self.crossings as f64;
        out[21] = self.deflection_deg;
        out[22] = self.max_gyro_rad;
        out[23] = self.elapsed_s;
        out[24] = self.entry_shell_seen as u8 as f64;
        out[25] = self.entry_boundary_seen as u8 as f64;
        out[26] = self.boundary_theta_deg;
        out[27] = self.boundary_bn_ratio;
        out[28] = self.boundary_vz_fraction;
        out[29] = self.shell_event as u8 as f64;
        out[30] = self.latitude_deg;
        out[31] = self.day as u8 as f64;
        out[32] = self.entry_exposure_seen as u8 as f64;
        out[33] = self.exposure_event as u8 as f64;
        out[34] = self.reserved;
        out[35] = self.probe_number;
        out[36] = self.probe_momentum;
        out[37] = self.probe_count as f64;
        out[38] = self.satellite_hit as u8 as f64;

        out
    }
}

#[derive(Clone, Debug)]
pub struct BatchParticle {
    pub record: ParticleRecord,
    pub born_time_s: f64,
    pub source_y_m: Option<f64>,
}
pub fn batch_particle(s: &[f64]) -> Result<BatchParticle, DataError> {
    length(s, 41)?;
    Ok(BatchParticle {
        record: particle_record(&s[..39])?,
        born_time_s: finite(s, 39)?,
        source_y_m: if s[40].is_nan() {
            None
        } else {
            Some(finite(s, 40)?)
        },
    })
}
impl BatchParticle {
    pub fn particle(&self) -> Result<Particle, DataError> {
        let r = &self.record;
        let p = Particle {
            id: r.id,
            p: [r.px, r.py, r.pz],
            v: [r.vx, r.vy, r.vz],
            initial_v: [r.initial_vx, r.initial_vy, r.initial_vz],
            mass: r.mass,
            charge: r.charge,
            weight: r.weight,
            kind: if r.electron {
                ParticleSpecies::Electrons
            } else {
                ParticleSpecies::Protons
            },
            measured: r.measured,
            born_time_s: self.born_time_s,
            source_y_m: self.source_y_m,
            entry_shell_seen: r.entry_shell_seen.then_some(true),
            entry_boundary_seen: r.entry_boundary_seen.then_some(true),
            entry_exposure_seen: r.entry_exposure_seen.then_some(true),
            entry_boundary_theta_deg: r.entry_boundary_seen.then_some(r.boundary_theta_deg),
            entry_boundary_bn_ratio: r.entry_boundary_seen.then_some(r.boundary_bn_ratio),
            entry_boundary_vz_fraction: r.entry_boundary_seen.then_some(r.boundary_vz_fraction),
        };
        p.validate()?;
        Ok(p)
    }
    pub fn slots(&self) -> [f64; 41] {
        let mut s = [0.0; 41];
        s[..39].copy_from_slice(&self.record.slots());
        s[39] = self.born_time_s;
        s[40] = self.source_y_m.unwrap_or(f64::NAN);
        s
    }
}
#[derive(Debug)]
pub enum BatchEvent {
    Injection {
        step: u64,
        particle: BatchParticle,
    },
    Outcome {
        start_s: f64,
        particle: BatchParticle,
    },
}
pub fn batch_event(s: &[f64], injection: bool) -> Result<BatchEvent, DataError> {
    length(s, 42)?;
    let particle = batch_particle(&s[1..])?;
    if injection {
        Ok(BatchEvent::Injection {
            step: integer(s, 0, 63)?,
            particle,
        })
    } else {
        Ok(BatchEvent::Outcome {
            start_s: finite(s, 0)?,
            particle,
        })
    }
}
#[derive(Debug, Clone, PartialEq)]
pub struct BatchHeader {
    pub steps: u64,
    pub initial: u64,
    pub injections: u64,
    pub capacity: u64,
    pub event_capacity: u64,
    pub error: u64,
    pub events: u64,
    pub survivors: u64,
    pub expired: u64,
    pub injected: u64,
    pub particle_steps: u64,
    pub max_gyro: f64,
    pub time_s: f64,
    pub reserved_13: f64,
    pub reserved_14: f64,
    pub reserved_15: f64,
}

pub fn batch_header(s: &[f64]) -> Result<BatchHeader, DataError> {
    length(s, 16)?;
    if !(1.0..=64.0).contains(&s[0])
        || s[3] > 20000.0
        || s[1] + s[2] > s[3]
        || s[6] > s[4]
        || s[7] > s[3]
        || s[13..].iter().any(|&x| x != 0.0)
    {
        return Err(DataError::new(
            "batch header",
            "invalid counts or reserved fields",
        ));
    }
    Ok(BatchHeader {
        steps: integer(s, 0, 9007199254740991)?,
        initial: integer(s, 1, 9007199254740991)?,
        injections: integer(s, 2, 9007199254740991)?,
        capacity: integer(s, 3, 9007199254740991)?,
        event_capacity: integer(s, 4, 9007199254740991)?,
        error: integer(s, 5, 9007199254740991)?,
        events: integer(s, 6, 9007199254740991)?,
        survivors: integer(s, 7, 9007199254740991)?,
        expired: integer(s, 8, 9007199254740991)?,
        injected: integer(s, 9, 9007199254740991)?,
        particle_steps: integer(s, 10, 9007199254740991)?,
        max_gyro: finite(s, 11)?,
        time_s: finite(s, 12)?,
        reserved_13: finite(s, 13)?,
        reserved_14: finite(s, 14)?,
        reserved_15: finite(s, 15)?,
    })
}
impl BatchHeader {
    pub fn slots(&self) -> [f64; 16] {
        let mut out = [0.0; 16];
        out[0] = self.steps as f64;
        out[1] = self.initial as f64;
        out[2] = self.injections as f64;
        out[3] = self.capacity as f64;
        out[4] = self.event_capacity as f64;
        out[5] = self.error as f64;
        out[6] = self.events as f64;
        out[7] = self.survivors as f64;
        out[8] = self.expired as f64;
        out[9] = self.injected as f64;
        out[10] = self.particle_steps as f64;
        out[11] = self.max_gyro;
        out[12] = self.time_s;
        out[13] = self.reserved_13;
        out[14] = self.reserved_14;
        out[15] = self.reserved_15;

        out
    }
}
