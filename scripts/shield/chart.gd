extends Control
const Format = preload("res://scripts/shield/format.gd")
const LabTheme = preload("res://scripts/shield/lab_theme.gd")
## Small SI-data chart with independent logarithmic axes and explicit intervals.
## Colours come from the "Chart" type of the active theme (so light/dark follow the UI);
## `compact` drops the y title row (the panel header carries it) and shows a legend only for
## several series.
var series: Array = []
var references: Array = []
var log_x: bool = false
var log_y: bool = false
var x_title: String = ""
var y_title: String = ""
var empty_text: String = "측정값을 기다리는 중"
var compact: bool = false
var _bounds := Rect2(0, 0, 1, 1)
var _plot := Rect2()
var _hover_x: float = -1.0
const FS := 12
const SUPERSCRIPT := "⁰¹²³⁴⁵⁶⁷⁸⁹"

func _ready() -> void:
	if custom_minimum_size == Vector2.ZERO: custom_minimum_size = Vector2(220, 210)
	mouse_filter = Control.MOUSE_FILTER_PASS
	resized.connect(queue_redraw)

func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED: queue_redraw()
	elif what == NOTIFICATION_MOUSE_EXIT: _hover_x = -1.0; queue_redraw()

func set_data(values: Array, lines: Array = []) -> void:
	series = values.duplicate(true)
	references = lines.duplicate(true)
	queue_redraw()

func _pal(key: String) -> Color:
	var fallback: Dictionary = LabTheme.DARK
	var map := {"bg": "chart_bg", "grid": "chart_grid", "axis": "chart_axis", "ink": "text2"}
	if has_theme_color(key, "Chart"): return get_theme_color(key, "Chart")
	return fallback[map.get(key, key)]

func _light() -> bool:
	return has_theme_constant("light", "Chart") and get_theme_constant("light", "Chart") == 1

func _valid(p: Vector2) -> bool:
	return is_finite(p.x) and is_finite(p.y) and (not log_x or p.x > 0.0) and (not log_y or p.y > 0.0)

func _transform(p: Vector2) -> Vector2:
	return Vector2(log(p.x) / log(10.0) if log_x else p.x, log(p.y) / log(10.0) if log_y else p.y)

func _screen(p: Vector2) -> Vector2:
	var v := (_transform(p) - _bounds.position) / _bounds.size
	return _plot.position + Vector2(v.x, 1.0 - v.y) * _plot.size

func _range() -> bool:
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for s in series:
		for item in s.points:
			var p := Vector2(item.x, item.y)
			if not _valid(p): continue
			var q := _transform(p)
			low = low.min(q); high = high.max(q)
			for key in ["lo", "hi"]:
				if item.has(key) and _valid(Vector2(p.x, item[key])):
					q = _transform(Vector2(p.x, item[key]))
					low = low.min(q); high = high.max(q)
	if not is_finite(low.x): return false
	for line in references:
		var axis: int = line.get("axis", 1)
		var value: float = line.value
		if not is_finite(value) or ((log_x if axis == 0 else log_y) and value <= 0): continue
		var transformed: float = log(value) / log(10.0) if (log_x if axis == 0 else log_y) else value
		low[axis] = minf(low[axis], transformed); high[axis] = maxf(high[axis], transformed)
	for axis in range(2):
		if high[axis] - low[axis] < 1e-9:
			low[axis] -= 0.5; high[axis] += 0.5
		var padding: float = (high[axis] - low[axis]) * 0.07
		low[axis] -= padding; high[axis] += padding
	_bounds = Rect2(low, high - low)
	return true

static func _power_label(exponent: int) -> String:
	var text := "10"
	for ch in str(absi(exponent)): text += SUPERSCRIPT[int(ch)]
	return text if exponent >= 0 else "10⁻" + text.substr(2)

func _ticks(axis: int) -> Array:
	var a: float = _bounds.position[axis]
	var b: float = a + _bounds.size[axis]
	var ticks: Array = []
	if log_x if axis == 0 else log_y:
		var stride := maxi(1, ceili((b - a) / 5.0))
		for exponent in range(ceili(a), floori(b) + 1, stride): ticks.append([float(exponent), _power_label(exponent)])
	else:
		var raw := (b - a) / (4.0 if axis == 1 or size.x > 260 else 3.0)
		var magnitude := pow(10.0, floor(log(raw) / log(10.0)))
		var fraction := raw / magnitude
		var step := magnitude * (1.0 if fraction < 1.5 else (2.0 if fraction < 3.0 else (5.0 if fraction < 7.0 else 10.0)))
		var value := ceilf(a / step) * step
		# One exponent and one number of decimals for the whole axis ("8.0 e11, 1.0 e12" never mixes).
		var big := maxf(absf(a), absf(b))
		var power: int = floori(log(big) / log(10.0)) if big > 0.0 else 0
		var common := power >= 5 or power <= -3
		while value <= b + step * 1e-6:
			if absf(value) < step * 1e-6: ticks.append([0.0, "0"])
			elif common:
				var scale := pow(10.0, power)
				var decimals := clampi(-floori(log(step / scale) / log(10.0) + 1e-9), 0, 6)
				ticks.append([value, ("%." + str(decimals) + "f e%d") % [value / scale, power]])
			else: ticks.append([value, Format.number(value, 3)])
			value += step
	return ticks

func _text_width(value: String, font_size: int = FS) -> float:
	return get_theme_default_font().get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x

func _label(at: Vector2, value: String, color: Color, font_size: int = FS, align: int = 0) -> void:
	# align: 0 left, 1 centre, 2 right (at is the baseline anchor)
	var x := at.x - (_text_width(value, font_size) * (0.5 if align == 1 else (1.0 if align == 2 else 0.0)))
	draw_string(get_theme_default_font(), Vector2(x, at.y), value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

## A series with an interval on (nearly) every point of a dense curve is drawn as a band, not as error bars.
static func is_band(s: Dictionary) -> bool:
	var points: Array = s.points
	if points.size() < 6: return false
	var with_interval := 0
	for item in points:
		if item.has_all(["lo", "hi"]): with_interval += 1
	return with_interval * 10 >= points.size() * 6

func _draw_band(s: Dictionary, color: Color) -> void:
	var fill := Color(color, 0.2)
	var previous: Variant = null
	for item in s.points:
		var current: Variant = null
		if item.has_all(["lo", "hi"]) and _valid(Vector2(item.x, item.lo)) and _valid(Vector2(item.x, item.hi)):
			current = [_screen(Vector2(item.x, item.lo)), _screen(Vector2(item.x, item.hi))]
		if previous != null and current != null:
			draw_colored_polygon(PackedVector2Array([previous[0], previous[1], current[1], current[0]]), fill)
		previous = current

func _series_color(s: Dictionary) -> Color:
	return LabTheme.adapt(s.get("color", Color("65d2df")), _light())

func _draw() -> void:
	var ink := _pal("ink"); var muted := _pal("muted"); var grid := _pal("grid"); var axis_color := _pal("axis")
	var panel := StyleBoxFlat.new()
	panel.bg_color = _pal("bg"); panel.border_color = _pal("border"); panel.set_border_width_all(1); panel.set_corner_radius_all(5)
	draw_style_box(panel, Rect2(Vector2.ZERO, size))
	var show_legend := series.size() > 1 or (not compact and not series.is_empty())
	var top := 10.0
	if not compact and not y_title.is_empty(): top += 18.0
	if show_legend or (compact and not x_title.is_empty()): top += 18.0
	var bottom := 24.0 + (0.0 if compact else (20.0 if not x_title.is_empty() else 0.0))
	_plot = Rect2(60, top, maxf(size.x - 60 - 14, 30), maxf(size.y - top - bottom, 30))
	var row := 8.0
	if not compact and not y_title.is_empty():
		_label(Vector2(12, row + 12), y_title, ink)
		row += 18.0
	var legend_limit := size.x - 12.0 - (_text_width(x_title) + 12.0 if compact and not x_title.is_empty() else 0.0)
	if compact and not x_title.is_empty(): _label(Vector2(size.x - 12, row + 12), x_title, muted, FS, 2)
	if show_legend:
		var legend_x := 12.0
		for s in series:
			var title: String = s.get("name", "")
			var width := _text_width(title) + 30.0
			if legend_x + width > legend_limit: break
			var color := _series_color(s)
			draw_line(Vector2(legend_x, row + 7), Vector2(legend_x + 14, row + 7), color, 2.0, true)
			_label(Vector2(legend_x + 19, row + 12), title, ink)
			legend_x += width
	if not _range():
		_label(_plot.get_center() + Vector2(0, 4), empty_text, muted, FS, 1)
		return
	for ax in range(2):
		for tick in _ticks(ax):
			var f: float = (tick[0] - _bounds.position[ax]) / _bounds.size[ax]
			if f < -1e-6 or f > 1.0 + 1e-6: continue
			if ax == 0:
				var x: float = _plot.position.x + f * _plot.size.x
				draw_line(Vector2(x, _plot.position.y), Vector2(x, _plot.end.y), grid, 1.0)
				_label(Vector2(clampf(x, 20.0, size.x - 20.0), _plot.end.y + 16), tick[1], ink, FS, 1)
			else:
				var y: float = _plot.end.y - f * _plot.size.y
				draw_line(Vector2(_plot.position.x, y), Vector2(_plot.end.x, y), grid, 1.0)
				_label(Vector2(_plot.position.x - 7, y + 4), tick[1], ink, FS, 2)
	draw_line(_plot.position + Vector2(0, _plot.size.y), _plot.end, axis_color, 1.0)
	draw_line(_plot.position, _plot.position + Vector2(0, _plot.size.y), axis_color, 1.0)
	if not compact and not x_title.is_empty(): _label(Vector2(_plot.end.x, size.y - 8), x_title, ink, FS, 2)
	var placed_labels: Array = [] # reference labels never overlap: a label that would is left out
	for line in references:
		var ax: int = line.get("axis", 1)
		var value: float = line.value
		if (log_x if ax == 0 else log_y) and value <= 0: continue
		var transformed: float = log(value) / log(10.0) if (log_x if ax == 0 else log_y) else value
		var fraction: float = (transformed - _bounds.position[ax]) / _bounds.size[ax]
		if fraction < 0 or fraction > 1: continue
		var color := LabTheme.adapt(line.get("color", _pal("amber")), _light())
		var a := _plot.position + Vector2(fraction * _plot.size.x, 0) if ax == 0 else Vector2(_plot.position.x, _plot.end.y - fraction * _plot.size.y)
		var b := Vector2(a.x, _plot.end.y) if ax == 0 else Vector2(_plot.end.x, a.y)
		draw_dashed_line(a, b, color, 1.0, 4)
		var text: String = line.get("label", "")
		if not text.is_empty():
			var width := _text_width(text)
			var at := Vector2(minf(a.x + 4, _plot.end.x - width - 6), a.y + 13) if ax == 0 else Vector2(_plot.position.x + 6, a.y - 5)
			var label_box := Rect2(at + Vector2(-3, -12), Vector2(width + 6, 16))
			var clash := false
			for other in placed_labels: clash = clash or label_box.grow(2.0).intersects(other)
			if clash: continue
			placed_labels.append(label_box)
			var pill := StyleBoxFlat.new()
			pill.bg_color = Color(_pal("bg"), 0.85); pill.set_corner_radius_all(3)
			draw_style_box(pill, Rect2(at + Vector2(-3, -12), Vector2(width + 6, 16)))
			_label(at, text, color)
	for s in series:
		var previous := Vector2.ZERO
		var connected := false
		var color := _series_color(s)
		var band := is_band(s)
		if band: _draw_band(s, color)
		var dots: bool = s.get("dots", true) and s.points.size() <= 80
		for item in s.points:
			var p := Vector2(item.x, item.y)
			if not _valid(p): connected = false; continue
			var q := _screen(p)
			if s.get("bars", false) and _valid(Vector2(p.x, 0.0)):
				var baseline := _screen(Vector2(p.x, 0.0))
				var offset: float = s.get("bar_offset", 0.0)
				draw_rect(Rect2(q.x + offset - 3.0, minf(q.y, baseline.y), 6.0, absf(q.y - baseline.y)), color)
			if connected and s.get("line", true): draw_line(previous, q, color, 1.6, true)
			if dots or not s.get("line", true): draw_circle(q, 2.8, color, true, -1, true)
			if not band and item.has_all(["lo", "hi"]) and _valid(Vector2(p.x, item.lo)) and _valid(Vector2(p.x, item.hi)):
				var lo := _screen(Vector2(p.x, item.lo)); var hi := _screen(Vector2(p.x, item.hi))
				draw_line(lo, hi, color, 1, true)
				draw_line(lo - Vector2(3, 0), lo + Vector2(3, 0), color)
				draw_line(hi - Vector2(3, 0), hi + Vector2(3, 0), color)
			previous = q; connected = true
	if _hover_x >= _plot.position.x and _hover_x <= _plot.end.x:
		draw_line(Vector2(_hover_x, _plot.position.y), Vector2(_hover_x, _plot.end.y), axis_color, 1.0)

func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouseMotion: return
	var inside: bool = _plot.has_point(event.position)
	var hover: float = event.position.x if inside else -1.0
	if hover != _hover_x:
		_hover_x = hover
		queue_redraw()
	var distance := 20.0
	var description := ""
	for s in series:
		for item in s.points:
			if not _valid(Vector2(item.x, item.y)): continue
			var d := _screen(Vector2(item.x, item.y)).distance_to(event.position)
			if d < distance:
				distance = d
				description = "%s\nx = %s\ny = %s" % [s.get("name", ""), Format.number(item.x, 5), Format.number(item.y, 5)]
				if item.has_all(["lo", "hi"]): description += "\n95%%: [%s, %s]" % [Format.number(item.lo), Format.number(item.hi)]
	tooltip_text = description
