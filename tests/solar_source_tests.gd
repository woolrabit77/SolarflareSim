extends SceneTree
## Focused checks for the newly requested Sun-origin flow. Does not rerun prior QA.
const Config = preload("res://scripts/model/config.gd")
const Solar = preload("res://scripts/physics/solar_source.gd")
const Simulation = preload("res://scripts/controller/simulation.gd")
const Fields = preload("res://scripts/physics/fields.gd")
const IO = preload("res://scripts/controller/data_io.gd")
const Sweep = preload("res://scripts/controller/sweep.gd")
var passed: int = 0
var failed: int = 0
var cases: Array = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, name: String) -> void:
	cases.append({"name": name, "passed": ok})
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: " + name)

func near(a: float, b: float) -> bool:
	return absf(a-b) < 1e-7

func fixture() -> Dictionary:
	var c := Config.defaults()
	c.planet_b_t = 0.0
	c.sat_moment_am2 = 0.0
	c.imf_1au_t = 0.0
	c.temperature_1au_k = 1.0
	c.tracers = 16
	c.dt_s = 0.5
	# 2026-10-21: Config.defaults() now opens at first inlet arrival. These transit/clock
	# checks deliberately start at solar release, so opt out explicitly.
	c.start_at_arrival = false
	return c

func transport() -> void:
	var c := fixture()
	var sim := Simulation.new(c)
	var inlet: float = sim.on.fields.domain().xmin
	check(c.source_mode == "Solar launch" and sim.last_error.is_empty(), "Default starts at Sun and validates")
	check(sim.on.particles.is_empty() and sim.off.particles.is_empty(), "No prefilled local tracers before Sun-origin arrival")
	check(near(Solar.quiet_arrival(c),372255.42675) and near(Solar.quiet_arrival(c,inlet),371968.73175), "Independent Earth golden flight times use solar surface and actual inlet")
	var faster := c.duplicate(true)
	faster.speed_m_s *= 2.0
	check(near(Solar.quiet_arrival(faster)*2.0,Solar.quiet_arrival(c)), "Doubling terminal speed halves Sun-to-planet transit")
	var far := c.duplicate(true)
	far.distance_au = 2.0
	check(near(Solar.flight_distance(far)-Solar.flight_distance(c),149597870700.0), "Adding 1 AU adds exact SI path length")
	var wind: Dictionary = sim.on.fields.wind(0.0,inlet)
	check(not wind.present and wind.density == 0.0 and wind.dynamic_pressure == 0.0 and wind.b[0] == 0.0, "No upstream plasma or IMF ahead of solar front")
	check(is_nan(sim.on.telemetry().particle_flux_m2_s) and sim.on.telemetry().measurement_elapsed_s == 0.0, "No flux denominator before local measurement window")
	var rng_before: String = sim.on.snapshot().rng_state
	sim.tick(1.0)
	check(sim.on.time_s == 0.0, "Paused transit leaves source clock unchanged")
	sim.running = true
	sim.tick(0.25)
	check(near(sim.on.time_s,10800.0) and sim.step_index == 0 and sim.analytical_segments == 1, "Independent transit playback advances analytical time, not particle steps")
	check(sim.on.snapshot().rng_state == rng_before and sim.on.particles.is_empty() and sim.config.dt_s == 0.5, "Empty transport preserves RNG and numerical timestep")
	check(sim.advance_transit(1e9) and near(sim.on.time_s,371968.73175) and not sim.in_transit(), "Analytical transport clamps at exact first local inflow")
	check(sim.on.fields.wind(sim.on.time_s,inlet).present and sim.on.particles.is_empty(), "Local source activates at arrival before tracer sampling")
	var steps_ok := true
	for i in range(80):
		steps_ok = sim.step() and steps_ok
	check(steps_ok and not sim.on.particles.is_empty() and sim.on.injected_tracers > 0, "Arrival hands off to actual local particle integration and emission")
	check(sim.on.snapshot() == sim.off.snapshot(), "Sun-launched paired control stays identical with zero artificial field")
	check(near(sim.on.telemetry().measurement_elapsed_s,40.0) and sim.step_index == 80, "Flux clock excludes four-day flight and counts only local elapsed time")

func storms_and_compatibility() -> void:
	var c := fixture()
	c.storm_enabled = true
	var fields := Fields.new(c)
	var inlet: float = fields.domain().xmin
	var arrival := Solar.storm_arrival(c,inlet)
	check(near(Solar.first_arrival(c,inlet),arrival) and arrival < Solar.quiet_arrival(c,inlet), "Faster CME can be the first Sun-origin inflow")
	check(not fields.wind(arrival-0.001,inlet).present and fields.wind(arrival+0.001,inlet).storm and not fields.wind(arrival+c.storm_duration_s+0.001,inlet).present, "Sun-launched CME has causal leading edge and finite trailing edge")
	check(near(Solar.next_inflow(c,arrival+c.storm_duration_s+1.0,inlet),Solar.quiet_arrival(c,inlet)), "Empty gap after fast CME waits for the quiet front")
	var legacy := fixture()
	legacy.erase("source_mode")
	var old := Simulation.new(legacy)
	check(old.config.source_mode == "Local boundary" and not old.on.particles.is_empty() and not old.in_transit(), "Legacy settings retain populated local-boundary semantics")
	c = fixture()
	c.distance_au = 0.1
	c.domain_upstream_r = 1000.0
	c.radius_m = 1e9
	check(not Config.validate(c).is_empty(), "Reject local inlet beyond solar surface")

func recording_and_exports() -> void:
	var sim := Simulation.new(fixture())
	sim.start_recording()
	sim.advance_transit(3600.0)
	sim.advance_transit(sim.next_source_event())
	sim.step()
	sim.recording = false
	var path := IO.directory().path_join("solar-source-recording.json")
	var error := IO.save_recording(path,sim)
	var data := IO.load_recording(path)
	check(error.is_empty() and not data.has("error"), "Solar source recording saves and validates")
	if not data.has("error"):
		var restored := Simulation.new(data.config)
		restored.frames = data.frames
		restored.seek(data.frames.size()-1)
		check(restored.snapshot() == sim.snapshot() and restored.analytical_segments == 2, "Replay restores exact Sun-flight timestamps and separate segment count")
		restored.resume_from_replay()
		sim.step()
		restored.step()
		check(restored.snapshot() == sim.snapshot(), "Continuation after solar-flight recording is deterministic")
	var invalid := sim.snapshot()
	invalid.analytical_segments = {}
	check(not IO.validate_snapshot(invalid).is_empty(), "Malformed new segment counter is rejected before replay")
	var output := IO.export_run(sim,"solar-source-test")
	check(not output.has("error"), "Sun-origin run exports CSV and JSON")
	if not output.has("error"):
		var metadata := IO.read_json(output.json)
		var csv := FileAccess.open(output.csv,FileAccess.READ)
		var columns := csv.get_csv_line()
		check(metadata.solar_source.mode == "Solar launch" and near(metadata.measurement.window_start_s,371968.73175) and columns.has("measurement_elapsed_s") and columns.has("solar_arrival_s"), "Exports distinguish source flight and local measurement time")
	var sweep := Sweep.new()
	sweep.start(fixture(),[6.0*6371000.0],[0.0],1.0)
	while sweep.active:
		sweep.tick()
	check(sweep.error.is_empty() and sweep.results.size() == 1 and near(sweep.results[0].measurement_elapsed_s,1.0) and near(sweep.results[0].measurement_start_s,371968.73175), "Sweep measures its requested local window after Sun-to-inlet travel")

func ui() -> void:
	# 2026-10-21: the separate compact Sun strip (solar_view.compact) was retired; the
	# immersive shell draws Sun and planet on one continuous canvas (solar_view == view).
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	check(main.solar_view == main.view and main.view.visible, "Opening screen shows Sun and planet on one continuous canvas")
	main.pending.start_at_arrival = false
	main.sync_inputs()
	main.apply_settings()
	check(main.sim.on.time_s == 0.0 and main.sim.in_transit(), "Disabling arrival start reopens at solar-surface release")
	main.single_step()
	check(near(main.sim.on.time_s,3600.0) and main.sim.step_index == 0, "Sun-flight single-step advances one hour without fake particle steps")
	main.pending.source_mode = "Local boundary"
	main.sync_inputs()
	main.apply_settings()
	check(main.view.visible and main.solar_view == main.view and not main.sim.on.particles.is_empty(), "Applying legacy local mode keeps the continuous canvas with populated local boundary")
	main.pending.source_mode = "Solar launch"
	main.sync_inputs()
	main.apply_settings()
	main.sim.advance_transit(main.sim.next_source_event())
	main._process(0.0)
	check(main.view.visible and not main.sim.in_transit() and main.sim.on.particles.is_empty(), "First arrival keeps the continuous canvas before tracer sampling")
	main.queue_free()
	await process_frame

func run() -> void:
	transport()
	storms_and_compatibility()
	recording_and_exports()
	await ui()
	IO.write_json("res://docs/validation/solar-source-results.json",{"passed":passed,"failed":failed,"godot":Engine.get_version_info().string,"scope":"new Sun-origin transport and UI only; prior successful suite not repeated","checks":cases})
	print("VERIFICATION: %d passed, %d failed" % [passed,failed])
	quit(0 if failed == 0 else 1)
