extends SceneTree
## Resumable bounded reference run. Launch headless; periodic exports survive interruption.
const Config = preload("res://scripts/model/config.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const IO = preload("res://scripts/controller/data_io.gd")
const LIMIT_S: float = 6 * 3600.0
const OUTPUT := "res://docs/validation/shield-reference/"
var experiment: Node
var last_export_ms: int = 0
var started_ms: int
var prior_elapsed: float = 0
var plan: Dictionary

static func code_fingerprints() -> Dictionary:
	var versions := {}
	for path in ["scripts/model/config.gd", "scripts/controller/simulation.gd", "scripts/controller/data_io.gd", "scripts/physics/em.gd", "scripts/physics/fields.gd", "scripts/physics/particle_engine.gd", "scripts/physics/native_accelerator.gd", "scripts/physics/solar_source.gd", "scripts/shield/confined_field.gd", "scripts/shield/scaling.gd", "scripts/shield/cell_job.gd", "scripts/shield/experiment.gd", "native/kernel_model.h", "native/bin/solar_wind.dll"]:
		versions[path] = FileAccess.get_sha256("res://" + path)
	return versions

func _initialize() -> void: run.call_deferred()

static func reference_spec(points: int = 8) -> Dictionary:
	var base := Config.defaults(); base.planet_field_enabled = false; base.sat_radius_m = 2e5
	var moments: Array = []
	for i in range(points): moments.append(pow(10, 18 + 7.0 * i / (points - 1)))
	return {"base": base, "geometries": ["Dipole", "Multipole"], "distances_m": [12 * base.radius_m, 30 * base.radius_m, 100 * base.radius_m, 1.5e9], "levels": ["Quiet", "Severe", "Extreme"], "moments": moments, "seeds": 5, "target_crossings": 400, "tracers": 300, "gate_halfheight_r": 2.0, "target_pct": 50.0,
		"conditions": [{"field_model": "vacuum", "measurement_kind": "gate", "planet_field_enabled": false}, {"field_model": "confined", "measurement_kind": "gate", "planet_field_enabled": false}, {"field_model": "confined", "measurement_kind": "planet_exposure", "planet_field_enabled": true}], "exclude": [], "export_base": OUTPUT + "reference"}

func make_plan() -> Dictionary:
	var s := reference_spec(); var estimates: Array = []
	for stage in range(5):
		if stage == 1: s.exclude.append({"distance_m": 1.5e9, "level": "Extreme"})
		if stage == 2: s.exclude.append({"distance_m": 1.5e9, "level": "Severe"})
		if stage == 3: s.exclude.append({"distance_m": 1.5e9, "geometry": "Multipole"})
		if stage == 4:
			var reduced := reference_spec(6); reduced.exclude = s.exclude; s = reduced
		var estimate: Dictionary = experiment.estimate(s)
		estimates.append({"stage": stage, "excluded": s.exclude.duplicate(true), "moment_points": s.moments.size(), "estimate": estimate})
		print("REFERENCE ESTIMATE ", stage, ": ", JSON.stringify(estimate))
		if estimate.wall_s <= LIMIT_S: break
	return {"estimates": estimates, "spec": s, "wall_limit_s": LIMIT_S, "cost_us_per_particle_step": 30, "retry_cost": "base estimate excludes retries; worst-case step multiplier 7", "partial_if_over_budget": estimates.back().estimate.wall_s > LIMIT_S, "toroid": "외부장 없음 · 계산하지 않음"}

func run() -> void:
	started_ms = Time.get_ticks_msec()
	experiment = Experiment.new(); root.add_child(experiment)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	plan = IO.read_json(OUTPUT + "plan.json") if "--use-plan" in OS.get_cmdline_user_args() and FileAccess.file_exists(OUTPUT + "plan.json") else make_plan()
	if plan.has("error"): printerr(plan.error); quit(1); return
	if "--estimate-only" in OS.get_cmdline_user_args():
		plan["code_fingerprints"] = code_fingerprints(); IO.write_json(OUTPUT + "plan.json", plan); quit(); return
	var versions := code_fingerprints()
	prior_elapsed = plan.get("prior_attempt_wall_s", 0.0)
	var resume := read_checkpoint()
	if resume.has("error"): printerr(resume.error); quit(1); return
	if not resume.is_empty() and (resume.get("code_fingerprints", {}) != versions or resume.get("spec", {}) != IO.clean_json(plan.spec)):
		printerr("Reference checkpoint differs from current code/spec; keep its partial files in a separate archive before starting a fresh run."); quit(1); return
	plan["code_fingerprints"] = versions
	var error: String = experiment.start(plan.spec)
	if not error.is_empty(): printerr(error); quit(1); return
	# The mandatory three-moment comparison is a separate diagnostic, before the grid.
	var comparison: Dictionary = plan.spec.duplicate(true)
	comparison.geometries = ["Dipole"]; comparison.distances_m = [12 * comparison.base.radius_m]; comparison.levels = ["Quiet"]; comparison.moments = [1e20, 3e21, 3e22]; comparison.conditions = comparison.conditions.slice(0, 2)
	var prefix: Array = experiment.build_cells(comparison)
	for cell in prefix: cell.meta["comparison"] = true
	plan["comparison_estimate"] = experiment.estimate(comparison)
	plan["comparison_moments"] = comparison.moments
	plan["selected_plus_comparison_wall_s"] = plan.estimates.back().estimate.wall_s + plan.comparison_estimate.wall_s
	IO.write_json(OUTPUT + "plan.json", plan)
	experiment.queue = prefix + experiment.queue; experiment.total = experiment.queue.size()
	for cell in experiment.queue:
		cell.meta["effective_fingerprint"] = JSON.stringify(IO.clean_json({"config": cell.config, "timing": cell.timing})).sha256_text()
	# Reuse completed cells only when the exact model/grid/config definition agrees.
	if not resume.is_empty():
		prior_elapsed = resume.get("elapsed_s", 0.0)
		for saved in resume.get("results", []):
			for i in range(experiment.queue.size()):
				if cell_key(saved) == cell_key(experiment.queue[i].meta) and saved.get("effective_fingerprint", "") == experiment.queue[i].meta.effective_fingerprint:
					experiment.queue.remove_at(i); experiment.results.append(restore_numbers(saved)); break
	print("REFERENCE START: ", experiment.total, " cells; ", experiment.workers, " workers; six-hour wall limit; previous elapsed ", prior_elapsed)
	experiment.progressed.connect(save_progress)
	while experiment.active:
		if elapsed_s() >= LIMIT_S: experiment.cancel()
		if Time.get_ticks_msec() - last_export_ms > 30000: save_progress()
		await process_frame
	save_progress()
	print("REFERENCE DONE: ", experiment.results.size(), "/", experiment.total, " elapsed ", elapsed_s())
	quit()

static func cell_key(row: Dictionary) -> String:
	return Experiment.group_id(row) + "|" + str(row.seed) + "|" + str(row.get("comparison", false))

static func restore_numbers(row: Dictionary) -> Dictionary:
	# JSON null is the saved representation of undefined eta, not a zero result.
	for key in ["eta_particle_pct", "eta_energy_pct"]:
		if row.get(key) == null: row[key] = NAN
	return row

func elapsed_s() -> float:
	var elapsed: float = prior_elapsed + float(Time.get_ticks_msec() - started_ms) / 1000
	# An absolute budget anchor also counts planning/restart gaps, not only live worker time.
	if plan.has("first_started_utc_s"): elapsed = maxf(elapsed, Time.get_unix_time_from_system() - plan.first_started_utc_s)
	return elapsed

static func read_checkpoint() -> Dictionary:
	var found := false
	for suffix in ["checkpoint.json", "checkpoint.json.bak"]:
		if not FileAccess.file_exists(OUTPUT + suffix): continue
		found = true
		var saved := IO.read_json(OUTPUT + suffix)
		if not saved.has("error"): return saved
	return {"error": "Both reference checkpoints are unreadable; preserve partial exports and inspect before starting."} if found else {}

static func write_checkpoint(data: Dictionary) -> String:
	var path := ProjectSettings.globalize_path(OUTPUT + "checkpoint.json")
	var error := IO.write_json(path + ".tmp", data)
	if not error.is_empty(): return error
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(path + ".bak"): DirAccess.remove_absolute(path + ".bak")
		if DirAccess.rename_absolute(path, path + ".bak") != OK: return "Cannot preserve previous reference checkpoint"
	if DirAccess.rename_absolute(path + ".tmp", path) != OK: return "Cannot commit reference checkpoint; previous file remains .bak"
	return ""

func save_progress() -> void:
	last_export_ms = Time.get_ticks_msec()
	var elapsed: float = elapsed_s()
	var error := write_checkpoint({"spec": plan.spec, "code_fingerprints": plan.code_fingerprints, "results": experiment.results, "elapsed_s": elapsed, "total": experiment.total, "complete": not experiment.active and not experiment.flag.cancelled, "cancelled": experiment.flag.cancelled, "remaining_cells": experiment.queue.size() + experiment.running.size()})
	if not error.is_empty(): printerr(error); experiment.cancel()
	if not experiment.results.is_empty():
		var exported: Dictionary = experiment.export_results(50)
		if exported.has("error"): printerr(exported.error); experiment.cancel()
		var minimum_error := IO.write_json(OUTPUT + "minimum-90.json", {"rows": Experiment.minimum_moments(Experiment.aggregate(experiment.results), 90)})
		if not minimum_error.is_empty(): printerr(minimum_error); experiment.cancel()
