extends Control
const EM = preload("res://scripts/physics/em.gd")
const Fields = preload("res://scripts/physics/fields.gd")
const Geometry = preload("res://scripts/view/field_geometry.gd")
const Format = preload("res://scripts/shield/format.gd")
const Lang = preload("res://scripts/ui/language.gd")
signal observation_changed(point: Vector2)
var config: Dictionary = {}
var summary: Dictionary = {}
var frame: Dictionary = {}
var layers := {"map": true, "lines": true, "particles": true, "tails": true, "impacts": true, "gate": true, "bubble": true, "shadow": true, "magnetopause": true, "grid": true, "axis": true}
var center := Vector2(-5, 0)
var pixels_per_r: float = 25.0
var camera_angle: float = 0.0
var observation := Vector2(-1.1, 0)
var trails: Dictionary = {}
var _last_time: float = -1.0
var _revision: int = 0
var _dirty: bool = true
var _field_task: int = -1
var _field_job: RefCounted
var _map: Texture2D
var _vertices := PackedVector3Array()
var _dragging: bool = false
const GOLD := Color("efc873")
const CYAN := Color("65d5e2")

class FieldJob extends RefCounted:
	var c: Dictionary
	var epoch: float
	var viewport: Vector2
	var camera_center: Vector2
	var scale_r: float
	var angle: float
	var revision: int
	var map_enabled: bool
	var shield: bool = true
	var lines_enabled: bool
	var result: Dictionary = {}
	func run() -> void:
		var f := Fields.new(c)
		var image: Image
		if map_enabled:
			image = Image.create_empty(160, 100, false, Image.FORMAT_RGBA8)
			for y in range(100):
				for x in range(160):
					var screen := Vector2((x + 0.5) / 160.0, (y + 0.5) / 100.0) * viewport
					var offset := (screen - viewport * 0.5) / scale_r
					var world := camera_center + Vector2(offset.x, -offset.y).rotated(-angle)
					var b := EM.length(f.magnetic(EM.vec(world.x * c.radius_m, world.y * c.radius_m), epoch, shield))
					var v := clampf((log(maxf(b, 1e-12)) / log(10.0) + 10.0) / 7.0, 0, 1)
					var color := Color("101d30").lerp(Color("165e78"), minf(v * 2.0, 1.0))
					if v > 0.5: color = color.lerp(Color("966b8b"), (v - 0.5) * 2.0)
					image.set_pixel(x, y, color)
		var vertices := PackedVector3Array()
		if lines_enabled:
			var geometry := Geometry.new()
			geometry.generate(c, epoch, "Combined", 22, f.domain())
			vertices = geometry.result.vertices
		result = {"image": image, "vertices": vertices, "revision": revision}

func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	resized.connect(_invalidate)
	tooltip_text = "휠: 확대 · 우클릭/가운데 드래그: 이동 · Shift+휠, Q/E: 회전 · 클릭: 관측점"

func set_config(c: Dictionary, values: Dictionary) -> void:
	config = c.duplicate(true)
	summary = values.duplicate(true)
	_invalidate()

func set_frame(value: Dictionary) -> void:
	frame = value
	var epoch: float = frame.get("time_s", 0.0)
	if epoch != _last_time:
		if epoch < _last_time: trails.clear()
		var alive := {}
		var points: PackedVector2Array = frame.get("points", PackedVector2Array())
		var ids: PackedInt32Array = frame.get("ids", PackedInt32Array())
		for i in range(ids.size()):
			var id: int = ids[i]
			alive[id] = true
			if not trails.has(id): trails[id] = []
			trails[id].append(points[i])
			if trails[id].size() > 24: trails[id].pop_front()
		for id in trails.keys():
			if not alive.has(id): trails.erase(id)
		_last_time = epoch
	queue_redraw()

func set_layer(key: String, enabled: bool) -> void:
	layers[key] = enabled
	if key in ["map", "lines"]: _invalidate()
	queue_redraw()

func _invalidate() -> void:
	_revision += 1
	_dirty = true
	_map = null
	_vertices.clear()
	queue_redraw()

func _process(_delta: float) -> void:
	if _field_task >= 0:
		if not WorkerThreadPool.is_task_completed(_field_task): return
		WorkerThreadPool.wait_for_task_completion(_field_task)
		_field_task = -1
		var result: Dictionary = _field_job.result
		if result.revision == _revision:
			if result.image != null: _map = ImageTexture.create_from_image(result.image)
			_vertices = result.vertices
			queue_redraw()
	if _dirty and not config.is_empty() and size.x > 0 and size.y > 0:
		_dirty = false
		_field_job = FieldJob.new()
		_field_job.c = config.duplicate(true)
		# This steady-state field layer is independent of the particle arrival front.
		_field_job.epoch = maxf(frame.get("time_s", 0.0), config.distance_au * EM.AU / config.speed_m_s + 1e5)
		_field_job.viewport = size
		_field_job.camera_center = center
		_field_job.scale_r = pixels_per_r
		_field_job.angle = camera_angle
		_field_job.revision = _revision
		_field_job.map_enabled = layers.map
		_field_job.shield = config.get("shield_on", true)
		_field_job.lines_enabled = layers.lines
		_field_task = WorkerThreadPool.add_task(_field_job.run, false, "Shield field graphics")

func _exit_tree() -> void:
	if _field_task >= 0: WorkerThreadPool.wait_for_task_completion(_field_task)

func world_to_screen(p: Vector2) -> Vector2:
	var d := (p - center).rotated(camera_angle) * pixels_per_r
	return size * 0.5 + Vector2(d.x, -d.y)

func screen_to_world(p: Vector2) -> Vector2:
	var d := (p - size * 0.5) / pixels_per_r
	return center + Vector2(d.x, -d.y).rotated(-camera_angle)

func focus_all() -> void:
	if config.is_empty(): return
	var distance: float = config.sat_distance_m / config.radius_m
	center = Vector2(-distance * 0.5, 0)
	camera_angle = 0
	pixels_per_r = minf(size.x / (distance + 8.0), size.y / maxf(12, config.measurement_halfheight_r * 3))
	_invalidate()

func focus_planet() -> void:
	center = Vector2.ZERO
	pixels_per_r = minf(size.x / 16, size.y / 14)
	_invalidate()

func focus_satellite() -> void:
	if config.is_empty(): return
	center = Vector2(-config.sat_distance_m / config.radius_m, 0)
	var radius: float = summary.get("bubble_m", NAN) / config.radius_m
	pixels_per_r = minf(size.x, size.y) / maxf(4, radius * 3.5 if is_finite(radius) else 4)
	_invalidate()

func rotate_camera(amount: float) -> void:
	camera_angle += amount
	_invalidate()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]: _dragging = event.pressed
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var sign_dir := 1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0
			if event.shift_pressed: rotate_camera(sign_dir * 0.1)
			else:
				var before := screen_to_world(event.position)
				pixels_per_r = clampf(pixels_per_r * pow(1.18, sign_dir), 0.3, 20000)
				center += before - screen_to_world(event.position)
				_invalidate()
			accept_event()
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			grab_focus()
			observation = screen_to_world(event.position)
			observation_changed.emit(observation)
			queue_redraw()
	if event is InputEventMouseMotion and _dragging:
		center += screen_to_world(Vector2.ZERO) - screen_to_world(event.relative)
		_invalidate()

func _text(at: Vector2, value: String, color: Color = Color("a4b8d2"), font_size: int = 12) -> void:
	draw_string(get_theme_default_font(), at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func _world_line(a: Vector2, b: Vector2, color: Color, dashed: bool = false) -> void:
	if dashed: draw_dashed_line(world_to_screen(a), world_to_screen(b), color, 1.2, 6)
	else: draw_line(world_to_screen(a), world_to_screen(b), color, 1.0, true)

func _ring(origin: Vector2, radius: float, color: Color) -> void:
	for i in range(48):
		var a: float = TAU * i / 48.0
		var b: float = TAU * (i + 0.55) / 48.0
		_world_line(origin + Vector2.from_angle(a) * radius, origin + Vector2.from_angle(b) * radius, color)

func _draw_grid() -> void:
	var bounds := Rect2(screen_to_world(Vector2.ZERO), Vector2.ZERO)
	for p in [Vector2(size.x, 0), size, Vector2(0, size.y)]: bounds = bounds.expand(screen_to_world(p))
	var raw := 75.0 / pixels_per_r
	var base := pow(10.0, floor(log(raw) / log(10.0)))
	var step := base * (1.0 if raw / base < 2 else (2.0 if raw / base < 5 else 5.0))
	var x := ceilf(bounds.position.x / step) * step
	while x < bounds.end.x:
		_world_line(Vector2(x, bounds.position.y), Vector2(x, bounds.end.y), Color(0.34, 0.49, 0.65, 0.15))
		var at := world_to_screen(Vector2(x, center.y))
		_text(at + Vector2(3, 14), Format.number(x, 3), Color("6b859f"), 10)
		x += step
	var y := ceilf(bounds.position.y / step) * step
	while y < bounds.end.y:
		_world_line(Vector2(bounds.position.x, y), Vector2(bounds.end.x, y), Color(0.34, 0.49, 0.65, 0.15))
		_text(world_to_screen(Vector2(center.x, y)) + Vector2(4, -4), Format.number(y, 3), Color("6b859f"), 10)
		y += step

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("0a1423"))
	if _map != null and layers.map: draw_texture_rect(_map, Rect2(Vector2.ZERO, size), false)
	if config.is_empty(): return
	if layers.grid: _draw_grid()
	if layers.axis:
		_world_line(Vector2(-2000, 0), Vector2(2000, 0), Color(0.95, 0.58, 0.22, 0.5))
		_text(Vector2(16, 24), "← 태양 방향     태양–행성 축  +x →", Color("e4b06e"))
	if layers.lines:
		for i in range(0, _vertices.size() - 1, 2):
			_world_line(Vector2(_vertices[i].x, _vertices[i].y), Vector2(_vertices[i + 1].x, _vertices[i + 1].y), Color(0.32, 0.67, 0.8, 0.33))
	var satellite := Vector2(-config.sat_distance_m / config.radius_m, config.sat_y_m / config.radius_m)
	var bubble: float = summary.get("bubble_m", NAN) / config.radius_m
	var shield_on: bool = config.get("shield_on", true)
	if shield_on and is_finite(bubble) and bubble > 0:
		if layers.shadow:
			var length_r: float = summary.shadow.length_m / config.radius_m
			var polygon := PackedVector2Array([world_to_screen(satellite + Vector2(0, bubble)), world_to_screen(satellite + Vector2(length_r, 0)), world_to_screen(satellite - Vector2(0, bubble))])
			draw_colored_polygon(polygon, Color(0.26, 0.81, 0.73, 0.08))
			_world_line(satellite + Vector2(0, bubble), satellite + Vector2(length_r, 0), Color("367a7c"), true)
			_world_line(satellite - Vector2(0, bubble), satellite + Vector2(length_r, 0), Color("367a7c"), true)
		if layers.bubble: _ring(satellite, bubble, Color("62bda9"))
	var mp: float = summary.get("planet_standoff_m", NAN) / config.radius_m
	if layers.magnetopause and is_finite(mp):
		var alpha: float = 0.58 if config.get("field_model", "vacuum") == "confined" else 0.5
		for i in range(64):
			var a: float = -2.2 + 4.4 * i / 64.0
			var b: float = -2.2 + 4.4 * (i + 0.6) / 64.0
			_world_line(Vector2(-cos(a), sin(a)) * mp * pow(2.0 / (1 + cos(a)), alpha), Vector2(-cos(b), sin(b)) * mp * pow(2.0 / (1 + cos(b)), alpha), Color("8f82b5"))
		if not config.planet_field_enabled: _text(world_to_screen(Vector2(-mp, 0)) + Vector2(7, 18), "가상 경계 · 행성장 ON 가정", Color("b1a4d3"))
	if layers.gate:
		if config.get("measurement_kind", "gate") == "planet_exposure" and is_finite(mp):
			for i in range(64):
				var a: float = -PI / 2 + PI * i / 64; var b: float = -PI / 2 + PI * (i + 0.65) / 64
				_world_line(Vector2(-cos(a), sin(a)) * (mp * pow(2 / (1 + cos(a)), 0.58) + 0.3), Vector2(-cos(b), sin(b)) * (mp * pow(2 / (1 + cos(b)), 0.58) + 0.3), GOLD)
			_text(world_to_screen(Vector2(-mp - 0.3, 0)) + Vector2(7, -8), "행성 자기권 노출면 +0.3 Rp", GOLD)
		else:
			var gate: float = config.measurement_x_r
			_world_line(Vector2(gate, -config.measurement_halfheight_r), Vector2(gate, config.measurement_halfheight_r), GOLD, true)
			var label := "원반 측정면  x=%.2f Rp" % gate if config.get("measurement_kind", "gate") == "planet_disk" else "측정면  x=%.1f Rp" % gate
			_text(world_to_screen(Vector2(gate, config.measurement_halfheight_r)) + Vector2(7, -8), label, GOLD)
	if layers.tails:
		for id in trails:
			var tail: Array = trails[id]
			for i in range(1, tail.size()): _world_line(tail[i - 1], tail[i], Color(0.25, 0.76, 0.86, 0.4 * i / tail.size()))
	if layers.particles:
		var points: PackedVector2Array = frame.get("points", PackedVector2Array())
		var speeds: PackedFloat32Array = frame.get("speeds", PackedFloat32Array())
		for i in range(points.size()):
			var color := CYAN.lerp(GOLD, clampf(speeds[i] / config.speed_m_s - 0.8, 0, 1))
			draw_circle(world_to_screen(points[i]), 2.3, color, true, -1, true)
	var planet := world_to_screen(Vector2.ZERO)
	var planet_size := maxf(pixels_per_r, 3)
	draw_circle(planet, planet_size + 3, Color(0.26, 0.65, 0.95, 0.13), true, -1, true)
	draw_circle(planet, planet_size, Color("3379ae"), true, -1, true)
	var shadow_points := PackedVector2Array([planet])
	for i in range(25):
		var p := Vector2.from_angle(-PI * 0.5 + PI * i / 24.0).rotated(camera_angle)
		shadow_points.append(planet + Vector2(p.x, -p.y) * planet_size)
	draw_colored_polygon(shadow_points, Color(0.02, 0.07, 0.14, 0.65))
	draw_arc(planet, planet_size + 1, 0, TAU, 64, Color("6eacd2"), 1, true)
	_text(planet + Vector2(planet_size + 6, 18), Lang.text(config.get("planet", "Earth")), Color("9fc0da"))
	var sat := world_to_screen(satellite)
	var glyph := PackedVector2Array([sat + Vector2(0, -7), sat + Vector2(7, 0), sat + Vector2(0, 7), sat + Vector2(-7, 0)])
	draw_colored_polygon(glyph, GOLD if shield_on else Color("77899e"))
	_text(sat + Vector2(12, -10), "방패 위성 %s · %.1f Rp" % ["ON" if shield_on else "OFF", -satellite.x], GOLD if shield_on else Color("77899e"))
	if layers.impacts:
		for p in frame.get("impacts", []): draw_circle(world_to_screen(Vector2(p[0], p[1]) / config.radius_m), 2.5, Color("f99877"))
	var probe := world_to_screen(observation)
	draw_line(probe - Vector2(6, 0), probe + Vector2(6, 0), Color.WHITE)
	draw_line(probe - Vector2(0, 6), probe + Vector2(0, 6), Color.WHITE)
	var origin := Vector2(33, size.y - 42)
	draw_line(origin, origin + Vector2(30, 0), Color("6984a2"))
	draw_line(origin, origin - Vector2(0, 30), Color("6984a2"))
	for item in [[Vector2.RIGHT, "+x"], [Vector2(0, 1), "+y"]]:
		var d: Vector2 = item[0].rotated(camera_angle)
		var end := origin + Vector2(d.x, -d.y) * 27
		draw_line(origin, end, GOLD, 1.5)
		_text(end + Vector2(3, -3), item[1], GOLD, 10)
	_text(Vector2(12, size.y - 11), "Rp · %.0f°   |   점선: 해석적 추정   |   색지도: 정상상태 log|B|" % rad_to_deg(camera_angle), Color("7893ae"), 10)

func observation_values() -> Dictionary:
	if config.is_empty(): return {}
	var f := Fields.new(config)
	var shield: bool = config.get("shield_on", true)
	var p := EM.vec(observation.x * config.radius_m, observation.y * config.radius_m)
	var epoch: float = frame.get("time_s", 0.0)
	return {"x_r": observation.x, "y_r": observation.y, "planet_t": EM.length(f.magnetic(p, epoch, shield, "Planet")), "satellite_t": EM.length(f.magnetic(p, epoch, shield, "Satellite")), "imf_t": EM.length(f.wind(epoch, p[0], p[1], shield).b), "total_t": EM.length(f.magnetic(p, epoch, shield))}
