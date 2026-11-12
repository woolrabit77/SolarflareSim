extends SceneTree
## Shield-lab UI smoke test: live and fast recording, satellite switch and export through the real scene.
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
	lab.record_duration.value = 6; lab.record_interval.value = 1.0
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
