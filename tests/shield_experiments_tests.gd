extends SceneTree
## Synthetic straight trajectories test the public engine's accounting, not
## the physical realism of the resulting magnetosphere.
const Config = preload("res://scripts/model/config.gd")
const ParticleEngine = preload("res://scripts/physics/particle_engine.gd")
const EM = preload("res://scripts/physics/em.gd")
const Simulation = preload("res://scripts/controller/simulation.gd")
const IO = preload("res://scripts/controller/data_io.gd")
const Fields = preload("res://scripts/physics/fields.gd")
const Confined = preload("res://scripts/shield/confined_field.gd")
const CurvedFit = preload("res://scripts/shield/curved_shield_fit.gd")
const EntryAssessment = preload("res://scripts/shield/entry_assessment.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const Shadow = preload("res://scripts/shield/shadow_pressure.gd")
const Scaling = preload("res://scripts/shield/scaling.gd")
var passed := 0
var failed := 0

func _initialize() -> void: run.call_deferred()

func check(value: bool, name: String) -> void:
	if value:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: " + name)

func fixture(backend: String) -> RefCounted:
	var c := Config.defaults()
	c.source_mode = "Local boundary"
	c.field_model = "confined"
	c.measurement_kind = "planet_exposure"
	c.compute_backend = backend
	c.satellite_enabled = false
	c.tracers = 0 # Only the two controlled test particles are present.
	c.dt_s = 10.0
	c.max_substeps = 8192
	var engine := ParticleEngine.new(c, false)
	var r0: float = engine.fields.confinement.planet_r0[0]
	var velocity := EM.vec(12e6, 0, 0)
	for test in [[0.0, 2.0], [2.0, 3.0]]:
		engine.particles.append({"id": engine.particles.size(), "born_time_s": 0.0, "p": EM.vec(-r0 - 0.6 * c.radius_m, test[0] * c.radius_m), "v": velocity.duplicate(), "initial_v": velocity.duplicate(), "mass": EM.MP, "charge": 0.0, "weight": test[1], "kind": "Protons", "measured": false})
	return engine

func physical_fixture(backend: String, geometry: String, reconnection: bool = false) -> RefCounted:
	var c := Config.defaults()
	c.source_mode = "Local boundary"
	c.field_model = "confined"
	c.compute_backend = backend
	c.tracers = 0
	c.dt_s = 0.01
	c.planet_angle_deg = 37.0
	c.planet_elevation_deg = 21.0
	c.sat_distance_m = 12.0 * c.radius_m
	c.sat_moment_am2 = 1e20
	c.sat_angle_deg = 76.0
	c.sat_elevation_deg = 22.0
	c.custom_sources = [{"x_m": 10000.0, "y_m": 20000.0, "radius_m": 100000.0, "moment_am2": 1e20, "angle_deg": 76.0, "elevation_deg": 22.0}]
	c.planet_field_enabled = geometry == "Planet"
	if reconnection:
		c.reconnection_entry = "literature"
		c.imf_angle_deg = -90.0
	c.satellite_enabled = geometry != "Planet"
	c.geometry = "Dipole" if geometry == "Planet" else geometry
	var engine := ParticleEngine.new(c, true)
	var radius: float = engine.fields.confinement.planet_r0[0] if geometry == "Planet" else engine.fields.confinement.satellite_r0[0]
	var origin: float = 0.0 if geometry == "Planet" else -c.sat_distance_m
	var velocity := EM.vec(3e5, 1000.0, 3000.0)
	engine.particles.append({"id": 0, "born_time_s": 0.0, "p": EM.vec(origin - 0.9 * radius), "v": velocity.duplicate(), "initial_v": velocity.duplicate(), "mass": EM.MP, "charge": EM.QE, "weight": 1.0, "kind": "Protons", "measured": true})
	return engine

func same_trajectory(a: RefCounted, b: RefCounted) -> bool:
	if a.particles.size() != 1 or b.particles.size() != 1: return false
	for key in ["p", "v"]:
		for i in range(3):
			var first: float = a.particles[0][key][i]
			var second: float = b.particles[0][key][i]
			if absf(first - second) > 1e-5 + absf(first) * 1e-11: return false
	return true

func pressure_fixture(backend: String) -> RefCounted:
	var c := Config.defaults()
	c.source_mode = "Local boundary"; c.compute_backend = backend
	c.planet_field_enabled = false; c.satellite_enabled = false; c.imf_1au_t = 0.0
	c.tracers = 0; c.dt_s = 1.0
	c.pressure_probe_enabled = true; c.pressure_probe_x_m = -2.0 * c.radius_m; c.pressure_probe_halfheight_m = c.radius_m
	var engine := ParticleEngine.new(c, false)
	var velocity := EM.vec(1e6, 0, 0)
	engine.particles.append({"id": 0, "born_time_s": 0.0, "p": EM.vec(-2.1 * c.radius_m), "v": velocity.duplicate(), "initial_v": velocity.duplicate(), "mass": EM.MP, "charge": 0.0, "weight": 3.0, "kind": "Protons", "measured": false})
	return engine

func run() -> void:
	var scripted := fixture("GDScript")
	var native := fixture("Native CPU")
	check(scripted.step(), "scripted controlled trajectories finish")
	check(native.step(), "native controlled trajectories finish")
	var a: Dictionary = scripted.entry_summary()
	var b: Dictionary = native.entry_summary()
	check(a.exposure_tracers == 2 and is_equal_approx(a.exposure_weight, 5.0), "first exposure crossings retain particle weights")
	check(a.shell_tracers == 1 and is_equal_approx(a.shell_weight, 2.0) and is_equal_approx(a.ratio, 0.4), "entry ratio is shell weight divided by exposure weight")
	check(a.regions.low_day.count == 1 and a.regions.low_day.weight == 2.0, "magnetic latitude and day sector classify the shell crossing")
	check(a.events[0].boundary_theta_deg != null and a.events[0].boundary_bn_ratio != null and a.events[0].boundary_vz_fraction == 0.0, "first boundary position and normal field are attached to each entry")
	check(b.exposure_tracers == a.exposure_tracers and b.shell_tracers == a.shell_tracers and is_equal_approx(b.ratio, a.ratio) and absf(b.events[0].boundary_bn_ratio - a.events[0].boundary_bn_ratio) < 1e-9, "native and GDScript entry measurements agree")
	var gpu := fixture("CUDA GPU")
	var gpu_ok: bool = gpu.step()
	if gpu_ok:
		var g: Dictionary = gpu.entry_summary()
		check(gpu.accelerator.backend_label.contains("CUDA GPU") and g.exposure_tracers == a.exposure_tracers and g.shell_tracers == a.shell_tracers and is_equal_approx(g.ratio, a.ratio) and absf(g.events[0].boundary_bn_ratio - a.events[0].boundary_bn_ratio) < 1e-9, "CUDA and GDScript entry measurements agree")
	else:
		print("CUDA measurement parity unverified: ", gpu.last_error)
	var state: Dictionary = scripted.snapshot()
	scripted.start_measurement(scripted.time_s)
	check(scripted.entry_summary().shell_tracers == 0, "new measurement window clears entry counters")
	scripted.restore(state)
	check(scripted.entry_summary() == a, "snapshot restores entry events and weighted totals")
	var sim := Simulation.new()
	sim.config = scripted.config.duplicate(true)
	sim.initial_config = sim.config.duplicate(true)
	sim.off = scripted
	sim.on = native
	sim.history = []
	var exported: Dictionary = IO.export_run(sim, "shield-entry-test")
	var saved: Dictionary = IO.read_json(exported.json) if not exported.has("error") else {}
	var event_csv := FileAccess.open(exported.get("entry_csv", ""), FileAccess.READ)
	if event_csv != null:
		var header := event_csv.get_csv_line()
		var first := event_csv.get_csv_line()
		check(header.has("boundary_theta_deg") and first[0] == "OFF", "entry CSV contains the boundary crossing for each branch")
	else:
		check(false, "entry CSV is created")
	check(saved.get("magnetosphere_entry", {}).get("off", {}).get("shell_tracers", 0) == 1, "JSON export preserves the entry summary")
	for geometry in ["Planet", "Dipole", "Multipole", "Custom"]:
		var reference := physical_fixture("GDScript", geometry)
		var reference_ok: bool = reference.step()
		for backend in ["Native CPU", "CUDA GPU"]:
			var comparison := physical_fixture(backend, geometry)
			check(reference_ok and comparison.step() and same_trajectory(reference, comparison), geometry + " curved field trajectory parity: " + backend)
	var c := Config.defaults()
	c.source_mode = "Local boundary"
	c.field_model = "confined"
	var fields := Fields.new(c)
	var model := Confined.new(c)
	var r0: float = model.planet_r0[0]
	check(Confined.quiet_planet_radius(c) == r0, "planning computes the same planet boundary without fitting the field")
	var nose := EM.vec(-r0)
	var source := fields.planet_field(nose)
	var total := EM.add(source, Confined.image_sum(model.planet_sources, nose, EM.vec(), r0))
	var nose_ratio := EM.length(total) / EM.length(source)
	check(nose_ratio >= 1.8 and nose_ratio <= 2.2, "default axis nose field/source ratio is within 1.8..2.2")
	c.reconnection_entry = "literature"
	c.imf_angle_deg = 90.0
	check(absf(CurvedFit.clock_factor(c, false)) < 1e-12, "northward IMF has zero dayside clock factor")
	var north := Confined.new(c)
	c.imf_angle_deg = -90.0
	check(absf(CurvedFit.clock_factor(c, false) - 1.0) < 1e-12, "southward IMF has unit dayside clock factor")
	var south := Confined.new(c)
	var north_field := EM.add(Confined.source_sum(north.planet_sources, nose), CurvedFit.field(nose, EM.vec(), r0, north.planet_images[0]))
	var south_field := EM.add(Confined.source_sum(south.planet_sources, nose), CurvedFit.field(nose, EM.vec(), r0, south.planet_images[0]))
	var normal := Confined.boundary_normal(nose)
	check(EM.dot(south_field, normal) > EM.dot(north_field, normal), "literature proxy opens a positive southward normal field at the nose")
	var open_reference := physical_fixture("GDScript", "Planet", true)
	var open_ok: bool = open_reference.step()
	for backend in ["Native CPU", "CUDA GPU"]:
		var actual := physical_fixture(backend, "Planet", true)
		check(open_ok and actual.step() and same_trajectory(open_reference, actual), "reconnection proxy trajectory parity: " + backend)
	var north_sample := {"samples": 49, "ratio": 0.05, "shell_weight": 100.0, "regions": {"low_day": {"weight": 9.0}}}
	var south_sample := {"samples": 50, "ratio": 0.08, "shell_weight": 100.0, "regions": {"low_day": {"weight": 10.0}}}
	check(EntryAssessment.assess(north_sample, south_sample).status == "표본 부족", "49 shell crossings cannot pass the physical comparison")
	north_sample.samples = 50
	check(EntryAssessment.assess(north_sample, south_sample).status == "기준 통과", "50 samples, stronger southward entry and at most 10% low-day entry pass the specified criteria")
	south_sample.regions.low_day.weight = 11.0
	check(EntryAssessment.assess(north_sample, south_sample).status == "기준 미달", "low-day entry over 10% fails the specified criteria")
	south_sample["unreliable_seed_count"] = 1
	check(EntryAssessment.assess(north_sample, south_sample).status == "수치 신뢰 부족", "numerical retirement prevents a physical pass")
	var cell := {"geometry": "Dipole", "distance_m": 1.0, "level": "Quiet", "moment": 1.0, "field_model": "confined", "measurement_kind": "planet_exposure", "planet_field_enabled": true, "eta_particle_pct": 50.0, "off_crossings": 100, "on_crossings": 50, "reconnection_entry": "off"}
	var open_cell := cell.duplicate(true)
	open_cell.reconnection_entry = "literature"
	var separated := Experiment.aggregate([cell, open_cell])
	check(separated.size() == 2 and Experiment.minimum_moments(separated, 40.0).size() == 2, "aggregation and minimum thresholds keep reconnection settings separate")
	var negative_a := cell.duplicate(true); negative_a.eta_particle_pct = -19.0
	var negative_b := cell.duplicate(true); negative_b.eta_particle_pct = -21.0
	var negative_ci: Dictionary = Experiment.aggregate([negative_a, negative_b])[0]
	check(negative_ci.display_ci_low_pct == negative_ci.ci_low_pct and negative_ci.display_ci_high_pct == negative_ci.ci_high_pct and negative_ci.display_ci_high_pct < 0.0, "negative shielding confidence intervals are shown without clipping")
	var reduced_reference := {"seeds": 4, "target_crossings": 400, "tracers": 300, "reference_budget_reduced_seeds": true}
	check(not Experiment.is_preview(reduced_reference) and Experiment.sample_label(reduced_reference).contains("seed 4개") and Experiment.is_preview({"seeds": 4, "target_crossings": 400, "tracers": 300}), "only the explicitly authorized reference-budget reduction uses and labels four seeds")
	for backend in ["GDScript", "Native CPU", "CUDA GPU"]:
		var pressure := pressure_fixture(backend)
		var ok: bool = pressure.step()
		var expected_momentum: float = 3.0 * EM.MP * 1e6
		check(ok and pressure.pressure_probe_crossings == 1 and pressure.pressure_probe_number == 3.0 and absf(pressure.pressure_probe_momentum / expected_momentum - 1.0) < 1e-12, "probe measures weighted number and x momentum on " + backend)
		check(pressure.step() and pressure.pressure_probe_crossings == 1, "probe does not recount a particle that remains downstream on " + backend)
		pressure.particles[0].v = EM.vec(-1e6, 0, 0)
		var returned: bool = pressure.step() and pressure.step()
		pressure.particles[0].v = EM.vec(1e6, 0, 0)
		check(returned and pressure.step() and pressure.pressure_probe_crossings == 2 and pressure.pressure_probe_number == 6.0, "probe counts repeated forward crossings and ignores the reverse crossing on " + backend)
	var shadow_config := Config.defaults()
	shadow_config.source_mode = "Local boundary"; shadow_config.field_model = "confined"
	shadow_config.measurement_kind = "planet_exposure"; shadow_config.shadow_pressure_enabled = true
	shadow_config.sat_distance_m = 30.0 * shadow_config.radius_m; shadow_config.sat_moment_am2 = 0.0
	shadow_config.domain_upstream_r = 40.0; shadow_config.domain_halfheight_r = 30.0
	var wind := Scaling.upstream(shadow_config)
	var no_shadow := {"off_probe_momentum_flux_pa": 2.0, "on_probe_momentum_flux_pa": 2.0, "off_probe_number_flux_m2_s": 4.0, "on_probe_number_flux_m2_s": 4.0}
	var unchanged := Shadow.effective_pressure(shadow_config, no_shadow)
	check(absf(unchanged.effective_pressure_pa / wind.total_pressure_pa - 1.0) < 1e-12, "identical probe fluxes reproduce upstream total pressure")
	var changed := no_shadow.duplicate()
	changed.on_probe_momentum_flux_pa = 1.0; changed.on_probe_number_flux_m2_s = 3.0
	var reduced := Shadow.effective_pressure(shadow_config, changed)
	var expected_pressure: float = 0.5 * wind.dynamic_pressure_pa + 0.75 * wind.thermal_pressure_pa + wind.magnetic_pressure_pa
	check(absf(reduced.effective_pressure_pa / expected_pressure - 1.0) < 1e-12, "shadow pressure applies separate measured momentum and number ratios")
	var attempts: Array = []
	var simulated := func(settings, _timing, _flag):
		attempts.append(settings.duplicate(true))
		var effective: float = settings.get("planet_effective_pressure_pa", wind.total_pressure_pa)
		var nose_value := Shadow.standoff(settings, effective)
		return {"off_probe_momentum_flux_pa": 2.0, "on_probe_momentum_flux_pa": 2.0, "off_probe_number_flux_m2_s": 4.0, "on_probe_number_flux_m2_s": 4.0, "on_standoff_m": nose_value, "off_entry": {"shell_weight": 1.0}, "on_entry": {"shell_weight": 1.0}, "numerically_reliable": true, "wall_s": 0.0, "particle_steps": 0}
	var feedback := Shadow.run(shadow_config, {}, null, simulated)
	check(not feedback.has("error") and feedback.shadow_converged and attempts.size() == 2 and absf(feedback.on_standoff_m / feedback.off_standoff_m - 1.0) < 1e-12, "satellite-off pressure iteration converges with unchanged standoff")
	check(feedback.entry_region_reductions.size() == 6 and is_nan(feedback.entry_region_reductions.low_day.eta_pct), "regional entry reductions preserve an undefined zero baseline")
	var entry_change := Shadow.entry_metrics({"shell_weight": 10.0, "exposure_weight": 100.0, "regions": {"polar_day": {"weight": 5.0}}}, {"shell_weight": 8.0, "exposure_weight": 50.0, "regions": {"polar_day": {"weight": 4.0}}})
	check(absf(entry_change.eta_entry_pct - (-60.0)) < 1e-9 and absf(entry_change.eta_entry_weight_pct - 20.0) < 1e-9 and absf(entry_change.entry_region_reductions.polar_day.eta_pct - (-60.0)) < 1e-9, "entry-ratio reduction uses each branch exposure while raw shell-weight change remains separate")
	var undefined_entry := Shadow.entry_metrics({"shell_weight": 1.0, "exposure_weight": 0.0}, {"shell_weight": 0.0, "exposure_weight": 10.0})
	check(is_nan(undefined_entry.eta_entry_pct), "entry-ratio change is undefined without a valid OFF exposure baseline")
	var overlap := shadow_config.duplicate(true)
	overlap.sat_distance_m = 2.0 * overlap.radius_m
	check(Shadow.probe(overlap, feedback.off_standoff_m).get("overlap", false), "satellite within the planetary magnetopause is excluded")
	var oscillations: Array = []
	var unstable := func(settings, _timing, _flag):
		oscillations.append(1)
		var ratio := 0.5 if oscillations.size() % 2 == 1 else 1.0
		var effective: float = settings.get("planet_effective_pressure_pa", wind.total_pressure_pa)
		return {"off_probe_momentum_flux_pa": 2.0, "on_probe_momentum_flux_pa": 2.0 * ratio, "off_probe_number_flux_m2_s": 4.0, "on_probe_number_flux_m2_s": 4.0 * ratio, "on_standoff_m": Shadow.standoff(settings, effective), "off_entry": {"shell_weight": 1.0}, "on_entry": {"shell_weight": 1.0}, "numerically_reliable": true, "wall_s": 0.0, "particle_steps": 0}
	var unstable_result := Shadow.run(shadow_config, {}, null, unstable)
	check(not unstable_result.has("error") and not unstable_result.shadow_converged and oscillations.size() == 3, "three changing pressure iterations remain explicitly nonconverged")
	var rejected := cell.duplicate(true); rejected["shadow_converged"] = false
	check(not Experiment.aggregate([rejected])[0].eligible_minimum, "nonconverged shadow cells cannot enter quantitative minima")
	print("VERIFICATION: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)
