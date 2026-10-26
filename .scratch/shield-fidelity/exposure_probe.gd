extends SceneTree
const Config = preload("res://scripts/model/config.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const Job = preload("res://scripts/shield/cell_job.gd")
const Confined = preload("res://scripts/shield/confined_field.gd")
const Scaling = preload("res://scripts/shield/scaling.gd")
const IO = preload("res://scripts/controller/data_io.gd")
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var base := Config.defaults(); base.field_model = "confined"; base.measurement_kind = "planet_exposure"
	base.temperature_1au_k = 1.0; base.electron_temperature_1au_k = 1.0; base.imf_1au_t = 0.0
	var c := Experiment.cell_config(base, "Dipole", 12 * base.radius_m, "Custom", 0.0, base.seed, 2, 80)
	var timing := Experiment.timing_for(c, 80)
	var row := Job.run_cell(c, timing, null)
	if row.has("error"): printerr(row.error); quit(1); return
	var model := Confined.new(c)
	var geometry: Dictionary = model.exposure(1e12)
	var wind := Scaling.upstream(c)
	var expected: float = wind.density_m3 * wind.speed_m_s * geometry.projected_width_m / geometry.length_m
	var sigma: float = sqrt(row.off_number_sq) / row.area_time_m2_s
	var accepted: bool = absf(row.off_particle_flux_m2_s - expected) <= 1.96 * sigma
	var data := {"config": c, "timing": timing, "result": row, "expected_flux_m2_s": expected, "observed_flux_m2_s": row.off_particle_flux_m2_s, "counting_sigma": sigma, "expected_in_95_interval": accepted, "projection_width_m": geometry.projected_width_m, "curve_length_m": geometry.length_m, "method": "cold ion beam: straight upstream projected width / radial-offset dayside curve length; exposure variance=sum(weights squared)"}
	IO.write_json("res://docs/validation/shield-exposure-probe.json", data)
	print("EXPOSURE: ", JSON.stringify(IO.clean_json(data)))
	print("VERIFICATION: %d passed, %d failed" % [1 if accepted else 0, 0 if accepted else 1])
	quit(0 if accepted else 1)
