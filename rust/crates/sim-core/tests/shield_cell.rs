#[test]
fn trapping_requires_100_completed_samples_and_at_most_one_percent_reach() {
    use sim_core::cell::assess_trapped;
    assert_eq!(assess_trapped(99, 99, 0).status, "표본 부족");
    assert_eq!(assess_trapped(100, 99, 0).status, "추적 미완료");
    assert!(assess_trapped(100, 100, 1).accepted);
    assert!(!assess_trapped(100, 100, 2).accepted);
    assert_eq!(assess_trapped(100, 100, 101).status, "결과 오류");
}
#[test]
fn retirement_policy_matches_fixed_godot_rows_and_dt_sequence() {
    use sim_core::cell::{run_reliable_with, CellTiming, HostControl, TraceProgress};
    struct Control;
    impl HostControl for Control {
        fn cancelled(&mut self) -> bool {
            false
        }
        fn trace_timed_out(&mut self, _: TraceProgress) -> bool {
            false
        }
        fn trace_wall_limit_s(&self) -> f64 {
            60.0
        }
    }
    let corpus =
        sim_io::decode_cell_oracle(include_str!("../../../fixtures/godot-cell-v3.json")).unwrap();
    for case in corpus.retries {
        let mut index = 0;
        let mut seen = vec![];
        let result = run_reliable_with(
            &case.config,
            CellTiming {
                warm_s: 0.0,
                measure_s: 1.0,
            },
            &mut Control,
            |c, _, _| {
                seen.push(c.numerical.dt_s);
                let row = case.inputs[index].clone();
                index += 1;
                match row {
                    sim_io::CellOracleOutcome::Measured(row) => Ok(*row),
                    sim_io::CellOracleOutcome::Failed(e) => {
                        Err(sim_core::cell::CellFailure::new(e.error))
                    }
                }
            },
        );
        assert_eq!(seen, case.seen_dt, "{}", case.name);
        let actual = match result {
            Ok(r) => sim_io::encode_cell_value(&r).unwrap(),
            Err(e) => sim_io::encode_cell_value(&e).unwrap(),
        };
        assert_eq!(
            actual,
            sim_io::encode_cell_value(&case.output).unwrap(),
            "{}",
            case.name
        );
    }
}
use serde_json::Value;
use sim_core::{cell::*, projector::Projector};
struct Control {
    cancel_after: Option<usize>,
    polls: usize,
    trace_limit: f64,
    trace_after: Option<u64>,
}
impl Control {
    fn steady() -> Self {
        Self {
            cancel_after: None,
            polls: 0,
            trace_limit: 60.0,
            trace_after: None,
        }
    }
}
impl HostControl for Control {
    fn cancelled(&mut self) -> bool {
        let cancelled = self.cancel_after.is_some_and(|n| self.polls >= n);
        self.polls += 1;
        cancelled
    }
    fn trace_timed_out(&mut self, p: TraceProgress) -> bool {
        self.trace_after.is_some_and(|n| p.advances >= n)
    }
    fn trace_wall_limit_s(&self) -> f64 {
        self.trace_limit
    }
}
fn corpus() -> sim_io::CellOracle {
    sim_io::decode_cell_oracle(include_str!("../../../fixtures/godot-cell-v3.json")).unwrap()
}
fn table() -> Projector {
    sim_io::decode_projector(include_str!(
        "../../../../assets/research/shield-curved-projector.json"
    ))
    .unwrap()
}
fn result_value(result: CellRunResult) -> Value {
    match result {
        Ok(row) => sim_io::encode_cell_value(&row).unwrap(),
        Err(e) => sim_io::encode_cell_value(&e).unwrap(),
    }
}
fn strip_host(value: &mut Value) {
    match value {
        Value::Object(map) => {
            for key in ["backend", "wall_s", "profile_kernel_s", "stop_reasons"] {
                map.remove(key);
            }
            for child in map.values_mut() {
                strip_host(child)
            }
        }
        Value::Array(array) => {
            for child in array {
                strip_host(child)
            }
        }
        _ => {}
    }
}
fn number(value: &Value) -> Option<f64> {
    let s = value.as_str()?.strip_prefix("f:")?;
    let mut bytes = [0; 8];
    for (i, b) in bytes.iter_mut().enumerate() {
        *b = u8::from_str_radix(&s[i * 2..i * 2 + 2], 16).unwrap();
    }
    Some(f64::from_le_bytes(bytes))
}
fn compare(actual: &Value, expected: &Value, path: &str) {
    if actual == expected {
        return;
    }
    if let (Some(a), Some(b)) = (number(actual), number(expected)) {
        if a.is_nan() || b.is_nan() {
            assert!(a.is_nan() && b.is_nan(), "NaN mismatch at {path}");
            return;
        }
        if a.is_infinite() || b.is_infinite() {
            assert_eq!(a, b, "infinite boundary at {path}");
            return;
        }
        let delta = (a - b).abs();
        let tolerance = if path.contains("energy") {
            b.abs() * 1e-10
        } else if path.contains("momentum") || path.contains("pressure_pa") {
            b.abs() * 1e-12
        } else if path.contains("number") || path.contains("weight") {
            1e-15_f64.max(b.abs() * 1e-12)
        } else if path.contains(".p[") {
            1e-5 + b.abs() * 1e-11
        } else if path.contains(".v[") {
            1e-6 + b.abs() * 1e-11
        } else {
            1e-12 + b.abs() * 1e-11
        };
        assert!(
            delta <= tolerance,
            "{path}: {a:e} vs {b:e}; difference {delta:e} > {tolerance:e}"
        );
        println!("cell float difference {path}: {delta:e}, ref {b:e}");
        return;
    }
    match (actual, expected) {
        (Value::Object(a), Value::Object(b)) => {
            assert_eq!(
                a.keys().collect::<Vec<_>>(),
                b.keys().collect::<Vec<_>>(),
                "keys at {path}"
            );
            for (k, v) in b {
                compare(&a[k], v, &format!("{path}.{k}"));
            }
        }
        (Value::Array(a), Value::Array(b)) => {
            assert_eq!(a.len(), b.len(), "length at {path}");
            for (i, (a, b)) in a.iter().zip(b).enumerate() {
                compare(a, b, &format!("{path}[{i}]"));
            }
        }
        _ => assert_eq!(actual, expected, "discrete field at {path}"),
    }
}
fn compare_rows(mut actual: Value, mut expected: Value, name: &str) {
    strip_host(&mut actual);
    strip_host(&mut expected);
    compare(&actual, &expected, name)
}
#[test]
fn real_cells_preserve_warmup_measurements_retry_and_shadow_decisions() {
    for case in corpus().cells {
        let result = run_cell(
            &case.config,
            CellTiming {
                warm_s: case.timing.warm_s,
                measure_s: case.timing.measure_s,
            },
            Some(table()),
            &mut Control::steady(),
        );
        if let Ok(row) = &result {
            assert_eq!(row.backend, sim_core::paired::BACKEND);
        }
        compare_rows(
            result_value(result),
            sim_io::encode_cell_value(&case.output).unwrap(),
            &case.name,
        );
    }
}
#[test]
fn trapped_assessment_and_actual_paths_match_fixed_godot_results() {
    use sim_core::TraceStopReason::*;
    let oracle = corpus();
    for case in oracle.assessments {
        compare_rows(
            sim_io::encode_cell_value(&assess_trapped(case.total, case.completed, case.reached))
                .unwrap(),
            sim_io::encode_cell_value(&case.output).unwrap(),
            "assess",
        );
    }
    for case in oracle.traces {
        let mut control = Control::steady();
        control.trace_limit = case.wall_limit_s;
        let actual =
            trace_candidates(&case.config, &case.samples, Some(table()), &mut control).unwrap();
        if let Some(reasons) = &actual.stop_reasons {
            match case.name.as_str() {
                "physical_exits" => assert!(reasons.iter().all(|r| *r == DomainExit)),
                "residence_unresolved" => assert!(reasons.iter().all(|r| *r == ResidenceLimit)),
                "timeout_unresolved" => assert!(reasons.iter().all(|r| *r == TimeLimit)),
                "invalid_origin" => assert_eq!(reasons[0], InvalidOrigin),
                "reached_by_motion" => assert!(reasons.iter().all(|r| *r == Reached)),
                "planet_absorption" => assert!(reasons.iter().all(|r| *r == PlanetAbsorption)),
                "satellite_absorption" => {
                    assert!(reasons.iter().all(|r| *r == SatelliteAbsorption))
                }
                "integration_unresolved" => assert!(reasons.iter().all(|r| *r == IntegrationError)),
                "budget_unresolved" => assert_eq!(reasons[0], SubstepBudget),
                _ => {}
            }
        }
        compare_rows(
            sim_io::encode_cell_value(&actual).unwrap(),
            sim_io::encode_cell_value(&case.output).unwrap(),
            &case.name,
        );
    }
}
fn input_row(value: sim_io::CellOracleOutcome) -> CellRunResult {
    match value {
        sim_io::CellOracleOutcome::Measured(row) => Ok(*row),
        sim_io::CellOracleOutcome::Failed(e) => Err(CellFailure::new(e.error)),
    }
}
#[test]
fn shadow_feedback_matches_pressure_history_convergence_and_failure() {
    for case in corpus().shadows {
        let mut seen = vec![];
        let mut index = 0;
        let result = sim_core::cell_shadow::run_shadow_with(
            &case.config,
            CellTiming {
                warm_s: 0.0,
                measure_s: 1.0,
            },
            table(),
            &mut Control::steady(),
            |c, _, _| {
                seen.push(c.clone());
                let row = input_row(case.inputs[index].clone());
                index += 1;
                row
            },
        );
        for (a, b) in seen.iter().zip(&case.seen_configs) {
            compare(
                &sim_io::encode_cell_value(a).unwrap(),
                &sim_io::encode_cell_value(b).unwrap(),
                "shadow settings",
            );
        }
        assert_eq!(seen.len(), case.seen_configs.len());
        compare_rows(
            result_value(result),
            sim_io::encode_cell_value(&case.output).unwrap(),
            &case.name,
        );
    }
}
#[test]
fn cancellation_discards_partial_cell_and_trace_timeout_is_not_trapping() {
    let oracle = corpus();
    let case = &oracle.cells[2];
    let mut control = Control::steady();
    control.cancel_after = Some(5);
    let error = run_cell(
        &case.config,
        CellTiming {
            warm_s: 0.0,
            measure_s: 100.0,
        },
        None,
        &mut control,
    )
    .unwrap_err();
    assert_eq!(error.error, "cancelled");
    let case = oracle
        .traces
        .iter()
        .find(|c| c.name == "physical_exits")
        .unwrap();
    let mut control = Control::steady();
    control.trace_after = Some(2);
    let result =
        trace_candidates(&case.config, &case.samples, Some(table()), &mut control).unwrap();
    assert_eq!(result.completed, 2);
    assert!(!result.accepted);
    assert_eq!(result.status, "추적 미완료");
    let reasons = result.stop_reasons.unwrap();
    assert!(reasons[2..]
        .iter()
        .all(|r| *r == sim_core::TraceStopReason::TimeLimit));
}
#[test]
fn invalid_windows_and_nonadvancing_clock_return_errors_without_measurement_rows() {
    let mut config = corpus().cells[0].config.clone();
    for (warm_s, measure_s) in [
        (f64::NAN, 1.0),
        (-1.0, 1.0),
        (0.0, f64::INFINITY),
        (0.0, -1.0),
    ] {
        assert!(run_cell(
            &config,
            CellTiming { warm_s, measure_s },
            None,
            &mut Control::steady()
        )
        .is_err());
    }
    config.physics.source_mode = sim_core::SourceMode::SolarLaunch;
    config.physics.start_at_arrival = true;
    config.physics.distance_au = 100.0;
    config.physics.speed_m_s = 1000.0;
    config.numerical.dt_s = 1e-8;
    let e = run_cell(
        &config,
        CellTiming {
            warm_s: 0.0,
            measure_s: 1.0,
        },
        None,
        &mut Control::steady(),
    )
    .unwrap_err();
    assert_eq!(e.error, "physical clock did not advance");
}
#[test]
fn each_trace_restarts_the_same_hosts_expired_budget() {
    struct Budget {
        expired: bool,
        starts: u32,
    }
    impl HostControl for Budget {
        fn cancelled(&mut self) -> bool {
            false
        }
        fn begin_trace(&mut self) {
            self.expired = false;
            self.starts += 1;
        }
        fn trace_timed_out(&mut self, p: TraceProgress) -> bool {
            if p.advances >= 2 {
                self.expired = true;
            }
            self.expired
        }
        fn trace_wall_limit_s(&self) -> f64 {
            60.0
        }
    }
    let case = corpus()
        .traces
        .into_iter()
        .find(|c| c.name == "physical_exits")
        .unwrap();
    let mut host = Budget {
        expired: true,
        starts: 0,
    };
    for _ in 0..2 {
        let result =
            trace_candidates(&case.config, &case.samples, Some(table()), &mut host).unwrap();
        assert_eq!(result.completed, 2);
        assert!(!result.accepted);
        assert!(host.expired);
    }
    assert_eq!(host.starts, 2);
}
#[test]
fn six_entry_regions_and_branch_exposure_denominators_match_godot() {
    let oracle = sim_io::decode_cell_entry_oracle(include_str!(
        "../../../fixtures/godot-cell-entry-v1.json"
    ))
    .unwrap();
    for case in oracle.summaries {
        let mut measurement = sim_core::MeasurementState::empty(0.0);
        measurement.entry_events = case.events;
        measurement.entry_exposure_weight = case.exposure;
        measurement.entry_shell_weight = case.shell;
        measurement.entry_exposure_tracers = 2;
        let result = summarize_entry(&measurement);
        compare_rows(
            sim_io::encode_cell_value(&result).unwrap(),
            sim_io::encode_cell_value(&case.output).unwrap(),
            &case.name,
        );
        if case.name == "five_two" {
            assert_eq!(result.ratio, 0.4);
        }
    }
    for case in oracle.reductions {
        let mut row = match corpus().cells.remove(2).output {
            sim_io::CellOracleOutcome::Measured(row) => *row,
            _ => panic!(),
        };
        row.off_entry = case.off;
        row.on_entry = case.on;
        sim_core::cell_shadow::apply_entry_metrics(&mut row);
        let result = sim_io::EntryReductionOutput {
            off_entry_ratio: row.off_entry_ratio.unwrap(),
            on_entry_ratio: row.on_entry_ratio.unwrap(),
            eta_entry_pct: row.eta_entry_pct.unwrap(),
            eta_entry_weight_pct: row.eta_entry_weight_pct.unwrap(),
            entry_region_reductions: row.entry_region_reductions.unwrap(),
        };
        compare_rows(
            sim_io::encode_cell_value(&result).unwrap(),
            sim_io::encode_cell_value(&case.output).unwrap(),
            &case.name,
        );
    }
}
#[test]
fn failure_progress_retains_confirmed_prefix_and_completed_retry_history() {
    let oracle = corpus();
    let case = &oracle.cells[2];
    let timing = CellTiming {
        warm_s: 0.0,
        measure_s: 100.0,
    };
    let mut control = Control::steady();
    control.cancel_after = Some(5);
    let failure = run_cell(&case.config, timing, None, &mut control).unwrap_err();
    assert_eq!(failure.error, "cancelled");
    assert_eq!(failure.progress.completed_steps, 4);
    assert_eq!(failure.progress.final_time_s, Some(2.0));
    assert!(failure.progress.particle_steps > 0);
    assert_eq!(failure.progress.completed_attempts, 0);
    let retry = oracle
        .retries
        .into_iter()
        .find(|c| c.name == "failed_second")
        .unwrap();
    let mut index = 0;
    let failure = run_reliable_with(&retry.config, timing, &mut Control::steady(), |_, _, _| {
        let row = input_row(retry.inputs[index].clone());
        index += 1;
        row
    })
    .unwrap_err();
    assert_eq!(failure.progress.completed_attempts, 1);
    assert_eq!(failure.progress.retry_history.len(), 1);
    assert_eq!(failure.progress.particle_steps, 10);
    let mut trace = oracle
        .traces
        .into_iter()
        .find(|c| c.name == "physical_exits")
        .unwrap();
    trace.samples[0].particle.born_time_s = 1.0;
    assert!(trace_candidates(
        &trace.config,
        &trace.samples,
        Some(table()),
        &mut Control::steady()
    )
    .is_err());
}
#[test]
fn shadow_failure_retains_prior_iteration_and_current_attempt_progress() {
    let oracle = corpus();
    let case = oracle
        .shadows
        .into_iter()
        .find(|c| c.name == "converged")
        .unwrap();
    let mut index = 0;
    let result = sim_core::cell_shadow::run_shadow_with(
        &case.config,
        CellTiming {
            warm_s: 0.0,
            measure_s: 1.0,
        },
        table(),
        &mut Control::steady(),
        |_, _, _| {
            index += 1;
            if index == 1 {
                let mut row = input_row(case.inputs[0].clone()).unwrap();
                row.execution = sim_core::CellProgress {
                    completed_steps: 3,
                    final_time_s: Some(3.0),
                    particle_steps: row.particle_steps,
                    completed_attempts: 1,
                    ..Default::default()
                };
                Ok(row)
            } else {
                let mut e = CellFailure::new("controlled partial failure");
                e.progress = sim_core::CellProgress {
                    completed_steps: 2,
                    final_time_s: Some(2.0),
                    particle_steps: 7,
                    ..Default::default()
                };
                Err(e)
            }
        },
    )
    .unwrap_err();
    assert_eq!(result.progress.completed_steps, 5);
    assert_eq!(result.progress.final_time_s, Some(2.0));
    assert_eq!(result.progress.completed_attempts, 1);
    assert_eq!(result.progress.completed_shadow_iterations, 1);
    assert_eq!(result.progress.shadow_history.len(), 1);
    assert_eq!(result.progress.particle_steps, 5061); // fixed Godot attempt: 5054, failed prefix: 7
}
