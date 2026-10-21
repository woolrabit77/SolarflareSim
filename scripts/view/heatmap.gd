extends Control
const Num = preload("res://scripts/model/number_format.gd")
var sweep: RefCounted
var font := ThemeDB.fallback_font

func _ready() -> void:
	custom_minimum_size = Vector2(260, 150)
	tooltip_text = "Rows: dipole moment/field strength; columns: satellite distance. N/A means zero baseline crossings. Negative values mean increased local flux. Sparse samples are not a feasibility result."

func _draw() -> void:
	if sweep == null or sweep.distances.is_empty():
		draw_string(font, Vector2(10, 65), "Start a sweep to populate the heatmap", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("677d92"))
		return
	var cols: int = sweep.distances.size()
	var rows: int = sweep.moments.size()
	var cell := Vector2((size.x - 72) / cols, (size.y - 30) / rows)
	for row in range(rows):
		draw_string(font, Vector2(2, 35 + row * cell.y), Num.number(sweep.moments[row], 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("516d85"))
		for col in range(cols):
			var i := row * cols + col
			var value := NAN
			if i < sweep.results.size():
				value = sweep.results[i].particle_pct
			var color := Color("e8edf3")
			if is_finite(value):
				color = Color("e8f0f4").lerp(Color("39b5a4") if value >= 0 else Color("dd8c75"), clampf(absf(value) / 100.0, 0.0, 1.0))
			var rect := Rect2(Vector2(70, 15) + Vector2(col, row) * cell, cell - Vector2(3, 3))
			draw_rect(rect, color)
			var label := "N/A" if i < sweep.results.size() else "…"
			if is_finite(value):
				label = "%.0f%%" % value
			draw_string(font, rect.position + Vector2(7, cell.y * 0.57), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("28455d"))
	for col in range(cols):
		draw_string(font, Vector2(73 + col * cell.x, size.y - 2), "%s Mm" % Num.number(sweep.distances[col] / 1e6, 3), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("516d85"))
