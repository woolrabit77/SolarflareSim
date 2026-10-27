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
	var run_status: Dictionary = {}
	if FileAccess.file_exists(Reference.OUTPUT + "run-status.json"):
		run_status = IO.read_json(Reference.OUTPUT + "run-status.json")
		if run_status.has("error") or run_status.get("checkpoint_sha256", "") != FileAccess.get_sha256(Reference.OUTPUT + "checkpoint.json"):
			printerr("Final status does not match the preserved checkpoint"); quit(1); return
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
			var received := 0; var eligible := 0
			for point in aggregate:
				if Experiment.group_id(point, false) == Experiment.group_id(row, false):
					received += 1
					if point.eligible_minimum: eligible += 1
			row["received_moments"] = received
			row["eligible_moments"] = eligible
			row["expected_moments"] = 3 if row.get("comparison", false) else saved.spec.moments.size()
			minimum.append(row)
	# The analytical grid is inexpensive and independent of particle completion.
	# Compute the requested theory/regime entries even for still-missing particle cells.
	var theory := analytical_grid(saved.spec)
	var full_spec: Dictionary = saved.spec.duplicate(true)
	full_spec.exclude = []; full_spec.moments = Reference.reference_spec().moments
	var full_theory := analytical_grid(full_spec)
	# Reproduce the prompt's older 1.45e21 reference at a 1 Rp protected half-width.
	# Keep it distinct from the newly requested 2 Rp measurement window.
	var comparison_c := Experiment.cell_config(saved.spec.base, "Dipole", 12 * saved.spec.base.radius_m, "Quiet", 1e20, saved.spec.base.seed, saved.spec.gate_halfheight_r, saved.spec.tracers)
	var comparison_theory := {
		"requested_halfwidth_r": saved.spec.gate_halfheight_r,
		"requested": Scaling.summary(comparison_c, saved.spec.gate_halfheight_r * comparison_c.radius_m),
		"legacy_halfwidth_r": 1.0,
		"legacy": Scaling.summary(comparison_c, comparison_c.radius_m),
	}
	var snapshot := {"spec": saved.spec, "results": rows, "elapsed_s": saved.elapsed_s, "complete": saved.complete, "cancelled": saved.cancelled, "total": saved.total, "run_status": run_status}
	var error := IO.write_json(Reference.OUTPUT + "analysis.json", {"elapsed_s": saved.elapsed_s, "complete": saved.complete, "cancelled": saved.cancelled, "cells": rows.size(), "total": saved.total, "unfinished_cells": maxi(int(saved.total) - rows.size(), 0), "summary": aggregate, "minimum": minimum, "theory_grid": theory, "theory_full_grid": full_theory, "theory_full_moments": full_spec.moments, "comparison_theory": comparison_theory, "run_status": run_status, "source_checkpoint": snapshot})
	if not error.is_empty(): printerr(error); quit(1); return
	print("REFERENCE ANALYSIS: ", rows.size(), " cells, ", aggregate.size(), " groups, ", theory.size(), " selected / ", full_theory.size(), " original analytical points")
	quit()

static func analytical_grid(spec: Dictionary) -> Array:
	var out: Array = []
	for geometry in spec.geometries:
		for distance in spec.distances_m:
			for level in spec.levels:
				if Experiment.excluded(spec, geometry, distance, level): continue
				for moment in spec.moments:
					var c := Experiment.cell_config(spec.base, geometry, distance, level, moment, spec.base.seed, spec.gate_halfheight_r, spec.tracers)
					var s := Scaling.summary(c, spec.gate_halfheight_r * c.radius_m)
					out.append({"geometry": geometry, "distance_m": distance, "level": level, "moment": moment, "theory_gate_required_moment": s.required_moment, "bubble_m": s.bubble_m, "regime": s.regime, "wind": s.wind})
	return out
