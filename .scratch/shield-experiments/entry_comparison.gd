extends SceneTree
const Config = preload("res://scripts/model/config.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const Job = preload("res://scripts/shield/cell_job.gd")
const IO = preload("res://scripts/controller/data_io.gd")
const OUT := "res://docs/validation/shield-experiments/entry-comparison.json"
func _initialize() -> void: run.call_deferred()

func totals(rows: Array, direction: String) -> Dictionary:
	var shell := 0.0; var exposure := 0.0; var samples := 0
	var regions := {}
	for name in ["polar_day", "polar_night", "mid_day", "mid_night", "low_day", "low_night"]:
		regions[name] = {"weight": 0.0, "count": 0}
	for row in rows:
		if row.direction != direction or row.has("error"): continue
		var entry: Dictionary = row.result.off_entry
		shell += entry.shell_weight; exposure += entry.exposure_weight; samples += entry.shell_tracers
		for name in regions:
			regions[name].weight += entry.regions[name].weight
			regions[name].count += entry.regions[name].count
	return {"samples": samples, "shell_weight": shell, "exposure_weight": exposure, "ratio": shell / exposure if exposure > 0 else NAN, "regions": regions}

func run() -> void:
	var rows: Array = []
	var started := Time.get_ticks_msec()
	for direction in ["north", "south"]:
		for k in range(5):
			var base := Config.defaults()
			base.field_model = "confined"
			base.planet_field_enabled = true
			base.measurement_kind = "planet_exposure"
			base.reconnection_entry = "literature"
			base.imf_angle_deg = 90.0 if direction == "north" else -90.0
			var seed: int = int(base.seed) + 7919 * k
			var c := Experiment.cell_config(base, "Dipole", 12 * base.radius_m, "Quiet", 0.0, seed, 2.0, 300)
			var timing := Experiment.timing_for(c, 400)
			var result := Job.run_reliable(c, timing, null)
			var row := {"direction": direction, "seed": seed, "config": c, "timing": timing, "result": result}
			if result.has("error"): row["error"] = result.error
			rows.append(row)
			var data := {"status": "running", "rows": rows, "north": totals(rows, "north"), "south": totals(rows, "south"), "elapsed_s": (Time.get_ticks_msec() - started) / 1000.0, "method": "Five seeds per IMF direction; quiet wind; planet on, satellite moment zero; 300 tracers, target exposure crossings 400 per seed. Existing numerical retirement retry retained."}
			var error := IO.write_json(OUT, data)
			if not error.is_empty(): printerr(error); quit(1); return
			print("ENTRY ", direction, " seed=", seed, " ", JSON.stringify(IO.clean_json(data[direction])))
			if result.has("error"): printerr(result.error); quit(1); return
	var data := {"status": "complete", "rows": rows, "north": totals(rows, "north"), "south": totals(rows, "south"), "elapsed_s": (Time.get_ticks_msec() - started) / 1000.0, "method": "Five seeds per IMF direction; quiet wind; planet on, satellite moment zero; 300 tracers, target exposure crossings 400 per seed. Existing numerical retirement retry retained. Not a 3D global mass efficiency."}
	var error := IO.write_json(OUT, data)
	if not error.is_empty(): printerr(error); quit(1); return
	print("ENTRY COMPLETE: ", JSON.stringify(IO.clean_json({"north": data.north, "south": data.south, "elapsed_s": data.elapsed_s})))
	quit()
