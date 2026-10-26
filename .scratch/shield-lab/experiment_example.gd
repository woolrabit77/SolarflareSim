extends SceneTree
const Config = preload("res://scripts/model/config.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const IO = preload("res://scripts/controller/data_io.gd")
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var node := Experiment.new(); root.add_child(node)
	var base := Config.defaults(); base.planet_field_enabled = false
	var spec := {"base": base, "geometries": ["Dipole"], "distances_m": [12.0 * base.radius_m], "levels": ["Quiet"], "moments": [1e20, 3e21, 3e22], "seeds": 2, "gate_halfheight_r": 1.0, "target_crossings": 12, "tracers": 40, "target_pct": 50.0}
	var estimate := node.estimate(spec)
	var error := node.start(spec)
	if not error.is_empty(): printerr(error); quit(1); return
	await node.finished
	var summary := Experiment.aggregate(node.results)
	var minimum := Experiment.minimum_moments(summary, 50.0)
	var saved := node.export_results(50.0)
	IO.write_json("res://docs/validation/shield-experiment-example.json", {"spec": spec, "estimate": estimate, "wall_s": node.elapsed_s(), "cells": node.results, "summary": summary, "minimum": minimum, "export": saved})
	print("EXAMPLE: ", JSON.stringify(IO.clean_json({"wall_s": node.elapsed_s(), "minimum": minimum, "export": saved})))
	node.queue_free(); await process_frame
	quit(0 if not saved.has("error") else 1)
