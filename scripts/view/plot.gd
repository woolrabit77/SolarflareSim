extends Control
const Num = preload("res://scripts/model/number_format.gd")
var sim: RefCounted
var metric: String = "Flux"
var font := ThemeDB.fallback_font

func _ready() -> void:
	custom_minimum_size = Vector2(260, 170)

func _draw() -> void:
	draw_style_box(panel_style(), Rect2(Vector2.ZERO, size))
	if sim == null or sim.history.size() < 2:
		draw_string(font, Vector2(15, 75), "Run to collect samples", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("8ca5ba"))
		return
	var area := Rect2(45, 22, size.x - 58, size.y - 55)
	draw_line(area.position, Vector2(area.position.x, area.end.y), Color("a5b6c6"))
	draw_line(Vector2(area.position.x, area.end.y), area.end, Color("a5b6c6"))
	var keys := ["off_particle_flux_m2_s", "particle_flux_m2_s"] if metric == "Flux" else ["dynamic_pressure_pa"]
	var ymax := 1e-30
	var history: Array = sim.history.filter(func(item): return item.time_s <= sim.on.time_s and int(item.get("segment",0))<=sim.live_events.size())
	if history.size() < 2:
		return
	var start_index := maxi(0, history.size() - 600)
	for i in range(start_index, history.size()):
		for key in keys:
			var value: float = history[i].get(key, NAN)
			if is_finite(value):
				ymax = maxf(ymax, value)
	var tmin: float = history[start_index].time_s
	var tmax: float = history.back().time_s
	var colors := [Color("8697ab"), Color("10a591")] if metric == "Flux" else [Color("e19555")]
	for k in range(keys.size()):
		var points := PackedVector2Array()
		for i in range(start_index, history.size()):
			var value: float = history[i].get(keys[k], NAN)
			if is_finite(value):
				points.append(Vector2(area.position.x + (history[i].time_s - tmin) / maxf(tmax - tmin, 1e-20) * area.size.x, area.end.y - value / ymax * area.size.y))
		if points.size() > 1:
			draw_polyline(points, colors[k], 1.7, true)
	draw_string(font, Vector2(5, 20), Num.number(ymax * (1e9 if metric == "Pressure" else 1.0), 2), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("667e93"))
	draw_string(font, Vector2(45, size.y - 13), "%s → %s s" % [Num.number(tmin, 3), Num.number(tmax, 3)], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("667e93"))
	draw_string(font, Vector2(45, 15), "Cumulative flux /m²/s   OFF • ON" if metric == "Flux" else "Dynamic pressure · nPa", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("516d85"))

func panel_style() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color("0c141f")
	box.corner_radius_top_left = 8
	box.corner_radius_top_right = 8
	box.corner_radius_bottom_left = 8
	box.corner_radius_bottom_right = 8
	return box
