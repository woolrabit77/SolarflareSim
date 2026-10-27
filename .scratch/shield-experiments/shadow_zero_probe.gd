extends SceneTree
const Config = preload("res://scripts/model/config.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const Job = preload("res://scripts/shield/cell_job.gd")
const IO = preload("res://scripts/controller/data_io.gd")
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var base := Config.defaults()
	base.field_model = "confined"; base.planet_field_enabled = true
	base.measurement_kind = "planet_exposure"; base.shadow_pressure_enabled = true
	var c := Experiment.cell_config(base, "Dipole", 30 * base.radius_m, "Quiet", 0.0, base.seed, 2, 80)
	var job := Job.new()
	job.config = c; job.timing = Experiment.timing_for(c, 80); job.meta = {}; job.flag = null
	job.run()
	var row: Dictionary = job.result
	var ok: bool = not row.has("error") and row.shadow_converged and row.shadow_iterations.size() >= 2 and absf(row.on_standoff_m / row.off_standoff_m - 1.0) < 1e-12
	var data := {"config": c, "timing": job.timing, "result": row, "zero_satellite_converged_and_unchanged": ok, "scope": "paired steady cold/thermal test particles; no self-consistent magnetospheric dynamics"}
	var error := IO.write_json("res://docs/validation/shield-experiments/shadow-zero.json", data)
	if not error.is_empty(): printerr(error); quit(1); return
	print("SHADOW ZERO: ", JSON.stringify(IO.clean_json({"ok": ok, "result": row})))
	quit(0 if ok else 1)
