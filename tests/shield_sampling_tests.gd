extends SceneTree
const Config = preload("res://scripts/model/config.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const Confined = preload("res://scripts/shield/confined_field.gd")
const Particle = preload("res://scripts/physics/particle_engine.gd")
const EM = preload("res://scripts/physics/em.gd")
const IO = preload("res://scripts/controller/data_io.gd")
var passed: int = 0
var failed: int = 0
var checks: Array = []
func _initialize() -> void: run.call_deferred()
func check(ok: bool, title: String) -> void:
	checks.append({"name": title, "passed": ok})
	if ok: passed += 1
	else: failed += 1; printerr("FAIL: " + title)
func close(a: PackedFloat64Array, b: PackedFloat64Array, absolute: float) -> bool:
	for i in range(3):
		if absf(a[i] - b[i]) > absolute + absf(b[i]) * 1e-11: return false
	return true
func run() -> void:
	var base := Config.defaults(); base.planet_field_enabled = false; base.sat_radius_m = 2e5
	for model in ["vacuum", "confined"]:
		base.field_model = model
		var wide := Experiment.cell_config(base, "Dipole", 1.5e9, "Quiet", 1e25, base.seed, 2, 300)
		var timing := Experiment.timing_for(wide, 400)
		check(timing.expected_off_crossings >= 400 - 1e-9, model + " wide L1 box retains the 400 target sample")
	base.field_model = "vacuum"
	var original := Experiment.cell_config(base, "Dipole", 12 * base.radius_m, "Quiet", 3e22, 7, 1, 120)
	check(absf(Experiment.timing_for(original, 60).measure_s - 3100.0884) < 1e-4, "original vacuum regression keeps its exact measurement window after removing the sample cap")
	for geometry in ["Dipole", "Multipole", "Custom", "Toroidal"]:
		for phase in ["quiet", "storm", "absent"]:
			var c := Config.defaults(); c.field_model = "confined"; c.planet_field_enabled = false
			c.source_mode = "Solar launch" if phase == "absent" else "Local boundary"
			c.geometry = geometry; c.sat_distance_m = 12 * c.radius_m; c.sat_moment_am2 = 1e20
			c.custom_sources = [{"x_m": 10000.0, "y_m": 20000.0, "radius_m": 100000.0, "moment_am2": 1e20, "angle_deg": 65.0, "elevation_deg": 20.0}]
			c.storm_enabled = phase == "storm"; c.storm_start_s = 10; c.storm_duration_s = 100
			c.dt_s = 0.01; c.max_substeps = 8192
			var model := Confined.new(c)
			var r0: float = model.satellite_r0[1 if phase == "storm" else 0]
			var epoch: float = 0.0 if phase != "storm" else c.storm_start_s + (-c.sat_distance_m - r0 - Config.domain(c).xmin) / c.storm_speed_m_s + 50
			var distance: float = r0 * 0.9 if r0 > 0 and is_finite(r0) else c.sat_radius_m * 2
			var p := {"id": 7, "born_time_s": 0.0, "p": EM.vec(-c.sat_distance_m - distance, c.sat_radius_m * 0.1), "v": EM.vec(c.speed_m_s, 1000, 3000), "initial_v": EM.vec(c.speed_m_s, 1000, 3000), "mass": EM.MP, "charge": EM.QE, "weight": 1e12, "kind": "Protons", "measured": false}
			c.compute_backend = "GDScript"
			var reference := Particle.new(c, true); reference.time_s = epoch
			var gd: Dictionary = reference.advance_particle(p, c.dt_s)
			for backend in ["Native CPU", "CUDA GPU"]:
				c.compute_backend = backend
				var engine := Particle.new(c, true)
				var result: Dictionary = engine.accelerator.advance(c, Config.domain(c), [p], epoch)[0]
				var same: bool = not result.has("error") and not gd.has("error") and close(result.particle.p, gd.particle.p, 1e-5) and close(result.particle.v, gd.particle.v, 1e-6)
				check(same, geometry + " satellite-only " + phase + " parity on " + backend)
	IO.write_json("res://docs/validation/shield-sampling.json", {"passed": passed, "failed": failed, "checks": checks})
	print("VERIFICATION: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)
