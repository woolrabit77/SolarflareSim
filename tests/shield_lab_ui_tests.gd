extends SceneTree
const IO = preload("res://scripts/controller/data_io.gd")
var passed: int = 0
var failed: int = 0
var checks: Array = []
func _initialize() -> void: run.call_deferred()
func check(ok: bool, title: String) -> void:
	checks.append({"name": title, "passed": ok})
	if ok: passed += 1
	else: failed += 1; printerr("FAIL: " + title)
func run() -> void:
	var lab: Control = load("res://scenes/shield_lab.tscn").instantiate()
	root.add_child(lab)
	await process_frame
	check(not lab.config.planet_field_enabled and lab.config.sat_distance_m == 12.0 * lab.config.radius_m, "opens at 12 Rp in satellite-only conditions")
	lab.select_preset(0)
	check(lab.config.planet_field_enabled and lab.config.field_model == "confined" and lab.config.reconnection_entry == "literature" and lab.config.shadow_pressure_enabled and lab.config.measurement_kind == "planet_exposure" and lab.level_checks.Storm2015.button_pressed, "experiment 1 preset selects the storm, Earth field, reconnection and pressure feedback")
	check(lab.experiment1_panel.visible and not lab.experiment2_panel.visible, "experiment 1 shows its Earth boundary and entry panel")
	check(lab.distance_list.text == "15, 30, 100" and int(lab.experiment_inputs.moment_count.value) == 6 and not lab.both_models.button_pressed, "experiment 1 sets its distance and moment axes")
	lab.select_preset(1)
	check(not lab.config.planet_field_enabled and lab.config.measurement_kind == "planet_disk" and lab.both_models.button_pressed and lab.distance_list.text == "12, 30, 100", "experiment 2 preset selects an unmagnetized planet, disk metric and both models")
	check(lab.experiment2_panel.visible and not lab.experiment1_panel.visible, "experiment 2 shows its surface latitude panel")
	lab.select_preset(3)
	check(lab.config.sat_distance_m == 42164000.0 and lab.config.placement == "Fixed axis", "GEO is fixed at the noon distance")
	lab.select_preset(4)
	check(lab.config.sat_distance_m == 1.5e9, "L1 preset selects 1.5e9 m")
	lab.select_preset(2)
	check(lab.config.sat_distance_m == 12.0 * lab.config.radius_m, "nearby preset returns to 12 Rp")
	check(lab.live_detail.text.contains("가상 자기권계면 · 행성장 ON 가정") and lab.live_detail.text.contains("가상 충격파 코"), "live view labels hypothetical planetary boundaries when the intrinsic field is off")
	lab._update_entry_events([{"boundary_theta_deg": 25.0, "boundary_bn_ratio": 0.125, "latitude_deg": 65.0, "day": true}], [])
	var first_event: TreeItem = lab.entry_events_tree.get_root().get_first_child()
	check(first_event != null and first_event.get_text(0) == "OFF" and absf(first_event.get_text(1).to_float() - 25.0) < 1e-9 and absf(first_event.get_text(2).to_float() - 0.125) < 1e-9, "live entry table shows each particle's first boundary angle and normal-field ratio")
	var before: float = lab.theory.bubble_m
	lab.set_parameter("sat_moment_am2", 1e18, true)
	check(lab.theory.bubble_m > before, "moment edit changes the theory card")
	var start: float = lab.runner.frame.time_s
	lab.toggle_play()
	for i in range(30): await process_frame
	lab.runner.set_playing(false)
	check(lab.runner.frame.time_s > start, "30 playback frames advance the published simulation time")
	var particles: Array = lab.runner.frame.on.duplicate(true)
	lab.set_parameter("sat_angle_deg", 75.0, true)
	check(lab.runner.frame.on == particles, "live satellite edit retains all particle IDs and positions")
	var time_before: float = lab.runner.frame.time_s
	lab.view.set_layer("particles", false); lab.view.rotate_camera(0.1)
	check(lab.runner.frame.time_s == time_before, "visual layers and camera leave physics untouched")
	lab.view.set_layer("particles", true)
	var spec := {"base": lab.config.duplicate(true), "geometries": ["Dipole"], "distances_m": [2.0 * lab.config.radius_m], "levels": ["Quiet"], "moments": [1e12, 1e13], "seeds": 1, "gate_halfheight_r": 2.0, "target_crossings": 2, "tracers": 16, "target_pct": 50.0}
	var single := spec.duplicate(true); single.moments = [1e12]
	var estimate: Dictionary = lab.experiment.estimate(single)
	check(estimate.wall_s == estimate.serial_s, "one cell is not incorrectly divided across idle workers")
	check(lab.start_experiment(spec).is_empty(), "two-cell tiny experiment starts")
	var deadline := Time.get_ticks_msec() + 30000
	while lab.experiment.active and Time.get_ticks_msec() < deadline:
		await process_frame
	check(not lab.experiment.active and lab.experiment.results.size() == 2, "two real experiment cells publish result rows")
	for row in lab.experiment.results: check(not row.has("error"), "cell has no execution error")
	var live: Dictionary = lab.runner.export_run()
	check(not live.has("error") and FileAccess.file_exists(live.get("csv", "")) and FileAccess.file_exists(live.get("json", "")), "live CSV and JSON are written")
	var exported := IO.read_json(live.get("json", ""))
	check(exported.get("final_state", {}).get("on", {}).has("overflow_retired"), "live saved state includes numerical retirement counts")
	var experiment: Dictionary = lab.experiment.export_results(50.0)
	var files_ok := not experiment.has("error")
	for suffix in ["-cells.csv", "-summary.csv", "-minimum.csv", "-disk-summary.csv", "-surface-summary.csv", ".json"]:
		files_ok = files_ok and FileAccess.file_exists(experiment.get("base", "") + suffix)
	check(files_ok, "experiment writes both metric summaries, selected minimum and JSON")
	var comparison_fixture := IO.read_json(experiment.get("base", "") + ".json")
	comparison_fixture.shield_experiment.disk_summary = [{"geometry": "Dipole", "planet": "Earth", "planet_radius_m": lab.config.radius_m, "distance_m": 2 * lab.config.radius_m, "level": "Quiet", "moment": 1e12, "field_model": "vacuum", "measurement_kind": "planet_disk", "mean_pct": 50.0, "display_ci_low_pct": 40.0, "display_ci_high_pct": 60.0, "preview": true, "seeds": 1, "expected_seeds": 1, "excluded_numerical_cells": 0, "error_cells": 0}, {"geometry": "Dipole", "planet": "Earth", "planet_radius_m": lab.config.radius_m, "distance_m": 2 * lab.config.radius_m, "level": "Quiet", "moment": 1e13, "field_model": "vacuum", "measurement_kind": "planet_disk", "mean_pct": 70.0, "preview": false, "seeds": 1, "expected_seeds": 5, "excluded_numerical_cells": 4, "error_cells": 0}]
	comparison_fixture.shield_experiment.surface_summary = []
	var comparison_path := "res://.scratch/shield-experiments/comparison-test.json"
	IO.write_json(comparison_path, comparison_fixture)
	lab.load_comparisons([comparison_path])
	check(not lab.comparison_curves.is_empty() and lab.comparison_curves[0].name.contains("미리보기"), "saved experiment JSON overlays its labeled preview curve")
	check(lab.comparison_omitted == 1 and lab.experiment_chart_warning.text.contains("1점") and lab.comparison_curves[0].points.size() == 1, "comparison hides incomplete or numerically excluded points with a warning")
	var checkpoint_path: String = lab.experiment.checkpoint_path
	check(FileAccess.file_exists(checkpoint_path) and lab.resume_experiment(checkpoint_path).is_empty() and lab.experiment.results.size() == 2, "UI resumes a saved checkpoint and restores completed results")
	var bundle_base := ProjectSettings.globalize_path("res://.scratch/shield-experiments/ui-bundle-test")
	lab.experiment.spec["export_base"] = bundle_base
	lab.export_experiment()
	check(FileAccess.file_exists(bundle_base + ".html") and FileAccess.file_exists(bundle_base + "-experiment.png") and FileAccess.file_exists(bundle_base + "-experiment.csv"), "UI exports an offline result bundle with graph images and data")
	var surface_evidence := IO.read_json("res://docs/validation/shield-experiments/planet-zero-field.json")
	var surface_row: Dictionary = surface_evidence.result
	var surface_config: Dictionary = surface_evidence.config
	surface_row.merge({"geometry": "Dipole", "distance_m": surface_config.sat_distance_m, "level": "Quiet", "moment": surface_config.sat_moment_am2, "planet": surface_config.planet, "planet_radius_m": surface_config.radius_m, "preview": true}, true)
	var old_results: Array = lab.experiment.results
	lab.experiment.results = [surface_row]; lab._update_surface_latitudes(surface_row)
	check(not lab.surface_latitude_chart.series.is_empty() and lab.surface_latitude_chart.series[0].name.contains("미리보기") and lab.surface_latitude_detail.text.contains("정량 사용 불가"), "surface graph labels preview values as non-quantitative")
	surface_row["omni_utc_s"] = 1426591800.0
	var other_time := surface_row.duplicate(true); other_time.omni_utc_s = 1426582800.0; other_time.off_surface_latitudes[0].energy_flux_w_m2 += 1.0
	lab.experiment.results = [surface_row, other_time]; lab._update_surface_latitudes(surface_row)
	check(absf(lab.surface_latitude_chart.series[0].points[0].y - surface_row.off_surface_latitudes[0].energy_flux_w_m2) < 1e-12 and lab.surface_latitude_detail.text.contains("11:30 UTC"), "surface latitude averages keep distinct observed timestamps separate")
	lab.experiment.results = old_results
	var switched := single.duplicate(true); switched.metric_key = "eta_surface_energy_pct"
	check(lab.start_experiment(switched).is_empty() and lab.comparison_curves.is_empty() and lab.experiment_chart.series.is_empty(), "starting with a different metric clears mismatched comparison curves and old results")
	lab.experiment.cancel()
	while lab.experiment.active: await process_frame
	lab.settings_path.text = "res://.scratch/shield-lab/ui-settings.json"
	lab.save_settings()
	lab.set_parameter("sat_moment_am2", 1e19, true)
	lab.load_settings()
	check(lab.config.sat_moment_am2 == 1e18, "saved settings reload the chosen satellite moment")
	lab.set_parameter("reconnection_entry", "literature")
	check(lab.config.reconnection_entry == "literature" and lab.config.field_model == "confined" and lab.config.planet_field_enabled, "reconnection selection enables the compatible field and planet")
	lab.set_parameter("field_model", "vacuum")
	check(lab.config.reconnection_entry == "off" and lab.config.field_model == "vacuum", "switching to vacuum disables the reconnection proxy")
	lab.set_parameter("shadow_pressure_enabled", true)
	check(lab.config.shadow_pressure_enabled and lab.config.field_model == "confined" and lab.config.planet_field_enabled and lab.config.measurement_kind == "planet_exposure", "shadow pressure selection enables its compatible measurement and field")
	lab.wind_option.item_selected.emit(4)
	check(absf(lab.config.density_1au_m3 * lab.config.ion_mass_kg * lab.config.speed_m_s * lab.config.speed_m_s * 1e9 - 19.35941) < 0.001 and lab.config.get("omni_utc_s", 0) == 1426591800.0, "2015 storm preset uses the observed peak and preserves its timestamp")
	lab.set_parameter("speed_m_s", lab.config.speed_m_s + 1000.0)
	check(lab.wind_option.selected == 5 and not lab.config.has("omni_utc_s"), "editing a wind input selects custom rather than the observed peak")
	lab.wind_option.item_selected.emit(4)
	check(lab.wind_option.get_popup().get_item_tooltip(3).contains("배"), "extreme preset explains its pressure ratio to the 2015 peak")
	lab.level_checks.Storm2015.set_pressed_no_signal(true)
	lab.storm_series_check.set_pressed_no_signal(true)
	var event_spec: Dictionary = lab.experiment_spec()
	check(not event_spec.has("error") and event_spec.event_times.size() > 1 and event_spec.event_times.has(1426591800.0), "storm time selection defaults to representative observed times plus the peak")
	lab.storm_times.text = "11:31"
	check(lab.experiment_spec().has("error"), "storm time entry rejects times without a quality-observed sample")
	var old_rows: Array = lab.experiment.results
	lab.experiment.results = [{"level": "Storm2015", "omni_utc_s": 1426591800.0, "shue_rp": 7.33, "geometry": "Dipole", "distance_m": 30 * lab.config.radius_m, "moment": 1e20, "off_standoff_m": 7.0 * lab.config.radius_m, "on_standoff_m": 8.0 * lab.config.radius_m, "shadow_converged": true}, {"level": "Storm2015", "omni_utc_s": 1426582800.0, "shue_rp": 8.0, "geometry": "Dipole", "distance_m": 30 * lab.config.radius_m, "moment": 1e20, "shadow_converged": false}]
	lab._update_storm_chart()
	check(lab.storm_chart.series.size() == 3 and lab.storm_chart.references[0].value == 6.6 and lab.storm_detail.text.contains("1칸"), "storm chart shows OFF, ON, Shue and GEO and excludes nonconverged cells")
	lab.experiment.results = old_rows
	lab.storm_series_check.set_pressed_no_signal(false)
	var original_rp: float = lab.config.sat_distance_m / lab.config.radius_m
	lab.select_planet(1)
	check(lab.config.planet == "Mars" and not lab.config.planet_field_enabled and lab.config.radius_m == 3.3895e6 and absf(lab.config.sat_distance_m / lab.config.radius_m - original_rp) < 1e-9, "Mars selection turns off the planetary field and preserves the Rp distance")
	check(lab.regime_detail.text.contains("유도 자기권"), "applicability card warns that induced magnetospheres are omitted")
	lab.select_planet(2)
	check(lab.config.planet == "Venus" and lab.config.distance_au == 0.7233, "Venus selection uses its existing distance")
	lab.select_planet(3); lab.set_parameter("radius_m", 4e6)
	check(lab.config.planet == "Custom" and lab.config.radius_m == 4e6 and absf(lab.config.sat_distance_m / lab.config.radius_m - original_rp) < 1e-9 and lab.inputs.radius_m.editable, "custom radius remains editable and keeps the satellite Rp distance")
	lab.set_parameter("measurement_kind", "planet_disk"); lab.metric_option.select(1)
	check(lab.experiment_spec().metric_key == "eta_surface_energy_pct", "surface energy is selectable as the experiment criterion")
	check(lab.config.measurement_halfheight_r == 1.0 and not lab.inputs.measurement_halfheight_r.editable, "disk half-height is visibly fixed to one planetary radius")
	root.size = Vector2i(1100, 700); root.content_scale_size = Vector2i(1100, 700)
	await process_frame; await process_frame
	check(lab.right_panel.get_global_rect().end.x <= 1101 and lab.view.size.x >= 290, "minimum window retains the viewport and right panel")
	IO.write_json("res://.scratch/shield-experiments/ui-current.json", {"passed": passed, "failed": failed, "checks": checks, "tiny_experiment": lab.experiment.results})
	lab.queue_free(); await process_frame
	print("VERIFICATION: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)
