use sim_core::{em, particle::ParticleIntegrator};
#[test]
fn boris_preserves_free_stream_velocity() {
    assert_eq!(
        em::boris_velocity([1.0, 2.0, 3.0], [0.0; 3], [0.0; 3], 1.0, 0.5),
        [1.0, 2.0, 3.0]
    );
}
#[test]
fn collision_ties_choose_planet_and_earlier_surfaces_win() {
    use sim_core::particle::{first_impact, ImpactKind};
    assert_eq!(first_impact(0.5, 0.5).unwrap().kind, ImpactKind::Planet);
    assert_eq!(first_impact(0.6, 0.5).unwrap().kind, ImpactKind::Satellite);
    assert_eq!(first_impact(0.5, 0.6).unwrap().kind, ImpactKind::Planet);
    assert_eq!(first_impact(2.0, 2.0), None);
}
#[test]
fn magnetic_only_boris_preserves_energy_and_converges_in_phase() {
    let o = sim_io::decode_oracle(include_str!("../../../fixtures/godot-v1.json")).unwrap();
    let mut c = o.paired.config;
    c.physics.field_model = sim_core::FieldModel::Vacuum;
    c.physics.planet_field_enabled = false;
    c.physics.satellite_enabled = false;
    c.physics.imf_1au_t = 5e-9;
    c.physics.imf_angle_deg = 0.0;
    c.physics.imf_elevation_deg = 0.0;
    c.physics.wind_angle_deg = 0.0;
    c.physics.storm_enabled = false;
    c.numerical.gyro_limit_rad = 0.5;
    let mut p = o.cases[0].initial.particles[0].clone();
    p.p = [-2.0 * c.physics.radius_m, 3.0 * c.physics.radius_m, 0.0];
    p.v = [0.0, 4e5, 5e4];
    p.initial_v = p.v;
    p.mass = em::MP;
    p.charge = em::QE;
    let i = ParticleIntegrator::new(&c, true, None).unwrap();
    let get = |r: sim_core::particle::AdvanceReport| match r.outcome {
        sim_core::StepOutcome::Advanced(x) => x.particle,
        _ => panic!("unexpected error"),
    };
    let full = get(i.advance(&p, 0.0, 1.0));
    let half = get(i.advance(&p, 0.0, 0.5));
    let halves = get(i.advance(&half, 0.5, 0.5));
    close(em::dot(full.v, full.v), em::dot(p.v, p.v), 1e-6);
    close(em::dot(halves.v, halves.v), em::dot(p.v, p.v), 1e-6);
    let angle = p.charge / p.mass * 5e-9;
    let exact = [
        0.0,
        p.v[1] * angle.cos() + p.v[2] * angle.sin(),
        p.v[2] * angle.cos() - p.v[1] * angle.sin(),
    ];
    assert!(
        em::length(em::add(halves.v, em::mul(exact, -1.0)))
            < em::length(em::add(full.v, em::mul(exact, -1.0)))
    );
    assert_eq!(full.p[2], 0.0);
    assert!(full.v[2] != 0.0);
}
#[test]
fn invalid_input_errors_are_atomic_and_do_not_publish_mutated_particles() {
    let o = sim_io::decode_oracle(include_str!("../../../fixtures/godot-v1.json")).unwrap();
    let c = &o.cases[0].config;
    let p = &o.cases[0].initial.particles[0];
    let before = p.clone();
    let i = ParticleIntegrator::new(c, true, None).unwrap();
    for dt in [-1.0, f64::NAN, f64::INFINITY] {
        let output = i.advance(p, 0.0, dt);
        assert!(matches!(output.outcome, sim_core::StepOutcome::Failed(_)));
        assert_eq!(*p, before);
    }
}
#[test]
fn saved_godot_particle_outcomes_match() {
    let oracle = sim_io::decode_oracle(include_str!("../../../fixtures/godot-v1.json")).unwrap();
    let table = sim_io::decode_projector(include_str!(
        "../../../../assets/research/shield-curved-projector.json"
    ))
    .unwrap();
    for case in oracle.cases {
        let integrator = ParticleIntegrator::new(&case.config, true, Some(table.clone())).unwrap();
        let mut time = case.initial.time_s;
        for frame in case.frames {
            for sample in frame.outcomes {
                let actual = integrator.advance(&sample.input, time, case.config.numerical.dt_s);
                compare(&actual.outcome, &sample.output);
            }
            time = frame.state.time_s;
        }
    }
}
#[test]
fn full_paths_and_ordered_events_match_godot() {
    let oracle =
        sim_io::decode_particle_oracle(include_str!("../../../fixtures/godot-particle-v5.json"))
            .unwrap();
    let table = sim_io::decode_projector(include_str!(
        "../../../../assets/research/shield-curved-projector.json"
    ))
    .unwrap();
    let mut count = 0;
    let mut events = 0;
    let mut max_error = [0.0_f64; 2];
    let mut max_retry = 0;
    for case in oracle.cases {
        let integrator = ParticleIntegrator::with_domain(
            &case.config,
            case.domain,
            case.shield,
            Some(table.clone()),
        )
        .unwrap();
        let mut continued = case.frames[0].input.clone();
        for (index, frame) in case.frames.into_iter().enumerate() {
            if case.reverse_frames.contains(&index) {
                continued.v = em::mul(continued.v, -1.0);
            }
            let original = frame.input.clone();
            let actual = integrator.advance(&frame.input, frame.time_s, frame.dt);
            println!(
                "Checking {} at {} ({} events)",
                case.name,
                frame.time_s,
                frame.events.len()
            );
            let independent_error = compare(&actual.outcome, &frame.output);
            let chained = integrator.advance(&continued, frame.time_s, frame.dt);
            let cumulative_error = compare(&chained.outcome, &frame.output);
            assert_eq!(chained.retirement, actual.retirement);
            assert_eq!(chained.midpoint_attempts, frame.retries);
            assert_eq!(chained.substeps.len(), frame.substeps.len());
            for (a, b) in chained.substeps.iter().zip(&frame.substeps) {
                close(*a, *b, 1e-16);
            }
            for axis in 0..2 {
                max_error[axis] = max_error[axis]
                    .max(independent_error[axis])
                    .max(cumulative_error[axis]);
            }
            assert_eq!(chained.events.len(), frame.events.len());
            for (a, b) in chained.events.iter().zip(&frame.events) {
                assert_eq!((a.kind, a.substep), (b.kind, b.substep));
                close(a.time_s, b.time_s, 1e-12);
                close(a.fraction, b.fraction, 1e-12);
            }
            if let sim_core::StepOutcome::Advanced(output) = chained.outcome {
                continued = output.particle;
            }
            assert_eq!(frame.input, original);
            assert_eq!(actual.events.len(), frame.events.len());
            assert_eq!(actual.midpoint_attempts, frame.retries);
            max_retry = max_retry.max(frame.retries.iter().copied().max().unwrap_or(0));
            assert_eq!(actual.substeps.len(), frame.substeps.len());
            for (a, b) in actual.substeps.iter().zip(&frame.substeps) {
                close(*a, *b, 1e-16);
            }
            if let sim_core::StepOutcome::Advanced(output) = &actual.outcome {
                let reason = if output.overflow == Some(true) {
                    Some(sim_core::particle::RetirementReason::SubstepBudget)
                } else if !output.alive && !output.hit && !output.satellite_hit {
                    Some(sim_core::particle::RetirementReason::DomainExit)
                } else {
                    None
                };
                assert_eq!(actual.retirement, reason, "{}", case.name);
                assert_eq!(
                    integrator.inside_satellite_boundary(
                        output.particle.p,
                        frame.time_s + output.elapsed
                    ),
                    frame.inside_satellite
                );
            } else {
                assert_eq!(actual.retirement, None);
            }
            for (a, b) in actual.events.iter().zip(&frame.events) {
                assert_eq!((a.kind, a.substep), (b.kind, b.substep), "{}", case.name);
                close(a.time_s, b.time_s, 1e-12);
                close(a.fraction, b.fraction, 1e-12);
            }
            events += frame.events.len();
            count += 1;
        }
    }
    for r in oracle.residence {
        let integrator =
            ParticleIntegrator::with_domain(&r.config, r.domain, true, Some(table.clone()))
                .unwrap();
        assert_eq!(
            integrator.retirement_before_advance(&r.particle, r.time_s),
            if r.expired {
                Some(sim_core::particle::RetirementReason::ResidenceTime)
            } else {
                None
            }
        );
    }
    assert!(max_retry > 1);
    println!("PARTICLE COMPARISON: {count} updates, {events} ordered events, max position error {} m, velocity error {} m/s, max midpoint attempts {max_retry}",max_error[0],max_error[1]);
}
fn close(a: f64, b: f64, atol: f64) {
    assert!((a - b).abs() <= atol + 1e-11 * b.abs(), "{a:e} vs {b:e}");
}
fn weighted(a: f64, b: f64) {
    assert!(
        (a - b).abs() <= 1e-15_f64.max(b.abs() * 1e-12),
        "weighted {a:e} != {b:e}"
    );
}
fn relative(a: f64, b: f64, tolerance: f64) {
    if b == 0.0 {
        assert_eq!(a, 0.0);
    } else {
        assert!(
            (a - b).abs() <= b.abs() * tolerance,
            "relative {a:e} != {b:e}"
        );
    }
}
fn compare(a: &sim_core::StepOutcome, b: &sim_core::StepOutcome) -> [f64; 2] {
    let mut error = [0.0_f64; 2];
    match (a, b) {
        (sim_core::StepOutcome::Failed(a), sim_core::StepOutcome::Failed(b)) => {
            assert_eq!(a.error, b.error)
        }
        (sim_core::StepOutcome::Advanced(a), sim_core::StepOutcome::Advanced(b)) => {
            for (x, y) in a.particle.p.iter().zip(&b.particle.p) {
                close(*x, *y, 1e-5);
                error[0] = error[0].max((x - y).abs());
            }
            for (x, y) in a.particle.v.iter().zip(&b.particle.v) {
                close(*x, *y, 1e-6);
                error[1] = error[1].max((x - y).abs());
            }
            assert_eq!(
                (
                    a.alive,
                    a.hit,
                    a.satellite_hit,
                    a.overflow,
                    a.count,
                    a.probe_count
                ),
                (
                    b.alive,
                    b.hit,
                    b.satellite_hit,
                    b.overflow,
                    b.count,
                    b.probe_count
                )
            );
            close(a.elapsed, b.elapsed, 1e-12);
            weighted(a.number, b.number);
            relative(a.energy, b.energy, 1e-10);
            close(a.gyro, b.gyro, 1e-12);
            close(a.deflection, b.deflection, 1e-9);
            weighted(a.probe_number, b.probe_number);
            relative(a.probe_momentum, b.probe_momentum, 1e-12);
            for (x, y) in [
                a.particle.mass,
                a.particle.charge,
                a.particle.weight,
                a.particle.born_time_s,
            ]
            .into_iter()
            .chain(a.particle.initial_v)
            .zip(
                [
                    b.particle.mass,
                    b.particle.charge,
                    b.particle.weight,
                    b.particle.born_time_s,
                ]
                .into_iter()
                .chain(b.particle.initial_v),
            ) {
                assert_eq!(x.to_bits(), y.to_bits());
            }
            assert_eq!(
                a.particle.source_y_m.map(f64::to_bits),
                b.particle.source_y_m.map(f64::to_bits)
            );
            assert_eq!(
                (
                    a.particle.id,
                    &a.particle.kind,
                    a.particle.measured,
                    a.particle.entry_exposure_seen,
                    a.particle.entry_boundary_seen,
                    a.particle.entry_shell_seen,
                    a.exposure_event
                ),
                (
                    b.particle.id,
                    &b.particle.kind,
                    b.particle.measured,
                    b.particle.entry_exposure_seen,
                    b.particle.entry_boundary_seen,
                    b.particle.entry_shell_seen,
                    b.exposure_event
                )
            );
            for (x, y) in [
                (
                    a.particle.entry_boundary_theta_deg,
                    b.particle.entry_boundary_theta_deg,
                ),
                (
                    a.particle.entry_boundary_bn_ratio,
                    b.particle.entry_boundary_bn_ratio,
                ),
                (
                    a.particle.entry_boundary_vz_fraction,
                    b.particle.entry_boundary_vz_fraction,
                ),
            ] {
                match (x, y) {
                    (Some(x), Some(y)) => close(x, y, 1e-9),
                    (None, None) => {}
                    _ => panic!("optional boundary state differs"),
                }
            }
            match (&a.entry_event, &b.entry_event) {
                (sim_core::CrossingEvent::None(_), sim_core::CrossingEvent::None(_)) => {}
                (sim_core::CrossingEvent::Recorded(x), sim_core::CrossingEvent::Recorded(y)) => {
                    assert_eq!(x.day, y.day);
                    close(x.latitude_deg, y.latitude_deg, 1e-9);
                    assert_eq!(x.weight.to_bits(), y.weight.to_bits());
                    for (a, b) in [
                        (x.boundary_theta_deg, y.boundary_theta_deg),
                        (x.boundary_bn_ratio, y.boundary_bn_ratio),
                        (x.boundary_vz_fraction, y.boundary_vz_fraction),
                    ] {
                        match (a, b) {
                            (Some(a), Some(b)) => close(a, b, 1e-9),
                            (None, None) => {}
                            _ => panic!("shell diagnostic differs"),
                        }
                    }
                }
                _ => panic!("shell event differs"),
            }
        }
        _ => panic!("outcome kind differs: {a:?} vs {b:?}"),
    }
    error
}
