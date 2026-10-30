extends SceneTree
## Run the scheduled 2015 time-series groups early, without sharing checkpoint
## filenames with the original lanes. Results remain separately verifiable.
const IO = preload("res://scripts/controller/data_io.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const Checkpoint = preload("res://scripts/shield/checkpoint_store.gd")
const ROOT := "res://docs/validation/shield-experiments/"
const PRIORITY_CHECKPOINTS := "res://exports/reference-priority-checkpoints"
const ORIGINAL_CHECKPOINTS := "res://exports/reference-checkpoints"

func _initialize() -> void: run.call_deferred()

func newest_checkpoint(base: String) -> String:
	var names: Array = []
	for name in DirAccess.get_files_at(base.get_base_dir()):
		if name.begins_with(base.get_file() + "-") and name.ends_with(".json"): names.append(name)
	names.sort()
	return base.get_base_dir().path_join(names.back()) if not names.is_empty() else ""

func original_started(task_id: String) -> bool:
	var prefix := "shield-checkpoint-" + task_id + "-"
	for name in DirAccess.get_files_at(ORIGINAL_CHECKPOINTS):
		if name.begins_with(prefix) and name.ends_with(".json"): return true
	return false

func run() -> void:
	if not ClassDB.class_exists("SolarWindKernel"): printerr("Native CPU kernel unavailable."); quit(1); return
	var helper_path: String = get_script().resource_path
	if not FileAccess.file_exists(helper_path): printerr("Priority worker source unavailable for fingerprinting."); quit(1); return
	var helper_hash := FileAccess.get_sha256(helper_path)
	var args := OS.get_cmdline_user_args()
	if args.size() == 1 and args[0] == "check": print("Priority worker: native CPU kernel available; helper SHA-256 ", helper_hash); quit(0); return
	var schedule := IO.read_json(ROOT + "reference-schedule.json")
	var launch := IO.read_json(ROOT + "reference-launch.json")
	if schedule.has("error") or launch.has("error") or launch.get("schedule_sha256", "") != FileAccess.get_sha256(ROOT + "reference-schedule.json"):
		printerr("Missing schedule, launch, or matching schedule fingerprint."); quit(1); return
	var selected := {}
	for option in schedule.options:
		if int(option.stage) == int(schedule.chosen_stage): selected = option; break
	if selected.is_empty(): printerr("No selected stage."); quit(1); return
	var tasks: Array = []
	for lane in selected.assignment.lanes:
		for task in lane.tasks:
			if task.dataset == "experiment1-storm": tasks.append(task)
	tasks.sort_custom(func(a, b):
		if float(a.spec.moments[0]) != float(b.spec.moments[0]): return float(a.spec.moments[0]) < float(b.spec.moments[0])
		return float(a.spec.event_times[0]) < float(b.spec.event_times[0]))
	if tasks.is_empty(): printerr("No scheduled 2015 time-series groups."); quit(1); return
	var directory := ProjectSettings.globalize_path(PRIORITY_CHECKPOINTS)
	var output := ProjectSettings.globalize_path(ROOT.path_join("reference-parts"))
	if DirAccess.make_dir_recursive_absolute(directory) != OK or DirAccess.make_dir_recursive_absolute(output) != OK: printerr("Cannot create output directories."); quit(1); return
	var hashes := Checkpoint.fingerprints()
	var deadline: float = launch.deadline_unix_s
	print("PRIORITY: ", tasks.size(), " scheduled time-series groups; shared original deadline")
	for task in tasks:
		if Time.get_unix_time_from_system() >= deadline: print("DEADLINE: unstarted groups remain resumable."); quit(2); return
		var marker := output.path_join("priority-done-" + str(task.id) + ".json")
		var original_marker := output.path_join("done-" + str(task.id) + ".json")
		if FileAccess.file_exists(original_marker): print("SKIP original result ", task.id); continue
		if FileAccess.file_exists(marker):
			var old := IO.read_json(marker)
			if old.has("error") or old.get("source_sha256", {}) != hashes or not FileAccess.file_exists(old.get("result_json", "")) or FileAccess.get_sha256(old.result_json) != old.get("result_sha256", ""):
				printerr("Priority result integrity failure: ", marker); quit(1); return
			print("SKIP verified priority result ", task.id); continue
		if original_started(str(task.id)):
			print("SKIP original lane has already started ", task.id); continue
		var base := directory.path_join("shield-checkpoint-priority-" + str(task.id))
		var spec: Dictionary = task.spec.duplicate(true); spec["checkpoint_base"] = base; spec["checkpoint_every"] = 1; spec["reference_priority_script_sha256"] = helper_hash
		var runner := Experiment.new(); root.add_child(runner); runner.workers = 1
		var saved := newest_checkpoint(base)
		if not saved.is_empty():
			var stored := Checkpoint.read(saved, hashes)
			if stored.has("error") or stored.spec.get("reference_priority_script_sha256", "") != helper_hash:
				printerr("Priority checkpoint or worker fingerprint mismatch: ", saved); runner.queue_free(); quit(1); return
		var error: String = runner.resume(saved) if not saved.is_empty() else runner.start(spec)
		if not error.is_empty(): printerr("Cannot start/resume ", task.id, ": ", error); runner.queue_free(); quit(1); return
		print("START ", task.id, ": ", runner.results.size(), "/", runner.total, "; checkpoint ", runner.checkpoint_path)
		while runner.active:
			if Time.get_unix_time_from_system() >= deadline and not runner.flag.cancelled: runner.cancel()
			await process_frame
			OS.delay_msec(5)
		if runner.flag.cancelled or runner.results.size() != runner.total:
			printerr("INTERRUPTED ", task.id, ": ", runner.results.size(), "/", runner.total, "; checkpoint ", runner.checkpoint_path, "; ", runner.last_error)
			runner.queue_free(); quit(2); return
		var attempt := 0
		var export_base := output.path_join("priority-" + str(task.id) + "-attempt-%03d" % attempt)
		while FileAccess.file_exists(export_base + ".json") or FileAccess.file_exists(export_base + "-cells.csv"):
			attempt += 1; export_base = output.path_join("priority-" + str(task.id) + "-attempt-%03d" % attempt)
		runner.spec["export_base"] = export_base
		var exported: Dictionary = runner.export_results(50.0)
		if exported.has("error"): printerr("Priority export failed: ", exported.error); runner.queue_free(); quit(1); return
		var result_json := export_base + ".json"
		var completion := {"task_id": task.id, "dataset": task.dataset, "lane": "priority", "result_json": result_json,
			"result_sha256": FileAccess.get_sha256(result_json), "source_sha256": hashes, "completed": runner.results.size(), "total": runner.total,
			"elapsed_s": runner.elapsed_s(), "checkpoint": runner.checkpoint_path, "priority_script_sha256": helper_hash, "recorded_at": Time.get_datetime_string_from_system()}
		var write_error := IO.write_json(marker + ".tmp", completion)
		if not write_error.is_empty() or DirAccess.rename_absolute(marker + ".tmp", marker) != OK:
			printerr("Cannot finalize priority marker: ", marker); runner.queue_free(); quit(1); return
		print("DONE ", task.id, ": ", runner.total, " cells, ", runner.elapsed_s(), " s, errors: ", runner.last_error)
		runner.queue_free(); await process_frame
	print("PRIORITY COMPLETE")
	quit(0)
