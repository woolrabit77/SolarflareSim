extends SceneTree
## Read completed cells from unfinished shards without resuming or changing them.
const IO = preload("res://scripts/controller/data_io.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const Checkpoint = preload("res://scripts/shield/checkpoint_store.gd")
const ROOT := "res://docs/validation/shield-experiments/"
const CHECKPOINTS := "res://exports/reference-checkpoints"

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or args.size() > 2:
		printerr("Usage: -- output.json [--all]"); quit(1); return
	var output: String = args[0]
	if FileAccess.file_exists(output): printerr("Checkpoint extraction will not overwrite an existing file."); quit(1); return
	var include_finished := args.size() == 2 and args[1] == "--all"
	var schedule := IO.read_json(ROOT + "reference-schedule.json")
	if schedule.has("error"): printerr(schedule.error); quit(1); return
	var selected := {}
	for entry in schedule.options:
		if int(entry.stage) == int(schedule.chosen_stage): selected = entry; break
	if selected.is_empty(): printerr("No selected stage."); quit(1); return
	var hashes := Checkpoint.fingerprints()
	var engine := Experiment.new(); root.add_child(engine)
	var extracted := {}; var count := 0
	var directory := ProjectSettings.globalize_path(CHECKPOINTS)
	for lane in selected.assignment.lanes:
		for task in lane.tasks:
			var marker := ROOT.path_join("reference-parts/done-" + str(task.id) + ".json")
			if not include_finished and FileAccess.file_exists(marker): continue
			var prefix := "shield-checkpoint-" + str(task.id) + "-"
			var names: Array = []
			for name in DirAccess.get_files_at(directory):
				if name.begins_with(prefix) and name.ends_with(".json"): names.append(name)
			if names.is_empty(): continue
			names.sort()
			var path := directory.path_join(names.back())
			var saved := Checkpoint.read(path, hashes)
			if saved.has("error"): printerr("Invalid checkpoint ", path, ": ", saved.error); quit(1); return
			if saved.total != int(task.cells): printerr("Checkpoint cell count differs from the schedule: ", task.id); quit(1); return
			for key in ["geometries", "distances_m", "levels", "moments", "seeds", "tracers", "target_crossings", "both_models", "event_times"]:
				if saved.spec.get(key) != task.spec.get(key): printerr("Checkpoint condition mismatch: ", task.id, " / ", key); quit(1); return
			var cells: Array = engine.build_cells(saved.spec)
			var seen := {}
			for row in saved.results:
				var index := int(row.get("cell_index", -1))
				if index < 0 or index >= cells.size() or seen.has(index) or int(row.seed) != int(cells[index].meta.seed) or Experiment.group_id(row) != Experiment.group_id(cells[index].meta):
					printerr("Checkpoint contains a repeated or mismatched cell: ", task.id); quit(1); return
				seen[index] = true
			var metric: String = saved.spec.get("metric_key", "eta_particle_pct")
			var payload := {"spec": saved.spec, "cells": saved.results,
				"summary": Experiment.aggregate(saved.results, metric), "disk_summary": Experiment.aggregate(saved.results, "eta_disk_particle_pct"),
				"surface_summary": Experiment.aggregate(saved.results, "eta_surface_energy_pct"), "minimum_moments": []}
			extracted[str(task.id)] = {"dataset": task.dataset, "checkpoint": path, "checkpoint_sha256": FileAccess.get_sha256(path),
				"status": saved.status, "total": saved.total, "completed": saved.results.size(), "elapsed_s": saved.elapsed_s, "payload": payload}
			count += saved.results.size()
	var data := {"schema": "shield-reference-partial-checkpoints/1", "captured_at": Time.get_datetime_string_from_system(),
		"source_sha256": hashes, "schedule_sha256": FileAccess.get_sha256(ROOT + "reference-schedule.json"), "cells": count, "tasks": extracted}
	var error := IO.write_json(output, data)
	if not error.is_empty(): printerr(error); quit(1); return
	print("EXTRACTED ", count, " completed cells from ", extracted.size(), " checkpoints: ", output)
	engine.queue_free(); await process_frame
	quit(0)
