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
	lab.select_preset(1)
	check(lab.config.sat_distance_m == 42164000.0 and lab.config.placement == "Fixed axis", "GEO is fixed at the noon distance")
	lab.select_preset(2)
	check(lab.config.sat_distance_m == 1.5e9, "L1 preset selects 1.5e9 m")
	lab.select_preset(0)
	check(lab.config.sat_distance_m == 12.0 * lab.config.radius_m, "nearby preset returns to 12 Rp")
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
	for suffix in ["-cells.csv", "-summary.csv", "-minimum.csv", ".json"]:
		files_ok = files_ok and FileAccess.file_exists(experiment.get("base", "") + suffix)
	check(files_ok, "experiment writes three CSV files and one JSON")
	lab.settings_path.text = "res://.scratch/shield-lab/ui-settings.json"
	lab.save_settings()
	lab.set_parameter("sat_moment_am2", 1e19, true)
	lab.load_settings()
	check(lab.config.sat_moment_am2 == 1e18, "saved settings reload the chosen satellite moment")
	lab.set_parameter("reconnection_entry", "literature")
	check(lab.config.reconnection_entry == "literature" and lab.config.field_model == "confined" and lab.config.planet_field_enabled, "reconnection selection enables the compatible field and planet")
	lab.set_parameter("field_model", "vacuum")
	check(lab.config.reconnection_entry == "off" and lab.config.field_model == "vacuum", "switching to vacuum disables the reconnection proxy")
	root.size = Vector2i(1100, 700); root.content_scale_size = Vector2i(1100, 700)
	await process_frame; await process_frame
	check(lab.right_panel.get_global_rect().end.x <= 1101 and lab.view.size.x >= 290, "minimum window retains the viewport and right panel")
	IO.write_json("res://docs/validation/shield-experiments/ui-reconnection.json", {"passed": passed, "failed": failed, "checks": checks, "tiny_experiment": lab.experiment.results})
	lab.queue_free(); await process_frame
	print("VERIFICATION: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)
