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
const Experiments = preload("res://scripts/shield/experiments.gd")
const ShieldEffect = preload("res://scripts/shield/shield_effect.gd")
const ResultSummary = preload("res://scripts/shield/result_summary.gd")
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
	var ens_lines := FileAccess.get_file_as_string(ens_csv).split("\n")
	var ens_header_at := 0
	while ens_header_at < ens_lines.size() - 1 and ens_lines[ens_header_at].begins_with("#"): ens_header_at += 1
	var ens_header: String = ens_lines[ens_header_at]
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
	selection_tests(recorder, ensemble)

# ---------- measurement purposes, selected-channel export, result summary ----------

func synthetic_rows(count: int, values: Dictionary) -> Array:
	var out: Array = []
	for i in range(count):
		var row := {"time_s": 100.0 + 5.0 * i, "elapsed_s": 5.0 * i, "shield_on": true}
		for key in values:
			var v: Variant = values[key]
			row[key] = v.call(i) if v is Callable else v
		out.append(row)
	return out

## Rows of a schedule recording: every `segment` s the satellite switches, starting `start_on`; `value(on, t_in_segment)` gives the channel.
func effect_rows(segments: int, segment: float, start_on: bool, value: Callable, key: String = "zone_density_ratio_b") -> Array:
	var rows: Array = []
	var t := 0.0
	var step := 5.0
	while t <= segments * segment - step + 1e-6:
		var index := int(floor(t / segment + 1e-9))
		var on := start_on if index % 2 == 0 else not start_on
		rows.append({"elapsed_s": t, "shield_on": on, key: value.call(on, t - index * segment), "inflow_ratio": 0.0})
		t += step
	return rows

func effect_tests() -> void:
	check(ShieldEffect.sample_key("zone_density_ratio_b_ma") == "zone_density_ratio_b" and ShieldEffect.sample_key("inflow_ratio_cum") == "inflow_ratio" and ShieldEffect.sample_key("gate_flux_ratio_cum") == "gate_flux_ratio" and ShieldEffect.sample_key("inflow_ratio_relerr") == "", "the effect uses the per-sample form of smoothed and cumulative channels, never an uncertainty column")
	# OFF 2.0, ON 1.0; the first 60 s after each switch carry the old value (transient) and must be left out.
	var transient := func(on: bool, dt: float) -> float: return (1.0 if on else 2.0) if dt >= 60.0 else (2.0 if on else 1.0)
	var rows := effect_rows(4, 200.0, false, transient)
	var e := ShieldEffect.evaluate(rows, ["zone_density_ratio_b_ma"], 60.0)
	check(e.ok and e.key == "zone_density_ratio_b" and absf(e.percent + 50.0) < 1e-6 and e.significant and e.source == "recording" and e.skipped == 48 and ShieldEffect.headline(e).contains("50 % 감소"), "OFF/ON segments of one recording give -50 %% after leaving out the settling samples (%s)" % str(e.get("percent", e)))
	var raw := ShieldEffect.evaluate(rows, ["zone_density_ratio_b_ma"], 0.0)
	check(raw.ok and raw.percent > -50.0 + 5.0, "without the settling window the transient biases the effect (%.1f %%)" % raw.get("percent", NAN))
	var noisy := ShieldEffect.evaluate(effect_rows(2, 200.0, false, func(on: bool, dt: float) -> float: return 1.0 + (0.3 if int(dt / 5.0) % 2 == 0 else -0.3) + (0.01 if on else 0.0)), ["zone_density_ratio_b_ma"], 0.0)
	check(noisy.ok and not noisy.significant and ShieldEffect.headline(noisy).contains("불확도 안"), "a change smaller than twice its error is reported as within the uncertainty")
	var zero := ShieldEffect.evaluate(rows, ["inflow_ratio_ma", "zone_density_ratio_b_ma"], 60.0)
	check(zero.ok and zero.key == "zone_density_ratio_b", "a channel that is 0 with the satellite off is skipped for the next one")
	var only_on := effect_rows(1, 200.0, true, func(_on: bool, _dt: float) -> float: return 0.5)
	var lone := ShieldEffect.evaluate(only_on, ["zone_density_ratio_b_ma"], 60.0)
	check(not lone.ok and lone.reason == "one_state" and lone.state_on and ShieldEffect.headline(lone).contains("ON 구간만"), "a recording with one satellite state has no effect on its own")
	var baseline := effect_rows(1, 200.0, false, func(_on: bool, _dt: float) -> float: return 2.0)
	var pinned := ShieldEffect.evaluate(only_on, ["zone_density_ratio_b_ma"], 60.0, [{"name": "기준 1", "rows": only_on}, {"name": "기준 2", "rows": baseline}])
	check(pinned.ok and pinned.source == "baseline" and pinned.baseline == "기준 2" and absf(pinned.percent + 75.0) < 1e-6 and ShieldEffect.detail(pinned).contains("기준 2"), "a pinned recording with the other state is the baseline (-75 %%)")
	check(not ShieldEffect.evaluate([], [], 0.0).ok and ShieldEffect.headline({"ok": false, "reason": "empty"}).contains("기록을 시작"), "no rows, no effect")

func selection_tests(recorder: RefCounted, ensemble: Ensemble) -> void:
	var dir := IO.directory()
	# --- purposes ---
	var ids: Array = Experiments.ids()
	var order_free := Experiments.keys_of("zones")
	order_free.reverse()
	check(Experiments.SETS.size() == 7 and ids.size() == 7 and Experiments.unknown_keys().is_empty(), "seven measurement purposes and every key of them is a recorder channel %s" % str(Experiments.unknown_keys()))
	var matches_ok := true
	for id in ids: matches_ok = matches_ok and Experiments.matching(Experiments.keys_of(id)) == id
	var texts_ok := true
	for item in Experiments.SETS: texts_ok = texts_ok and not item.title.is_empty() and item.question.ends_with("?") and item.tip.ends_with(".") and item.keys.size() >= 3
	check(matches_ok and Experiments.matching(order_free) == "zones" and Experiments.matching(["active_tracers"]) == Experiments.CUSTOM and Experiments.matching([]) == Experiments.CUSTOM and texts_ok, "a selection equal to a purpose (any order) is that purpose, anything else is custom; every purpose has a title, question and tip")
	effect_tests()
	# --- recording hints ---
	var surface_keys := ["surface_flux_m2_s_ma"]
	var empty_hint: Array = Experiments.record_hints({"selected": surface_keys, "warmup_s": 400.0, "recommended_warmup_s": 100.0, "sim_time_s": 600.0, "planet_field_on": true, "impacts": 0})
	var hints_ok: bool = Experiments.record_hints({"selected": ["active_tracers"], "warmup_s": 0.0, "recommended_warmup_s": 100.0})[0].contains("0입니다")
	hints_ok = hints_ok and Experiments.record_hints({"selected": ["active_tracers"], "warmup_s": 40.0, "recommended_warmup_s": 100.0})[0].contains("짧습니다")
	hints_ok = hints_ok and Experiments.record_hints({"selected": ["active_tracers"], "warmup_s": 100.0, "recommended_warmup_s": 100.0}).is_empty()
	hints_ok = hints_ok and Experiments.record_hints({"selected": ["active_tracers"], "warmup_s": 0.0, "recommended_warmup_s": 100.0, "sim_time_s": 500.0}).is_empty()
	check(hints_ok and empty_hint.size() == 1 and empty_hint[0].contains("닿은 입자가 없습니다") and Experiments.record_hints({"selected": surface_keys, "warmup_s": 400.0, "recommended_warmup_s": 100.0, "planet_field_on": false, "impacts": 0}).is_empty(), "recording hints: warm-up 0 or shorter than recommended, surface channels with no impacts, nothing when all is fine")
	# --- which channels an export holds ---
	var picked: Array = Recorder.export_keys(["inflow_ratio_cum", "zone_density_ratio_a_ma"])
	check("inflow_ratio_cum_relerr" in picked and "zone_density_ratio_a_relerr" in picked and "zone_density_ratio_a_ma" in picked and picked.size() == 4 and Recorder.export_columns({}).size() == Recorder.CHANNELS.size() and Recorder.export_columns({"keys": ["active_tracers"]}) == ["active_tracers"], "export_keys adds the relative-error companion of each selected channel, in table order; no keys = every channel")
	# --- CSV / JSON of a subset ---
	var rows: Array = recorder.rows
	var base := dir.path_join("fast-subset-" + str(Time.get_ticks_msec()))
	var subset := {"keys": ["inflow_ratio_cum", "active_tracers"]}
	var wrote: Array = [recorder.export_csv(base + ".csv", subset), recorder.export_json(base + ".json", subset), recorder.export_csv(base + "-all.csv"), recorder.export_json(base + "-all.json")]
	var wrote_ok := true
	for item in wrote: wrote_ok = wrote_ok and not item.has("error")
	var sub_csv := Recorder.read_csv(base + ".csv")
	var all_csv := Recorder.read_csv(base + "-all.csv")
	var sub_text := FileAccess.get_file_as_string(base + ".csv")
	var sub_lines := sub_text.split("\n")
	var header_row := 0
	while header_row < sub_lines.size() and sub_lines[header_row].begins_with("#"): header_row += 1
	var commented: String = "\n".join(sub_csv.comments)
	check(wrote_ok and sub_csv.keys == ["time_s", "elapsed_s", "shield_on", "active_tracers", "inflow_ratio_cum", "inflow_ratio_cum_relerr"] and sub_csv.rows.size() == rows.size() and sub_lines[header_row].begins_with("time_s [s],elapsed_s [s],shield_on [1],active_tracers [1]"), "a CSV of selected channels has the time columns, the selected channels and their relative-error column only")
	check(all_csv.keys.size() == 3 + Recorder.CHANNELS.size() and all_csv.rows.size() == rows.size() and sub_csv.comments.size() > 6 and sub_text.begins_with("# ") and commented.contains("[열 설명]") and commented.contains("active_tracers | 활성 추적 입자 | 1 | 순간값 |") and commented.contains("inflow_ratio_cum_relerr |") and commented.contains("[결과 요약]"), "the CSV starts with '#' lines: a description of every column and the result summary; the all-channels file still loads (%d columns)" % all_csv.keys.size())
	var both_same := true
	for i in range(rows.size()): both_same = both_same and (sub_csv.rows[i].active_tracers == all_csv.rows[i].active_tracers) and (is_nan(sub_csv.rows[i].inflow_ratio_cum) == is_nan(all_csv.rows[i].inflow_ratio_cum)) and absf(sub_csv.rows[i].elapsed_s - all_csv.rows[i].elapsed_s) < 1e-9
	check(both_same, "the values of a subset file equal those of the full file")
	var sub_json := IO.read_json(base + ".json")
	var all_json := IO.read_json(base + "-all.json")
	var sub_loaded := Recorder.load_json(base + ".json")
	var all_loaded := Recorder.load_json(base + "-all.json")
	check(sub_json.channels.size() == 6 and sub_json.exported_channels == "selected" and all_json.exported_channels == "all" and not sub_json.rows[0].has("particle_flux_m2_s") and sub_json.rows[0].has("active_tracers") and sub_json.summary is Array and sub_json.summary.size() == 2 and sub_json.summary[0].has("verdict"), "a JSON of selected channels lists and writes only those channels and carries the result summary")
	var entry: Dictionary = sub_loaded.duplicate(); entry["color"] = Recorder.COMPARE_COLORS[0]
	var present: Array = Recorder.compare_series("active_tracers", rows, [entry], Color.WHITE)
	var absent: Array = Recorder.compare_series("particle_flux_m2_s", rows, [entry], Color.WHITE)
	check(not sub_loaded.has("error") and sub_loaded.rows.size() == rows.size() and sub_loaded.channels.size() == 6 and not all_loaded.has("error") and all_loaded.channels.size() == 3 + Recorder.CHANNELS.size() and present[1].points.size() == rows.size() and is_finite(present[1].points[3].y) and is_nan(absent[1].points[3].y), "a subset file still loads for the comparison; channels it lacks read as gaps")
	for suffix in [".csv", ".json", "-all.csv", "-all.json"]: DirAccess.remove_absolute(base + suffix)
	# --- ensemble export of a subset ---
	var ens_base := dir.path_join("fast-ens-subset-" + str(Time.get_ticks_msec()))
	var ens_options := {"keys": ["zone_density_ratio_a_ma"]}
	var ens_wrote: Array = [ensemble.save_csv(ens_base + ".csv", ens_options), ensemble.save_json(ens_base + ".json", true, ens_options), ensemble.save_json(ens_base + "-slim.json", false, ens_options)]
	var ens_csv := Recorder.read_csv(ens_base + ".csv")
	var ens_json := Recorder.load_json(ens_base + ".json")
	var ens_raw := IO.read_json(ens_base + ".json")
	var ens_ok := true
	for item in ens_wrote: ens_ok = ens_ok and not item.has("error")
	check(ens_ok and ens_csv.keys == ["time_s", "elapsed_s", "shield_on", "zone_density_ratio_a_relerr", "zone_density_ratio_a_relerr_std", "zone_density_ratio_a_ma", "zone_density_ratio_a_ma_std"] and ens_csv.comments.size() > 5 and "\n".join(ens_csv.comments).contains("zone_density_ratio_a_ma_std |"), "an ensemble CSV of selected channels has mean and _std columns for those channels and a description block")
	check(not ens_json.has("error") and ens_json.kind == "ensemble" and ens_json.n_runs == 4 and ens_json.channels.size() == 3 + 2 and ens_json.std_rows[5].has("zone_density_ratio_a_ma") and not ens_json.std_rows[5].has("active_tracers") and ens_raw.runs[0].rows[0].keys().size() == 5 and ens_raw.summary.size() == 1 and ens_raw.summary[0].runs == 4, "an ensemble JSON of selected channels writes only them (rows, std_rows and runs) plus an ensemble summary")
	for suffix in [".csv", ".json", "-slim.json"]: DirAccess.remove_absolute(ens_base + suffix)
	# --- result summary: verdicts, advice, uncertainty ---
	var steady := synthetic_rows(10, {"zone_density_ratio_a": 0.5, "zone_density_ratio_a_ma": 0.5, "zone_density_ratio_a_relerr": 0.05, "zone_tracers_a": 400.0})
	var good: Dictionary = ResultSummary.summarize(steady, ["zone_density_ratio_a_ma"])[0]
	var fair_rows := synthetic_rows(10, {"zone_density_ratio_a": 0.5, "zone_density_ratio_a_relerr": 0.5, "zone_tracers_a": 25.0})
	var fair: Dictionary = ResultSummary.summarize(fair_rows, ["zone_density_ratio_a"])[0]
	var weak_rows := synthetic_rows(10, {"zone_density_ratio_a": 0.5, "zone_density_ratio_a_relerr": 1.0, "zone_tracers_a": 4.0})
	var weak: Dictionary = ResultSummary.summarize(weak_rows, ["zone_density_ratio_a"])[0]
	check(good.verdict == "good" and good.verdict_text == "신뢰 가능" and absf(good.rel - 0.05 / sqrt(10.0)) < 1e-9 and good.tracers == 400.0 and absf(good.value - 0.5) < 1e-12 and good.advice.is_empty(), "summary: a mean of 10 samples with 5 percent Poisson error each is 신뢰 가능, with its tracer count")
	check(fair.verdict == "ref" and fair.verdict_text == "참고용" and fair.advice.contains("기록 시간") and weak.verdict == "poor" and weak.verdict_text == "표본 부족" and weak.advice.contains("약 10배") and weak.advice.contains("450"), "summary: 16 %% is 참고용, 32 %% is 표본 부족 and the advice names how much longer to record (%s)" % weak.advice)
	var dead_rows := synthetic_rows(8, {"surface_flux_m2_s": 0.0, "surface_flux_m2_s_ma": 0.0, "surface_flux_relerr": NAN, "impacts": 0.0, "d_impacts": 0.0})
	var dead: Dictionary = ResultSummary.summarize(dead_rows, ["surface_flux_m2_s_ma"])[0]
	var dead_gate: Dictionary = ResultSummary.summarize(synthetic_rows(8, {"crossing_tracers": 0.0, "particle_flux_m2_s": 0.0}), ["particle_flux_m2_s"])[0]
	check(dead.verdict == "poor" and dead.zero and dead.advice == ResultSummary.NO_SURFACE_ADVICE and dead_gate.verdict == "poor" and dead_gate.zero and not dead_gate.advice.contains("표면"), "summary: zero surface counts are 표본 부족 with the hint to use the zone density ratio; other zero channels do not mention the surface")
	var cumulative := synthetic_rows(6, {"inflow_ratio_cum": func(i): return 0.1 * float(i), "inflow_ratio_cum_relerr": func(i): return 0.5 - 0.08 * float(i), "impacts": func(i): return 10.0 * float(i)})
	var cum: Dictionary = ResultSummary.summarize(cumulative, ["inflow_ratio_cum"])[0]
	var counter: Dictionary = ResultSummary.summarize(cumulative, ["impacts"])[0]
	check(absf(cum.value - 0.5) < 1e-12 and absf(cum.rel - 0.1) < 1e-9 and cum.verdict == "good" and is_nan(cum.sd) and cum.tracers == 50.0 and counter.verdict == "na" and counter.verdict_text == "해당 없음", "summary: a cumulative channel is its final value with the final relative error; counters are not judged")
	var interval := synthetic_rows(9, {"d_crossing_tracers": func(i): return float(i % 3), "crossing_tracers": func(i): return 4.0 * float(i)})
	var counted: Dictionary = ResultSummary.summarize(interval, ["d_crossing_tracers"])[0]
	check(counted.n == 9 and absf(counted.value - 1.0) < 1e-12 and absf(counted.sd - 0.866025) < 1e-5 and is_finite(counted.rel) and counted.rel > 0.0, "summary: the value is the mean over the span, the spread the sample standard deviation, the uncertainty falls back to the samples")
	# --- zero is a result when the upstream reference sample is large enough ---
	var arrived := synthetic_rows(8, {"inflow_ratio_cum": 0.0, "impacts": 0.0, "injected_tracers": func(i): return 100.0 * float(i)})
	var none: Dictionary = ResultSummary.summarize(arrived, ["inflow_ratio_cum"])[0]
	check(none.verdict == "none" and none.verdict_text == "도달 없음" and none.zero and absf(none.upper_limit - 3.0 / 700.0) < 1e-12 and none.advice.contains("700개 중 도달 0개") and none.advice.contains("위성 OFF") and ResultSummary.uncertainty_text(none).begins_with("< "), "summary: nothing reached the planet among 700 upstream tracers is 도달 없음 with the 95 %% upper limit 3/N, not 표본 부족")
	var no_flux: Dictionary = ResultSummary.summarize(synthetic_rows(8, {"surface_flux_m2_s": 0.0, "surface_flux_m2_s_ma": 0.0, "injected_tracers": 300.0, "upstream_flux_ref_cum_m2_s": 1e12}), ["surface_flux_m2_s_ma"])[0]
	var no_zone: Dictionary = ResultSummary.summarize(synthetic_rows(8, {"zone_density_ratio_a": 0.0, "zone_tracers_a": 0.0, "injected_tracers": 150.0}), ["zone_density_ratio_a"])[0]
	var no_energy: Dictionary = ResultSummary.summarize(synthetic_rows(8, {"surface_energy_flux_w_m2": 0.0, "injected_tracers": 300.0}), ["surface_energy_flux_w_m2"])[0]
	var too_few: Dictionary = ResultSummary.summarize(synthetic_rows(8, {"inflow_ratio_cum": 0.0, "impacts": 0.0, "injected_tracers": 20.0}), ["inflow_ratio_cum"])[0]
	check(no_flux.verdict == "none" and absf(no_flux.upper_limit - 1e10) < 1.0 and no_zone.verdict == "none" and absf(no_zone.upper_limit - 0.02) < 1e-12 and no_energy.verdict == "none" and is_nan(no_energy.upper_limit) and not no_energy.advice.contains("상한"), "summary: the upper limit of a flux is 3/N x the upstream reference flux, of a density ratio 3/N; energies have none")
	check(too_few.verdict == "poor" and too_few.advice == ResultSummary.NO_SURFACE_ADVICE and ResultSummary.lines([none])[0].contains("| < ") and ResultSummary.to_json([none])[0].upper_limit == none.upper_limit, "summary: fewer than 30 upstream tracers stay 표본 부족; the upper limit is written in the text and JSON summary")
	var zero_runs: Array = []
	for r in range(4): zero_runs.append({"state": "done", "rows": synthetic_rows(6, {"inflow_ratio_cum": 0.0, "impacts": 0.0, "injected_tracers": 100.0})})
	var zero_mean := synthetic_rows(6, {"inflow_ratio_cum": 0.0, "impacts": 0.0, "injected_tracers": 100.0})
	var zero_ens: Dictionary = ResultSummary.summarize_ensemble({"rows": zero_mean, "std_rows": zero_mean, "runs": zero_runs, "n_ok": 4}, ["inflow_ratio_cum"])[0]
	check(zero_ens.verdict == "none" and absf(zero_ens.upper_limit - 3.0 / 400.0) < 1e-12 and zero_ens.advice.contains("400개 중"), "ensemble summary: all runs zero use the summed upstream reference sample")
	# --- ensemble summary: spread across the runs ---
	var run_values: Array = [10.0, 11.0, 9.0, 10.5, 9.5]
	var run_list: Array = []
	for v in run_values: run_list.append({"state": "done", "rows": synthetic_rows(6, {"zone_density_ratio_a": v, "zone_tracers_a": 100.0})})
	var mean_rows := synthetic_rows(6, {"zone_density_ratio_a": 10.0, "zone_tracers_a": 100.0})
	var ens_sum: Dictionary = ResultSummary.summarize_ensemble({"rows": mean_rows, "std_rows": mean_rows, "runs": run_list, "n_ok": 5}, ["zone_density_ratio_a"])[0]
	var sem: float = sqrt(0.625) / sqrt(5.0) / 10.0
	check(ens_sum.runs == 5 and absf(ens_sum.value - 10.0) < 1e-12 and absf(ens_sum.sd - sqrt(0.625)) < 1e-9 and absf(ens_sum.rel - sem) < 1e-9 and ens_sum.verdict == "good", "ensemble summary: SD across the runs, uncertainty = SD / sqrt(runs) / mean")
	var few_runs: Dictionary = ResultSummary.summarize_ensemble({"rows": mean_rows, "std_rows": mean_rows, "runs": run_list.slice(0, 1), "n_ok": 1}, ["zone_density_ratio_a"])[0]
	check(few_runs.runs == 1 and absf(few_runs.rel - 0.1) < 1e-9, "ensemble summary: one run has no spread, its uncertainty is the Poisson estimate 1/sqrt(100)")
	# --- summary of a real recording ---
	var real: Array = ResultSummary.summarize(rows, Recorder.DEFAULT_CHANNELS)
	var real_ok: bool = real.size() == 3
	for item in real: real_ok = real_ok and item.verdict in ["good", "ref", "poor", "na", "none"] and not item.verdict_text.is_empty() and item.n > 0 and not item.label.is_empty()
	var summary_lines: PackedStringArray = ResultSummary.lines(real)
	check(real_ok and summary_lines.size() == 3 and summary_lines[0].begins_with("zone_density_ratio_b_ma | ") and ResultSummary.to_json(real).size() == 3 and ResultSummary.percent_text(0.034) == "3.4 %" and ResultSummary.percent_text(0.5) == "50 %" and ResultSummary.percent_text(NAN) == "—", "the summary of a real recording covers each selected channel with a verdict, and is written as text and JSON")

