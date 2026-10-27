extends SceneTree
## Reproduce the previously recorded cold-beam cell before changing its field.
const Config = preload("res://scripts/model/config.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const Job = preload("res://scripts/shield/cell_job.gd")
const IO = preload("res://scripts/controller/data_io.gd")

func _initialize() -> void: run.call_deferred()

func diagnostics(entry: Dictionary) -> Dictionary:
	var theta_bins: Array = []
	for i in range(12): theta_bins.append({"min_deg": -180 + i * 30, "max_deg": -150 + i * 30, "count": 0, "weight": 0.0})
	var unknown := 0
	var large_vz := 0
	var known_vz := 0
	for event in entry.events:
		if event.boundary_theta_deg == null:
			unknown += 1
		else:
			var index := clampi(int(floor((event.boundary_theta_deg + 180.0) / 30.0)), 0, 11)
			theta_bins[index].count += 1
			theta_bins[index].weight += event.weight
		if event.boundary_vz_fraction != null:
			known_vz += 1
			if event.boundary_vz_fraction >= 0.5: large_vz += 1
	return {"theta_bins": theta_bins, "unknown_boundary": unknown, "large_vz_threshold": "abs(vz)/|v| >= 0.5, descriptive threshold", "large_vz_count": large_vz, "vz_known_count": known_vz, "large_vz_fraction": float(large_vz) / known_vz if known_vz > 0 else NAN}

func run() -> void:
	var stage := OS.get_environment("SHIELD_ENTRY_STAGE")
	if stage not in ["baseline", "curved"]: printerr("Set SHIELD_ENTRY_STAGE to baseline or curved."); quit(1); return
	var base := Config.defaults()
	base.field_model = "confined"
	base.measurement_kind = "planet_exposure"
	base.temperature_1au_k = 1.0
	base.electron_temperature_1au_k = 1.0
	base.imf_1au_t = 0.0
	var c := Experiment.cell_config(base, "Dipole", 12 * base.radius_m, "Custom", 0.0, base.seed, 2, 80)
	var timing := Experiment.timing_for(c, 80)
	var row := Job.run_cell(c, timing, null)
	if row.has("error"): printerr(row.error); quit(1); return
	var data := {"config": c, "timing": timing, "result": row, "off_diagnostics": diagnostics(row.off_entry), "on_diagnostics": diagnostics(row.on_entry), "method": ("Existing planar-image field" if stage == "baseline" else "Curved-boundary least-squares image field") + "; same seed, cold beam and exposure timing as prior shield-exposure-probe; first inward shell crossing / first inward dayside exposure crossing in the measurement window. Not a global 3D mass efficiency."}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/validation/shield-experiments"))
	var output := "res://docs/validation/shield-experiments/" + ("baseline-entry.json" if stage == "baseline" else "curved-entry.json")
	if stage == "baseline" and FileAccess.file_exists(output): printerr("Refusing to overwrite the preserved pre-change baseline."); quit(1); return
	var error := IO.write_json(output, data)
	if not error.is_empty(): printerr(error); quit(1); return
	print(stage.to_upper(), ": ", JSON.stringify(IO.clean_json({"off": row.off_entry, "diagnostics": data.off_diagnostics, "wall_s": row.wall_s})))
	quit()
