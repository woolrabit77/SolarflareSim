use crate::{
    em::*, fields, rng::GodotRng, solar, DataError, Domain, Particle, ParticleSpecies, Population,
    RngState, SimulationConfig,
};
#[derive(Clone, Debug)]
pub struct SourceState {
    pub rng: GodotRng,
    pub next_id: u64,
    pub emission_remainder: f64,
}
#[derive(Clone, Debug, serde::Serialize, serde::Deserialize)]
pub struct SourceCheckpoint {
    pub rng_state: RngState,
    pub next_id: u64,
    pub emission_remainder: f64,
}
#[derive(Clone, Debug)]
pub struct Candidate {
    pub particle: Particle,
    pub accepted: bool,
    pub before: RngState,
    pub after: RngState,
}
impl SourceState {
    pub fn checkpoint(&self) -> SourceCheckpoint {
        SourceCheckpoint {
            rng_state: self.rng.state(),
            next_id: self.next_id,
            emission_remainder: self.emission_remainder,
        }
    }
    pub fn restore(
        c: &SimulationConfig,
        d: &Domain,
        time: f64,
        s: SourceCheckpoint,
    ) -> Result<Self, DataError> {
        let source = Self {
            rng: GodotRng::restore(s.rng_state),
            next_id: s.next_id,
            emission_remainder: s.emission_remainder,
        };
        source.validate_request(c, d, time, 0)?;
        Ok(source)
    }
    fn validate_request(
        &self,
        c: &SimulationConfig,
        d: &Domain,
        time: f64,
        attempts: u64,
    ) -> Result<(), DataError> {
        c.validate()?;
        let valid_domain = d.xmin.is_finite()
            && d.xmax.is_finite()
            && d.height.is_finite()
            && d.xmin < d.xmax
            && d.height > 0.0
            && (d.xmax - d.xmin).is_finite()
            && (d.xmin as f32).is_finite()
            && (d.xmax as f32).is_finite()
            && ((d.xmax as f32) - (d.xmin as f32)).is_finite()
            && ((d.height as f32) * 2.0).is_finite();
        if !valid_domain
            || !time.is_finite()
            || time < 0.0
            || !(0.0..1.0).contains(&self.emission_remainder)
            || self.next_id > i64::MAX as u64
            || attempts > i64::MAX as u64 - self.next_id
        {
            return Err(DataError::new(
                "source",
                "invalid domain, time, remainder or ID cursor",
            ));
        }
        Ok(())
    }
    pub fn new(config: &SimulationConfig) -> Result<Self, DataError> {
        config.validate()?;
        Ok(Self {
            rng: GodotRng::seeded(config.numerical.seed),
            next_id: 0,
            emission_remainder: 0.0,
        })
    }
    fn species(config: &SimulationConfig) -> &'static [ParticleSpecies] {
        match config.physics.species {
            Population::Protons => &[ParticleSpecies::Protons],
            Population::Electrons => &[ParticleSpecies::Electrons],
            Population::Both => &[ParticleSpecies::Protons, ParticleSpecies::Electrons],
        }
    }
    fn sample(
        &mut self,
        config: &SimulationConfig,
        domain: &Domain,
        time: f64,
        x: f64,
        initial: bool,
        species: &ParticleSpecies,
    ) -> Candidate {
        let c = &config.physics;
        let w = fields::wind_vacuum(c, domain, time, x);
        let electron = *species == ParticleSpecies::Electrons;
        let mass = if electron { ME } else { c.ion_mass_kg };
        let charge = if electron { -QE } else { c.ion_charge_c };
        let temp = if electron {
            w.electron_temperature
        } else {
            w.temperature
        };
        let sigma = (KB * temp / mass).sqrt();
        let before = self.rng.state();
        let v = [
            w.u[0] + self.rng.normal(0.0, sigma),
            w.u[1] + self.rng.normal(0.0, sigma),
            self.rng.normal(0.0, sigma),
        ];
        let y = self.rng.range(-domain.height, domain.height);
        let length_x = domain.xmax - domain.xmin;
        let density = w.density * if electron { c.ion_charge_c / QE } else { 1.0 };
        let rate = config.numerical.tracers as f64 * c.speed_m_s / length_x;
        let weight = if initial {
            density * length_x * 2.0 * domain.height / config.numerical.tracers as f64
        } else {
            density * v[0].max(0.0) * 2.0 * domain.height / rate
        };
        let particle = Particle {
            id: self.next_id,
            born_time_s: time,
            p: [x, y, 0.0],
            v,
            initial_v: v,
            mass,
            charge,
            weight,
            kind: species.clone(),
            measured: false,
            source_y_m: Some(y),
            entry_shell_seen: None,
            entry_boundary_seen: None,
            entry_exposure_seen: None,
            entry_boundary_theta_deg: None,
            entry_boundary_bn_ratio: None,
            entry_boundary_vz_fraction: None,
        };
        self.next_id += 1;
        let accepted = if initial {
            length(particle.p) >= c.radius_m
        } else {
            weight > 0.0
        };
        Candidate {
            particle,
            accepted,
            before,
            after: self.rng.state(),
        }
    }
    pub fn initialize(
        &mut self,
        c: &SimulationConfig,
        d: &Domain,
        time: f64,
    ) -> Result<Vec<Candidate>, DataError> {
        let attempts = if solar::enabled(&c.physics) {
            0
        } else {
            c.numerical
                .tracers
                .checked_mul(Self::species(c).len() as u64)
                .ok_or_else(|| DataError::new("tracers", "candidate count overflow"))?
        };
        self.validate_request(c, d, time, attempts)?;
        if solar::enabled(&c.physics) {
            return Ok(Vec::new());
        }
        let mut draws = Vec::new();
        for _ in 0..c.numerical.tracers {
            let x = self.rng.range(d.xmin, d.xmax);
            for species in Self::species(c) {
                draws.push(self.sample(c, d, time, x, true, species));
            }
        }
        Ok(draws)
    }
    fn emission_request(
        &self,
        c: &SimulationConfig,
        d: &Domain,
        time: f64,
    ) -> Result<(f64, usize), DataError> {
        self.validate_request(c, d, time, 0)?;
        let w = fields::wind_vacuum(&c.physics, d, time, d.xmin);
        let rate = if w.present {
            c.numerical.tracers as f64 * c.physics.speed_m_s / (d.xmax - d.xmin)
        } else {
            0.0
        };
        let remainder = self.emission_remainder + rate * c.numerical.dt_s;
        let attempts = remainder.floor() * Self::species(c).len() as f64;
        if !remainder.is_finite() || remainder < 0.0 {
            return Err(DataError::new("injection", "invalid source remainder"));
        }
        if attempts > 10000.0 {
            return Err(DataError::new("population", "population budget exceeded"));
        }
        if self.next_id > i64::MAX as u64 - attempts as u64 {
            return Err(DataError::new("next_id", "source ID range exhausted"));
        }
        Ok((remainder, attempts as usize))
    }
    pub fn planned_attempts(
        &self,
        c: &SimulationConfig,
        d: &Domain,
        time: f64,
    ) -> Result<usize, DataError> {
        self.emission_request(c, d, time).map(|(_, n)| n)
    }
    /// Source generation only. The caller owns particle survival and step commit.
    pub fn emit(
        &mut self,
        c: &SimulationConfig,
        d: &Domain,
        time: f64,
    ) -> Result<Vec<Candidate>, DataError> {
        let (mut remainder, _) = self.emission_request(c, d, time)?;
        let mut draws = Vec::new();
        while remainder >= 1.0 {
            for species in Self::species(c) {
                draws.push(self.sample(c, d, time, d.xmin, false, species));
            }
            remainder -= 1.0;
        }
        self.emission_remainder = remainder;
        Ok(draws)
    }
}
