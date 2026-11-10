use sim_core::{
    fields::{FieldContext, Layer},
    solar,
};
#[test]
fn exact_boundary_and_adjacent_values_keep_legacy_inclusion() {
    let r = 1.0_f64;
    assert!(sim_core::confined::contains(
        [-f64::from_bits(r.to_bits() - 1), 0.0, 0.0],
        r
    ));
    assert!(sim_core::confined::contains([-r, 0.0, 0.0], r));
    assert!(!sim_core::confined::contains(
        [-f64::from_bits(r.to_bits() + 1), 0.0, 0.0],
        r
    ));
    assert!(!sim_core::confined::contains([0.0; 3], 0.0));
    assert!(!sim_core::confined::contains([0.0; 3], f64::INFINITY));
}
#[test]
fn constant_imf_and_motional_electric_field_are_spatially_uniform() {
    let oracle = sim_io::decode_oracle(include_str!("../../../fixtures/godot-v1.json")).unwrap();
    let mut config = oracle.paired.config;
    config.physics.planet_field_enabled = false;
    config.physics.satellite_enabled = false;
    config.physics.storm_enabled = false;
    config.physics.field_model = sim_core::FieldModel::Vacuum;
    config.physics.source_mode = sim_core::SourceMode::LocalBoundary;
    config.physics.wind_angle_deg = 0.0;
    config.physics.imf_angle_deg = 90.0;
    config.physics.imf_elevation_deg = 0.0;
    config.physics.imf_1au_t = 5e-9;
    config.physics.speed_m_s = 4e5;
    let f = FieldContext::new(&config, None).unwrap();
    for p in [[0.0; 3], [-1e8, 2e7, 0.0], [1e7, -1e7, 0.0]] {
        let b = f.magnetic(p, 50.0, true, Layer::Combined);
        close(b[0], 0.0, 1e-18, "uniform Bx");
        close(b[1], 5e-9, 1e-18, "uniform By");
        close(
            f.wind(50.0, p[0], p[1], true).e[2],
            -0.002,
            1e-12,
            "motional Ez",
        );
    }
}
#[test]
fn godot_constant_bounds_and_exposure_cache_are_preserved() {
    let oracle = sim_io::decode_oracle(include_str!("../../../fixtures/godot-v1.json")).unwrap();
    let mut c = oracle.paired.config;
    c.physics.ion_charge_c = sim_core::em::QE * 30.0;
    c.physics.ion_mass_kg = sim_core::em::MP * 100.0;
    assert!(c.validate().is_ok());
    c.physics.ion_charge_c = f64::from_bits(c.physics.ion_charge_c.to_bits() + 1);
    assert!(c.validate().is_err());
    c.physics.ion_charge_c = sim_core::em::QE;
    c.physics.field_model = sim_core::FieldModel::Confined;
    let table = sim_io::decode_projector(include_str!(
        "../../../../assets/research/shield-curved-projector.json"
    ))
    .unwrap();
    let f = FieldContext::new(&c, Some(table)).unwrap();
    let field = f.confinement().unwrap();
    assert!(std::ptr::eq(field.exposure(0.0), field.exposure(0.1)));
}
fn close(a: f64, b: f64, atol: f64, context: &str) {
    if b.is_nan() {
        assert!(a.is_nan(), "{context}: {a} != NaN");
        return;
    }
    if b.is_infinite() {
        assert_eq!(a, b, "{context}");
        return;
    }
    assert!(
        (a - b).abs() <= atol + 1e-11 * b.abs(),
        "{context}: actual {a:e}, expected {b:e}, diff {:e}",
        (a - b).abs()
    );
}
#[test]
fn fields_match_frozen_godot_queries() {
    verify(
        include_str!("../../../fixtures/godot-field-v1.json"),
        Some(512),
    );
}
#[test]
fn extended_boundaries_orbits_reconnection_and_theory_match() {
    verify(
        include_str!("../../../fixtures/godot-field-extended-v1.json"),
        None,
    );
}
#[test]
fn off_on_initialization_preserves_pressure_override_scope() {
    verify(
        include_str!("../../../fixtures/godot-branch-fields-v1.json"),
        Some(16),
    );
}
fn verify(text: &str, expected_count: Option<usize>) {
    let data = sim_io::decode_field_oracle(text).unwrap();
    let table = sim_io::decode_projector(include_str!(
        "../../../../assets/research/shield-curved-projector.json"
    ))
    .unwrap();
    let mut n = 0;
    let mut max_b = 0.0_f64;
    let mut max_e = 0.0_f64;
    for (case_id, case) in data.cases.iter().enumerate() {
        let f = match case.branch {
            Some(enabled) => FieldContext::for_branch(&case.config, enabled, Some(table.clone())),
            None => {
                FieldContext::with_domain(&case.config, case.domain.clone(), Some(table.clone()))
            }
        }
        .unwrap();
        close(
            solar::first_arrival(&case.config.physics, f.domain().xmin),
            case.first_arrival,
            1e-12,
            "arrival",
        );
        for s in &case.samples {
            let label = format!("case {case_id} p {:?} t {} shield {}", s.p, s.t, s.shield);
            for (layer, b) in [
                (Layer::Combined, s.b),
                (Layer::Planet, s.planet),
                (Layer::Satellite, s.satellite),
            ] {
                let a = f.magnetic(s.p, s.t, s.shield, layer);
                for i in 0..3 {
                    close(a[i], b[i], 1e-18, &label);
                    max_b = max_b.max((a[i] - b[i]).abs());
                }
            }
            let w = f.wind(s.t, s.p[0], s.p[1], s.shield);
            assert_eq!((w.storm, w.present), (s.wind.storm, s.wind.present));
            for i in 0..3 {
                close(w.b[i], s.wind.b[i], 1e-18, "wind B");
                close(w.e[i], s.wind.e[i], 1e-12, "wind E");
                max_e = max_e.max((w.e[i] - s.wind.e[i]).abs());
                close(w.u[i], s.wind.u[i], 1e-12, "wind u");
            }
            for (a, b) in [
                (w.density, s.wind.density),
                (w.temperature, s.wind.temperature),
                (w.electron_temperature, s.wind.electron_temperature),
                (w.dynamic_pressure, s.wind.dynamic_pressure),
                (w.thermal_pressure, s.wind.thermal_pressure),
            ] {
                close(a, b, 1e-20, &label)
            }
            close(
                f.boundary_length_scale(s.p, s.t, s.shield),
                s.length_scale,
                1e-8,
                &label,
            );
            if let Some(e) = &s.estimates {
                let a = f.estimates(s.t);
                for (x, y) in [
                    (a.magnetopause_m, e.magnetopause_m),
                    (a.bow_shock_m, e.bow_shock_m),
                    (a.mach_fast_upper, e.mach_fast_upper),
                ] {
                    close(x, y, 1e-8, &label)
                }
                assert_eq!(a.collapsed, e.collapsed);
            }
            if let Some(e) = s.satellite_estimate {
                close(f.satellite_estimate(s.t), e, 1e-8, &label)
            }
            if let Some(e) = s.next_inflow {
                close(
                    solar::next_inflow(&case.config.physics, s.t, f.domain().xmin),
                    e,
                    1e-12,
                    &label,
                )
            }
            if let Some(e) = s.remaining {
                close(
                    solar::remaining(&case.config.physics, s.t, f.domain().xmin),
                    e,
                    1e-12,
                    &label,
                )
            }
            if let Some(c) = f.confinement() {
                if let Some(e) = s.radii {
                    for (a, b) in c.radii_at(s.t).into_iter().zip(e) {
                        close(a, b, 1e-8, &label)
                    }
                }
                if let Some(e) = s.inside {
                    assert_eq!(c.inside(s.p, s.t, s.shield), e, "{label}");
                }
                if let Some(e) = s.exposure_value {
                    close(c.exposure_value(s.p, s.t), e, 1e-8, &label)
                }
                let exposure = c.exposure(s.t);
                if let Some(e) = s.exposure_length {
                    close(exposure.length_m, e, 1e-8, &label)
                }
                if let Some(e) = s.exposure_width {
                    close(exposure.projected_width_m, e, 1e-8, &label)
                }
                if let Some(e) = s.normal {
                    for (a, b) in sim_core::confined::boundary_normal(s.p).into_iter().zip(e) {
                        close(a, b, 1e-12, &label)
                    }
                }
            }
            n += 1;
        }
        if let Some(expected) = &case.summary {
            let c = &case.config.physics;
            compare_summary(
                &sim_core::scaling::summary(c, c.measurement_halfheight_r * c.radius_m),
                expected,
            );
            let curve = sim_core::scaling::requirement_curve(
                c,
                c.measurement_halfheight_r * c.radius_m,
                1e7,
                1e10,
                8,
            )
            .unwrap();
            let expected = case.curve.as_ref().unwrap();
            assert_eq!(curve.len(), expected.len());
            for (a, b) in curve.iter().zip(expected) {
                close(a[0], b[0], 1e-8, "curve distance");
                close(a[1], b[1], 1e-8, "curve moment");
            }
        }
    }
    if let Some(expected) = expected_count {
        assert_eq!(n, expected)
    }
    println!(
        "FIELD COMPARISON: {n} queries, max absolute B error {max_b:e} T, E error {max_e:e} V/m"
    );
}
fn compare_summary(a: &sim_core::scaling::Summary, b: &sim_core::scaling::Summary) {
    macro_rules! same {($x:expr,$y:expr,$($field:ident),+)=>{$(close($x.$field,$y.$field,1e-20,stringify!($field));)+}}
    same!(
        a,
        b,
        balance_field_t,
        boundary_field_t,
        distance_m,
        bubble_m,
        required_radius_m,
        required_moment,
        earth_moment_ratio,
        planet_standoff_m,
        bow_shock_m
    );
    same!(
        a.wind,
        b.wind,
        density_m3,
        speed_m_s,
        ion_temperature_k,
        electron_temperature_k,
        imf_t,
        dynamic_pressure_pa,
        thermal_pressure_pa,
        magnetic_pressure_pa,
        total_pressure_pa,
        sound_speed_m_s,
        thermal_speed_m_s
    );
    same!(a.shadow, b.shadow, length_m, half_width_at_planet_m, slope);
    same!(
        a.regime,
        b.regime,
        ion_inertial_m,
        boundary_gyroradius_m,
        upstream_gyroradius_m
    );
    assert_eq!(a.inside_planet_magnetosphere, b.inside_planet_magnetosphere);
    assert_eq!(a.regime.id, b.regime.id);
}
#[test]
fn malformed_tables_fail_initialization() {
    assert!(sim_io::decode_projector("{}").is_err());
    let text = include_str!("../../../../assets/research/shield-curved-projector.json");
    let incomplete = text.replacen("18.89398251323937", "1e999", 1);
    assert!(sim_io::decode_projector(&incomplete).is_err());
    for matrix in [vec![vec![0.0; 128]; 33], vec![vec![0.0; 127]; 34]] {
        assert!(sim_core::projector::Projector::new(
            vec![[0.0; 2]; 17],
            vec![[0.0; 2]; 128],
            vec![[0.0; 2]; 128],
            matrix,
            vec![[0.0; 2]; 17],
            vec![[0.0; 2]; 17]
        )
        .is_err());
    }
}
