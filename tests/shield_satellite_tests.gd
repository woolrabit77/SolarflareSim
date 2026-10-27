extends SceneTree
const Config = preload("res://scripts/model/config.gd")
const Particle = preload("res://scripts/physics/particle_engine.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const EM = preload("res://scripts/physics/em.gd")
const Trap = preload("res://scripts/shield/trapped_validation.gd")
var passed := 0
var failed := 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, title: String) -> void:
	if ok: passed += 1
	else: failed += 1; printerr("FAIL: " + title)
func make_engine(backend: String, absorbing: bool, y: float = 0.0) -> RefCounted:
	var c := Config.defaults()
	c.source_mode = "Local boundary"; c.compute_backend = backend
	c.planet_field_enabled = false; c.imf_1au_t = 0.0; c.sat_moment_am2 = 0.0
	c.satellite_absorbing = absorbing; c.tracers = 0; c.dt_s = 1.0
	var engine := Particle.new(c, true)
	var velocity := EM.vec(1e6, 0, 0)
	engine.particles.append({"id": 0, "born_time_s": 0.0, "p": EM.vec(-c.sat_distance_m - 2.0 * c.sat_radius_m, y), "v": velocity.duplicate(), "initial_v": velocity.duplicate(), "mass": EM.MP, "charge": 0.0, "weight": 1.0, "kind": "Protons", "measured": false})
	return engine
func run() -> void:
	for backend in ["GDScript", "Native CPU", "CUDA GPU"]:
		var collision := make_engine(backend, true)
		check(collision.step() and collision.satellite_impacts == 1 and collision.impacts == 0 and collision.particles.is_empty(), "satellite segment intersection is a separate absorption on " + backend)
		var state: Dictionary = collision.snapshot(); collision.start_measurement(collision.time_s); collision.restore(state)
		check(collision.satellite_impacts == 1 and collision.telemetry().satellite_impacts == 1, "satellite absorption survives save and restore on " + backend)
		var miss := make_engine(backend, true, 2e5)
		check(miss.step() and miss.satellite_impacts == 0 and miss.particles.size() == 1, "trajectory outside the satellite is not absorbed on " + backend)
		var disabled := make_engine(backend, false)
		check(disabled.step() and disabled.satellite_impacts == 0 and disabled.particles.size() == 1, "legacy nonabsorbing behavior is retained on " + backend)
	var defaults := Config.defaults(); defaults.max_substeps = 65536
	check(not Config.validate(defaults).is_empty(), "normal configuration retains the 8192 substep limit")
	defaults.experiment_mode = true
	check(Config.validate(defaults).is_empty(), "experiment configuration allows 65536 substeps")
	var cell := Experiment.cell_config(Config.defaults(), "Dipole", 12 * defaults.radius_m, "Quiet", 1e20, 7, 1, 16)
	check(cell.satellite_absorbing and cell.experiment_mode and cell.max_substeps == 65536, "experiment defaults enable satellite absorption and the higher limit")
	check(not Trap.assess(99, 99, 0).accepted and not Trap.assess(100, 99, 0).accepted, "fewer than 100 or incomplete traces cannot justify trapping")
	check(Trap.assess(100, 100, 1).accepted and not Trap.assess(100, 100, 2).accepted, "at most one percent may reach the measurement surface")
	var trace_config := Config.defaults()
	trace_config.source_mode = "Local boundary"; trace_config.compute_backend = "Native CPU"; trace_config.field_model = "confined"
	trace_config.planet_field_enabled = false; trace_config.imf_1au_t = 0.0; trace_config.sat_moment_am2 = 1e20
	trace_config.satellite_absorbing = true; trace_config.experiment_mode = true; trace_config.dt_s = 0.5
	var domain := Config.domain(trace_config)
	var samples: Array = []
	for i in range(100):
		var velocity := EM.vec(1e6, 0, 0)
		samples.append({"time_s": 0.0, "particle": {"id": i, "born_time_s": 0.0, "p": EM.vec(domain.xmax - 1000.0), "v": velocity.duplicate(), "initial_v": velocity.duplicate(), "mass": EM.MP, "charge": 0.0, "weight": 1.0, "kind": "Protons", "measured": false}})
	var traced := Trap.trace(trace_config, samples, null, 10.0)
	check(traced.accepted and traced.completed == 100 and traced.reached == 0 and traced.dt_s == trace_config.dt_s / 8.0, "100 in-boundary trajectories are followed to actual domain exit at dt/8")
	var hard := trace_config.duplicate(true); hard.tracers = 0; hard.max_substeps = 8; hard.sat_moment_am2 = 1e21; hard["substep_overflow"] = "retire"; hard["collect_trapped_candidates"] = true
	var overflow := Particle.new(hard, true)
	var velocity := EM.vec(3e5, 0, 0)
	overflow.particles.append({"id": 123, "born_time_s": 0.0, "p": EM.vec(-hard.sat_distance_m - 2 * hard.sat_radius_m), "v": velocity.duplicate(), "initial_v": velocity.duplicate(), "mass": EM.MP, "charge": EM.QE, "weight": 1.0, "kind": "Protons", "measured": false})
	check(overflow.step() and overflow.overflow_retired == 1 and overflow.satellite_boundary_overflows == 1 and overflow.satellite_overflow_samples.size() == 1, "an actual in-boundary overflow is recorded and remains retired without 100 traces")
	var overflow_state: Dictionary = overflow.snapshot(); var restored := Particle.new(hard, true); restored.restore(overflow_state)
	check(restored.satellite_boundary_overflows == 1 and restored.satellite_overflow_samples.size() == 1, "overflow samples survive the saved particle state")
	print("VERIFICATION: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)
