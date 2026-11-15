extends SceneTree
## Fast regression suite for the single-engine simulator and the data recorder.
## Target: well under 30 s. Run: godot --headless --path <repo> --script res://tests/fast_tests.gd
const Config = preload("res://scripts/model/config.gd")
const Simulation = preload("res://scripts/controller/simulation.gd")
const Recorder = preload("res://scripts/shield/recorder.gd")
const IO = preload("res://scripts/controller/data_io.gd")
const LabConfig = preload("res://scripts/shield/lab_config.gd")
const Scaling = preload("res://scripts/shield/scaling.gd")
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
	# 4b. with the lab's "retire" policy a particle that leaves the nonrelativistic
	# model (v > 0.1 c near a field null in extreme wind) is retired; the run goes on.
	var extreme := LabConfig.prepare(Config.wind_preset(Config.defaults(), "Extreme"))
	var limit_fast := record(extreme, 130.0, 10.0, true)
	var limit_live := record(extreme, 130.0, 10.0, false)
	check(limit_fast[1].state == "done" and limit_live[1].state == "done" and limit_fast[1].error.is_empty(), "extreme wind recording finishes instead of stopping at the validity limit (%s)" % limit_fast[1].error)
	check(limit_fast[0].engine.overflow_retired > 0 and rows_equal(limit_fast[1].rows, limit_live[1].rows), "validity-limit particles are counted as retired, fast and live rows agree")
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
	# 8b. old configs with keys of the removed boundary model still load and run as the superposed model
	var legacy := fixture(true)
	legacy.merge({"field_model": "confined", "reconnection_entry": "literature", "shadow_pressure_enabled": true, "pressure_probe_enabled": true, "pressure_probe_x_m": -1.0e6, "pressure_probe_halfheight_m": 1.0e6, "planet_effective_pressure_pa": 1e-9, "measurement_kind": "planet_exposure"}, true)
	var migrated := Config.migrate(legacy)
	var dropped := true
	for key in Config.REMOVED_KEYS: dropped = dropped and not migrated.has(key)
	check(dropped and migrated.measurement_kind == "gate" and Config.validate(migrated).is_empty(), "migrate drops the removed boundary-model keys and the config validates")
	var legacy_run := record(legacy, 30.0, 5.0, false)
	check(legacy_run[1].state == "done" and rows_equal(legacy_run[1].rows, on_a[1].rows), "an old confined config runs exactly as the plain superposed model")
	check(legacy_run[0].config.get("field_model") == null and not legacy_run[0].engine.fields.has_method("boundary_length_scale"), "no boundary model is left in the running engine")
	# 8c. automatic injection box
	var lab := Config.wind_preset(Config.defaults(), "Quiet")
	lab.planet_field_enabled = true
	lab.sat_distance_m = 12.0 * lab.radius_m
	var box := LabConfig.auto_box(LabConfig.prepare(lab))
	var wind := Scaling.upstream(lab)
	var expected_planet: float = pow(lab.planet_b_t * lab.planet_b_t / (2.0 * 1.25663706212e-6 * wind.dynamic_pressure_pa), 1.0 / 6.0)
	check(absf(box.planet_influence_r / expected_planet - 1.0) < 1e-9 and expected_planet > 7.0 and expected_planet < 10.0, "planet influence radius r = R (B^2/(2 mu0 P))^(1/6) = %.2f Rp" % expected_planet)
	var prepared := LabConfig.prepare(lab)
	var extent: float = maxf(box.planet_influence_r, box.satellite_influence_r)
	check(prepared.domain_halfheight_r >= 2.5 * extent - 1e-9 and prepared.domain_downstream_r >= 2.0 * extent - 1e-9, "auto half-height >= 2.5x and downstream >= 2x the influence extent (%.1f / %.1f Rp for %.1f Rp)" % [prepared.domain_halfheight_r, prepared.domain_downstream_r, extent])
	check(prepared.domain_upstream_r >= 12.0 + box.satellite_influence_r + 4.0 - 1e-9 and prepared.domain_upstream_r >= 1.5 * box.planet_influence_r, "auto upstream length contains the satellite, its influence region and a margin")
	check(prepared.tracers >= 16 and prepared.tracers <= 2000 and Config.validate(prepared).is_empty() and LabConfig.prepare(prepared) == prepared, "auto tracers are in range, the config validates and prepare() is idempotent")
	var forced := lab.duplicate(true)
	forced.merge({"box_halfheight_override_r": 30.0, "box_upstream_override_r": 25.0, "box_downstream_override_r": 9.0, "box_tracers_override": 77}, true)
	var forced_prepared := LabConfig.prepare(forced)
	check(forced_prepared.domain_halfheight_r == 30.0 and forced_prepared.domain_upstream_r == 25.0 and forced_prepared.domain_downstream_r == 9.0 and forced_prepared.tracers == 77 and Config.validate(forced_prepared).is_empty(), "box overrides replace the automatic values")
	var off_config := Config.wind_preset(Config.defaults(), "Quiet")
	off_config.planet_field_enabled = false
	var off_planet := LabConfig.prepare(off_config)
	check(Scaling.influence(off_planet).planet_m == off_planet.radius_m, "without a planet field only the planet body counts")
	# 8d. particles are injected across the full half-height and the population stays below the cap
	var weak := Config.wind_preset(lab, "Quiet")
	weak.sat_distance_m = 235.0 * weak.radius_m
	var widest := 0
	for candidate in [lab, weak]:
		var run_config := LabConfig.prepare(candidate)
		var long_sim := Simulation.new(run_config)
		long_sim.set_batch_mode(true)
		var low := INF
		var high := -INF
		var peak := 0
		var half: float = run_config.domain_halfheight_r * run_config.radius_m
		var guard_steps := 0
		while guard_steps < 1600 and long_sim.engine.time_s < INF:
			if long_sim.in_transit(): long_sim.advance_transit(long_sim.next_source_event()); continue
			if long_sim.step_batch(64).has("error"): break
			guard_steps += 64
			long_sim.engine.flush_batch_particles()
			peak = maxi(peak, long_sim.engine.active_particle_count())
			for particle in long_sim.engine.particles:
				low = minf(low, particle.source_y_m); high = maxf(high, particle.source_y_m)
		widest = maxi(widest, peak)
		check(low >= -half and high <= half and (candidate != lab or (low < -0.85 * half and high > 0.85 * half)), "injected y spans the box: %.2f .. %.2f of +-%.2f Rp (sat %.0f Rp)" % [low / run_config.radius_m, high / run_config.radius_m, run_config.domain_halfheight_r, run_config.sat_distance_m / run_config.radius_m])
		check(peak <= LabConfig.population_bound(run_config) and peak < 10000, "population %d stays under 3x tracers (%d) and the 10000 cap" % [peak, run_config.tracers])
	print("auto box (quiet, planet ON, 12 Rp): halfheight %.1f upstream %.1f downstream %.1f Rp, tracers %d; peak population %d" % [prepared.domain_halfheight_r, prepared.domain_upstream_r, prepared.domain_downstream_r, prepared.tracers, widest])
	# 8e. exported recordings load back (comparison)
	var rt_path := IO.directory().path_join("fast-roundtrip-" + str(Time.get_ticks_msec()) + ".json")
	check(toggled.save_json(rt_path).is_empty(), "round-trip fixture JSON written")
	var rt := Recorder.load_json(rt_path)
	check(not rt.has("error") and rt.rows.size() == toggled.rows.size() and rt.sample_count == toggled.rows.size() and rt.events.size() == 1 and rt.events[0].shield_on == false and absf(rt.events[0].elapsed_s - toggled.events[0].elapsed_s) < 1e-9, "load_json keeps rows and the satellite event")
	check(rt.channels.has("particle_flux_m2_s") and rt.channels.has("elapsed_s") and rt.name.begins_with("fast-roundtrip-") and absf(rt.interval_s - 1.0) < 1e-12 and absf(rt.duration_s - 10.0) < 1e-12 and rt.start_shield_on == true, "load_json keeps channels, name, duration, interval and the initial satellite state")
	var values_ok := true
	for i in range(rt.rows.size()):
		for item in Recorder.CHANNELS:
			var original: float = toggled.rows[i][item.key]
			var loaded_value: float = rt.rows[i][item.key]
			values_ok = values_ok and ((is_nan(original) and is_nan(loaded_value)) or absf(original - loaded_value) <= 1e-9 * maxf(absf(original), 1.0))
	check(values_ok and is_nan(rt.rows[0].interval_particle_flux_m2_s) and rt.rows.back().shield_on == false and rt.rows[0].shield_on == true, "load_json round-trips every channel value; null cells become NaN; shield_on stays boolean")
	check(Recorder.satellite_summary(rt).contains("ON → OFF") and Recorder.config_diff(rt.config, rt.config) == "현재 설정과 동일", "satellite and config-difference labels")
	var other: Dictionary = rt.config.duplicate(true)
	other.sat_moment_am2 = 3e19
	other.sat_distance_m = 8.0e6
	var diff := Recorder.config_diff(other, rt.config)
	check(diff.contains("m=") and diff.contains("거리 8") and not diff.contains("태양풍"), "config_diff names the changed moment and distance only (%s)" % diff)
	var bad_dir := IO.directory()
	var bad_cases := {
		"wrong-schema": {"schema": "something-else", "version": 1, "channels": [{"key": "elapsed_s"}, {"key": "particle_flux_m2_s"}], "rows": [{"elapsed_s": 0.0}]},
		"wrong-version": {"schema": "solar-wind-recording", "version": 2, "channels": [{"key": "elapsed_s"}, {"key": "particle_flux_m2_s"}], "rows": [{"elapsed_s": 0.0}]},
		"no-channels": {"schema": "solar-wind-recording", "version": 1, "rows": [{"elapsed_s": 0.0, "particle_flux_m2_s": 1.0}]},
		"no-time-channel": {"schema": "solar-wind-recording", "version": 1, "channels": [{"key": "particle_flux_m2_s"}], "rows": [{"particle_flux_m2_s": 1.0}]},
		"unknown-channels": {"schema": "solar-wind-recording", "version": 1, "channels": [{"key": "elapsed_s"}, {"key": "bogus"}], "rows": [{"elapsed_s": 0.0}]},
		"no-rows": {"schema": "solar-wind-recording", "version": 1, "channels": [{"key": "elapsed_s"}, {"key": "particle_flux_m2_s"}], "rows": []},
	}
	var rejected := true
	var messages: PackedStringArray = []
	for name in bad_cases:
		var path: String = bad_dir.path_join("fast-bad-%s-%d.json" % [name, Time.get_ticks_msec()])
		IO.write_json(path, bad_cases[name])
		var result_bad := Recorder.load_json(path)
		rejected = rejected and result_bad.has("error") and not str(result_bad.error).is_empty() and not result_bad.has("rows")
		messages.append(str(result_bad.get("error", "?")))
		DirAccess.remove_absolute(path)
	var garbage := bad_dir.path_join("fast-garbage-%d.json" % Time.get_ticks_msec())
	var garbage_file := FileAccess.open(garbage, FileAccess.WRITE); garbage_file.store_string("{ not json"); garbage_file.close()
	rejected = rejected and Recorder.load_json(garbage).has("error") and Recorder.load_json(bad_dir.path_join("missing-%d.json" % Time.get_ticks_msec())).has("error")
	DirAccess.remove_absolute(garbage)
	check(rejected, "load_json rejects wrong schema/version, missing channel list or time channel, unknown channels, empty rows, bad JSON and missing files")
	print("load_json errors: ", " | ".join(messages))
	var gap_path := bad_dir.path_join("fast-gaps-%d.json" % Time.get_ticks_msec())
	IO.write_json(gap_path, {"schema": "solar-wind-recording", "version": 1, "channels": [{"key": "elapsed_s"}, {"key": "particle_flux_m2_s"}], "rows": [{"elapsed_s": 0.0, "particle_flux_m2_s": 1.0}, {"elapsed_s": 1.0, "particle_flux_m2_s": null}, {"elapsed_s": null, "particle_flux_m2_s": 5.0}, {"elapsed_s": 3.0, "particle_flux_m2_s": 3.0}]})
	var gaps := Recorder.load_json(gap_path)
	DirAccess.remove_absolute(gap_path)
	check(not gaps.has("error") and gaps.rows.size() == 3 and is_nan(gaps.rows[1].particle_flux_m2_s), "null values become gaps and a row without a time is dropped")
	# series assembly for the comparison
	var entry_a: Dictionary = rt.duplicate(); entry_a["color"] = Recorder.COMPARE_COLORS[0]
	var entry_b: Dictionary = gaps.duplicate(); entry_b["color"] = Recorder.COMPARE_COLORS[1]; entry_b["name"] = "빈틈"
	var none: Array = Recorder.compare_series("particle_flux_m2_s", toggled.rows, [], Color.WHITE)
	var both: Array = Recorder.compare_series("particle_flux_m2_s", toggled.rows, [entry_a, entry_b], Color.WHITE)
	var only_loaded: Array = Recorder.compare_series("particle_flux_m2_s", [], [entry_a, entry_b], Color.WHITE)
	check(none.size() == 1 and both.size() == 3 and only_loaded.size() == 2 and both[0].name == "현재 기록" and both[2].name == "빈틈" and both[1].color != both[2].color, "series: current + each loaded recording, loaded alone works")
	check(Recorder.compare_markers(toggled.events_copy(), [entry_a]).size() == 2 and Recorder.compare_markers([], []).is_empty(), "satellite markers: current plus loaded")
	var gap_charts: Control = Recorder.make_chart("particle_flux_m2_s", toggled.rows, toggled.events_copy(), Color.WHITE, [entry_a, entry_b])
	check(gap_charts.series.size() == 3, "chart gets one series per recording")
	gap_charts.free()
	DirAccess.remove_absolute(rt_path)
	# 9. every script still parses
	var broken := 0
	for folder in ["res://scripts/shield", "res://scripts/controller", "res://scripts/view", "res://scripts/ui", "res://scripts/model", "res://scripts/physics", "res://scripts/diagnostics"]:
		if not DirAccess.dir_exists_absolute(folder): continue
		for file in DirAccess.get_files_at(folder):
			if file.ends_with(".gd") and load(folder.path_join(file)) == null:
				broken += 1
				printerr("FAIL: cannot load " + folder.path_join(file))
	check(broken == 0, "all scripts load")
	print("fast backend: ", backend, "; last cumulative flux ON/OFF: ", on_a[1].rows.back().particle_flux_m2_s, " / ", off[1].rows.back().particle_flux_m2_s)
	print("fast_tests wall time: %.1f s" % ((Time.get_ticks_msec() - started) / 1000.0))
	print("VERIFICATION: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)
