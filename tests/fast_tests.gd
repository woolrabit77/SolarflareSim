extends SceneTree
## Fast regression suite for the single-engine simulator and the data recorder.
## Target: well under 30 s. Run: godot --headless --path <repo> --script res://tests/fast_tests.gd
const Config = preload("res://scripts/model/config.gd")
const Simulation = preload("res://scripts/controller/simulation.gd")
const Recorder = preload("res://scripts/shield/recorder.gd")
const IO = preload("res://scripts/controller/data_io.gd")
var passed: int = 0
var failed: int = 0

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, description: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: " + description)

## Small local-boundary box: particles fill the domain at once, so the satellite acts within seconds.
func fixture(shield_on: bool = true) -> Dictionary:
	var c := Config.defaults()
	c.source_mode = "Local boundary"
	c.start_at_arrival = false
	c.compute_backend = "Native CPU"
	c.substep_overflow = "retire"
	c.planet_field_enabled = false
	c.radius_m = 1.0e6
	c.mass_kg = 1e22
	c.sat_distance_m = 4.0e6
	c.sat_radius_m = 1.0e5
	c.sat_moment_am2 = 1e19
	c.imf_1au_t = 0.0
	c.speed_m_s = 4e5
	c.temperature_1au_k = 1e5
	c.domain_upstream_r = 8.0
	c.domain_downstream_r = 4.0
	c.domain_halfheight_r = 4.0
	c.measurement_x_r = -1.1
	c.measurement_halfheight_r = 2.0
	c.tracers = 60
	c.dt_s = 0.5
	c.shield_on = shield_on
	return c

func record(c: Dictionary, duration: float, interval: float, fast: bool, warmup: float = 0.0) -> Array:
	var sim := Simulation.new(c)
	var recorder := Recorder.new()
	var error := recorder.start(sim, duration, interval, warmup, fast)
	if not error.is_empty(): printerr("start: " + error)
	recorder.run_blocking(sim, fast)
	return [sim, recorder]

func rows_equal(a: Array, b: Array) -> bool:
	if a.size() != b.size(): return false
	for i in range(a.size()):
		for key in a[i]:
			var x: Variant = a[i][key]
			var y: Variant = b[i].get(key)
			if x is float and is_nan(x):
				if not (y is float and is_nan(y)): return false
			elif x != y: return false
	return true

func run() -> void:
	var started := Time.get_ticks_msec()
	# 1. single-engine stepping
	var sim := Simulation.new(fixture())
	check(sim.engine != null and sim.engine.shield, "one engine created with the configured satellite state")
	var count_before: int = sim.engine.particles.size()
	var ok := true
	for i in range(20): ok = sim.step() and ok
	check(ok and absf(sim.engine.time_s - 10.0) < 1e-9 and sim.step_index == 20, "20 single steps advance time by 20 dt")
	check(count_before > 0 and sim.engine.active_particle_count() > 0, "particles exist and stay active")
	check(not sim.current_row().has("particle_pct") and not sim.current_row().has("off_particle_flux_m2_s"), "no shielding-rate or OFF fields in rows")
	# 2. mid-run toggle
	var time_before: float = sim.engine.time_s
	var particles_before: int = sim.engine.active_particle_count()
	var steps_before: int = sim.step_index
	check(sim.set_shield(false).is_empty() and not sim.engine.shield and not sim.config.shield_on, "set_shield(false) switches the running engine")
	check(sim.engine.time_s == time_before and sim.engine.active_particle_count() == particles_before and sim.step_index == steps_before, "toggle keeps time, particles and step index")
	check(sim.live_events.size() == 1 and sim.live_events[0].shield_on == false and sim.live_events[0].step_index == steps_before and sim.live_events[0].time_s == time_before, "toggle appends {time_s, step_index, shield_on}")
	check(sim.step() and sim.set_shield(true).is_empty() and sim.engine.shield and sim.live_events.size() == 2, "satellite can be switched on again and stepping continues")
	# 3. ON differs from OFF, deterministic repeat
	var on_a := record(fixture(true), 30.0, 5.0, false)
	var on_b := record(fixture(true), 30.0, 5.0, false)
	var off := record(fixture(false), 30.0, 5.0, false)
	check(rows_equal(on_a[1].rows, on_b[1].rows), "same seed gives identical rows")
	check(not rows_equal(on_a[1].rows, off[1].rows), "satellite ON run differs from OFF run")
	# 4. failure rollback
	var hard := fixture(true)
	hard.sat_moment_am2 = 1e30
	hard.max_substeps = 8
	hard.substep_overflow = "error"
	var guarded := Simulation.new(hard)
	var snapshot: Dictionary = guarded.snapshot()
	check(not guarded.step() and not guarded.last_error.is_empty(), "extreme field makes a step fail")
	check(guarded.snapshot() == snapshot and guarded.step_index == 0, "failed step leaves the state as before")
	# 5. recorder stops at duration
	var result := record(fixture(), 20.0, 2.0, false)
	var recorder: RefCounted = result[1]
	var rows: Array = recorder.rows
	check(recorder.state == "done" and rows.size() == 11, "recorder stops itself with duration/interval + 1 rows (got %d)" % rows.size())
	var monotonic := true
	for i in range(1, rows.size()): monotonic = monotonic and rows[i].time_s > rows[i - 1].time_s
	check(monotonic and absf(rows.back().elapsed_s - 20.0) < 1e-6 and rows[0].elapsed_s == 0.0, "sample times increase and end at the duration")
	check(rows.back().d_number_crossed == rows.back().number_crossed - rows[rows.size() - 2].number_crossed, "interval channel is the difference of the cumulative one")
	check(not Recorder.new().start(result[0], 1.0, 0.3).is_empty() and not Recorder.new().start(result[0], 1.0, 2.0).is_empty(), "interval must be a multiple of dt and not exceed the duration")
	# warm-up and cancel
	var warm := record(fixture(), 4.0, 1.0, false, 3.0)
	check(warm[1].rows.size() == 5 and absf(warm[1].start_time_s - 3.0) < 1e-9, "warm-up runs before the first sample")
	var cancel_sim := Simulation.new(fixture())
	var canceller := Recorder.new()
	canceller.start(cancel_sim, 20.0, 1.0)
	canceller.advance(cancel_sim, 5000)
	canceller.cancel()
	canceller.advance(cancel_sim, 5000)
	check(canceller.state == "cancelled" and canceller.rows.size() < 21, "recording can be cancelled")
	# 6. fast mode equals live-stepped mode
	var fast := record(fixture(), 20.0, 2.0, true)
	var backend: String = fast[0].engine.accelerator.backend_label
	check(fast[1].state == "done" and rows_equal(fast[1].rows, rows), "fast (multi-step) rows equal live-stepped rows [%s]" % backend)
	# 7. toggle during a recording is stored as an event
	var toggled_sim := Simulation.new(fixture())
	var toggled := Recorder.new()
	toggled.start(toggled_sim, 10.0, 1.0)
	toggled.advance(toggled_sim, 1000000, false, 4.0)
	toggled_sim.set_shield(false)
	toggled.run_blocking(toggled_sim)
	check(toggled.state == "done" and toggled.events.size() == 1 and toggled.events[0].shield_on == false and toggled.rows.back().shield_on == false and toggled.rows[0].shield_on == true, "satellite toggle is stored as event and in rows")
	# 8. exports
	var dir := IO.directory()
	var base := dir.path_join("fast-test-" + str(Time.get_ticks_msec()))
	check(recorder.save_csv(base + ".csv").is_empty() and recorder.save_json(base + ".json").is_empty() and recorder.save_png(base + ".png").is_empty(), "CSV, JSON and PNG are written")
	var csv := Recorder.read_csv(base + ".csv")
	check(csv.rows.size() == rows.size() and csv.keys[0] == "time_s" and csv.units[0] == "s" and csv.keys.has("particle_flux_m2_s") and csv.units[csv.keys.find("particle_flux_m2_s")] == "m^-2 s^-1", "CSV has one row per sample and key/unit header")
	check(absf(csv.rows[5].time_s - rows[5].time_s) < 1e-12 and csv.rows[10].number_crossed == rows[10].number_crossed and csv.rows[3].shield_on == 1.0, "CSV values round-trip")
	var json := IO.read_json(base + ".json")
	check(json.get("schema") == "solar-wind-recording" and json.rows.size() == rows.size() and json.config.seed == 20261015 and json.has_all(["backend", "dt_s", "duration_s", "interval_s", "channels", "events"]) and absf(json.rows[10].time_s - rows[10].time_s) < 1e-9, "JSON has schema, config, metadata, channels and rows")
	var png := FileAccess.open(base + ".png", FileAccess.READ)
	check(png != null and png.get_length() > 1000, "PNG file is not empty")
	for ext in [".csv", ".json", ".png"]: DirAccess.remove_absolute(base + ext)
	# 9. every script still parses
	var broken := 0
	for folder in ["res://scripts/shield", "res://scripts/controller", "res://scripts/view", "res://scripts/ui", "res://scripts/model", "res://scripts/physics", "res://scripts/diagnostics"]:
		for file in DirAccess.get_files_at(folder):
			if file.ends_with(".gd") and load(folder.path_join(file)) == null:
				broken += 1
				printerr("FAIL: cannot load " + folder.path_join(file))
	check(broken == 0, "all scripts load")
	print("fast backend: ", backend, "; last cumulative flux ON/OFF: ", on_a[1].rows.back().particle_flux_m2_s, " / ", off[1].rows.back().particle_flux_m2_s)
	print("fast_tests wall time: %.1f s" % ((Time.get_ticks_msec() - started) / 1000.0))
	print("VERIFICATION: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)
