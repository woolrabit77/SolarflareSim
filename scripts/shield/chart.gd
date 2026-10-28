extends Control
const Format = preload("res://scripts/shield/format.gd")
## Small SI-data chart with independent logarithmic axes and explicit intervals.
var series: Array = []
var references: Array = []
var log_x: bool = false
var log_y: bool = false
var x_title: String = ""
var y_title: String = ""
var empty_text: String = "측정값을 기다리는 중"
var _bounds := Rect2(0, 0, 1, 1)
var _plot := Rect2()
const INK := Color("b9cbe3")
const GRID := Color("26374d")

func _ready() -> void:
	custom_minimum_size = Vector2(220, 210)
	mouse_filter = Control.MOUSE_FILTER_PASS
	resized.connect(queue_redraw)

func set_data(values: Array, lines: Array = []) -> void:
	series = values.duplicate(true)
	references = lines.duplicate(true)
	queue_redraw()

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

func _ticks(axis: int) -> Array:
	var a: float = _bounds.position[axis]
	var b: float = a + _bounds.size[axis]
	var ticks: Array = []
	if log_x if axis == 0 else log_y:
		var stride := maxi(1, ceili((b - a) / 5.0))
		for exponent in range(ceili(a), floori(b) + 1, stride): ticks.append([float(exponent), "10^%d" % exponent])
	else:
		var raw := (b - a) / 4.0
		var magnitude := pow(10.0, floor(log(raw) / log(10.0)))
		var fraction := raw / magnitude
		var step := magnitude * (1.0 if fraction < 1.5 else (2.0 if fraction < 3.0 else (5.0 if fraction < 7.0 else 10.0)))
		var value := ceilf(a / step) * step
		while value <= b + step * 1e-6:
			ticks.append([value, Format.number(value, 3)]); value += step
	return ticks

func _label(at: Vector2, value: String, color: Color = INK, font_size: int = 11) -> void:
	draw_string(get_theme_default_font(), at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func _draw() -> void:
	draw_style_box(get_theme_stylebox("panel", "PanelContainer"), Rect2(Vector2.ZERO, size))
	_plot = Rect2(57, 23, maxf(size.x - 75, 30), maxf(size.y - 82, 30))
	_label(Vector2(10, 15), y_title)
	_label(Vector2(57, size.y - 28), x_title)
	if not _range():
		_label(_plot.position + Vector2(0, 50), empty_text)
		return
	for axis in range(2):
		for tick in _ticks(axis):
			var f: float = (tick[0] - _bounds.position[axis]) / _bounds.size[axis]
			if axis == 0:
				var x: float = _plot.position.x + f * _plot.size.x
				draw_line(Vector2(x, _plot.position.y), Vector2(x, _plot.end.y), GRID)
				_label(Vector2(x - 13, _plot.end.y + 16), tick[1])
			else:
				var y: float = _plot.end.y - f * _plot.size.y
				draw_line(Vector2(_plot.position.x, y), Vector2(_plot.end.x, y), GRID)
				_label(Vector2(3, y + 4), tick[1])
	for line in references:
		var axis: int = line.get("axis", 1)
		var value: float = line.value
		if (log_x if axis == 0 else log_y) and value <= 0: continue
		var transformed: float = log(value) / log(10.0) if (log_x if axis == 0 else log_y) else value
		var fraction: float = (transformed - _bounds.position[axis]) / _bounds.size[axis]
		if fraction < 0 or fraction > 1: continue
		var color: Color = line.get("color", Color("dbad68"))
		var a := _plot.position + Vector2(fraction * _plot.size.x, 0) if axis == 0 else Vector2(_plot.position.x, _plot.end.y - fraction * _plot.size.y)
		var b := Vector2(a.x, _plot.end.y) if axis == 0 else Vector2(_plot.end.x, a.y)
		draw_dashed_line(a, b, color, 1, 4)
		_label(a + Vector2(3, 12), line.get("label", ""), color, 10)
	for s in series:
		var previous := Vector2.ZERO
		var connected := false
		var color: Color = s.get("color", Color("65d2df"))
		for item in s.points:
			var p := Vector2(item.x, item.y)
			if not _valid(p): connected = false; continue
			var q := _screen(p)
			if s.get("bars", false) and _valid(Vector2(p.x, 0.0)):
				var baseline := _screen(Vector2(p.x, 0.0))
				var offset: float = s.get("bar_offset", 0.0)
				draw_rect(Rect2(q.x + offset - 3.0, minf(q.y, baseline.y), 6.0, absf(q.y - baseline.y)), color)
			if connected and s.get("line", true): draw_line(previous, q, color, 1.6, true)
			if s.get("dots", true): draw_circle(q, 2.8, color, true, -1, true)
			if item.has_all(["lo", "hi"]) and _valid(Vector2(p.x, item.lo)) and _valid(Vector2(p.x, item.hi)):
				var lo := _screen(Vector2(p.x, item.lo)); var hi := _screen(Vector2(p.x, item.hi))
				draw_line(lo, hi, color, 1, true)
				draw_line(lo - Vector2(3, 0), lo + Vector2(3, 0), color)
				draw_line(hi - Vector2(3, 0), hi + Vector2(3, 0), color)
			previous = q; connected = true
	var legend_x := 8.0
	for s in series:
		var title: String = s.get("name", "")
		var width: float = get_theme_default_font().get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 15
		if legend_x + width > size.x: break
		_label(Vector2(legend_x, size.y - 9), title, s.get("color", INK), 10)
		legend_x += width

func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouseMotion: return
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
