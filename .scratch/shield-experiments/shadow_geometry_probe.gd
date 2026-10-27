extends SceneTree
const Config = preload("res://scripts/model/config.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const Confined = preload("res://scripts/shield/confined_field.gd")
const Shadow = preload("res://scripts/shield/shadow_pressure.gd")
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var base := Config.defaults()
	base.field_model = "confined"; base.measurement_kind = "planet_exposure"; base.shadow_pressure_enabled = true
	for distance in [15.0, 30.0, 100.0]:
		for moment in [1e20, 1e21, 1e22, 1e23, 1e24, 1e25]:
			var c := Experiment.cell_config(base, "Dipole", distance * base.radius_m, "Quiet", moment, base.seed, 2, 80)
			var model := Confined.new(c)
			var result := Shadow.probe(c, model.planet_r0[0])
			print("PROBE distance=", distance, " moment=", moment, " bubble_rp=", model.satellite_r0[0] / base.radius_m, " ", JSON.stringify(result))
	quit()
