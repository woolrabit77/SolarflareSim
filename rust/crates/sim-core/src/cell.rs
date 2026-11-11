//! One isolated paired seed/window, reliability retries and bounded diagnostics.
pub use crate::cell_metrics::summarize_entry;
use crate::*;
#[derive(Clone, Copy, Debug, serde::Serialize, serde::Deserialize)]
#[serde(deny_unknown_fields)]
pub struct CellTiming {
    pub warm_s: f64,
    pub measure_s: f64,
}
impl CellTiming {
    pub(crate) fn validate(self) -> Result<(), CellFailure> {
        if !self.warm_s.is_finite()
            || !self.measure_s.is_finite()
            || self.warm_s < 0.0
            || self.measure_s < 0.0
        {
            return Err(CellFailure::new("invalid warm-up or measurement window"));
        }
        Ok(())
    }
}
#[derive(Clone, Copy, Debug)]
pub struct TraceProgress {
    pub sample_index: usize,
    pub advances: u64,
    pub epoch: f64,
}
/// The host supplies cancellation and its monotonic 60-second diagnostic limit.
/// Tests may instead stop at an exact numerical boundary.
pub trait HostControl {
    fn cancelled(&mut self) -> bool;
    /// Reset the host's monotonic diagnostic timer once for this candidate batch.
    fn begin_trace(&mut self) {}
    fn trace_timed_out(&mut self, progress: TraceProgress) -> bool;
    fn trace_wall_limit_s(&self) -> f64;
}
/// Failure contains no scientific measurement row; callers cannot aggregate a partial cell.
#[derive(Clone, Debug, serde::Serialize, serde::Deserialize)]
#[serde(deny_unknown_fields)]
pub struct CellFailure {
    #[serde(skip)]
    pub progress: CellProgress,
    pub error: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub attempts: Option<Vec<Retry>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub shadow_iterations: Option<Vec<ShadowIteration>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub overlap: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub particle_steps: Option<u64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub wall_s: Option<f64>,
}
impl CellFailure {
    pub fn new(message: impl Into<String>) -> Self {
        Self {
            progress: CellProgress::default(),
            error: message.into(),
            attempts: None,
            shadow_iterations: None,
            overlap: None,
            particle_steps: None,
            wall_s: None,
        }
    }
}
impl std::fmt::Display for CellFailure {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "{}", self.error)
    }
}
impl std::error::Error for CellFailure {}
impl From<DataError> for CellFailure {
    fn from(e: DataError) -> Self {
        Self::new(e.to_string())
    }
}
pub type CellRunResult = Result<CellMeasurements, CellFailure>;
pub(crate) fn merge_progress(
    total: &mut CellProgress,
    next: &CellProgress,
) -> Result<(), CellFailure> {
    macro_rules! add{($($key:ident),+)=>{$(total.$key=total.$key.checked_add(next.$key).ok_or_else(||CellFailure::new("execution progress overflow"))?;)+}}
    add!(
        completed_steps,
        analytical_segments,
        particle_steps,
        completed_attempts,
        completed_shadow_iterations
    );
    if next.final_time_s.is_some() {
        total.final_time_s = next.final_time_s;
    }
    total
        .retry_history
        .extend(next.retry_history.iter().cloned());
    total
        .shadow_history
        .extend(next.shadow_history.iter().cloned());
    Ok(())
}
pub(crate) fn failure_with_prefix(mut error: CellFailure, prefix: &CellProgress) -> CellFailure {
    let mut progress = prefix.clone();
    if let Err(mut overflow) = merge_progress(&mut progress, &error.progress) {
        overflow.progress = progress;
        return overflow;
    }
    error.progress = progress;
    error
}
/// The callback is the same scientific attempt boundary as legacy run_reliable.
pub fn run_reliable_with<F>(
    c: &SimulationConfig,
    timing: CellTiming,
    control: &mut dyn HostControl,
    mut attempt: F,
) -> CellRunResult
where
    F: FnMut(&SimulationConfig, CellTiming, &mut dyn HostControl) -> CellRunResult,
{
    c.validate()?;
    timing.validate()?;
    let mut settings = c.clone();
    let mut history = vec![];
    let mut total_work = 0u64;
    let mut total_wall = None;
    let mut progress = CellProgress::default();
    for retry in 0..3 {
        if control.cancelled() {
            let mut e = CellFailure::new("cancelled");
            e.attempts = Some(history);
            e.progress = progress;
            return Err(e);
        }
        let mut row = match attempt(&settings, timing, control) {
            Ok(row) => row,
            Err(mut e) => {
                merge_progress(&mut progress, &e.progress)?;
                e.progress = progress;
                return Err(e);
            }
        };
        let mut boundary = row.execution.clone();
        boundary.particle_steps = row.particle_steps;
        merge_progress(&mut progress, &boundary)?;
        progress.completed_attempts = progress
            .completed_attempts
            .checked_add(1)
            .ok_or_else(|| CellFailure::new("attempt progress overflow"))?;
        let crossings = row
            .off_crossings
            .checked_add(row.on_crossings)
            .ok_or_else(|| CellFailure::new("crossing count overflow"))?;
        let ratio = if crossings > 0 {
            row.overflow_retired as f64 / crossings as f64
        } else if row.overflow_retired > 0 {
            f64::INFINITY
        } else {
            0.0
        };
        total_work = total_work
            .checked_add(row.particle_steps)
            .ok_or_else(|| CellFailure::new("particle work overflow"))?;
        if let Some(w) = row.wall_s {
            total_wall = Some(total_wall.unwrap_or(0.0) + w);
        }
        history.push(Retry {
            dt_s: settings.numerical.dt_s,
            retired: row.overflow_retired,
            crossings,
            retirement_ratio: ratio,
            raw_retired: row.overflow_retired_raw,
            satellite_trapped: row.satellite_trapped,
            satellite_boundary_overflows: row.satellite_boundary_overflows,
            trapped_validation: row.trapped_validation.clone(),
            trapped_validation_samples: if row.trapped_validation_samples.is_empty() {
                None
            } else {
                Some(row.trapped_validation_samples.clone())
            },
        });
        progress.retry_history.push(history.last().unwrap().clone());
        row.final_dt_s = settings.numerical.dt_s;
        row.retirement_ratio = ratio;
        row.retry_count = retry;
        row.numerically_reliable = ratio <= 0.05;
        row.numerical_status = if row.numerically_reliable {
            "정상"
        } else {
            "수치 신뢰 부족"
        }
        .into();
        if row.numerically_reliable || retry == 2 {
            row.attempts = history;
            row.particle_steps = total_work;
            row.wall_s = total_wall;
            row.execution = progress;
            return Ok(row);
        }
        settings.numerical.dt_s *= 0.5;
    }
    unreachable!()
}
pub fn assess_trapped(total: u64, completed: u64, reached: u64) -> TrappedAssessment {
    let mut result = TrappedAssessment {
        stop_reasons: None,
        samples: total,
        completed,
        reached,
        reach_fraction: if total > 0 {
            reached as f64 / total as f64
        } else {
            f64::NAN
        },
        accepted: false,
        status: "표본 부족".into(),
        dt_s: None,
        wall_s: None,
        wall_limit_s: None,
        max_substeps: None,
        scope: None,
        outcomes: None,
    };
    if total < 100 {
        return result;
    }
    if completed != total {
        result.status = "추적 미완료".into();
        return result;
    }
    if reached > completed {
        result.status = "결과 오류".into();
        return result;
    }
    result.accepted = result.reach_fraction <= 0.01;
    result.status = if result.accepted {
        "검증 통과"
    } else {
        "측정면 도달률 초과"
    }
    .into();
    result
}
pub fn trace_candidates(
    c: &SimulationConfig,
    samples: &[OverflowSample],
    table: Option<projector::Projector>,
    control: &mut dyn HostControl,
) -> Result<TrappedAssessment, CellFailure> {
    if samples.len() < 100 {
        return Ok(assess_trapped(samples.len() as u64, 0, 0));
    }
    let wall_limit = control.trace_wall_limit_s();
    if let Some(table) = &table {
        table.validate()?;
    }
    if !wall_limit.is_finite() || wall_limit < 0.0 {
        return Err(CellFailure::new("invalid trace wall limit"));
    }
    let mut settings = c.clone();
    settings.numerical.max_substeps = 65536;
    settings.numerical.experiment_mode = true;
    settings.numerical.substep_overflow = Some(OverflowPolicy::Retire);
    settings.numerical.collect_trapped_candidates = Some(false);
    settings.execution.batch_discard_on_error = Some(false);
    // Fields have no dt dependence. Keep the config's validated macro dt and pass dt/8 explicitly,
    // including when the diagnostic step is below Config's macro-step lower limit.
    let dt = c.numerical.dt_s / 8.0;
    let integrator = particle::ParticleIntegrator::new(&settings, true, table)?;
    control.begin_trace();
    let mut outcomes = vec![];
    let mut stops = vec![];
    let mut completed = 0;
    let mut reached = 0;
    let mut advances = 0u64;
    for (sample_index, sample) in samples.iter().enumerate() {
        sample.particle.validate()?;
        if !sample.time_s.is_finite()
            || sample.time_s < 0.0
            || sample.particle.born_time_s > sample.time_s
        {
            return Err(CellFailure::new("invalid trace sample time"));
        }
        let mut p = sample.particle.clone();
        let mut epoch = sample.time_s;
        let mut reason = TraceStopReason::ResidenceLimit;
        if !integrator.inside_satellite_boundary(p.p, epoch) {
            reason = TraceStopReason::InvalidOrigin
        } else if p.measured {
            reason = TraceStopReason::Reached
        } else {
            let cutoff = p.born_time_s + integrator.residence_limit_s();
            while epoch < cutoff {
                if control.cancelled() {
                    reason = TraceStopReason::Cancelled;
                    break;
                }
                if wall_limit == 0.0
                    || control.trace_timed_out(TraceProgress {
                        sample_index,
                        advances,
                        epoch,
                    })
                {
                    reason = TraceStopReason::TimeLimit;
                    break;
                }
                advances = advances
                    .checked_add(1)
                    .ok_or_else(|| CellFailure::new("trace work overflow"))?;
                let result = match integrator.advance(&p, epoch, dt).outcome {
                    StepOutcome::Failed(_) => {
                        reason = TraceStopReason::IntegrationError;
                        break;
                    }
                    StepOutcome::Advanced(r) => r,
                };
                p = result.particle;
                if p.measured || result.count > 0 {
                    reason = TraceStopReason::Reached;
                    break;
                }
                if result.satellite_hit {
                    reason = TraceStopReason::SatelliteAbsorption;
                    break;
                }
                if result.hit {
                    reason = TraceStopReason::PlanetAbsorption;
                    break;
                }
                if result.overflow == Some(true) {
                    reason = TraceStopReason::SubstepBudget;
                    break;
                }
                if !result.alive {
                    reason = TraceStopReason::DomainExit;
                    break;
                }
                if epoch + dt <= epoch {
                    reason = TraceStopReason::IntegrationError;
                    break;
                }
                epoch += dt;
            }
        }
        let outcome = match reason {
            TraceStopReason::Reached => {
                completed += 1;
                reached += 1;
                "reached"
            }
            TraceStopReason::SatelliteAbsorption => {
                completed += 1;
                "satellite absorption"
            }
            TraceStopReason::PlanetAbsorption => {
                completed += 1;
                "planet absorption"
            }
            TraceStopReason::DomainExit => {
                completed += 1;
                "domain exit"
            }
            TraceStopReason::InvalidOrigin => "invalid origin",
            _ => "unresolved",
        };
        outcomes.push(TraceEnd {
            id: p.id,
            start_s: sample.time_s,
            end_s: epoch,
            outcome: outcome.into(),
        });
        stops.push(reason);
    }
    let mut result = assess_trapped(samples.len() as u64, completed, reached);
    result.dt_s = Some(dt);
    result.max_substeps = Some(65536);
    result.wall_limit_s = Some(wall_limit);
    result.outcomes = Some(outcomes);
    result.stop_reasons = Some(stops);
    result.scope=Some("same-cell first 100 inside-boundary overflow states; incomplete or numerical residence cutoff never counts as trapped".into());
    Ok(result)
}
fn measure_once(
    c: &SimulationConfig,
    timing: CellTiming,
    table: Option<projector::Projector>,
    control: &mut dyn HostControl,
) -> CellRunResult {
    c.validate()?;
    timing.validate()?;
    let mut settings = c.clone();
    settings.execution.batch_discard_on_error = Some(true);
    let mut run = paired::PairedRun::new(&settings, table.clone())?;
    let measure_start = run.state().on.time_s + timing.warm_s;
    let stop = measure_start + timing.measure_s;
    if !stop.is_finite() {
        return Err(CellFailure::new("measurement end time overflow"));
    }
    let mut measuring = false;
    let mut work = 0u64;
    let progress = |run: &paired::PairedRun, work: u64| CellProgress {
        completed_steps: run.state().step_index,
        analytical_segments: run.state().analytical_segments,
        final_time_s: Some(run.state().on.time_s),
        particle_steps: work,
        ..CellProgress::default()
    };
    while run.state().on.time_s < stop - 1e-9 {
        if control.cancelled() {
            let mut e = CellFailure::new("cancelled");
            e.progress = progress(&run, work);
            return Err(e);
        }
        if !measuring && run.state().on.time_s >= measure_start - 1e-9 {
            run.start_measurement(run.state().on.time_s)?;
            measuring = true;
        }
        if run.in_transit() {
            run.advance_transit(run.next_source_event().min(stop))?;
        } else {
            let s = run.state();
            let previous_time = s.on.time_s;
            let population = (s.off.particles.len() + s.on.particles.len()) as u64;
            let injected = s.off.injected + s.on.injected;
            let expired = s.off.expired_tracers + s.on.expired_tracers;
            run.step().map_err(|error| {
                let mut e = CellFailure::new(error.message);
                e.progress = progress(&run, work);
                e
            })?;
            let s = run.state();
            if s.on.time_s <= previous_time {
                let mut e = CellFailure::new("physical clock did not advance");
                e.progress = progress(&run, work);
                return Err(e);
            }
            let added = (s.off.injected + s.on.injected) - injected;
            let removed = (s.off.expired_tracers + s.on.expired_tracers) - expired;
            work = work
                .checked_add(population + added - removed)
                .ok_or_else(|| CellFailure::new("particle work overflow"))?;
        }
    }
    let samples = &run.state().on.measurement.satellite_overflow_samples;
    let validation =
        if c.numerical.validate_trapped_candidates == Some(true) && samples.len() >= 100 {
            trace_candidates(c, samples, table.clone(), control).map_err(|mut e| {
                e.progress = progress(&run, work);
                e
            })?
        } else {
            assess_trapped(samples.len() as u64, 0, 0)
        };
    if control.cancelled() {
        let mut e = CellFailure::new("cancelled");
        e.progress = progress(&run, work);
        return Err(e);
    }
    let mut row = crate::cell_metrics::summarize(run.state(), timing, work, table, validation)
        .map_err(|mut e| {
            e.progress = progress(&run, work);
            e
        })?;
    row.execution = progress(&run, work);
    Ok(row)
}
/// Run one fresh paired seed/window, including reliability and optional pressure feedback.
pub fn run_cell(
    c: &SimulationConfig,
    timing: CellTiming,
    table: Option<projector::Projector>,
    control: &mut dyn HostControl,
) -> CellRunResult {
    timing.validate()?;
    if c.physics.shadow_pressure_enabled {
        let projector = table
            .clone()
            .ok_or_else(|| CellFailure::new("projector required for shadow pressure"))?;
        crate::cell_shadow::run_shadow_with(c, timing, projector, control, |cfg, window, host| {
            run_reliable_with(cfg, window, host, |cfg, window, host| {
                measure_once(cfg, window, table.clone(), host)
            })
        })
    } else {
        run_reliable_with(c, timing, control, |cfg, window, host| {
            measure_once(cfg, window, table.clone(), host)
        })
    }
}
