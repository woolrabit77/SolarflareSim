#[test]
fn counting_ci_preserves_zero_on_uncertainty_and_unclipped_bounds() {
    let interval = sim_core::summary::counting_interval(100.0, 100, 0);
    assert_eq!(interval.low_pct, 98.04);
    assert_eq!(interval.high_pct, 101.96);
    assert!(sim_core::summary::counting_interval(50.0, 0, 0)
        .low_pct
        .is_nan());
    assert_eq!(sim_core::summary::t95(1), 12.706);
    assert_eq!(sim_core::summary::t95(31), 2.042);
}
use serde_json::Value;
use sim_core::summary::*;
fn corpus() -> sim_io::SummaryOracle {
    sim_io::decode_summary_oracle(include_str!("../../../fixtures/godot-summary-v2.json")).unwrap()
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
        println!("summary float difference {path}: {delta:e}, ref {b:e}");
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
#[test]
fn omni_quality_selection_units_and_steady_application_match_godot() {
    use sim_core::omni::*;
    let oracle = corpus().omni;
    let data =
        sim_io::decode_omni_dataset(include_str!("../../../../assets/research/omni-event.json"))
            .unwrap();
    assert_eq!(data.rows().len(), 114);
    compare(&exact(&data.rows()), &exact(&oracle.rows), "omni rows");
    assert_eq!(data.peak().unwrap().utc_s, 1426591800.0);
    compare(
        &exact(data.peak().unwrap()),
        &exact(&oracle.peak),
        "omni peak",
    );
    compare(
        &exact(&data.representatives().unwrap()),
        &exact(&oracle.representatives),
        "omni representative rows",
    );
    for case in oracle.selections {
        match case.output {
            sim_io::OmniSelectionResult::Selected { rows } => compare(
                &exact(&data.select_times(&case.times).unwrap()),
                &exact(&rows),
                "omni selected",
            ),
            sim_io::OmniSelectionResult::Failed { error } => {
                assert_eq!(data.select_times(&case.times).unwrap_err().reason, error)
            }
        }
    }
    for (i, row) in data.rows().iter().enumerate() {
        compare(
            &exact(&apply_row(&oracle.config, row).unwrap()),
            &exact(&oracle.applies[i]),
            &format!("omni applied {i}"),
        );
        compare(&exact(&shue_1998_rp(row)), &exact(&oracle.shue[i]), "shue");
    }
    for case in oracle.errors {
        assert_eq!(
            apply_row(&case.config, &case.row).unwrap_err().reason,
            case.output.error
        );
    }
    for case in oracle.synthetic_apply {
        compare(
            &exact(&apply_row(&oracle.config, &case.row).unwrap()),
            &exact(&case.output),
            "zero magnetic vector",
        );
    }
    for case in oracle.tables {
        let data = OmniData::new(case.input).unwrap();
        compare(&exact(&data.rows()), &exact(&case.rows), &case.name);
        compare(
            &exact(&data.representatives().unwrap()),
            &exact(&case.representatives),
            &case.name,
        );
        match case.peak {
            sim_io::OmniPeak::Row(row) => {
                compare(&exact(data.peak().unwrap()), &exact(&row), "synthetic peak")
            }
            sim_io::OmniPeak::Empty(_) => assert!(data.peak().is_none()),
        }
    }
}
fn exact<T: serde::Serialize>(v: &T) -> Value {
    sim_io::encode_cell_value(v).unwrap()
}
#[test]
fn fixed_godot_summary_and_minimum_decisions_match() {
    let o = corpus();
    for c in o.critical {
        compare(&exact(&t95(c.df)), &exact(&c.output), "t95");
    }
    for c in o.counting {
        compare(
            &exact(&counting_interval(c.eta, c.off, c.on)),
            &exact(&c.output),
            "counting",
        );
    }
    for c in o.cases {
        let actual = aggregate(&c.rows, c.metric).unwrap();
        assert_eq!(actual.len(), c.summary.len(), "{} groups", c.name);
        for expected in &c.summary {
            let found = actual
                .iter()
                .find(|a| a.condition == expected.condition && a.moment == expected.moment)
                .unwrap();
            compare(&exact(found), &exact(expected), &c.name);
        }
        let mins = minimum_moments(&actual, c.target).unwrap();
        assert_eq!(mins.len(), c.minimum.len());
        for expected in &c.minimum {
            let found = mins
                .iter()
                .find(|a| a.condition == expected.condition)
                .unwrap();
            compare(
                &exact(found),
                &exact(expected),
                &format!("{} minimum", c.name),
            );
        }
    }
}
#[test]
fn seed_identity_plan_consistency_and_invalid_conditions_are_rejected() {
    let rows = corpus()
        .cases
        .into_iter()
        .find(|c| c.name == "student_three")
        .unwrap()
        .rows;
    let mut bad = rows.clone();
    bad[1].seed = bad[0].seed;
    assert!(aggregate(&bad, Metric::Particle).is_err());
    let mut excess = rows[..2].to_vec();
    for row in &mut excess {
        row.expected_seeds = 1;
    }
    assert!(aggregate(&excess, Metric::Particle).is_err());
    let mut bad = rows.clone();
    bad[0].seed_index = Some(0);
    bad[1].seed_index = Some(0);
    assert!(aggregate(&bad, Metric::Particle).is_err());
    let mut bad = rows.clone();
    bad[1].expected_seeds = 4;
    assert!(aggregate(&bad, Metric::Particle).is_err());
    let mut bad = rows.clone();
    bad[0].cell_index = Some(1);
    bad[1].cell_index = Some(1);
    assert!(aggregate(&bad, Metric::Particle).is_err());
    for parameter in 0..6 {
        let mut bad = rows.clone();
        match parameter {
            0 => bad[0].condition.distance_m = f64::NAN,
            1 => bad[0].condition.planet_radius_m = 0.0,
            2 => bad[0].condition.omni_utc_s = 1426591800.5,
            3 => bad[0].moment = -1.0,
            4 => bad[0].expected_seeds = 0,
            _ => bad[0].off_crossings = u64::MAX,
        }
        assert!(aggregate(&bad, Metric::Particle).is_err());
    }
    for mode in 0..2 {
        let mut bad = rows.clone();
        bad[0].off_crossings = u64::MAX;
        if mode == 0 {
            bad[0].numerically_reliable = Some(false);
        } else {
            bad[0].error = Some("failed".into());
        }
        assert!(aggregate(&bad, Metric::Particle).is_err());
    }
    let a = aggregate(&rows, Metric::Particle).unwrap();
    assert!(minimum_moments(&a, f64::NAN).is_err());
    let mut dup = a.clone();
    dup.push(dup[0].clone());
    assert!(minimum_moments(&dup, 50.0).is_err());
    let mut mixed = a.clone();
    let mut b = a[0].clone();
    b.metric_key = Metric::Energy;
    b.moment *= 10.0;
    mixed.push(b);
    assert!(minimum_moments(&mixed, 50.0).is_err());
}
#[test]
fn close_distinct_radii_are_not_pooled_by_decimal_display_rounding() {
    let mut rows = corpus().cases.remove(0).rows;
    let mut b = rows[0].clone();
    b.seed += 1;
    b.condition.planet_radius_m += 1e-7;
    rows.push(b);
    assert_eq!(aggregate(&rows, Metric::Particle).unwrap().len(), 2);
}
#[test]
fn integral_float_columns_are_accepted_but_boolean_or_fractional_counts_are_not() {
    let row = corpus().cases.remove(0).rows.remove(0);
    let mut json = serde_json::to_value(row).unwrap();
    for key in ["seed", "expected_seeds", "off_crossings", "on_crossings"] {
        let n = json[key].as_u64().unwrap() as f64;
        json[key] = serde_json::json!(n);
    }
    json["cell_index"] = serde_json::json!(1.0);
    json["seed_index"] = serde_json::json!(0.0);
    assert!(serde_json::from_value::<SummaryInput>(json.clone()).is_ok());
    json["expected_seeds"] = serde_json::json!(true);
    assert!(serde_json::from_value::<SummaryInput>(json.clone()).is_err());
    json["expected_seeds"] = serde_json::json!(1.5);
    assert!(serde_json::from_value::<SummaryInput>(json).is_err());
    let mut large = serde_json::to_value(corpus().cases.remove(0).rows.remove(0)).unwrap();
    large["seed"] = serde_json::json!(9007199254740993u64);
    assert_eq!(
        serde_json::from_value::<SummaryInput>(large.clone())
            .unwrap()
            .seed,
        9007199254740993
    );
    large["seed"] = serde_json::json!(9007199254740993.0);
    assert!(serde_json::from_value::<SummaryInput>(large).is_err());
}
#[test]
fn omni_rejects_ambiguous_or_nonfinite_inputs_and_fractional_utc() {
    use sim_core::omni::*;
    let source = corpus().omni;
    let r = source.rows[0].clone();
    assert!(OmniData::new(vec![r.clone(), r.clone()]).is_err());
    let data = OmniData::new(vec![r.clone()]).unwrap();
    assert!(data.select_times(&[r.utc_s + 0.5]).is_err());
    assert!(data.select_times(&[f64::NAN]).is_err());
    let mut bad = r.clone();
    bad.utc_s = f64::INFINITY;
    assert!(OmniData::new(vec![bad]).is_err());
    for value in [f64::NAN, f64::NEG_INFINITY, f64::INFINITY] {
        let mut bad = r.clone();
        bad.n_m3 = value;
        assert!(OmniData::new(vec![bad]).is_err());
        let mut bad = r.clone();
        bad.speed_m_s = value;
        assert!(OmniData::new(vec![bad]).is_err());
    }
    let mut bad = r.clone();
    bad.b_t[0] = f64::NAN;
    assert!(OmniData::new(vec![bad]).is_err());
    let mut bad = r.clone();
    bad.b_t = vec![1.0, 2.0];
    assert!(OmniData::new(vec![bad.clone()]).unwrap().rows().is_empty());
    assert!(apply_row(&source.config, &bad).is_err());
    for time in [-0.5, 0.5, 9007199254740992.0] {
        let mut bad = r.clone();
        bad.utc_s = time;
        bad.n_m3 = 0.0;
        assert!(OmniData::new(vec![bad.clone()]).is_err());
        bad.n_m3 = 1.0;
        bad.b_t = vec![0.0, 0.0];
        assert!(OmniData::new(vec![bad]).is_err());
    }
    assert!(sim_io::decode_omni_dataset(
        "{\"schema\":\"wrong\",\"kind\":\"observations\",\"rows\":[]}"
    )
    .is_err());
}
#[test]
fn entry_quality_sample_and_physical_gates_match_godot() {
    for case in sim_io::decode_entry_assessment_oracle(include_str!(
        "../../../fixtures/godot-entry-assessment-v1.json"
    ))
    .unwrap()
    {
        compare(
            &exact(&sim_core::entry_assessment::assess_entry(
                &case.north,
                &case.south,
            )),
            &exact(&case.output),
            &case.name,
        );
    }
}
#[test]
fn invalid_entry_weights_and_ratios_never_obtain_a_physical_pass() {
    use sim_core::{entry_assessment::assess_entry, RegionName};
    let cases = sim_io::decode_entry_assessment_oracle(include_str!(
        "../../../fixtures/godot-entry-assessment-v1.json"
    ))
    .unwrap();
    let case = cases.into_iter().find(|c| c.name == "sample50").unwrap();
    assert_eq!(assess_entry(&case.north, &case.south).status, "기준 통과");
    for value in [f64::INFINITY, f64::NEG_INFINITY, f64::NAN, -1.0] {
        let mut bad = case.north.clone();
        bad.shell_weight = value;
        assert_eq!(assess_entry(&bad, &case.south).status, "결과 오류");
        let mut bad = case.north.clone();
        bad.regions.get_mut(&RegionName::LowDay).unwrap().weight = value;
        assert_eq!(assess_entry(&bad, &case.south).status, "결과 오류");
    }
    let mut bad = case.north.clone();
    bad.ratio = -1.0;
    assert_eq!(assess_entry(&bad, &case.south).status, "결과 오류");
}
#[test]
fn stage7_typed_completed_cells_feed_the_same_summary_without_losing_metadata() {
    use sim_core::*;
    let case = corpus()
        .cases
        .into_iter()
        .find(|c| c.name == "stage7_measurements")
        .unwrap();
    let cells =
        sim_io::decode_cell_oracle(include_str!("../../../fixtures/godot-cell-v3.json")).unwrap();
    let mut completed = vec![];
    for (i, &source) in [2usize, 3, 4, 10].iter().enumerate() {
        let sim_io::CellOracleOutcome::Measured(measurements) = cells.cells[source].output.clone()
        else {
            panic!()
        };
        let input = &case.rows[i];
        let c = &input.condition;
        let meta = CellMeta {
            cell_index: i as u64,
            geometry: c.geometry.clone(),
            distance_m: c.distance_m,
            level: c.level.clone(),
            moment: input.moment,
            seed: input.seed,
            seed_index: 0,
            expected_seeds: input.expected_seeds,
            planet: c.planet.clone(),
            planet_radius_m: c.planet_radius_m,
            distance_au: c.distance_au,
            field_model: c.field_model.clone(),
            measurement_kind: c.measurement_kind.clone(),
            reconnection_entry: c.reconnection_entry.clone(),
            shadow_pressure_enabled: c.shadow_pressure_enabled,
            omni_utc_s: c.omni_utc_s,
            shue_rp: f64::NAN,
            planet_field_enabled: c.planet_field_enabled,
            preview: input.preview,
            sample_label: input.sample_label.clone(),
            comparison: Some(c.comparison),
        };
        completed.push(CellResult::Completed(Box::new(CompletedCell {
            meta,
            measurements: *measurements,
        })));
    }
    let actual = aggregate_cells(&completed, case.metric).unwrap();
    for expected in case.summary {
        let a = actual
            .iter()
            .find(|a| a.condition == expected.condition && a.moment == expected.moment)
            .unwrap();
        compare(&exact(a), &exact(&expected), "typed stage7 bridge");
    }
}
