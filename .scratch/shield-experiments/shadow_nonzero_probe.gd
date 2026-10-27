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
	var c := Experiment.cell_config(base, "Dipole", 30 * base.radius_m, "Quiet", 1e21, base.seed, 2, 80)
	var job := Job.new()
	job.config = c; job.timing = Experiment.timing_for(c, 80); job.meta = {}; job.flag = null
	job.run()
	var row: Dictionary = job.result
	var data := {"config": c, "timing": job.timing, "result": row, "scope": "Small paired steady-state test with 80 tracers; diagnostic only, not an experiment result or observational validation."}
	var error := IO.write_json("res://docs/validation/shield-experiments/shadow-nonzero.json", data)
	if not error.is_empty(): printerr(error); quit(1); return
	print("SHADOW NONZERO: ", JSON.stringify(IO.clean_json(row)))
	quit(0 if not row.has("error") else 1)
