extends SceneTree
const EM = preload("res://scripts/physics/em.gd")
const Config = preload("res://scripts/model/config.gd")
const Fields = preload("res://scripts/physics/fields.gd")
const Confined = preload("res://scripts/shield/confined_field.gd")
const Particle = preload("res://scripts/physics/particle_engine.gd")
const IO = preload("res://scripts/controller/data_io.gd")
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
func run() -> void:
	var c := Config.defaults(); c.source_mode = "Local boundary"; c.satellite_enabled = false; c.planet_angle_deg = 90.0; c.field_model = "confined"
	var f := Fields.new(c)
	var model := Confined.new(c)
	var r0: float = model.planet_r0[0]
	var nose := EM.vec(-r0)
	var raw := f.planet_field(nose)
	var image := Confined.image_sum(model.planet_sources, nose, EM.vec(), r0)
	check(close(EM.add(raw, image), EM.mul(raw, 2), 1e-20), "CF tangential nose field doubles analytically")
	c.planet_angle_deg = 37.0; c.planet_elevation_deg = 21.0
	f = Fields.new(c); model = Confined.new(c); r0 = model.planet_r0[0]
	for offset in [-0.3, 0.0, 0.4]:
		var p := EM.vec(-r0, offset * r0)
		var b := EM.add(f.planet_field(p), Confined.image_sum(model.planet_sources, p, EM.vec(), r0))
		check(absf(b[0]) / EM.length(b) < 1e-12, "image field cancels normal B on the planar nose boundary")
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
	for i in range(64):
		var theta: float = -PI + TAU * (i + 0.5) / 64.0
		var radius: float = r0 * pow(2.0 / (1.0 + cos(theta)), Confined.ALPHA)
		var p := EM.vec(-radius * cos(theta), radius * sin(theta))
		var slope: float = Confined.ALPHA * sin(theta) / (1.0 + cos(theta))
		var normal := EM.vec(-cos(theta) - slope * sin(theta), sin(theta) - slope * cos(theta))
		normal = EM.mul(normal, 1.0 / EM.length(normal))
		var b := EM.add(f.planet_field(p), Confined.image_sum(model.planet_sources, p, EM.vec(), r0))
		ratios.append(absf(EM.dot(b, normal)) / EM.length(b))
	ratios.sort()
	var diag := {"samples": 64, "theta": "full curve, midpoint samples excluding tail singularity", "planet_angle_deg": c.planet_angle_deg, "planet_elevation_deg": c.planet_elevation_deg, "median_abs_bn_over_b": (ratios[31] + ratios[32]) * 0.5, "p95_abs_bn_over_b": ratios[60], "r0_m": r0}
	print("BOUNDARY DIAGNOSTIC: ", JSON.stringify(diag))
	IO.write_json("res://docs/validation/shield-fidelity-fields.json", {"passed": passed, "failed": failed, "checks": checks, "boundary": diag})
	print("VERIFICATION: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)
