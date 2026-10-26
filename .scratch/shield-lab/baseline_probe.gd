extends SceneTree
const Config = preload("res://scripts/model/config.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const Job = preload("res://scripts/shield/cell_job.gd")
const IO = preload("res://scripts/controller/data_io.gd")
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var rows: Array = []
	for include_planet in [false, true]:
		var base := Config.defaults()
		base.planet_field_enabled = include_planet
		base.sat_radius_m = 2e5
		var cell := Experiment.cell_config(base, "Dipole", 12.0 * base.radius_m, "Quiet", 3e22, 7, 1.0, 120)
		var timing := Experiment.timing_for(cell, 60)
		var row := Job.run_cell(cell, timing, null)
		row["timing"] = timing
		rows.append(row)
		print("BASELINE: ", JSON.stringify(IO.clean_json(row)))
	IO.write_json("res://.scratch/shield-lab/baseline.json", {"rows": rows})
	quit()
