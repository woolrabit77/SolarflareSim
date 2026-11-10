use serde_json::Value;
use sim_core::*;
use sim_io::{
    decode_checkpoint, decode_experiment, decode_legacy_config, encode_checkpoint,
    encode_experiment, native,
};
use sim_io::{decode_oracle, encode_oracle};

const GOLDEN: &str = include_str!("../../../fixtures/godot-v1.json");

#[test]
fn frozen_godot_data_survives_the_typed_boundary() {
    let original: Value = serde_json::from_str(GOLDEN).unwrap();
    let typed = decode_oracle(GOLDEN).unwrap();
    assert_eq!(typed.cases.len(), 4);
    assert_eq!(typed.paired.step_index, 1);
    assert_eq!(encode_oracle(&typed).unwrap(), original);
}

#[test]
fn integer_identity_and_float_bits_survive_checkpoint() {
    let mut state = decode_oracle(GOLDEN).unwrap().paired;
    state.off.particles[0].id = 9_007_199_254_740_993;
    state.off.next_id = 9_007_199_254_740_994;
    state.off.rng_state = RngState(i64::MIN);
    state.off.particles[0].v = [-0.0, f64::MIN_POSITIVE, f64::MAX];
    state.off.particles[0].entry_shell_seen = Some(true);
    state.off.particles[0].entry_boundary_seen = Some(true);
    state.off.particles[0].entry_exposure_seen = Some(true);
    state.off.particles[0].entry_boundary_theta_deg = Some(90.0);
    state.off.particles[0].entry_boundary_bn_ratio = Some(0.25);
    state.off.particles[0].entry_boundary_vz_fraction = Some(0.5);
    let j = encode_checkpoint(&state).unwrap();
    let restored = decode_checkpoint(&j).unwrap();
    assert_eq!(restored.off.particles[0].id, 9_007_199_254_740_993);
    assert_eq!(restored.off.rng_state.0, i64::MIN);
    assert_eq!(
        restored.off.particles[0].v.map(f64::to_bits),
        state.off.particles[0].v.map(f64::to_bits)
    );
    assert_eq!(encode_checkpoint(&restored).unwrap(), j);
}

#[test]
fn configuration_boundaries_and_cross_constraints_are_checked() {
    let original = decode_oracle(GOLDEN).unwrap().paired.config;
    let mut c = original.clone();
    c.numerical.seed = i32::MAX as u64;
    c.numerical.dt_s = 1e-8;
    c.numerical.max_substeps = 8192;
    c.numerical.tracers = 2000;
    assert!(c.validate().is_ok());
    c.numerical.dt_s = 10.0;
    assert!(c.validate().is_ok());
    c.numerical.max_substeps = 65536;
    assert!(c.validate().is_err());
    c.numerical.experiment_mode = true;
    assert!(c.validate().is_ok());
    c.numerical.seed += 1;
    assert!(c.validate().is_err());
    let mut c = original.clone();
    c.physics.measurement_kind = MeasurementKind::PlanetExposure;
    assert!(c.validate().is_err());
    let mut c = original;
    c.physics.radius_m = f64::INFINITY;
    assert!(c.validate().is_err());
}

#[test]
fn missing_legacy_options_use_historical_defaults() {
    let mut j: Value = serde_json::from_str(GOLDEN).unwrap();
    let c = j["cases"][0]["config"].as_object_mut().unwrap();
    for key in [
        "source_mode",
        "start_at_arrival",
        "compute_backend",
        "field_model",
        "measurement_kind",
        "reconnection_entry",
        "shadow_pressure_enabled",
        "pressure_probe_enabled",
        "pressure_probe_x_m",
        "pressure_probe_halfheight_m",
        "satellite_absorbing",
        "experiment_mode",
        "planet_field_enabled",
        "satellite_enabled",
    ] {
        c.remove(key);
    }
    let restored = decode_legacy_config(Value::Object(c.clone())).unwrap();
    assert_eq!(restored.physics.source_mode, SourceMode::LocalBoundary);
    assert!(!restored.physics.start_at_arrival);
    assert_eq!(restored.execution.compute_backend, Backend::GDScript);
}

#[test]
fn checkpoint_rejects_corrupt_states() {
    let state = decode_oracle(GOLDEN).unwrap().paired;
    let j = encode_checkpoint(&state).unwrap();
    for path in ["/state/off/number", "/state/off/latitude_energy/0"] {
        let mut bad = j.clone();
        *bad.pointer_mut(path).unwrap() = Value::String("f:000000000000f87f".into());
        assert!(decode_checkpoint(&bad).is_err(), "{path}");
    }
    let mut bad = j.clone();
    bad["state"]["off"]["particles"][0]["born_time_s"] = Value::String("f:0000000000005940".into());
    assert!(decode_checkpoint(&bad).is_err());
    let mut bad = j.clone();
    bad["schema"] = "future/99".into();
    assert!(decode_checkpoint(&bad).is_err());
    let mut bad = j.clone();
    bad["state"]["off"]["latitude_samples"] = serde_json::json!([]);
    assert!(decode_checkpoint(&bad).is_err());
    let mut bad = j.clone();
    bad["state"]["config"]["geometry"] = "unknown".into();
    assert!(decode_checkpoint(&bad).is_err());
    let mut bad = j.clone();
    bad["state"]["off"]["next_id"] = "i:9223372036854775808".into();
    assert!(decode_checkpoint(&bad).is_err());
    let mut bad = j.clone();
    bad["state"]["off"]["particles"][0]["p"][0] = "f:한글123456789012".into();
    assert!(decode_checkpoint(&bad).is_err());
}

#[test]
fn native_layouts_preserve_fields_and_reject_loss() {
    assert!(native::custom_sources(&[]).unwrap().is_empty());
    let src = native::custom_sources(&[1.0, 2.0, 3.0, 4.0, 5.0, 6.0]).unwrap();
    assert_eq!(src[0].moment_am2, 4.0);
    assert!(native::custom_sources(&[0.0; 5]).is_err());
    assert!(native::custom_sources(&[0.0; 6]).is_err());
    let o = decode_oracle(GOLDEN).unwrap();
    for c in &o.cases {
        let n = native::constants(&c.constants).unwrap();
        assert_eq!(
            n.slots().map(f64::to_bits).as_slice(),
            c.constants.iter().map(|x| x.to_bits()).collect::<Vec<_>>()
        );
        if !c.batch_particle.is_empty() {
            let p = native::batch_particle(&c.batch_particle).unwrap();
            p.particle().unwrap();
            assert_eq!(
                p.slots().map(f64::to_bits).as_slice(),
                c.batch_particle
                    .iter()
                    .map(|x| x.to_bits())
                    .collect::<Vec<_>>()
            );
        }
    }
    assert!(native::constants(&[0.0; 301]).is_err());
    let mut c = o.cases[0].constants.clone();
    c[25] = 4.0;
    assert!(native::constants(&c).is_err());
    let mut p = o.cases[0].batch_particle.clone();
    p[14] = 9007199254740992.0;
    assert!(native::batch_particle(&p).is_err());
    p = o.cases[0].batch_particle.clone();
    p[12] = 0.5;
    assert!(native::batch_particle(&p).is_err());
    p = o.cases[0].batch_particle.clone();
    p[15] = 4.0;
    assert!(native::batch_particle(&p).is_ok());
    let mut h = [0.0; 16];
    h[0] = 1.0;
    h[3] = 1.0;
    h[4] = 128.0;
    assert_eq!(native::batch_header(&h).unwrap().slots(), h);
    h[13] = 1.0;
    assert!(native::batch_header(&h).is_err());
    let mut e = vec![0.0];
    e.extend_from_slice(&o.cases[0].batch_particle);
    assert!(native::batch_event(&e, true).is_ok());
    assert!(native::batch_event(&e, false).is_ok());
    e[0] = 64.0;
    assert!(native::batch_event(&e, true).is_err());
}

#[test]
fn experiment_null_semantics_and_host_metadata_survive() {
    let mut e = decode_oracle(GOLDEN).unwrap().experiment;
    e.spec.experiment_kind = Some(2);
    e.spec.metric_key = Some("eta_particle_pct".into());
    e.spec.export_base = Some("ignored-host-path".into());
    let j = encode_experiment(&e).unwrap();
    let r = decode_experiment(&j).unwrap();
    assert_eq!(encode_experiment(&r).unwrap(), j);
    let CellResult::Completed(ref mut c) = e.results[0] else {
        panic!()
    };
    c.measurements.off_entry.events.push(EntryEvent {
        latitude_deg: 0.0,
        day: true,
        weight: 1.0,
        boundary_theta_deg: None,
        boundary_bn_ratio: None,
        boundary_vz_fraction: None,
    });
    c.measurements.off_standoff_m = f64::INFINITY;
    c.measurements.on_standoff_m = f64::from_bits(0x7ff8_0000_0000_0123);
    let j = encode_experiment(&e).unwrap();
    assert!(j["checkpoint"]["results"][0]["off_entry"]["events"][0]
        .as_object()
        .unwrap()
        .contains_key("boundary_bn_ratio"));
    assert_eq!(
        encode_experiment(&decode_experiment(&j).unwrap()).unwrap(),
        j
    );
    e.results.push(e.results[0].clone());
    assert!(encode_experiment(&e).is_err());
}

#[test]
fn empty_populations_and_readonly_display_are_valid() {
    let mut s = decode_oracle(GOLDEN).unwrap().paired;
    s.off.particles.clear();
    s.on.particles.clear();
    let before = encode_checkpoint(&s).unwrap();
    assert!(s.display(7).off_positions_m.is_empty());
    assert_eq!(before, encode_checkpoint(&s).unwrap());
    decode_checkpoint(&before).unwrap();
}

#[test]
fn godot_variant_migration_preserves_source_identity() {
    let state: Value = serde_json::from_str(include_str!(
        "../../../fixtures/legacy-recording-state.json"
    ))
    .unwrap();
    let s = sim_io::decode_imported_state(&state).unwrap();
    assert_eq!(sim_io::encode_imported_state(&s).unwrap(), state);
    let cells: Value =
        serde_json::from_str(include_str!("../../../fixtures/legacy-experiment.json")).unwrap();
    let c = sim_io::decode_imported_experiment(&cells).unwrap();
    assert_eq!(sim_io::encode_imported_experiment(&c).unwrap(), cells);
}
