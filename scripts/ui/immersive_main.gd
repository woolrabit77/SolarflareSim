extends "res://scripts/ui/main.gd"
## Native wide observation shell; inherited experiment and data actions remain.
const ContinuousView = preload("res://scripts/view/continuous_view.gd")
var settings_window: Window
var telemetry_window: Window
var locked_buttons: Array[Button] = []
var live_enabled: CheckBox
var live_moment: SpinBox
var live_distance: SpinBox
var live_angle: SpinBox
var live_radius: SpinBox
var live_y: SpinBox
var live_ni: SpinBox
var live_geometry: OptionButton
var live_placement: OptionButton
var pressure_input: SpinBox
var pressure_summary: Label
var map_low: SpinBox
var map_high: SpinBox
var map_units: OptionButton
var live_sync: bool = false
var last_locked: bool = false
var header_readout: Label
var physics_runner: Node
var sweep_runner: Node
var cancel_sweep_button: Button
var bottom_sweep_label: Label
var particles_check: CheckBox
var layer_checks: Dictionary={}
var live_exponent: SpinBox
var moment_slider: HSlider
var moment_readout: Label
var rate_slider: HSlider
var rate_readout: Label
var zoom_slider: HSlider
var zoom_readout: Label
var parameter_help: AcceptDialog
var info_buttons: Dictionary={}
var live_planet: CheckBox
var wind_density: HSlider
var wind_density_label: Label
var wind_context: Label
var rate_input: SpinBox
var rate_unit_factor: float=1.0
var start_options: OptionButton
var observation_tab: VBoxContainer
var latitude_tab: VBoxContainer
var latitude_plot: Control
var category_options: OptionButton
var distance_slider: HSlider
var research_player:=preload("res://scripts/controller/research_player.gd").new()
var research_view: Control
var research_panel: VBoxContainer
var coupled_panel: VBoxContainer
var research_active: bool=false
var settings_layout: VBoxContainer
var settings_scroll: ScrollContainer
var settings_play: Button
var settings_state: Label
var settings_apply: Button
var bottom_panel: Control
var result_context:=preload("res://scripts/model/result_context.gd").new()
var workspace: Control

func build_ui() -> void:
	Engine.max_fps=15
	get_viewport().gui_embed_subwindows=true
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left","right","top","bottom"]: margin.add_theme_constant_override("margin_"+side,10)
	add_child(margin)
	var root := VBoxContainer.new()
	margin.add_child(root)
	var header := row(root)
	label(header,"SOLAR WIND LAB",18,"173d53")
	header_readout=label(header,"태양 → 지구 · 연속 관측",12,"667f92")
	header_readout.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	mode_label=label(header,"PAUSED",12,"70ddcc")
	result_context.shell=self
	workspace=preload("res://scripts/ui/unified_workspace.gd").new()
	workspace.shell=self;workspace.context=result_context
	root.add_child(workspace)
	view=ContinuousView.new()
	view.unified=true
	view.layers["Boundaries"]=false
	view.layers["Particles"]=true
	physics_runner=preload("res://scripts/controller/physics_runner.gd").new()
	add_child(physics_runner)
	sweep_runner=preload("res://scripts/controller/physics_runner.gd").new()
	add_child(sweep_runner)
	view.sim=sim
	view.size_flags_vertical=Control.SIZE_EXPAND_FILL
	workspace.add_view(view)
	research_view=preload("res://scripts/view/research_view.gd").new()
	research_view.player=research_player
	research_view.unified=true
	research_view.result_context=result_context
	research_view.size_flags_vertical=Control.SIZE_EXPAND_FILL
	workspace.add_view(research_view)
	research_view.hide()
	solar_view=view
	follow_arrival=false
	settings_window=make_window("실험 설정",Vector2i(500,570))
	parameter_help=AcceptDialog.new()
	parameter_help.title="설정 설명"
	settings_window.add_child(parameter_help)
	var settings_body := popup_body(settings_window,420)
	build_parameters(settings_body)
	# The compact shell supplies its own pinned controls instead of the legacy heading.
	for child in settings_body.get_children().slice(0,2):
		settings_body.remove_child(child)
		child.queue_free()
	settings_apply=settings_body.get_child(0)
	settings_apply.tooltip_text="편집한 초기 조건을 적용하고 두 비교 분기를 같은 시드로 다시 시작합니다. 재생 중에는 초기 조건 편집이 잠기며, 위성의 실시간 조절은 계속 사용할 수 있습니다."
	var arrival_check:=CheckBox.new()
	arrival_check.text="태양풍 도착 시점부터 시작"
	arrival_check.tooltip_text="관측 영역의 왼쪽 입구에서 태양풍이 처음 보이기 시작하는 시점부터 시작합니다. 도착 전의 빈 구간만 건너뛰며 입자 궤적과 통계를 만들어내지 않습니다."
	arrival_check.toggled.connect(func(value):
		if not ui_sync:
			pending.start_at_arrival=value
			if start_options!=null:start_options.select(1 if value else 0)
	)
	parameter_tabs.get_child(1).add_child(arrival_check)
	parameter_tabs.get_child(1).move_child(arrival_check,0)
	inputs["start_at_arrival"]={"check":arrival_check}
	var planet_check := CheckBox.new()
	planet_check.text="행성 고유 자기장 포함 · 끄면 위성 단독 조건"
	planet_check.set_pressed_no_signal(pending.planet_field_enabled)
	planet_check.toggled.connect(func(value): if not ui_sync: pending.planet_field_enabled=value)
	parameter_tabs.get_child(0).add_child(planet_check)
	inputs["planet_field_enabled"]={"check":planet_check}
	build_pressure_control()
	build_display_controls(settings_body)
	var planet_tab: Node=parameter_tabs.get_child(0)
	var wind_tab: Node=parameter_tabs.get_child(1)
	var satellite_tab: Node=parameter_tabs.get_child(2)
	var compute_tab: Node=parameter_tabs.get_child(3)
	var display_tab: Node=parameter_tabs.get_child(4)
	observation_tab=VBoxContainer.new()
	observation_tab.name="관측"
	parameter_tabs.add_child(observation_tab)
	latitude_tab=VBoxContainer.new()
	latitude_tab.name="측정"
	parameter_tabs.add_child(latitude_tab)
	build_latitude_measurements(latitude_tab)
	parameter_caption(compute_tab,"compute_backend","정밀 계산 가속 방식","")
	var backend:=option(compute_tab,["Auto","Native CPU","CUDA GPU","GDScript"],func(value):if not ui_sync:pending.compute_backend=value)
	inputs["compute_backend"]={"option":backend}
	note(compute_tab,"Float64 정밀 계산을 유지합니다. 자동은 현재 짧은 비교에서 가장 빨랐던 네이티브 CPU를 선택합니다. CUDA는 NVIDIA GPU에서 계산하며, 기존 방식과의 비교 결과를 문서에 제공합니다.")
	telemetry_window=make_window("측정 · 비교 · 자동 실험",Vector2i(500,570))
	var telemetry_body:=popup_body(telemetry_window,420)
	note(telemetry_body,"측정값은 정밀 입자 계산의 저장된 수치 시간 기준입니다. 빠른 유선 보기에서는 통계가 누적되지 않습니다.")
	build_telemetry(telemetry_body)
	var bottom := PanelContainer.new()
	bottom_panel=bottom
	root.add_child(bottom)
	var controls := VBoxContainer.new()
	bottom.add_child(controls)
	var transport := HFlowContainer.new()
	controls.add_child(transport)
	button(transport,"Play / Resume",play)
	button(transport,"Pause",pause_playback)
	button(transport,"Step",single_step)
	particles_check=CheckBox.new()
	particles_check.text="정밀 입자 계산"
	particles_check.tooltip_text="초당 최대 15회 새 계산을 요청합니다. 끄면 입자 상태와 물리 시각을 보존합니다. 궤적의 표시 ON/OFF는 공통 화면에서 별도로 선택합니다."
	particles_check.button_pressed=true
	particles_check.toggled.connect(set_particles_enabled)
	observation_tab.add_child(particles_check)
	button(transport,"설정",func(): toggle_popup(settings_window))
	button(transport,"측정",show_measurements)
	button(transport,"전체 화면 · F11",toggle_fullscreen)
	option(observation_tab,["태양 → 행성 전체","행성 확대","위성 확대"],func(value):
		if research_active:research_view.fit();return
		if value=="태양 → 행성 전체": show_overview()
		elif value=="행성 확대": show_local_view(true)
		else: view.focus_satellite()
	)
	build_time_zoom_controls(observation_tab)
	clock_label=label(transport,"t = 0 초",12)
	cancel_sweep_button=button(transport,"자동 실험 중단",cancel_sweep)
	cancel_sweep_button.hide()
	bottom_sweep_label=label(transport,"",12)
	bottom_sweep_label.hide()
	# Keep initial values available separately from the live satellite controls.
	var initial_children: Array=satellite_tab.get_children()
	var initial_body:=section(satellite_tab,"초기 위성 구성 · 설정 적용 시 사용",false)
	for child in initial_children:child.reparent(initial_body)
	build_live_controls(satellite_tab)
	var data:=VBoxContainer.new()
	data.name="기록"
	parameter_tabs.add_child(data)
	var data_row := HFlowContainer.new()
	data.add_child(data_row)
	record_button=button(data_row,"Record",toggle_recording)
	button(data_row,"Replay 15 FPS",replay)
	button(data_row,"Save recording",save_recording)
	locked_buttons.append(button(data_row,"Load recording",func():open_file("recording")))
	button(data_row,"Save settings",save_settings)
	locked_buttons.append(button(data_row,"Load settings",func():open_file("config")))
	button(data_row,"Export CSV + JSON",export_data)
	locked_buttons.append(button(data_row,"사용 안내",show_help))
	var timeline_row := row(data)
	button(timeline_row,"◀ Frame",func():sim.running=false;sim.seek(maxi(0,sim.replay_index-1));sync_live())
	timeline=HSlider.new()
	timeline.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	timeline.step=1
	timeline.max_value=1
	timeline.value_changed.connect(func(value):
		if not ui_sync and not sim.frames.is_empty(): sim.running=false;sim.seek(int(value));sync_live()
	)
	timeline_row.add_child(timeline)
	button(timeline_row,"Frame ▶",func():sim.running=false;sim.seek(sim.replay_index+1);sync_live())
	button(timeline_row,"Continue from frame",continue_from_frame)
	research_panel=preload("res://scripts/ui/research_controls.gd").new()
	research_panel.shell=self
	research_panel.player=research_player
	research_panel.viewer=research_view
	research_panel.name="관측 자료"
	parameter_tabs.add_child(research_panel)
	coupled_panel=preload("res://scripts/ui/coupled_controls.gd").new()
	coupled_panel.shell=self
	coupled_panel.name="실측 비교와 계산"
	parameter_tabs.add_child(coupled_panel)
	var categories: Array=["관측 · 시간","태양풍 · 폭풍","행성 · 자기장","위성 · 인공 자기장","측정 · 위도 그래프","색상 · 표시","정밀 계산","기록 · 내보내기","관측 자료 · MHD","실측 비교 · 3D 계산"]
	var bodies: Array=[observation_tab,wind_tab,planet_tab,satellite_tab,latitude_tab,display_tab,compute_tab,data,research_panel,coupled_panel]
	for i in range(bodies.size()):parameter_tabs.move_child(bodies[i],i)
	parameter_tabs.tabs_visible=false
	category_options=option(settings_body,categories,func(value):parameter_tabs.current_tab=categories.find(value))
	category_options.reparent(settings_layout)
	settings_layout.move_child(category_options,0)
	var popup_transport:=HFlowContainer.new()
	settings_layout.add_child(popup_transport)
	settings_layout.move_child(popup_transport,1)
	settings_play=button(popup_transport,"▶ 재생",toggle_playback)
	button(popup_transport,"한 단계",single_step)
	button(popup_transport,"접기",settings_window.hide)
	settings_state=note(settings_layout,"")
	settings_layout.move_child(settings_state,2)
	settings_apply.reparent(settings_layout)
	parameter_tabs.tab_changed.connect(func(_tab):refresh_settings_transport())
	parameter_tabs.current_tab=0
	status=note(controls,"공통 결과 화면 · 계산 요청/표시 최대 15회/s · 화면 클릭은 공통 관측점 · 휠 확대/드래그 이동")
	dialog=FileDialog.new()
	dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE
	dialog.access=FileDialog.ACCESS_FILESYSTEM
	dialog.filters=PackedStringArray(["*.json ; JSON"])
	dialog.file_selected.connect(load_file)
	add_child(dialog)
	help_dialog=AcceptDialog.new()
	help_dialog.title="사용 안내"
	add_child(help_dialog)
	help_dialog.dialog_text="기본 화면은 정밀 시험 입자 궤적입니다. 자동 가속은 네이티브 CPU, CUDA 선택은 NVIDIA GPU에서 Float64 적분을 실행합니다.\n\n설정은 오른쪽 팝업에서 관측·태양풍·행성·위성·측정·표시·계산·기록으로 분류합니다. 재생 중 휠 확대와 오른쪽/가운데 드래그 이동을 사용할 수 있습니다.\n도착 시작은 관측 영역 왼쪽 입구에서 태양풍이 처음 보이는 시점입니다. 위성 거리는 실시간 슬라이더로 조절합니다.\n\n측정의 위도 그래프는 실제 표면 충돌 표본의 2D 단면 통계입니다. 전 지구 위도 예측은 아닙니다.\n계산을 끄면 수치 상태와 시각을 유지합니다. 궤적 표시는 공통 체크박스로 별도로 켜고 끕니다. 새 계산 요청은 최대 초당 15회이며 적분 간격은 유지합니다.\n공통 결과 줄에서 자료·물리량·색상 범위·단면을 선택합니다. MHD 유선은 U, 자기력선은 B, 유체 경로는 시간별 U 적분입니다.\n\nSpace 재생/정지 · F11 전체 화면 · Esc 정지/팝업 닫기"
	help_dialog.dialog_text+="\n\n지정장 시험 입자에는 자체일관 압축·꼬리·재연결이 없습니다. 공개/직접 MHD에서는 유체와 장의 반응을 표시합니다. 전 지구 격자로 국소 위성 차폐율을 검증하지는 않습니다."
	sync_live()
	resized.connect(func():
		for popup in [settings_window,telemetry_window]:
			if popup.visible:layout_popup(popup)
	)

func make_window(title_text: String, dimensions: Vector2i) -> Window:
	var window := Window.new()
	window.title=title_text
	window.size=dimensions
	window.min_size=Vector2i(360,300)
	window.transparent=true
	window.transparent_bg=true
	var popup_theme:=theme.duplicate() as Theme
	for pair in [["panel","PanelContainer"],["panel","TabContainer"],["embedded_border","Window"],["embedded_unfocused_border","Window"]]:
		var style:=popup_theme.get_stylebox(pair[0],pair[1]).duplicate() as StyleBoxFlat
		style.bg_color=Color(0.035,0.065,0.10,0.88 if pair[1] in ["PanelContainer","Window"] else 0.0)
		popup_theme.set_stylebox(pair[0],pair[1],style)
	window.theme=popup_theme
	window.transient=true
	window.exclusive=false
	window.visible=false
	window.close_requested.connect(window.hide)
	window.window_input.connect(func(event):popup_input(window,event))
	add_child(window)
	return window

func popup_body(window: Window, width: float) -> VBoxContainer:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left","right","top","bottom"]: margin.add_theme_constant_override("margin_"+side,12)
	window.add_child(margin)
	var layout:=VBoxContainer.new()
	layout.add_theme_constant_override("separation",8)
	margin.add_child(layout)
	var body:=scroll_panel(layout,width)
	var panel: Control=body.get_parent().get_parent()
	panel.custom_minimum_size.x=0
	panel.size_flags_vertical=Control.SIZE_EXPAND_FILL
	if window==settings_window:
		settings_layout=layout
		settings_scroll=body.get_parent() as ScrollContainer
	return body

func popup_bounds(viewport_size: Vector2, transport_top: float) -> Rect2i:
	var width:=clampi(int(viewport_size.x*0.32),420,480)
	var height:=mini(720,int(transport_top)-72)
	return Rect2i(Vector2i(int(viewport_size.x)-width-16,56),Vector2i(width,maxi(300,height)))

func layout_popup(window: Window) -> void:
	var rect:=popup_bounds(size,bottom_panel.get_global_rect().position.y if bottom_panel!=null else size.y-90)
	window.size=rect.size
	window.position=rect.position

func toggle_popup(window: Window) -> void:
	if window.visible:
		window.hide()
	else:
		layout_popup(window)
		window.show()
		refresh_settings_transport()

func toggle_playback() -> void:
	var playing: bool=research_player.running if research_active else sim.running
	if playing:pause_playback()
	else:play()
	refresh_settings_transport()

func refresh_settings_transport() -> void:
	if settings_play==null:return
	var playing: bool=research_player.running if research_active else sim.running
	settings_play.text="Ⅱ 정지" if playing else "▶ 재생"
	settings_play.disabled=sim.busy
	settings_state.text="재생 중 · 위성은 실시간 조절 가능" if playing and not research_active else ("자료 재생 · 화면 밖에서 확대·이동 가능" if research_active else "설정을 연 채 재생 · 화면 밖에서 확대·이동")
	settings_apply.visible=not research_active and parameter_tabs.current_tab in [1,2,3,6]
	settings_apply.disabled=playing or sim.busy

func popup_input(window: Window,event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:return
	var focus:=window.gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:return
	if parameter_help.visible:return
	if event.keycode==KEY_SPACE:
		# Window.window_input precedes GUI dispatch; preserve the widget's ui_accept.
		if focus is BaseButton:return
		toggle_playback()
		window.set_input_as_handled()
	elif event.keycode in [KEY_F11,KEY_ESCAPE]:
		_input(event)
		window.set_input_as_handled()

func simple_spin(low: float, high: float, step_value: float, value: float, suffix: String, callback: Callable) -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value=low
	spin.max_value=high
	spin.step=step_value
	spin.value=value
	spin.suffix=suffix
	spin.custom_minimum_size.x=115
	spin.value_changed.connect(callback)
	return spin

func build_time_zoom_controls(parent: Node) -> void:
	var groups:=VBoxContainer.new()
	groups.add_theme_constant_override("separation",10)
	parent.add_child(groups)
	var controls:=HFlowContainer.new()
	groups.add_child(controls)
	label(controls,"시간 배속",12)
	rate_slider=HSlider.new()
	rate_slider.custom_minimum_size=Vector2(180,28)
	rate_slider.min_value=0
	rate_slider.max_value=log(604800.0)
	rate_slider.step=0.001
	rate_slider.value=log(100.0)
	rate_slider.tooltip_text="실제 1초에 선택한 결과의 물리 시간이 몇 초 흐르는지 정합니다. 정밀 계산에서는 목표 배속이며 계산량에 따라 느려질 수 있습니다."
	rate_slider.value_changed.connect(func(value):set_playback_rate(roundf(exp(value))))
	controls.add_child(rate_slider)
	rate_readout=label(controls,"100×",12)
	rate_input=simple_spin(1,604800,0,100,"배",func(value):if not ui_sync:set_playback_rate(value*rate_unit_factor))
	rate_input.custom_minimum_size.x=125
	controls.add_child(rate_input)
	controls=HFlowContainer.new()
	groups.add_child(controls)
	option(controls,["배","일/s"],set_rate_unit)
	for rate in [1,10,20,100]:
		button(controls,str(rate)+"×",set_playback_rate.bind(float(rate)))
	button(controls,"1일/s",set_playback_rate.bind(86400.0))
	button(controls,"7일/s",set_playback_rate.bind(604800.0))
	controls=HFlowContainer.new()
	groups.add_child(controls)
	button(controls,"태양풍 도착",jump_to_arrival)
	start_options=option(controls,["시작: 태양 방출","시작: 태양풍 도착"],func(value):
		pending.start_at_arrival=value=="시작: 태양풍 도착"
		sync_inputs()
		if not sim.running: apply_settings()
		else: set_status("시작 위치 선택 저장 · 일시정지 후 초기화에 적용")
	)
	label(groups,"화면 확대",12)
	controls=HFlowContainer.new()
	groups.add_child(controls)
	button(controls,"−",func():set_zoom(active_zoom()/1.25))
	zoom_slider=HSlider.new()
	zoom_slider.custom_minimum_size=Vector2(150,28)
	zoom_slider.min_value=log(0.08)
	zoom_slider.max_value=log(20000.0)
	zoom_slider.step=0.01
	zoom_slider.value_changed.connect(func(value):set_zoom(exp(value)))
	controls.add_child(zoom_slider)
	button(controls,"+",func():set_zoom(active_zoom()*1.25))
	zoom_readout=label(controls,"",12)
	label(groups,"궤적 표시 밀도",12)
	controls=HFlowContainer.new()
	groups.add_child(controls)
	wind_density=HSlider.new()
	wind_density.custom_minimum_size=Vector2(110,28)
	wind_density.min_value=8
	wind_density.max_value=128
	wind_density.step=8
	wind_density.value=64
	view.wind_paths.base_count=64
	wind_density.tooltip_text="공통 화면의 경로/선 표시 밀도입니다. 입자 계산 수와 통계는 바꾸지 않습니다."
	wind_density.value_changed.connect(func(value):result_context.density=int(value);view.invalidate())
	controls.add_child(wind_density)
	wind_density_label=label(controls,"32 → 32선",12)
	set_playback_rate(100)

func set_playback_rate(value: float) -> void:
	research_player.rate=clampf(value,1.0,604800.0)
	value=clampf(value,1.0,604800.0)
	view.playback_rate=value
	sim.speed=value
	sim.transit_speed=value
	if rate_slider!=null: rate_slider.set_value_no_signal(log(value))
	if rate_readout!=null: rate_readout.text=(Num.number(value/86400.0,3)+" 일/s" if value>=86400 else Num.number(value,4)+"×")
	if rate_input!=null: assign_spin(rate_input,value/rate_unit_factor)

func set_rate_unit(value: String) -> void:
	var previous: bool=ui_sync
	ui_sync=true
	rate_unit_factor=86400.0 if value=="일/s" else 1.0
	rate_input.min_value=1.0/rate_unit_factor
	rate_input.max_value=604800.0/rate_unit_factor
	rate_input.suffix=value
	assign_spin(rate_input,view.playback_rate/rate_unit_factor)
	ui_sync=previous

func active_zoom() -> float:
	return research_view.zoom if research_active else view.zoom

func set_zoom(value: float) -> void:
	if research_active:
		research_view.zoom=clampf(value,0.2,5000)
		research_view.queue_redraw()
		return
	view.auto_planet_camera=false
	if view.overview:
		view.overview=false
		view.center=Vector2.ZERO
	view.zoom=clampf(value,0.08,20000)
	view.invalidate()

func jump_to_arrival() -> void:
	if research_active:
		research_player.seek(research_player.dataset.times[0])
		return
	if sim.replay_index>=0:return
	if view.layers["Particles"]:
		if sim.in_transit():
			physics_runner.invalidate()
			sim.advance_transit(sim.next_source_event())
			view.invalidate()
			set_status("관측 입구에서 태양풍이 처음 보이는 시점 · 빈 전파 구간만 생략")
		else:set_status("이미 태양풍이 들어온 상태입니다. 시작 위치를 선택하고 초기화하면 다시 시작합니다.")
		return
	view.preview_time_s=Solar.first_arrival(sim.config,sim.on.fields.domain().xmin)
	view.invalidate()
	set_status("시각화 시간을 태양풍 도착 이후로 이동 · 입자 상태와 통계는 유지")

func build_latitude_measurements(parent: Node) -> void:
	label(parent,"위도별 태양풍 도달",16)
	note(parent,"지표와 실제로 충돌한 입자의 가중 입자량·운동 에너지를 누적합니다. 10° 간격이며 +위도는 화면의 +y 방향입니다.")
	option(parent,["입자 유량","에너지 유량","도달 표본 수"],func(value):
		latitude_plot.metric={"입자 유량":"particle_flux_m2_s","에너지 유량":"energy_flux_w_m2","도달 표본 수":"samples"}[value]
		latitude_plot.queue_redraw()
	)
	latitude_plot=preload("res://scripts/view/latitude_plot.gd").new()
	latitude_plot.sim=sim
	parent.add_child(latitude_plot)
	note(parent,"2D 자오면의 두 표면 호(깊이 1 m)에 대한 값입니다. 전 지구 위도 고리 평균이나 실제 대기 영향이 아닙니다. 0개 표본은 보호 성능을 뜻하지 않습니다. 조건 변경 시 새 측정 창을 시작합니다.")
	button(parent,"위도별 CSV · JSON 내보내기",func():
		var result: Dictionary=IO.export_latitude(sim)
		set_status(result.get("error",result.get("csv","")),result.has("error"))
	)
	button(parent,"시간 그래프 · 통과 측정 · 자동 실험",func():toggle_popup(telemetry_window))

func show_measurements() -> void:
	if research_active:
		parameter_tabs.current_tab=8
		category_options.select(8)
		if not settings_window.visible:toggle_popup(settings_window)
		return
	parameter_tabs.current_tab=4
	category_options.select(4)
	if not settings_window.visible:toggle_popup(settings_window)

func parameter_caption(parent: Node, key: String, title: String, unit: String) -> void:
	var caption:=row(parent)
	label(caption,title,12)
	var descriptions: Dictionary={
		"storm_start_s":"시뮬레이션 시작을 0초로 한 CME 방출 시작 시각입니다. 태양 출발 모드에서는 태양 표면, 국소 모드에서는 계산 입구 기준입니다. 행성 도착 시각에는 이동 시간이 추가됩니다.",
		"storm_duration_s":"강한 태양풍(CME)을 방출하는 시간입니다. 일반 태양풍은 계속 공급됩니다. CME 구간 길이는 폭풍 속도 × 지속 시간이며, 각 위치에서 이 구간이 지나간 뒤 일반 태양풍으로 돌아옵니다.",
		"storm_speed_m_s":"CME 구간과 그 앞 경계의 이동 속도(km/s)입니다. 태양→행성 도착 시간에도 쓰입니다. 이 모델은 구간 속도를 일정하게 둡니다.",
		"storm_density_factor":"일반 태양풍 밀도에 곱하는 비율입니다. 5×이면 폭풍 구간의 밀도가 5배가 됩니다. 동압도 속도의 제곱과 밀도에 따라 달라집니다.",
		"storm_b_factor":"폭풍 구간의 행성간 자기장(IMF) 세기에 곱하는 비율입니다. 지구 자기장 자체를 곱하지 않습니다.",
		"storm_temperature_factor":"일반 태양풍 온도에 곱하는 폭풍 구간의 온도 비율입니다.",
		"storm_imf_angle_deg":"폭풍 구간 IMF의 화면 평면 안 방향입니다. 0°는 +x, 90°는 +y입니다.",
		"speed_m_s":"일반 태양풍의 평균 이동 속도(km/s)입니다. 400 km/s로 1 AU를 이동하는 데 약 4.3일이 걸립니다. 시간 배속은 물리 속도를 바꾸지 않습니다.",
		"density_1au_m3":"태양에서 1 AU 떨어진 곳의 이온 수 밀도(cm⁻³)입니다. 행성 위치에서는 거리의 제곱에 반비례해 조정됩니다.",
		"temperature_1au_k":"태양풍 이온 온도(K)입니다. 정밀 입자 계산의 열운동 분포에 쓰입니다.",
		"imf_1au_t":"태양풍에 실려 오는 행성간 자기장(IMF)의 1 AU 세기(nT)입니다. 행성 고유 자기장과 위성 자기장은 별도입니다.",
		"sat_moment_am2":"위성의 자기 쌍극자 모멘트(A·m²)입니다. 로그 슬라이더 한 지수 차이는 10배입니다. 정밀 계산은 이 모멘트의 장을 사용합니다. 유선의 위성 압력 경계는 쌍극자일 때만 추정합니다.",
		"dt_s":"정밀 입자 계산 한 단계의 물리 시간입니다. 배속과 다릅니다. 줄이면 계산량이 늘며, 자이로 운동을 해상하는 내부 세분화는 유지됩니다.",
		"tracers":"정밀 계산에서 종별로 사용하는 대표 입자 수입니다. 표시할 궤적 수와 별도로 계산량을 결정합니다.",
		"distance_au":"태양→행성 실제 거리(AU)입니다. 화면에서는 이 구간을 압축해 표시하지만 전파 시간에는 실제 거리를 사용합니다."
	}
	var explanation: String=descriptions.get(key,Lang.text(title)+" 설정입니다. 표시 단위: "+unit+". 설정 적용 시 실험을 다시 시작합니다.")
	var info:=Button.new()
	info.text="ⓘ"
	info.tooltip_text=explanation
	info.custom_minimum_size=Vector2(26,24)
	info.pressed.connect(func():parameter_help.dialog_text=explanation;parameter_help.popup_centered(Vector2i(520,210)))
	caption.add_child(info)
	info_buttons[key]=info

func build_live_controls(parent: Node) -> void:
	var live := HFlowContainer.new()
	parent.add_child(live)
	live_enabled=CheckBox.new()
	live_enabled.text="위성 자체장"
	live_enabled.toggled.connect(func(value): live_change({"satellite_enabled":value}))
	live.add_child(live_enabled)
	live_planet=CheckBox.new()
	live_planet.text="지구·행성장"
	live_planet.tooltip_text="끄면 지구 고유 자기장을 제외하고 위성 자체장만으로 흐름이 휘는지 비교합니다. 측정 창은 새로 시작합니다."
	live_planet.toggled.connect(func(value):live_change({"planet_field_enabled":value}))
	live.add_child(live_planet)
	label(live,"자기 모멘트",12)
	live_moment=simple_spin(0,9.99,0.01,1,"× 10",change_live_moment)
	live_moment.custom_minimum_size.x=110
	live.add_child(live_moment)
	live_exponent=simple_spin(6,30,1,16,"제곱 A·m²",change_live_moment)
	live_exponent.custom_minimum_size.x=140
	live.add_child(live_exponent)
	moment_slider=HSlider.new()
	moment_slider.custom_minimum_size=Vector2(160,28)
	moment_slider.min_value=6
	moment_slider.max_value=30
	moment_slider.step=0.05
	moment_slider.value=16
	moment_slider.tooltip_text="자기 쌍극자 모멘트 로그 눈금 · 1칸(지수 1)마다 10배. 0은 계수 입력으로 설정합니다."
	moment_slider.value_changed.connect(func(value): if not live_sync: live_change({"sat_moment_am2":pow(10.0,value)}))
	live.add_child(moment_slider)
	moment_readout=label(live,"",12)
	label(live,"거리",12)
	live_distance=simple_spin(0,100000,0.1,6,"Rp",func(value):live_change({"sat_distance_m":value*sim.config.radius_m}))
	live.add_child(live_distance)
	distance_slider=HSlider.new()
	distance_slider.custom_minimum_size=Vector2(210,28)
	distance_slider.min_value=0.01
	distance_slider.max_value=17.9
	distance_slider.step=0.01
	distance_slider.value=sim.config.sat_distance_m/sim.config.radius_m
	distance_slider.tooltip_text="태양 방향 위성 거리 · 행성 반지름 Rp 단위. 현재 계산 영역 안에서 실시간 적용합니다."
	distance_slider.value_changed.connect(func(value):if not live_sync:live_change({"sat_distance_m":value*sim.config.radius_m}))
	live.add_child(distance_slider)
	label(live,"방향",12)
	live_angle=simple_spin(-180,180,1,90,"°",func(value):live_change({"sat_angle_deg":value}))
	live.add_child(live_angle)
	option(live,["Combined","Planet","Satellite"],func(value):view.field_layer=value;view.invalidate())
	var more := section(parent,"위성 실시간 상세 · 형상 / 위치 / 크기",false)
	var more_row := HFlowContainer.new()
	more.add_child(more_row)
	live_geometry=option(more_row,["Dipole","Toroidal","Multipole","Custom"],func(value):live_change({"geometry":value}))
	live_placement=option(more_row,["Fixed axis","L1 region","GEO orbit"],func(value):live_change({"placement":value}))
	live_radius=simple_spin(0,1e6,0.001,100,"km 반지름",func(value):live_change({"sat_radius_m":value*1000.0}))
	more_row.add_child(live_radius)
	live_y=simple_spin(-100000,100000,0.1,0,"Rp · y",func(value):live_change({"sat_y_m":value*sim.config.radius_m}))
	more_row.add_child(live_y)
	live_ni=simple_spin(-1e7,1e7,0.1,1,"10⁸ A·turns",func(value):live_change({"sat_ampere_turns":value*1e8}))
	more_row.add_child(live_ni)
	wind_context=note(more,"")
	note(more,"실시간 변경은 다음 입자 단계부터 적용됩니다. 측정은 변경 시각부터 새로 누적하고 기록에 조건 변경을 보존합니다. 계산 영역 밖으로의 이동은 재설정이 필요합니다.")

func change_live_moment(_value: float) -> void:
	if live_sync or live_exponent==null: return
	live_change({"sat_moment_am2":live_moment.value*pow(10.0,live_exponent.value)})

func live_change(patch: Dictionary) -> void:
	if research_active:
		set_status("외부 해석 결과에는 위성 변경을 적용할 수 없습니다. 시험 입자 실험으로 전환하세요.",true)
		return
	if live_sync or ui_sync: return
	var error: String=sim.apply_live_satellite(patch)
	if not error.is_empty(): set_status(error,true)
	else:
		pending.merge(patch,true)
		sync_inputs()
		view.invalidate()
		set_status("위성 변경 적용 · 시간/입자 유지 · 새 측정 창 시작")
	sync_live()

func sync_live() -> void:
	if live_enabled==null: return
	live_sync=true
	live_enabled.set_pressed_no_signal(sim.config.satellite_enabled)
	live_planet.set_pressed_no_signal(sim.config.planet_field_enabled)
	distance_slider.max_value=maxf(0.02,-sim.on.fields.domain().xmin/sim.config.radius_m-sim.config.sat_radius_m/sim.config.radius_m-0.000001)
	distance_slider.set_value_no_signal(sim.config.sat_distance_m/sim.config.radius_m)
	var moment: float=sim.config.sat_moment_am2
	var exponent: float=clampf(floorf(log(maxf(moment,1e6))/log(10.0)+1e-10),6,30)
	assign_spin(live_moment,moment/pow(10.0,exponent))
	assign_spin(live_exponent,exponent)
	moment_slider.set_value_no_signal(log(maxf(moment,1e6))/log(10.0))
	moment_readout.text=Num.number(moment,3)+" A·m²"
	for pair in [[live_distance,sim.config.sat_distance_m/sim.config.radius_m],[live_angle,sim.config.sat_angle_deg],[live_radius,sim.config.sat_radius_m/1000.0],[live_y,sim.config.sat_y_m/sim.config.radius_m],[live_ni,sim.config.sat_ampere_turns/1e8]]:
		assign_spin(pair[0],pair[1])
	for pair in [[live_geometry,sim.config.geometry],[live_placement,sim.config.placement]]:
		for i in range(pair[0].item_count):
			if pair[0].get_item_metadata(i)==pair[1]: pair[0].select(i)
	live_sync=false

func build_pressure_control() -> void:
	# Ordinary wind and CME share the same staged category.
	var parent: Node=parameter_tabs.get_child(1)
	label(parent,"태양풍 강도 · 동압 (1 AU)",12)
	pressure_input=simple_spin(0.000001,1e8,0.0,1.33809754,"nPa",change_pressure)
	parent.add_child(pressure_input)
	pressure_summary=note(parent,"")
	note(parent,"동압을 입력하면 속도는 유지하고 이온 밀도를 조정합니다. 속도 km/s · 밀도 cm⁻³ · IMF nT와 연동됩니다. G/Kp는 지자기 반응 지수여서 직접 태양풍 강도로 쓰지 않습니다.")
	for key in ["speed_m_s","density_1au_m3","ion_mass_kg","distance_au"]:
		inputs[key].spin.value_changed.connect(func(_value): sync_pressure())
	sync_pressure()

func change_pressure(value: float) -> void:
	# nPa entry preserves speed and updates ion density.
	if ui_sync: return
	var density: float=value*1e-9/(pending.ion_mass_kg*pending.speed_m_s*pending.speed_m_s)
	inputs.density_1au_m3.spin.value=density/1e6
	sync_pressure()

func sync_pressure() -> void:
	if pressure_input==null: return
	var p: float=pending.density_1au_m3*pending.ion_mass_kg*pending.speed_m_s*pending.speed_m_s*1e9
	assign_spin(pressure_input,p)
	pressure_summary.text="현재 행성 위치: "+Num.number(p/(pending.distance_au*pending.distance_au),4)+" nPa  ·  P = n m U²"

func sync_inputs() -> void:
	super.sync_inputs()
	if start_options!=null: start_options.select(1 if pending.start_at_arrival else 0)
	sync_pressure()

func build_display_controls(parent: Node) -> void:
	parent=section(parent,"공통 결과 표시",true)
	label(parent,"공통 결과 표시",16)
	note(parent,"결과 선택·궤적·유선·자기력선·색지도·그래프·색 범위는 메인 화면 위에서 함께 조절합니다. 지원하지 않는 레이어는 이유와 함께 비활성화됩니다.")
	option(parent,["합성장","행성장","위성장"],func(value):view.field_layer={"합성장":"Combined","행성장":"Planet","위성장":"Satellite"}[value];view.invalidate())
	note(parent,"위 선택은 시험 입자의 지정장 표시 성분입니다. 궤적은 합성장의 계산 결과이며 성분만 바꿔 궤적을 다시 계산하지 않습니다.")
	var guides:=CheckBox.new()
	guides.text="압력균형 경계·꼬리 참고 윤곽 (계산된 자기장 아님)"
	guides.button_pressed=false
	guides.toggled.connect(func(value):view.pressure_shape=value;view.layers["Boundaries"]=value;view.invalidate())
	parent.add_child(guides)
	for key in ["Indicators","Impacts","OFF overlay","Coordinate grid","Coordinate readout","Solar flare (illustrative)","Infrared","Visible","Ultraviolet","X-rays","Gamma rays"]:
		var check:=CheckBox.new();check.text=Lang.text(key);check.button_pressed=view.layers[key]
		check.toggled.connect(func(value):view.layers[key]=value;view.invalidate())
		parent.add_child(check)
	note(parent,"전자기파·플레어는 교육용입니다. 자기장에 의한 광자 감쇠나 실제 방사선량 계산이 아닙니다.")

func sync_scale() -> void:
	if map_low==null: return
	assign_spin(map_low,view.field_min_t/view.unit_factor())
	assign_spin(map_high,view.field_max_t/view.unit_factor())

func change_scale(value: float, minimum: bool) -> void:
	if ui_sync: return
	var tesla: float=value*view.unit_factor()
	if not is_finite(tesla) or tesla<=0 or (minimum and tesla>=view.field_max_t) or (not minimum and tesla<=view.field_min_t):
		set_status("색상 최소값은 0보다 크고 최대값보다 작아야 합니다.",true)
		sync_scale()
		return
	if minimum: view.field_min_t=tesla
	else: view.field_max_t=tesla
	view.invalidate()

func apply_settings() -> void:
	if research_active:
		set_status("관측 자료 · MHD에서 시험 입자 실험으로 전환한 뒤 적용하세요.",true)
		return
	if sim.running or sweep.active:
		set_status("일시정지 후 설정을 적용하세요.",true)
		return
	var error := collect_pending()
	if not error.is_empty(): set_status(error,true);return
	sim.reset(pending)
	physics_runner.invalidate()
	view.preview_time_s=Solar.first_arrival(sim.config,sim.on.fields.domain().xmin) if sim.config.start_at_arrival else 0.0
	view.trails.clear()
	view.overlay.clear()
	view.reset_view()
	sync_live()
	update_telemetry()
	set_status("설정 적용 · 태양에서 다시 시작")

func play() -> void:
	if research_active:
		research_player.play()
		return
	super.play()
	sync_lock()

func pause_playback() -> void:
	research_player.running=false
	sim.running=false
	sync_lock()

func set_research_active(active: bool) -> void:
	if active and research_player.dataset==null:return
	if not active:research_player.revision+=1
	sim.running=false
	research_player.running=false
	physics_runner.invalidate()
	sweep_runner.invalidate()
	if sweep.active:cancel_sweep()
	research_active=active
	view.visible=not active
	view.process_mode=Node.PROCESS_MODE_DISABLED if active else Node.PROCESS_MODE_INHERIT
	research_view.visible=active
	research_view.process_mode=Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
	particles_check.disabled=active
	start_options.disabled=active
	for control in [live_enabled,live_planet,live_geometry,live_placement]:control.disabled=active
	for control in [live_moment,live_exponent,live_distance,live_angle,live_radius,live_y,live_ni,moment_slider,distance_slider]:control.editable=not active
	if active:
		parameter_tabs.current_tab=8
		category_options.select(8)
	else:
		view.invalidate()
		set_status("시험 입자 실험 복귀 · 기존 수치 상태와 시각 유지")
	sync_lock()

func replay() -> void:
	super.replay()
	sync_lock()

func continue_from_frame() -> void:
	sim.resume_from_replay()
	view.preview_time_s=sim.on.time_s
	pending=sim.config.duplicate(true)
	sync_inputs()
	sync_live()
	view.invalidate()

func toggle_recording() -> void:
	if research_active:return
	if not view.layers["Particles"] and not sim.recording:
		set_status("입자 상태 기록은 정밀 입자 계산을 켠 뒤 시작하세요. 유선 보기는 측정 기록을 만들지 않습니다.",true)
		return
	super.toggle_recording()

func sync_lock() -> void:
	var locked: bool=sim.running or sim.busy or research_active
	for b in locked_buttons: b.disabled=locked
	view.mouse_filter=Control.MOUSE_FILTER_STOP
	for key in inputs:
		var item: Dictionary=inputs[key]
		if item.has("spin"):item.spin.editable=not locked
		if item.has("slider"):item.slider.editable=not locked
		if item.has("option"):item.option.disabled=locked
		if item.has("check") and key!="start_at_arrival":item.check.disabled=locked
	if locked:
		help_dialog.hide()
		dialog.hide()
	last_locked=locked
	if category_options!=null:
		for i in range(category_options.item_count):category_options.set_item_disabled(i,research_active and not i in [0,8,9])

func show_overview() -> void:
	if research_active:research_view.fit();return
	view.visible=true
	view.overview=true
	view.fit_overview()
	view.invalidate()
	follow_arrival=false

func show_local_view(closeup: bool = false) -> void:
	if research_active:research_view.fit();return
	view.visible=true
	if closeup: view.focus_planet()
	else: view.reset_view()
	follow_arrival=false

func toggle_fullscreen() -> void:
	get_window().mode=Window.MODE_WINDOWED if get_window().mode==Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
	view.invalidate()

func _process(delta: float) -> void:
	if settings_window.visible:refresh_settings_transport()
	if research_active:
		research_player.tick(delta)
		research_panel.refresh()
		zoom_slider.set_value_no_signal(log(research_view.zoom))
		zoom_readout.text=Num.number(research_view.zoom,3)+" px/Rp"
		mode_label.text="자료 재생" if research_player.running else "자료 정지"
		header_readout.text="실제 관측 입력" if research_player.dataset.kind=="observations" else ("직접 계산 · 3D MHD 동압 실험" if research_player.dataset.metadata.has("source_job") else "외부 3D MHD · 사전계산 결과")
		clock_label.text=Time.get_datetime_string_from_unix_time(int(research_player.time))+" UTC" if research_player.dataset.kind=="observations" or research_player.dataset.metadata.time_basis=="UTC" else ("정상상태 · 관측기 %.1f s" % research_player.time if research_player.dataset.metadata.time_basis=="steady_state" else "MHD t = %.2f s" % research_player.time)
		return
	if sweep.active and not view.layers["Particles"]: cancel_sweep()
	if sweep.active: sweep.tick_background(sweep_runner,delta);sim.busy=sweep.active
	var particle_enabled: bool=view.layers["Particles"] or sim.replay_index>=0
	var magnetic_options: Dictionary={"enabled":view.layers["Field lines"],"layer":view.field_layer,"count":view.line_density,"revision":sim.field_revision,"cached_key":view.overlay.completed_key}
	physics_runner.tick(sim,delta,particle_enabled,magnetic_options)
	var coherent: bool=particle_enabled and physics_runner.eligible(sim)
	if view.overlay.coherent_updates!=coherent:
		view.overlay.coherent_updates=coherent;view.invalidate()
	if not physics_runner.published_geometry.is_empty():
		view.overlay.accept_integrated_result(view,physics_runner.published_geometry)
		physics_runner.published_geometry={}
		view.invalidate()
	view.advance_preview(delta)
	zoom_slider.set_value_no_signal(log(view.zoom))
	zoom_readout.text=Num.number(view.zoom,3)+" px/Rp"
	wind_density_label.text="%d / %d 실제 궤적 · 계산 요청 ≤15회/s" % [view.visible_trajectory_count,view.trails.size()]
	cancel_sweep_button.visible=sweep.active
	bottom_sweep_label.visible=sweep.active
	if sweep.active: bottom_sweep_label.text="조건 %d / %d" % [sweep.index+1,sweep.distances.size()*sweep.moments.size()]
	if last_locked!=(sim.running or sim.busy): sync_lock()
	ui_elapsed+=delta
	if ui_elapsed>=0.2:
		ui_elapsed=0
		update_telemetry()
		if latitude_plot.is_visible_in_tree():latitude_plot.queue_redraw()
		var w: Dictionary=sim.on.fields.wind(view.display_time())
		header_readout.text="%s km/s  ·  %s cm⁻³  ·  %s nPa  ·  %.0f FPS" % [Num.number(w.speed*1e-3,4),Num.number(w.density*1e-6,3),Num.number(w.dynamic_pressure*1e9,3),Engine.get_frames_per_second()]
		if view.layers["Particles"]:header_readout.text+=" · "+sim.on.accelerator.backend_label
		var unavailable: bool=sim.replay_index>=0 or sim.busy
		live_enabled.disabled=unavailable
		live_planet.disabled=unavailable
		var estimates: Dictionary=sim.on.fields.estimates(view.display_time())
		var sat_pos: PackedFloat64Array=sim.on.fields.satellite_position(view.display_time())
		wind_context.text="시험 입자는 지정 외부장에서 계산한 궤적·충돌·탈출을 표시합니다. 자체일관 유체 흐름은 MHD 결과를 선택하세요. 인공 위성 차폐의 관측 정확도는 미검증입니다."
		for spin in [live_moment,live_exponent,live_distance,live_angle,live_radius,live_y,live_ni]: spin.editable=not unavailable
		live_distance.editable=not unavailable and sim.config.placement=="Fixed axis"
		distance_slider.editable=live_distance.editable
		live_y.editable=not unavailable and sim.config.placement=="Fixed axis"
		live_moment.editable=not unavailable and sim.config.geometry in ["Dipole","Multipole"]
		live_exponent.editable=live_moment.editable
		moment_slider.editable=live_moment.editable
		live_ni.editable=not unavailable and sim.config.geometry=="Toroidal"
		live_geometry.disabled=unavailable
		live_placement.disabled=unavailable
		if sim.replay_index>=0: sync_live()
		clock_label.text="결과 t = "+view.elapsed_text(view.display_time())
		if not view.layers["Particles"] and sim.replay_index<0:mode_label.text="계산 보류 · 결과 유지"

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_F11:
			toggle_fullscreen()
			get_viewport().set_input_as_handled()
			return
		if event.keycode==KEY_ESCAPE:
			research_player.running=false
			sim.running=false
			cancel_sweep()
			settings_window.hide()
			telemetry_window.hide()
			sync_lock()
			get_viewport().set_input_as_handled()
			return
		if event.keycode in [KEY_F,KEY_R] and sim.running: return
		if get_viewport().gui_get_focus_owner() is LineEdit or get_viewport().gui_get_focus_owner() is TextEdit:return
		if parameter_help.visible:return
		if event.keycode==KEY_SPACE:
			toggle_playback()
			get_viewport().set_input_as_handled()
			return
		if research_active:
			if event.keycode==KEY_SPACE:
				if research_player.running:research_player.running=false
				else:research_player.play()
				get_viewport().set_input_as_handled()
			return
	super._input(event)

func cancel_sweep() -> void:
	sweep.active=false
	if sweep.sim!=null: sweep.sim.running=false
	sim.busy=false
	sync_lock()

func set_particles_enabled(enabled: bool) -> void:
	if research_active:return
	if view.layers["Particles"]==enabled: return
	view.layers["Particles"]=enabled
	if not enabled: view.preview_time_s=sim.on.time_s
	physics_runner.invalidate()
	sweep_runner.invalidate()
	sim.accumulator=0.0
	if not enabled and sweep.active: cancel_sweep()
	if particles_check!=null: particles_check.set_pressed_no_signal(enabled)
	if layer_checks.has("Particles"): layer_checks["Particles"].set_pressed_no_signal(enabled)
	view.invalidate()
	set_status("입자 계산 켜짐 · 새 요청 최대 15회/s · 같은 수치 상태에서 재개" if enabled else "입자 계산 보류 · 같은 결과·물리 시각 유지 · 궤적 표시와 별도")

func start_sweep() -> void:
	if not view.layers["Particles"]:
		set_status("입자 계산을 켠 뒤 자동 실험을 시작하세요.",true)
		return
	super.start_sweep()

func single_step() -> void:
	if research_active:
		research_player.running=false
		if not research_player.track.is_empty() and research_player.dataset.metadata.time_basis=="steady_state":
			var index: int=mini(research_player.track_times.bsearch(research_player.time,false),research_player.track_times.size()-1)
			research_player.seek(research_player.track_times[index])
			return
		var next: int=mini(research_player.dataset.index_at(research_player.time)+1,research_player.dataset.times.size()-1)
		research_player.seek(research_player.dataset.times[next])
		return
	sim.running=false
	sync_lock()
	if not view.layers["Particles"] and sim.replay_index<0:
		set_status("입자 계산이 꺼져 있어 수치 시각을 유지합니다. 계산을 켠 뒤 한 단계를 진행하세요.")
		return
	super.single_step()

func load_file(path: String) -> void:
	if sim.running: return
	super.load_file(path)
	view.preview_time_s=Solar.first_arrival(sim.config,sim.on.fields.domain().xmin) if load_kind=="config" and sim.config.start_at_arrival else sim.on.time_s
	sync_live()
	view.overlay.clear()
	view.trails.clear()
	view.reset_view()

func capture_ui() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var path := ProjectSettings.globalize_path("res://docs/validation/continuous-view.png")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-path="): path=argument.trim_prefix("--capture-path=")
	if "--capture-particle-lines" in OS.get_cmdline_user_args():
		var success: bool=await preload("res://scripts/diagnostics/particle_line_capture.gd").new().run(self,path.get_base_dir())
		get_tree().quit(0 if success else 1)
		return
	if "--capture-mhd-lines" in OS.get_cmdline_user_args():
		var success: bool=await preload("res://scripts/diagnostics/mhd_line_capture.gd").new().run(self,path.get_base_dir())
		get_tree().quit(0 if success else 1)
		return
	if "--capture-event" in OS.get_cmdline_user_args():
		var success: bool=await preload("res://scripts/diagnostics/event_render_capture.gd").new().run(self,path.get_base_dir())
		get_tree().quit(0 if success else 1)
		return
	if "--capture-unified" in OS.get_cmdline_user_args():
		var success: bool=await preload("res://scripts/diagnostics/unified_render_capture.gd").new().run(self,path.get_base_dir())
		get_tree().quit(0 if success else 1)
		return
	get_viewport().get_texture().get_image().save_png(path)
	if "--capture-observations" in OS.get_cmdline_user_args():
		var okay: bool=await capture_observations(path.get_base_dir())
		get_tree().quit(0 if okay else 1)
		return
	if "--capture-precision" in OS.get_cmdline_user_args():
		var success: bool=await capture_precision(path)
		get_tree().quit(0 if success else 1)
		return
	if "--capture-flow" in OS.get_cmdline_user_args():
		# Retired 2026-10-21 with the GPU wind-line pressure guide (wind_paths.gd).
		# Its checks (guide radius, line-mesh reuse, separate visual clock) no longer exist.
		printerr("--capture-flow is retired: the wind-line pressure guide was removed. Use --capture-particle-lines or --capture-unified.")
		get_tree().quit(2)
		return
	if "--capture-continuous" in OS.get_cmdline_user_args():
		# Rendering QA fixture keeps physical units/fields; lower sample count and
		# dt=0.2 make the bounded capture fast. It is not an exported research run.
		var c: Dictionary=Config.defaults()
		c.tracers=48
		c.dt_s=0.2
		sim.reset(c)
		pending=c.duplicate(true)
		sync_inputs()
		sync_live()
		if absf(live_distance.value-c.sat_distance_m/c.radius_m)>1e-8 or absf(live_radius.value-c.sat_radius_m/1000.0)>1e-8:
			push_error("Native live controls disagree with physical distance or radius")
			get_tree().quit(1)
			return
		sim.advance_transit(sim.next_source_event())
		for i in range(1800):
			if not sim.step():
				push_error(sim.last_error)
				get_tree().quit(1)
				return
			if i%4==0:
				view.update_trails()
				await get_tree().process_frame
		view.reset_view()
		view.invalidate()
		await settle_field_geometry()
		var paced_start := Time.get_ticks_usec()
		play()
		for i in range(120): await get_tree().process_frame
		var paced_fps: float=120000000.0/float(Time.get_ticks_usec()-paced_start)
		sim.running=false
		sync_lock()
		for i in range(65): await get_tree().process_frame
		update_telemetry()
		get_viewport().get_texture().get_image().save_png(path.get_base_dir().path_join("continuous-arrival.png"))
		toggle_popup(settings_window)
		await get_tree().process_frame
		await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(path.get_base_dir().path_join("settings-popup.png"))
		settings_window.hide()
		get_window().size=Vector2i(1920,1080)
		await get_tree().process_frame
		await get_tree().process_frame
		view.reset_view()
		view.invalidate()
		await settle_field_geometry()
		get_viewport().get_texture().get_image().save_png(path.get_base_dir().path_join("continuous-wide.png"))
		IO.write_json(path.get_base_dir().path_join("continuous-render-results.json"),{"fixture":{"tracers":48,"dt_s":0.2,"initial_local_elapsed_s":360.0},"generation_ms":view.overlay.generation_ms,"generation_count":view.overlay.generation_count,"renderer":RenderingServer.get_current_rendering_method(),"display_adapter":RenderingServer.get_video_adapter_name(),"paced_observation_fps":paced_fps,"physics_job_ms":physics_runner.last_job_ms,"main_thread_publish_ms":physics_runner.publish_ms,"published_batches":physics_runner.published_batches,"last_frame_ms":view.frame_ms,"captures":["continuous-arrival.png","settings-popup.png","continuous-wide.png"],"scope":"bounded 48-tracer native capture with 120 paced frames; no general/default-config performance or convergence claim"})
	get_tree().quit()

func settle_field_geometry() -> void:
	for i in range(180):
		await get_tree().process_frame
		if view.overlay.task<0 and not view.overlay.completed_key.is_empty():
			await get_tree().process_frame
			return

func capture_precision(path: String) -> bool:
	var c: Dictionary=Config.defaults()
	c.tracers=96
	c.dt_s=0.05
	sim.reset(c)
	pending=c.duplicate(true)
	sync_inputs()
	sync_live()
	view.trails.clear()
	view.reset_view()
	for i in range(7200):
		if not sim.step():push_error(sim.last_error);return false
		if i%4==0:view.update_trails()
		if i%16==0:await get_tree().process_frame
	await settle_field_geometry()
	var paced_start: int=Time.get_ticks_usec()
	play()
	for i in range(120):await get_tree().process_frame
	if not sim.last_error.is_empty():push_error(sim.last_error);return false
	var paced_fps: float=120000000.0/float(Time.get_ticks_usec()-paced_start)
	sim.running=false
	sync_lock()
	for i in range(10):await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(path)
	var saved: Dictionary=sim.snapshot()
	var saved_trails: Dictionary=view.trails.duplicate(true)
	var gpu_config: Dictionary=sim.config.duplicate(true)
	gpu_config.compute_backend="CUDA GPU"
	var probe:=preload("res://scripts/physics/particle_engine.gd").new(gpu_config,true)
	probe.restore(sim.on.snapshot())
	if not probe.step() or not probe.accelerator.backend_label.contains("CUDA GPU"):
		push_error("Exported CUDA kernel failed: "+probe.last_error)
		return false
	parameter_tabs.current_tab=0
	category_options.select(0)
	toggle_popup(settings_window)
	for i in range(3):await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(path.get_base_dir().path_join("precision-settings.png"))
	parameter_tabs.current_tab=3
	category_options.select(3)
	for i in range(3):await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(path.get_base_dir().path_join("precision-satellite-controls.png"))
	settings_window.hide()
	physics_runner.invalidate()
	var measurement: Dictionary=Config.defaults()
	measurement.source_mode="Local boundary"
	measurement.planet_field_enabled=false
	measurement.sat_moment_am2=1e18
	measurement.tracers=512
	measurement.dt_s=0.05
	measurement.max_substeps=8192
	sim.reset(measurement)
	pending=measurement.duplicate(true)
	sync_inputs()
	sync_live()
	view.trails.clear()
	for i in range(4000):
		if not sim.step():push_error(sim.last_error);return false
		if i%40==0:view.update_trails();await get_tree().process_frame
	show_measurements()
	latitude_plot.queue_redraw()
	set_status("렌더 검증 시나리오: 행성장 제외 · 512표본 · 실제 단면 충돌 통계")
	for i in range(5):await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(path.get_base_dir().path_join("precision-latitude.png"))
	var surface_samples: Dictionary={"off":sim.off.impacts,"on":sim.on.impacts}
	settings_window.hide()
	physics_runner.invalidate()
	sim.restore(saved)
	pending=sim.config.duplicate(true)
	sync_inputs()
	sync_live()
	view.trails=saved_trails
	get_window().size=Vector2i(1920,1080)
	for i in range(4):await get_tree().process_frame
	view.reset_view()
	await settle_field_geometry()
	get_viewport().get_texture().get_image().save_png(path.get_base_dir().path_join("precision-wide.png"))
	IO.write_json(path.get_base_dir().path_join("precision-render-results.json"),{"passed":true,"main_fixture":{"tracers":96,"dt_s":0.05,"local_elapsed_s":360},"main_backend":sim.on.accelerator.backend_label,"exported_gpu_probe_backend":probe.accelerator.backend_label,"paced_120_frames_fps":paced_fps,"physics_job_ms":physics_runner.last_job_ms,"publish_ms":physics_runner.publish_ms,"measurement_fixture":{"source_mode":"Local boundary","planet_field_enabled":false,"tracers":512,"dt_s":0.05,"elapsed_s":200,"surface_samples":surface_samples},"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"scope":"one native precise-view capture plus actual exported CUDA step and actual 2D impact chart; no observational/MHD/convergence claim"})
	if not await capture_research(path.get_base_dir()):return false
	return true

func capture_observations(folder: String) -> bool:
	research_panel.open_data("res://assets/research/omni-event.json")
	if not research_active:return false
	settings_window.hide()
	research_player.seek(research_player.dataset.times[0]+6.0*3600.0)
	for i in range(5):await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(folder.path_join("research-observations.png"))
	return true

func capture_research(folder: String) -> bool:
	if not await capture_observations(folder):return false
	research_panel.open_data("res://assets/research/mhd-case.json")
	for i in range(1200):
		await get_tree().process_frame
		if research_view.texture!=null and research_view.geometry_task<0:break
	if research_view.texture==null:push_error("MHD geometry did not publish");return false
	get_viewport().get_texture().get_image().save_png(folder.path_join("research-mhd.png"))
	parameter_tabs.current_tab=8
	category_options.select(8)
	toggle_popup(settings_window)
	for i in range(5):await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(folder.path_join("research-settings.png"))
	var original_zoom: float=active_zoom()
	set_zoom(active_zoom()*1.25)
	set_zoom(active_zoom()*1.25)
	if not is_equal_approx(active_zoom(),original_zoom*1.5625):push_error("Research repeated zoom mismatch");return false
	IO.write_json(folder.path_join("research-render-results.json"),{"passed":true,"mhd_geometry_ms":research_view.sampling_ms,"velocity_lines":research_view.velocity_lines.size(),"magnetic_lines":research_view.magnetic_lines.size(),"source_sha256":research_player.dataset.metadata.source_sha256,"scope":"actual packaged OMNI event and author-deposited steady 3D MHD display; no event-matched observational validation"})
	return true
