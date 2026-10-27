extends SceneTree
## Preserve a frozen D-stage build and checkpoint every completed seed.
const Config = preload("res://scripts/model/config.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const IO = preload("res://scripts/controller/data_io.gd")
const PATH := "res://docs/validation/shield-experiments/strong-reference.json"
var runner: Node
var saved: Array = []
var fingerprints := {}
var spec := {}
var estimate := {}
var previous_wall := 0.0
var started_ms := 0
var consumed := 0
var last_error := ""

func _initialize() -> void: run.call_deferred()

func hashes() -> Dictionary:
	var paths := {"particle_engine": "res://scripts/physics/particle_engine.gd", "kernel": "res://native/kernel_model.h", "native_dll": "res://native/bin/solar_wind.dll", "confinement": "res://scripts/shield/confined_field.gd", "cell_job": "res://scripts/shield/cell_job.gd", "experiment": "res://scripts/shield/experiment.gd", "trapped_validation": "res://scripts/shield/trapped_validation.gd", "projector": "res://assets/research/shield-curved-projector.json"}
	var result := {}
	for name in paths: result[name] = FileAccess.get_sha256(paths[name])
	return result

func key(row: Dictionary) -> String:
	return "%s|%d" % [str(row.moment), int(row.seed)]

func checkpoint(status: String) -> bool:
	var data := {"status": status, "rows": saved, "spec": spec, "estimate": estimate, "source_sha256": fingerprints, "wall_s": previous_wall + float(Time.get_ticks_msec() - started_ms) / 1000.0,
		"method": "12 Rp, Quiet, centered dipole, confined field, Earth intrinsic field off, satellite radius 200 km, gate half-width 2 Rp, 300 tracers, target OFF crossings 400, 5 seeds per moment; initial dt 0.5 s, max substeps 65536, automatic numerical retries; trapped candidates require completed dt/8 validation."}
	var path := ProjectSettings.globalize_path(PATH)
	var error := IO.write_json(path + ".tmp", data)
	if not error.is_empty(): last_error = error; return false
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(path + ".bak") and DirAccess.remove_absolute(path + ".bak") != OK: last_error = "Cannot replace backup"; return false
		if DirAccess.rename_absolute(path, path + ".bak") != OK: last_error = "Cannot preserve previous checkpoint"; return false
	if DirAccess.rename_absolute(path + ".tmp", path) != OK: last_error = "Cannot commit checkpoint; backup retained"; return false
	return true

func consume() -> void:
	while consumed < runner.results.size():
		var row: Dictionary = runner.results[consumed]; consumed += 1
		saved.append(row)
		if not checkpoint("running"): runner.cancel(); return
		print("STRONG PROGRESS: ", saved.size(), "/10; moment=", row.moment, " seed=", row.seed, " reliable=", row.get("numerically_reliable", false), " raw_retired=", row.get("overflow_retired_raw", -1), " trapped=", row.get("satellite_trapped", 0), " validation=", row.get("trapped_validation", {}).get("status", "N/A"), " error=", row.get("error", ""))
		if row.has("error"): last_error = row.error; runner.cancel(); return

func run() -> void:
	if "--check" in OS.get_cmdline_user_args():
		print("SNAPSHOT CHECK: native=", ClassDB.class_exists("SolarWindKernel"))
		quit(0 if ClassDB.class_exists("SolarWindKernel") else 1); return
	var base := Config.defaults()
	base.field_model = "confined"; base.planet_field_enabled = false; base.measurement_kind = "gate"; base.sat_radius_m = 200000.0
	spec = {"base": base, "geometries": ["Dipole"], "distances_m": [12.0 * base.radius_m], "levels": ["Quiet"], "moments": [3e21, 3e22], "seeds": 5, "gate_halfheight_r": 2.0, "target_crossings": 400, "tracers": 300, "target_pct": 50.0, "both_models": false}
	runner = Experiment.new(); root.add_child(runner); runner.workers = 1
	estimate = runner.estimate(spec)
	print("STRONG ESTIMATE: ", JSON.stringify(estimate), " (does not include retries or sample validation)")
	if "--estimate" in OS.get_cmdline_user_args(): quit(); return
	fingerprints = hashes()
	if FileAccess.file_exists(PATH):
		var old := IO.read_json(PATH)
		if old.has("error") or old.get("source_sha256", {}) != fingerprints or old.get("spec", {}) != spec: printerr("Checkpoint fingerprint or settings mismatch"); quit(1); return
		saved = old.rows; previous_wall = old.get("wall_s", 0.0)
	started_ms = Time.get_ticks_msec()
	if saved.size() >= 10: checkpoint("complete"); print("STRONG ALREADY COMPLETE"); quit(); return
	var error: String = runner.start(spec)
	if not error.is_empty(): printerr(error); quit(1); return
	var existing := {}
	for row in saved: existing[key(row)] = true
	runner.queue = runner.queue.filter(func(cell): return not existing.has(key(cell.meta)))
	runner.progressed.connect(consume)
	if not checkpoint("running"): printerr(last_error); runner.cancel()
	var heartbeat := Time.get_ticks_msec()
	while runner.active:
		await process_frame
		if Time.get_ticks_msec() - heartbeat >= 60000:
			heartbeat = Time.get_ticks_msec()
			if not checkpoint("running"): runner.cancel()
			print("STRONG HEARTBEAT: ", saved.size(), "/10 complete; ", runner.queue.size(), " queued")
		OS.delay_msec(5)
	consume()
	var done: bool = saved.size() >= 10 and last_error.is_empty()
	if not checkpoint("complete" if done else "interrupted"): printerr(last_error); quit(1); return
	print("STRONG FINISHED: ", saved.size(), "/10; error=", last_error)
	quit(0 if done else 1)
