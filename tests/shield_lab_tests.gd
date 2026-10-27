extends SceneTree
const EM = preload("res://scripts/physics/em.gd")
const Config = preload("res://scripts/model/config.gd")
const Scaling = preload("res://scripts/shield/scaling.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const CellJob = preload("res://scripts/shield/cell_job.gd")
const Particle = preload("res://scripts/physics/particle_engine.gd")
var passed: int = 0
var failed: int = 0

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, description: String) -> void:
	if condition: passed += 1
	else:
		failed += 1
		printerr("FAIL: " + description)

func near(a: float, b: float, rel: float) -> bool:
	return absf(a - b) <= absf(b) * rel

func run() -> void:
	var c := Config.defaults()
	var w := Scaling.upstream(c)
	var p: float = w.total_pressure_pa
	# Equatorial dipole nose: |B| = µ0 m /(4π r³) must equal sqrt(µ0 P / 2).
	var analytic := pow(EM.MU0 * c.sat_moment_am2 / (4.0 * PI * sqrt(EM.MU0 * p / 2.0)), 1.0 / 3.0)
	check(near(Scaling.bubble_radius(c, p), analytic, 1e-6), "numeric dipole bubble matches analytic pressure balance")
	var m := Scaling.required_moment(c, 1e8, p)
	var check_c := c.duplicate(true); check_c.sat_moment_am2 = m
	check(near(Scaling.bubble_radius(check_c, p), 1e8, 1e-6), "required moment inverts bubble radius")
	check(m > 2.5e23 and m < 3.3e23, "100,000 km bubble needs about 3e23 A m2 at 1.34 nPa")
	var earth: float = Scaling.planet_standoff(c, p) / c.radius_m
	check(earth > 9.8 and earth < 10.8, "compression-corrected Earth standoff is near 10 Rp (got %.2f)" % earth)
	var toroid := c.duplicate(true); toroid.geometry = "Toroidal"
	check(is_inf(Scaling.required_moment(toroid, 1e7, p)) and is_nan(Scaling.bubble_radius(toroid, p)), "ideal toroid has no external bubble")
	check(Scaling.regime(toroid, w, NAN, p, 1e8, NAN).id == "none", "toroid regime is no field")
	var weak := c.duplicate(true); weak.sat_moment_am2 = 1e10
	check(is_nan(Scaling.bubble_radius(weak, p)), "weak source has no bubble")
	var s := Scaling.summary(c, 2.0 * c.radius_m)
	check(s.regime.id == "transition", "258 km bubble is between ion scales and the tenfold fluid threshold (got %s)" % s.regime.id)
	check(s.inside_planet_magnetosphere, "default 6 Rp satellite sits inside the corrected magnetopause")
	var big := c.duplicate(true); big.sat_moment_am2 = 1e24; big.sat_distance_m = 1.5e9
	check(Scaling.summary(big, 2.0 * c.radius_m).regime.id == "fluid", "1e24 A m2 bubble is in the fluid regime")
	var curve := Scaling.requirement_curve(c, 2.0 * c.radius_m, 1e8, 1.5e9, 10)
	check(curve.size() == 10 and curve[9].y > curve[0].y, "required moment grows with distance")
	# Statistics
	var rows := [
		{"geometry": "Dipole", "distance_m": 1.0, "level": "Quiet", "moment": 1.0, "eta_particle_pct": 10.0, "off_crossings": 100, "on_crossings": 90},
		{"geometry": "Dipole", "distance_m": 1.0, "level": "Quiet", "moment": 1.0, "eta_particle_pct": 20.0, "off_crossings": 100, "on_crossings": 80},
		{"geometry": "Dipole", "distance_m": 1.0, "level": "Quiet", "moment": 10.0, "eta_particle_pct": 60.0, "off_crossings": 100, "on_crossings": 40},
		{"geometry": "Dipole", "distance_m": 1.0, "level": "Quiet", "moment": 10.0, "eta_particle_pct": 70.0, "off_crossings": 100, "on_crossings": 30}]
	var agg := Experiment.aggregate(rows)
	check(agg.size() == 2 and near(agg[0].mean_pct, 15.0, 1e-12) and near(agg[0].ci_high_pct - agg[0].mean_pct, 12.706 * sqrt(50.0) / sqrt(2.0), 1e-9), "t-interval over two seeds")
	var mins := Experiment.minimum_moments(agg, 40.0)
	check(mins.size() == 1 and near(mins[0].min_moment_mean, exp(lerpf(log(1.0), log(10.0), 25.0 / 50.0)), 1e-9), "log-interpolated mean crossing")
	check(is_nan(mins[0].min_moment_ci), "wide CI is not counted as reaching the target")
	var zero_on := Experiment.aggregate([{"geometry": "Dipole", "distance_m": 1.0, "level": "Quiet", "moment": 1.0, "eta_particle_pct": 100.0, "off_crossings": 60, "on_crossings": 0}])
	check(zero_on[0].ci_low_pct < 100.0, "zero ON events retain counting uncertainty")
	var empty := Experiment.aggregate([{"geometry": "Dipole", "distance_m": 1.0, "level": "Quiet", "moment": 1.0, "eta_particle_pct": NAN, "off_crossings": 0, "on_crossings": 0}])
	check(Experiment.minimum_moments(empty, 50.0)[0].status.contains("N/A"), "undefined baselines are N/A, not a failed target")
	var engine := Particle.new(c, true)
	var saved := engine.snapshot(); saved.overflow_retired = 9
	engine.restore(saved)
	check(engine.snapshot().overflow_retired == 9 and engine.telemetry().overflow_retired == 9, "numerical retirement survives saved state and telemetry")
	# One small real cell: strong nearby dipole must shadow the gate.
	var base := Config.defaults()
	base.planet_field_enabled = false
	base.sat_radius_m = 2e5
	var exp_node := Experiment.new()
	var cell := Experiment.cell_config(base, "Dipole", 12.0 * base.radius_m, "Quiet", 3e22, 7, 1.0, 120)
	# Preserve the independently recorded legacy vacuum reference. New experiment
	# defaults for satellite absorption and 65536 substeps have separate tests.
	cell.satellite_absorbing = false; cell.max_substeps = 8192
	cell["collect_trapped_candidates"] = false; cell["validate_trapped_candidates"] = false
	check(Config.validate(cell).is_empty(), "experiment cell config is valid: " + Config.validate(cell))
	var timing := Experiment.timing_for(cell, 60)
	var result := CellJob.run_cell(cell, timing, null)
	print("cell: ", JSON.stringify({"eta": result.get("eta_particle_pct"), "off": result.get("off_crossings"), "on": result.get("on_crossings"), "wall_s": result.get("wall_s"), "backend": result.get("backend"), "particle_steps": timing.particle_steps, "us_per_particle_step": result.get("wall_s", 0.0) * 1e6 / timing.particle_steps, "error": result.get("error", "")}))
	check(not result.has("error"), "cell runs: " + str(result.get("error", "")))
	# Keep the original 50%-of-expected sampling floor after halving the test target.
	check(int(result.get("off_crossings", 0)) >= 30, "baseline collects at least half the expected 60 crossings")
	check(result.get("eta_particle_pct", 0.0) > 50.0, "strong 12 Rp dipole shields the gate")
	check(result.off_crossings == 54 and result.on_crossings == 0 and near(result.off_number, 3.1786321193158561e22, 1e-12), "batch optimization preserves the independently recorded baseline counts and weighted flux")
	print("Reduced real cell wall time (informational): ", result.get("wall_s", INF), " s")
	exp_node.free()
	print("VERIFICATION: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
