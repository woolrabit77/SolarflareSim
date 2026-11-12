extends Control
## Global kinematic source overview with deliberately compressed visual distances.
const EM = preload("res://scripts/physics/em.gd")
const Solar = preload("res://scripts/physics/solar_source.gd")
const Num = preload("res://scripts/model/number_format.gd")
const Lang = preload("res://scripts/ui/language.gd")
const SunRenderer = preload("res://scripts/view/sun_renderer.gd")
const PlanetRenderer = preload("res://scripts/view/planet_renderer.gd")
var sim: RefCounted
var sun: Node
var planet: Node
var font: Font
var compact: bool = false
var visual_zoom: float = 1.0
var pan := Vector2.ZERO
var dragging: bool = false
var stars: Array = []
var show_streams: bool = true
signal inspect_planet

func _ready() -> void:
	clip_contents = true
	font = Lang.font()
	sun = SunRenderer.new()
	planet = PlanetRenderer.new()
	add_child(sun)
	add_child(planet)
	set_compact(false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42675
	for i in range(240):
		stars.append([Vector2(rng.randf(), rng.randf()), rng.randf_range(0.15,0.6)])

func set_compact(value: bool) -> void:
	compact = value
	custom_minimum_size = Vector2(300, 116 if compact else 300)
	size_flags_vertical = Control.SIZE_FILL if compact else Control.SIZE_EXPAND_FILL
	visual_zoom = 1.0
	pan = Vector2.ZERO
	queue_redraw()

func reset_view() -> void:
	visual_zoom = 1.0
	pan = Vector2.ZERO
	queue_redraw()

func focus_sun() -> void:
	if compact:
		return
	visual_zoom = 2.1
	pan = Vector2(size.x * 0.5, size.y * 0.48) - base_sun() * visual_zoom
	queue_redraw()

func base_sun() -> Vector2:
	return Vector2(size.x * 0.15, size.y * (0.53 if not compact else 0.43))

func solar_position() -> Vector2:
	return base_sun() * visual_zoom + pan

func planet_position() -> Vector2:
	return Vector2(size.x * 0.81, size.y * (0.53 if not compact else 0.43)) * visual_zoom + pan

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			dragging = event.pressed
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT and event.double_click:
			inspect_planet.emit()
		if not compact and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var factor := 1.15 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0/1.15
			var before: Vector2 = (event.position-pan)/visual_zoom
			visual_zoom = clampf(visual_zoom*factor,0.5,5.0)
			pan = event.position-before*visual_zoom
			accept_event()
	if event is InputEventMouseMotion and dragging and not compact:
		pan += event.relative
	queue_redraw()

func _process(_delta: float) -> void:
	if sim == null or sim.engine == null:
		return
	sun.set_time(sim.engine.time_s)
	planet.set_planet(sim.config.planet)
	queue_redraw()

func text_at(p: Vector2, text: String, color := Color("a4bacc"), pixels: int = 12) -> void:
	draw_string(font,p,text,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels,color)

func elapsed_text(seconds: float) -> String:
	if seconds >= 86400:
		return Num.number(seconds/86400,4) + " 일"
	if seconds >= 3600:
		return Num.number(seconds/3600,4) + " 시간"
	if seconds >= 60:
		return Num.number(seconds/60,4) + " 분"
	return Num.number(seconds,4) + " 초"

func draw_stream(source: Vector2, target: Vector2, radius: float, speed: float, launch_s: float, color: Color, duration: float = INF) -> void:
	var distance: float = Solar.flight_distance(sim.config, sim.engine.fields.domain().xmin)
	var flight := distance / speed
	var time: float = sim.engine.time_s - launch_s
	if time <= 0.0:
		return
	var interval := maxf(flight/28.0,1.0)
	var last_birth := int(floorf(time/interval))
	var lanes := 5 if compact else 13
	var span: float = target.x-source.x-radius-25.0*visual_zoom
	for j in range(30):
		var birth := last_birth-j
		if birth < 0:
			continue
		if birth*interval >= duration:
			continue
		var age := time-birth*interval
		var progress := age/flight
		if progress > 1.0:
			continue
		for lane in range(lanes):
			var angle := lerpf(-0.26,0.26,float(lane)/maxf(lanes-1,1))
			if compact:
				angle *= 0.22
			var direction := Vector2.from_angle(angle)
			var pos := source + direction*(radius+span*progress)
			draw_circle(pos,4.5,Color(color,0.08))
			draw_line(pos-direction*(6.0 if compact else 11.0),pos,Color(color,0.65),1.2,true)
			draw_circle(pos,1.5,Color(color,0.9))
	if time < flight and not compact:
		var front_radius := radius+span*clampf(time/flight,0,1)
		draw_arc(source,front_radius,-0.33,0.33,48,Color(color,0.24),1.2,true)
		var nose := source+Vector2(front_radius,0)
		text_at(nose+Vector2(-30,-front_radius*0.32-10),"방출 전선",color,11)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("03070d"))
	if sim == null or sun == null or sun.texture == null:
		return
	for star in stars:
		draw_circle(star[0]*size,0.65,Color(0.6,0.7,0.9,star[1]))
	var source := solar_position()
	var target := planet_position()
	var sun_radius: float = (24.0 if compact else minf(size.y*0.15,78.0))*visual_zoom
	var planet_radius: float = (12.0 if compact else 34.0)*visual_zoom
	var inlet_x: float = sim.engine.fields.domain().xmin
	var arrival := Solar.first_arrival(sim.config,inlet_x)
	var remaining := maxf(arrival-sim.engine.time_s,0.0)
	var arrived: bool = sim.engine.time_s >= arrival
	draw_dashed_line(source,target,Color(0.6,0.45,0.2,0.18),1.0,7)
	if show_streams and Solar.enabled(sim.config):
		draw_stream(source,target,sun_radius,sim.config.speed_m_s,0.0,Color("ffbe61"))
		if sim.config.storm_enabled and sim.engine.time_s >= sim.config.storm_start_s:
			draw_stream(source,target,sun_radius,sim.config.storm_speed_m_s,sim.config.storm_start_s,Color("f77958"),sim.config.storm_duration_s)
	draw_texture_rect(sun.texture,Rect2(source-Vector2.ONE*sun_radius*2,Vector2.ONE*sun_radius*4),false)
	if planet.texture != null:
		draw_texture_rect(planet.texture,Rect2(target-Vector2.ONE*planet_radius*2.4,Vector2.ONE*planet_radius*4.8),false)
	text_at(source+Vector2(-13,sun_radius+20),"태양",Color("ffd395"),14)
	text_at(target+Vector2(-15,planet_radius+20),Lang.text(sim.config.planet),Color("d9eaf6"),14)
	var distance_label := "%s AU  ·  %s km/s" % [Num.number(sim.config.distance_au,4),Num.number(sim.config.speed_m_s/1000,4)]
	if compact:
		text_at(Vector2(12,18),"태양 → "+Lang.text(sim.config.planet)+"  |  "+distance_label,Color("c7dce9"),12)
		var state := ("태양풍 도착 · 국소 입자 추적 중" if arrived else "도착까지 "+elapsed_text(remaining)) if Solar.enabled(sim.config) else "국소 경계 모드 · 이미 도착한 태양풍으로 시작"
		text_at(Vector2(size.x*0.35,72),state,Color("7adbd4") if arrived else Color("edc286"),11)
		text_at(Vector2(12,size.y-8),"거리축 압축 · 천체 크기 확대 · "+("방출부터 경과 " if Solar.enabled(sim.config) else "국소 계산 경과 ")+elapsed_text(sim.engine.time_s),Color("839eb2"),10)
		return
	text_at(Vector2(18,30),"태양에서 시작하는 태양풍" if Solar.enabled(sim.config) else "태양과 행성 · 국소 경계 모드",Color("e4f0f8"),20)
	text_at(Vector2(18,54),"태양 표면 방출 → 행성 방향 전파 → 자기권 입자 추적" if Solar.enabled(sim.config) else "이미 도착한 태양풍을 가정하여 국소 영역을 초기화합니다.",Color("8faac0"),12)
	text_at(Vector2(18,80),"실제 태양–행성 거리  "+distance_label,Color("e6c187"),13)
	var state := "방출 대기 · 재생을 누르세요" if sim.engine.time_s == 0 else ("행성 주변 도착 · 자기권 관측 가능" if arrived else "태양풍 전파 중")
	if not Solar.enabled(sim.config):
		state = "국소 영역 초기화 완료 · 자기권 관측으로 이동"
	text_at(Vector2(18,size.y-101),state,Color("7adbd4") if arrived else Color("ffd395"),16)
	text_at(Vector2(18,size.y-77),"방출부터 경과 "+elapsed_text(sim.engine.time_s)+"   |   국소 영역 도달까지 "+elapsed_text(remaining),Color("c5d6e3"),12)
	text_at(Vector2(18,size.y-55),"전역 구간: 일정속도 방사형 전파 근사 · 행성 주변: 2.5D 로런츠 입자 추적",Color("8ca9c0"),11)
	text_at(Vector2(18,size.y-33),"거리축 압축 / 천체 크기 확대 · 표면과 코로나 모양은 시각 효과",Color("8ca9c0"),11)
	text_at(Vector2(18,size.y-12),"휠: 확대·축소  /  오른쪽 드래그: 이동  /  더블클릭: 자기권 관측",Color("668fa9"),11)
