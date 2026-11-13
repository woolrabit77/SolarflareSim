extends SceneTree
## Captures advance_many inputs/outputs from the CURRENT native DLL into
## native/fixtures/<name>/ for tools/test-kernel.py. Run with:
##   godot --headless --path <repo> --script res://tools/capture_kernel_fixtures.gd [-- name ...]
## Without names every fixture below that does not exist yet is captured. Existing
## fixtures are never overwritten unless named explicitly; check first that the
## kernel still replays the older goldens bit for bit (python tools/test-kernel.py).
## `vacuum_dipole` was captured with an earlier harness and cannot be recreated here.
const Config = preload("res://scripts/model/config.gd")
const LabConfig = preload("res://scripts/shield/lab_config.gd")
const Simulation = preload("res://scripts/controller/simulation.gd")
const CALLS := 8
## Macro steps per native call (the batch kernel runs up to 64).
const BATCH_STEPS := 16
const FIXTURES := {
	# Planet dipole with a weak satellite dipole at 12 Rp: the lab default.
	"vacuum_dipole": {"planet_field_enabled": true, "geometry": "Dipole", "sat_rp": 12.0, "sat_radius_m": 2.0e5, "sat_moment_am2": 1.0e16, "skip": 30},
	# Strong satellite dipole close to a planet with its own field.
	"vacuum_satellite_strong": {"planet_field_enabled": true, "geometry": "Dipole", "sat_rp": 4.0, "sat_radius_m": 2.0e5, "sat_moment_am2": 3.0e17, "skip": 30},
	# Multipole satellite (two opposed shifted dipoles) that absorbs particles.
	"vacuum_multipole": {"planet_field_enabled": true, "geometry": "Multipole", "sat_rp": 6.0, "sat_radius_m": 1.0e6, "sat_moment_am2": 5.0e17, "satellite_absorbing": true, "skip": 30},
	# Toroidal satellite: field only inside the coil.
	"vacuum_toroidal": {"planet_field_enabled": false, "geometry": "Toroidal", "sat_rp": 5.0, "sat_radius_m": 3.0e5, "sat_moment_am2": 1.0e17, "skip": 30},
}

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var out_root := ProjectSettings.globalize_path("res://native/fixtures")
	var wanted: Array = OS.get_cmdline_user_args()
	var failures := 0
	for name in FIXTURES:
		var exists := DirAccess.dir_exists_absolute(out_root.path_join(name))
		if (wanted.is_empty() and exists) or (not wanted.is_empty() and not name in wanted): continue
		var spec: Dictionary = FIXTURES[name]
		var base := Config.wind_preset(Config.defaults(), "Quiet")
		for key in ["planet_field_enabled", "geometry", "sat_radius_m", "sat_moment_am2"]: base[key] = spec[key]
		base.sat_distance_m = spec.sat_rp * base.radius_m
		base.satellite_absorbing = spec.get("satellite_absorbing", false)
		# Small box so particles reach the sources within a few calls.
		base.box_halfheight_override_r = 12.0
		base.box_upstream_override_r = spec.sat_rp + 6.0
		base.box_downstream_override_r = 6.0
		base.box_tracers_override = 300
		var c := LabConfig.prepare(base)
		c["kernel_capture_dir"] = out_root.path_join(name)
		c["kernel_capture_max"] = CALLS
		c["kernel_capture_skip"] = spec.skip
		Engine.set_meta("kernel_capture_index", 0); Engine.set_meta("kernel_capture_seen", 0)
		var sim := Simulation.new(c)
		var error := ""
		if not sim.last_error.is_empty(): error = sim.last_error
		else:
			sim.set_batch_mode(true)
			var calls := 0
			while calls < int(spec.skip) + CALLS and error.is_empty():
				if sim.in_transit(): sim.advance_transit(sim.next_source_event()); continue
				var result := sim.step_batch(BATCH_STEPS)
				if result.has("error") or result.get("fallback", false): error = str(result.get("error", "batch fallback"))
				calls += 1
		var captured: int = int(Engine.get_meta("kernel_capture_index", 0))
		print("FIXTURE ", name, " error='", error, "' captured_calls=", captured, " particles=", sim.engine.active_particle_count(), " impacts=", sim.engine.impacts, " satellite_impacts=", sim.engine.satellite_impacts)
		if not error.is_empty() or captured == 0: failures += 1
	quit(1 if failures > 0 else 0)
