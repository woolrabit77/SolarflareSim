extends SceneTree
const Config = preload("res://scripts/model/config.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const Job = preload("res://scripts/shield/cell_job.gd")
const IO = preload("res://scripts/controller/data_io.gd")
func _initialize() -> void: run.call_deferred()
func comparable(row: Dictionary) -> Dictionary:
	var copy := row.duplicate(true)
	copy.erase("wall_s"); copy.erase("backend")
	return IO.clean_json(copy)
func run() -> void:
	var base := Config.defaults()
	base.planet_field_enabled = false; base.field_model = "confined"; base.measurement_kind = "gate"; base.sat_radius_m = 200000.0
	var c := Experiment.cell_config(base, "Dipole", 12 * base.radius_m, "Quiet", 1e20, base.seed, 2.0, 300)
	var timing := Experiment.timing_for(c, 400)
	var original := c.duplicate(true); original["batch_native_enabled"] = false
	print("BENCHMARK start: 12 Rp, quiet, confined, 1e20 A m2, 300 tracers, target OFF 400")
	var old := Job.run_cell(original, timing, null)
	var progress := {"status": "legacy-complete", "config": c, "timing": timing, "legacy": old}
	var error := IO.write_json("res://.scratch/shield-experiments/multistep-benchmark-progress.json", progress)
	if old.has("error") or not error.is_empty(): printerr("Legacy run failed: ", old.get("error", error)); quit(1); return
	print("BENCHMARK legacy wall_s=", old.wall_s, " OFF/ON=", old.off_crossings, "/", old.on_crossings)
	var new := Job.run_cell(c, timing, null)
	if new.has("error"): printerr("Multi-step run failed: ", new.error); quit(1); return
	var identical: bool = comparable(old) == comparable(new)
	var speedup: float = old.wall_s / maxf(new.wall_s, 1e-12)
	var data := {"config": c, "timing": timing, "legacy": old, "multi_step": new, "identical": identical, "speedup": speedup, "speed_criterion_pass": speedup >= 10.0,
		"scope": "Same process and paired seed/window; full scientific result dictionaries compared after removing only wall time and backend label. Runtime includes engine setup and all macro steps."}
	error = IO.write_json("res://docs/validation/shield-experiments/multistep-benchmark.json", data)
	if not error.is_empty(): printerr(error); quit(1); return
	print("BENCHMARK multi wall_s=", new.wall_s, " speedup=", speedup, " identical=", identical, " tenfold=", speedup >= 10.0)
	quit(0 if identical and speedup >= 10.0 else 1)
