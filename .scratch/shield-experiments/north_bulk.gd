extends SceneTree
## Bounded, checkpointed northward-IMF sample expansion in an isolated snapshot.
## Resume by invoking this same script against the same snapshot.
const Config = preload("res://scripts/model/config.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const Assessment = preload("res://scripts/shield/entry_assessment.gd")
const IO = preload("res://scripts/controller/data_io.gd")
const PATH := "res://docs/validation/shield-experiments/entry-comparison.json"
const LIMIT_SEEDS := 300
var runner: Node
var saved_rows: Array = []
var by_seed := {}
var consumed := 0
var started_ms := 0
var previous_wall_s := 0.0
var last_heartbeat_ms := 0
var fingerprints := {}
var last_error := ""

func _initialize() -> void: run.call_deferred()

func hashes() -> Dictionary:
	var paths := {"particle_engine": "res://scripts/physics/particle_engine.gd", "kernel": "res://native/kernel_model.h", "confinement": "res://scripts/shield/confined_field.gd", "curved_fit": "res://scripts/shield/curved_shield_fit.gd", "cell_job": "res://scripts/shield/cell_job.gd", "experiment": "res://scripts/shield/experiment.gd", "native_dll": "res://native/bin/solar_wind.dll", "projector": "res://assets/research/shield-curved-projector.json"}
	var result := {}
	for name in paths: result[name] = FileAccess.get_sha256(paths[name])
	return result

func totals(direction: String) -> Dictionary:
	var number := 0.0; var exposure := 0.0; var samples := 0; var unreliable := 0
	var regions := {}
	for name in ["polar_day", "polar_night", "mid_day", "mid_night", "low_day", "low_night"]: regions[name] = {"weight": 0.0, "count": 0}
	for row in saved_rows:
		if row.direction != direction: continue
		if row.has("error") or not row.result.get("numerically_reliable", false): unreliable += 1; continue
		var entry: Dictionary = row.result.off_entry
		number += entry.shell_weight; exposure += entry.exposure_weight; samples += entry.shell_tracers
		for name in regions:
			regions[name].weight += entry.regions[name].weight
			regions[name].count += entry.regions[name].count
	return {"samples": samples, "shell_weight": number, "exposure_weight": exposure, "ratio": number / exposure if exposure > 0 else NAN, "regions": regions, "unreliable_seed_count": unreliable}

func checkpoint(status: String) -> bool:
	var north := totals("north")
	var south := totals("south")
	var data := {"status": status, "rows": saved_rows, "north": north, "south": south, "assessment": Assessment.assess(north, south), "source_sha256": fingerprints,
		"bulk_wall_s": previous_wall_s + (Time.get_ticks_msec() - started_ms) / 1000.0, "seed_limit": LIMIT_SEEDS,
		"method": "Quiet wind, northward IMF, 300 tracers and 400 target exposure crossings per seed. Additional independent seeds run until at least 50 shell crossings or the stated 300-seed limit; numerically unreliable cells are excluded and counted."}
	var path := ProjectSettings.globalize_path(PATH)
	var error := IO.write_json(path + ".tmp", data)
	if not error.is_empty(): last_error = error; return false
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(path + ".bak") and DirAccess.remove_absolute(path + ".bak") != OK: last_error = "Cannot replace previous backup"; return false
		if DirAccess.rename_absolute(path, path + ".bak") != OK: last_error = "Cannot preserve previous checkpoint"; return false
	if DirAccess.rename_absolute(path + ".tmp", path) != OK: last_error = "Cannot commit checkpoint; backup retained"; return false
	return true

func consume_results() -> void:
	while consumed < runner.results.size():
		var result: Dictionary = runner.results[consumed]
		consumed += 1
		var seed := int(result.seed)
		var cell: Dictionary = by_seed[seed]
		var row := {"direction": "north", "seed": seed, "config": cell.config, "timing": cell.timing, "result": result}
		if result.has("error"): row["error"] = result.error
		saved_rows.append(row)
		if not checkpoint("bulk-running"): runner.cancel(); return
		print("NORTH PROGRESS: ", saved_rows.size(), " rows, ", totals("north").samples, " shell samples; seed ", seed)
		if result.has("error"): last_error = result.error; runner.cancel(); return
		if totals("north").samples >= Assessment.MINIMUM_SHELL_SAMPLES: runner.cancel()

func run() -> void:
	if "--check" in OS.get_cmdline_user_args():
		print("SNAPSHOT CHECK: native=", ClassDB.class_exists("SolarWindKernel"), "; projector=", FileAccess.file_exists("res://assets/research/shield-curved-projector.json"))
		quit(0 if ClassDB.class_exists("SolarWindKernel") else 1); return
	var data := IO.read_json(PATH)
	if data.has("error") or not data.get("rows") is Array: printerr("Missing or unreadable entry checkpoint"); quit(1); return
	fingerprints = hashes()
	for key in data.get("source_sha256", {}):
		if fingerprints.get(key, "") != data.source_sha256[key]: printerr("Snapshot differs from checkpoint: ", key); quit(1); return
	saved_rows = data.rows
	previous_wall_s = data.get("bulk_wall_s", 0.0)
	started_ms = Time.get_ticks_msec()
	if totals("north").samples >= Assessment.MINIMUM_SHELL_SAMPLES:
		checkpoint("complete"); print("NORTH ALREADY COMPLETE"); quit(); return
	var base := Config.defaults()
	base.field_model = "confined"; base.planet_field_enabled = true; base.measurement_kind = "planet_exposure"
	base.reconnection_entry = "literature"; base.imf_angle_deg = 90.0
	var spec := {"base": base, "geometries": ["Dipole"], "distances_m": [12 * base.radius_m], "levels": ["Quiet"], "moments": [0.0], "seeds": LIMIT_SEEDS, "gate_halfheight_r": 2.0, "target_crossings": 400, "tracers": 300, "target_pct": 50.0, "both_models": false}
	runner = Experiment.new(); root.add_child(runner)
	runner.workers = mini(4, runner.workers)
	var measured_us := 0.0; var measured_count := 0
	for row in saved_rows:
		if row.direction == "north" and not row.has("error") and row.result.get("particle_steps", 0) > 0:
			measured_us += row.result.wall_s * 1e6 / row.result.particle_steps; measured_count += 1
	var estimate: Dictionary = runner.estimate(spec, measured_us / measured_count if measured_count > 0 else 30.0)
	print("NORTH ESTIMATE: ", JSON.stringify(estimate), "; estimated parallel time ignores the shared native kernel lock")
	var error: String = runner.start(spec)
	if not error.is_empty(): printerr(error); quit(1); return
	var existing := {}
	for row in saved_rows:
		if row.direction == "north": existing[int(row.seed)] = true
	for cell in runner.queue: by_seed[int(cell.meta.seed)] = cell
	runner.queue = runner.queue.filter(func(cell): return not existing.has(int(cell.meta.seed)))
	runner.progressed.connect(consume_results)
	if not checkpoint("bulk-running"): printerr(last_error); runner.cancel()
	last_heartbeat_ms = Time.get_ticks_msec()
	while runner.active:
		await process_frame
		if Time.get_ticks_msec() - last_heartbeat_ms >= 60000:
			last_heartbeat_ms = Time.get_ticks_msec()
			if not checkpoint("bulk-running"): runner.cancel()
			print("NORTH HEARTBEAT: ", totals("north").samples, " shell samples; ", runner.queue.size(), " queued")
		OS.delay_msec(5)
	consume_results()
	var finished: bool = totals("north").samples >= Assessment.MINIMUM_SHELL_SAMPLES and last_error.is_empty()
	if not checkpoint("complete" if finished else "sample-limit-or-error"): printerr(last_error); quit(1); return
	print("NORTH FINISHED: ", JSON.stringify(IO.clean_json({"assessment": Assessment.assess(totals("north"), totals("south")), "error": last_error})))
	quit(0 if last_error.is_empty() else 1)
