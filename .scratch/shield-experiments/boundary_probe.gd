extends SceneTree
const Config = preload("res://scripts/model/config.gd")
const Fields = preload("res://scripts/physics/fields.gd")
const Confined = preload("res://scripts/shield/confined_field.gd")
const EM = preload("res://scripts/physics/em.gd")
const IO = preload("res://scripts/controller/data_io.gd")
func _initialize() -> void: run.call_deferred()

func old_image(model: RefCounted, point: PackedFloat64Array, r0: float) -> PackedFloat64Array:
	var m: PackedFloat64Array = model.planet_sources[0].moment
	return EM.dipole(EM.add(point, EM.vec(2.0 * r0)), EM.vec(-m[0], m[1], m[2]), model.c.radius_m)

func evaluate(angle: float, elevation: float, old: bool) -> Dictionary:
	var c := Config.defaults()
	c.source_mode = "Local boundary"
	c.field_model = "confined"
	c.satellite_enabled = false
	c.planet_angle_deg = angle
	c.planet_elevation_deg = elevation
	var fields := Fields.new(c)
	var model := Confined.new(c)
	var r0: float = model.planet_r0[0]
	var nose := EM.vec(-r0)
	var nose_raw: PackedFloat64Array = fields.planet_field(nose)
	var nose_image := old_image(model, nose, r0) if old else Confined.image_sum(model.planet_sources, nose, EM.vec(), r0)
	var nose_field := EM.length(EM.add(nose_raw, nose_image))
	var values: Array = []
	for i in range(64):
		var theta := -PI + TAU * (i + 0.5) / 64.0
		var radius := r0 * pow(2.0 / (1.0 + cos(theta)), Confined.ALPHA)
		var point := EM.vec(-radius * cos(theta), radius * sin(theta))
		var correction := old_image(model, point, r0) if old else Confined.image_sum(model.planet_sources, point, EM.vec(), r0)
		var b := EM.add(fields.planet_field(point), correction)
		if EM.length(b) < 0.1 * nose_field: continue
		var normal := Confined.boundary_normal(point)
		values.append(absf(EM.dot(b, normal)) / EM.length(b))
	values.sort()
	var median: float = (values[(values.size() - 1) / 2] + values[values.size() / 2]) * 0.5
	var p95: float = values[mini(ceili(0.95 * values.size()) - 1, values.size() - 1)]
	return {"planet_angle_deg": angle, "planet_elevation_deg": elevation, "samples_used": values.size(), "samples_total": 64, "median": median, "p95": p95, "nose_ratio": nose_field / EM.length(nose_raw)}

func run() -> void:
	var cases := []
	for axis in [[37.0, 21.0], [79.0, 0.0], [90.0, 0.0]]:
		cases.append({"planar": evaluate(axis[0], axis[1], true), "curved": evaluate(axis[0], axis[1], false)})
	var result := {"cases": cases, "method": "64 full-curve midpoint samples; exclude |B| < 0.1 of each model's nose |B|; compare boundary to source field at nose; no fitting to the pass threshold", "limitations": "2D meridian normal only; out-of-plane z component is not constrained by the normal-field fit"}
	var error := IO.write_json("res://docs/validation/shield-experiments/curved-boundary.json", result)
	if not error.is_empty(): printerr(error); quit(1); return
	print("BOUNDARY: ", JSON.stringify(result))
	quit()
