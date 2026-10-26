extends SceneTree
## Postprocess a saved checkpoint with the same aggregation and analytical code as the UI.
const Reference = preload("res://scripts/shield/reference_run.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const Scaling = preload("res://scripts/shield/scaling.gd")
const IO = preload("res://scripts/controller/data_io.gd")
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var saved := Reference.read_checkpoint()
	if saved.is_empty() or saved.has("error"): printerr("No readable reference checkpoint"); quit(1); return
	if saved.get("code_fingerprints", {}) != Reference.code_fingerprints(): printerr("Reference analysis requires the recorded code revision; preserve checkpoint before analysing modified physics."); quit(1); return
	var rows: Array = saved.results
	for row in rows: Reference.restore_numbers(row)
	var aggregate := Experiment.aggregate(rows)
	for point in aggregate:
		var base: Dictionary = saved.spec.base.duplicate(true)
		base.field_model = point.field_model; base.measurement_kind = point.measurement_kind; base.planet_field_enabled = point.planet_field_enabled
		var c := Experiment.cell_config(base, point.geometry, point.distance_m, point.level, point.moment, base.seed, saved.spec.gate_halfheight_r, saved.spec.tracers)
		point["regime"] = Scaling.summary(c, saved.spec.gate_halfheight_r * c.radius_m).regime
	var minimum: Array = []
	for target in [50.0, 90.0]:
		for row in Experiment.minimum_moments(aggregate, target):
			var c := Experiment.cell_config(saved.spec.base, row.geometry, row.distance_m, row.level, 1e16, saved.spec.base.seed, saved.spec.gate_halfheight_r, saved.spec.tracers)
			row["theory_gate_required_moment"] = Scaling.summary(c, saved.spec.gate_halfheight_r * c.radius_m).required_moment
			row["theory_scope"] = "plane gate only; no corresponding curved exposure analytical model"
			minimum.append(row)
	var error := IO.write_json(Reference.OUTPUT + "analysis.json", {"elapsed_s": saved.elapsed_s, "complete": saved.complete, "cancelled": saved.cancelled, "cells": rows.size(), "total": saved.total, "summary": aggregate, "minimum": minimum})
	if not error.is_empty(): printerr(error); quit(1); return
	print("REFERENCE ANALYSIS: ", rows.size(), " cells, ", aggregate.size(), " groups")
	quit()
