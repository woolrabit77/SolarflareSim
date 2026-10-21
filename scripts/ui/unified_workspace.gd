extends VBoxContainer
## Single user-facing canvas and controls; render adapters consume one result context.
const Palette=preload("res://scripts/model/result_palette.gd")
const Num=preload("res://scripts/model/number_format.gd")
var shell: Control
var context: RefCounted
var canvas: Control
var plot: Control
var source_options: OptionButton
var quantity_options: OptionButton
var checks: Dictionary={}
var low: SpinBox
var high: SpinBox
var unit_options: OptionButton
var scale_options: OptionButton
var plane_options: OptionButton
var offset: SpinBox
var readout: Label
var model_label: Label
var line_density: SpinBox
var syncing: bool=false
var last_source: String=""
var last_style: String=""
var camera_ready: bool=false
var body_renderer: Node

func _ready() -> void:
	size_flags_vertical=Control.SIZE_EXPAND_FILL
	var controls:=HFlowContainer.new();add_child(controls)
	source_options=shell.option(controls,["시험 입자 · 지정장","실제 관측 · OMNI","공개 MHD · 고지자기","공개 MHD · GAMERA 사건","직접 MHD · 저장된 동압 실험","직접 MHD · 실측 태양풍"],choose_source)
	source_options.custom_minimum_size.x=230
	for pair in [["trajectories","궤적"],["streamlines","유선"],["magnetic","자기력선"],["map","색지도"],["graph","그래프"]]:
		var key: String=pair[0]
		var check:=CheckBox.new();check.text=pair[1];check.button_pressed=context.layers[key]
		check.toggled.connect(func(value):if not syncing:context.layers[key]=value)
		controls.add_child(check);checks[key]=check
	var colors:=HFlowContainer.new();add_child(colors)
	quantity_options=shell.option(colors,["자기장 |B|","밀도","속도","압력","전류 |J|"],func(value):if not syncing:select_quantity(["b","n_m3","speed","p_pa","j"][["자기장 |B|","밀도","속도","압력","전류 |J|"].find(value)]))
	unit_options=shell.option(colors,["nT","µT","mT","T"],func(value):if not syncing:context.palette.magnetic_unit=value;sync_palette())
	low=shell.simple_spin(0,1e30,0,0,"최소",func(_value):change_palette());colors.add_child(low)
	high=shell.simple_spin(1e-30,1e30,0,100,"최대",func(_value):change_palette());colors.add_child(high)
	low.custom_minimum_size.x=145;high.custom_minimum_size.x=145
	low.prefix="최소";high.prefix="최대"
	scale_options=shell.option(colors,["선형","로그"],func(_value):change_palette())
	plane_options=shell.option(colors,["태양–북쪽 xy","태양–옆쪽 xz","북쪽–옆쪽 yz"],func(value):
		if not syncing:context.plane=[2,1,0][["태양–북쪽 xy","태양–옆쪽 xz","북쪽–옆쪽 yz"].find(value)]
	)
	offset=shell.simple_spin(-100,100,0.1,0,"단면 Rp",func(value):if not syncing:context.offset_r=value);colors.add_child(offset)
	line_density=shell.simple_spin(8,128,8,32,"선 수",func(value):if not syncing:context.density=int(value));colors.add_child(line_density)
	shell.button(colors,"화면 맞춤",fit_result)
	model_label=shell.note(self,"")
	canvas=Control.new();canvas.custom_minimum_size=Vector2(320,150);canvas.size_flags_vertical=Control.SIZE_EXPAND_FILL;add_child(canvas)
	readout=shell.note(self,"");readout.add_theme_font_size_override("font_size",11)
	plot=preload("res://scripts/view/result_plot.gd").new();plot.context=context;add_child(plot)
	body_renderer=preload("res://scripts/view/planet_renderer.gd").new();add_child(body_renderer)
	sync_palette()

func add_view(viewer: Control) -> void:
	canvas.add_child(viewer);viewer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewer.probe_selected.connect(select_probe)
	if viewer.has_signal("result_published"):viewer.result_published.connect(refresh_readout)

func choose_source(value: String) -> void:
	if syncing:return
	context.capture_camera()
	match value:
		"시험 입자 · 지정장":shell.set_research_active(false)
		"실제 관측 · OMNI":shell.research_panel.open_data("res://assets/research/omni-event.json")
		"공개 MHD · 고지자기":shell.research_panel.open_data("res://assets/research/mhd-case.json")
		"공개 MHD · GAMERA 사건":shell.coupled_panel.open_matched_case()
		"직접 MHD · 저장된 동압 실험":shell.coupled_panel.open_pressure_case()
		"직접 MHD · 실측 태양풍":shell.coupled_panel.open_event_case()

func select_quantity(value: String) -> void:
	context.quantity=value if value in context.available_quantities() else "b"
	sync_palette()

func change_palette() -> void:
	if syncing or low==null or high==null:return
	var f: float=context.palette.factor(context.quantity)
	if not context.palette.set_range(context.quantity,low.value*f,high.value*f,scale_options.selected==1):
		shell.set_status("범위는 최대 > 최소 ≥ 0, 로그 최소는 0보다 커야 합니다.",true)
	sync_palette()

func sync_palette() -> void:
	if low==null:return
	syncing=true
	var range: Dictionary=context.palette.ranges[context.quantity]
	var display_low: float=range.low/context.palette.factor(context.quantity)
	var display_high: float=range.high/context.palette.factor(context.quantity)
	# Six useful digits avoid 99.999999... from SI unit conversion in SpinBox.
	var step_size: float=pow(10.0,floor(log(maxf(display_high,1e-30))/log(10.0))-6.0)
	low.step=step_size;high.step=step_size
	low.value=display_low;high.value=display_high
	unit_options.visible=context.quantity=="b"
	unit_options.select(["nT","µT","mT","T"].find(context.palette.magnetic_unit))
	low.suffix=context.palette.unit(context.quantity);high.suffix=low.suffix
	scale_options.select(1 if range.log else 0)
	quantity_options.select(["b","n_m3","speed","p_pa","j"].find(context.quantity))
	syncing=false

func source_changed() -> void:
	if not context.quantity in context.available_quantities():context.quantity="b"
	sync_palette();context.apply_camera();last_style=""

func select_probe(position: PackedFloat64Array) -> void:
	context.probe_m=position
	if context.is_mhd():
		shell.research_player.probe=position;shell.research_player.track=[];shell.research_player.probe_label="공통 관측점";shell.research_player.revision+=1
	shell.set_status("공통 관측점 적용 · 화면 수치와 그래프가 같은 위치를 사용합니다.")

func fit_result() -> void:
	if context.is_mhd():shell.research_view.fit()
	elif not context.is_observation():shell.view.focus_planet()
	context.capture_camera()

func _process(_delta: float) -> void:
	if shell.view==null or shell.research_view==null:return
	if not camera_ready:context.capture_camera();camera_ready=true
	var source: String=context.source_key()
	if source!=last_source:
		last_source=source;source_changed()
	context.capture_camera()
	syncing=true
	line_density.set_value_no_signal(context.density)
	for key in checks:
		var reason: String=context.unavailable(key)
		checks[key].disabled=not reason.is_empty();checks[key].tooltip_text=reason
		checks[key].set_pressed_no_signal(context.layers[key] and reason.is_empty())
	checks.trajectories.text="유체 경로" if context.is_mhd() else "입자 궤적"
	var quantities: Array=context.available_quantities()
	for i in range(quantity_options.item_count):quantity_options.set_item_disabled(i,not ["b","n_m3","speed","p_pa","j"][i] in quantities)
	plane_options.disabled=not context.is_mhd();offset.editable=context.is_mhd()
	var source_index: int=0
	if context.is_observation():source_index=1
	elif context.is_mhd():source_index=(5 if shell.research_player.dataset.metadata.get("case_kind","")=="observed_event" else 4) if shell.research_player.dataset.metadata.has("source_job") else (3 if str(shell.research_player.dataset.metadata.get("event_id",""))=="2023-04-24" else 2)
	source_options.select(source_index)
	syncing=false
	var range: Dictionary=context.palette.ranges[context.quantity]
	var magnetic: Dictionary=context.palette.ranges.b
	var style: String=str(context.layers)+str(context.quantity)+str(context.palette.ranges)+context.palette.magnetic_unit+str(context.density)+str(context.plane)+str(context.offset_r)
	if style!=last_style:
		last_style=style
		shell.view.show_trajectories=context.layers.trajectories
		shell.view.layers["Field lines"]=context.layers.magnetic;shell.view.layers["Field map"]=context.layers.map
		shell.view.field_min_t=magnetic.low;shell.view.field_max_t=magnetic.high;shell.view.field_logarithmic=magnetic.log;shell.view.field_unit=context.palette.magnetic_unit
		shell.view.line_density=context.density;shell.view.wind_paths.base_count=context.density
		shell.view.invalidate()
		var viewer: Control=shell.research_view
		viewer.field=context.quantity;viewer.automatic_range=false;viewer.low=range.low;viewer.high=range.high;viewer.logarithmic=range.log
		viewer.show_magnetic=context.layers.magnetic;viewer.show_velocity=context.layers.streamlines;viewer.show_map=context.layers.map
		viewer.show_paths=context.layers.trajectories and context.unavailable("trajectories").is_empty();viewer.show_observations=context.layers.graph
		viewer.density=context.density;viewer.plane=context.plane;viewer.offset_r=context.offset_r
	plot.visible=context.layers.graph and not context.is_observation()
	refresh_readout()
	if context.is_mhd():
		var body: Variant=shell.research_player.dataset.metadata.get("body_name","")
		if body is String and body in body_renderer.MAPS:
			body_renderer.set_planet(body);shell.research_view.planet_texture=body_renderer.texture
		else:shell.research_view.planet_texture=null

func refresh_readout() -> void:
	model_label.text=context.title()+" · 표시 15fps · "+("UTC" if context.is_research() and shell.research_player.dataset.metadata.time_basis=="UTC" else "실험 경과 시간")
	var sample: Dictionary=context.sample_display()
	var p: PackedFloat64Array=sample.position_m
	var coordinates: String="위치 자료 없음" if p.size()!=3 else "공통 좌표 (태양 반대 x, 북쪽 y, 옆쪽 z) · (%.3f, %.3f, %.3f) Rp" % [p[0]/context.radius_m(),p[1]/context.radius_m(),p[2]/context.radius_m()]
	var value: String="자료 없음" if sample.value_si==null else Num.number(sample.value_si/context.palette.factor(context.quantity),5)+" "+context.palette.unit(context.quantity)
	readout.text=coordinates+" · "+context.time_label()+" · "+value
	if not context.is_research() and shell.view.overlay.pending:
		readout.text+=" · 선 수 변경 적용 중 · 현재 시각의 기존 선 유지" if shell.view.overlay.lines.visible else " · 현재 시각 자기력선 준비 중"
	if context.is_mhd() and context.layers.trajectories and context.unavailable("trajectories").is_empty():readout.text+=" · 경로: U 시간 적분 / 최근 600초, 개별 이온 아님"
	if shell.clock_label!=null:shell.clock_label.text=context.time_label()
