extends SceneTree
## Captures advance_many inputs/outputs from the CURRENT native DLL into
## native/fixtures/<name>/ for tools/test-kernel.py. Run with:
##   godot --headless --path <repo> --script res://tools/capture_kernel_fixtures.gd
const Config = preload("res://scripts/model/config.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const Job = preload("res://scripts/shield/cell_job.gd")
const TRACERS := 100
const CALLS := 8
## Calls skipped so the captures start after warm-up, when the particles reach the planet region.
const SKIP := {"vacuum_dipole": 40, "confined_planet_off": 40, "confined_planet_on": 16}

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var out_root := ProjectSettings.globalize_path("res://native/fixtures")
	var failures := 0
	for name in ["vacuum_dipole", "confined_planet_off", "confined_planet_on"]:
		var base := Config.defaults()
		base.sat_radius_m = 200000.0
		match name:
			"vacuum_dipole": base.field_model = "vacuum"
			"confined_planet_off": base.field_model = "confined"; base.planet_field_enabled = false
			"confined_planet_on": base.field_model = "confined"; base.planet_field_enabled = true
		var c := Experiment.cell_config(base, "Dipole", 12 * base.radius_m, "Quiet", 1e20, base.seed, 2.0, TRACERS)
		if name == "confined_planet_on": c["measurement_kind"] = "planet_exposure"
		c["kernel_capture_dir"] = out_root.path_join(name)
		c["kernel_capture_max"] = CALLS
		c["kernel_capture_skip"] = SKIP[name]
		Engine.set_meta("kernel_capture_index", 0); Engine.set_meta("kernel_capture_seen", 0)
		var row := Job.run_cell(c, Experiment.timing_for(c, TRACERS), null)
		var captured: int = int(Engine.get_meta("kernel_capture_index", 0))
		print("FIXTURE ", name, " error='", row.get("error", ""), "' captured_calls=", captured, " off_crossings=", row.get("off_crossings"), " on_crossings=", row.get("on_crossings"), " particle_steps=", row.get("particle_steps"))
		if row.has("error") or captured == 0: failures += 1
	quit(1 if failures > 0 else 0)
