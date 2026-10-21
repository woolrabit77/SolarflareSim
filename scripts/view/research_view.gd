extends Control
signal probe_selected(position_m: PackedFloat64Array)
signal result_published
const Palette=preload("res://scripts/model/result_palette.gd")
## Renderer of imported fields only. No dipole addition or generated flow obstacles.
const Num=preload("res://scripts/model/number_format.gd")
const Lang=preload("res://scripts/ui/language.gd")
var player: RefCounted
var font: Font
var field: String="n_m3"
var plane: int=2
var offset_r: float=0.0
var density: int=24
var show_magnetic: bool=true
var automatic_range: bool=true
var low: float=0.1
var high: float=30.0
var center:=Vector2(8,0)
var zoom: float=15.0
var dragging: bool=false
var texture: ImageTexture
var slice_bounds:=Rect2()
var velocity_lines: Array=[]
var magnetic_lines: Array=[]
var cache_key: String=""
var draw_time: float=-INF
var field_low: float=0.0
var field_high: float=1.0
var sampling_ms: float=0.0
var geometry_job: RefCounted
var geometry_task: int=-1
var geometry_token: String=""
var geometry_needed: bool=false
var geometry_message: String=""
var cache_style: String=""
var geometry_field_time: float=0.0
var unified: bool=false
var result_context: RefCounted
var logarithmic: bool=false
var show_velocity: bool=true
var show_map: bool=true
var show_paths: bool=false
var show_observations: bool=true
var path_lines: Array=[]
var line_values: Dictionary={}
var planet_texture: Texture2D

func _ready() -> void:
	clip_contents=true
	font=Lang.font()
	mouse_filter=Control.MOUSE_FILTER_STOP
	resized.connect(func():fit();queue_redraw())

func fit() -> void:
	if player==null or player.dataset==null or player.dataset.kind!="mhd":return
	var axes: Array=player.dataset.axes
	var indices: Array=plane_indices()
	var r: float=player.dataset.metadata.radius_m
	var left: float=axes[indices[0]][0]/r
	var right: float=axes[indices[0]][-1]/r
	var bottom: float=axes[indices[1]][0]/r
	var top: float=axes[indices[1]][-1]/r
	center=Vector2((left+right)*0.5,(bottom+top)*0.5)
	zoom=maxf(0.2,minf(size.x/(right-left+2.0),size.y/(top-bottom+4.0)))

func plane_indices() -> Array:
	return [[1,2],[0,2],[0,1]][plane]

func screen(p: Vector2) -> Vector2:
	return size*0.5+Vector2(p.x-center.x,-p.y+center.y)*zoom

func world(p: Vector2) -> Vector2:
	var v: Vector2=(p-size*0.5)/zoom
	return center+Vector2(v.x,-v.y)

func project(p: Vector3) -> Vector2:
	var indices: Array=plane_indices()
	return Vector2(p[indices[0]],p[indices[1]])/float(player.dataset.metadata.radius_m)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed and event.button_index==MOUSE_BUTTON_LEFT and player!=null and player.dataset!=null and player.dataset.kind=="mhd":
			var point: Vector2=world(event.position)*player.dataset.metadata.radius_m
			var indices: Array=plane_indices()
			var p:=PackedFloat64Array([0.0,0.0,0.0]);p[indices[0]]=point.x;p[indices[1]]=point.y;p[plane]=offset_r*player.dataset.metadata.radius_m
			probe_selected.emit(p)
		if event.button_index in [MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MIDDLE]:dragging=event.pressed
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			var before: Vector2=world(event.position)
			zoom=clampf(zoom*(1.15 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.15),0.2,5000)
			center+=before-world(event.position)
			queue_redraw()
			accept_event()
	if event is InputEventMouseMotion and dragging:
		center-=Vector2(event.relative.x,-event.relative.y)/zoom
		queue_redraw()

func _process(_delta: float) -> void:
	if not visible or player==null or player.dataset==null:return
	var index: int=player.dataset.index_at(player.field_time(player.time))
	var style: String=style_key()
	var key: String=style+":"+str(index)
	if key!=cache_key:
		cache_key=key
		geometry_needed=player.dataset.kind=="mhd"
		if style!=cache_style:
			cache_style=style
			texture=null
			velocity_lines=[]
			magnetic_lines=[]
			path_lines=[];line_values={}
			field_low=0;field_high=1
			geometry_message="새 단면 준비 중"
		queue_redraw()

	if geometry_task>=0 and WorkerThreadPool.is_task_completed(geometry_task):
		WorkerThreadPool.wait_for_task_completion(geometry_task)
		geometry_task=-1
		if geometry_token==cache_style:
			var result: Dictionary=geometry_job.result
			texture=ImageTexture.create_from_image(result.image)
			slice_bounds=result.bounds
			velocity_lines=result.velocity
			magnetic_lines=result.magnetic
			path_lines=result.get("paths",[]);line_values=result.get("line_values",{})
			field_low=result.low
			field_high=result.high
			sampling_ms=result.elapsed_ms
			geometry_message=result.message
			geometry_field_time=result.field_time
			result_published.emit()
			queue_redraw()
		geometry_job=null
	if geometry_needed and geometry_task<0:
		geometry_needed=false
		rebuild(index)
	if draw_time!=player.time:
		draw_time=player.time
		queue_redraw()

func style_key() -> String:
	# Decimal %f would collapse nanotesla bounds to the same six-decimal key.
	return str(player.dataset.get_instance_id())+":"+var_to_bytes([field,plane,offset_r,density,show_magnetic,automatic_range,low,high,logarithmic,show_velocity,show_paths,show_map]).hex_encode()

func metric(s: Dictionary) -> float:
	return preload("res://scripts/model/research_dataset.gd").metric(s,field)

func _exit_tree() -> void:
	if geometry_task>=0:WorkerThreadPool.wait_for_task_completion(geometry_task)

func metric_label() -> String:
	if result_context!=null:return result_context.palette.LABELS[field]+" "+result_context.palette.unit(field)
	return {"n_m3":"밀도 · 수소 환산 cm⁻³","speed":"속도 km/s","p_pa":"압력 nPa","b":"자기장 |B| nT","j":"전류 |J| µA/m²"}[field]

func display_factor() -> float:
	return result_context.palette.factor(field) if result_context!=null else {"n_m3":1e6,"speed":1e3,"p_pa":1e-9,"b":1e-9,"j":1e-6}[field]

func rebuild(index: int) -> void:
	if index<0:return
	geometry_job=preload("res://scripts/view/research_geometry_job.gd").new()
	geometry_token=cache_style
	var options: Dictionary={"field":field,"plane":plane,"offset_r":offset_r,"density":density,"show_magnetic":show_magnetic,"automatic_range":automatic_range,"low":low,"high":high,"logarithmic":logarithmic,"show_velocity":show_velocity,"show_map":show_map,"show_paths":show_paths}
	geometry_task=WorkerThreadPool.add_task(geometry_job.run.bind(player.dataset,player.field_time(player.time),options),false,"Imported 3D MHD display geometry")

func text_at(p: Vector2,t: String,color: Color=Color("c4d8e8"),font_size: int=13) -> void:
	draw_string(font,p,t,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,color)

func _draw() -> void:
	if player==null or player.dataset==null or font==null:return
	draw_rect(Rect2(Vector2.ZERO,size),Color("030911"))
	if player.dataset.kind=="observations":
		if show_observations:draw_observations()
		return
	if texture!=null and show_map:
		var top_left: Vector2=screen(Vector2(slice_bounds.position.x,slice_bounds.end.y))
		var extent: Vector2=slice_bounds.size*zoom
		draw_texture_rect(texture,Rect2(top_left,extent),false)
	# B stays above flow paths; contrasting rims preserve its physical palette
	# even when the map underneath has exactly the same sampled value/color.
	for spec in [["velocity",velocity_lines,show_velocity],["paths",path_lines,show_paths],["magnetic",magnetic_lines,show_magnetic]]:
		if not spec[2]:continue
		var line_index: int=0
		for path in spec[1]:
			var points:=PackedVector2Array()
			for p in path:points.append(screen(project(p)))
			var colors:=PackedColorArray()
			var values: PackedFloat64Array=line_values[spec[0]][line_index] if line_values.has(spec[0]) and line_index<line_values[spec[0]].size() else PackedFloat64Array()
			for i in range(points.size()):colors.append(Palette.color(values[i],field_low,field_high,logarithmic,1.0 if spec[0]=="magnetic" else 0.95) if i<values.size() and is_finite(values[i]) else Color("a8ccd2"))
			if points.size()>1:
				if spec[0]=="magnetic":
					draw_polyline(points,Color(0.01,0.025,0.04,0.92),5.0,true)
					draw_polyline(points,Color(0.9,0.96,1.0,0.9),3.0,true)
				draw_polyline_colors(points,colors,1.8 if spec[0]=="magnetic" else (2.0 if spec[0]=="paths" else 1.1),true)
				if spec[0]=="paths":draw_circle(points[-1],2.8,colors[-1])
			line_index+=1
	var earth: Vector2=screen(Vector2.ZERO)
	if absf(offset_r)<1.0:
		if planet_texture!=null and plane==2 and is_zero_approx(offset_r):draw_texture_rect(planet_texture,Rect2(earth-Vector2.ONE*zoom*2.4,Vector2.ONE*zoom*4.8),false)
		else:draw_circle(earth,maxf(zoom*sqrt(1.0-offset_r*offset_r),2.0),Color("1a416b"))
	var inner: float=player.dataset.metadata.get("inner_boundary_rp",2.0)
	if absf(offset_r)<inner:draw_arc(earth,maxf(zoom*sqrt(inner*inner-offset_r*offset_r),2.0),0,TAU,64,Color("8395a5"),1)
	var p: PackedFloat64Array=result_context.selected_probe() if result_context!=null else player.position_at(geometry_field_time)
	if p.size()==3:
		var point: Vector2=screen(project(Vector3(p[0],p[1],p[2])))
		draw_circle(point,5,Color("ffcd64"))
		text_at(point+Vector2(9,-8),player.probe_label,Color("ffdc8c"))
	if unified:
		text_at(Vector2(14,22),metric_label()+" · "+Num.number(field_low/display_factor(),4)+" — "+Num.number(field_high/display_factor(),4)+" · "+("로그" if logarithmic else "선형"),Color("dceaf4"),12)
		text_at(Vector2(14,42),"3D 경로의 단면 투영 · 테두리 선: 자기력선 · 유체 경로: 끝점 표시",Color("9db8c8"),11)
		if geometry_task>=0:text_at(Vector2(14,size.y-12),"새 결과 준비 중 · 화면/수치는 게시된 장 시각 유지",Color("ccbc8c"),11)
		return
	text_at(Vector2(18,28),"외부 3D MHD 결과 · "+player.dataset.metadata.title,Color("e2effa"),16)
	text_at(Vector2(18,51),metric_label()+"  "+Num.number(field_low/display_factor(),3)+" — "+Num.number(field_high/display_factor(),3))
	text_at(Vector2(18,73),"테두리 선: 실제 B 자기력선 · 선 색: 선택 물리량 · 3D 적분의 단면 투영")
	text_at(Vector2(18,95),"단면 "+["x","y","z"][plane]+" = %.2f Rp" % offset_r+" · "+(geometry_message if not geometry_message.is_empty() else ("새 단면 준비 중" if geometry_task>=0 else "")))
	text_at(Vector2(18,size.y-43),"%.2f Rp 내부 경계 · 위성장 추가 없음 · " % inner+("정상상태 장 · 관측기 이동은 별도" if player.dataset.metadata.time_basis=="steady_state" else "화면 장 %.3f s / 재생 커서 %.3f s" % [geometry_field_time,player.time]))
	var sample: Dictionary=player.dataset.sample(p,geometry_field_time) if texture!=null else {}
	text_at(Vector2(18,size.y-20),"관측점: "+("자료 없음 / 경계·품질 범위 밖" if sample.is_empty() else "n %.3f cm⁻³ · U %.1f km/s · P %.3f nPa · B %.2f nT" % [sample.n_m3*1e-6,Vector3(sample.ux,sample.uy,sample.uz).length()*1e-3,sample.p_pa*1e9,Vector3(sample.bx,sample.by,sample.bz).length()*1e9]))

func draw_observations() -> void:
	text_at(Vector2(20,30),"실제 관측 입력 · "+player.dataset.metadata.title,Color("e4f1fc"),18)
	text_at(Vector2(20,53),"지구 앞쪽 충격파 기준 UTC · 추가 L1 지연 0 · 결측 보간 없음 · 자기권 반응 계산 없음")
	var plots: Array=[["밀도 cm⁻³","n_m3",1e-6],["속도 km/s","speed_m_s",1e-3],["온도 K","temperature_k",1.0],["태양 반대 IMF · −GSM Bx nT","bx",1e9],["북쪽 IMF · GSM Bz nT","by",1e9],["옆쪽 IMF · GSM By nT","bz",1e9],["양성자 동압 nPa","pressure",1e9]]
	var h: float=(size.y-120)/plots.size()
	for j in range(plots.size()):
		var spec: Array=plots[j]
		var area:=Rect2(210,85+j*h,size.x-245,h-24)
		var max_v: float=-INF
		var min_v: float=INF
		var vals: Array=[]
		for row in player.dataset.rows:
			var value: Variant=null
			if row.valid:
				if spec[1] in ["bx","by","bz"]:value=row.b_t[["bx","by","bz"].find(spec[1])]*spec[2]
				elif spec[1]=="pressure":value=1.67262192369e-27*row.n_m3*row.speed_m_s*row.speed_m_s*spec[2]
				else:value=row[spec[1]]*spec[2]
				max_v=maxf(max_v,value);min_v=minf(min_v,value)
			vals.append(value)
		if not is_finite(min_v):min_v=0;max_v=1
		if max_v-min_v<1e-20:max_v=min_v+1.0
		draw_rect(area,Color("152535"),false)
		text_at(Vector2(20,area.position.y+20),spec[0],Color("9fc2d8"),12)
		text_at(Vector2(20,area.position.y+40),Num.number(min_v,3)+"…"+Num.number(max_v,3),Color("9fc2d8"),11)
		var previous: Vector2=Vector2.ZERO
		var previous_valid: bool=false
		for i in range(vals.size()):
			var x: float=area.position.x+area.size.x*(player.dataset.times[i]-player.dataset.times[0])/maxf(player.dataset.times[-1]-player.dataset.times[0],1)
			if vals[i]==null:
				previous_valid=false
				draw_line(Vector2(x,area.position.y),Vector2(x,area.end.y),Color("85433c"),2)
				continue
			var point:=Vector2(x,area.end.y-area.size.y*(vals[i]-min_v)/(max_v-min_v))
			if previous_valid and player.dataset.times[i]-player.dataset.times[i-1]<=player.dataset.metadata.cadence_s:draw_line(previous,point,Color("67dac5"),1.6,true)
			previous=point;previous_valid=true
		var cursor: float=area.position.x+area.size.x*(player.time-player.dataset.times[0])/maxf(player.dataset.times[-1]-player.dataset.times[0],1)
		draw_line(Vector2(cursor,area.position.y),Vector2(cursor,area.end.y),Color("ffd16e"),1.5)
	text_at(Vector2(125,size.y-17),Time.get_datetime_string_from_unix_time(int(player.dataset.times[0]))+" — "+Time.get_datetime_string_from_unix_time(int(player.dataset.times[-1]))+" UTC · 적색: 자료 없음")
