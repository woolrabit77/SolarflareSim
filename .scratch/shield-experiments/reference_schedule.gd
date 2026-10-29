extends SceneTree
## Split only at complete condition groups; all seeds for a point stay together.
const IO = preload("res://scripts/controller/data_io.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const ROOT := "res://docs/validation/shield-experiments/"
const LANES := 4

func _initialize() -> void: run.call_deferred()

func tasks(specs: Dictionary, runner: Node) -> Array:
	var out: Array = []
	for name in specs:
		var source: Dictionary = specs[name]
		for distance in source.distances_m:
			for level in source.levels:
				for moment in source.moments:
					var times: Array = source.get("event_times", []) if level == "Storm2015" else []
					if times.is_empty(): times = [null]
					for time in times:
						var piece: Dictionary = source.duplicate(true)
						piece.distances_m = [distance]; piece.levels = [level]; piece.moments = [moment]
						piece["event_times"] = [] if time == null else [time]
						var estimate: Dictionary = runner.estimate(piece)
						if estimate.cells == 0: continue
						out.append({"id": "%s-%03d" % [name, out.size()], "dataset": name, "spec": piece, "estimate_s": estimate.wall_s, "cells": estimate.cells, "invalid": estimate.invalid})
	return out

func distribute(items: Array, factor: float) -> Dictionary:
	items.sort_custom(func(a, b): return a.estimate_s > b.estimate_s)
	var lanes: Array = []
	for i in range(LANES): lanes.append({"index": i, "estimate_s": 0.0, "cells": 0, "tasks": []})
	for item in items:
		var smallest := 0
		for i in range(1, LANES):
			if lanes[i].estimate_s < lanes[smallest].estimate_s: smallest = i
		lanes[smallest].tasks.append(item); lanes[smallest].estimate_s += item.estimate_s; lanes[smallest].cells += item.cells
	var longest := 0.0
	for lane in lanes: longest = maxf(longest, lane.estimate_s)
	return {"lanes": lanes, "longest_unadjusted_s": longest, "adjusted_wall_s": longest * factor}

func run() -> void:
	var base := IO.read_json(ROOT + "reference-plan.json")
	var weak := IO.read_json(ROOT + "reference-probe-weak_single.json")
	var strong := IO.read_json(ROOT + "reference-probe-strong_single.json")
	if base.has("error") or weak.has("error") or strong.has("error"): printerr("Plan or single-process probes missing."); quit(1); return
	var parallel_factor := 1.0; var samples: Array = []
	for kind in ["weak", "strong"]:
		var single: Dictionary = weak if kind == "weak" else strong
		for i in range(1, LANES + 1):
			var sample := IO.read_json(ROOT + "reference-probe-" + kind + "_parallel_" + str(i) + ".json")
			if sample.has("error"): printerr("Parallel probe missing: ", kind, i); quit(1); return
			parallel_factor = maxf(parallel_factor, float(sample.wall_s) / float(single.wall_s))
			samples.append({"tag": sample.tag, "wall_s": sample.wall_s, "single_s": single.wall_s})
	var standard_us: float = Experiment.calibrated_cost()
	var strong_prediction: float = float(strong.timing.particle_steps) * standard_us / 1e6
	var weak_prediction: float = float(weak.timing.particle_steps) * standard_us / 1e6
	var condition_factor := maxf(1.0, maxf(float(strong.wall_s) / strong_prediction, float(weak.wall_s) / weak_prediction))
	var factor := condition_factor * parallel_factor
	var runner := Experiment.new(); root.add_child(runner)
	var options: Array = []; var chosen := -1
	for entry in base.options:
		var assignment := distribute(tasks(entry.specs, runner), factor)
		var choice := {"stage": entry.reduction_stage, "total_cells": entry.total_cells, "assignment": assignment}
		options.append(choice)
		print("SCHEDULE STAGE ", entry.reduction_stage, ": adjusted ", snappedf(assignment.adjusted_wall_s / 3600.0, 0.01), " h; ", entry.total_cells, " cells")
		if chosen < 0 and entry.invalid == 0 and assignment.adjusted_wall_s <= 28800.0: chosen = int(entry.reduction_stage)
	var result := {"created": Time.get_datetime_string_from_system(), "chosen_stage": chosen, "lane_count": LANES, "budget_s": 28800,
		"condition_factor": condition_factor, "parallel_slowdown_factor": parallel_factor, "total_factor": factor, "samples": samples,
		"assumptions": ["Four separate processes, one serialized native worker per process.", "The measured 12 Rp quiet 1e23 condition factor is applied to every estimated cell, including weak cells.", "Extreme conditions, 1e25, retry and trapped-validation costs have not been bounded; the deadline is an estimate, not a guarantee.", "Each complete seed group remains within one checkpointed shard."], "options": options}
	var error := IO.write_json(ROOT + "reference-schedule.json", result)
	if not error.is_empty(): printerr(error); quit(1); return
	print("CHOSEN STAGE: ", chosen, "; measured multiplier ", factor)
	quit(0)
