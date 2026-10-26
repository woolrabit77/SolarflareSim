extends SceneTree
const Config = preload("res://scripts/model/config.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const Job = preload("res://scripts/shield/cell_job.gd")
const IO = preload("res://scripts/controller/data_io.gd")
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var base := Config.defaults(); base.field_model = "confined"; base.measurement_kind = "planet_exposure"
	base.temperature_1au_k = 1; base.electron_temperature_1au_k = 1; base.imf_1au_t = 0
	var c := Experiment.cell_config(base, "Dipole", 12 * base.radius_m, "Custom", 0.0, base.seed, 2, 80)
	c.measurement_kind = "gate"
	var timing := Experiment.timing_for(c, 40)
	var result := Job.run_reliable(c, timing, null)
	IO.write_json("res://docs/validation/shield-inner-gate-refinement.json", {"config": c, "timing": timing, "result": result, "criterion": "off_crossings <= 1; unchanged A4 small-cell threshold", "scope": "same seed, domain and physical window; prescribed dt-halving retirement control only; no physical coefficient adjustment"})
	print("INNER GATE REFINEMENT: ", JSON.stringify(IO.clean_json(result)))
	quit(1 if result.has("error") else 0)
