extends SceneTree
## Shield-lab UI smoke test: live and fast recording, satellite switch and export through the real scene.
const LabConfig = preload("res://scripts/shield/lab_config.gd")
const Config = preload("res://scripts/model/config.gd")
var passed := 0
var failed := 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, title: String) -> void:
	if ok: passed += 1
	else: failed += 1; printerr("FAIL: " + title)
func frames(n: int) -> void:
	for i in range(n): await process_frame
func run() -> void:
	var lab: Control = (load("res://scenes/shield_lab.tscn") as PackedScene).instantiate()
	root.add_child(lab)
	await frames(3)
	check(lab.runner.sim != null and not lab.runner.frame.is_empty(), "lab starts with one simulation and a published frame")
	var auto_config: Dictionary = lab.runner.sim.config
	var box_now := LabConfig.auto_box(auto_config)
	check(absf(auto_config.domain_halfheight_r - box_now.halfheight_r) < 1e-9 and absf(auto_config.domain_upstream_r - box_now.upstream_r) < 1e-9 and lab.inputs.has("box_halfheight_override_r") and lab.inputs.has("box_tracers_override") and not lab.inputs.has("tracers"), "lab runs the automatic injection box and offers override controls")
	check(not lab.view.layers.has("magnetopause") and not lab.view.layers.has("bubble") and lab.view.layers.has("box"), "view has no boundary layers")
	lab.view.focus_all()
	var domain_now := Config.domain(auto_config)
	check(lab.view.size.x <= 0 or ((domain_now.xmax - domain_now.xmin) / auto_config.radius_m * lab.view.pixels_per_r <= lab.view.size.x and 2.0 * domain_now.height / auto_config.radius_m * lab.view.pixels_per_r <= lab.view.size.y), "default framing shows the whole box")
	lab.set_parameter("box_tracers_override", 40)
	lab.set_parameter("box_halfheight_override_r", 20.0)
	lab.reset_simulation()
	check(lab.runner.sim.config.tracers == 40 and lab.runner.sim.config.domain_halfheight_r == 20.0, "changing the box overrides resets the run with the new box")
	lab.reset_box_overrides()
	lab.reset_simulation()
	check(lab.runner.sim.config.tracers == LabConfig.auto_tracers(lab.runner.sim.config), "automatic values come back")
	lab.record_duration.value = 6; lab.record_interval.value = 1.0; lab.record_warmup.value = 0
	lab.runner.speed = 8
	lab.start_recording()
	var guard := 0
	while lab.runner.recorder.row_count() < 3 and guard < 600: await process_frame; guard += 1
	lab._shield_toggled(false)
	check(lab.runner.sim.live_events.size() == 1 and not lab.config.shield_on, "satellite switch works during a live recording")
	while lab.runner.recorder.active() and guard < 3000: await process_frame; guard += 1
	check(lab.runner.recorder.state == "done" and lab.runner.recorder.row_count() == 7 and lab.runner.recorder.events.size() == 1, "live recording finishes by itself with 7 rows and 1 event")
	await frames(40)
	check(lab.charts.size() == 3 and lab.chart_box.get_child_count() == 3, "graph shows the selected channels")
	lab.record_fast.button_pressed = true
	lab.record_duration.value = 20
	lab.start_recording()
	guard = 0
	while lab.runner.recording_busy() and guard < 3000: await process_frame; guard += 1
	check(lab.runner.recorder.state == "done" and lab.runner.recorder.row_count() == 21 and lab.runner.recorder.fast, "fast recording finishes on the worker (rows %d)" % lab.runner.recorder.row_count())
	var result: Dictionary = lab.runner.export_recording()
	check(not result.has("error") and FileAccess.file_exists(result.csv) and FileAccess.file_exists(result.png), "export button path writes files")
	for key in ["csv", "json", "png"]: if result.has(key): DirAccess.remove_absolute(result[key])
	lab.queue_free()
	await frames(2)
	print("VERIFICATION: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)
