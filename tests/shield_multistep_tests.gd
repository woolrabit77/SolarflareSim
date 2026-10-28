extends SceneTree
const Config = preload("res://scripts/model/config.gd")
const Particle = preload("res://scripts/physics/particle_engine.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const Job = preload("res://scripts/shield/cell_job.gd")
const EM = preload("res://scripts/physics/em.gd")
var passed := 0
var failed := 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, title: String) -> void:
	if ok: passed += 1
	else: failed += 1; printerr("FAIL: " + title)
func same_state(a: RefCounted, b: RefCounted) -> bool:
	var one: Dictionary = a.snapshot(); var many: Dictionary = b.snapshot()
	one.erase("compute_backend_actual"); many.erase("compute_backend_actual")
	return one == many
func run_steps(c: Dictionary, steps: int, initial: Array = []) -> Array:
	var original := Particle.new(c, true); var batched := Particle.new(c, true)
	if not initial.is_empty(): original.particles = initial.duplicate(true); batched.particles = initial.duplicate(true)
	var ok := true
	for i in range(steps): ok = original.step() and ok
	var result: Dictionary = batched.step_many(steps)
	return [ok, result, original, batched]
func particle(id: int, position: PackedFloat64Array, velocity: PackedFloat64Array, charge: float = 0.0) -> Dictionary:
	return {"id": id, "born_time_s": 0.0, "p": position, "v": velocity.duplicate(), "initial_v": velocity.duplicate(), "mass": EM.MP, "charge": charge, "weight": float(id + 1), "kind": "Protons", "measured": false}
func run() -> void:
	var c := Config.defaults()
	c.source_mode = "Local boundary"; c.compute_backend = "Native CPU"; c.tracers = 32
	c.planet_field_enabled = false; c.sat_moment_am2 = 1e18; c.dt_s = 0.5
	c["batch_discard_on_error"] = true; c["substep_overflow"] = "retire"; c.satellite_absorbing = true
	var injected := run_steps(c, 64)
	check(injected[0] and not injected[1].has("error") and not injected[1].get("fallback", false) and same_state(injected[2], injected[3]), "64 steps preserve RNG, particle states and weighted results for ordinary injection")
	var plain := c.duplicate(true); plain.tracers = 0; plain.imf_1au_t = 0; plain.sat_moment_am2 = 0; plain.dt_s = 1.0
	var velocity := EM.vec(1e6, 0, 0)
	var test_particles := [particle(0, EM.vec(-1.2 * plain.radius_m), velocity), particle(1, EM.vec(-plain.sat_distance_m - 2 * plain.sat_radius_m), velocity), particle(2, EM.vec(-2.1 * plain.radius_m, 2 * plain.radius_m), velocity)]
	plain.pressure_probe_enabled = true; plain.pressure_probe_x_m = -2.0 * plain.radius_m; plain.pressure_probe_halfheight_m = 3 * plain.radius_m
	var collision := run_steps(plain, 8, test_particles)
	check(collision[0] and same_state(collision[2], collision[3]) and collision[2].impacts == 1 and collision[2].satellite_impacts == 1 and collision[2].pressure_probe_crossings == 1, "surface, satellite, gate and pressure events match in their original order")
	var exposure := c.duplicate(true); exposure.tracers = 0; exposure.field_model = "confined"; exposure.planet_field_enabled = true; exposure.satellite_enabled = false; exposure.measurement_kind = "planet_exposure"; exposure.dt_s = 1.0
	var temporary := Particle.new(exposure, true)
	var r0: float = temporary.fields.confinement.planet_r0[0]
	var entry_particles := [particle(0, EM.vec(-r0 - 0.6 * exposure.radius_m), EM.vec(12e6, 0, 0))]
	var entered := run_steps(exposure, 8, entry_particles)
	check(entered[0] and same_state(entered[2], entered[3]) and entered[2].entry_summary().shell_tracers == 1, "curved boundary and shell entry events and exposure area match")
	var hard := c.duplicate(true); hard.tracers = 0; hard.field_model = "confined"; hard.max_substeps = 8; hard.sat_moment_am2 = 1e21; hard["collect_trapped_candidates"] = true
	var overflow_particles := [particle(0, EM.vec(-hard.sat_distance_m - 2 * hard.sat_radius_m), EM.vec(3e5, 0, 0), EM.QE)]
	var overflow := run_steps(hard, 1, overflow_particles)
	check(overflow[0] and same_state(overflow[2], overflow[3]) and overflow[2].satellite_boundary_overflows == 1, "in-boundary retirement and its replay sample match")
	var base := Config.defaults(); base.planet_field_enabled = false; base.measurement_kind = "planet_disk"
	var cell := Experiment.cell_config(base, "Dipole", 12 * base.radius_m, "Quiet", 1e20, base.seed, 1, 40)
	var timing := Experiment.timing_for(cell, 30)
	var legacy := cell.duplicate(true); legacy["batch_native_enabled"] = false
	var old := Job.run_cell(legacy, timing, null); var new := Job.run_cell(cell, timing, null)
	var same := not old.has("error") and not new.has("error")
	for key in ["off_crossings", "on_crossings", "off_number", "on_number", "off_energy_j", "on_energy_j", "off_surface_energy_j", "on_surface_energy_j", "off_surface_samples", "on_surface_samples", "off_satellite_impacts", "on_satellite_impacts", "overflow_retired", "particle_steps"]:
		same = same and old.get(key) == new.get(key)
	check(same and new.backend.contains("multi-step"), "paired experiment cell has identical counts, weighted sums, impact totals and work")
	print("VERIFICATION: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)
