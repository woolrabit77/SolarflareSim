extends SceneTree
const Config = preload("res://scripts/model/config.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const Job = preload("res://scripts/shield/cell_job.gd")
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var base := Config.defaults(); base.planet_field_enabled = false; base.field_model = "confined"; base.sat_radius_m = 200000.0
	var c := Experiment.cell_config(base, "Dipole", 12 * base.radius_m, "Quiet", 1e20, base.seed, 2.0, 300)
	c["profile_multi"] = true
	var row := Job.run_cell(c, Experiment.timing_for(c, 400), null)
	print("PROFILE: ", JSON.stringify({"error": row.get("error", ""), "wall_s": row.get("wall_s"), "kernel_s": row.get("profile_kernel_s"), "off": row.get("off_crossings"), "on": row.get("on_crossings")}))
	quit(0 if not row.has("error") else 1)
