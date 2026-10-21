extends Control
const EM = preload("res://scripts/physics/em.gd")
const Solar = preload("res://scripts/physics/solar_source.gd")
const Num = preload("res://scripts/model/number_format.gd")
const PlanetRenderer = preload("res://scripts/view/planet_renderer.gd")
const Lang = preload("res://scripts/ui/language.gd")
var sim: RefCounted
var layers := {"Field lines": true, "Field map": false, "Particles": true, "Impacts": true, "Boundaries": true, "Indicators": true, "OFF overlay": false, "Solar flare (illustrative)": false, "Infrared": false, "Visible": false, "Ultraviolet": false, "X-rays": false, "Gamma rays": false}
var field_layer := "Combined"
var center := Vector2(-4.0, 0.0)
var zoom: float = 22.0
var rotation_view: float = 0.0
var mouse_world := Vector2.ZERO
var dragging := false
var field_paths: Array = []
var field_cells: Array = []
var cache_age: float = 100.0
var cached_time: float = -100.0
var cache_key := ""
var cache_dirty: bool = true
var font: Font
var trails: Dictionary = {}
var planet_renderer: Node
var stars: Array = []
var trail_time: float = -1.0
var trail_branch: bool = true

func _ready() -> void:
	font = Lang.font()
	clip_contents = true
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	custom_minimum_size = Vector2(300, 300)
	resized.connect(invalidate)
	planet_renderer = PlanetRenderer.new()
	add_child(planet_renderer)
	var decorative_rng := RandomNumberGenerator.new()
	decorative_rng.seed = 73517
	for i in range(280):
		stars.append([Vector2(decorative_rng.randf(), decorative_rng.randf()), decorative_rng.randf_range(0.2, 0.7), decorative_rng.randf_range(0.4, 1.0)])

func invalidate() -> void:
	cache_age = 100.0
	cache_dirty = true

func reset_view() -> void:
	center = Vector2(-4, 0)
	zoom = maxf(10.0, size.x / 17.0)
	rotation_view = 0.0
	invalidate()

func focus_planet() -> void:
	center = Vector2(-0.3, 0)
	zoom = maxf(25.0, size.y / 4.5)
	invalidate()

func focus_satellite() -> void:
	var p: PackedFloat64Array = sim.on.fields.satellite_position(sim.on.time_s)
	center = Vector2(p[0], p[1]) / sim.config.radius_m
	zoom = maxf(zoom, size.x / 12.0)
	invalidate()

func screen(world: Vector2) -> Vector2:
	var v := (world - center).rotated(rotation_view)
	return size * 0.5 + Vector2(v.x, -v.y) * zoom

func world(pos: Vector2) -> Vector2:
	var v := (pos - size * 0.5) / zoom
	return Vector2(v.x, -v.y).rotated(-rotation_view) + center

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_MIDDLE or event.button_index == MOUSE_BUTTON_RIGHT:
			dragging = event.pressed
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var before := world(event.position)
			zoom = clampf(zoom * (1.18 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.18), 0.08, 20000.0)
			center += before - world(event.position)
			invalidate()
			accept_event()
	if event is InputEventMouseMotion:
		mouse_world = world(event.position)
		if dragging:
			var motion := Vector2(event.relative.x, -event.relative.y).rotated(-rotation_view)
			center -= motion / zoom
			invalidate()
		queue_redraw()

func _process(delta: float) -> void:
	if sim == null or sim.on == null:
		return
	cache_age += delta
	planet_renderer.set_planet(sim.config.planet)
	if sim.on.time_s != trail_time or trail_branch != sim.config.shield_on:
		if sim.on.time_s < trail_time or trail_branch != sim.config.shield_on:
			trails.clear()
		var active_engine: RefCounted = sim.on if sim.config.shield_on else sim.off
		var active_ids := {}
		for p in active_engine.particles:
			active_ids[p.id] = true
			if not trails.has(p.id):
				trails[p.id] = []
			trails[p.id].append(Vector2(p.p[0], p.p[1]) / sim.config.radius_m)
			if trails[p.id].size() > 10:
				trails[p.id].pop_front()
		for id in trails.keys():
			if not active_ids.has(id):
				trails.erase(id)
		trail_time = sim.on.time_s
		trail_branch = sim.config.shield_on
	var key := str(sim.config) + field_layer + str(layers["Field lines"]) + str(layers["Field map"])
	if cache_dirty or key != cache_key or (cache_age > 0.8 and absf(cached_time - sim.on.time_s) > 0.4):
		cache_key = key
		build_field_cache()
	queue_redraw()

func text_at(pos: Vector2, text: String, color := Color("aebfd2"), font_size: int = 12) -> void:
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func field_color(b_t: float, alpha: float = 1.0) -> Color:
	var f := clampf((log(maxf(b_t * 1e9, 0.01)) / log(10.0) + 1.0) / 6.0, 0.0, 1.0)
	var low := Color("185b80")
	var high := Color("e0b26c")
	var c := low.lerp(Color("29d2bb"), minf(f * 2.0, 1.0)) if f < 0.5 else Color("29d2bb").lerp(high, (f - 0.5) * 2.0)
	c.a = alpha
	return c

func build_field_cache() -> void:
	cache_dirty = false
	cache_age = 0.0
	cached_time = sim.on.time_s
	field_paths.clear()
	field_cells.clear()
	var f: RefCounted = sim.on.fields
	var radius: float = sim.config.radius_m
	var shield: bool = sim.config.shield_on
	if layers["Field map"]:
		var cell := Vector2(size.x / 30.0, size.y / 22.0)
		for ix in range(30):
			for iy in range(22):
				var pos := Vector2(ix, iy) * cell
				var w := world(pos + cell * 0.5)
				var b: PackedFloat64Array = f.magnetic(EM.vec(w.x * radius, w.y * radius), cached_time, shield, field_layer)
				field_cells.append([Rect2(pos, cell + Vector2.ONE), field_color(EM.length(b), 0.22)])
	if not layers["Field lines"]:
		return
	var seeds: Array = []
	if field_layer != "Satellite":
		for i in range(22):
			seeds.append(Vector2.from_angle(TAU * i / 22.0) * 1.25)
	if field_layer != "Planet" and shield:
		var sat: PackedFloat64Array = f.satellite_position(cached_time)
		var origin := Vector2(sat[0], sat[1]) / radius
		for i in range(16):
			seeds.append(origin + Vector2.from_angle(TAU * i / 16.0) * maxf(sim.config.sat_radius_m / radius * 1.5, 0.25))
	for seed_pos in seeds:
		for sign_dir in [-1.0, 1.0]:
			var pts := PackedVector2Array()
			var p: Vector2 = seed_pos
			for i in range(100):
				pts.append(screen(p))
				var b: PackedFloat64Array = f.magnetic(EM.vec(p.x * radius, p.y * radius), cached_time, shield, field_layer)
				var v := Vector2(b[0], b[1])
				if v.length_squared() < 1e-35:
					break
				var h: float = 0.17 * sign_dir
				var mid: Vector2 = p + v.normalized() * h * 0.5
				var bm: PackedFloat64Array = f.magnetic(EM.vec(mid.x * radius, mid.y * radius), cached_time, shield, field_layer)
				p += Vector2(bm[0], bm[1]).normalized() * h
				if p.length() < 1.0 or not Rect2(Vector2(-100, -100), size + Vector2(200, 200)).has_point(screen(p)):
					break
			if pts.size() > 1:
				field_paths.append(pts)

func grid() -> void:
	var spacing := pow(10.0, floor(log(70.0 / zoom) / log(10.0)))
	if spacing * zoom < 35.0:
		spacing *= 2.0
	var extent := size.length() / zoom
	var x0: float = floorf((center.x - extent) / spacing) * spacing
	var y0: float = floorf((center.y - extent) / spacing) * spacing
	for i in range(mini(150, int(2.0 * extent / spacing) + 2)):
		var x: float = x0 + i * spacing
		var y: float = y0 + i * spacing
		draw_line(screen(Vector2(x, center.y - extent)), screen(Vector2(x, center.y + extent)), Color(0.36, 0.48, 0.60, 0.045), 1)
		draw_line(screen(Vector2(center.x - extent, y)), screen(Vector2(center.x + extent, y)), Color(0.36, 0.48, 0.60, 0.045), 1)
	var axis_a := screen(Vector2(center.x - extent, 0))
	var axis_b := screen(Vector2(center.x + extent, 0))
	draw_dashed_line(axis_a, axis_b, Color(0.9, 0.66, 0.30, 0.4), 1.0, 8.0)
	text_at(Vector2(16, size.y - 45), "좌표 간격 %s Rp  |  1 Rp = %s km" % [Num.number(spacing, 3), Num.number(sim.config.radius_m / 1000.0, 4)])

func draw_particles(engine: RefCounted, ghost: bool) -> void:
	var radius: float = sim.config.radius_m
	for p in engine.particles:
		var pos := screen(Vector2(p.p[0], p.p[1]) / radius)
		if not Rect2(Vector2.ZERO, size).has_point(pos):
			continue
		var color := Color(0.55, 0.65, 0.78, 0.28) if ghost else (Color("f1c572") if p.kind == "Protons" else Color("ac91ed"))
		if not ghost and trails.has(p.id) and trails[p.id].size() > 1:
			var path := PackedVector2Array()
			for point in trails[p.id]:
				path.append(screen(point))
			draw_polyline(path, Color(color, 0.27), 1, true)
		var velocity := Vector2(p.v[0], -p.v[1]).rotated(-rotation_view)
		draw_line(pos - velocity.normalized() * 5.0, pos, color, 1.0)
		draw_circle(pos, 1.2 if ghost else 1.9, color)

func draw_boundary(r_m: float, color: Color, caption: String) -> void:
	if not is_finite(r_m):
		return
	var r: float = r_m / sim.config.radius_m
	var points := PackedVector2Array()
	for i in range(65):
		var y := lerpf(-2.5 * r, 2.5 * r, i / 64.0)
		points.append(screen(Vector2(-r + y * y / (4.0 * r), y)))
	draw_polyline(points, color, 1.5, true)
	var pos := screen(Vector2(-r, 0))
	if pos.x > 5 and pos.x < size.x - 150:
		var offset := Vector2(8, -minf(80.0, r * zoom * 0.4) if caption.contains("충격파") else minf(80.0, r * zoom * 0.4))
		draw_line(pos, pos + offset - Vector2(0, 8), Color(color, 0.35), 1.0)
		text_at(pos + offset, caption, color, 11)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("03070d"))
	if sim == null or sim.on == null:
		return
	for star in stars:
		draw_circle(star[0] * size, star[2], Color(0.67, 0.78, 0.92, star[1]))
	for cell in field_cells:
		draw_rect(cell[0], cell[1])
	grid()
	if layers["Field lines"]:
		for pts in field_paths:
			draw_polyline(pts, Color(0.20, 0.70, 0.87, 0.24), 1.0, true)
	var engine: RefCounted = sim.on if sim.config.shield_on else sim.off
	var radius: float = sim.config.radius_m
	if layers["Particles"]:
		if layers["OFF overlay"] and sim.config.shield_on:
			draw_particles(sim.off, true)
		draw_particles(engine, false)
	if layers["Boundaries"]:
		var estimates: Dictionary = engine.fields.estimates(engine.time_s)
		draw_boundary(estimates.magnetopause_m, Color(0.24, 0.75, 0.86, 0.7), "자기권계면 · 추정")
		draw_boundary(estimates.bow_shock_m, Color(0.9, 0.52, 0.34, 0.6), "활모양 충격파 · 추정")
	var origin := screen(Vector2.ZERO)
	if layers["Indicators"]:
		# Draw the 3D texture between world overlays and HUD; keep every readout in front.
		draw_set_transform(origin, -rotation_view)
		draw_texture_rect(planet_renderer.texture, Rect2(-Vector2.ONE * zoom * 2.4, Vector2.ONE * zoom * 4.8), false)
		draw_set_transform(Vector2.ZERO)
		text_at(origin + Vector2(zoom + 8, zoom + 16), Lang.text(sim.config.planet), Color("d9e9f7"), 15)
		var sat: PackedFloat64Array = engine.fields.satellite_position(engine.time_s)
		var sat_screen := screen(Vector2(sat[0], sat[1]) / radius)
		draw_rect(Rect2(sat_screen - Vector2(17, 5), Vector2(11, 10)), Color("375781"))
		draw_rect(Rect2(sat_screen + Vector2(6, -5), Vector2(11, 10)), Color("375781"))
		draw_rect(Rect2(sat_screen - Vector2(4, 5), Vector2(8, 10)), Color("c9d5df"))
		draw_circle(sat_screen, 2, Color("70e9dd") if sim.config.shield_on else Color("77899e"))
		text_at(sat_screen + Vector2(-55, -30), "자기장 위성 · " + ("ON" if sim.config.shield_on else "OFF") + " · 기호 확대", Color("90d9d4"), 11)
	if layers["Impacts"]:
		for p in engine.impact_points:
			draw_circle(screen(Vector2(p[0], p[1]) / radius), 2.5, Color("ff7b64"))
	var plane: float = sim.config.measurement_x_r
	var height: float = sim.config.measurement_halfheight_r
	draw_dashed_line(screen(Vector2(plane, -height)), screen(Vector2(plane, height)), Color("c5b2fa"), 1.5, 4)
	text_at(screen(Vector2(plane, height)) + Vector2(7, -4), "플럭스 측정 경계", Color("c5b2fa"), 11)
	if sim.config.storm_enabled:
		var dom: Dictionary = engine.fields.domain()
		var inlet_arrival: float = Solar.storm_arrival(sim.config, dom.xmin)
		var front: float = dom.xmin + (engine.time_s - inlet_arrival) * sim.config.storm_speed_m_s
		var back: float = front - sim.config.storm_duration_s * sim.config.storm_speed_m_s
		for x in [front, back]:
			draw_dashed_line(screen(Vector2(x / radius, -dom.height / radius)), screen(Vector2(x / radius, dom.height / radius)), Color("e58569"), 2.0, 7.0)
		text_at(Vector2(16, 72), "CME slab: prescribed propagating disturbance", Color("e8a18a"), 11)
	if layers["Solar flare (illustrative)"]:
		var phase := fmod(engine.time_s * 0.4, 1.0)
		draw_arc(Vector2(0, size.y * 0.6), 25 + phase * 100, -PI * 0.5, PI * 0.5, 48, Color(0.95, 0.55, 0.25, 0.6 * (1.0 - phase)), 3, true)
		text_at(Vector2(12, size.y * 0.6 + 125), "Solar flare · illustrative", Color("ecc278"), 11)
	var spectrum := ["Infrared", "Visible", "Ultraviolet", "X-rays", "Gamma rays"]
	var colors := [Color("ed9468"), Color("eccb79"), Color("a495ef"), Color("80beeb"), Color("ed8bc0")]
	for i in range(spectrum.size()):
		if layers[spectrum[i]]:
			var points := PackedVector2Array()
			var y: float = 98 + i * 21
			for x in range(16, int(size.x) - 16, 3):
				points.append(Vector2(x, y + sin(x * (0.04 + i * 0.035) - engine.time_s * 0.4) * 4))
			if points.size() > 1:
				draw_polyline(points, Color(colors[i], 0.35), 1.0, true)
			text_at(Vector2(20, y - 6), spectrum[i] + " · educational only; no magnetic attenuation", colors[i], 10)
	text_at(Vector2(16, 26), Lang.text(sim.config.planet) + "  /  태양풍과 자기권", Color("d2e3ef"), 16)
	text_at(Vector2(16, 47), "태양 (-x)   →   태양풍 (+x)   ·   입자 물리 2.5D", Color("ecc278"), 12)
	text_at(Vector2(16, size.y - 26), "포인터 x=%s km  y=%s km  |  거리 %s km" % [Num.number(mouse_world.x * radius / 1000), Num.number(mouse_world.y * radius / 1000), Num.number(mouse_world.length() * radius / 1000)], Color("afc4d7"), 11)
	var bp: PackedFloat64Array = engine.fields.magnetic(EM.vec(mouse_world.x * radius, mouse_world.y * radius), engine.time_s, sim.config.shield_on)
	text_at(Vector2(16, size.y - 9), "자기장 %s nT  |  휠: 확대·축소  /  오른쪽 드래그: 이동" % Num.number(EM.length(bp) * 1e9), Color("90b6cc"), 11)
	var basis := size - Vector2(64, 68)
	var ex := Vector2(30, 0).rotated(rotation_view)
	var ey := Vector2(0, 30).rotated(rotation_view)
	ex.y *= -1
	ey.y *= -1
	draw_line(basis, basis + ex, Color("f0938c"), 2)
	draw_line(basis, basis + ey, Color("8cdab9"), 2)
	text_at(basis + ex, "+x", Color("f0938c"), 11)
	text_at(basis + ey, "+y", Color("8cdab9"), 11)
	if layers["Field map"]:
		text_at(Vector2(size.x - 205, 24), "|B| log scale: 0.1—100,000 nT", Color("81d9c9"), 11)
