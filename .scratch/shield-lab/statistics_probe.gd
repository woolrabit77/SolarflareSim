extends SceneTree
const Experiment = preload("res://scripts/shield/experiment.gd")
const Config = preload("res://scripts/model/config.gd")
func _initialize() -> void:
	var rows := [{"geometry": "Dipole", "distance_m": 1.0, "level": "Quiet", "moment": 1.0, "mean_pct": NAN, "ci_low_pct": NAN}, {"geometry": "Dipole", "distance_m": 1.0, "level": "Quiet", "moment": 10.0, "mean_pct": 70.0, "ci_low_pct": 20.0}]
	var row: Dictionary = Experiment.minimum_moments(rows, 50.0)[0]
	var ok: bool = row.status == "평균만 도달 · 보간 불가" and is_nan(row.min_moment_mean)
	var passed := 1 if ok else 0
	var base := Config.defaults(); base.seed = 2147483647; base.planet_field_enabled = false
	var node := Experiment.new()
	var cells := node.build_cells({"base": base, "geometries": ["Dipole"], "distances_m": [2.0 * base.radius_m], "levels": ["Quiet"], "moments": [1e12, 1e12], "seeds": 2, "gate_halfheight_r": 2.0, "tracers": 16, "target_crossings": 2})
	if cells.size() == 2: passed += 1
	if cells.size() == 2 and cells[0].error.is_empty() and cells[1].error.is_empty() and cells[0].meta.seed != cells[1].meta.seed: passed += 1
	node.free()
	print("VERIFICATION: %d passed, %d failed" % [passed, 3 - passed])
	quit(0 if passed == 3 else 1)
