extends Control
signal probe_selected(position_m: PackedFloat64Array)
## Computed particle histories and prescribed magnetic fields on the common canvas.
const EM = preload("res://scripts/physics/em.gd")
const Solar = preload("res://scripts/physics/solar_source.gd")
const Num = preload("res://scripts/model/number_format.gd")
const Lang = preload("res://scripts/ui/language.gd")
var sim: RefCounted
var layers := {"Wind streams":true,"Field lines":true,"Field map":true,"Particles":false,"Impacts":true,"Boundaries":true,"Indicators":true,"Coordinate grid":true,"Coordinate readout":true,"OFF overlay":false,"Solar flare (illustrative)":false,"Infrared":false,"Visible":false,"Ultraviolet":false,"X-rays":false,"Gamma rays":false}
var field_layer := "Combined"
var field_min_t: float = 1e-9
var field_max_t: float = 1e-4
var field_unit := "nT"
var field_logarithmic: bool = true
var line_density: int = 42
var pressure_shape: bool = false
var center := Vector2.ZERO
var zoom: float = 30.0
var rotation_view: float = 0.0
var overview: bool = true
var mouse_world := Vector2.ZERO
var dragging: bool = false
var cache_dirty: bool = true
var trails: Dictionary = {}
var trail_time: float = -1.0
var trail_branch: bool = true
var planet_renderer: Node
var sun_renderer: Node
var overlay: Node2D
var stream: ColorRect
var stream_material: ShaderMaterial
var font: Font
var stars: Array = []
var last_revision: int = -1
var last_draw_time: float = -1.0
var last_settings := ""
var frame_ms: float = 0.0
var visual_phase: float = 0.0
var preview_time_s: float = 0.0
var playback_rate: float = 100.0
var wind_paths: MeshInstance2D
var visible_trajectory_count: int=0
var auto_planet_camera: bool=true
var unified: bool=false
var show_trajectories: bool=true
var trajectory_overlay: Node2D

func trajectory_visible(id: int) -> bool:
	var fraction: float=clampf(float(wind_paths.base_count)/128.0*sqrt(maxf(zoom/overview_zoom(),1.0)),0.03,1.0)
	return float((id*37)%128)/128.0<fraction

func display_time() -> float:
	return sim.on.time_s

func advance_preview(delta: float) -> void:
	# A stopped integrator never advances a second, unrelated visual clock.
	preview_time_s=sim.on.time_s

func _ready() -> void:
	clip_contents=true
	custom_minimum_size=Vector2(320,240)
	font=Lang.font()
	var background := ColorRect.new()
	background.color=Color("02060c")
	background.mouse_filter=Control.MOUSE_FILTER_IGNORE
	background.z_index=-10
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	overlay=preload("res://scripts/view/field_overlay.gd").new()
	add_child(overlay)
	trajectory_overlay=preload("res://scripts/view/trajectory_overlay.gd").new();add_child(trajectory_overlay)
	wind_paths=preload("res://scripts/view/wind_paths.gd").new()
	add_child(wind_paths)
	planet_renderer=preload("res://scripts/view/planet_renderer.gd").new()
	sun_renderer=preload("res://scripts/view/sun_renderer.gd").new()
	add_child(planet_renderer)
	add_child(sun_renderer)
	var rng := RandomNumberGenerator.new()
	rng.seed=73517
	for i in range(280):
		stars.append([Vector2(rng.randf(),rng.randf()),rng.randf_range(0.15,0.6)])
	resized.connect(func():
		if overview:fit_overview()
		elif auto_planet_camera:focus_planet()
		invalidate()
	)
	reset_view()

func invalidate() -> void:
	cache_dirty=true
	queue_redraw()

func reset_view() -> void:
	rotation_view=0.0
	focus_planet()
	invalidate()

func fit_overview() -> void:
	if sim==null or sim.on==null:
		return
	var domain: Dictionary=sim.on.fields.domain()
	var radius: float=sim.config.radius_m
	zoom=overview_zoom()
	center=Vector2(-size.x*0.10/zoom,size.y*0.02/zoom)

func overview_zoom() -> float:
	if sim==null or sim.on==null: return 1.0
	var domain: Dictionary=sim.on.fields.domain()
	return maxf(0.08,minf(size.x*0.88/((domain.xmax-domain.xmin)/sim.config.radius_m),size.y*0.88/(1.5*domain.height/sim.config.radius_m)))

func focus_planet() -> void:
	overview=false
	auto_planet_camera=true
	var domain: Dictionary=sim.on.fields.domain()
	var left: float=domain.xmin/sim.config.radius_m
	var right: float=domain.xmax/sim.config.radius_m
	center=Vector2((left+right)*0.5,0)
	zoom=maxf(0.08,minf(size.y/10.0,size.x/(right-left+2.0)))
	invalidate()

func focus_satellite() -> void:
	overview=false
	auto_planet_camera=false
	var p: PackedFloat64Array=sim.on.fields.satellite_position(display_time())
	center=Vector2(p[0],p[1])/sim.config.radius_m
	var balance: float=sim.on.fields.satellite_estimate(display_time())
	var scale_r: float=maxf(sim.config.sat_radius_m/sim.config.radius_m, balance/sim.config.radius_m if is_finite(balance) else 0.1)
	zoom=clampf(size.y/(6.0*scale_r),40.0,20000.0)
	invalidate()

func screen(p: Vector2) -> Vector2:
	var v := (p-center).rotated(rotation_view)
	return size*0.5+Vector2(v.x,-v.y)*zoom

func world(p: Vector2) -> Vector2:
	var v := (p-size*0.5)/zoom
	return Vector2(v.x,-v.y).rotated(-rotation_view)+center

func unit_factor() -> float:
	return {"nT":1e-9,"µT":1e-6,"mT":1e-3,"T":1.0}[field_unit]

func field_color(b: float, alpha: float = 1.0) -> Color:
	var f: float=(log(maxf(b,1e-30))-log(field_min_t))/(log(field_max_t)-log(field_min_t)) if field_logarithmic else (b-field_min_t)/(field_max_t-field_min_t)
	var color := Color.from_hsv(0.72*(1.0-clampf(f,0,1)),0.9,0.95)
	color.a=alpha
	return color

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
			var point: Vector2=world(event.position)*sim.config.radius_m
			probe_selected.emit(PackedFloat64Array([point.x,point.y,0.0]))
		if event.button_index in [MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MIDDLE]:
			dragging=event.pressed
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			auto_planet_camera=false
			var before := world(event.position)
			overview=false
			zoom=clampf(zoom*(1.15 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.15),0.08,20000.0)
			center+=before-world(event.position)
			invalidate()
			accept_event()
	if event is InputEventMouseMotion:
		mouse_world=world(event.position)
		if dragging:
			overview=false
			auto_planet_camera=false
			center-=Vector2(event.relative.x,-event.relative.y).rotated(-rotation_view)/zoom
		invalidate()

func _process(delta: float) -> void:
	if sim==null or sim.on==null:
		return
	frame_ms=lerpf(frame_ms,delta*1000.0,0.05)
	visual_phase=fmod(display_time()*0.06,TAU*100.0)
	wind_paths.visible=false
	trajectory_overlay.visible=show_trajectories
	var settings := "%s:%s:%s:%s:%s:%s" % [field_layer,str(layers),str(field_min_t),str(field_max_t),str(line_density),str(pressure_shape)]
	var completed: bool=overlay.task>=0 and WorkerThreadPool.is_task_completed(overlay.task)
	if not cache_dirty and not completed and last_draw_time==display_time() and last_revision==sim.field_revision and trail_branch==sim.config.shield_on and settings==last_settings:
		return
	planet_renderer.set_planet(sim.config.planet)
	sun_renderer.set_time(display_time())
	# Recording published positions is independent of showing them; no hidden-time chord.
	update_trails()
	overlay.update(self)
	last_revision=sim.field_revision
	last_draw_time=display_time()
	last_settings=settings
	cache_dirty=false
	queue_redraw()

func update_trails() -> void:
	var t: float=sim.on.time_s
	var engine: RefCounted=sim.on if sim.config.shield_on else sim.off
	var active: Dictionary={}
	for p in engine.particles:active[p.id]=true
	for id in trails.keys():
		if not active.has(id):trails.erase(id)
	if t==trail_time and trail_branch==sim.config.shield_on:
		return
	if t<trail_time or trail_branch!=sim.config.shield_on:
		trails.clear()
	for p in engine.particles:
		if not trails.has(p.id):
			trails[p.id]={"points":[],"times":[],"time":t,"kind":p.kind}
		var track: Dictionary=trails[p.id]
		if not track.has("times"):
			track.points=[];track.times=[]
		track.points.append(Vector2(p.p[0],p.p[1])/sim.config.radius_m)
		track.times.append(t)
		track.time=t
		# Expired samples disappear. Never reconnect a thinned old history with
		# straight chords; keep only consecutive recent published samples.
		while track.points.size()>192 or (not track.times.is_empty() and t-track.times[0]>70.0):
			track.points.pop_front();track.times.pop_front()
	for id in trails.keys():
		if t-trails[id].time>70.0:
			trails.erase(id)
	while trails.size()>768:
		trails.erase(trails.keys()[0])
	trail_time=t
	trail_branch=sim.config.shield_on

func solar_position() -> Vector2:
	return Vector2(size.x*0.06,screen(Vector2.ZERO).y)

func solar_radius() -> float:
	return minf(size.y*0.045,28.0)

func update_stream() -> void:
	wind_paths.update_paths(self,0.0)

func text_at(p: Vector2, value: String, color := Color("b1c8dc"), pixels: int = 12) -> void:
	draw_string(font,p,value,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels,color)

func elapsed_text(seconds: float) -> String:
	return Num.number(seconds/86400.0,4)+" 일" if seconds>=86400.0 else (Num.number(seconds/3600.0,4)+" 시간" if seconds>=3600.0 else Num.number(seconds,4)+" 초")

func draw_trajectories(engine: RefCounted) -> void:
	var ions := PackedVector2Array()
	var electrons := PackedVector2Array()
	visible_trajectory_count=0
	for id in trails:
		if not trajectory_visible(int(id)):continue
		visible_trajectory_count+=1
		var track: Dictionary=trails[id]
		var points: Array=track.points
		var target: PackedVector2Array=ions if track.kind=="Protons" else electrons
		for i in range(1,points.size()):
			target.append(screen(points[i-1]))
			target.append(screen(points[i]))
		if track.kind=="Protons":
			ions=target
		else:
			electrons=target
	trajectory_overlay.segments=ions+electrons
	trajectory_overlay.queue_redraw()
	if layers["OFF overlay"] and sim.config.shield_on:
		var ghosts := PackedVector2Array()
		for p in sim.off.particles:
			var pos := screen(Vector2(p.p[0],p.p[1])/sim.config.radius_m)
			ghosts.append(pos-Vector2(p.v[0],-p.v[1]).normalized()*10.0)
			ghosts.append(pos)
		if ghosts.size()>1: draw_multiline(ghosts,Color(0.6,0.7,0.8,0.24),1.0,true)

func draw_boundary(r_m: float, color: Color, caption: String) -> void:
	if not is_finite(r_m): return
	var r: float=r_m/sim.config.radius_m
	var points := PackedVector2Array()
	for i in range(120):
		var y: float=lerpf(-r*2.8,r*2.8,float(i)/119.0)
		points.append(screen(Vector2(-r+y*y/(4.0*r),y)))
	draw_polyline(points,Color(color,0.10),7.0,true)
	draw_polyline(points,Color(color,0.7),1.5,true)
	var nose := screen(Vector2(-r,0))
	if nose.x>10 and nose.x<size.x-100:
		var offset := Vector2(-45,-55) if caption.contains("충격파") else Vector2(-25,65)
		draw_line(nose,nose+offset-Vector2(0,8),Color(color,0.3),1.0,true)
		text_at(nose+offset,caption,color,11)

func _draw() -> void:
	if sim==null or planet_renderer==null: return
	for star in stars:
		draw_circle(star[0]*size,0.7,Color(0.7,0.8,1.0,star[1]))
	draw_coordinates()
	var engine: RefCounted=sim.on if sim.config.shield_on else sim.off
	var t: float=display_time()
	if show_trajectories:draw_trajectories(engine)
	var estimates: Dictionary=engine.fields.estimates(t)
	if layers["Boundaries"]:
		draw_boundary(estimates.magnetopause_m,Color("5ee8d0"),"자기권계면 · 압력균형 추정")
		draw_boundary(estimates.bow_shock_m,Color("ff8a68"),"충격파 위치 · 추정")
		var sat_radius: float=engine.fields.satellite_estimate(t) if sim.config.shield_on else NAN
		if is_finite(sat_radius):
			var sat_p: PackedFloat64Array=engine.fields.satellite_position(t)
			var center_sat := screen(Vector2(sat_p[0],sat_p[1])/sim.config.radius_m)
			var visual_radius: float=sat_radius/sim.config.radius_m*zoom
			draw_arc(center_sat,visual_radius,PI*0.5,PI*1.5,72,Color(0.55,0.95,0.75,0.7),1.5,true)
			if visual_radius>12.0: text_at(center_sat+Vector2(-visual_radius,-visual_radius-8),"위성 자체장 압력균형 규모 · 추정",Color("8cebb8"),11)
	var origin := screen(Vector2.ZERO)
	if layers["Indicators"]:
		draw_set_transform(origin,-rotation_view)
		draw_texture_rect(planet_renderer.texture,Rect2(-Vector2.ONE*zoom*2.4,Vector2.ONE*zoom*4.8),false)
		draw_set_transform(Vector2.ZERO)
		text_at(origin+Vector2(zoom+8,zoom+20),Lang.text(sim.config.planet),Color("d9ecf8"),14)
		var satellite: PackedFloat64Array=engine.fields.satellite_position(t)
		var sat := screen(Vector2(satellite[0],satellite[1])/sim.config.radius_m)
		draw_rect(Rect2(sat-Vector2(15,4),Vector2(30,8)),Color("46819e"))
		draw_rect(Rect2(sat-Vector2(3,7),Vector2(6,14)),Color("d9e6eb"))
		text_at(sat+Vector2(-24,-20),"위성 "+("ON" if sim.config.satellite_enabled else "OFF"),Color("8cebe1"),12)
	if overview:
		var sun := solar_position()
		var radius := solar_radius()
		draw_texture_rect(sun_renderer.texture,Rect2(sun-Vector2.ONE*radius*2.0,Vector2.ONE*radius*4.0),false)
		text_at(sun+Vector2(-13,radius+22),"태양",Color("ffd28c"),15)
		var domain: Dictionary=engine.fields.domain()
		var inlet := screen(Vector2(domain.xmin/sim.config.radius_m,0))
		text_at(Vector2(18,size.y-48),"태양 → 지구 · 수치 적분한 입자 이력 · 지정 외부장",Color("8aaec5"),12)
		text_at(Vector2(18,size.y-27),"거리축 압축 · 옅은 선: 예상 경로 / 밝은 구간: 도달 범위 · 실제 거리 "+Num.number(sim.config.distance_au,4)+" AU",Color("708da4"),11)
		if not engine.fields.wind(t).present:
			text_at(Vector2(18,54),"도착 전 예상 유선 · 도착까지 "+elapsed_text(Solar.next_inflow(sim.config,t,0)-t),Color("ffd28c"),14)
		else:
			text_at(Vector2(18,54),"수치 입자 궤적 · 지정 외부장 모델",Color("ffd28c"),14)
		if inlet.x>sun.x+radius and inlet.x<size.x:
			text_at(Vector2(inlet.x+7,99),"국소 영역 · SI 좌표",Color("6b90a9"),10)
	if layers["Impacts"]:
		for p in engine.impact_points: draw_circle(screen(Vector2(p[0],p[1])/sim.config.radius_m),2.0,Color("ff835e"))
	var plane: float=sim.config.measurement_x_r
	var height: float=sim.config.measurement_halfheight_r
	draw_dashed_line(screen(Vector2(plane,-height)),screen(Vector2(plane,height)),Color(0.7,0.6,1.0,0.35),1,6)
	if not unified:text_at(Vector2(18,28),"SOLAR WIND LAB  /  "+Lang.text(sim.config.planet)+"  /  "+("지구·행성장 + 위성장" if sim.config.planet_field_enabled else "위성 단독 조건 · 행성장 제외"),Color("d2e5f2"),16)
	draw_legend()
	var w: Dictionary=engine.fields.wind(t)
	var pressure := "태양풍 동압 "+Num.number(w.dynamic_pressure*1e9,4)+" nPa"
	if is_finite(estimates.magnetopause_m):
		var b: PackedFloat64Array=engine.fields.planet_field(EM.vec(-estimates.magnetopause_m,0))
		pressure+="  |  경계의 행성 자기압 "+Num.number(EM.magnetic_pressure(EM.length(b))*1e9,4)+" nPa"
	text_at(Vector2(18,size.y-8),pressure+"  ·  경계·꼬리: 압력 형상 안내 / 자기장 자체 변형·MHD 미계산",Color("7da1b8"),11)
	if not overview:
		var b: PackedFloat64Array=engine.fields.magnetic(EM.vec(mouse_world.x*sim.config.radius_m,mouse_world.y*sim.config.radius_m),t,sim.config.shield_on,field_layer)
		text_at(Vector2(18,54),"포인터 |B| "+Num.number(EM.length(b)/unit_factor(),4)+" "+field_unit+"  ·  "+Lang.text(field_layer),Color("9bd6eb"),12)
	draw_educational_layers(t)
	if not overview: draw_solar_inset(t)

func draw_solar_inset(t: float) -> void:
	var panel:=Rect2(14,80,200,102)
	draw_rect(panel,Color(0.015,0.035,0.06,0.9))
	text_at(panel.position+Vector2(10,17),"태양에서 공급 · 거리 압축",Color("9bb8cd"),11)
	var sun:=panel.position+Vector2(36,56)
	var earth:=panel.position+Vector2(165,56)
	draw_texture_rect(sun_renderer.texture,Rect2(sun-Vector2(36,36),Vector2(72,72)),false)
	var progress: float=1.0 if not Solar.enabled(sim.config) else clampf(t/maxf(Solar.first_arrival(sim.config,sim.on.fields.domain().xmin),1.0),0.0,1.0)
	for i in range(7):
		var y: float=float(i-3)*3.0
		var start:=sun+Vector2(20,y)
		draw_line(start,start.lerp(earth-Vector2(10,-y),progress),Color(1.0,0.72,0.35,0.65),1.0,true)
	draw_circle(earth,8,Color("588eae"))
	text_at(panel.position+Vector2(135,91),"관측 영역",Color("9bb8cd"),10)

func draw_coordinates() -> void:
	if layers["Coordinate grid"]:
		var step: float=pow(10.0,floorf(log(100.0/zoom)/log(10.0)))
		if step*zoom<45.0: step*=2.0
		var domain: Dictionary=sim.on.fields.domain()
		var left: float=maxf(domain.xmin/sim.config.radius_m,center.x-size.length()/zoom)
		var right: float=minf(domain.xmax/sim.config.radius_m,center.x+size.length()/zoom)
		var height: float=domain.height/sim.config.radius_m
		var x: float=ceilf(left/step)*step
		for i in range(mini(160,int(maxf(right-x,0)/step)+1)):
			draw_line(screen(Vector2(x+i*step,-height)),screen(Vector2(x+i*step,height)),Color(0.4,0.6,0.8,0.035),1)
		var y: float=-ceilf(height/step)*step
		for i in range(mini(160,int(2.0*height/step)+2)):
			draw_line(screen(Vector2(left,y+i*step)),screen(Vector2(right,y+i*step)),Color(0.4,0.6,0.8,0.035),1)
	if layers["Coordinate readout"]:
		var radius: float=sim.config.radius_m
		var coordinate_text := "x %s km · y %s km · r %s km" % [Num.number(mouse_world.x*radius/1000,3),Num.number(mouse_world.y*radius/1000,3),Num.number(mouse_world.length()*radius/1000,3)]
		if overview and mouse_world.x*radius<sim.on.fields.domain().xmin: coordinate_text="전파 구간 · 압축 축 / 국소 영역에서 SI 좌표 표시"
		text_at(Vector2(size.x-420,size.y-35),coordinate_text,Color("799aae"),10)
		var basis := Vector2(size.x-65,size.y-85)
		var ex := Vector2(28,0).rotated(-rotation_view)
		var ey := Vector2(0,-28).rotated(-rotation_view)
		draw_line(basis,basis+ex,Color("f48e74"),1.5)
		draw_line(basis,basis+ey,Color("7cdbbf"),1.5)
		text_at(basis+ex, "+x",Color("f48e74"),10)
		text_at(basis+ey, "+y",Color("7cdbbf"),10)

func draw_educational_layers(t: float) -> void:
	if layers["Solar flare (illustrative)"] and overview:
		var phase: float=fmod(t*0.04,1.0)
		draw_arc(solar_position(),solar_radius()*(1.0+phase),-0.7,0.7,48,Color(1.0,0.5,0.2,0.5*(1.0-phase)),2,true)
	var names := ["Infrared","Visible","Ultraviolet","X-rays","Gamma rays"]
	for i in range(names.size()):
		if not layers[names[i]]: continue
		var path := PackedVector2Array()
		for x in range(20,int(size.x)-20,4): path.append(Vector2(x,115+i*24+sin(x*(0.03+i*0.025)-t*0.3)*4))
		draw_polyline(path,Color.from_hsv(float(i)/8.0,0.5,0.9,0.3),1,true)
		text_at(Vector2(20,108+i*24),Lang.text(names[i])+" · 교육용 / 자기장 감쇠 미계산",Color("9bb1c7"),10)

func draw_legend() -> void:
	if not layers["Field lines"] and not layers["Field map"]: return
	var x: float=size.x-260.0
	text_at(Vector2(x,28),"|B| · "+Lang.text(field_layer)+" · "+("로그" if field_logarithmic else "선형"),Color("d9ebf6"),12)
	for i in range(160):
		var f: float=float(i)/159.0
		var b: float=exp(lerpf(log(field_min_t),log(field_max_t),f)) if field_logarithmic else lerpf(field_min_t,field_max_t,f)
		draw_rect(Rect2(x+i*1.4,39,1.5,7),field_color(b))
	text_at(Vector2(x,62),Num.number(field_min_t/unit_factor(),3)+" — "+Num.number(field_max_t/unit_factor(),3)+" "+field_unit,Color("a7c4d8"),11)
