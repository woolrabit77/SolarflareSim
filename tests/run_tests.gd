extends SceneTree
const EM = preload("res://scripts/physics/em.gd")
const Config = preload("res://scripts/model/config.gd")
const Fields = preload("res://scripts/physics/fields.gd")
const ParticleEngine = preload("res://scripts/physics/particle_engine.gd")
const Simulation = preload("res://scripts/controller/simulation.gd")
const IO = preload("res://scripts/controller/data_io.gd")
const Sweep = preload("res://scripts/controller/sweep.gd")
var passed: int = 0
var failed: int = 0
var cases: Array = []

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, description: String) -> void:
	cases.append({"name": description, "passed": condition})
	if condition:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: " + description)

func near(actual: float, expected: float, rel: float = 1e-10, absolute: float = 1e-30) -> bool:
	return absf(actual - expected) <= maxf(absolute, absf(expected) * rel)

func fixture() -> Dictionary:
	var c := Config.defaults()
	c.source_mode = "Local boundary"
	c.radius_m = 1000.0
	c.mass_kg = 1e20
	c.sat_distance_m = 5000.0
	c.sat_radius_m = 100.0
	c.planet_b_t = 0.0
	c.sat_moment_am2 = 0.0
	c.imf_1au_t = 0.0
	c.speed_m_s = 1000.0
	c.temperature_1au_k = 1.0
	c.tracers = 16
	c.dt_s = 0.1
	return c

func put_particle(engine: RefCounted, x: float, y: float, vx: float = 1000.0) -> void:
	var state: Dictionary = engine.snapshot()
	state.particles = [{"id": 0, "p": [x, y, 0.0], "v": [vx, 0.0, 0.0], "initial_v": [vx, 0.0, 0.0], "mass": EM.MP, "charge": EM.QE, "weight": 2e8, "kind": "Protons", "measured": false}]
	state.next_id = 1
	engine.restore(state)

func equations() -> void:
	check(near(EM.dynamic_pressure(5e6, 4e5), 1.338097538952e-9), "SI proton dynamic pressure = 1.338097538952 nPa")
	check(near(EM.magnetic_pressure(5e-9), 9.9471839379e-12, 1e-9), "SI magnetic pressure at 5 nT")
	var b := EM.dipole(EM.vec(2, 0, 0), EM.vec(0, 0, 1), 0.5)
	check(near(b[2], -1.25000000068e-8, 1e-9), "Dipole equatorial field and sign")
	var b2 := EM.dipole(EM.vec(4, 0, 0), EM.vec(0, 0, 1), 0.5)
	check(near(b[2] / b2[2], 8.0), "Dipole inverse-cube scaling")
	var axial := EM.dipole(EM.vec(0, 0, 2), EM.vec(0, 0, 1), 0.5)
	check(near(axial[2] / -b[2], 2.0), "Dipole polar/equatorial ratio is 2")
	var rotated := EM.dipole(EM.vec(0, 2, 0), EM.vec(0, 1, 0), 0.5)
	check(near(rotated[1], axial[2]), "Dipole rotates consistently with moment")
	check(EM.length(EM.dipole(EM.vec(), EM.vec(1, 0, 0), 1.0)) < 1e-5, "Finite source core has no singularity")
	check(EM.length(EM.toroid(EM.vec(4, 0, 0), EM.vec(0, 0, 1), 2, 0.5, 1e6)) == 0.0, "Ideal toroid has zero external field")
	var tor := EM.toroid(EM.vec(2, 0, 0), EM.vec(0, 0, 1), 2, 0.5, 1e6)
	check(near(tor[1], 0.100000000054, 1e-9) and tor[0] == 0.0, "Toroid Ampere-law field and azimuthal direction")
	var v := EM.boris_velocity(EM.vec(5, 0, 0), EM.vec(), EM.vec(0, 0, 5), 1, 0.01)
	check(near(v[0], 4.99375390381012) and near(v[1], -0.249843847595253), "Boris update matches independent PlasmaPy worked example")
	v = EM.boris_velocity(EM.vec(1, 2, 3), EM.vec(4, -2, 0), EM.vec(), 2, 0.25)
	check(v == EM.vec(3, 1, 3), "Electric-only Lorentz acceleration")
	v = EM.vec(1, 0, 0)
	for i in range(10000):
		v = EM.boris_velocity(v, EM.vec(), EM.vec(0, 0, 1), 1, 0.01)
	check(near(EM.dot(v, v), 1.0, 1e-11), "Boris conserves kinetic energy in static uniform B after 10000 steps")
	var coarse := EM.vec(1, 0, 0)
	var fine := coarse.duplicate()
	for i in range(100):
		coarse = EM.boris_velocity(coarse, EM.vec(), EM.vec(0, 0, 1), 1, 0.01)
	for i in range(200):
		fine = EM.boris_velocity(fine, EM.vec(), EM.vec(0, 0, 1), 1, 0.005)
	var exact := EM.vec(cos(1.0), -sin(1.0), 0)
	check(EM.length(EM.add(fine, EM.mul(exact, -1))) < EM.length(EM.add(coarse, EM.mul(exact, -1))) * 0.26, "Boris gyro phase exhibits second-order convergence")

func parameters() -> void:
	var c := Config.defaults()
	c.source_mode = "Local boundary"
	check(Config.validate(c).is_empty(), "Default configuration validates")
	for name in Config.PLANETS:
		var p := Config.planet(c, name)
		check(Config.validate(p).is_empty(), name + " preset validates")
	check(Config.planet(c, "Venus").planet_b_t == 0.0 and Config.planet(c, "Mars").planet_b_t == 0.0, "Venus and Mars have no invented global intrinsic dipole")
	var f := Fields.new(c)
	var p1: float = f.wind(0).dynamic_pressure
	c.distance_au = 2.0
	check(near(f.wind(0).dynamic_pressure / p1, 0.25), "Distance changes density and dynamic pressure by inverse-square model")
	c = Config.defaults()
	c.source_mode = "Local boundary"
	f = Fields.new(c)
	var rm1: float = f.estimates(0).magnetopause_m
	c.density_1au_m3 *= 64
	check(near(f.estimates(0).magnetopause_m / rm1, 0.5, 0.002), "Pressure balance exhibits approximately P^-1/6 scaling")
	c = fixture()
	c.storm_enabled = true
	c.storm_start_s = 1
	c.storm_duration_s = 2
	f = Fields.new(c)
	var arrival: float = 1 + (0 - f.domain().xmin) / c.storm_speed_m_s
	check(not f.wind(arrival - 0.001).storm and f.wind(arrival + 0.001).storm and not f.wind(arrival + 2.001).storm, "CME slab propagates with a finite trailing edge")
	check(near(f.wind(arrival + 0.001).density / f.wind(0).density, c.storm_density_factor), "CME density enhancement is applied at arrival")
	c = Config.defaults()
	c.placement = "GEO orbit"
	f = Fields.new(c)
	var p0: PackedFloat64Array = f.satellite_position(0)
	var pquarter: PackedFloat64Array = f.satellite_position(TAU / sqrt(EM.G * c.mass_kg / pow(42164000, 3)) / 4)
	check(near(EM.length(p0), 42164000) and absf(pquarter[1]) > 42163000, "GEO uses geocentric distance and moves away from sunward axis")
	c.sat_distance_m = 1e9
	c.measurement_x_r = -100
	check(not Config.validate(c).is_empty(), "GEO gate validation uses actual orbital domain instead of inactive fixed distance")
	c.placement = "L1 region"
	check(Config.validate(c).is_empty(), "Valid upstream L1 measurement gate is accepted")
	c.dt_s = NAN
	check(not Config.validate(c).is_empty(), "Non-finite configuration is rejected")
	c = fixture()
	c.sat_distance_m = 1050
	check(not Config.validate(c).is_empty(), "Satellite overlapping planet is rejected")

func transport_and_measurement() -> void:
	var c := fixture()
	var engine := ParticleEngine.new(c, false)
	put_particle(engine, -1150, 0)
	check(engine.step(), "Field-free particle macro step succeeds")
	check(near(engine.particles[0].p[0], -1050) and engine.particles[0].p[2] == 0, "Field-free motion is exact and spatial z remains zero")
	check(engine.measured_tracers == 1 and engine.measured_number == 2e8, "Gate crossing counts macroparticle physical weight")
	check(near(engine.telemetry().particle_flux_m2_s, 5e5), "Flux uses gate area, one-meter depth and elapsed time")
	check(near(engine.telemetry().energy_flux_w_m2, 4.181554809225e-16), "Energy flux uses full kinetic energy and SI units")
	check(engine.step() and engine.impacts == 1 and engine.particles.is_empty(), "Absorbing surface catches a crossing segment")
	check(engine.measured_tracers == 1, "A tracer contributes at most one gate crossing")
	var pair := Simulation.new(c)
	for i in range(30):
		if not pair.step():
			check(false, "Zero-source paired steps remain stable")
	check(pair.off.snapshot() == pair.on.snapshot(), "Shield ON/OFF coincide when artificial moment is zero")
	check(is_nan(Simulation.new(c).reductions().particle_pct), "Zero baseline reports N/A rather than assigned effectiveness")
	c.sat_moment_am2 = 1e8
	var off := ParticleEngine.new(c, false)
	var on := ParticleEngine.new(c, true)
	put_particle(off, -5400, 0)
	put_particle(on, -5400, 0)
	check(off.step() and on.step(), "Finite artificial dipole integrates with adaptive substeps")
	check(absf(on.particles[0].v[2] - off.particles[0].v[2]) > 1.0, "Artificial field changes charged-particle trajectories without assigned shielding fraction")
	check(on.max_gyro_angle <= c.gyro_limit_rad * 1.001, "Adaptive substeps respect gyro-angle limit")
	c.sat_moment_am2 = 1e30
	c.max_substeps = 8
	var guarded := Simulation.new(c)
	var before: Dictionary = guarded.snapshot()
	check(not guarded.step() and not guarded.last_error.is_empty(), "Extreme field triggers an explicit numerical safeguard")
	check(guarded.snapshot() == before, "Failed ON branch rolls back the complete paired tick")
	c = fixture()
	c.radius_m = 1000
	c.domain_upstream_r = 3
	c.domain_downstream_r = 2
	c.sat_distance_m = 1200
	c.speed_m_s = 5e6
	c.dt_s = 10
	c.tracers = 2000
	var excessive := ParticleEngine.new(c, false)
	before = excessive.snapshot()
	check(not excessive.step() and excessive.snapshot() == before, "Extreme emission is rejected before unbounded allocation")
	var default_sim := Simulation.new()
	var stable := true
	for i in range(10):
		stable = default_sim.step() and stable
	check(stable, "Default Earth scenario completes initial numerical steps")

func data_and_replay() -> void:
	var c := fixture()
	var a := Simulation.new(c)
	var b := Simulation.new(c)
	for i in range(5):
		a.step()
		b.step()
	check(a.snapshot() == b.snapshot(), "Same seed and steps reproduce the complete paired state")
	a.start_recording()
	for i in range(20):
		a.step()
	a.recording = false
	check(a.frames.size() == 21, "Recording stores origin and actual completed-step states")
	var path := IO.directory().path_join("test-recording.json")
	check(IO.save_recording(path, a).is_empty(), "Recording JSON write succeeds")
	var data := IO.load_recording(path)
	check(not data.has("error"), "Recording JSON validates and loads")
	if not data.has("error"):
		b.reset(data.config)
		b.frames = data.frames
		b.seek(b.frames.size() - 1)
		check(b.snapshot() == a.snapshot(), "Full precision JSON roundtrip restores exact numerical state")
		b.resume_from_replay()
		a.step()
		b.step()
		check(b.snapshot() == a.snapshot(), "Recorded RNG and emission state reproduce subsequent integration")
		b.seek(0)
		b.running = true
		for i in range(4):
			b.tick(0.05)
		check(b.replay_index == 3, "Replay retains fractional display time and delivers 15 FPS at 20 render FPS")
	path = IO.directory().path_join("test-settings.json")
	check(IO.save_config(path, c).is_empty() and not IO.load_config(path).has("error"), "Simulation settings save/load roundtrip")
	var run := Simulation.new(c)
	put_particle(run.off, -1150, 0)
	put_particle(run.on, -1150, 0)
	run.step()
	var out := IO.export_run(run, "test-run")
	check(not out.has("error"), "CSV/JSON export succeeds")
	if not out.has("error"):
		var csv := FileAccess.open(out.csv, FileAccess.READ)
		var headings := csv.get_csv_line()
		var last := PackedStringArray()
		while not csv.eof_reached():
			var values := csv.get_csv_line()
			if values.size() == headings.size():
				last = values
		check(headings.has("particle_flux_m2_s") and headings.has("off_crossing_tracers") and headings.has("energy_pct"), "CSV includes units, matched control counts and separate energy reduction")
		check(near(last[headings.find("particle_flux_m2_s")].to_float(), 5e5), "CSV preserves an independently known flux value")
		var meta := IO.read_json(out.json)
		check(meta.model == "prescribed-field-2D3V-nonrelativistic" and meta.measurement.extrusion_depth_m == 1.0 and meta.has("final_state"), "JSON identifies model, boundary, units and complete final state")
	var sweep := Sweep.new()
	sweep.start(c, [5000.0, 6000.0], [0.0], 0.2)
	while sweep.active:
		sweep.tick()
	check(sweep.results.size() == 2 and sweep.error.is_empty(), "Sweep numerically executes both distance cells")
	var exported := sweep.export_results()
	check(not exported.has("error"), "Sweep exports numerical results and settings")

func ui() -> void:
	var scene := load("res://scenes/main.tscn") as PackedScene
	var main := scene.instantiate()
	root.add_child(main)
	await process_frame
	main.pending = fixture()
	main.sync_inputs()
	main.apply_settings()
	check(main.sim.config.radius_m == 1000 and main.sim.config.dt_s == 0.1, "UI applies numerical inputs atomically")
	main.inputs.speed_m_s.spin.value = 1.2
	main.apply_settings()
	check(main.sim.config.speed_m_s == 1200, "SpinBox signal changes applied physics parameter")
	main.pending.sat_moment_am2 = 1e13
	main.sync_inputs()
	var initial_b: float = main.inputs.equivalent_b.spin.value
	main.inputs.sat_radius_m.spin.value *= 2
	check(near(main.inputs.equivalent_b.spin.value, initial_b / 8.0, 0.001, 0.001), "Derived field input stays synchronized when source radius changes")
	main.custom_editor.text = '[{"x_m":1,"y_m":0,"radius_m":10,"moment_am2":0,"angle_deg":0,"elevation_deg":0}]'
	main.custom_dirty = true
	main.sync_inputs()
	check(main.custom_editor.text.contains('"x_m":1'), "Other input synchronization preserves uncommitted custom sources")
	main.custom_editor.text = "[]"
	main.pending.sat_moment_am2 = 0.0
	main.single_step()
	check(near(main.sim.on.time_s, 0.1), "UI single-step advances exactly one physics tick")
	var before: Dictionary = main.sim.snapshot()
	main.shield_check.button_pressed = false
	check(not main.sim.config.shield_on and main.sim.off.snapshot() == before.off and main.sim.on.snapshot() == before.on and main.sim.step_index == before.step_index, "Shield display toggle selects branch without modifying existing physics")
	before = main.sim.snapshot()
	main.view._process(0.01)
	var old_key: bool = main.view.cache_dirty
	main.view.center.x += 1
	main.view.invalidate()
	check(not old_key and main.view.cache_dirty, "Paused camera change invalidates field cache independently of simulation time")
	main.view._process(0.01)
	check(not main.view.cache_dirty and main.sim.snapshot() == before, "Visualization rebuild leaves numerical results unchanged")
	main.toggle_recording()
	main.single_step()
	main.toggle_recording()
	main.replay()
	check(main.sim.replay_index == 0 and main.sim.running, "UI recording and replay actions connect to live controller")
	main.sim.running = false
	main.sim.resume_from_replay()
	main.distances_input.text = "0.01"
	main.moments_input.text = "1"
	main.start_sweep()
	check(not main.sweep.active and not main.sim.busy, "Rejected sweep releases main simulation compute budget")
	main.queue_free()
	await process_frame

func run() -> void:
	equations()
	parameters()
	transport_and_measurement()
	data_and_replay()
	await ui()
	var report := {"passed": passed, "failed": failed, "godot": Engine.get_version_info().string, "model": "prescribed-field-2D3V", "checks": cases}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/validation"))
	IO.write_json("res://docs/validation/automated-results.json", report)
	print("VERIFICATION: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)
