use sim_core::rng::GodotRng;
use sim_core::{fields, injection::SourceState};
fn same_particle_bits(a: &sim_core::Particle, b: &sim_core::Particle) {
    assert_eq!(a, b);
    let scalars = |p: &sim_core::Particle| [p.mass, p.charge, p.weight, p.born_time_s];
    for (x, y) in
        a.p.iter()
            .chain(&a.v)
            .chain(&a.initial_v)
            .copied()
            .chain(scalars(a))
            .zip(
                b.p.iter()
                    .chain(&b.v)
                    .chain(&b.initial_v)
                    .copied()
                    .chain(scalars(b)),
            )
    {
        assert_eq!(x.to_bits(), y.to_bits(), "particle {} scalar bits", a.id);
    }
    assert_eq!(
        a.source_y_m.map(f64::to_bits),
        b.source_y_m.map(f64::to_bits)
    );
}
#[test]
fn initial_state_matches_pinned_godot() {
    assert_eq!(GodotRng::seeded(20261015).state().0, 3282943200161457437);
}
#[test]
fn zero_exponent_and_signed_state_edges_match() {
    let cases =
        sim_io::decode_rng_oracle(include_str!("../../../fixtures/godot-rng-edges-v1.json"))
            .unwrap();
    for s in cases {
        let mut r = GodotRng::restore(s.before);
        assert_eq!(r.normal(37.25, 1.125).to_bits(), s.normal.to_bits());
        assert_eq!(r.state(), s.after_normal);
        assert_eq!(r.range(-3.75, 10.125).to_bits(), s.range.to_bits());
        assert_eq!(r.state(), s.after_range);
    }
}

#[test]
fn malformed_source_requests_preserve_rng_and_cursor() {
    let o = sim_io::decode_oracle(include_str!("../../../fixtures/godot-v1.json")).unwrap();
    let c = &o.cases[0].config;
    let d = fields::domain(&c.physics);
    let mut source = SourceState::new(c).unwrap();
    let before = (
        source.rng.state(),
        source.next_id,
        source.emission_remainder,
    );
    for time in [f64::NAN, -1.0, f64::INFINITY] {
        assert!(source.initialize(c, &d, time).is_err());
        assert!(source.emit(c, &d, time).is_err());
        assert_eq!(
            (
                source.rng.state(),
                source.next_id,
                source.emission_remainder
            ),
            before
        );
    }
    let mut bad = d.clone();
    bad.height = f64::INFINITY;
    assert!(source.initialize(c, &bad, 0.0).is_err());
    assert!(source.emit(c, &bad, 0.0).is_err());
    bad = d.clone();
    bad.xmax = bad.xmin;
    assert!(source.emit(c, &bad, 0.0).is_err());
    source.next_id = i64::MAX as u64;
    assert!(source.initialize(c, &d, 0.0).is_err());
    assert_eq!(source.rng.state(), before.0);
    source.next_id = 0;
    source.emission_remainder = 1.0;
    assert!(source.emit(c, &d, 0.0).is_err());
    source.emission_remainder = 0.0;
    let tiny = sim_core::Domain {
        xmin: -1.0,
        xmax: 1.0,
        height: 1.0,
    };
    assert!(source.emit(c, &tiny, 0.0).is_err());
    assert_eq!(
        (
            source.rng.state(),
            source.next_id,
            source.emission_remainder
        ),
        before
    );
}

#[test]
fn sixty_four_steps_and_midstream_restore_match_every_candidate() {
    verify_source(
        include_str!("../../../fixtures/godot-injection64-v1.json"),
        true,
    );
}
#[test]
fn species_charge_state_and_storm_fronts_match_every_candidate() {
    verify_source(
        include_str!("../../../fixtures/godot-injection-extended-v1.json"),
        false,
    );
}
fn verify_source(text: &str, require_rejections: bool) {
    let cases = sim_io::decode_source_oracle(text).unwrap();
    let mut rejected = 0;
    for case in cases {
        let d = fields::domain(&case.config.physics);
        let mut source = SourceState::new(&case.config).unwrap();
        let initial = source.initialize(&case.config, &d, 0.0).unwrap();
        assert_eq!(initial.len(), case.initial.len());
        for (a, e) in initial.iter().zip(&case.initial) {
            same_particle_bits(&a.particle, &e.particle);
            assert_eq!(a.before, e.before);
            assert_eq!(a.after, e.after);
            assert_eq!(a.accepted, e.accepted);
        }
        for (index, frame) in case.frames.iter().enumerate() {
            if index == 32 {
                source = SourceState::restore(&case.config, &d, frame.time_s, source.checkpoint())
                    .unwrap();
            }
            let draws = source.emit(&case.config, &d, frame.time_s).unwrap();
            assert_eq!(draws.len(), frame.draws.len());
            for (a, e) in draws.iter().zip(&frame.draws) {
                same_particle_bits(&a.particle, &e.particle);
                assert_eq!(a.before, e.before);
                assert_eq!(a.after, e.after);
                assert_eq!(a.accepted, e.accepted);
                rejected += usize::from(!a.accepted);
            }
            assert_eq!(source.rng.state(), frame.rng_state);
            assert_eq!(source.next_id, frame.next_id);
            assert_eq!(
                source.emission_remainder.to_bits(),
                frame.remainder.to_bits()
            );
        }
    }
    if require_rejections {
        assert!(rejected > 0);
    }
}

#[test]
fn recorded_initialization_and_step_injections_match() {
    let oracle = sim_io::decode_oracle(include_str!("../../../fixtures/godot-v1.json")).unwrap();
    for case in oracle.cases {
        let d = fields::domain(&case.config.physics);
        let mut source = SourceState::new(&case.config).unwrap();
        let initial = source.initialize(&case.config, &d, 0.0).unwrap();
        assert_eq!(initial.len(), case.initial_draws.len(), "{}", case.name);
        for (actual, expected) in initial.iter().zip(&case.initial_draws) {
            same_particle_bits(&actual.particle, &expected.particle);
            assert_eq!(actual.accepted, expected.accepted);
            assert_eq!(actual.before, expected.before);
            assert_eq!(actual.after, expected.after);
        }
        assert_eq!(source.rng.state(), case.initial.rng_state);
        let mut time = case.initial.time_s;
        for frame in &case.frames {
            let before = source.clone();
            let draws = source.emit(&case.config, &d, time).unwrap();
            assert_eq!(draws.len(), frame.draws.len(), "{} at {time}", case.name);
            for (actual, expected) in draws.iter().zip(&frame.draws) {
                same_particle_bits(&actual.particle, &expected.particle);
                assert_eq!(actual.accepted, expected.accepted);
                assert_eq!(actual.after, expected.after);
            }
            if !frame.ok {
                source = before;
            }
            assert_eq!(source.rng.state(), frame.state.rng_state);
            assert_eq!(source.next_id, frame.state.next_id);
            assert_eq!(
                source.emission_remainder.to_bits(),
                frame.state.emission_remainder.to_bits()
            );
            time = frame.state.time_s;
        }
    }
}

#[test]
fn mixed_samples_and_state_match_godot_bits() {
    let mut rng = GodotRng::seeded(20261015);
    assert_eq!(
        rng.normal(0.0, 1.0).to_bits(),
        4601842325973368832,
        "normal 0"
    );
    assert_eq!(
        rng.range(-1.0, 1.0).to_bits(),
        4602757380566941696,
        "range 0"
    );
    assert_eq!(rng.state().0, -342229191413697317);
    assert_eq!(
        rng.normal(0.0, 1.0).to_bits(),
        4603558547123339264,
        "normal 1"
    );
    assert_eq!(
        rng.range(-1.0, 1.0).to_bits(),
        13823436449304805376,
        "range 1"
    );
    assert_eq!(rng.state().0, -6502267772883799639);
    assert_eq!(
        rng.normal(0.0, 1.0).to_bits(),
        4604101625336823808,
        "normal 2"
    );
    assert_eq!(
        rng.range(-1.0, 1.0).to_bits(),
        13820156698460946432,
        "range 2"
    );
    assert_eq!(rng.state().0, 3216990219602172679);
    assert_eq!(
        rng.normal(0.0, 1.0).to_bits(),
        13832088614751698944,
        "normal 3"
    );
    assert_eq!(
        rng.range(-1.0, 1.0).to_bits(),
        4604071487014436864,
        "range 3"
    );
    assert_eq!(rng.state().0, -8153674076956396427);
    assert_eq!(
        rng.normal(0.0, 1.0).to_bits(),
        13830254532719804416,
        "normal 4"
    );
    assert_eq!(
        rng.range(-1.0, 1.0).to_bits(),
        4605027280446554112,
        "range 4"
    );
    assert_eq!(rng.state().0, -819368152085093005);
    assert_eq!(
        rng.normal(0.0, 1.0).to_bits(),
        13829710687317786624,
        "normal 5"
    );
    assert_eq!(
        rng.range(-1.0, 1.0).to_bits(),
        13821070300281831424,
        "range 5"
    );
    assert_eq!(rng.state().0, 6302885636943403393);
    assert_eq!(
        rng.normal(0.0, 1.0).to_bits(),
        13831188774006030336,
        "normal 6"
    );
    assert_eq!(
        rng.range(-1.0, 1.0).to_bits(),
        13827431028735606784,
        "range 6"
    );
    assert_eq!(rng.state().0, -8334755973097414625);
    assert_eq!(
        rng.normal(0.0, 1.0).to_bits(),
        13831011173887115264,
        "normal 7"
    );
    assert_eq!(
        rng.range(-1.0, 1.0).to_bits(),
        13814110103915200512,
        "range 7"
    );
    assert_eq!(rng.state().0, -8999755332597363507);
}
