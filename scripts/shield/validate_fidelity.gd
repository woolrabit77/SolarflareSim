extends SceneTree
## Reproducible local-data and literature benchmarks. No network or fitted pressure coefficients.
const Config = preload("res://scripts/model/config.gd")
const EM = preload("res://scripts/physics/em.gd")
const Confined = preload("res://scripts/shield/confined_field.gd")
const Scaling = preload("res://scripts/shield/scaling.gd")
const Particle = preload("res://scripts/physics/particle_engine.gd")
const Job = preload("res://scripts/shield/cell_job.gd")
const IO = preload("res://scripts/controller/data_io.gd")

func _initialize() -> void: run.call_deferred()

func run() -> void:
	omni()
	if "--lunar" in OS.get_cmdline_user_args(): lunar()
	if "--lunar-beams" in OS.get_cmdline_user_args(): lunar_beams()
	quit()

func omni() -> void:
	var data := IO.read_json("res://assets/research/omni-event.json")
	var rows: Array = []; var differences: Array = []; var peak := {}
	for row in data.rows:
		if not row.valid or row.imf_flag != 1 or row.sw_flag != 1: continue
		var c := Config.defaults()
		c.field_model = "confined"; c.satellite_enabled = false
		c.density_1au_m3 = row.n_m3; c.speed_m_s = row.speed_m_s
		c.temperature_1au_k = row.temperature_k
		# OMNI does not provide Te here. Keep the existing project electron-temperature default, disclose it.
		c.imf_1au_t = EM.length(PackedFloat64Array(row.b_t))
		var model := Confined.new(c)
		var pdyn: float = row.n_m3 * EM.MP * row.speed_m_s * row.speed_m_s
		# Metadata rotation (-X_GSM,Z_GSM,Y_GSM): stored local Y is GSM Bz.
		var bz: float = row.b_t[1] * 1e9
		var empirical: float = (10.22 + 1.29 * tanh(0.184 * (bz + 8.14))) * pow(pdyn * 1e9, -1.0 / 6.6)
		var rp: float = model.planet_r0[0] / c.radius_m
		var difference: float = absf(rp - empirical) / empirical * 100
		var result := {"utc_s": row.utc_s, "n_m3": row.n_m3, "speed_m_s": row.speed_m_s, "ti_k": row.temperature_k, "assumed_te_k": c.electron_temperature_1au_k, "bz_gsm_nt": bz, "dynamic_pressure_npa": pdyn * 1e9, "total_pressure_npa": Confined.pressure(c) * 1e9, "balance_r0_rp": rp, "shue1998_r0_rp": empirical, "absolute_relative_difference_pct": difference}
		rows.append(result); differences.append(difference)
		if peak.is_empty() or pdyn * 1e9 > peak.dynamic_pressure_npa: peak = result
	differences.sort()
	var summary := {"valid_rows": rows.size(), "excluded_rows": data.rows.size() - rows.size(), "median_absolute_difference_pct": (differences[56] + differences[57]) / 2, "maximum_absolute_difference_pct": differences.back(), "pressure_peak": peak, "median_10pct_pass": (differences[56] + differences[57]) / 2 <= 10, "coordinate": data.metadata.rotation, "bz_component_index": 1, "assumed_te_k": Config.defaults().electron_temperature_1au_k, "compression": 2.0, "alpha": Confined.ALPHA, "source_sha256": data.metadata.source_sha256, "reference_doi": "10.1029/98JA01103", "formula_verification": "https://angeo.copernicus.org/articles/43/835/2025/", "reference_kind": "empirical magnetopause-crossing fit, not direct observed crossings for this event"}
	IO.write_json("res://docs/validation/shield-omni-20150317.json", {"summary": summary, "rows": rows})
	print("OMNI: ", JSON.stringify(summary))

func lunar() -> void:
	var rows: Array = []
	var depth: float = 30000.0 / (pow(5.0, 1.0 / 3) - 1)
	var moment: float = 100e-9 * pow(depth, 3) / (EM.MU0 / (4 * PI))
	var speed := sqrt(2 * 580 * EM.QE / EM.MP)
	for model in ["vacuum", "confined"]:
		for seed_index in range(5):
			var c := Config.defaults()
			c.source_mode = "Local boundary"; c.compute_backend = "Native CPU"
			c.planet_field_enabled = false; c.field_model = model
			# Translated local flat patch: surface x=-1000 km; dipole buried depth km behind it.
			# The distant 1-km numerical absorber is irrelevant to the upstream first-crossing plane.
			c.radius_m = 2000.0; c.sat_distance_m = 1e6 - depth; c.sat_radius_m = 1000.0
			c.sat_moment_am2 = moment; c.sat_angle_deg = 90.0
			c.measurement_x_r = -500.0; c.measurement_halfheight_r = 90.0
			c.domain_upstream_r = 750.0; c.domain_downstream_r = 2.0; c.domain_halfheight_r = 200.0
			c.distance_au = 1.0; c.speed_m_s = speed; c.density_1au_m3 = 1.25e-9 / (EM.MP * speed * speed)
			c.temperature_1au_k = 1e4; c.electron_temperature_1au_k = 1e4
			c.imf_1au_t = 5e-9; c.imf_angle_deg = 0.0; c.imf_elevation_deg = 55.0
			c.tracers = 300; c.seed += 7919 * seed_index; c.dt_s = 0.02; c.max_substeps = 8192; c.substep_overflow = "retire"
			var rate: float = c.tracers * speed / ((c.domain_upstream_r + c.domain_downstream_r) * c.radius_m) * c.measurement_halfheight_r / c.domain_halfheight_r
			var timing := {"warm_s": 2.0 * 500000 / speed, "measure_s": 400 / rate}
			var result := Job.run_cell(c, timing, null)
			result.merge({"seed": c.seed, "seed_index": seed_index, "geometry": "Dipole", "distance_m": c.sat_distance_m, "moment": moment, "level": "Literature approximation", "surface_field_t": 100e-9, "field_at_30km_t": 20e-9, "burial_depth_m": depth, "config": c, "timing": timing})
			rows.append(result)
			IO.write_json("res://docs/validation/shield-lunar.json", {"rows": rows, "reference": {"authors": "Wieser et al.", "year": 2010, "doi": "10.1029/2009GL041721", "url": "https://arxiv.org/pdf/1011.4442", "observed_ena_reduction_pct": ">50 at 150-600 eV", "observed_diameter_km": 360, "observed_surface_b_nt": 100, "observed_b_at_30km_nt": 20, "observed_sw_energy_ev": 580, "observed_pdyn_npa": [1.0, 1.5]}, "assumptions": ["local flat surface; equatorial buried dipole fits two approximate field strengths", "midpoint pressure 1.25nPa; Ti=Te=10000K assumed, not measured", "2D first inward proton crossing, no regolith neutralization or ENA instrument response", "IMF 5nT at GSE azimuth125 mapped to local elevation55", "no data-driven fit of boundary pressure or alpha"]})
			print("LUNAR ", model, " seed ", seed_index, ": eta=", result.get("eta_particle_pct"), " retirement=", result.get("overflow_retired"))

func lunar_beams() -> void:
	var saved := IO.read_json("res://docs/validation/shield-lunar.json")
	var reports: Array = []
	for sample in saved.rows:
		if sample.seed_index != 0: continue
		var c: Dictionary = sample.config
		var engine := Particle.new(c, true)
		var particles: Array = []
		for i in range(1000):
			particles.append({"id": i, "born_time_s": 0.0, "p": EM.vec(-1.3e6, -180000 + 360000 * (i + 0.5) / 1000), "v": EM.vec(c.speed_m_s), "initial_v": EM.vec(c.speed_m_s), "mass": EM.MP, "charge": EM.QE, "weight": 1.0, "kind": "Protons", "measured": false})
		var turned := {}; var crossed := {}; var retired := 0
		for step in range(200):
			var output: Array = engine.accelerator.advance(c, Config.domain(c), particles, step * c.dt_s)
			particles = []
			for result in output:
				if result.has("error"): printerr(result.error); return
				var p: Dictionary = result.particle
				if result.count > 0: crossed[p.id] = true
				if p.v[0] < 0 and not crossed.has(p.id): turned[p.id] = true
				if result.get("overflow", false): retired += 1
				if result.alive: particles.append(p)
		reports.append({"field_model": c.field_model, "rays": 1000, "reflected_before_surface": turned.size(), "reflection_pct": turned.size() / 10.0, "first_surface_crossings": crossed.size(), "surface_reduction_pct": (1000 - crossed.size()) / 10.0, "retired": retired, "duration_s": 200 * c.dt_s, "method": "cold equal-weight rays uniformly spanning +/-180km; reflection = first vx<0 before first surface crossing; not ENA"})
	IO.write_json("res://docs/validation/shield-lunar-beams.json", {"reports": reports})
	print("LUNAR BEAMS: ", JSON.stringify(reports))
