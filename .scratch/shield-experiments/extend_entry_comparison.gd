extends SceneTree
## Continue the saved five-seed diagnostic; never overwrite a prior result.
const Config = preload("res://scripts/model/config.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const Job = preload("res://scripts/shield/cell_job.gd")
const Assessment = preload("res://scripts/shield/entry_assessment.gd")
const IO = preload("res://scripts/controller/data_io.gd")
const PATH := "res://docs/validation/shield-experiments/entry-comparison.json"
const ORIGINAL := "res://docs/validation/shield-experiments/entry-comparison-five-seeds.json"
func _initialize() -> void: run.call_deferred()

func fingerprints() -> Dictionary:
	var paths := {"particle_engine": "res://scripts/physics/particle_engine.gd", "kernel": "res://native/kernel_model.h", "confinement": "res://scripts/shield/confined_field.gd", "curved_fit": "res://scripts/shield/curved_shield_fit.gd", "cell_job": "res://scripts/shield/cell_job.gd", "experiment": "res://scripts/shield/experiment.gd"}
	var hashes := {}
	for key in paths: hashes[key] = FileAccess.get_sha256(paths[key])
	return hashes

func totals(rows: Array, direction: String) -> Dictionary:
	var shell := 0.0; var exposure := 0.0; var samples := 0; var unreliable := 0
	var regions := {}
	for name in ["polar_day", "polar_night", "mid_day", "mid_night", "low_day", "low_night"]:
		regions[name] = {"weight": 0.0, "count": 0}
	for row in rows:
		if row.direction != direction: continue
		if row.has("error") or not row.result.get("numerically_reliable", false): unreliable += 1; continue
		var entry: Dictionary = row.result.off_entry
		shell += entry.shell_weight; exposure += entry.exposure_weight; samples += entry.shell_tracers
		for name in regions:
			regions[name].weight += entry.regions[name].weight
			regions[name].count += entry.regions[name].count
	return {"samples": samples, "shell_weight": shell, "exposure_weight": exposure, "ratio": shell / exposure if exposure > 0 else NAN, "regions": regions, "unreliable_seed_count": unreliable}

func save(rows: Array, status: String, elapsed_s: float) -> bool:
	var north := totals(rows, "north")
	var south := totals(rows, "south")
	var data := {"status": status, "rows": rows, "north": north, "south": south, "assessment": Assessment.assess(north, south), "additional_wall_s": elapsed_s,
		"source_sha256": fingerprints(),
		"method": "Quiet wind; planet on; satellite moment zero; 300 tracers, target 400 exposure crossings per seed. Begin with five seeds per direction, add up to five per direction where shell samples remain below 50. Exclude numerically unreliable seeds; report their count."}
	var error := IO.write_json(PATH, data)
	if not error.is_empty(): printerr(error); return false
	return true

func run() -> void:
	var data := IO.read_json(PATH)
	if data.has("error") or data.get("status") not in ["complete", "extending"]:
		printerr("The original five-seed comparison must finish before extension."); quit(1); return
	if data.get("status") == "extending" and data.get("source_sha256", {}) != fingerprints():
		printerr("Physics or experiment source changed since this checkpoint; do not mix cells."); quit(1); return
	if not FileAccess.file_exists(ORIGINAL):
		var code := DirAccess.copy_absolute(ProjectSettings.globalize_path(PATH), ProjectSettings.globalize_path(ORIGINAL))
		if code != OK: printerr("Cannot preserve the five-seed checkpoint: ", code); quit(1); return
	var rows: Array = data.rows
	var started := Time.get_ticks_msec()
	for direction in ["south", "north"]:
		for k in range(5, 10):
			if totals(rows, direction).samples >= Assessment.MINIMUM_SHELL_SAMPLES: break
			var base := Config.defaults()
			base.field_model = "confined"; base.planet_field_enabled = true
			base.measurement_kind = "planet_exposure"; base.reconnection_entry = "literature"
			base.imf_angle_deg = 90.0 if direction == "north" else -90.0
			var seed: int = int(base.seed) + 7919 * k
			if rows.any(func(row): return row.direction == direction and int(row.seed) == seed): continue
			var c := Experiment.cell_config(base, "Dipole", 12 * base.radius_m, "Quiet", 0.0, seed, 2.0, 300)
			var timing := Experiment.timing_for(c, 400)
			var result := Job.run_reliable(c, timing, null)
			var row := {"direction": direction, "seed": seed, "config": c, "timing": timing, "result": result}
			if result.has("error"): row["error"] = result.error
			rows.append(row)
			if not save(rows, "extending", (Time.get_ticks_msec() - started) / 1000.0): quit(1); return
			print("ENTRY EXTRA ", direction, " seed=", seed, " ", JSON.stringify(IO.clean_json(totals(rows, direction))))
			if result.has("error"): printerr(result.error); quit(1); return
	if not save(rows, "complete", (Time.get_ticks_msec() - started) / 1000.0): quit(1); return
	print("ENTRY ASSESSMENT: ", JSON.stringify(IO.clean_json(Assessment.assess(totals(rows, "north"), totals(rows, "south")))))
	quit()
