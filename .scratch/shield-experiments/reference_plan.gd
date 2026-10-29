extends SceneTree
## Produce every authorized reduction in order before the reference run.
const Config = preload("res://scripts/model/config.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const Confined = preload("res://scripts/shield/confined_field.gd")
const Omni = preload("res://scripts/shield/omni_storm.gd")
const IO = preload("res://scripts/controller/data_io.gd")
const OUTPUT := "res://docs/validation/shield-experiments/reference-plan.json"

func _initialize() -> void: run.call_deferred()

func moments(stage: int) -> Array:
	var count := 5 if stage >= 3 else 6
	var values: Array = []
	for i in range(count): values.append(pow(10.0, 20.0 + 5.0 * i / (count - 1)))
	return values

func base_spec(c: Dictionary, distances: Array, levels: Array, values: Array, stage: int) -> Dictionary:
	var excluded: Array = []
	if stage >= 1: excluded.append({"distance_m": 100.0 * c.radius_m, "level": "Extreme"})
	return {"base": c, "geometries": ["Dipole"], "distances_m": distances, "levels": levels,
		"moments": values, "seeds": 4 if stage >= 4 else 5, "gate_halfheight_r": 2.0,
		"target_crossings": 400, "tracers": 300, "target_pct": 50.0, "exclude": excluded,
		"preview": false, "checkpoint_every": 5, "reference_budget_reduced_seeds": stage >= 4}

func specs(stage: int) -> Dictionary:
	var earth := Config.defaults()
	earth.sat_radius_m = 100000.0
	earth.field_model = "confined"; earth.planet_field_enabled = true; earth.reconnection_entry = "literature"
	earth.measurement_kind = "planet_exposure"; earth.shadow_pressure_enabled = true
	var distances := [15.0 * earth.radius_m, 30.0 * earth.radius_m, 100.0 * earth.radius_m]
	var main := base_spec(earth, distances, ["Severe", "Storm2015", "Extreme"], moments(stage), stage)
	main["experiment_kind"] = 1; main["metric_key"] = "eta_particle_pct"; main["both_models"] = false
	for distance in distances:
		for level in main.levels:
			var c := Experiment.cell_config(earth, "Dipole", distance, level, 1e20, earth.seed, 2.0, 300)
			var boundary := Confined.quiet_planet_radius(c)
			if is_finite(boundary) and distance <= boundary: main.exclude.append({"distance_m": distance, "level": level})
	var times: Array = []
	for row in Omni.representatives(Omni.valid_rows()): times.append(row.utc_s)
	var series := base_spec(earth, [30.0 * earth.radius_m], ["Storm2015"], [1e21, 1e23], stage)
	series["experiment_kind"] = 1; series["metric_key"] = "eta_particle_pct"; series["both_models"] = false; series["event_times"] = times
	var unmagnetized: Dictionary = {}
	for planet in ["Earth", "Mars"]:
		var c := Config.planet(Config.defaults(), planet)
		c.sat_radius_m = 100000.0; c.planet_field_enabled = false; c.field_model = "confined"
		c.reconnection_entry = "off"; c.measurement_kind = "planet_disk"; c.shadow_pressure_enabled = false
		var run := base_spec(c, [12.0 * c.radius_m, 30.0 * c.radius_m, 100.0 * c.radius_m], ["Quiet", "Severe", "Extreme"], moments(stage), stage)
		run["experiment_kind"] = 2; run["metric_key"] = "eta_disk_particle_pct"; run["both_models"] = stage < 2
		unmagnetized[planet.to_lower()] = run
	return {"experiment1-main": main, "experiment1-storm": series, "experiment2-earth": unmagnetized.earth, "experiment2-mars": unmagnetized.mars}

func run() -> void:
	var exp := Experiment.new(); root.add_child(exp); exp.workers = 1
	var options: Array = []
	var selected := -1
	for stage in range(5):
		var all := specs(stage); var estimates := {}; var total_s := 0.0; var invalid := 0; var count := 0
		for name in all:
			var result: Dictionary = exp.estimate(all[name])
			estimates[name] = result; total_s += result.wall_s; invalid += result.invalid; count += result.cells
		options.append({"reduction_stage": stage, "estimates": estimates, "total_estimated_s": total_s, "total_cells": count, "invalid": invalid, "specs": all})
		if selected < 0 and invalid == 0 and total_s <= 8.0 * 3600.0: selected = stage
		print("PLAN STAGE ", stage, ": ", count, " cells, ", snappedf(total_s / 3600.0, 0.01), " h, invalid=", invalid)
	var data := {"created": Time.get_datetime_string_from_system(), "selected_stage": selected, "limit_s": 28800,
		"reductions": ["none", "omit 100 Rp Extreme", "also omit experiment 2 vacuum", "also reduce 6 moments to 5", "also reduce 5 seeds to 4"],
		"notes": ["100 km satellite physical radius; same at both planets", "time-series moments 1e21 and 1e23 A m^2", "single native worker; up to three shadow iterations", "estimate omits retries and trapped-validation costs, and its one-cell calibration can vary markedly across conditions", "candidate Earth distances inside the upstream planetary boundary are excluded"], "options": options}
	var error := IO.write_json(OUTPUT, data)
	if not error.is_empty(): printerr(error); quit(1); return
	print("SELECTED STAGE: ", selected, " saved: ", OUTPUT)
	quit(0)
