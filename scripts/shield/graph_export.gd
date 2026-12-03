extends RefCounted
## CPU raster export works in headless and desktop builds and does not depend
## on a captured window. Labels use the application's bundled Korean font.
const Lang = preload("res://scripts/shield/lang.gd")
const LabTheme = preload("res://scripts/shield/lab_theme.gd")
## PNG export always uses the light palette (presentations, print), whatever the UI theme is.
const INK := Color("2b3440")
const GRID := Color("dde1e7")
const BACKGROUND := Color("ffffff")

static func save_csv(chart: Control, path: String) -> String:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null: return "그래프 CSV 파일을 저장할 수 없습니다: " + path
	file.store_csv_line(PackedStringArray(["kind", "series", "color", "x", "y", "low_95", "high_95", "label"]))
	for series in chart.series:
		for point in series.points:
			var values := PackedStringArray(["point", str(series.get("name", "")), (series.get("color", INK) as Color).to_html(), _value(point.get("x")), _value(point.get("y")), _value(point.get("lo")), _value(point.get("hi")), ""])
			file.store_csv_line(values)
	for line in chart.references:
		file.store_csv_line(PackedStringArray(["reference", "", "", _value(line.value) if line.get("axis", 1) == 0 else "", _value(line.value) if line.get("axis", 1) == 1 else "", "", "", str(line.get("label", ""))]))
	file.flush()
	return "" if file.get_error() == OK else "그래프 CSV 쓰기 실패: " + path

static func _value(value: Variant) -> String:
	return "" if value == null or (value is float and not is_finite(value)) else str(value)

static func _line(image: Image, a: Vector2, b: Vector2, color: Color, width: int = 1, dashed: bool = false) -> void:
	var x0 := roundi(a.x); var y0 := roundi(a.y); var x1 := roundi(b.x); var y1 := roundi(b.y)
	var dx := absi(x1 - x0); var sx := 1 if x0 < x1 else -1
	var dy := -absi(y1 - y0); var sy := 1 if y0 < y1 else -1
	var error := dx + dy; var index := 0
	while true:
		if not dashed or index % 12 < 7:
			for yy in range(-width / 2, width / 2 + 1):
				for xx in range(-width / 2, width / 2 + 1):
					if x0 + xx >= 0 and x0 + xx < image.get_width() and y0 + yy >= 0 and y0 + yy < image.get_height(): image.set_pixel(x0 + xx, y0 + yy, color)
		if x0 == x1 and y0 == y1: break
		var twice := 2 * error
		if twice >= dy: error += dy; x0 += sx
		if twice <= dx: error += dx; y0 += sy
		index += 1

static func _circle(image: Image, center: Vector2, radius: int, color: Color) -> void:
	var cx := roundi(center.x); var cy := roundi(center.y)
	for y in range(-radius, radius + 1):
		for x in range(-radius, radius + 1):
			if x * x + y * y <= radius * radius and cx + x >= 0 and cx + x < image.get_width() and cy + y >= 0 and cy + y < image.get_height(): image.set_pixel(cx + x, cy + y, color)

static func _text(image: Image, text: String, x: int, baseline: int, size: int, color: Color, right: int, font: Font) -> void:
	var rids := font.get_rids()
	if rids.is_empty(): return
	var server := TextServerManager.get_primary_interface(); var rid: RID = rids[0]; var font_size := Vector2i(size, 0)
	var cursor := float(x)
	for i in range(text.length()):
		var glyph := server.font_get_glyph_index(rid, size, text.unicode_at(i), 0)
		server.font_render_glyph(rid, font_size, glyph)
		var index := server.font_get_glyph_texture_idx(rid, font_size, glyph)
		var uv: Rect2 = server.font_get_glyph_uv_rect(rid, font_size, glyph)
		var offset: Vector2 = server.font_get_glyph_offset(rid, font_size, glyph)
		var advance: Vector2 = server.font_get_glyph_advance(rid, size, glyph)
		if cursor + advance.x > right: break
		if index >= 0 and uv.size.x > 0 and uv.size.y > 0:
			var atlas: Image = server.font_get_texture_image(rid, font_size, index)
			for py in range(int(uv.size.y)):
				for px in range(int(uv.size.x)):
					var dest_x := roundi(cursor + offset.x) + px; var dest_y := baseline + roundi(offset.y) + py
					if dest_x < 0 or dest_x >= image.get_width() or dest_y < 0 or dest_y >= image.get_height(): continue
					var alpha := atlas.get_pixel(int(uv.position.x) + px, int(uv.position.y) + py).a * color.a
					if alpha > 0.0: image.set_pixel(dest_x, dest_y, image.get_pixel(dest_x, dest_y).lerp(Color(color.r, color.g, color.b, 1.0), alpha))
		cursor += advance.x

static func _screen(chart: Control, p: Vector2, plot: Rect2) -> Vector2:
	var transformed: Vector2 = chart._transform(p)
	var fraction: Vector2 = (transformed - chart._bounds.position) / chart._bounds.size
	return plot.position + Vector2(fraction.x, 1.0 - fraction.y) * plot.size

static func save_png(chart: Control, path: String) -> String:
	var image := render(chart)
	if image == null: return "그래프 범례가 너무 많아 그릴 수 없습니다. 표시할 채널이나 기록 수를 줄여 주세요."
	var result := image.save_png(path)
	return "" if result == OK else "PNG 저장 실패: " + path

## Several charts below each other in one PNG (e.g. one per measurement channel).
static func save_png_stack(charts: Array, path: String) -> String:
	if charts.is_empty(): return "그래프가 없습니다."
	var images: Array = []
	for chart in charts:
		var image := render(chart)
		if image == null: return "그래프 범례가 너무 많아 그릴 수 없습니다. 표시할 채널이나 기록 수를 줄여 주세요."
		images.append(image)
	return save_images(images, path)

## Stacks already rendered chart images (one per frame in the lab's export) and writes the PNG.
static func save_images(images: Array, path: String) -> String:
	if images.is_empty(): return "그래프가 없습니다."
	var total := 0
	for image in images: total += image.get_height()
	if total > 16000: return "그래프가 너무 많습니다. 채널을 줄여 주세요."
	var sheet := Image.create(1200, total, false, Image.FORMAT_RGBA8)
	var y := 0
	for image in images:
		sheet.blit_rect(image, Rect2i(0, 0, image.get_width(), image.get_height()), Vector2i(0, y))
		y += image.get_height()
	var result := sheet.save_png(path)
	return "" if result == OK else "PNG 저장 실패: " + path

static func render(chart: Control) -> Image:
	var width := 1200; var height := 650 + maxi(chart.series.size(), 1) * 26
	if height > 16000: return null
	var image := Image.create(width, height, false, Image.FORMAT_RGBA8); image.fill(BACKGROUND)
	var font: Font = Lang.font(); font.get_string_size("그래프 0123456789", HORIZONTAL_ALIGNMENT_LEFT, -1, 20)
	var plot := Rect2(105, 65, 1055, 455)
	_text(image, chart.y_title, 20, 28, 20, INK, width - 20, font)
	_text(image, chart.x_title, 105, 570, 20, INK, width - 20, font)
	if not chart._range():
		_text(image, chart.empty_text, 125, 150, 20, INK, width - 20, font)
	else:
		for axis in range(2):
			for tick in chart._ticks(axis):
				var f: float = (tick[0] - chart._bounds.position[axis]) / chart._bounds.size[axis]
				if axis == 0:
					var x: float = plot.position.x + f * plot.size.x
					_line(image, Vector2(x, plot.position.y), Vector2(x, plot.end.y), GRID)
					_text(image, str(tick[1]), roundi(x) - 18, roundi(plot.end.y) + 25, 16, INK, width - 20, font)
				else:
					var y: float = plot.end.y - f * plot.size.y
					_line(image, Vector2(plot.position.x, y), Vector2(plot.end.x, y), GRID)
					_text(image, str(tick[1]), 5, roundi(y) + 5, 16, INK, 100, font)
		for reference in chart.references:
			var axis: int = reference.get("axis", 1); var value: float = reference.value
			if not is_finite(value) or ((chart.log_x if axis == 0 else chart.log_y) and value <= 0): continue
			var transformed: float = log(value) / log(10.0) if (chart.log_x if axis == 0 else chart.log_y) else value
			var f: float = (transformed - chart._bounds.position[axis]) / chart._bounds.size[axis]
			if f < 0 or f > 1: continue
			var a := plot.position + Vector2(f * plot.size.x, 0) if axis == 0 else Vector2(plot.position.x, plot.end.y - f * plot.size.y)
			var b := Vector2(a.x, plot.end.y) if axis == 0 else Vector2(plot.end.x, a.y)
			var color: Color = LabTheme.adapt(reference.get("color", Color("dbad68")), true)
			_line(image, a, b, color, 1, true); _text(image, str(reference.get("label", "")), roundi(a.x) + 4, roundi(a.y) + 18, 14, color, width - 20, font)
		for series in chart.series:
			var color: Color = LabTheme.adapt(series.get("color", INK), true); var previous := Vector2.ZERO; var connected := false
			var band: bool = chart.is_band(series)
			if band:
				var tint := color.lerp(Color.WHITE, 0.78)
				var last: Variant = null
				for point in series.points:
					var now: Variant = null
					if point.has_all(["lo", "hi"]) and chart._valid(Vector2(point.x, point.lo)) and chart._valid(Vector2(point.x, point.hi)): now = [_screen(chart, Vector2(point.x, point.lo), plot), _screen(chart, Vector2(point.x, point.hi), plot)]
					if last != null and now != null:
						var x0 := roundi(last[0].x); var x1 := roundi(now[0].x)
						for x in range(x0, maxi(x1, x0 + 1) + 1):
							var f: float = 0.0 if x1 == x0 else float(x - x0) / float(x1 - x0)
							_line(image, Vector2(x, lerpf(last[0].y, now[0].y, f)), Vector2(x, lerpf(last[1].y, now[1].y, f)), tint)
					last = now
			for point in series.points:
				var p := Vector2(point.x, point.y)
				if not chart._valid(p): connected = false; continue
				var q := _screen(chart, p, plot)
				if series.get("bars", false) and chart._valid(Vector2(p.x, 0)):
					var baseline := _screen(chart, Vector2(p.x, 0), plot)
					var offset: float = series.get("bar_offset", 0.0)
					for bar in range(-3, 4): _line(image, q + Vector2(offset + bar, 0), baseline + Vector2(offset + bar, 0), color)
				if connected and series.get("line", true): _line(image, previous, q, color, 2)
				if series.get("dots", true): _circle(image, q, 4, color)
				if not band and point.has_all(["lo", "hi"]) and chart._valid(Vector2(p.x, point.lo)) and chart._valid(Vector2(p.x, point.hi)):
					var low := _screen(chart, Vector2(p.x, point.lo), plot); var high := _screen(chart, Vector2(p.x, point.hi), plot)
					_line(image, low, high, color); _line(image, low - Vector2(5, 0), low + Vector2(5, 0), color); _line(image, high - Vector2(5, 0), high + Vector2(5, 0), color)
				previous = q; connected = true
	for i in range(chart.series.size()):
		var series: Dictionary = chart.series[i]; var y := 615 + i * 26
		_line(image, Vector2(24, y - 6), Vector2(55, y - 6), LabTheme.adapt(series.get("color", INK), true), 2)
		_text(image, str(series.get("name", "")), 65, y, 17, INK, width - 20, font)
	return image
