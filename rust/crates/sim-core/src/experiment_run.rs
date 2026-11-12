//! Serial, cancellable cell orchestration. Partial cells never become completed rows.
use crate::{cell::*, plan::*, projector::Projector, *};
use std::collections::HashSet;
pub const EXPERIMENT_MODEL: &str = "shield-experiment-rust/1";
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ExperimentStatus {
    Running,
    Cancelled,
    Complete,
}
#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct RecordedCell {
    pub row: CellResult,
    pub progress: CellProgress,
}
impl RecordedCell {
    pub fn meta(&self) -> &CellMeta {
        match &self.row {
            CellResult::Completed(c) => &c.meta,
            CellResult::Failed(c) => &c.meta,
        }
    }
}
#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ExperimentSnapshot {
    pub model: String,
    pub input: PlanInput,
    pub projector: Option<Projector>,
    pub results: Vec<RecordedCell>,
    pub sequence: u64,
    pub elapsed_s: f64,
    pub status: ExperimentStatus,
}
pub struct ExperimentRun {
    plan: ExperimentPlan,
    projector: Option<Projector>,
    results: Vec<RecordedCell>,
    status: ExperimentStatus,
}
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum ExperimentStep {
    Completed(u64),
    Failed { cell_index: u64, error: String },
    Cancelled,
    Finished,
}
fn same_meta(a: &CellMeta, b: &CellMeta) -> bool {
    let mut a = a.clone();
    let mut b = b.clone();
    if !(a.shue_rp == b.shue_rp || (a.shue_rp.is_nan() && b.shue_rp.is_nan())) {
        return false;
    }
    a.shue_rp = 0.0;
    b.shue_rp = 0.0;
    a == b
}
impl ExperimentRun {
    pub fn new(plan: ExperimentPlan, projector: Option<Projector>) -> Result<Self, DataError> {
        if let Some(p) = &projector {
            p.validate()?;
        }
        if projector.is_none()
            && plan.cells().iter().any(|c| {
                c.config.physics.field_model == FieldModel::Confined
                    || c.config.physics.shadow_pressure_enabled
            })
        {
            return Err(DataError::new("projector", "required by planned cells"));
        }
        Ok(Self {
            plan,
            projector,
            results: vec![],
            status: ExperimentStatus::Running,
        })
    }
    /// Rebuild the plan and validate every row before constructing a runnable state.
    pub fn restore(saved: ExperimentSnapshot) -> Result<Self, DataError> {
        if saved.model != EXPERIMENT_MODEL
            || saved.sequence > i64::MAX as u64
            || !saved.elapsed_s.is_finite()
            || saved.elapsed_s < 0.0
        {
            return Err(DataError::new(
                "experiment",
                "invalid model, sequence or elapsed time",
            ));
        }
        let plan = build_plan(saved.input.spec, &saved.input.observations)?;
        let mut run = Self::new(plan, saved.projector)?;
        let mut seen = HashSet::new();
        for mut record in saved.results {
            let index = record.meta().cell_index;
            let cell = run
                .plan
                .cells()
                .get(index as usize)
                .ok_or_else(|| DataError::new("cell_index", "outside experiment plan"))?;
            if !seen.insert(index) {
                return Err(DataError::new("cell_index", "duplicate completed cell"));
            }
            if !same_meta(record.meta(), &cell.meta) {
                return Err(DataError::new(
                    format!("cell[{index}].meta"),
                    "completed cell conditions differ from plan",
                ));
            }
            match &mut record.row {
                CellResult::Completed(c) => {
                    if c.measurements.backend != crate::paired::BACKEND {
                        return Err(DataError::new("backend", "not a Rust experiment result"));
                    }
                    c.measurements.execution = record.progress.clone();
                }
                CellResult::Failed(c) => {
                    if c.error.is_empty() || c.error == "cancelled" {
                        return Err(DataError::new(
                            "error",
                            "cancelled or empty error is not a completed cell",
                        ));
                    }
                }
            }
            run.results.push(record);
        }
        if saved.status == ExperimentStatus::Complete && run.results.len() != run.plan.cells().len()
        {
            return Err(DataError::new(
                "status",
                "complete experiment has missing cells",
            ));
        }
        run.results.sort_by_key(|r| r.meta().cell_index);
        run.status = if run.results.len() == run.plan.cells().len() {
            ExperimentStatus::Complete
        } else {
            ExperimentStatus::Running
        };
        Ok(run)
    }
    pub fn plan(&self) -> &ExperimentPlan {
        &self.plan
    }
    pub fn results(&self) -> &[RecordedCell] {
        &self.results
    }
    pub fn status(&self) -> ExperimentStatus {
        self.status
    }
    pub fn pending_indices(&self) -> Vec<u64> {
        let done: HashSet<_> = self.results.iter().map(|r| r.meta().cell_index).collect();
        self.plan
            .cells()
            .iter()
            .filter(|c| !done.contains(&c.meta.cell_index))
            .map(|c| c.meta.cell_index)
            .collect()
    }
    pub fn cancel(&mut self) {
        if self.status != ExperimentStatus::Complete {
            self.status = ExperimentStatus::Cancelled;
        }
    }
    /// Host supplies cumulative elapsed time; saving itself does not mutate the run.
    pub fn snapshot(&self, sequence: u64, elapsed_s: f64) -> Result<ExperimentSnapshot, DataError> {
        if sequence > i64::MAX as u64 || !elapsed_s.is_finite() || elapsed_s < 0.0 {
            return Err(DataError::new(
                "experiment",
                "invalid sequence or elapsed time",
            ));
        }
        Ok(ExperimentSnapshot {
            model: EXPERIMENT_MODEL.into(),
            input: self.plan.input().clone(),
            projector: self.projector.clone(),
            results: self.results.clone(),
            sequence,
            elapsed_s,
            status: self.status,
        })
    }
    pub fn advance_one(&mut self, control: &mut dyn HostControl) -> ExperimentStep {
        if self.status == ExperimentStatus::Complete {
            return ExperimentStep::Finished;
        }
        if self.status == ExperimentStatus::Cancelled || control.cancelled() {
            self.cancel();
            return ExperimentStep::Cancelled;
        }
        let Some(index) = self.pending_indices().first().copied() else {
            self.status = ExperimentStatus::Complete;
            return ExperimentStep::Finished;
        };
        let c = &self.plan.cells()[index as usize];
        let (row, progress, outcome) = match run_cell(
            &c.config,
            c.timing.window(),
            self.projector.clone(),
            control,
        ) {
            Ok(m) => {
                let progress = m.execution.clone();
                (
                    CellResult::Completed(Box::new(CompletedCell {
                        meta: c.meta.clone(),
                        measurements: m,
                    })),
                    progress,
                    ExperimentStep::Completed(index),
                )
            }
            Err(e) => {
                if e.error == "cancelled" {
                    self.cancel();
                    return ExperimentStep::Cancelled;
                }
                let outcome = ExperimentStep::Failed {
                    cell_index: index,
                    error: e.error.clone(),
                };
                let row = FailedCell {
                    meta: c.meta.clone(),
                    error: e.error,
                    attempts: e.attempts,
                    shadow_iterations: e.shadow_iterations,
                    overlap: e.overlap,
                    particle_steps: e.particle_steps,
                    wall_s: e.wall_s,
                };
                (CellResult::Failed(Box::new(row)), e.progress, outcome)
            }
        };
        self.results.push(RecordedCell { row, progress });
        self.results.sort_by_key(|r| r.meta().cell_index);
        if self.results.len() == self.plan.cells().len() {
            self.status = ExperimentStatus::Complete;
        }
        outcome
    }
}
