extends SceneTree
## One independent process per lane; each shard uses the normal checkpoint API.
const IO = preload("res://scripts/controller/data_io.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const Checkpoint = preload("res://scripts/shield/checkpoint_store.gd")
const ROOT := "res://docs/validation/shield-experiments/"
const CHECKPOINTS := "res://exports/reference-checkpoints"

func _initialize() -> void: run.call_deferred()

func newest_checkpoint(base: String) -> String:
	var directory := base.get_base_dir()
	var prefix := base.get_file() + "-"
	var matches: Array = []
	for name in DirAccess.get_files_at(directory):
		if name.begins_with(prefix) and name.ends_with(".json"): matches.append(name)
	matches.sort()
	return directory.path_join(matches.back()) if not matches.is_empty() else ""

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not ClassDB.class_exists("SolarWindKernel"): printerr("Native CPU kernel is unavailable; refusing an uncalibrated fallback."); quit(1); return
	if args.size() == 1 and args[0] == "check": print("Native CPU kernel available."); quit(0); return
	if args.size() != 1 or not args[0].is_valid_int(): printerr("Expected one lane index."); quit(1); return
	var lane_index := int(args[0])
	var schedule := IO.read_json(ROOT + "reference-schedule.json")
	var launch := IO.read_json(ROOT + "reference-launch.json")
	if schedule.has("error") or launch.has("error") or schedule.get("chosen_stage", -1) < 0: printerr("Missing validated schedule or launch deadline."); quit(1); return
	if launch.has("schedule_sha256") and launch.schedule_sha256 != FileAccess.get_sha256(ROOT + "reference-schedule.json"): printerr("Schedule fingerprint changed after launch."); quit(1); return
	var choice := {}
	for option in schedule.options:
		if int(option.stage) == int(schedule.chosen_stage): choice = option; break
	if choice.is_empty() or lane_index < 0 or lane_index >= choice.assignment.lanes.size(): printerr("Invalid lane."); quit(1); return
	var deadline: float = launch.deadline_unix_s
	var directory := ProjectSettings.globalize_path(CHECKPOINTS)
	var output := ProjectSettings.globalize_path(ROOT.path_join("reference-parts"))
	if DirAccess.make_dir_recursive_absolute(directory) != OK or DirAccess.make_dir_recursive_absolute(output) != OK: printerr("Cannot create output directories."); quit(1); return
	var fingerprints := Checkpoint.fingerprints()
	var lane: Dictionary = choice.assignment.lanes[lane_index]
	print("LANE ", lane_index, ": ", lane.tasks.size(), " complete-condition groups; ", lane.cells, " cells")
	for task in lane.tasks:
		if Time.get_unix_time_from_system() >= deadline: print("DEADLINE before ", task.id, "; remaining work is resumable."); quit(2); return
		var marker := output.path_join("done-" + task.id + ".json")
		if FileAccess.file_exists(marker):
			var old := IO.read_json(marker)
			if old.has("error") or old.get("source_sha256", {}) != fingerprints or not FileAccess.file_exists(old.get("result_json", "")) or FileAccess.get_sha256(old.result_json) != old.get("result_sha256", ""):
				printerr("Completed-part integrity failure: ", marker); quit(1); return
			print("SKIP verified completed group ", task.id); continue
		var base := directory.path_join("shield-checkpoint-" + task.id)
		var spec: Dictionary = task.spec.duplicate(true); spec["checkpoint_base"] = base
		var runner := Experiment.new(); root.add_child(runner); runner.workers = 1
		var saved := newest_checkpoint(base)
		var error: String = runner.resume(saved) if not saved.is_empty() else runner.start(spec)
		if not error.is_empty(): printerr("Cannot start/resume ", task.id, ": ", error); runner.queue_free(); quit(1); return
		print("START ", task.id, ": ", runner.results.size(), "/", runner.total, "; checkpoint ", runner.checkpoint_path)
		while runner.active:
			if Time.get_unix_time_from_system() >= deadline and not runner.flag.cancelled:
				print("DEADLINE: cancelling current cell, retaining completed checkpoints: ", task.id)
				runner.cancel()
			await process_frame
			OS.delay_msec(5)
		if runner.flag.cancelled or runner.results.size() != runner.total:
			printerr("INTERRUPTED ", task.id, ": ", runner.results.size(), "/", runner.total, "; checkpoint ", runner.checkpoint_path, "; ", runner.last_error)
			runner.queue_free(); quit(2); return
		var attempt := 0
		var export_base := output.path_join(task.id + "-attempt-%03d" % attempt)
		while FileAccess.file_exists(export_base + ".json") or FileAccess.file_exists(export_base + "-cells.csv"):
			attempt += 1; export_base = output.path_join(task.id + "-attempt-%03d" % attempt)
		runner.spec["export_base"] = export_base
		var exported: Dictionary = runner.export_results(50.0)
		if exported.has("error"): printerr("Export failed for ", task.id, ": ", exported.error); runner.queue_free(); quit(1); return
		var result_json := export_base + ".json"
		var completion := {"task_id": task.id, "dataset": task.dataset, "lane": lane_index, "result_json": result_json,
			"result_sha256": FileAccess.get_sha256(result_json), "source_sha256": fingerprints, "completed": runner.results.size(), "total": runner.total,
			"elapsed_s": runner.elapsed_s(), "checkpoint": runner.checkpoint_path, "recorded_at": Time.get_datetime_string_from_system()}
		var write_error := IO.write_json(marker + ".tmp", completion)
		if not write_error.is_empty() or DirAccess.rename_absolute(marker + ".tmp", marker) != OK: printerr("Cannot finalize ", marker); runner.queue_free(); quit(1); return
		print("DONE ", task.id, ": ", runner.total, " cells, ", runner.elapsed_s(), " s, errors: ", runner.last_error)
		runner.queue_free(); await process_frame
	print("LANE COMPLETE ", lane_index)
	quit(0)
