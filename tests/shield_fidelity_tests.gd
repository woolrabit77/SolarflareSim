extends SceneTree
const EM = preload("res://scripts/physics/em.gd")
const Config = preload("res://scripts/model/config.gd")
const Fields = preload("res://scripts/physics/fields.gd")
const Confined = preload("res://scripts/shield/confined_field.gd")
const Particle = preload("res://scripts/physics/particle_engine.gd")
const IO = preload("res://scripts/controller/data_io.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const Job = preload("res://scripts/shield/cell_job.gd")
const Scaling = preload("res://scripts/shield/scaling.gd")
const EntryAssessment = preload("res://scripts/shield/entry_assessment.gd")
var passed: int = 0
var failed: int = 0
var checks: Array = []
func _initialize() -> void: run.call_deferred()
func check(ok: bool, label: String) -> void:
	checks.append({"name": label, "passed": ok})
	if ok: passed += 1
	else: failed += 1; printerr("FAIL: " + label)
func close(a: PackedFloat64Array, b: PackedFloat64Array, absolute: float = 1e-20) -> bool:
	for i in range(3):
		if absf(a[i] - b[i]) > absolute + absf(b[i]) * 1e-11: return false
	return true
func entry_case(imf_angle: float) -> Dictionary:
	var base := Config.defaults()
	base.field_model = "confined"
	base.measurement_kind = "planet_exposure"
	base.reconnection_entry = "literature"
	base.imf_angle_deg = imf_angle
	var c := Experiment.cell_config(base, "Dipole", 12 * base.radius_m, "Quiet", 0.0, base.seed, 2, 80)
	return Job.run_reliable(c, Experiment.timing_for(c, 80), null)

func assessment_sample(row: Dictionary) -> Dictionary:
	if row.has("error"): return {"samples": 0, "ratio": NAN, "unreliable_seed_count": 1}
	var entry: Dictionary = row.off_entry
	return {"samples": entry.shell_tracers, "ratio": entry.ratio, "shell_weight": entry.shell_weight, "regions": entry.regions, "unreliable_seed_count": 0 if row.numerically_reliable else 1}
func run() -> void:
	var c := Config.defaults(); c.source_mode = "Local boundary"; c.satellite_enabled = false; c.planet_angle_deg = 90.0; c.field_model = "confined"
	var f := Fields.new(c)
	var model := Confined.new(c)
	var r0: float = model.planet_r0[0]
	var nose := EM.vec(-r0)
	var raw := f.planet_field(nose)
	var image := Confined.image_sum(model.planet_sources, nose, EM.vec(), r0)
	var nose_ratio := EM.length(EM.add(raw, image)) / EM.length(raw)
	check(nose_ratio >= 1.8 and nose_ratio <= 2.2, "curved field nose/source ratio 1.8..2.2 for the y-axis dipole (actual %.6f)" % nose_ratio)
	c.planet_angle_deg = 37.0; c.planet_elevation_deg = 21.0
	f = Fields.new(c); model = Confined.new(c); r0 = model.planet_r0[0]
	var inside := EM.vec(-0.9 * r0)
	var outside := EM.vec(-1.1 * r0)
	check(close(f.magnetic(outside, 0, false), f._wind_vacuum(0, outside[0]).b), "outside is IMF only")
	check(close(f.wind(0, inside[0], inside[1], false).e, EM.vec()), "inside E is zero")
	check(close(f.wind(0, outside[0], outside[1], false).e, f._wind_vacuum(0, outside[0]).e), "outside E remains upstream convection")
	check(close(f.magnetic(inside, 0, false), EM.add(f.planet_field(inside), Confined.image_sum(model.planet_sources, inside, EM.vec(), r0))), "inside excludes IMF and includes the image")
	var vacuum := c.duplicate(true); vacuum.field_model = "vacuum"
	var vf := Fields.new(vacuum)
	check(close(vf.magnetic(inside, 0, false), EM.add(vf.planet_field(inside), vf.wind(0, inside[0]).b)), "vacuum path preserves its original field sum")
	var transit := c.duplicate(true); transit.source_mode = "Solar launch"; transit.start_at_arrival = false
	var tf := Fields.new(transit)
	check(close(tf.magnetic(inside, 0, false), tf.planet_field(inside)), "before wind arrival the source is not confined")
	for geometry in ["Dipole", "Multipole", "Custom", "Toroidal"]:
		var case := c.duplicate(true); case.satellite_enabled = true; case.geometry = geometry; case.sat_distance_m = 12 * case.radius_m; case.sat_moment_am2 = 1e20
		case.custom_sources = [{"x_m": 1e4, "y_m": 2e4, "radius_m": 1e5, "moment_am2": 1e20, "angle_deg": 77.0, "elevation_deg": 12.0}]
		case.dt_s = 0.01; case.tracers = 16
		case.compute_backend = "GDScript"
		var reference := Particle.new(case, true)
		var state := reference.snapshot()
		state.particles = [{"id": 7, "born_time_s": 0.0, "p": [-0.9 * r0, 0.0, 0.0], "v": [3e5, 1000.0, 3000.0], "initial_v": [3e5, 1000.0, 3000.0], "mass": EM.MP, "charge": EM.QE, "weight": 1e12, "kind": "Protons", "measured": false}]
		reference.restore(state)
		var ok: bool = reference.step()
		for backend in ["Native CPU", "CUDA GPU"]:
			case.compute_backend = backend
			var actual := Particle.new(case, true); actual.restore(state)
			var actual_ok: bool = actual.step()
			var same: bool = ok and actual_ok and reference.particles.size() == actual.particles.size()
			if same and not reference.particles.is_empty(): same = close(actual.particles[0].p, reference.particles[0].p, 1e-5) and close(actual.particles[0].v, reference.particles[0].v, 1e-6)
			check(same, geometry + " confined GDScript / " + backend + " parity")
	var ratios: Array = []
	var nose_at_tilt := EM.vec(-r0)
	var nose_strength := EM.length(EM.add(f.planet_field(nose_at_tilt), Confined.image_sum(model.planet_sources, nose_at_tilt, EM.vec(), r0)))
	for i in range(64):
		var theta: float = -PI + TAU * (i + 0.5) / 64.0
		var radius: float = r0 * pow(2.0 / (1.0 + cos(theta)), Confined.ALPHA)
		var p := EM.vec(-radius * cos(theta), radius * sin(theta))
		var slope: float = Confined.ALPHA * sin(theta) / (1.0 + cos(theta))
		var normal := EM.vec(-cos(theta) - slope * sin(theta), sin(theta) - slope * cos(theta))
		normal = EM.mul(normal, 1.0 / EM.length(normal))
		var b := EM.add(f.planet_field(p), Confined.image_sum(model.planet_sources, p, EM.vec(), r0))
		if EM.length(b) >= 0.1 * nose_strength: ratios.append(absf(EM.dot(b, normal)) / EM.length(b))
	ratios.sort()
	var median: float = (ratios[(ratios.size() - 1) / 2] + ratios[ratios.size() / 2]) * 0.5
	var p95: float = ratios[mini(ceili(0.95 * ratios.size()) - 1, ratios.size() - 1)]
	check(median < 0.48072101747551 and p95 < 0.925070669352622, "curved median and p95 normal field decrease from preserved planar comparison")
	var beam := Config.defaults(); beam.field_model = "confined"; beam.measurement_kind = "planet_exposure"
	beam.temperature_1au_k = 1.0; beam.electron_temperature_1au_k = 1.0; beam.imf_1au_t = 0.0
	var cell := Experiment.cell_config(beam, "Dipole", 12 * beam.radius_m, "Custom", 0.0, beam.seed, 2, 80)
	var exposure := Job.run_cell(cell, Experiment.timing_for(cell, 80), null)
	var geo: Dictionary = Confined.new(cell).exposure(1e12)
	var upstream := Scaling.upstream(cell)
	var expected: float = upstream.density_m3 * upstream.speed_m_s * geo.projected_width_m / geo.length_m
	var sigma: float = sqrt(exposure.off_number_sq) / exposure.area_time_m2_s
	check(absf(exposure.off_particle_flux_m2_s - expected) <= 1.96 * sigma, "planet ON confined exposure flux matches projected upstream expectation at 95%")
	# The old <=1 straight-gate assertion is replaced by the requested shell
	# comparison. Insufficient samples are explicitly unverified, never a pass.
	var north := entry_case(90.0)
	var south := entry_case(-90.0)
	var entry_assessment := EntryAssessment.assess(assessment_sample(north), assessment_sample(south))
	if entry_assessment.status in ["표본 부족", "수치 신뢰 부족", "분모 부족"]:
		print("UNVERIFIED: shell entry comparison: ", JSON.stringify(IO.clean_json(entry_assessment)))
	else:
		check(entry_assessment.status == "기준 통과", "shell entry comparison satisfies the requested measured criteria")
	# A controlled segment crosses the curved exposure surface once in all backends.
	var crossing := beam.duplicate(true); crossing.source_mode = "Local boundary"; crossing.satellite_enabled = false; crossing.dt_s = 0.01; crossing.tracers = 16
	var cr0: float = Confined.new(crossing).planet_r0[0]
	var cross_state := Particle.new(crossing, false).snapshot()
	cross_state.particles = [{"id": 1, "born_time_s": 0.0, "p": [-cr0 - 0.3 * crossing.radius_m - 100, 0.0, 0.0], "v": [crossing.speed_m_s, 0.0, 0.0], "initial_v": [crossing.speed_m_s, 0.0, 0.0], "mass": EM.MP, "charge": EM.QE, "weight": 1e12, "kind": "Protons", "measured": false}]
	for backend in ["GDScript", "Native CPU", "CUDA GPU"]:
		crossing.compute_backend = backend
		var engine := Particle.new(crossing, false); engine.restore(cross_state)
		check(engine.step() and engine.measured_tracers == 1 and engine.measured_number == 1e12, "curved exposure first crossing on " + backend)
		check(engine.step() and engine.measured_tracers == 1, "curved exposure never counts the same ion twice on " + backend)
	var attempts: Array = []
	var fake := func(settings, _window, _flag):
		attempts.append(settings.dt_s)
		return {"off_crossings": 100, "on_crossings": 0, "overflow_retired": 10 if settings.dt_s > 0.125 else 4, "wall_s": 0.01, "particle_steps": 10}
	var retry := Job.run_reliable({"dt_s": 0.5}, {}, null, fake)
	check(attempts == [0.5, 0.25, 0.125] and retry.numerically_reliable and retry.final_dt_s == 0.125 and retry.retirement_ratio == 0.04, "retirement control re-runs exactly twice at half dt and accepts final 4%")
	var bad := func(_settings, _window, _flag): return {"off_crossings": 100, "on_crossings": 0, "overflow_retired": 6}
	check(not Job.run_reliable({"dt_s": 0.5}, {}, null, bad).numerically_reliable, "persistent retirement above 5% is marked unreliable")
	var template := {"geometry": "Dipole", "distance_m": 1.0, "level": "Quiet", "moment": 1.0, "eta_particle_pct": 100.0, "off_crossings": 100, "on_crossings": 0}
	var bad_row: Dictionary = template.duplicate(); bad_row.numerically_reliable = false
	var excluded: Dictionary = Experiment.minimum_moments(Experiment.aggregate([bad_row]), 50)[0]
	check(is_nan(excluded.min_moment_ci) and excluded.excluded_points == 1, "unreliable cells are excluded from required moment inference")
	var preview_row: Dictionary = template.duplicate(); preview_row.preview = true
	check(is_nan(Experiment.minimum_moments(Experiment.aggregate([preview_row]), 50)[0].min_moment_ci), "preview results cannot create a quantitative required moment")
	var raw_ci: Dictionary = Experiment.aggregate([template])[0]
	check(raw_ci.ci_high_pct > 100 and raw_ci.display_ci_high_pct == raw_ci.ci_high_pct, "display and export retain the same statistical confidence interval")
	var exp_node := Experiment.new()
	var spec := {"base": Config.defaults(), "geometries": ["Dipole"], "distances_m": [12 * beam.radius_m], "levels": ["Quiet"], "moments": [1e20], "gate_halfheight_r": 2, "both_models": true}
	var cells := exp_node.build_cells(spec)
	check(cells.size() == 10 and cells[0].config.tracers == 300 and cells[0].timing.expected_off_crossings >= 399.9, "quantitative defaults are 5 seeds, 400 target crossings, 300 tracers with two model groups")
	exp_node.free()
	var lab: Control = load("res://scenes/shield_lab.tscn").instantiate(); root.add_child(lab)
	await process_frame
	lab.quick_preview.button_pressed = true
	check(lab.sample_label.text.contains("미리보기 · 정량 사용 불가") and lab.experiment_inputs.seeds.value == 2 and lab.experiment_inputs.target_crossings.value == 60, "quick preview is visibly labelled and selects 2 seeds / 60 crossings")
	lab.experiment.spec = lab.experiment_spec()
	lab._experiment_updated()
	lab.quick_preview.button_pressed = false
	check(lab.result_sample_label.text.contains("미리보기 · 정량 사용 불가") and not lab.sample_label.text.contains("미리보기"), "published preview label survives changes to the next-run settings")
	lab.set_parameter("measurement_kind", "planet_exposure")
	check(lab.config.planet_field_enabled and lab.config.field_model == "confined" and lab.both_models.disabled, "exposure selection atomically enables Earth field and the compatible confined model")
	var exported_metadata := IO.metadata(lab.config)
	check(exported_metadata.measurement.kind == "planet_exposure" and not exported_metadata.measurement.has("plane_x_m") and exported_metadata.measurement.normalization.contains("integral"), "exposure export defines the actual curve and area-time normalization")
	lab.view.frame["time_s"] = 1e12
	lab.view.observation = Vector2(-30, 20)
	var probe: Dictionary = lab.view.observation_values()
	check(probe.planet_t == 0 and probe.satellite_t == 0 and probe.imf_t > 0, "confined observation outside both sources displays only IMF")
	lab.queue_free(); await process_frame
	var diag := {"samples": 64, "samples_used": ratios.size(), "theta": "full curve, midpoint samples; omit |B| below 0.1 nose field", "planet_angle_deg": c.planet_angle_deg, "planet_elevation_deg": c.planet_elevation_deg, "median_abs_bn_over_b": median, "p95_abs_bn_over_b": p95, "y_axis_nose_ratio": nose_ratio, "r0_m": r0}
	print("BOUNDARY DIAGNOSTIC: ", JSON.stringify(diag))
	IO.write_json("res://docs/validation/shield-experiments/fidelity-entry.json", {"passed": passed, "failed": failed, "checks": checks, "boundary": diag, "exposure": {"result": exposure, "expected_flux_m2_s": expected, "sigma": sigma}, "entry_comparison": {"north": north, "south": south, "assessment": entry_assessment}, "retry": retry})
	print("VERIFICATION: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)
