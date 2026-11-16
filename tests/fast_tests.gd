extends SceneTree
## Fast regression suite for the single-engine simulator and the data recorder.
## Target: well under 30 s. Run: godot --headless --path <repo> --script res://tests/fast_tests.gd
const Config = preload("res://scripts/model/config.gd")
const Simulation = preload("res://scripts/controller/simulation.gd")
const Recorder = preload("res://scripts/shield/recorder.gd")
const IO = preload("res://scripts/controller/data_io.gd")
const LabConfig = preload("res://scripts/shield/lab_config.gd")
const Scaling = preload("res://scripts/shield/scaling.gd")
const Schedule = preload("res://scripts/shield/schedule.gd")
const SafeIO = preload("res://scripts/shield/safe_io.gd")
const Ensemble = preload("res://scripts/shield/ensemble.gd")
const EM = preload("res://scripts/physics/em.gd")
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

func record(c: Dictionary, duration: float, interval: float, fast: bool, warmup: float = 0.0, options: Dictionary = {}) -> Array:
	var sim := Simulation.new(c)
	var recorder := Recorder.new()
	var error := recorder.start(sim, duration, interval, warmup, fast, options)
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
	extended_tests()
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

# ---------- channels, schedule, ensemble, robustness ----------

func column(rows: Array, key: String) -> Array:
	var out: Array = []
	for row in rows: out.append(float(row[key]))
	return out

## {finite, nonzero, median_relerr} of a channel (and its relerr channel when given).
func summary(rows: Array, key: String, relerr_key: String = "") -> Dictionary:
	var finite := 0
	var nonzero := 0
	var errors: Array = []
	for row in rows:
		var v: float = row[key]
		if is_finite(v):
			finite += 1
			if v != 0.0: nonzero += 1
		if not relerr_key.is_empty() and is_finite(row[relerr_key]): errors.append(row[relerr_key])
	errors.sort()
	return {"finite": finite, "nonzero": nonzero, "median_relerr": errors[errors.size() / 2] if not errors.is_empty() else NAN, "n": rows.size()}

func extended_tests() -> void:
	var dir := IO.directory()
	var recorder: RefCounted = Recorder.new()
	var probe_sim := Simulation.new(fixture())
	recorder.start(probe_sim, 4.0, 1.0)
	recorder.run_blocking(probe_sim)
	# --- channel table ---
	var keys: Dictionary = {}
	var complete := true
	var intervals_smoothed := true
	for item in Recorder.CHANNELS:
		keys[item.key] = true
		complete = complete and item.has_all(["key", "label", "unit", "kind", "desc", "more_is_exposure", "group", "role", "default"]) and not item.label.is_empty() and item.desc.ends_with(".") and item.kind in ["state", "cumulative", "interval"] and item.more_is_exposure is bool
		if item.kind == "interval" and item.role != "uncertainty" and item.role != "smoothed": intervals_smoothed = intervals_smoothed and Recorder.channel(item.key + "_ma").role == "smoothed"
	var defaults_ok := true
	for key in Recorder.DEFAULT_CHANNELS: defaults_ok = defaults_ok and keys.has(key) and Recorder.channel(key).default
	check(complete and keys.size() == Recorder.CHANNELS.size() and intervals_smoothed and defaults_ok, "every channel has key, label, unit, kind, description, exposure flag; keys unique; every per-interval channel has a _ma version (%d channels)" % keys.size())
	# --- default recording: readable curves ---
	var lab := LabConfig.prepare(Config.wind_preset(Config.defaults(), "Quiet"))
	var advice := Recorder.recommend(lab)
	var started := Time.get_ticks_msec()
	var defaults := record(lab, 600.0, 5.0, true, advice.warmup_s, {"smooth_window": advice.smooth_window})
	var default_rows: Array = defaults[1].rows
	var zone_b := summary(default_rows, "zone_density_ratio_b", "zone_density_ratio_b_relerr")
	var zone_b_ma := summary(default_rows, "zone_density_ratio_b_ma")
	var reference := summary(default_rows.slice(1), "upstream_flux_ref_m2_s", "upstream_flux_ref_relerr")
	var reference_ma := summary(default_rows.slice(1), "upstream_flux_ref_m2_s_ma")
	var wind_flux: float = defaults[0].engine.telemetry().density_m3 * lab.speed_m_s
	var mean_ref := 0.0
	for row in default_rows.slice(1): mean_ref += row.upstream_flux_ref_m2_s / 120.0
	print("default recording (Quiet, Earth dipole, %d x %.0f Rp box, %d tracers, warm-up %.0f s, window %d): %d rows in %.1f s; near-planet density B: %d/%d samples non-zero, median relative error %.3f; upstream reference: %d/%d finite, median relative error %.3f, mean %s vs n*u %s; surface precipitation: %d impacts" % [int(lab.domain_upstream_r + lab.domain_downstream_r), 2.0 * lab.domain_halfheight_r, lab.tracers, advice.warmup_s, advice.smooth_window, default_rows.size(), (Time.get_ticks_msec() - started) / 1000.0, zone_b.nonzero, zone_b.n, zone_b.median_relerr, reference.finite, reference.n, reference.median_relerr, String.num_scientific(mean_ref), String.num_scientific(wind_flux), default_rows.back().impacts])
	check(defaults[1].state == "done" and default_rows.size() == 121 and zone_b.finite == 121 and zone_b.nonzero >= 115 and zone_b.median_relerr <= 0.2, "default recording: near-planet density curve is non-zero in >= 95 %% of samples (%d/121) with median relative error <= 20 %% (%.3f)" % [zone_b.nonzero, zone_b.median_relerr])
	check(reference.finite == 120 and reference.nonzero == 120 and reference.median_relerr <= 0.4 and absf(mean_ref / wind_flux - 1.0) < 0.05, "default recording: upstream reference flux is finite and non-zero in every sample, mean within 5 %% of n*u (%.3f)" % (mean_ref / wind_flux))
	var jitter_raw := 0.0
	var jitter_ma := 0.0
	for i in range(30, default_rows.size()):
		jitter_raw += absf(default_rows[i].zone_density_ratio_b - default_rows[i - 1].zone_density_ratio_b)
		jitter_ma += absf(default_rows[i].zone_density_ratio_b_ma - default_rows[i - 1].zone_density_ratio_b_ma)
	check(zone_b_ma.finite == 121 and jitter_ma < 0.5 * jitter_raw and summary(default_rows, "inflow_ratio").finite == 120, "default recording: the moving average halves sample-to-sample scatter (%.3f -> %.3f)" % [jitter_raw, jitter_ma])
	# --- precipitation without the planet's own field: dense impacts, consistent decomposition ---
	var bare := Config.wind_preset(Config.defaults(), "Quiet")
	bare.planet_field_enabled = false
	bare = LabConfig.prepare(bare)
	var bare_run := record(bare, 600.0, 5.0, true, 270.0, {"smooth_window": 12})
	var b_rows: Array = bare_run[1].rows
	var last: Dictionary = b_rows.back()
	var consistent := true
	var split_ok := true
	var energy_ok := true
	for row in b_rows.slice(1):
		consistent = consistent and absf((row.surface_flux_lat_low_m2_s + row.surface_flux_lat_mid_m2_s + row.surface_flux_lat_high_m2_s) / 3.0 - row.surface_flux_m2_s) <= 1e-9 * maxf(row.surface_flux_m2_s, 1.0)
		split_ok = split_ok and absf((row.surface_flux_day_m2_s + row.surface_flux_night_m2_s) / 2.0 - row.surface_flux_m2_s) <= 1e-9 * maxf(row.surface_flux_m2_s, 1.0) and row.surface_flux_night_m2_s <= row.surface_flux_day_m2_s + 1e-9
		if row.d_impacts > 0.0:
			split_ok = split_ok and absf(row.surface_flux_relerr - 1.0 / sqrt(row.d_impacts)) < 1e-12
			energy_ok = energy_ok and absf(row.surface_mean_energy_ev * EM.QE * row.surface_flux_m2_s / row.surface_energy_flux_w_m2 - 1.0) < 1e-9
	check(consistent and split_ok and energy_ok, "precipitation channels agree: latitude bands and day/night add up to the total, relative error = 1/sqrt(N), mean energy = energy flux / particle flux")
	check(last.impacts >= 20 and last.inflow_ratio_cum > 0.5 and last.inflow_ratio_cum < 1.6 and last.inflow_ratio_cum_relerr < 0.3 and last.surface_flux_cum_relerr < 0.3, "planet without its field: unshielded inflow ratio is ~1 with bounded error (%.2f +- %.0f %%, %d impacts)" % [last.inflow_ratio_cum, 100.0 * last.inflow_ratio_cum_relerr, last.impacts])
	print("planet field off: cumulative inflow ratio %.2f (rel. error %.2f), %d impacts, %d/%d samples with impacts; zone-A density ratio %.2f" % [last.inflow_ratio_cum, last.inflow_ratio_cum_relerr, last.impacts, summary(b_rows, "surface_flux_m2_s").nonzero, 120, last.zone_density_ratio_a])
	# --- moving average and uncertainty on synthetic data ---
	var averaged := Recorder.moving_average([1.0, 2.0, 3.0, NAN, 5.0, 7.0], 3)
	check(averaged[0] == 1.0 and averaged[1] == 1.5 and averaged[2] == 2.0 and averaged[3] == 2.5 and averaged[4] == 4.0 and averaged[5] == 6.0 and is_nan(Recorder.moving_average([NAN, NAN], 2)[1]) and Recorder.moving_average([4.0, 8.0], 1)[1] == 8.0, "moving average: trailing window, NaN skipped, window 1 is the identity")
	var synthetic: Array = []
	for i in range(6): synthetic.append({"elapsed_s": float(i), "d_impacts": float(i % 3), "interval_particle_flux_m2_s": 10.0 * i})
	Recorder.add_smoothing(synthetic, 2)
	check(synthetic[3].d_impacts_ma == 1.0 and synthetic[5].d_impacts_ma == 1.5 and synthetic[5].interval_particle_flux_m2_s_ma == 45.0 and synthetic[0].d_impacts_ma == 0.0, "add_smoothing fills the _ma columns of arbitrary rows")
	check(Recorder._rel(4.0) == 0.5 and is_nan(Recorder._rel(0.0)) and Recorder.uncertainty_key("surface_flux_m2_s_ma") == "surface_flux_relerr" and Recorder.uncertainty_key("zone_density_ratio_b") == "zone_density_ratio_b_relerr" and Recorder.smoothed_key("inflow_ratio") == "inflow_ratio_ma", "Poisson relative error 1/sqrt(N), channel -> uncertainty/smoothed key lookup")
	var live_ma := true
	for i in range(1, b_rows.size()):
		var window_values := Recorder.moving_average(column(b_rows.slice(maxi(i - 11, 0), i + 1), "surface_flux_m2_s"), 12)
		var expected: float = window_values[window_values.size() - 1] if i > 1 else NAN
		if i > 1: live_ma = live_ma and absf(b_rows[i].surface_flux_m2_s_ma - expected) <= 1e-9 * maxf(absf(expected), 1.0)
	check(live_ma, "recorded _ma columns equal moving_average over the last 12 samples")
	# --- schedule: exact step boundaries, equal in live and fast mode, JSON round trip ---
	var plan := [{"elapsed_s": 0.0, "shield_on": false}, {"elapsed_s": 10.2, "set": {"shield_on": true}}, {"elapsed_s": 17.3, "shield_on": false}]
	var options := {"schedule": plan, "smooth_window": 3}
	var sched_live := record(fixture(true), 30.0, 5.0, false, 0.0, options)
	var sched_fast := record(fixture(true), 30.0, 5.0, true, 0.0, options)
	var sl: Array = sched_live[1].events
	var steps_ok: bool = sl.size() == 3 and absf(sl[0].elapsed_s) < 1e-9 and absf(sl[1].elapsed_s - 10.0) < 1e-9 and absf(sl[2].elapsed_s - 17.5) < 1e-9 and sl[1].step_index - sl[0].step_index == 20 and sl[2].step_index - sl[0].step_index == 35 and sl[1].shield_on and not sl[2].shield_on and sl[1].source == "schedule" and absf(sl[1].requested_s - 10.2) < 1e-12
	check(sched_live[1].state == "done" and steps_ok, "scheduled events act on the nearest step boundary (10.2 -> 10.0 s, 17.3 -> 17.5 s) and are logged with the requested time")
	var plan_log: Array = sched_live[1].schedule_copy()
	check(plan_log.size() == 3 and plan_log[1].applied and absf(plan_log[1].actual_s - 10.0) < 1e-9 and absf(plan_log[2].actual_s - 17.5) < 1e-9 and plan_log[0].changed and plan_log[1].elapsed_s == 10.2, "schedule_copy reports requested and actual times and what was applied")
	var pattern: Array = []
	for row in sched_live[1].rows: pattern.append(1 if row.shield_on else 0)
	check(pattern == [0, 0, 0, 1, 0, 0, 0], "rows show the satellite state of the interval they close (event at a sample time acts after that sample): %s" % str(pattern))
	check(sched_fast[1].state == "done" and rows_equal(sched_live[1].rows, sched_fast[1].rows) and sched_fast[1].events == sched_live[1].events and sched_fast[1].schedule_copy() == plan_log, "live-stepped and fast mode give identical rows, events and schedule log (%s)" % sched_fast[0].engine.accelerator.backend_label)
	var other := record(fixture(true), 30.0, 5.0, true)
	check(not rows_equal(other[1].rows, sched_fast[1].rows), "a schedule changes the physics (rows differ from the unscheduled run)")
	var sched_path := dir.path_join("fast-schedule-%d.json" % Time.get_ticks_msec())
	check(sched_fast[1].save_json(sched_path).is_empty(), "schedule recording JSON written")
	var restored := Recorder.load_json(sched_path)
	DirAccess.remove_absolute(sched_path)
	check(not restored.has("error") and restored.kind == "recording" and restored.minor == 1 and restored.schedule.size() == 3 and restored.schedule[1].set == {"shield_on": true} and absf(restored.schedule[2].actual_s - 17.5) < 1e-9 and restored.events.size() == 3 and restored.events[1].source == "schedule" and restored.settings.smooth_window == 3 and not restored.start_shield_on, "load_json restores schedule, events and recorder settings")
	var protocol := Schedule.off_on(10.0, 20.0, 2)
	var proto_rec := record(fixture(true), Schedule.off_on_duration(10.0, 20.0, 2), 5.0, true, 0.0, {"schedule": protocol})
	var proto_pattern: Array = []
	for row in proto_rec[1].rows: proto_pattern.append(1 if row.shield_on else 0)
	check(protocol.size() == 4 and protocol[1].elapsed_s == 10.0 and protocol[2].elapsed_s == 30.0 and protocol[3].elapsed_s == 40.0 and proto_rec[1].events.size() == 4 and proto_rec[1].rows[0].shield_on == false and proto_rec[1].rows.back().shield_on == true, "protocol builder OFF 10 s / ON 20 s x2: events at 0, 10, 30, 40 s (first state needs no switch); rows %s" % str(proto_pattern))
	var starts_on := fixture(true)
	var no_change := record(starts_on, 10.0, 5.0, false, 0.0, {"schedule": [{"elapsed_s": 5.0, "shield_on": true}]})
	check(no_change[1].events.is_empty() and no_change[1].schedule_copy()[0].applied and not no_change[1].schedule_copy()[0].changed, "an event that does not change the state is applied but not logged as a switch")
	var bad_a := Recorder.new().start(Simulation.new(fixture()), 10.0, 5.0, 0.0, false, {"schedule": [{"elapsed_s": 10.0, "shield_on": true}]})
	var bad_b := Recorder.new().start(Simulation.new(fixture()), 10.0, 5.0, 0.0, false, {"schedule": [{"elapsed_s": 1.0, "set": {"sat_moment_am2": 1.0}}]})
	var bad_c := Recorder.new().start(Simulation.new(fixture()), 10.0, 5.0, 0.0, false, {"bogus": 1})
	var bad_d := Recorder.new().start(Simulation.new(fixture()), 10.0, 5.0, 0.0, false, {"schedule": [{"elapsed_s": -1.0, "shield_on": true}]})
	check(not bad_a.is_empty() and not bad_b.is_empty() and not bad_c.is_empty() and not bad_d.is_empty(), "invalid schedules and options are refused with a message (%s | %s)" % [bad_a, bad_b])
	# manual toggle during a live recording next to a schedule keeps both, in order
	var mixed_sim := Simulation.new(fixture())
	var mixed := Recorder.new()
	mixed.start(mixed_sim, 20.0, 1.0, 0.0, false, {"schedule": [{"elapsed_s": 10.0, "shield_on": false}]})
	mixed.advance(mixed_sim, 1000000, false, 4.0)
	mixed_sim.set_shield(false)
	mixed_sim.set_shield(true)
	mixed.run_blocking(mixed_sim)
	check(mixed.state == "done" and mixed.events.size() == 3 and mixed.events[0].source == "manual" and mixed.events[1].source == "manual" and mixed.events[2].source == "schedule" and absf(mixed.events[2].elapsed_s - 10.0) < 1e-9, "manual toggles and scheduled events are logged together in time order")
	# --- gate fraction and decimated accessors ---
	var wide := record(fixture(true), 20.0, 2.0, true, 0.0, {"gate_fraction": 1.0})
	var narrow := record(fixture(true), 20.0, 2.0, true)
	var box_height_r: float = wide[0].engine.fields.domain().height / wide[0].config.radius_m
	check(absf(wide[1].config.measurement_halfheight_r - box_height_r) < 1e-9 and wide[1].rows.back().crossing_tracers >= narrow[1].rows.back().crossing_tracers and wide[1].rows.back().crossing_tracers > 0 and wide[1].settings.gate_fraction == 1.0 and narrow[1].config.measurement_halfheight_r == 2.0, "gate_fraction 1 spans the full box height (%d vs %d crossing tracers)" % [wide[1].rows.back().crossing_tracers, narrow[1].rows.back().crossing_tracers])
	var many: Array = defaults[1].rows_decimated(10)
	check(many.size() == 10 and many[0] == default_rows[0] and many.back() == default_rows.back() and defaults[1].rows_decimated(1000).size() == 121 and defaults[1].status().rows == 121 and defaults[1].status().state == "done" and defaults[1].last_row() == default_rows.back(), "rows_decimated keeps first and last row; status() is consistent")
	# --- error state keeps rows ---
	var hard := fixture(false)
	hard.sat_moment_am2 = 1e30
	hard.max_substeps = 8
	hard.substep_overflow = "error"
	var failing := record(hard, 20.0, 1.0, true, 0.0, {"schedule": [{"elapsed_s": 3.0, "shield_on": true}]})
	var failed_recorder: RefCounted = failing[1]
	check(failed_recorder.state == "error" and not failed_recorder.error.is_empty() and failed_recorder.rows.size() >= 3 and failed_recorder.rows.size() < 21 and failed_recorder.wall_s > 0.0, "a failing step ends the recording in the error state with the engine message and the rows so far (%d rows: %s)" % [failed_recorder.rows.size(), failed_recorder.error])
	var failed_path := dir.path_join("fast-failed-%d.json" % Time.get_ticks_msec())
	var failed_export: Dictionary = failed_recorder.export_json(failed_path)
	var failed_loaded := Recorder.load_json(failed_path)
	DirAccess.remove_absolute(failed_path)
	check(not failed_export.has("error") and failed_loaded.state == "error" and failed_loaded.rows.size() == failed_recorder.rows.size(), "rows of a failed recording are exportable and load back with state 'error'")
	var aborted := Recorder.new()
	var abort_sim := Simulation.new(fixture())
	aborted.start(abort_sim, 10.0, 1.0)
	aborted.abort("worker died")
	check(aborted.state == "error" and aborted.error == "worker died" and aborted.rows.size() == 1, "abort() ends an active recording as an error and keeps its rows")
	# --- atomic export ---
	var target := dir.path_join("fast-atomic-%d.txt" % Time.get_ticks_msec())
	var first_write := SafeIO.write_text(target, "old")
	var broken_write := SafeIO.write_with(target, func(temp: String) -> String:
		var f := FileAccess.open(temp, FileAccess.WRITE)
		f.store_string("partial")
		f.close()
		return "simulated failure")
	check(first_write.has("path") and broken_write.has("error") and FileAccess.get_file_as_string(target) == "old" and not FileAccess.file_exists(SafeIO.temp_path(target)), "a failed write keeps the previous file and leaves no temporary file")
	var replaced := SafeIO.write_text(target, "new")
	check(not replaced.has("error") and FileAccess.get_file_as_string(target) == "new" and not FileAccess.file_exists(SafeIO.temp_path(target)), "a successful write replaces the file atomically")
	DirAccess.remove_absolute(target)
	var nowhere: Dictionary = recorder.export_csv(dir.path_join("no-such-folder-%d" % Time.get_ticks_msec()).path_join("x.csv"))
	var empty_export: Dictionary = Recorder.new().export_json(dir.path_join("never.json"))
	check(nowhere.has("error") and empty_export.has("error") and not recorder.save_csv(dir.path_join("no-such-folder-x").path_join("y.csv")).is_empty(), "unwritable paths and empty recordings give explicit {error} results")
	var leftovers := 0
	for file in DirAccess.get_files_at(dir): if file.contains(SafeIO.TEMP_TAG): leftovers += 1
	check(leftovers == 0, "no temporary files are left in the export directory")
	var nan_path := dir.path_join("fast-nan-%d.csv" % Time.get_ticks_msec())
	var nan_ok: bool = defaults[1].save_csv(nan_path).is_empty()
	var nan_text := FileAccess.get_file_as_string(nan_path)
	DirAccess.remove_absolute(nan_path)
	var bad_cell := false
	for line in nan_text.split("
"):
		for cell in line.split(","): bad_cell = bad_cell or cell in ["nan", "inf", "-inf", "NaN", "Infinity", "-nan"]
	check(nan_ok and not bad_cell, "non-finite values are empty CSV cells (null in JSON), never nan/inf text")
	# --- old (schema 1, minor 0) recording still loads ---
	var old_path := dir.path_join("fast-old-%d.json" % Time.get_ticks_msec())
	var old_channels: Array = [{"key": "time_s"}, {"key": "elapsed_s"}, {"key": "shield_on"}]
	for key in Recorder.LEGACY_KEYS: old_channels.append({"key": key, "label": key, "unit": "1", "kind": "state"})
	var old_rows: Array = []
	for i in range(4): old_rows.append({"time_s": 100.0 + i, "elapsed_s": float(i), "shield_on": true, "particle_flux_m2_s": 1e9 * i, "interval_particle_flux_m2_s": null if i == 0 else 2e9, "impacts": i, "active_tracers": 10})
	IO.write_json(old_path, {"schema": "solar-wind-recording", "version": 1, "state": "done", "dt_s": 0.5, "duration_s": 3.0, "interval_s": 1.0, "warmup_s": 0.0, "config": {}, "channels": old_channels, "events": [{"elapsed_s": 2.0, "shield_on": false}], "rows": old_rows})
	var old := Recorder.load_json(old_path)
	DirAccess.remove_absolute(old_path)
	var old_series: Array = Recorder.series_for("inflow_ratio", old.rows, Color.WHITE)
	check(not old.has("error") and old.rows.size() == 4 and old.minor == 0 and old.schedule.is_empty() and old.events.size() == 1 and old.events[0].source == "manual" and is_nan(old.rows[0].interval_particle_flux_m2_s) and old_series[0].points.size() == 4 and is_nan(old_series[0].points[1].y), "a schema-1 recording without the new channels, schedule or settings still loads; new channels read as gaps")
	# --- ensemble ---
	var ens_options := {"smooth_window": 3, "schedule": [{"elapsed_s": 6.0, "shield_on": false}]}
	var ensemble := Ensemble.new()
	var ens_started := Time.get_ticks_msec()
	var ens_error := ensemble.run_blocking(fixture(true), 4, 20.0, 2.0, 0.0, ens_options)
	var ens_wall := Time.get_ticks_msec() - ens_started
	var ens: Dictionary = ensemble.result
	var singles: Array = []
	for i in range(4):
		var cfg := fixture(true)
		cfg.seed = fixture().seed + i
		singles.append(record(cfg, 20.0, 2.0, true, 0.0, ens_options)[1].rows)
	var runs_equal: bool = ens_error.is_empty() and ens.n_ok == 4 and ens.runs.size() == 4 and ens.seeds == [20261015, 20261016, 20261017, 20261018]
	for i in range(4): runs_equal = runs_equal and rows_equal(ens.runs[i].rows, singles[i])
	check(runs_equal and ensemble.state == "done" and ens.sample_count == 11 and ens.rows.size() == 11 and ens.partial == false, "ensemble of 4 seeds: every run equals a stand-alone fast recording with that seed (%d ms, concurrency %d)" % [ens_wall, ens.concurrency])
	var stats_ok := true
	var spread_seen := false
	for key in ["particle_flux_m2_s", "zone_density_ratio_a", "d_crossing_tracers", "zone_density_ratio_a_ma"]:
		for i in [2, 5, 10]:
			var values: Array = []
			for r in range(4): values.append(float(singles[r][i][key]))
			var mean := 0.0
			for v in values: mean += v / 4.0
			var variance := 0.0
			for v in values: variance += (v - mean) * (v - mean) / 3.0
			var low: float = values.min()
			var high: float = values.max()
			stats_ok = stats_ok and absf(ens.rows[i][key] - mean) <= 1e-12 * maxf(absf(mean), 1.0) and absf(ens.std_rows[i][key] - sqrt(variance)) <= 1e-9 * maxf(sqrt(variance), 1.0) and absf(ens.sem_rows[i][key] - sqrt(variance) / 2.0) <= 1e-9 * maxf(sqrt(variance), 1.0) and ens.min_rows[i][key] == low and ens.max_rows[i][key] == high
			spread_seen = spread_seen or sqrt(variance) > 0.0
	check(stats_ok and spread_seen and ens.rows[10].shield_on == false and ens.rows[0].shield_on == true and is_nan(ens.std_rows[0].interval_particle_flux_m2_s), "ensemble mean/std/sem/min/max match the individual runs (std with n-1; NaN where undefined)")
	var again := Ensemble.new()
	again.run_blocking(fixture(true), 4, 20.0, 2.0, 0.0, ens_options.merged({"concurrency": 1}))
	check(again.state == "done" and again.result.concurrency == 1 and rows_equal(again.result.rows, ens.rows) and rows_equal(again.result.std_rows, ens.std_rows), "ensemble is deterministic and independent of the concurrency")
	var ens_json := dir.path_join("fast-ensemble-%d.json" % Time.get_ticks_msec())
	var ens_csv := dir.path_join("fast-ensemble-%d.csv" % Time.get_ticks_msec())
	var ens_slim := dir.path_join("fast-ensemble-slim-%d.json" % Time.get_ticks_msec())
	var saved_all := ensemble.save_json(ens_json)
	var saved_slim := ensemble.save_json(ens_slim, false)
	var saved_csv := ensemble.save_csv(ens_csv)
	var loaded_ens := Ensemble.load_json(ens_json)
	var slim_json := IO.read_json(ens_slim)
	var full_json := IO.read_json(ens_json)
	var ens_header := FileAccess.get_file_as_string(ens_csv).split("\n")[0]
	var ens_csv_rows := Recorder.read_csv(ens_csv)
	for path in [ens_json, ens_csv, ens_slim]: DirAccess.remove_absolute(path)
	check(not saved_all.has("error") and not saved_slim.has("error") and not saved_csv.has("error") and full_json.runs.size() == 4 and not slim_json.has("runs") and saved_slim.bytes < saved_all.bytes and full_json.schema == "solar-wind-ensemble", "ensemble JSON (with or without the individual runs) and CSV are written")
	check(not loaded_ens.has("error") and loaded_ens.kind == "ensemble" and loaded_ens.n_runs == 4 and loaded_ens.seeds.size() == 4 and loaded_ens.rows.size() == 11 and loaded_ens.std_rows.size() == 11 and absf(loaded_ens.rows[5].zone_density_ratio_a - ens.rows[5].zone_density_ratio_a) < 1e-9 and absf(loaded_ens.std_rows[5].zone_density_ratio_a - ens.std_rows[5].zone_density_ratio_a) < 1e-9 and loaded_ens.events.size() == ens.events.size() and loaded_ens.schedule.size() == 1, "an ensemble file loads like a recording: rows = means, std_rows = band")
	var loaded_entry: Dictionary = loaded_ens.duplicate(); loaded_entry["color"] = Recorder.COMPARE_COLORS[0]
	var band: Array = Recorder.compare_series("zone_density_ratio_a", [], [loaded_entry], Color.WHITE)
	check(band.size() == 1 and band[0].points.size() == 11 and band[0].points[5].has("lo") and band[0].points[5].hi >= band[0].points[5].y, "a loaded ensemble is drawn as mean with a mean +- std band")
	check(ens_csv_rows.keys.has("zone_density_ratio_a") and ens_csv_rows.keys.has("zone_density_ratio_a_std") and ens_csv_rows.rows.size() == 11 and absf(ens_csv_rows.rows[5].zone_density_ratio_a - ens.rows[5].zone_density_ratio_a) < 1e-9 and ens_header.begins_with("time_s [s],elapsed_s [s],shield_on [1]"), "ensemble CSV has mean and _std columns")
	# cancellation
	var long_ensemble := Ensemble.new()
	var long_error := long_ensemble.start(fixture(true), 4, 50000.0, 5.0, 0.0, {})
	OS.delay_msec(150)
	var progress_running := long_ensemble.progress()
	var cancel_started := Time.get_ticks_msec()
	long_ensemble.cancel()
	long_ensemble.wait()
	check(long_error.is_empty() and long_ensemble.state == "cancelled" and long_ensemble.result.is_empty() and progress_running < 0.5 and Time.get_ticks_msec() - cancel_started < 3000, "an ensemble can be cancelled while running (stopped in %d ms)" % (Time.get_ticks_msec() - cancel_started))
	var refused := Ensemble.new()
	check(not refused.start(fixture(), 0, 10.0, 1.0).is_empty() and not refused.start(fixture(), 2, 10.0, 0.3).is_empty() and not refused.start(fixture(), 2, 10.0, 1.0, 0.0, {"bogus": 1}).is_empty() and refused.state == "idle", "invalid ensemble arguments are refused before anything starts")
	var failing_ensemble := Ensemble.new()
	var failing_message := failing_ensemble.run_blocking(hard, 2, 20.0, 1.0, 0.0, {"schedule": [{"elapsed_s": 3.0, "shield_on": true}]})
	check(failing_ensemble.state == "error" and not failing_message.is_empty() and failing_ensemble.result.failed.size() == 2 and failing_ensemble.result.n_ok == 0, "an ensemble whose runs all fail reports the error and the failed seeds")

