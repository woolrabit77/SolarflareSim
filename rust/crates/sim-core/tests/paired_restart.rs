use serde_json::Value;
use sim_core::{
    paired::{Branch, PairedCheckpoint, PairedRun, MODEL_VERSION},
    SimulationState,
};
use std::{
    fs,
    path::PathBuf,
    sync::atomic::{AtomicU64, Ordering},
};
fn corpus() -> sim_io::PairedOracle {
    sim_io::decode_paired_oracle(include_str!("../../../fixtures/godot-paired-v2.json")).unwrap()
}
fn checkpoint(state: SimulationState) -> PairedCheckpoint {
    PairedCheckpoint {
        model: MODEL_VERSION.into(),
        state,
        projector: Some(
            sim_io::decode_projector(include_str!(
                "../../../../assets/research/shield-curved-projector.json"
            ))
            .unwrap(),
        ),
    }
}
fn encoded(run: &PairedRun) -> Value {
    sim_io::encode_run_checkpoint(&run.checkpoint()).unwrap()
}
fn normalized(state: &SimulationState) -> Value {
    let mut s = state.clone();
    s.off.compute_backend_actual = "CPU comparison".into();
    s.on.compute_backend_actual = "CPU comparison".into();
    sim_io::encode_checkpoint(&s).unwrap()
}
fn float(value: &Value) -> Option<f64> {
    let s = value.as_str()?.strip_prefix("f:")?;
    let bytes: Vec<u8> = (0..8)
        .map(|i| u8::from_str_radix(&s[i * 2..i * 2 + 2], 16).unwrap())
        .collect();
    Some(f64::from_le_bytes(bytes.try_into().unwrap()))
}
fn compare(a: &Value, b: &Value, path: &str, max: &mut f64, changed: &mut usize) {
    if a == b {
        return;
    }
    if path.contains(".config.")
        || path.contains(".fixed_domain.")
        || path.contains(".initial_v[")
        || [
            ".mass",
            ".charge",
            ".weight",
            ".born_time_s",
            ".source_y_m",
            ".emission_remainder",
        ]
        .iter()
        .any(|s| path.ends_with(s))
    {
        assert_eq!(a, b, "persistent input bits at {path}");
    }
    if let (Some(x), Some(y)) = (float(a), float(b)) {
        let abs = (x - y).abs();
        *max = max.max(abs);
        *changed += 1;
        println!("paired float difference {path}: {abs:e} (reference {y:e})");
        let coordinate =
            path.contains(".p[") || path.contains("impact_points") || path.contains("source_y");
        let velocity = path.contains(".v[");
        let weighted = path.contains("number") || path.contains("weight");
        let tolerance = if coordinate {
            1e-5 + y.abs() * 1e-11
        } else if velocity {
            1e-6 + y.abs() * 1e-11
        } else if path.contains("momentum") {
            y.abs() * 1e-12
        } else if path.contains("energy") {
            y.abs() * 1e-10
        } else if weighted {
            1e-15_f64.max(y.abs() * 1e-12)
        } else {
            1e-12 + y.abs() * 1e-11
        };
        assert!(
            abs <= tolerance,
            "{path}: {x:e} != {y:e}, delta={abs:e}, tolerance={tolerance:e}"
        );
        return;
    }
    match (a, b) {
        (Value::Object(a), Value::Object(b)) => {
            assert_eq!(a.len(), b.len(), "keys at {path}");
            for (k, b) in b {
                compare(
                    a.get(k).unwrap_or_else(|| panic!("missing {path}.{k}")),
                    b,
                    &format!("{path}.{k}"),
                    max,
                    changed,
                )
            }
        }
        (Value::Array(a), Value::Array(b)) => {
            assert_eq!(a.len(), b.len(), "length at {path}");
            for (i, (a, b)) in a.iter().zip(b).enumerate() {
                compare(a, b, &format!("{path}[{i}]"), max, changed)
            }
        }
        _ => assert_eq!(a, b, "discrete value at {path}"),
    }
}
#[test]
fn godot_actions_and_all_scientific_state_match() {
    let oracle = corpus();
    assert!(oracle.godot_restart_exact);
    let mut total = 0;
    let mut max = 0.0;
    let mut changed = 0;
    for case in oracle.cases {
        let mut run = if case.fresh {
            PairedRun::new(
                &case.initial.config,
                checkpoint(case.initial.clone()).projector,
            )
            .unwrap()
        } else {
            PairedRun::restore(checkpoint(case.initial.clone())).unwrap()
        };
        assert_eq!(
            normalized(run.state()),
            normalized(&case.initial),
            "initial {}",
            case.name
        );
        for frame in case.frames {
            let before = encoded(&run);
            let (ok, error) = match frame.action {
                sim_io::PairedAction::Step { count } => match run.advance_steps(count) {
                    Ok(_) => (true, String::new()),
                    Err(e) => (false, e.message),
                },
                sim_io::PairedAction::Measurement { epoch } => {
                    run.start_measurement(epoch).unwrap();
                    (true, String::new())
                }
                sim_io::PairedAction::Patch { patch } => match run.apply_satellite(patch) {
                    Ok(_) => (true, String::new()),
                    Err(e) => (false, e.to_string()),
                },
                sim_io::PairedAction::Transit { target } => {
                    (run.advance_transit(target).unwrap(), String::new())
                }
            };
            assert_eq!(ok, frame.ok, "{} action result", case.name);
            if !ok {
                assert_eq!(
                    encoded(&run),
                    before,
                    "{} raw scientific rollback",
                    case.name
                );
                if case.name.starts_with("rollback") || case.name == "population_budget" {
                    assert_eq!(error, frame.error, "{} error", case.name);
                }
            }
            compare(
                &normalized(run.state()),
                &normalized(&frame.state),
                &case.name,
                &mut max,
                &mut changed,
            );
            total += 1;
        }
    }
    println!("Godot paired comparison: {total} frames, {changed} differing float encodings, max absolute delta {max:e}; IDs, RNG, flags, event order and counters exact");
}
static TEMP_SEQUENCE: AtomicU64 = AtomicU64::new(0);
struct Temp(PathBuf);
impl Temp {
    fn new() -> Self {
        let p = std::env::temp_dir().join(format!(
            "solar-wind-pair-{}-{}",
            std::process::id(),
            TEMP_SEQUENCE.fetch_add(1, Ordering::Relaxed)
        ));
        fs::create_dir(&p).unwrap();
        Self(p)
    }
    fn file(&self, name: &str) -> PathBuf {
        self.0.join(name)
    }
}
impl Drop for Temp {
    fn drop(&mut self) {
        fs::remove_dir_all(&self.0).unwrap();
    }
}
#[test]
fn uninterrupted_1000_equals_400_disk_resume_600_including_provenance() {
    let c = &corpus().cases[0].initial.config;
    let mut continuous = PairedRun::new(c, None).unwrap();
    continuous.advance_steps(1000).unwrap();
    let mut split = PairedRun::new(c, None).unwrap();
    split.advance_steps(400).unwrap();
    let dir = Temp::new();
    let path = dir.file("400.json");
    sim_io::save_run_checkpoint(&path, &split.checkpoint()).unwrap();
    let mut resumed = PairedRun::restore(sim_io::load_run_checkpoint(&path).unwrap()).unwrap();
    assert_eq!(encoded(&split), encoded(&resumed));
    resumed.advance_steps(600).unwrap();
    assert_eq!(encoded(&continuous), encoded(&resumed));
    assert!(resumed.state().off.injected > 0 && resumed.state().off.measurement.impacts > 0);
    println!(
        "Rust uninterrupted 1000 == 400 + atomic disk save/load + 600: exact complete checkpoint"
    );
}
#[test]
fn every_recorded_boundary_resumes_exactly_including_failure_and_live_patch() {
    for case in corpus().cases {
        let mut run = PairedRun::restore(checkpoint(case.initial)).unwrap();
        for frame in case.frames {
            let mut restored =
                PairedRun::restore(sim_io::decode_run_checkpoint(&encoded(&run)).unwrap()).unwrap();
            let apply = |r: &mut PairedRun| match &frame.action {
                sim_io::PairedAction::Step { count } => {
                    let _ = r.advance_steps(*count);
                }
                sim_io::PairedAction::Measurement { epoch } => r.start_measurement(*epoch).unwrap(),
                sim_io::PairedAction::Patch { patch } => {
                    let _ = r.apply_satellite(patch.clone());
                }
                sim_io::PairedAction::Transit { target } => {
                    r.advance_transit(*target).unwrap();
                }
            };
            apply(&mut run);
            apply(&mut restored);
            assert_eq!(encoded(&run), encoded(&restored), "resume {}", case.name);
            assert_eq!(run.last_error(), restored.last_error());
        }
    }
}
#[test]
fn rollback_retry_reports_the_failed_branch_and_preserves_every_bit() {
    for case in corpus()
        .cases
        .into_iter()
        .filter(|c| c.name.starts_with("rollback"))
    {
        let mut run = PairedRun::restore(checkpoint(case.initial)).unwrap();
        let before = encoded(&run);
        for _ in 0..2 {
            let error = run.step().unwrap_err();
            assert_eq!(
                error.branch,
                if case.name == "rollback_off" {
                    Branch::Off
                } else {
                    Branch::On
                }
            );
            assert_eq!(error.particle_id, Some(901));
            assert_eq!(error.committed_step, 0);
            assert!(run.stopped_by_error());
            assert_eq!(run.last_error(), Some(&error));
            assert_eq!(encoded(&run), before);
        }
    }
}
#[test]
fn save_failures_leave_old_checkpoint_and_live_run_intact() {
    let run = PairedRun::restore(checkpoint(corpus().cases.remove(0).initial)).unwrap();
    let before = encoded(&run);
    let dir = Temp::new();
    let path = dir.file("snapshot.json");
    sim_io::save_run_checkpoint(&path, &run.checkpoint()).unwrap();
    let bytes = fs::read(&path).unwrap();
    assert!(sim_io::save_run_checkpoint(&path, &run.checkpoint()).is_err());
    assert_eq!(fs::read(&path).unwrap(), bytes);
    assert!(sim_io::save_run_checkpoint(&dir.file("missing/sub.json"), &run.checkpoint()).is_err());
    assert_eq!(fs::read_dir(&dir.0).unwrap().count(), 1);
    assert_eq!(encoded(&run), before);
}
#[test]
fn concurrent_writers_publish_exactly_one_complete_checkpoint() {
    let dir = Temp::new();
    let path = dir.file("winner.json");
    let mut a = PairedRun::restore(checkpoint(corpus().cases.remove(0).initial)).unwrap();
    let first = a.checkpoint();
    a.step().unwrap();
    let second = a.checkpoint();
    let barrier = std::sync::Arc::new(std::sync::Barrier::new(2));
    let workers: Vec<_> = [first.clone(), second.clone()]
        .into_iter()
        .map(|c| {
            let p = path.clone();
            let b = barrier.clone();
            std::thread::spawn(move || {
                b.wait();
                sim_io::save_run_checkpoint(&p, &c).is_ok()
            })
        })
        .collect();
    assert_eq!(
        workers
            .into_iter()
            .map(|w| w.join().unwrap() as u8)
            .sum::<u8>(),
        1
    );
    let saved =
        sim_io::encode_run_checkpoint(&sim_io::load_run_checkpoint(&path).unwrap()).unwrap();
    assert!(
        saved == sim_io::encode_run_checkpoint(&first).unwrap()
            || saved == sim_io::encode_run_checkpoint(&second).unwrap()
    );
    assert_eq!(fs::read_dir(&dir.0).unwrap().count(), 1);
}
#[test]
fn malformed_checkpoints_are_rejected_before_live_state_changes() {
    let mut run = PairedRun::restore(checkpoint(corpus().cases.remove(0).initial)).unwrap();
    run.step().unwrap();
    let before = encoded(&run);
    let mut corrupt = before.clone();
    corrupt["payload"]["model"] = "tampered".into();
    assert!(sim_io::decode_run_checkpoint(&corrupt).is_err());
    let mut wrong = run.checkpoint();
    wrong.model = "future/9".into();
    assert!(sim_io::encode_run_checkpoint(&wrong).is_err());
    let mut wrong = run.checkpoint();
    wrong.state.on.time_s += 1.0;
    assert!(PairedRun::restore(wrong).is_err());
    let mut wrong = run.checkpoint();
    wrong
        .state
        .off
        .particles
        .push(wrong.state.off.particles[0].clone());
    assert!(PairedRun::restore(wrong).is_err());
    let mut wrong = run.checkpoint();
    wrong.state.off.particles[0].born_time_s += 100.0;
    assert!(PairedRun::restore(wrong).is_err());
    let mut wrong = run.checkpoint();
    wrong.state.off.measurement.latitude_samples[0] = u32::MAX;
    assert!(PairedRun::restore(wrong).is_err());
    let mut wrong = run.checkpoint();
    wrong.state.off.particles[0].entry_boundary_bn_ratio = Some(f64::NAN);
    assert!(PairedRun::restore(wrong).is_err());
    let mut wrong = run.checkpoint();
    let mut p = serde_json::to_value(wrong.projector.as_ref().unwrap()).unwrap();
    p["positions"] = serde_json::json!([]);
    wrong.projector = Some(serde_json::from_value(p).unwrap());
    assert!(PairedRun::restore(wrong).is_err());
    let mut wrong = before.clone();
    wrong["schema"] = "future".into();
    assert!(sim_io::decode_run_checkpoint(&wrong).is_err());
    let dir = Temp::new();
    let path = dir.file("truncated.json");
    fs::write(&path, b"{").unwrap();
    assert!(sim_io::load_run_checkpoint(&path).is_err());
    assert_eq!(encoded(&run), before);
}
#[test]
fn recovery_clears_observable_error_only_after_a_successful_pair() {
    let case = corpus()
        .cases
        .into_iter()
        .find(|c| c.name == "rollback_on")
        .unwrap();
    let mut run = PairedRun::restore(checkpoint(case.initial)).unwrap();
    run.step().unwrap_err();
    let patch = serde_json::from_value(serde_json::json!({"satellite_enabled":false})).unwrap();
    run.apply_satellite(patch).unwrap();
    assert!(run.stopped_by_error());
    run.step().unwrap();
    assert!(!run.stopped_by_error());
    assert!(run.last_error().is_none());
    assert_eq!(run.state().step_index, 1);
}
#[test]
fn invalid_control_requests_and_index_overflow_are_atomic() {
    let mut run = PairedRun::restore(checkpoint(corpus().cases.remove(0).initial)).unwrap();
    let before = encoded(&run);
    assert!(run.start_measurement(f64::NAN).is_err());
    assert!(run.start_measurement(-1.0).is_err());
    assert!(run.advance_transit(f64::INFINITY).is_err());
    assert_eq!(encoded(&run), before);
    let mut full = run.checkpoint();
    full.state.step_index = i64::MAX as u64;
    let mut run = PairedRun::restore(full).unwrap();
    let before = encoded(&run);
    let e = run.step().unwrap_err();
    assert_eq!(e.branch, Branch::Pair);
    assert_eq!(encoded(&run), before);
}
#[test]
fn oversized_disk_checkpoint_is_rejected_without_reading_the_payload() {
    let dir = Temp::new();
    let path = dir.file("oversized.json");
    let file = fs::File::create(&path).unwrap();
    file.set_len(268435457).unwrap();
    drop(file);
    assert!(sim_io::load_run_checkpoint(&path)
        .unwrap_err()
        .to_string()
        .contains("256 MiB"));
}
#[test]
fn advance_reports_its_committed_prefix_from_nonzero_step_and_solar_transit() {
    use sim_core::paired::PairFailureKind;
    let mut c = corpus().cases.remove(0).initial.config;
    c.physics.species = sim_core::Population::Protons;
    c.numerical.dt_s = 5.0;
    let mut run = PairedRun::new(&c, None).unwrap();
    let progress = run.advance_steps(7).unwrap();
    assert_eq!(progress.completed_steps, 7);
    assert_eq!(progress.final_time_s, 35.0);
    let mut cp = run.checkpoint();
    for branch in [&mut cp.state.off, &mut cp.state.on] {
        branch.next_id = i64::MAX as u64 - 1;
        branch.emission_remainder = 0.5;
    }
    let mut run = PairedRun::restore(cp).unwrap();
    let failure = run.advance_steps(4).unwrap_err();
    assert_eq!(failure.kind, PairFailureKind::Source);
    assert_eq!(failure.progress.completed_steps, 2);
    assert_eq!(failure.progress.committed_step, 9);
    assert_eq!(failure.progress.final_time_s, 45.0);
    assert_eq!(failure.progress.analytical_segments, 0);
    assert_eq!(run.last_error(), Some(&failure));
    let case = corpus()
        .cases
        .into_iter()
        .find(|c| c.name == "solar_false")
        .unwrap();
    let mut run = PairedRun::restore(checkpoint(case.initial)).unwrap();
    let arrival = run.next_source_event();
    let zero = run.advance_steps(0).unwrap();
    assert_eq!(zero.completed_steps, 0);
    assert_eq!(zero.analytical_segments, 0);
    assert_eq!(zero.final_time_s, 0.0);
    let progress = run.advance_steps(8).unwrap();
    assert_eq!(progress.completed_steps, 8);
    assert_eq!(progress.analytical_segments, 1);
    assert_eq!(progress.final_time_s, arrival + 4.0);
    let expected = &case.frames.last().unwrap().state;
    let mut actual = run.state().clone();
    actual.analytical_segments = expected.analytical_segments;
    assert_eq!(normalized(&actual), normalized(expected));
}
#[test]
fn existing_godot_pair_snapshot_matches_step_and_live_change() {
    let oracle = sim_io::decode_oracle(include_str!("../../../fixtures/godot-v1.json")).unwrap();
    let mut run = PairedRun::new(&oracle.cases[0].config, None).unwrap();
    run.step().unwrap();
    let mut patch = oracle.paired.live_events[0].patch.clone();
    patch.sat_y_m = Some(1.0);
    run.apply_satellite(patch).unwrap();
    let mut actual = run.state().clone();
    actual.off.compute_backend_actual = oracle.paired.off.compute_backend_actual.clone();
    actual.on.compute_backend_actual = oracle.paired.on.compute_backend_actual.clone();
    assert_eq!(
        sim_io::encode_checkpoint(&actual).unwrap(),
        sim_io::encode_checkpoint(&oracle.paired).unwrap()
    );
}
