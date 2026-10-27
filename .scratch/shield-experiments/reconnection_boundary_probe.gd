extends SceneTree
const Config = preload("res://scripts/model/config.gd")
const Confined = preload("res://scripts/shield/confined_field.gd")
const Fit = preload("res://scripts/shield/curved_shield_fit.gd")
const EM = preload("res://scripts/physics/em.gd")
const IO = preload("res://scripts/controller/data_io.gd")
func _initialize() -> void: run.call_deferred()

func run() -> void:
	var c := Config.defaults()
	c.source_mode = "Local boundary"
	c.field_model = "confined"
	c.satellite_enabled = false
	c.reconnection_entry = "literature"
	c.imf_angle_deg = 90.0
	var north := Confined.new(c)
	c.imf_angle_deg = -90.0
	var south := Confined.new(c)
	var table := Fit.table()
	var inside: Array = []
	var outside: Array = []
	var north_delta := 0.0
	var closed := Fit.coefficients(north.planet_sources, north.planet_r0[0])
	for j in range(Fit.SAMPLE_COUNT):
		var point := EM.vec(table.sample_positions[j][0] * north.planet_r0[0], table.sample_positions[j][1] * north.planet_r0[0])
		var unit := EM.vec(table.sample_normals[j][0], table.sample_normals[j][1])
		var raw := Confined.source_sum(north.planet_sources, point)
		var old := EM.add(raw, Fit.field(point, EM.vec(), north.planet_r0[0], north.planet_images[0]))
		var opened := EM.add(raw, Fit.field(point, EM.vec(), south.planet_r0[0], south.planet_images[0]))
		var ratio := EM.dot(opened, unit) / maxf(EM.length(opened), 1e-30)
		var theta := atan2(point[1], -point[0])
		if absf(theta) <= Fit.RECONNECTION_HALF_ANGLE: inside.append(ratio)
		else: outside.append(absf(ratio))
		var closed_field := EM.add(raw, Fit.field(point, EM.vec(), north.planet_r0[0], closed))
		north_delta = maxf(north_delta, EM.length(EM.add(old, EM.mul(closed_field, -1.0))))
	inside.sort(); outside.sort()
	var data := {"rate_proxy": Fit.RECONNECTION_RATE, "window_deg": rad_to_deg(Fit.RECONNECTION_HALF_ANGLE), "samples_in_window": inside.size(), "south_normal_ratio_min": inside.front(), "south_normal_ratio_median": (inside[(inside.size() - 1) / 2] + inside[inside.size() / 2]) * 0.5, "south_normal_ratio_max": inside.back(), "outside_abs_ratio_median": (outside[(outside.size() - 1) / 2] + outside[outside.size() / 2]) * 0.5, "north_minus_closed_max_t": north_delta, "method": "Actual GDScript field on 128 fit points, y axis is local magnetic north; fixed 17-image least-squares approximation of a sharp target window."}
	var error := IO.write_json("res://docs/validation/shield-experiments/reconnection-boundary.json", data)
	if not error.is_empty(): printerr(error); quit(1); return
	print("RECONNECTION BOUNDARY: ", JSON.stringify(data))
	quit()
