extends Control
const EM = preload("res://scripts/physics/em.gd")
const Fields = preload("res://scripts/physics/fields.gd")
const Geometry = preload("res://scripts/shield/field_lines.gd")
const Config = preload("res://scripts/model/config.gd")
const Format = preload("res://scripts/shield/format.gd")
const Lang = preload("res://scripts/shield/lang.gd")
const LabelLayout = preload("res://scripts/shield/label_layout.gd")
signal observation_changed(point: Vector2)
## Mouse is over the view: world position (Rp) and |B| in tesla; (NAN, NAN) / NAN when it left.
signal cursor_changed(world: Vector2, magnitude_t: float)
var config: Dictionary = {}
var summary: Dictionary = {}
var frame: Dictionary = {}
var layers := {"map": true, "lines": true, "particles": true, "tails": true, "impacts": true, "gate": true, "box": true, "grid": true, "axis": true, "legend": true}
var center := Vector2(-5, 0)
var pixels_per_r: float = 25.0
var camera_angle: float = 0.0
var observation := Vector2(-1.1, 0)
## Batched particle drawing: one MultiMesh draw for the dots and one draw_multiline per
## trail age (<= TRAIL_FRAMES), all inside _draw so the z-order with planet/labels is kept.
const DOT_RADIUS_PX := 2.5
const TRAIL_FRAMES := 23
const TRAIL_ALPHA := 0.4
const DOT_STRIDE := 12 # 2D transform (8 floats) + colour (4 floats)
var _trail_frames: Array = [] # per frame: PackedVector2Array of segment endpoints (world, Rp), oldest first
var _trail_previous: Dictionary = {} # particle id -> position in the previous frame
var _dots: MultiMesh
var _dot_buffer := PackedFloat32Array()
var last_batch_us: int = 0
var _last_time: float = -1.0
var _revision: int = 0
var _dirty: bool = true
var _field_task: int = -1
var _field_job: RefCounted
var _map: Texture2D
var _vertices := PackedVector3Array()
var _dragging: bool = false
var _left_down: bool = false
var _left_moved: bool = false
var _press_at := Vector2.ZERO
var cursor_world := Vector2(NAN, NAN)
var cursor_b: float = NAN
var _cursor_ms: int = 0
var _fields: RefCounted
## Rectangles of the labels drawn in the last frame ({id, rect}); the tests check they never overlap.
var label_rects: Array = []
var _label_items: Array = []
var _obstacles: Array = []
## The view stays dark in both UI themes (dim neutral background, bright overlays).
const GOLD := Color("ffc857")
const CYAN := Color("5cd0ea")
const BACKGROUND := Color("0f1115")
const AXIS_TEXT := Color("c2a36b")
const LABEL := Color("aab3bf")
const LABEL_DIM := Color("7e8795")
const LINES := Color(0.62, 0.74, 0.9, 0.5)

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
					var color := Color("101216").lerp(Color("1c3556"), minf(v * 2.0, 1.0))
					if v > 0.5: color = color.lerp(Color("5b4a7d"), (v - 0.5) * 2.0)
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
	tooltip_text = "휠: 커서 기준 확대 · 드래그: 이동 · 더블클릭: 전체 보기 · 클릭: 관측점 · Shift+휠, Q/E: 회전 · 화살표: 이동"
	mouse_exited.connect(_cursor_left)

func set_config(c: Dictionary, values: Dictionary) -> void:
	config = c.duplicate(true)
	summary = values.duplicate(true)
	_fields = Fields.new(config)
	_invalidate()

func set_frame(value: Dictionary) -> void:
	frame = value
	var epoch: float = frame.get("time_s", 0.0)
	if epoch != _last_time:
		if epoch < _last_time: clear_trails()
		_push_trail_frame(frame.get("points", PackedVector2Array()), frame.get("ids", PackedInt32Array()))
		_last_time = epoch
	queue_redraw()

func clear_trails() -> void:
	_trail_frames.clear()
	_trail_previous.clear()

## Segments from each particle's previous position to the current one (matched by id).
func _push_trail_frame(points: PackedVector2Array, ids: PackedInt32Array) -> void:
	var segments := PackedVector2Array()
	var current := {}
	var count: int = mini(points.size(), ids.size())
	for i in range(count):
		var id: int = ids[i]
		var at: Vector2 = points[i]
		current[id] = at
		if _trail_previous.has(id):
			segments.append(_trail_previous[id])
			segments.append(at)
	_trail_previous = current
	_trail_frames.append(segments)
	if _trail_frames.size() > TRAIL_FRAMES: _trail_frames.pop_front()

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

## Affine map equal to world_to_screen (for drawing world-space geometry in one call).
func world_matrix() -> Transform2D:
	var c := cos(camera_angle) * pixels_per_r
	var s := sin(camera_angle) * pixels_per_r
	var linear := Transform2D(Vector2(c, -s), Vector2(-s, -c), Vector2.ZERO)
	linear.origin = size * 0.5 - linear.basis_xform(center)
	return linear

## Fills the dot MultiMesh from frame.points / frame.speeds and returns the instance count.
func build_batch() -> int:
	var started := Time.get_ticks_usec()
	var points: PackedVector2Array = frame.get("points", PackedVector2Array())
	var speeds: PackedFloat32Array = frame.get("speeds", PackedFloat32Array())
	var count: int = mini(points.size(), speeds.size())
	if _dots == null:
		_dots = MultiMesh.new()
		_dots.transform_format = MultiMesh.TRANSFORM_2D
		_dots.use_colors = true
		_dots.mesh = _disc_mesh()
	if count > _dots.instance_count:
		var capacity: int = maxi(256, maxi(count, _dots.instance_count * 3 / 2))
		_dots.instance_count = capacity
		_dot_buffer.resize(capacity * DOT_STRIDE)
		_dot_buffer.fill(0.0)
	if count > 0:
		var cos_a := cos(camera_angle) * pixels_per_r
		var sin_a := sin(camera_angle) * pixels_per_r
		var origin := size * 0.5 - Vector2(cos_a * center.x - sin_a * center.y, -(sin_a * center.x + cos_a * center.y))
		var wind: float = maxf(config.get("speed_m_s", 1.0), 1e-9)
		var buffer := _dot_buffer
		var k := 0
		for i in range(count):
			var p: Vector2 = points[i]
			var t: float = clampf(speeds[i] / wind - 0.8, 0.0, 1.0)
			buffer[k] = DOT_RADIUS_PX; buffer[k + 1] = 0.0; buffer[k + 2] = 0.0; buffer[k + 3] = origin.x + cos_a * p.x - sin_a * p.y
			buffer[k + 4] = 0.0; buffer[k + 5] = DOT_RADIUS_PX; buffer[k + 6] = 0.0; buffer[k + 7] = origin.y - (sin_a * p.x + cos_a * p.y)
			buffer[k + 8] = CYAN.r + (GOLD.r - CYAN.r) * t; buffer[k + 9] = CYAN.g + (GOLD.g - CYAN.g) * t; buffer[k + 10] = CYAN.b + (GOLD.b - CYAN.b) * t; buffer[k + 11] = 1.0
			k += DOT_STRIDE
		_dot_buffer = buffer
		_dots.buffer = _dot_buffer
	_dots.visible_instance_count = count
	last_batch_us = Time.get_ticks_usec() - started
	return count

func batch_count() -> int:
	return 0 if _dots == null else _dots.visible_instance_count

static func _disc_mesh() -> ArrayMesh:
	var segments := 12
	var vertices := PackedVector2Array([Vector2.ZERO])
	var indices := PackedInt32Array()
	for i in range(segments):
		vertices.append(Vector2.from_angle(TAU * i / segments))
		indices.append_array(PackedInt32Array([0, 1 + i, 1 + (i + 1) % segments]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _draw_trails() -> void:
	var m := _trail_frames.size()
	if m == 0: return
	draw_set_transform_matrix(world_matrix())
	var width := 1.0 / pixels_per_r
	for j in range(m):
		var segments: PackedVector2Array = _trail_frames[j]
		if segments.is_empty(): continue
		var age: int = m - 1 - j
		draw_multiline(segments, Color(0.36, 0.82, 0.92, TRAIL_ALPHA * float(TRAIL_FRAMES - age) / float(TRAIL_FRAMES + 1)), width, false)
	draw_set_transform_matrix(Transform2D.IDENTITY)

## Frames the whole injection box (planet, satellite and the swept region).
func focus_all() -> void:
	if config.is_empty(): return
	var box := Config.domain(config)
	var radius: float = config.radius_m
	var x_min: float = box.xmin / radius
	var x_max: float = box.xmax / radius
	var half: float = box.height / radius
	center = Vector2((x_min + x_max) * 0.5, 0)
	camera_angle = 0
	pixels_per_r = clampf(minf(size.x / ((x_max - x_min) * 1.06), size.y / (half * 2.12)), 0.05, 20000)
	_invalidate()

func focus_planet() -> void:
	center = Vector2.ZERO
	pixels_per_r = minf(size.x / 16, size.y / 14)
	_invalidate()

func focus_satellite() -> void:
	if config.is_empty(): return
	center = Vector2(-config.sat_distance_m / config.radius_m, 0)
	var radius: float = summary.get("influence", {}).get("satellite_m", NAN) / config.radius_m
	pixels_per_r = minf(size.x, size.y) / maxf(4, radius * 3.5 if is_finite(radius) else 4)
	_invalidate()

func rotate_camera(amount: float) -> void:
	camera_angle += amount
	_invalidate()

func zoom_at(screen_point: Vector2, factor: float) -> void:
	var before := screen_to_world(screen_point)
	pixels_per_r = clampf(pixels_per_r * factor, 0.05, 20000)
	center += before - screen_to_world(screen_point)
	_invalidate()

func pan_pixels(delta: Vector2) -> void:
	center += screen_to_world(Vector2.ZERO) - screen_to_world(delta)
	_invalidate()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]: _dragging = event.pressed
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var sign_dir := 1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0
			if event.shift_pressed: rotate_camera(sign_dir * 0.1)
			else: zoom_at(event.position, pow(1.18, sign_dir))
			accept_event()
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				grab_focus()
				_left_down = true; _left_moved = false; _press_at = event.position
				if event.double_click:
					_left_down = false
					focus_all()
			elif _left_down:
				_left_down = false
				if not _left_moved:
					observation = screen_to_world(event.position)
					observation_changed.emit(observation)
					queue_redraw()
			accept_event()
	elif event is InputEventMouseMotion:
		if _dragging: pan_pixels(event.relative)
		elif _left_down and (_left_moved or event.position.distance_to(_press_at) > 4.0):
			_left_moved = true
			pan_pixels(event.relative)
		_update_cursor(event.position)
	elif event is InputEventKey and event.pressed and has_focus():
		var step := 40.0
		match event.keycode:
			KEY_LEFT: pan_pixels(Vector2(step, 0))
			KEY_RIGHT: pan_pixels(Vector2(-step, 0))
			KEY_UP: pan_pixels(Vector2(0, step))
			KEY_DOWN: pan_pixels(Vector2(0, -step))
			KEY_PLUS, KEY_EQUAL, KEY_KP_ADD: zoom_at(size * 0.5, 1.18)
			KEY_MINUS, KEY_KP_SUBTRACT: zoom_at(size * 0.5, 1.0 / 1.18)
			KEY_HOME: focus_all()
			_: return
		accept_event()

func _update_cursor(at: Vector2) -> void:
	cursor_world = screen_to_world(at)
	var now := Time.get_ticks_msec()
	if now - _cursor_ms >= 40 and _fields != null:
		_cursor_ms = now
		var p := EM.vec(cursor_world.x * config.radius_m, cursor_world.y * config.radius_m)
		cursor_b = EM.length(_fields.magnetic(p, frame.get("time_s", 0.0), config.get("shield_on", true)))
		cursor_changed.emit(cursor_world, cursor_b)
	queue_redraw()

func _cursor_left() -> void:
	cursor_world = Vector2(NAN, NAN); cursor_b = NAN
	cursor_changed.emit(cursor_world, cursor_b)
	queue_redraw()

## Saves exactly what the view shows (a crop of the window) as PNG; returns "" or a Korean error.
func save_png(path: String) -> String:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty(): return "이 환경에서는 화면을 캡처할 수 없습니다 (그래픽 출력이 없음)."
	var rect: Rect2 = get_viewport().get_final_transform() * get_global_rect()
	rect = rect.intersection(Rect2(Vector2.ZERO, image.get_size()))
	if rect.size.x < 2 or rect.size.y < 2: return "화면 영역이 보이지 않아 저장할 수 없습니다."
	var result := image.get_region(Rect2i(rect)).save_png(path)
	return "" if result == OK else "PNG를 쓸 수 없습니다: " + path

## Queues a text label for collision-aware placement (see LabelLayout). `specs` are candidate
## positions as Vector4(dx, dy, ax, ay): the label's top-left is anchor + (dx - ax * width, dy - ay * height).
func _label(id: String, text: String, color: Color, anchor: Vector2, specs: Array, priority: int = 5, optional: bool = false, font_size: int = 12) -> void:
	var font := get_theme_default_font()
	var box := Vector2(ceilf(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x) + 8.0, ceilf(font.get_height(font_size)) + 4.0)
	var offsets: Array = []
	for spec in specs: offsets.append(Vector2(spec.x - spec.z * box.x, spec.y - spec.w * box.y))
	_label_items.append({"id": id, "text": text, "color": color, "size": box, "anchor": anchor, "offsets": offsets, "priority": priority, "optional": optional, "font_size": font_size})

func _flush_labels() -> void:
	var font := get_theme_default_font()
	var by_id := {}
	for item in _label_items: by_id[item.id] = item
	var pill := StyleBoxFlat.new()
	pill.set_corner_radius_all(3)
	label_rects.clear()
	for result in LabelLayout.place(_label_items, Rect2(Vector2.ZERO, size), _obstacles):
		if not result.visible: continue
		var item: Dictionary = by_id[result.id]
		var rect: Rect2 = result.rect
		pill.bg_color = Color(0.05, 0.06, 0.08, 0.45 if item.optional else 0.68)
		draw_style_box(pill, rect)
		draw_string(font, rect.position + Vector2(4.0, 2.0 + font.get_ascent(item.font_size)), item.text, HORIZONTAL_ALIGNMENT_LEFT, -1, item.font_size, item.color)
		label_rects.append({"id": item.id, "rect": rect})

func _world_line(a: Vector2, b: Vector2, color: Color, dashed: bool = false) -> void:
	if dashed: draw_dashed_line(world_to_screen(a), world_to_screen(b), color, 1.2, 6)
	else: draw_line(world_to_screen(a), world_to_screen(b), color, 1.0, true)

func _ring(origin: Vector2, radius: float, color: Color) -> void:
	for i in range(48):
		var a: float = TAU * i / 48.0
		var b: float = TAU * (i + 0.55) / 48.0
		_world_line(origin + Vector2.from_angle(a) * radius, origin + Vector2.from_angle(b) * radius, color)

## Grid lines in the world; the numbers sit in a ruler along the bottom and left edges.
func _draw_grid() -> void:
	var bounds := Rect2(screen_to_world(Vector2.ZERO), Vector2.ZERO)
	for p in [Vector2(size.x, 0), size, Vector2(0, size.y)]: bounds = bounds.expand(screen_to_world(p))
	var raw := 75.0 / pixels_per_r
	var base := pow(10.0, floor(log(raw) / log(10.0)))
	var step := base * (1.0 if raw / base < 2 else (2.0 if raw / base < 5 else 5.0))
	var ticks := 0
	var x := ceilf(bounds.position.x / step) * step
	while x < bounds.end.x and ticks < 200:
		_world_line(Vector2(x, bounds.position.y), Vector2(x, bounds.end.y), Color(0.5, 0.57, 0.68, 0.13))
		var at := world_to_screen(Vector2(x, center.y))
		_label("tick_x%d" % ticks, Format.number(x, 3), LABEL_DIM, Vector2(clampf(at.x, 0.0, size.x), size.y - 4.0), [Vector4(0, 0, 0.5, 1)], 9, true, 11)
		x += step; ticks += 1
	var y := ceilf(bounds.position.y / step) * step
	while y < bounds.end.y and ticks < 400:
		_world_line(Vector2(bounds.position.x, y), Vector2(bounds.end.x, y), Color(0.5, 0.57, 0.68, 0.13))
		var at_y := world_to_screen(Vector2(center.x, y))
		_label("tick_y%d" % ticks, Format.number(y, 3), LABEL_DIM, Vector2(3.0, at_y.y), [Vector4(0, 0, 0, 0.5)], 9, true, 11)
		y += step; ticks += 1

## Injection (computation) box: upstream inlet, outflow side and half-height.
func _draw_box() -> void:
	var box := Config.domain(config)
	var radius: float = config.radius_m
	var x0: float = box.xmin / radius
	var x1: float = box.xmax / radius
	var h: float = box.height / radius
	var color := Color(0.66, 0.72, 0.82, 0.6)
	for edge in [[Vector2(x0, -h), Vector2(x1, -h)], [Vector2(x0, h), Vector2(x1, h)], [Vector2(x0, -h), Vector2(x0, h)], [Vector2(x1, -h), Vector2(x1, h)]]:
		_world_line(edge[0], edge[1], color, true)
	_label("box", "주입 영역  %.0f × %.0f Rp" % [x1 - x0, 2.0 * h], LABEL, world_to_screen(Vector2(x0, h)), [Vector4(6, 6, 0, 0), Vector4(-6, 6, 1, 0), Vector4(6, -6, 0, 1), Vector4(6, 30, 0, 0)], 6)

## Nice length (1, 2, 5 x 10^n Rp) of about `target` pixels.
func scale_bar_length(target: float = 110.0) -> float:
	var raw: float = target / maxf(pixels_per_r, 1e-9)
	var base := pow(10.0, floor(log(raw) / log(10.0)))
	var fraction := raw / base
	return base * (1.0 if fraction < 1.5 else (2.0 if fraction < 3.5 else (5.0 if fraction < 7.5 else 10.0)))

func _pill_rect(rect: Rect2) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.05, 0.06, 0.08, 0.72); box.set_corner_radius_all(5)
	draw_style_box(box, rect)

func _small(at: Vector2, text: String, color: Color = LABEL, alignment: int = 0) -> void:
	var font := get_theme_default_font()
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_string(font, at - Vector2(width * (0.5 if alignment == 1 else (1.0 if alignment == 2 else 0.0)), 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, color)

func _gradient_bar(rect: Rect2, field: bool) -> void:
	var slices := 40
	for i in range(slices):
		var t := (i + 0.5) / slices
		var color: Color
		if field:
			color = Color("101216").lerp(Color("1c3556"), minf(t * 2.0, 1.0))
			if t > 0.5: color = color.lerp(Color("5b4a7d"), (t - 0.5) * 2.0)
		else: color = CYAN.lerp(GOLD, t)
		draw_rect(Rect2(rect.position.x + rect.size.x * i / slices, rect.position.y, rect.size.x / slices + 0.6, rect.size.y), color)
	draw_rect(rect, Color(1, 1, 1, 0.25), false, 1.0)

## Legend of the particle speed colours and the field-strength map (top right).
func _draw_legend() -> void:
	var width := 176.0
	var height := 62.0 + (46.0 if layers.map else 0.0)
	var rect := Rect2(size.x - width - 8.0, 8.0, width, height)
	_pill_rect(rect)
	_obstacles.append(rect)
	var x := rect.position.x + 8.0
	var bar := width - 16.0
	var wind_kms: float = config.get("speed_m_s", 0.0) / 1000.0
	_small(Vector2(x, rect.position.y + 15.0), "입자 속도 (U = %s km/s)" % Format.number(wind_kms, 3), LABEL)
	_gradient_bar(Rect2(x, rect.position.y + 22.0, bar, 8.0), false)
	_small(Vector2(x, rect.position.y + 43.0), "≤ 0.8 U", LABEL_DIM)
	_small(Vector2(x + bar * 0.5, rect.position.y + 43.0), "1.3 U", LABEL_DIM, 1)
	_small(Vector2(x + bar, rect.position.y + 43.0), "≥ 1.8 U", LABEL_DIM, 2)
	if layers.map:
		var top := rect.position.y + 62.0
		_small(Vector2(x, top), "자기장 세기 |B| (로그 눈금)", LABEL)
		_gradient_bar(Rect2(x, top + 7.0, bar, 8.0), true)
		for item in [[0.0, "0.1 nT", 0], [3.0 / 7.0, "100 nT", 1], [5.0 / 7.0, "10 µT", 1], [1.0, "1 mT", 2]]:
			_small(Vector2(x + bar * item[0], top + 28.0), item[1], LABEL_DIM, item[2])

## Scale bar (bottom right): a round number of planet radii and its length in km.
func _draw_scale_bar() -> void:
	var length_r := scale_bar_length()
	var length_px := length_r * pixels_per_r
	var km: float = length_r * config.radius_m / 1000.0
	var text := "%s Rp  ≈  %s km" % [Format.number(length_r, 3), Format.number(km, 3)]
	var font := get_theme_default_font()
	var text_w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	var width := maxf(length_px, text_w) + 16.0
	var rect := Rect2(size.x - width - 8.0, size.y - 52.0, width, 34.0)
	_pill_rect(rect)
	_obstacles.append(rect)
	var y := rect.end.y - 10.0
	var x1 := rect.end.x - 8.0
	var x0 := x1 - length_px
	draw_line(Vector2(x0, y), Vector2(x1, y), LABEL, 1.5)
	draw_line(Vector2(x0, y - 4.0), Vector2(x0, y + 4.0), LABEL, 1.5)
	draw_line(Vector2(x1, y - 4.0), Vector2(x1, y + 4.0), LABEL, 1.5)
	_small(Vector2(x1, y - 8.0), text, LABEL, 2)

func _draw() -> void:
	_label_items.clear(); _obstacles.clear()
	draw_rect(Rect2(Vector2.ZERO, size), BACKGROUND)
	if _map != null and layers.map: draw_texture_rect(_map, Rect2(Vector2.ZERO, size), false)
	if config.is_empty(): return
	var overlays: bool = size.x >= 300.0 and size.y >= 200.0
	if layers.grid: _draw_grid()
	if layers.axis:
		_world_line(Vector2(-2000, 0), Vector2(2000, 0), Color(0.9, 0.62, 0.3, 0.45))
		_label("axis", "← 태양 방향      태양–행성 축  +x →", AXIS_TEXT, Vector2(8, 8), [Vector4(0, 0, 0, 0)], 0)
	if layers.lines:
		for i in range(0, _vertices.size() - 1, 2):
			_world_line(Vector2(_vertices[i].x, _vertices[i].y), Vector2(_vertices[i + 1].x, _vertices[i + 1].y), LINES)
	var satellite := Vector2(-config.sat_distance_m / config.radius_m, config.sat_y_m / config.radius_m)
	var shield_on: bool = config.get("shield_on", true)
	if layers.box: _draw_box()
	var gate_color := GOLD
	if layers.gate:
		var gate: float = config.measurement_x_r
		_world_line(Vector2(gate, -config.measurement_halfheight_r), Vector2(gate, config.measurement_halfheight_r), GOLD, true)
		var label := "원반 측정면 x=%.2f Rp" % gate if config.get("measurement_kind", "gate") == "planet_disk" else "측정면 x=%.1f Rp" % gate
		_label("gate", label, gate_color, world_to_screen(Vector2(gate, config.measurement_halfheight_r)), [Vector4(7, -4, 0, 1), Vector4(-7, -4, 1, 1), Vector4(7, 4, 0, 0), Vector4(-7, 4, 1, 0)], 3)
	if layers.tails: _draw_trails()
	if layers.particles and build_batch() > 0: draw_multimesh(_dots, null)
	var planet := world_to_screen(Vector2.ZERO)
	var planet_size := maxf(pixels_per_r, 3)
	draw_circle(planet, planet_size + 3, Color(0.36, 0.62, 0.95, 0.14), true, -1, true)
	draw_circle(planet, planet_size, Color("3b7dc0"), true, -1, true)
	var shadow_points := PackedVector2Array([planet])
	for i in range(25):
		var p := Vector2.from_angle(-PI * 0.5 + PI * i / 24.0).rotated(camera_angle)
		shadow_points.append(planet + Vector2(p.x, -p.y) * planet_size)
	draw_colored_polygon(shadow_points, Color(0.02, 0.03, 0.06, 0.62))
	draw_arc(planet, planet_size + 1, 0, TAU, 64, Color("8fbbe6"), 1, true)
	if planet_size < 48.0: _obstacles.append(Rect2(planet - Vector2.ONE * (planet_size + 3.0), Vector2.ONE * (planet_size + 3.0) * 2.0))
	var edge := planet_size + 6.0
	_label("planet", Lang.text(config.get("planet", "Earth")), Color("a9c8ea"), planet, [Vector4(edge, 4, 0, 0), Vector4(-edge, 4, 1, 0), Vector4(0, edge, 0.5, 0), Vector4(0, -edge, 0.5, 1)], 1)
	var sat := world_to_screen(satellite)
	var glyph := PackedVector2Array([sat + Vector2(0, -7), sat + Vector2(7, 0), sat + Vector2(0, 7), sat + Vector2(-7, 0)])
	var sat_color := GOLD if shield_on else Color("8a93a1")
	draw_colored_polygon(glyph, sat_color)
	_obstacles.append(Rect2(sat - Vector2(9, 9), Vector2(18, 18)))
	_label("satellite", "방패 위성 %s · %.1f Rp" % ["ON" if shield_on else "OFF", -satellite.x], sat_color, sat, [Vector4(12, -6, 0, 1), Vector4(12, 6, 0, 0), Vector4(-12, -6, 1, 1), Vector4(-12, 6, 1, 0), Vector4(0, -14, 0.5, 1), Vector4(0, 14, 0.5, 0)], 1)
	if layers.impacts:
		for p in frame.get("impacts", []): draw_circle(world_to_screen(Vector2(p[0], p[1]) / config.radius_m), 2.5, Color("ff9a7a"))
	var probe := world_to_screen(observation)
	draw_line(probe - Vector2(6, 0), probe + Vector2(6, 0), Color.WHITE)
	draw_line(probe - Vector2(0, 6), probe + Vector2(0, 6), Color.WHITE)
	# compass (bottom left, above the ruler)
	var origin := Vector2(33, size.y - 30)
	draw_line(origin, origin + Vector2(30, 0), LABEL_DIM)
	draw_line(origin, origin - Vector2(0, 30), LABEL_DIM)
	for item in [[Vector2.RIGHT, "+x"], [Vector2(0, 1), "+y"]]:
		var d: Vector2 = item[0].rotated(camera_angle)
		var end := origin + Vector2(d.x, -d.y) * 27
		draw_line(origin, end, GOLD, 1.5)
		_small(end + Vector2(3, -3), item[1], GOLD)
	_obstacles.append(Rect2(origin + Vector2(-8, -48), Vector2(70, 56)))
	if layers.get("legend", true) and overlays:
		_draw_scale_bar()
		if size.x >= 420.0 and size.y >= 260.0: _draw_legend()
	if is_finite(cursor_world.x) and is_finite(cursor_b):
		_label("cursor", "커서 (%s, %s) Rp · |B| %s nT" % [Format.number(cursor_world.x, 3), Format.number(cursor_world.y, 3), Format.number(cursor_b * 1e9, 3)], Color.WHITE, Vector2(8, 34), [Vector4(0, 0, 0, 0)], 0)
	_flush_labels()

func observation_values() -> Dictionary:
	if config.is_empty(): return {}
	var f := Fields.new(config)
	var shield: bool = config.get("shield_on", true)
	var p := EM.vec(observation.x * config.radius_m, observation.y * config.radius_m)
	var epoch: float = frame.get("time_s", 0.0)
	return {"x_r": observation.x, "y_r": observation.y, "planet_t": EM.length(f.magnetic(p, epoch, shield, "Planet")), "satellite_t": EM.length(f.magnetic(p, epoch, shield, "Satellite")), "imf_t": EM.length(f.wind(epoch, p[0], p[1], shield).b), "total_t": EM.length(f.magnetic(p, epoch, shield))}
