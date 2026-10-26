extends SceneTree
const Config = preload("res://scripts/model/config.gd")
const Confined = preload("res://scripts/shield/confined_field.gd")
const Particle = preload("res://scripts/physics/particle_engine.gd")
const EM = preload("res://scripts/physics/em.gd")
const IO = preload("res://scripts/controller/data_io.gd")
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var benchmark := IO.read_json("res://docs/validation/shield-omni-20150317.json")
	var peak: Dictionary = benchmark.summary.pressure_peak
	var observations := IO.read_json("res://assets/research/omni-event.json")
	var input := {}
	for row in observations.rows:
		if row.valid and row.utc_s == peak.utc_s: input = row; break
	if input.is_empty(): printerr("Peak original-flag row missing"); quit(1); return
	var c := Config.defaults(); c.source_mode = "Local boundary"; c.field_model = "confined"; c.satellite_enabled = false; c.compute_backend = "Native CPU"
	c.density_1au_m3 = input.n_m3; c.speed_m_s = input.speed_m_s; c.temperature_1au_k = input.temperature_k
	var imf := PackedFloat64Array(input.b_t)
	c.imf_1au_t = EM.length(imf); c.imf_angle_deg = rad_to_deg(atan2(imf[1], imf[0])); c.imf_elevation_deg = rad_to_deg(atan2(imf[2], sqrt(imf[0] * imf[0] + imf[1] * imf[1])))
	c.dt_s = 0.005; c.max_substeps = 8192; c.substep_overflow = "retire"
	var model := Confined.new(c)
	var r0: float = model.planet_r0[0]
	var engine := Particle.new(c, false)
	var particles: Array = []; var turns: Array = []; var seen := {}; var retired := 0
	for i in range(64):
		var theta: float = -0.45 + 0.9 * i / 63
		var r: float = r0 * pow(2.0 / (1 + cos(theta)), Confined.ALPHA)
		particles.append({"id": i, "born_time_s": 0.0, "p": EM.vec(-r * cos(theta) - 0.05 * c.radius_m, r * sin(theta)), "v": EM.vec(c.speed_m_s), "initial_v": EM.vec(c.speed_m_s), "mass": EM.MP, "charge": EM.QE, "weight": 1.0, "kind": "Protons", "measured": false})
	for step in range(400):
		var output: Array = engine.accelerator.advance(c, Config.domain(c), particles, step * c.dt_s)
		particles = []
		for result in output:
			if result.has("error"): printerr(result.error); quit(1); return
			var p: Dictionary = result.particle
			if p.v[0] <= 0 and not seen.has(p.id):
				seen[p.id] = true
				var radius: float = sqrt(p.p[0] * p.p[0] + p.p[1] * p.p[1])
				turns.append({"id": p.id, "time_s": (step + 1) * c.dt_s, "x_m": p.p[0], "y_m": p.p[1], "nose_axis_distance_over_r0": -p.p[0] / r0, "radius_over_local_shue_radius": radius / Confined.boundary_radius(p.p, r0), "energy_ratio": EM.dot(p.v, p.v) / (c.speed_m_s * c.speed_m_s)})
			if result.get("overflow", false): retired += 1
			if result.alive: particles.append(p)
	var relative: Array = []; var nose: Array = []
	for turn in turns:
		relative.append(turn.radius_over_local_shue_radius)
		if absf(turn.y_m) < 0.1 * r0: nose.append(turn.nose_axis_distance_over_r0)
	relative.sort(); nose.sort()
	var summary := {"utc_s": input.utc_s, "r0_rp": r0 / c.radius_m, "particles": 64, "first_turns": turns.size(), "retired": retired, "duration_s": 400 * c.dt_s, "median_turn_radius_over_shue_radius": relative[relative.size() / 2] if not relative.is_empty() else null, "p95_turn_radius_over_shue_radius": relative[mini(int(ceil(0.95 * relative.size())) - 1, relative.size() - 1)] if not relative.is_empty() else null, "near_axis_turns": nose.size(), "near_axis_median_minus_x_over_r0": nose[nose.size() / 2] if not nose.is_empty() else null}
	IO.write_json("res://docs/validation/shield-omni-turning.json", {"summary": summary, "config": c, "turns": turns, "method": "controlled cold beam at observed pressure-peak input; first vx<=0 turning point; +x incoming, so closest approach is maximum x (minimum sunward distance -x), not minimum signed x; not an observed particle distribution"})
	print("OMNI TURNING: ", JSON.stringify(summary))
	quit()
