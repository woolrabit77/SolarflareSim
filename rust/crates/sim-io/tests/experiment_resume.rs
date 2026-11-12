use serde_json::Value;
use sim_core::plan::build_plan;
use sim_core::{
    cell::*, experiment_run::*, CellMeta, CellResult, FieldModel, MeasurementKind, Planet,
    Reconnection,
};
use std::{collections::BTreeMap, path::PathBuf};
struct Control {
    cancel_after: Option<u64>,
    polls: u64,
}
impl Control {
    fn steady() -> Self {
        Self {
            cancel_after: None,
            polls: 0,
        }
    }
}
impl HostControl for Control {
    fn cancelled(&mut self) -> bool {
        self.polls += 1;
        self.cancel_after.is_some_and(|n| self.polls > n)
    }
    fn trace_timed_out(&mut self, _: TraceProgress) -> bool {
        false
    }
    fn trace_wall_limit_s(&self) -> f64 {
        60.0
    }
}
fn actual_plan() -> sim_core::plan::ExperimentPlan {
    let o =
        sim_io::decode_plan_oracle(include_str!("../../../fixtures/godot-plan-v1.json")).unwrap();
    build_plan(
        o.cases
            .into_iter()
            .find(|c| c.name == "actual_two_cells")
            .unwrap()
            .spec,
        &o.observations,
    )
    .unwrap()
}
fn fingerprints() -> BTreeMap<String, String> {
    BTreeMap::from([
        ("test-runtime".into(), "a".repeat(64)),
        ("test-observations".into(), "b".repeat(64)),
    ])
}
fn rows(run: &ExperimentRun) -> Value {
    sim_io::encode_cell_value(
        &run.results()
            .iter()
            .map(|r| r.row.clone())
            .collect::<Vec<_>>(),
    )
    .unwrap()
}
struct Directory(PathBuf);
impl Directory {
    fn new() -> Self {
        use std::sync::atomic::{AtomicU64, Ordering};
        static NEXT: AtomicU64 = AtomicU64::new(0);
        let p = std::env::temp_dir().join(format!(
            "rust-experiment-{}-{}",
            std::process::id(),
            NEXT.fetch_add(1, Ordering::Relaxed)
        ));
        std::fs::create_dir(&p).unwrap();
        Self(p)
    }
}
impl Drop for Directory {
    fn drop(&mut self) {
        let _ = std::fs::remove_dir_all(&self.0);
    }
}

#[test]
fn one_saved_cell_is_reused_and_the_next_cell_matches_uninterrupted_execution() {
    let plan = actual_plan();
    let identity = sim_io::experiment_identity(&plan, &None, fingerprints()).unwrap();
    let mut full = ExperimentRun::new(plan.clone(), None).unwrap();
    assert_eq!(
        full.advance_one(&mut Control::steady()),
        ExperimentStep::Completed(0)
    );
    assert_eq!(
        full.advance_one(&mut Control::steady()),
        ExperimentStep::Completed(1)
    );
    let mut part = ExperimentRun::new(plan, None).unwrap();
    part.advance_one(&mut Control::steady());
    part.cancel();
    let dir = Directory::new();
    let saved = part.snapshot(7, 12.25).unwrap();
    let path =
        sim_io::save_experiment_checkpoint(&dir.0.join("run"), &saved, &fingerprints()).unwrap();
    let loaded = sim_io::load_experiment_checkpoint(&path, &identity).unwrap();
    assert_eq!(loaded.next_sequence, 8);
    assert_eq!(loaded.elapsed_s, 12.25);
    assert_eq!(loaded.saved_status, ExperimentStatus::Cancelled);
    let mut resumed = loaded.run;
    assert_eq!(resumed.pending_indices(), vec![1]);
    assert_eq!(rows(&resumed), rows(&part));
    assert_eq!(
        resumed.advance_one(&mut Control::steady()),
        ExperimentStep::Completed(1)
    );
    assert_eq!(resumed.status(), ExperimentStatus::Complete);
    assert_eq!(rows(&resumed), rows(&full));
    assert_eq!(
        sim_io::encode_cell_value(&resumed.snapshot(8, 13.0).unwrap().results).unwrap(),
        sim_io::encode_cell_value(&full.snapshot(8, 13.0).unwrap().results).unwrap()
    );
    let mut expected = sim_io::encode_cell_value(
        &sim_io::decode_plan_oracle(include_str!("../../../fixtures/godot-plan-v1.json"))
            .unwrap()
            .actual_results,
    )
    .unwrap();
    let mut actual = rows(&resumed);
    for rows in [&mut actual, &mut expected] {
        for r in rows.as_array_mut().unwrap() {
            let o = r.as_object_mut().unwrap();
            o.remove("wall_s");
            o.remove("backend");
        }
    }
    compare(&actual, &expected, "actual_two_cells");
}

fn partial() -> (ExperimentRun, sim_io::ExperimentIdentity) {
    let plan = actual_plan();
    let identity = sim_io::experiment_identity(&plan, &None, fingerprints()).unwrap();
    let mut run = ExperimentRun::new(plan, None).unwrap();
    run.advance_one(&mut Control::steady());
    (run, identity)
}
fn meta_mut(r: &mut RecordedCell) -> &mut CellMeta {
    match &mut r.row {
        CellResult::Completed(c) => &mut c.meta,
        CellResult::Failed(c) => &mut c.meta,
    }
}
fn reseal(v: &mut Value) {
    use sha2::{Digest, Sha256};
    v["sha256"] = format!(
        "{:x}",
        Sha256::digest(serde_json::to_vec(&v["payload"]).unwrap())
    )
    .into();
}
fn decode_error(v: &Value, id: &sim_io::ExperimentIdentity) -> sim_core::DataError {
    match sim_io::decode_experiment_checkpoint(v, id) {
        Err(e) => e,
        Ok(_) => panic!("invalid checkpoint accepted"),
    }
}
#[test]
fn checksum_schema_model_inputs_and_current_fingerprints_are_all_checked() {
    let (run, id) = partial();
    let snapshot = run.snapshot(0, 1.0).unwrap();
    let value = sim_io::encode_experiment_checkpoint(&snapshot, &fingerprints()).unwrap();
    let mut bad = value.clone();
    bad["payload"]["snapshot"]["elapsed_s"] = "f:0000000000000040".into();
    assert_eq!(decode_error(&bad, &id).field, "sha256");
    let mut bad = value.clone();
    bad["schema"] = "solar-wind-run-checkpoint/1".into();
    assert_eq!(decode_error(&bad, &id).field, "schema");
    let mut bad = value.clone();
    bad["extra"] = true.into();
    assert_eq!(decode_error(&bad, &id).field, "schema");
    let mut other = id.clone();
    other
        .source_sha256
        .insert("test-runtime".into(), "c".repeat(64));
    assert_eq!(decode_error(&value, &other).field, "identity");
    let mut other = id.clone();
    other.plan_sha256 = "d".repeat(64);
    assert_eq!(decode_error(&value, &other).field, "identity");
    let mut other = id.clone();
    other.projector_sha256 = "e".repeat(64);
    assert_eq!(decode_error(&value, &other).field, "identity");
    // Even a freshly checksummed file must reproduce the externally expected plan.
    let mut bad = value.clone();
    bad["payload"]["snapshot"]["input"]["spec"]["target_crossings"] = "i:5".into();
    reseal(&mut bad);
    assert_eq!(decode_error(&bad, &id).field, "plan_sha256");
    let mut bad = value.clone();
    bad["payload"]["snapshot"]["model"] = "other-engine/1".into();
    reseal(&mut bad);
    assert_eq!(decode_error(&bad, &id).field, "experiment");
    assert!(sim_io::encode_experiment_checkpoint(&snapshot, &BTreeMap::new()).is_err());
    let mut hashes = fingerprints();
    hashes.insert("bad".into(), "unavailable".into());
    assert!(sim_io::encode_experiment_checkpoint(&snapshot, &hashes).is_err());
}
#[test]
fn duplicate_range_and_every_completed_cell_condition_are_rejected() {
    let (run, _) = partial();
    let saved = run.snapshot(0, 0.0).unwrap();
    let mut duplicate = saved.clone();
    duplicate.results.push(duplicate.results[0].clone());
    assert_eq!(
        ExperimentRun::restore(duplicate).err().unwrap().field,
        "cell_index"
    );
    let mut bad = saved.clone();
    meta_mut(&mut bad.results[0]).cell_index = 2;
    assert_eq!(
        ExperimentRun::restore(bad).err().unwrap().field,
        "cell_index"
    );
    let mutations: Vec<Box<dyn Fn(&mut CellMeta)>> = vec![
        Box::new(|m| m.seed += 1),
        Box::new(|m| m.seed_index += 1),
        Box::new(|m| m.expected_seeds += 1),
        Box::new(|m| m.geometry = sim_core::Geometry::Toroidal),
        Box::new(|m| m.distance_m += 1.0),
        Box::new(|m| m.level = "Extreme".into()),
        Box::new(|m| m.moment += 1.0),
        Box::new(|m| m.planet = Planet::Mars),
        Box::new(|m| m.planet_radius_m += 1.0),
        Box::new(|m| m.distance_au += 0.01),
        Box::new(|m| m.field_model = FieldModel::Confined),
        Box::new(|m| m.measurement_kind = MeasurementKind::PlanetDisk),
        Box::new(|m| m.reconnection_entry = Reconnection::Literature),
        Box::new(|m| m.shadow_pressure_enabled = true),
        Box::new(|m| m.omni_utc_s = 1.0),
        Box::new(|m| m.shue_rp = 1.0),
        Box::new(|m| m.planet_field_enabled = true),
        Box::new(|m| m.preview = false),
        Box::new(|m| m.sample_label = "정량 설정".into()),
        Box::new(|m| m.comparison = Some(true)),
    ];
    for mutate in mutations {
        let mut bad = saved.clone();
        mutate(meta_mut(&mut bad.results[0]));
        assert!(sim_io::encode_experiment_checkpoint(&bad, &fingerprints()).is_err());
    }
    let mut bad = saved.clone();
    bad.status = ExperimentStatus::Complete;
    assert!(ExperimentRun::restore(bad).is_err());
    for elapsed in [-1.0, f64::NAN, f64::INFINITY] {
        let mut bad = saved.clone();
        bad.elapsed_s = elapsed;
        assert!(ExperimentRun::restore(bad).is_err());
    }
    let mut bad = saved;
    if let CellResult::Completed(c) = &mut bad.results[0].row {
        c.measurements.backend = "GDScript".into();
    }
    assert_eq!(ExperimentRun::restore(bad).err().unwrap().field, "backend");
}
#[test]
fn cancellation_during_a_cell_restarts_only_that_cell_and_complete_resume_is_idle() {
    let (mut part, id) = partial();
    let first = rows(&part);
    assert_eq!(
        part.advance_one(&mut Control {
            cancel_after: Some(3),
            polls: 0
        }),
        ExperimentStep::Cancelled
    );
    assert_eq!(rows(&part), first);
    assert_eq!(part.pending_indices(), vec![1]);
    let envelope =
        sim_io::encode_experiment_checkpoint(&part.snapshot(1, 2.0).unwrap(), &fingerprints())
            .unwrap();
    let mut resumed = sim_io::decode_experiment_checkpoint(&envelope, &id)
        .unwrap()
        .run;
    assert_eq!(
        resumed.advance_one(&mut Control::steady()),
        ExperimentStep::Completed(1)
    );
    let mut full = ExperimentRun::new(actual_plan(), None).unwrap();
    while full.status() != ExperimentStatus::Complete {
        full.advance_one(&mut Control::steady());
    }
    assert_eq!(rows(&resumed), rows(&full));
    let envelope =
        sim_io::encode_experiment_checkpoint(&resumed.snapshot(2, 3.0).unwrap(), &fingerprints())
            .unwrap();
    let mut complete = sim_io::decode_experiment_checkpoint(&envelope, &id)
        .unwrap()
        .run;
    assert!(complete.pending_indices().is_empty());
    let mut cancelled = Control {
        cancel_after: Some(0),
        polls: 0,
    };
    assert_eq!(
        complete.advance_one(&mut cancelled),
        ExperimentStep::Finished
    );
    assert_eq!(cancelled.polls, 0);
    assert_eq!(rows(&complete), rows(&full));
}
#[test]
fn failed_cells_keep_their_cause_and_are_reused_without_becoming_scientific_samples() {
    let plan = actual_plan();
    let mut input = plan.input().clone();
    input.spec.base.physics.shadow_pressure_enabled = true;
    input.spec.base.physics.field_model = FieldModel::Confined;
    input.spec.base.physics.measurement_kind = MeasurementKind::PlanetExposure;
    input.spec.base.physics.planet_field_enabled = true;
    input.spec.base.physics.planet_b_t = 30e-6;
    let plan = build_plan(input.spec, &input.observations).unwrap();
    let table = Some(
        sim_io::decode_projector(include_str!(
            "../../../../assets/research/shield-curved-projector.json"
        ))
        .unwrap(),
    );
    let id = sim_io::experiment_identity(&plan, &table, fingerprints()).unwrap();
    let mut run = ExperimentRun::new(plan, table).unwrap();
    let outcome = run.advance_one(&mut Control::steady());
    let ExperimentStep::Failed { cell_index, error } = outcome else {
        panic!("expected diagnostic failure")
    };
    assert_eq!(cell_index, 0);
    assert!(!error.is_empty());
    let saved = run.snapshot(0, 1.0).unwrap();
    let value = sim_io::encode_experiment_checkpoint(&saved, &fingerprints()).unwrap();
    let mut resumed = sim_io::decode_experiment_checkpoint(&value, &id)
        .unwrap()
        .run;
    assert_eq!(resumed.pending_indices(), vec![1]);
    assert_eq!(rows(&run), rows(&resumed));
    assert!(matches!(
        resumed.advance_one(&mut Control::steady()),
        ExperimentStep::Failed { cell_index: 1, .. }
    ));
    let row = match &mut run.snapshot(0, 1.0).unwrap().results[0].row {
        CellResult::Failed(r) => r.clone(),
        _ => unreachable!(),
    };
    let mut bad = saved;
    let mut row = row;
    row.error = "cancelled".into();
    bad.results[0].row = CellResult::Failed(row);
    assert!(ExperimentRun::restore(bad).is_err());
    let rows: Vec<_> = resumed.results().iter().map(|r| r.row.clone()).collect();
    let summary =
        sim_core::summary::aggregate_cells(&rows, sim_core::summary::Metric::Particle).unwrap();
    assert_eq!(summary[0].error_cells, 2);
    assert!(!summary[0].eligible_minimum);
}
#[test]
fn saving_is_immutable_atomic_bounded_and_requires_a_matching_numbered_filename() {
    let (run, id) = partial();
    let saved = run.snapshot(3, 1.0).unwrap();
    let dir = Directory::new();
    let base = dir.0.join("실험");
    let path = sim_io::save_experiment_checkpoint(&base, &saved, &fingerprints()).unwrap();
    let before = std::fs::read(&path).unwrap();
    assert!(sim_io::save_experiment_checkpoint(&base, &saved, &fingerprints()).is_err());
    assert_eq!(std::fs::read(&path).unwrap(), before);
    let wrong = dir.0.join("wrong-00000004.json");
    std::fs::write(&wrong, &before).unwrap();
    assert!(sim_io::load_experiment_checkpoint(&wrong, &id).is_err());
    let huge = dir.0.join("huge-00000003.json");
    std::fs::File::create(&huge)
        .unwrap()
        .set_len(268435457)
        .unwrap();
    assert!(sim_io::load_experiment_checkpoint(&huge, &id)
        .err()
        .unwrap()
        .reason
        .contains("256 MiB"));
    let partial = dir.0.join("partial-00000003.json");
    std::fs::write(&partial, b"{\"schema\":").unwrap();
    assert!(sim_io::load_experiment_checkpoint(&partial, &id).is_err());
    assert!(sim_io::save_experiment_checkpoint(
        &dir.0.join("missing/run"),
        &saved,
        &fingerprints()
    )
    .is_err());
    assert_eq!(
        rows(&run),
        rows(&sim_io::load_experiment_checkpoint(&path, &id).unwrap().run)
    );
    assert!(!std::fs::read_dir(&dir.0).unwrap().any(|e| e
        .unwrap()
        .file_name()
        .to_string_lossy()
        .ends_with(".tmp")));
    let race = dir.0.join("race");
    let handles: Vec<_> = (0..2)
        .map(|_| {
            let base = race.clone();
            let saved = saved.clone();
            std::thread::spawn(move || {
                sim_io::save_experiment_checkpoint(&base, &saved, &fingerprints()).is_ok()
            })
        })
        .collect();
    assert_eq!(
        handles
            .into_iter()
            .map(|h| usize::from(h.join().unwrap()))
            .sum::<usize>(),
        1
    );
}
#[test]
fn fingerprints_hash_actual_bytes_and_invalid_plans_fail_before_execution() {
    let dir = Directory::new();
    let file = dir.0.join("input");
    std::fs::write(&file, b"abc").unwrap();
    let paths = BTreeMap::from([("input".into(), file.clone())]);
    let before = sim_io::fingerprint_files(&paths).unwrap();
    assert_eq!(
        before["input"],
        "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
    );
    std::fs::write(&file, b"abcd").unwrap();
    assert_ne!(before, sim_io::fingerprint_files(&paths).unwrap());
    assert!(sim_io::fingerprint_files(&BTreeMap::from([(
        "missing".into(),
        dir.0.join("missing")
    )]))
    .is_err());
    let plan = actual_plan();
    let input = plan.input();
    for mode in 0..9 {
        let mut s = input.spec.clone();
        match mode {
            0 => s.seeds = Some(0),
            1 => s.target_crossings = Some(0),
            2 => s.distances_m[0] = f64::NAN,
            3 => s.moments[0] = f64::INFINITY,
            4 => s.tracers = Some(0),
            5 => s.gate_halfheight_r = 1000.0,
            6 => s.geometries.clear(),
            7 => s.levels = vec!["Storm2015".into()],
            _ => s.seeds = Some(1_000_001),
        }
        if mode == 7 {
            s.event_times = Some(vec![1.0]);
        }
        assert!(build_plan(s, &input.observations).is_err(), "mode {mode}");
    }
}
#[test]
fn zero_moment_and_custom_wind_plans_remain_usable_by_summary_and_minimum(){
    let oracle=sim_io::decode_plan_summary_oracle(include_str!("../../../fixtures/godot-plan-summary-v1.json")).unwrap();
    for c in oracle.cases {
        let summary=sim_core::summary::aggregate(&c.rows,c.metric).unwrap();
        compare(&sim_io::encode_cell_value(&summary).unwrap(),&sim_io::encode_cell_value(&c.summary).unwrap(),&c.name);
        let min=sim_core::summary::minimum_moments(&summary,c.target).unwrap();
        compare(&sim_io::encode_cell_value(&min).unwrap(),&sim_io::encode_cell_value(&c.minimum).unwrap(),&c.name);
    }
    let (run,_)=partial();
    let rows:Vec<_>=run.results().iter().map(|r|r.row.clone()).collect();
    assert!(sim_core::summary::aggregate_cells(&rows,sim_core::summary::Metric::Particle).is_ok());
}

#[test]
fn planned_cells_match_the_frozen_godot_plan() {
    let cases =
        sim_io::decode_plan_oracle(include_str!("../../../fixtures/godot-plan-v1.json")).unwrap();
    for case in cases.cases {
        let plan = build_plan(case.spec, &cases.observations).unwrap();
        compare(
            &sim_io::encode_cell_value(&plan.cells().to_vec()).unwrap(),
            &sim_io::encode_cell_value(&case.cells).unwrap(),
            &case.name,
        );
    }
}

fn float(v: &Value) -> Option<f64> {
    let s = v.as_str()?.strip_prefix("f:")?;
    let mut bytes = [0; 8];
    for (i, b) in bytes.iter_mut().enumerate() {
        *b = u8::from_str_radix(&s[i * 2..i * 2 + 2], 16).unwrap();
    }
    Some(f64::from_le_bytes(bytes))
}
fn compare(a: &Value, b: &Value, path: &str) {
    if a == b {
        return;
    }
    if let (Some(a), Some(b)) = (float(a), float(b)) {
        if a.is_nan() || b.is_nan() {
            assert!(a.is_nan() && b.is_nan(), "NaN at {path}");
            return;
        }
        if a.is_infinite() || b.is_infinite() {
            assert_eq!(a, b, "infinity at {path}");
            return;
        }
        let delta = (a - b).abs();
        let tolerance = if path.contains(".b_t[") || path.ends_with(".imf_1au_t") {
            1e-18 + b.abs() * 1e-12
        } else if path.contains("pressure_pa") {
            1e-24 + b.abs() * 1e-12
        } else {
            1e-10 + b.abs() * 1e-11
        };
        assert!(
            delta <= tolerance,
            "{path}: {a:e} != {b:e}, delta {delta:e}"
        );
        println!("plan float difference {path}: {delta:e}, ref {b:e}");
        return;
    }
    match (a, b) {
        (Value::Object(a), Value::Object(b)) => {
            assert_eq!(
                a.keys().collect::<Vec<_>>(),
                b.keys().collect::<Vec<_>>(),
                "{path} keys"
            );
            for (k, v) in b {
                compare(&a[k], v, &format!("{path}.{k}"));
            }
        }
        (Value::Array(a), Value::Array(b)) => {
            assert_eq!(a.len(), b.len(), "{path} length");
            for (i, (a, b)) in a.iter().zip(b).enumerate() {
                compare(a, b, &format!("{path}[{i}]"));
            }
        }
        _ => assert_eq!(a, b, "discrete field {path}"),
    }
}
