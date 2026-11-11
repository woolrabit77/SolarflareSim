//! Transactional OFF/ON simulation. Only complete paired steps become visible.
use crate::{
    em, fields,
    injection::{SourceCheckpoint, SourceState},
    particle::ParticleIntegrator,
    projector::Projector,
    solar, *,
};
pub const MODEL_VERSION: &str = "prescribed-fields-2d3v-rust/1";
pub const BACKEND: &str = "Rust CPU Float64";
#[derive(Clone, Debug, serde::Serialize, serde::Deserialize)]
#[serde(deny_unknown_fields)]
pub struct PairedCheckpoint {
    pub model: String,
    pub state: SimulationState,
    pub projector: Option<Projector>,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Branch {
    Off,
    On,
    Pair,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum PairFailureKind {
    ParticleIntegration,
    Source,
    PopulationBudget,
    StateValidation,
    CounterOverflow,
    Transit,
}
/// Progress relative to one advance_steps call, including its committed prefix on error.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct AdvanceProgress {
    pub completed_steps: u64,
    pub analytical_segments: u64,
    pub final_time_s: f64,
    pub committed_step: u64,
}
#[derive(Clone, Debug, PartialEq)]
pub struct PairFailure {
    pub branch: Branch,
    pub kind: PairFailureKind,
    pub message: String,
    pub particle_id: Option<u64>,
    pub committed_step: u64,
    pub progress: AdvanceProgress,
}
struct BranchFailure {
    kind: PairFailureKind,
    message: String,
    particle_id: Option<u64>,
}
impl From<String> for BranchFailure {
    fn from(message: String) -> Self {
        Self {
            kind: PairFailureKind::Source,
            message,
            particle_id: None,
        }
    }
}
impl std::fmt::Display for PairFailure {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(
            f,
            "{:?} at committed step {} (particle {:?}): {}",
            self.branch, self.committed_step, self.particle_id, self.message
        )
    }
}
impl std::error::Error for PairFailure {}
pub struct PairedRun {
    state: SimulationState,
    off_integrator: ParticleIntegrator,
    on_integrator: ParticleIntegrator,
    projector: Option<Projector>,
    last_error: Option<PairFailure>,
}
impl MeasurementState {
    pub fn empty(epoch: f64) -> Self {
        Self {
            crossings: 0,
            deflection_sum: 0.0,
            energy_j: 0.0,
            entry_events: vec![],
            entry_exposure_tracers: 0,
            entry_exposure_weight: 0.0,
            entry_shell_weight: 0.0,
            impact_points: vec![],
            impacts: 0,
            latitude_energy: [0.0; 18],
            latitude_number: [0.0; 18],
            latitude_samples: [0; 18],
            max_gyro: 0.0,
            measured_area_time: 0.0,
            measured_energy_sq: 0.0,
            measured_number_sq: 0.0,
            measurement_epoch_s: epoch,
            number: 0.0,
            overflow_retired: 0,
            pressure_probe_crossings: 0,
            pressure_probe_momentum: 0.0,
            pressure_probe_number: 0.0,
            satellite_boundary_overflows: 0,
            satellite_boundary_unmeasured_overflows: 0,
            satellite_impacts: 0,
            satellite_overflow_samples: vec![],
        }
    }
    fn restart_window(&mut self, epoch: f64) {
        let retired = self.overflow_retired;
        let overflows = self.satellite_boundary_overflows;
        let unmeasured = self.satellite_boundary_unmeasured_overflows;
        let samples = std::mem::take(&mut self.satellite_overflow_samples);
        *self = Self::empty(epoch);
        self.overflow_retired = retired;
        self.satellite_boundary_overflows = overflows;
        self.satellite_boundary_unmeasured_overflows = unmeasured;
        self.satellite_overflow_samples = samples;
    }
    fn accumulate(
        &mut self,
        r: &ParticleAdvance,
        epoch: f64,
        c: &SimulationConfig,
        integrator: &ParticleIntegrator,
    ) {
        let p = &r.particle;
        let count_species =
            p.kind == ParticleSpecies::Protons || c.physics.species == Population::Electrons;
        if count_species {
            if r.probe_number > 0.0 {
                self.pressure_probe_number += r.probe_number;
                self.pressure_probe_momentum += r.probe_momentum;
                self.pressure_probe_crossings += r.probe_count;
            }
            if r.exposure_event {
                self.entry_exposure_weight += p.weight;
                self.entry_exposure_tracers += 1;
            }
            if let CrossingEvent::Recorded(event) = &r.entry_event {
                self.entry_shell_weight += p.weight;
                self.entry_events.push(event.clone());
            }
        }
        if r.overflow == Some(true) {
            self.overflow_retired += 1;
            let t = epoch + r.elapsed;
            if integrator.inside_satellite_boundary(p.p, t) {
                self.satellite_boundary_overflows += 1;
                if !p.measured {
                    self.satellite_boundary_unmeasured_overflows += 1;
                }
                if c.numerical.collect_trapped_candidates == Some(true)
                    && self.satellite_overflow_samples.len() < 100
                {
                    self.satellite_overflow_samples.push(OverflowSample {
                        time_s: t,
                        particle: p.clone(),
                    });
                }
            }
        }
        if r.satellite_hit {
            self.satellite_impacts += 1;
        }
        if r.hit {
            self.impacts += 1;
            if count_species {
                let latitude = p.p[1].atan2(p.p[0].abs()) * (180.0 / std::f64::consts::PI);
                let bin = (((latitude + 90.0) / 10.0).floor() as i32).clamp(0, 17) as usize;
                self.latitude_number[bin] += p.weight;
                self.latitude_energy[bin] += p.weight * 0.5 * p.mass * em::dot(p.v, p.v);
                self.latitude_samples[bin] += 1;
            }
            self.impact_points.push([p.p[0], p.p[1]]);
            if self.impact_points.len() > 256 {
                self.impact_points.remove(0);
            }
        }
        self.number += r.number;
        self.energy_j += r.energy;
        self.measured_number_sq += r.number * r.number;
        self.measured_energy_sq += r.energy * r.energy;
        self.crossings += r.count;
        self.deflection_sum += r.deflection;
        self.max_gyro = self.max_gyro.max(r.gyro);
    }
}
fn branch_initial(c: &SimulationConfig, d: &Domain) -> Result<BranchState, DataError> {
    let mut source = SourceState::new(c)?;
    let particles = source
        .initialize(c, d, 0.0)?
        .into_iter()
        .filter(|x| x.accepted)
        .map(|x| x.particle)
        .collect();
    Ok(BranchState {
        compute_backend_actual: BACKEND.into(),
        emission_remainder: 0.0,
        expired_tracers: 0,
        injected: 0,
        next_id: source.next_id,
        particles,
        rng_state: source.rng.state(),
        time_s: 0.0,
        measurement: MeasurementState::empty(solar::first_arrival(&c.physics, d.xmin)),
    })
}
fn advance_branch(
    c: &SimulationConfig,
    d: &Domain,
    old: &BranchState,
    integrator: &ParticleIntegrator,
) -> Result<BranchState, BranchFailure> {
    let mut next = old.clone();
    let mut source = SourceState::restore(
        c,
        d,
        old.time_s,
        SourceCheckpoint {
            rng_state: old.rng_state,
            next_id: old.next_id,
            emission_remainder: old.emission_remainder,
        },
    )
    .map_err(|e| e.to_string())?;
    let mut candidates: Vec<Particle> = vec![];
    let mut expired = 0;
    for p in &old.particles {
        if integrator
            .retirement_before_advance(p, old.time_s)
            .is_some()
        {
            expired += 1;
        } else {
            candidates.push(p.clone());
        }
    }
    let population_error = || {
        BranchFailure{kind:PairFailureKind::PopulationBudget,message:"Population budget exceeded. Reduce dt/tracers or increase domain length; state was rolled back.".into(),particle_id:None}
    };
    let attempts = source.planned_attempts(c, d, old.time_s).map_err(|e| {
        if e.field == "population" {
            population_error()
        } else {
            BranchFailure::from(e.to_string())
        }
    })?;
    if candidates.len() + attempts > 10000 {
        return Err(population_error());
    }
    let draws = source.emit(c, d, old.time_s).map_err(|e| e.to_string())?;
    let mut emitted = 0;
    for draw in draws {
        if draw.accepted {
            candidates.push(draw.particle);
            emitted += 1;
        }
    }
    let mut results = Vec::with_capacity(candidates.len());
    for p in &candidates {
        match integrator.advance(p, old.time_s, c.numerical.dt_s).outcome {
            StepOutcome::Advanced(r) => results.push(r),
            StepOutcome::Failed(e) => {
                return Err(BranchFailure {
                    kind: PairFailureKind::ParticleIntegration,
                    message: e.error,
                    particle_id: Some(p.id),
                })
            }
        }
    }
    next.particles.clear();
    for result in results {
        next.measurement
            .accumulate(&result, old.time_s, c, integrator);
        if result.alive {
            next.particles.push(result.particle);
        }
    }
    next.rng_state = source.rng.state();
    next.next_id = source.next_id;
    next.emission_remainder = source.emission_remainder;
    next.expired_tracers += expired;
    next.injected += emitted;
    if c.physics.measurement_kind == MeasurementKind::PlanetExposure {
        let a = integrator.exposure_length(old.time_s).unwrap_or(f64::NAN);
        let b = integrator
            .exposure_length(old.time_s + c.numerical.dt_s)
            .unwrap_or(f64::NAN);
        if a.is_finite() && b.is_finite() {
            next.measurement.measured_area_time += 0.5
                * (a + b)
                * (old.time_s + c.numerical.dt_s
                    - old.time_s.max(old.measurement.measurement_epoch_s))
                .max(0.0);
        }
    }
    next.time_s += c.numerical.dt_s;
    next.compute_backend_actual = BACKEND.into();
    next.validate().map_err(|e| BranchFailure {
        kind: PairFailureKind::StateValidation,
        message: e.to_string(),
        particle_id: None,
    })?;
    Ok(next)
}
impl PairedRun {
    pub fn new(c: &SimulationConfig, projector: Option<Projector>) -> Result<Self, DataError> {
        c.validate()?;
        let d = fields::domain(&c.physics);
        let state = SimulationState {
            config: c.clone(),
            fixed_domain: d.clone(),
            off: branch_initial(c, &d)?,
            on: branch_initial(c, &d)?,
            step_index: 0,
            analytical_segments: 0,
            live_events: vec![],
        };
        let mut run = Self::restore(PairedCheckpoint {
            model: MODEL_VERSION.into(),
            state,
            projector,
        })?;
        if c.physics.start_at_arrival && solar::enabled(&c.physics) {
            run.advance_transit(solar::first_arrival(&c.physics, d.xmin))?;
        }
        Ok(run)
    }
    pub fn restore(checkpoint: PairedCheckpoint) -> Result<Self, DataError> {
        if checkpoint.model != MODEL_VERSION {
            return Err(DataError::new("model", "unsupported computation model"));
        }
        checkpoint.state.validate()?;
        if let Some(p) = &checkpoint.projector {
            p.validate()?;
        }
        let s = &checkpoint.state;
        let off_integrator = ParticleIntegrator::with_domain(
            &s.config,
            s.fixed_domain.clone(),
            false,
            checkpoint.projector.clone(),
        )?;
        let on_integrator = ParticleIntegrator::with_domain(
            &s.config,
            s.fixed_domain.clone(),
            true,
            checkpoint.projector.clone(),
        )?;
        Ok(Self {
            state: checkpoint.state,
            off_integrator,
            on_integrator,
            projector: checkpoint.projector,
            last_error: None,
        })
    }
    pub fn checkpoint(&self) -> PairedCheckpoint {
        PairedCheckpoint {
            model: MODEL_VERSION.into(),
            state: self.state.clone(),
            projector: self.projector.clone(),
        }
    }
    pub fn state(&self) -> &SimulationState {
        &self.state
    }
    pub fn last_error(&self) -> Option<&PairFailure> {
        self.last_error.as_ref()
    }
    pub fn stopped_by_error(&self) -> bool {
        self.last_error.is_some()
    }
    fn progress_since(&self, step: u64, segments: u64) -> AdvanceProgress {
        AdvanceProgress {
            completed_steps: self.state.step_index - step,
            analytical_segments: self.state.analytical_segments - segments,
            final_time_s: self.state.on.time_s,
            committed_step: self.state.step_index,
        }
    }
    pub fn step(&mut self) -> Result<(), PairFailure> {
        let c = &self.state.config;
        let d = &self.state.fixed_domain;
        let candidate = (|| {
            let off = advance_branch(c, d, &self.state.off, &self.off_integrator).map_err(|e| {
                PairFailure {
                    branch: Branch::Off,
                    kind: e.kind,
                    message: e.message,
                    particle_id: e.particle_id,
                    committed_step: self.state.step_index,
                    progress: self
                        .progress_since(self.state.step_index, self.state.analytical_segments),
                }
            })?;
            let on = advance_branch(c, d, &self.state.on, &self.on_integrator).map_err(|e| {
                PairFailure {
                    branch: Branch::On,
                    kind: e.kind,
                    message: e.message,
                    particle_id: e.particle_id,
                    committed_step: self.state.step_index,
                    progress: self
                        .progress_since(self.state.step_index, self.state.analytical_segments),
                }
            })?;
            let index = self
                .state
                .step_index
                .checked_add(1)
                .filter(|n| *n <= i64::MAX as u64)
                .ok_or_else(|| PairFailure {
                    branch: Branch::Pair,
                    kind: PairFailureKind::CounterOverflow,
                    message: "Step index overflow".into(),
                    particle_id: None,
                    committed_step: self.state.step_index,
                    progress: self
                        .progress_since(self.state.step_index, self.state.analytical_segments),
                })?;
            Ok::<_, PairFailure>((off, on, index))
        })();
        match candidate {
            Ok((off, on, index)) => {
                self.state.off = off;
                self.state.on = on;
                self.state.step_index = index;
                self.last_error = None;
                Ok(())
            }
            Err(e) => {
                self.last_error = Some(e.clone());
                Err(e)
            }
        }
    }
    /// Skip empty Solar flight intervals before each requested macro step.
    /// A failed macro step preserves the prefix already committed by this call.
    pub fn advance_steps(&mut self, count: u64) -> Result<AdvanceProgress, PairFailure> {
        let start_step = self.state.step_index;
        let start_segments = self.state.analytical_segments;
        for _ in 0..count {
            let transit = if self.in_transit() {
                self.advance_transit(self.next_source_event())
            } else {
                Ok(false)
            };
            let result = match transit {
                Ok(_) => self.step(),
                Err(error) => Err(PairFailure {
                    branch: Branch::Pair,
                    kind: PairFailureKind::Transit,
                    message: error.to_string(),
                    particle_id: None,
                    committed_step: self.state.step_index,
                    progress: self.progress_since(start_step, start_segments),
                }),
            };
            if let Err(mut error) = result {
                error.progress = self.progress_since(start_step, start_segments);
                self.last_error = Some(error.clone());
                return Err(error);
            }
        }
        Ok(self.progress_since(start_step, start_segments))
    }
    pub fn in_transit(&self) -> bool {
        solar::enabled(&self.state.config.physics)
            && self.state.off.particles.is_empty()
            && self.state.on.particles.is_empty()
            && self.next_source_event() > self.state.on.time_s + 1e-8
    }
    pub fn next_source_event(&self) -> f64 {
        solar::next_inflow(
            &self.state.config.physics,
            self.state.on.time_s,
            self.state.fixed_domain.xmin,
        )
    }
    pub fn advance_transit(&mut self, target: f64) -> Result<bool, DataError> {
        if !target.is_finite() {
            return Err(DataError::new("transit", "non-finite target"));
        }
        if !self.in_transit() || target < self.state.on.time_s {
            return Ok(false);
        }
        let t = target.min(self.next_source_event());
        if t <= self.state.on.time_s {
            return Ok(false);
        }
        let segments = self
            .state
            .analytical_segments
            .checked_add(1)
            .filter(|n| *n <= i64::MAX as u64)
            .ok_or_else(|| DataError::new("transit", "segment counter overflow"))?;
        self.state.off.time_s = t;
        self.state.on.time_s = t;
        self.state.analytical_segments = segments;
        Ok(true)
    }
    pub fn start_measurement(&mut self, epoch: f64) -> Result<(), DataError> {
        if !epoch.is_finite() || epoch < 0.0 {
            return Err(DataError::new("measurement_epoch_s", "invalid epoch"));
        }
        self.state.off.measurement.restart_window(epoch);
        self.state.on.measurement.restart_window(epoch);
        Ok(())
    }
    pub fn apply_satellite(&mut self, patch: SatellitePatch) -> Result<bool, DataError> {
        if self.state.live_events.len() >= 1024 {
            return Err(DataError::new("live_events", "live patch limit reached"));
        }
        let mut c = self.state.config.clone();
        let p = &mut c.physics;
        macro_rules! apply{($($key:ident),+)=>{$(if let Some(v)=&patch.$key{p.$key=v.clone();})+}}
        apply!(
            planet_field_enabled,
            satellite_enabled,
            sat_distance_m,
            sat_y_m,
            sat_radius_m,
            sat_moment_am2,
            sat_angle_deg,
            sat_elevation_deg,
            sat_ampere_turns,
            geometry,
            placement,
            orbit_phase_deg,
            custom_sources
        );
        c.validate()?;
        if c == self.state.config {
            return Ok(false);
        }
        let d = &self.state.fixed_domain;
        let p = &c.physics;
        let pos = fields::satellite_position(p, self.state.on.time_s);
        let margin = p.sat_radius_m;
        if pos[0] - margin <= d.xmin
            || pos[0] + margin >= d.xmax
            || pos[1].abs() + margin >= d.height
        {
            return Err(DataError::new("satellite", "outside fixed domain"));
        }
        let off = ParticleIntegrator::with_domain(&c, d.clone(), false, self.projector.clone())?;
        let on = ParticleIntegrator::with_domain(&c, d.clone(), true, self.projector.clone())?;
        let epoch = self.state.on.time_s.max(solar::first_arrival(p, d.xmin));
        self.state.config = c;
        self.off_integrator = off;
        self.on_integrator = on;
        self.start_measurement(epoch)?;
        self.state.live_events.push(LiveEvent {
            time_s: self.state.on.time_s,
            measurement_epoch_s: epoch,
            step_index: self.state.step_index,
            patch,
        });
        Ok(true)
    }
}
