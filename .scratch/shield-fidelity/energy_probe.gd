extends SceneTree
const Config = preload("res://scripts/model/config.gd")
const Particle = preload("res://scripts/physics/particle_engine.gd")
const Confined = preload("res://scripts/shield/confined_field.gd")
const EM = preload("res://scripts/physics/em.gd")
const IO = preload("res://scripts/controller/data_io.gd")
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var reports: Array = []
	for imf in [0.0, 5e-9]:
		var c := Config.defaults(); c.source_mode = "Local boundary"; c.field_model = "confined"; c.satellite_enabled = false; c.imf_1au_t = imf; c.compute_backend = "Native CPU"; c.dt_s = 0.02; c.tracers = 32
		var model := Confined.new(c); var r0: float = model.planet_r0[0]
		var engine := Particle.new(c, false); var state := engine.snapshot(); state.particles = []
		for i in range(32):
			var theta: float = -0.5 + float(i) / 31.0
			var r: float = r0 * pow(2.0 / (1 + cos(theta)), Confined.ALPHA)
			state.particles.append({"id": i, "born_time_s": 0.0, "p": [-r * cos(theta) - 0.05 * c.radius_m, r * sin(theta), 0.0], "v": [c.speed_m_s, 0.0, 0.0], "initial_v": [c.speed_m_s, 0.0, 0.0], "mass": EM.MP, "charge": EM.QE, "weight": 1e12, "kind": "Protons", "measured": false})
		engine.restore(state)
		var changes: Array = []; var seen := {}; var maximum_drift := 0.0
		for step in range(200):
			if not engine.step(): printerr(engine.last_error); quit(1); return
			for p in engine.particles:
				if p.id >= 32: continue
				var change: float = EM.dot(p.v, p.v) / (c.speed_m_s * c.speed_m_s) - 1.0
				maximum_drift = maxf(maximum_drift, absf(change))
				if p.v[0] < 0 and not seen.has(p.id): seen[p.id] = true; changes.append(change)
		changes.sort()
		reports.append({"imf_t": imf, "initial_particles": 32, "reflected": changes.size(), "relative_energy_changes_at_first_turn": changes, "maximum_absolute_relative_energy_change_all_times": maximum_drift, "median": changes[changes.size() / 2] if not changes.is_empty() else null, "p95": changes[mini(int(ceil(changes.size() * 0.95)) - 1, changes.size() - 1)] if not changes.is_empty() else null, "r0_m": r0, "dt_s": c.dt_s, "duration_s": engine.time_s})
	IO.write_json("res://docs/validation/shield-energy-diagnostic.json", {"reports": reports, "method": "constant-energy cold ion beam; E=0 everywhere for IMF0, upstream convection E only for IMF5nT"})
	var ok: bool = reports[0].reflected > 0 and reports[0].maximum_absolute_relative_energy_change_all_times < 1e-10
	print("ENERGY: ", JSON.stringify(reports))
	print("VERIFICATION: %d passed, %d failed" % [1 if ok else 0, 0 if ok else 1])
	quit(0 if ok else 1)
