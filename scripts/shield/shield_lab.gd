extends Control
const Config = preload("res://scripts/model/config.gd")
const LabConfig = preload("res://scripts/shield/lab_config.gd")
const Scaling = preload("res://scripts/shield/scaling.gd")
const Runner = preload("res://scripts/shield/lab_runner.gd")
const Recorder = preload("res://scripts/shield/recorder.gd")
const ShieldView = preload("res://scripts/shield/shield_view.gd")
const Chart = preload("res://scripts/shield/chart.gd")
const IO = preload("res://scripts/controller/data_io.gd")
const Lang = preload("res://scripts/shield/lang.gd")
const Format = preload("res://scripts/shield/format.gd")
const Omni = preload("res://scripts/shield/omni_storm.gd")
const GraphExport = preload("res://scripts/shield/graph_export.gd")
const LEVELS := ["Quiet", "Moderate", "Severe", "Extreme", "Storm2015"]
const PLANET_CHOICES := ["Earth", "Mars", "Venus", "Custom"]
const COLORS := [Color("65d2df"), Color("8fabef"), Color("e9b978"), Color("f58f9b"), Color("b3a0ef")]
var config: Dictionary
var theory: Dictionary = {}
var runner: Node
var view: Control
var inputs: Dictionary = {}
var preset: OptionButton
var wind_option: OptionButton
var geometry_option: OptionButton
var planet_option: OptionButton
var measurement_option: OptionButton
var shield_switch: CheckButton
var play_button: Button
var time_label: Label
var status_label: Label
var backend_label: Label
var pressure_label: Label
var planet_warning: Label
var regime_title: Label
var regime_values: Label
var regime_detail: Label
var live_detail: Label
var probe_label: Label
var box_label: Label
var theory_detail: Label
var theory_chart: Control
var coefficient: SpinBox
var exponent: SpinBox
var moment_slider: HSlider
var settings_path: LineEdit
var tabs: TabContainer
var left_scroll: ScrollContainer
var right_panel: VBoxContainer
var record_duration: SpinBox
var record_interval: SpinBox
var record_warmup: SpinBox
var record_fast: CheckBox
var record_start_button: Button
var record_stop_button: Button
var record_progress: ProgressBar
var record_label: Label
var channel_list: ItemList
var chart_box: VBoxContainer
var charts: Dictionary = {}
var loaded: Array = [] # loaded recordings for the comparison: Recorder.load_json result + {color}
var compare_toggle: Button
var compare_content: VBoxContainer
var compare_list: VBoxContainer
var compare_status: Label
var file_dialog: FileDialog
var _debounce: Timer
var _sync: bool = false
var _status_clock: float = 0.0
var _graph_rows: int = -1
var _graph_events: int = -1
var _graph_dirty: bool = true

func _ready() -> void:
	config = Config.wind_preset(Config.defaults(), "Quiet")
	config.planet_field_enabled = true
	config.sat_distance_m = 12.0 * config.radius_m
	runner = Runner.new(); add_child(runner)
	_theme()
	_build()
	_debounce = Timer.new(); _debounce.one_shot = true; _debounce.wait_time = 0.3
	add_child(_debounce); _debounce.timeout.connect(reset_simulation)
	runner.published.connect(_published)
	runner.failed.connect(_message)
	runner.recording_changed.connect(_recording_changed)
	_sync_inputs()
	reset_simulation()
	view.focus_all.call_deferred()
	_message("단일 계산 · 위성 스위치로 켜고 끕니다. 재생하면 입자가 유입됩니다. 색지도와 자기력선은 정상상태 자기장(위성 스위치에 따름)이며, 주입 영역 전체를 보여 줍니다.")
	resized.connect(_responsive)
	_responsive.call_deferred()

func _theme() -> void:
	var t := Theme.new()
	t.default_font = Lang.font(); t.default_font_size = 13
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("111f31"); panel.border_color = Color("293d55")
	panel.set_border_width_all(1); panel.set_corner_radius_all(6); panel.set_content_margin_all(10)
	t.set_stylebox("panel", "PanelContainer", panel)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var button := panel.duplicate()
		button.bg_color = Color("1b3048") if state == "normal" else Color("29455f")
		if state == "disabled": button.bg_color = Color("142237")
		button.set_content_margin_all(6)
		t.set_stylebox(state, "Button", button)
	t.set_color("font_color", "Label", Color("cbd9ea"))
	t.set_color("font_color", "Button", Color("d8e6f5"))
	t.set_color("font_color", "CheckBox", Color("becfe2"))
	t.set_constant("separation", "VBoxContainer", 7)
	t.set_constant("separation", "HBoxContainer", 7)
	theme = t

func _label(parent: Node, text: String, font_size: int = 13, wrap: bool = true) -> Label:
	var label := Label.new(); label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	if wrap: label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _button(parent: Node, text: String, action: Callable) -> Button:
	var button := Button.new(); button.text = text; parent.add_child(button)
	button.pressed.connect(action)
	return button

func _graph_controls(parent: Node, chart: Control, name: String) -> void:
	var row := HBoxContainer.new(); parent.add_child(row)
	_button(row, "PNG 저장", func(): _export_graph(chart, name, true))
	_button(row, "그래프 데이터 CSV 저장", func(): _export_graph(chart, name, false))

func _export_graph(chart: Control, name: String, png: bool) -> void:
	var path := IO.directory().path_join(name + "-" + IO.stamp() + (".png" if png else ".csv"))
	var error := GraphExport.save_png(chart, path) if png else GraphExport.save_csv(chart, path)
	_message(error if not error.is_empty() else "그래프 저장: " + path)

func _section(parent: Node, title: String) -> VBoxContainer:
	var box := VBoxContainer.new(); parent.add_child(box)
	var toggle := Button.new(); toggle.text = "▾  " + title
	toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT; toggle.toggle_mode = true; toggle.button_pressed = true
	box.add_child(toggle)
	var content := VBoxContainer.new(); box.add_child(content)
	toggle.toggled.connect(func(open: bool): content.visible = open; toggle.text = ("▾  " if open else "▸  ") + title)
	return content

func _scroll(parent: Node, title: String = "") -> VBoxContainer:
	var scroll := ScrollContainer.new(); scroll.name = title if not title.is_empty() else "Scroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var box := VBoxContainer.new(); box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 9); scroll.add_child(box)
	return box

func _number(parent: Node, title: String, key: String, minimum: float, maximum: float, step: float, value: float, factor: float = 1.0, logarithmic: bool = false, live: bool = false) -> SpinBox:
	_label(parent, title, 12)
	var row := HBoxContainer.new(); parent.add_child(row)
	var slider := HSlider.new(); slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.min_value = log(minimum) / log(10.0) if logarithmic else minimum
	slider.max_value = log(maximum) / log(10.0) if logarithmic else maximum
	slider.step = 0.001 if logarithmic else step
	row.add_child(slider)
	var spin := SpinBox.new(); spin.min_value = minimum; spin.max_value = maximum; spin.step = step; spin.value = value
	spin.custom_minimum_size.x = 111; spin.update_on_text_changed = false; row.add_child(spin)
	slider.value = log(value) / log(10.0) if logarithmic else value
	spin.set_meta("factor", factor); spin.set_meta("slider", slider); spin.set_meta("logarithmic", logarithmic)
	inputs[key] = spin
	slider.value_changed.connect(func(v: float): spin.value = pow(10.0, v) if logarithmic else v)
	spin.value_changed.connect(func(v: float):
		slider.set_value_no_signal(log(maxf(v, 1e-30)) / log(10.0) if logarithmic else v)
		if not _sync: set_parameter(key, v * factor, live))
	return spin

func _build() -> void:
	var background := ColorRect.new(); background.color = Color("091321")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); background.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(background)
	var margin := MarginContainer.new(); margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + side, 10)
	add_child(margin)
	var root := VBoxContainer.new(); margin.add_child(root)
	var heading := HBoxContainer.new(); root.add_child(heading)
	var title := _label(heading, "자기 방패 위성 실험실", 21, false); title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(heading, "시험 입자 · 압력 균형 · 데이터 기록", 12, false).modulate = Color("829cb8")
	var toolbar := HBoxContainer.new(); root.add_child(toolbar)
	preset = OptionButton.new()
	for text in ["근접 · 12 Rp", "정지궤도 · 6.6 Rp (정오 고정)", "L1 · 약 235 Rp", "사용자"]: preset.add_item(text)
	preset.select(0)
	toolbar.add_child(preset); preset.item_selected.connect(select_preset)
	play_button = _button(toolbar, "▶ 재생", toggle_play)
	_button(toolbar, "한 단계", func(): runner.step_once())
	_button(toolbar, "⟲ 초기화", reset_simulation)
	shield_switch = CheckButton.new(); shield_switch.text = "위성 ON"; shield_switch.button_pressed = config.shield_on
	shield_switch.tooltip_text = "계산을 멈추거나 초기화하지 않고 위성 자기장을 켜고 끕니다. 기록 중이면 켜짐/꺼짐 시점이 그래프에 표시됩니다."
	toolbar.add_child(shield_switch); shield_switch.toggled.connect(_shield_toggled)
	_label(toolbar, "배속", 12, false)
	var speed_slider := HSlider.new(); speed_slider.min_value = 0; speed_slider.max_value = log(2000.0) / log(10.0); speed_slider.step = 0.001; speed_slider.custom_minimum_size.x = 65
	toolbar.add_child(speed_slider)
	var speed := SpinBox.new(); speed.min_value = 1; speed.max_value = 2000; speed.value = runner.speed; speed.suffix = "×"; speed.custom_minimum_size.x = 90; toolbar.add_child(speed)
	speed_slider.value = log(speed.value) / log(10.0)
	speed_slider.value_changed.connect(func(v: float): speed.value = pow(10.0, v))
	speed.value_changed.connect(func(v: float): runner.speed = v; speed_slider.set_value_no_signal(log(v) / log(10.0)))
	time_label = _label(toolbar, "t = 0 s", 12, false); time_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(toolbar, "설정 저장", save_settings)
	_button(toolbar, "불러오기", load_settings)
	_button(toolbar, "기록 내보내기", export_results)
	var body := HBoxContainer.new(); body.size_flags_vertical = Control.SIZE_EXPAND_FILL; root.add_child(body)
	left_scroll = ScrollContainer.new(); left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; body.add_child(left_scroll)
	var left := VBoxContainer.new(); left.size_flags_horizontal = Control.SIZE_EXPAND_FILL; left_scroll.add_child(left)
	_build_inputs(left)
	var middle := VBoxContainer.new(); middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL; middle.custom_minimum_size.x = 290; body.add_child(middle)
	var navigation := HBoxContainer.new(); middle.add_child(navigation)
	_button(navigation, "전체 R", func(): view.focus_all())
	_button(navigation, "행성 F", func(): view.focus_planet())
	_button(navigation, "위성 S", func(): view.focus_satellite())
	_button(navigation, "↶ Q", func(): view.rotate_camera(-0.1))
	_button(navigation, "↷ E", func(): view.rotate_camera(0.1))
	view = ShieldView.new(); view.size_flags_vertical = Control.SIZE_EXPAND_FILL; middle.add_child(view)
	view.observation_changed.connect(func(_point: Vector2): _update_probe())
	_label(middle, "휠 확대 · 우/가운데 드래그 이동 · Shift+휠 회전 · 클릭 관측점", 11)
	right_panel = VBoxContainer.new(); body.add_child(right_panel)
	_build_results(right_panel)
	var status := HBoxContainer.new(); root.add_child(status)
	status_label = _label(status, "준비 중", 11, false); status_label.clip_text = true; status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	backend_label = _label(status, "", 11, false)

func _build_inputs(parent: VBoxContainer) -> void:
	var planet_settings := _section(parent, "행성")
	planet_option = OptionButton.new(); planet_settings.add_child(planet_option)
	for label in ["지구 · 1 AU", "화성 · 1.52 AU", "금성 · 0.72 AU", "사용자 정의"]: planet_option.add_item(label)
	planet_option.item_selected.connect(select_planet)
	_label(planet_settings, "지구는 고유 자기장을 켜고 화성·금성은 끕니다.\n위성 거리의 Rp 숫자는 유지되며 실제 거리는 새 반지름에 맞춰 바뀝니다.", 11)
	_number(planet_settings, "사용자 반지름 · km", "radius_m", 1, 1000000, 1, config.radius_m / 1000, 1000, true)
	_number(planet_settings, "사용자 질량 · 10²⁴ kg", "mass_kg", 1e-9, 1e6, 0.000001, config.mass_kg / 1e24, 1e24, true)
	_number(planet_settings, "사용자 태양 거리 · AU", "distance_au", 0.1, 100, 0.001, config.distance_au)
	var wind := _section(parent, "태양풍")
	wind_option = OptionButton.new()
	for level in LEVELS: wind_option.add_item(_level_label(level))
	wind_option.add_item("사용자 설정"); wind.add_child(wind_option)
	var peak := Omni.peak(Omni.valid_rows())
	if not peak.is_empty():
		var extreme: float = Scaling.upstream(Config.wind_preset(Config.defaults(), "Extreme")).dynamic_pressure_pa
		wind_option.get_popup().set_item_tooltip(3, "극심함 동압은 2015-03-17 동압 최대의 약 %.1f배입니다." % (extreme / Omni.dynamic_pressure(peak)))
	wind_option.item_selected.connect(func(index: int):
		if _sync or index >= LEVELS.size(): return
		if LEVELS[index] == "Storm2015":
			var event := Omni.apply_row(config, Omni.peak(Omni.valid_rows()))
			if event.has("error"): _message(event.error); _sync_inputs(); return
			config = event.config; config["omni_utc_s"] = event.utc_s
		else: config = Config.wind_preset(config, LEVELS[index]); config.erase("omni_utc_s")
		_sync_inputs(); _update_theory(); _debounce.start())
	_number(wind, "속도 · km/s", "speed_m_s", 10, 5000, 1, config.speed_m_s / 1000, 1000)
	_number(wind, "밀도 · cm⁻³", "density_1au_m3", 0.01, 1000, 0.01, config.density_1au_m3 / 1e6, 1e6)
	_number(wind, "이온 온도 · K", "temperature_1au_k", 100, 1e7, 100, config.temperature_1au_k, 1, true)
	_number(wind, "전자 온도 · K", "electron_temperature_1au_k", 100, 1e7, 100, config.electron_temperature_1au_k, 1, true)
	_number(wind, "IMF · nT", "imf_1au_t", 0, 1000, 0.1, config.imf_1au_t / 1e-9, 1e-9)
	_number(wind, "IMF 방향 · °", "imf_angle_deg", -180, 180, 1, config.imf_angle_deg)
	_number(wind, "IMF 단면 밖 방향 · °", "imf_elevation_deg", -90, 90, 1, config.imf_elevation_deg)
	pressure_label = _label(wind, "", 12)
	var satellite := _section(parent, "방패 위성")
	geometry_option = OptionButton.new()
	for geometry in ["Dipole", "Toroidal", "Multipole"]: geometry_option.add_item(Lang.text(geometry))
	satellite.add_child(geometry_option)
	geometry_option.item_selected.connect(func(index: int):
		if not _sync: set_parameter("geometry", ["Dipole", "Toroidal", "Multipole"][index], true))
	_number(satellite, "태양 방향 거리 · Rp", "sat_distance_m", 2, 300, 0.01, 12, config.radius_m, true, true)
	_label(satellite, "자기 모멘트 · A·m² (토로이드: 등가 m=NI·πa²)", 12)
	moment_slider = HSlider.new(); moment_slider.min_value = 12; moment_slider.max_value = 25; moment_slider.step = 0.01; satellite.add_child(moment_slider)
	var moment_row := HBoxContainer.new(); satellite.add_child(moment_row)
	coefficient = SpinBox.new(); coefficient.min_value = 1; coefficient.max_value = 9.99; coefficient.step = 0.01; coefficient.size_flags_horizontal = Control.SIZE_EXPAND_FILL; moment_row.add_child(coefficient)
	_label(moment_row, "× 10 ^", 12, false)
	exponent = SpinBox.new(); exponent.min_value = 12; exponent.max_value = 25; exponent.step = 1; moment_row.add_child(exponent)
	coefficient.value_changed.connect(_moment_input); exponent.value_changed.connect(_moment_input)
	moment_slider.value_changed.connect(func(v: float):
		if not _sync: set_parameter("sat_moment_am2", pow(10.0, v), true); _sync_moment())
	_number(satellite, "축 방향 · °", "sat_angle_deg", -180, 180, 1, config.sat_angle_deg, 1, false, true)
	_number(satellite, "위성 반지름 · km", "sat_radius_m", 1, 5000, 1, config.sat_radius_m / 1000, 1000, true, true)
	var gate := _section(parent, "보호 대상 · 측정")
	measurement_option = OptionButton.new(); measurement_option.add_item("위성 단독 측정면 · x=−1.1 Rp"); measurement_option.add_item("행성 원반 · x=−1.05 Rp, 반폭 1 Rp")
	gate.add_child(measurement_option)
	measurement_option.item_selected.connect(func(index: int):
		if not _sync: set_parameter("measurement_kind", ["gate", "planet_disk"][index]))
	_number(gate, "측정면 반폭 · Rp", "measurement_halfheight_r", 0.1, 30, 0.1, 2)
	var planet := CheckBox.new(); planet.text = "행성 고유 자기장 포함"; gate.add_child(planet); inputs.planet_field_enabled = planet
	planet.toggled.connect(func(value: bool):
		if not _sync: set_parameter("planet_field_enabled", value))
	planet_warning = _label(gate, "", 11); planet_warning.modulate = Color("edb874")
	_number(gate, "난수 seed", "seed", 0, 2147483647, 1, config.seed)
	var box := _section(parent, "주입 영역 · 0 = 자동")
	box_label = _label(box, "", 11)
	_number(box, "반높이 · Rp (측정면 반폭보다 작아지지 않음)", "box_halfheight_override_r", 0, 1000, 0.5, 0)
	_number(box, "상류 길이 · Rp (태양 쪽)", "box_upstream_override_r", 0, 1000, 0.5, 0)
	_number(box, "하류 길이 · Rp", "box_downstream_override_r", 0, 1000, 0.5, 0)
	_number(box, "추적 입자 수", "box_tracers_override", 0, 2000, 1, 0)
	_button(box, "자동으로 되돌리기", reset_box_overrides)
	var display := _section(parent, "표시 레이어")
	for pair in [["map", "자기장 세기 · 정상상태 log|B|"], ["lines", "자기력선"], ["particles", "입자"], ["tails", "궤적 꼬리 · 최근 24점"], ["impacts", "표면 충돌점"], ["gate", "측정면"], ["box", "주입 영역 경계"], ["grid", "좌표 격자"], ["axis", "태양–행성 축"]]:
		var check := CheckBox.new(); check.text = pair[1]; check.button_pressed = true; display.add_child(check)
		check.toggled.connect(func(value: bool): view.set_layer(pair[0], value))
	var files := _section(parent, "설정 파일 경로")
	settings_path = LineEdit.new(); settings_path.text = IO.directory().path_join("shield-settings.json"); files.add_child(settings_path)
	_label(files, "상단의 저장·불러오기는 이 경로를 사용합니다.", 11)

func _build_results(parent: VBoxContainer) -> void:
	tabs = TabContainer.new(); tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL; parent.add_child(tabs)
	_build_recording(_scroll(tabs, "기록"))
	var live := _scroll(tabs, "실시간")
	live_detail = _label(live, "기준 통과를 기다립니다.", 12)
	probe_label = _label(live, "화면을 클릭하여 관측점을 선택하세요.", 12)
	var theory_box := _scroll(tabs, "이론")
	var card := PanelContainer.new(); theory_box.add_child(card)
	var applicability := VBoxContainer.new(); card.add_child(applicability)
	_label(applicability, "물리 적용 범위", 13)
	regime_title = _label(applicability, "", 17)
	regime_values = _label(applicability, "", 11)
	regime_detail = _label(applicability, "", 11)
	_label(theory_box, "Chapman–Ferraro 근사 · 압축 계수 2", 12)
	theory_chart = Chart.new(); theory_chart.log_x = true; theory_chart.log_y = true; theory_chart.x_title = "태양 방향 거리 · Rp"; theory_chart.y_title = "필요 모멘트 · A·m²"; theory_box.add_child(theory_chart)
	_graph_controls(theory_box, theory_chart, "theory")
	theory_detail = _label(theory_box, "", 12)

func _record_number(parent: Node, title: String, minimum: float, maximum: float, step: float, value: float, suffix: String = " s") -> SpinBox:
	var row := HBoxContainer.new(); parent.add_child(row)
	var name := _label(row, title, 12); name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var spin := SpinBox.new(); spin.min_value = minimum; spin.max_value = maximum; spin.step = step; spin.value = value; spin.suffix = suffix; spin.custom_minimum_size.x = 120; row.add_child(spin)
	return spin

func _build_recording(parent: VBoxContainer) -> void:
	_label(parent, "데이터 기록 · 계산 시간(시뮬레이션 초) 기준", 13)
	record_duration = _record_number(parent, "기록 시간", 0.5, 1000000, 0.5, 600)
	record_interval = _record_number(parent, "표본 간격 (dt의 배수)", 0.5, 100000, 0.5, 5.0)
	record_warmup = _record_number(parent, "준비 구간 · 태양풍이 도달할 때까지", 0, 1000000, 0.5, 400)
	record_fast = CheckBox.new(); record_fast.text = "고속 모드 · 화면 없이 최대한 빠르게 계산"; parent.add_child(record_fast)
	record_fast.tooltip_text = "작업 스레드에서 네이티브 다단계 계산으로 실행합니다. 끝나기 전까지 화면의 입자는 갱신되지 않고 그래프만 진행됩니다."
	var buttons := HBoxContainer.new(); parent.add_child(buttons)
	record_start_button = _button(buttons, "● 기록 시작", start_recording)
	record_stop_button = _button(buttons, "■ 중지", stop_recording)
	record_stop_button.disabled = true
	record_progress = ProgressBar.new(); record_progress.custom_minimum_size.y = 16; parent.add_child(record_progress)
	record_label = _label(parent, "기록 대기 중 · 위성 스위치를 기록 중에 바꾸면 그래프에 표시됩니다.", 12)
	_label(parent, "채널 선택 (여러 개 선택: Ctrl/Shift)", 12)
	channel_list = ItemList.new(); channel_list.select_mode = ItemList.SELECT_MULTI; channel_list.custom_minimum_size.y = 96
	channel_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL; parent.add_child(channel_list)
	for item in Recorder.CHANNELS:
		channel_list.add_item("%s [%s]" % [item.label, item.unit])
		if item.key in Recorder.DEFAULT_CHANNELS: channel_list.select(channel_list.item_count - 1, false)
	channel_list.multi_selected.connect(func(_index: int, _selected: bool): _graph_dirty = true)
	_build_compare(parent)
	_label(parent, "시간 그래프 · 초록/빨강 세로선은 현재 기록의 위성 켜짐/꺼짐 시점 (불러온 기록은 자기 색의 점선)", 11)
	chart_box = VBoxContainer.new(); chart_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL; parent.add_child(chart_box)
	_button(parent, "내보내기 · CSV + JSON + PNG", export_results)

# ---------- comparison with exported recordings ----------

func _build_compare(parent: VBoxContainer) -> void:
	var box := VBoxContainer.new(); parent.add_child(box)
	compare_toggle = Button.new(); compare_toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT; compare_toggle.toggle_mode = true; compare_toggle.button_pressed = false
	box.add_child(compare_toggle)
	compare_content = VBoxContainer.new(); compare_content.visible = false; box.add_child(compare_content)
	compare_toggle.toggled.connect(func(open: bool): compare_content.visible = open; _compare_title())
	var row := HBoxContainer.new(); compare_content.add_child(row)
	_button(row, "기록 불러오기", func(): file_dialog.popup_centered_ratio(0.7))
	_button(row, "모두 지우기", clear_loaded)
	_button(row, "비교 PNG 저장", export_compare_png)
	_label(compare_content, "내보낸 record-*.json을 겹쳐 봅니다. 현재 기록이 없어도 비교할 수 있습니다. 이름 칸을 고치면 범례가 바뀝니다.", 11)
	compare_status = _label(compare_content, "", 11); compare_status.modulate = Color("edb874")
	compare_list = VBoxContainer.new(); compare_content.add_child(compare_list)
	file_dialog = FileDialog.new(); file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES; file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.title = "기록 JSON 선택"; file_dialog.filters = PackedStringArray(["*.json ; 기록 JSON"]); file_dialog.current_dir = IO.directory()
	file_dialog.files_selected.connect(load_recordings)
	add_child(file_dialog)
	_compare_title()

func _compare_title() -> void:
	var open: bool = compare_content.visible
	compare_toggle.text = "%s  기록 비교 · 불러온 기록 %d개" % ["▾" if open else "▸", loaded.size()]

## Loads exported recording JSON files; bad files are skipped with a Korean message. Returns the messages.
func load_recordings(paths: PackedStringArray) -> PackedStringArray:
	var messages := PackedStringArray()
	for path in paths:
		var known := false
		for item in loaded: known = known or item.path == path
		if known: messages.append("%s: 이미 불러온 기록입니다." % path.get_file()); continue
		if loaded.size() >= Recorder.MAX_LOADED: messages.append("%s: 한 번에 비교할 수 있는 기록은 최대 %d개입니다." % [path.get_file(), Recorder.MAX_LOADED]); continue
		var rec := Recorder.load_json(path)
		if rec.has("error"): messages.append(rec.error); continue
		var used: Array = []
		for item in loaded: used.append(item.color)
		rec["color"] = Recorder.CURRENT_COLOR
		for color in Recorder.COMPARE_COLORS:
			if not color in used: rec["color"] = color; break
		loaded.append(rec)
	compare_status.text = "
".join(messages)
	if not messages.is_empty(): _message(messages[0])
	_compare_changed()
	return messages

func remove_loaded(index: int) -> void:
	if index < 0 or index >= loaded.size(): return
	loaded.remove_at(index)
	_compare_changed()

func clear_loaded() -> void:
	loaded.clear()
	compare_status.text = ""
	_compare_changed()

func _compare_changed() -> void:
	_graph_dirty = true
	_compare_title()
	for child in compare_list.get_children(): compare_list.remove_child(child); child.queue_free()
	for i in range(loaded.size()):
		var item: Dictionary = loaded[i]
		var card := VBoxContainer.new(); compare_list.add_child(card)
		var row := HBoxContainer.new(); card.add_child(row)
		var swatch := ColorRect.new(); swatch.color = item.color; swatch.custom_minimum_size = Vector2(14, 14); swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER; row.add_child(swatch)
		var name_edit := LineEdit.new(); name_edit.text = item.name; name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL; name_edit.tooltip_text = item.path; row.add_child(name_edit)
		name_edit.text_changed.connect(func(text: String): item.name = text if not text.strip_edges().is_empty() else item.path.get_file().get_basename(); _graph_dirty = true)
		_button(row, "✕", func(): remove_loaded(loaded.find(item))).tooltip_text = "이 기록 제거"
		var info := _label(card, Recorder.describe(item, config), 11); info.modulate = Color("9db3cc")

func export_compare_png() -> void:
	var keys := selected_channels()
	var path := IO.directory().path_join("compare-" + IO.stamp() + ".png")
	var error: String = runner.recorder.save_png(path, keys if not keys.is_empty() else Recorder.DEFAULT_CHANNELS, loaded)
	_message(error if not error.is_empty() else "비교 그래프 저장: " + path)

func _responsive() -> void:
	if left_scroll == null: return
	left_scroll.custom_minimum_size.x = 270 if size.x < 1250 else 300
	right_panel.custom_minimum_size.x = 325 if size.x < 1250 else 375

func _moment_input(_value: float) -> void:
	if _sync: return
	set_parameter("sat_moment_am2", minf(coefficient.value * pow(10.0, exponent.value), 1e25), true)
	_sync_moment()

func _sync_moment() -> void:
	var was_sync := _sync; _sync = true
	var m: float = maxf(config.sat_moment_am2, 1e12)
	var power: float = floorf(log(m) / log(10.0))
	exponent.set_value_no_signal(power); coefficient.set_value_no_signal(m / pow(10.0, power))
	moment_slider.set_value_no_signal(log(m) / log(10.0))
	_sync = was_sync

func _sync_inputs() -> void:
	_sync = true
	inputs.sat_distance_m.set_meta("factor", config.radius_m)
	for key in inputs:
		var control: Control = inputs[key]
		if control is CheckBox: control.set_pressed_no_signal(config[key]); continue
		if key in ["radius_m", "mass_kg", "distance_au"]:
			control.editable = config.planet == "Custom"
			control.get_meta("slider").editable = config.planet == "Custom"
		if key == "measurement_halfheight_r":
			control.editable = config.measurement_kind != "planet_disk"
			control.get_meta("slider").editable = config.measurement_kind != "planet_disk"
		var value: float = config[key] / control.get_meta("factor", 1.0)
		control.set_value_no_signal(value)
		var slider: HSlider = control.get_meta("slider")
		slider.set_value_no_signal(log(maxf(value, 1e-30)) / log(10.0) if control.get_meta("logarithmic") else value)
	geometry_option.select(maxi(["Dipole", "Toroidal", "Multipole"].find(config.geometry), 0))
	planet_option.select(maxi(PLANET_CHOICES.find(config.planet), 0))
	measurement_option.select(maxi(["gate", "planet_disk"].find(config.measurement_kind), 0))
	var wind_index := LEVELS.size()
	for i in range(LEVELS.size() - 1):
		var w: Array = Config.WIND[LEVELS[i]]
		if config.density_1au_m3 == w[0] and config.speed_m_s == w[1] and config.temperature_1au_k == w[2] and config.imf_1au_t == w[3]: wind_index = i
	var event := Omni.apply_row(config, Omni.peak(Omni.valid_rows()))
	if not event.has("error"):
		var observed: Dictionary = event.config
		if config.density_1au_m3 == observed.density_1au_m3 and config.speed_m_s == observed.speed_m_s and config.temperature_1au_k == observed.temperature_1au_k and config.imf_1au_t == observed.imf_1au_t and config.imf_angle_deg == observed.imf_angle_deg and config.imf_elevation_deg == observed.imf_elevation_deg: wind_index = LEVELS.size() - 1
	wind_option.select(wind_index)
	_sync_moment()
	_sync = false

func set_parameter(key: String, value: Variant, live: bool = false) -> void:
	if runner.recording_busy():
		_message("기록 중에는 설정을 바꿀 수 없습니다. 기록을 멈춘 뒤 바꾸세요."); _sync_inputs(); return
	var candidate := config.duplicate(true)
	candidate[key] = value
	if key == "radius_m": candidate.sat_distance_m = config.sat_distance_m / config.radius_m * float(value)
	if key in ["speed_m_s", "density_1au_m3", "temperature_1au_k", "imf_1au_t", "imf_angle_deg", "imf_elevation_deg"]: candidate.erase("omni_utc_s")
	if key == "measurement_kind" and value == "planet_disk": candidate.measurement_x_r = -1.05; candidate.measurement_halfheight_r = 1.0
	if key in ["seed", "box_tracers_override"]: candidate[key] = int(value)
	if key in ["sat_moment_am2", "sat_radius_m", "geometry"]:
		candidate.sat_ampere_turns = candidate.sat_moment_am2 / (PI * candidate.sat_radius_m * candidate.sat_radius_m)
	var prepared := _prepared(candidate)
	var error := Config.validate(prepared)
	if not error.is_empty(): _message(error); _sync_inputs(); return
	if live and runner.sim != null and _debounce.is_stopped():
		var patch := {key: candidate[key]}
		if key in ["sat_moment_am2", "sat_radius_m", "geometry"]: patch.sat_ampere_turns = candidate.sat_ampere_turns
		error = runner.apply_satellite(patch)
		if not error.is_empty(): _message(error); _sync_inputs(); return
		_message("위성 변경 · 입자 유지 · 새 측정 창. 영역이 넓어지는 이동 직후에는 과도 상태가 포함됩니다.")
	else: _debounce.start()
	config = candidate
	_sync_inputs()
	if key in ["density_1au_m3", "speed_m_s", "temperature_1au_k", "imf_1au_t"]: wind_option.select(LEVELS.size())
	preset.select(3)
	_update_theory()


func reset_box_overrides() -> void:
	if runner.recording_busy(): _message("기록 중에는 설정을 바꿀 수 없습니다."); return
	for key in ["box_halfheight_override_r", "box_upstream_override_r", "box_downstream_override_r", "box_tracers_override"]: config[key] = 0 if key == "box_tracers_override" else 0.0
	_sync_inputs(); _update_theory(); _debounce.start()
	_message("주입 영역을 자동값으로 되돌렸습니다.")

func select_planet(index: int) -> void:
	if runner.recording_busy():
		_message("기록 중에는 행성을 바꿀 수 없습니다."); _sync_inputs(); return
	if _sync or index < 0 or index >= PLANET_CHOICES.size(): return
	var distance_rp: float = config.sat_distance_m / config.radius_m
	var candidate := Config.planet(config, PLANET_CHOICES[index])
	candidate.sat_distance_m = distance_rp * candidate.radius_m
	candidate.placement = "Fixed axis"; candidate.sat_y_m = 0.0; candidate.planet_field_enabled = candidate.planet == "Earth"
	if candidate.planet != "Earth": candidate.erase("omni_utc_s")
	var error := Config.validate(_prepared(candidate))
	if not error.is_empty(): _message(error); _sync_inputs(); return
	config = candidate
	_sync_inputs(); _update_theory(); _debounce.start()
	preset.select(3)

func _prepared(c: Dictionary) -> Dictionary:
	return LabConfig.prepare(c)

func select_preset(index: int) -> void:
	if _sync or index < 0 or index > 2: return
	if runner.recording_busy(): _message("기록 중에는 위치를 바꿀 수 없습니다."); preset.select(3); return
	if index in [1, 2] and config.planet != "Earth": _message("정지궤도와 L1 지름길은 지구에서만 사용합니다."); preset.select(3); return
	config.sat_distance_m = [12.0 * config.radius_m, 42164000.0, 1.5e9][index]
	config.placement = "Fixed axis"; config.sat_y_m = 0.0
	_sync_inputs(); reset_simulation(); view.focus_all()
	preset.select(index)

func _shield_toggled(value: bool) -> void:
	if _sync: return
	var error: String = runner.set_shield(value)
	if not error.is_empty():
		_message(error)
		shield_switch.set_pressed_no_signal(config.shield_on)
		return
	config.shield_on = value
	_update_theory()
	_message("위성 %s · 시간과 입자는 그대로 이어집니다." % ("ON" if value else "OFF"))

func reset_simulation() -> void:
	if _debounce != null: _debounce.stop()
	if runner.recording_busy(): _message("기록 중에는 초기화할 수 없습니다. 먼저 기록을 멈추세요."); return
	var was_playing: bool = runner.playing
	runner.set_playing(false)
	config = _prepared(config)
	var error: String = runner.configure(config)
	if not error.is_empty(): _message(error); return
	view.clear_trails()
	_update_theory(); _sync_inputs()
	runner.set_playing(was_playing)
	play_button.text = "⏸ 정지" if was_playing else "▶ 재생"

func toggle_play() -> void:
	if runner.fast_task_id >= 0: return
	if not _debounce.is_stopped(): reset_simulation()
	runner.set_playing(not runner.playing)
	play_button.text = "⏸ 정지" if runner.playing else "▶ 재생"

func _update_theory() -> void:
	if regime_title == null: return
	theory = Scaling.summary(config, config.measurement_halfheight_r * config.radius_m)
	var regime: Dictionary = theory.regime
	regime_title.text = regime.title
	regime_title.modulate = Color("f0bb78") if regime.id in ["fluid", "transition"] else Color("72d5c6")
	regime_values.text = "시험 입자: %s  ·  이론: %s\n거품 %s km · dᵢ %s km · rɡ %s km" % [regime.particle, regime.theory, _fmt(theory.bubble_m / 1000), _fmt(regime.ion_inertial_m / 1000), _fmt(regime.boundary_gyroradius_m / 1000)]
	regime_detail.text = regime.detail + "\n" + "\n".join(regime.notes)
	regime_detail.text += "\n" + {"fluid": "유체 영역: 시험 입자 계산보다 압력 균형 이론이 더 믿을 만합니다.", "kinetic": "비자화 산란: 전자–이온 분리 전기장이 빠져 있습니다.", "transition": "전이 영역: 결과를 범위로만 해석합니다."}.get(regime.id, "이상적 외부장 가정을 확인하세요.")
	if not config.planet_field_enabled: regime_detail.text += "\n화성·금성의 전리층 유도 자기권은 제외되어 OFF 기준 노출이 실제보다 클 수 있습니다."
	pressure_label.text = "동압 %s nPa · 총압 %s nPa" % [_fmt(theory.wind.dynamic_pressure_pa * 1e9), _fmt(theory.wind.total_pressure_pa * 1e9)]
	planet_warning.text = "행성 장 ON: 행성 쌍극자와 위성 장, IMF를 단순히 겹친 자기장입니다." if config.planet_field_enabled else "위성 단독 조건 · 행성 몸체의 흡수는 유지"
	var prepared := _prepared(config)
	var box := LabConfig.auto_box(prepared)
	box_label.text = "자동 주입 영역: 반높이 %s · 상류 %s · 하류 %s Rp\n영향 반경(자기압=동압): 행성 %s Rp · 위성 %s Rp\n현재 적용: %s × %s Rp · 추적 입자 %d개 (정상 상태 최대 약 %d개)" % [_fmt(box.halfheight_r), _fmt(box.upstream_r), _fmt(box.downstream_r), _fmt(box.planet_influence_r), _fmt(box.satellite_influence_r), _fmt(prepared.domain_upstream_r + prepared.domain_downstream_r), _fmt(2.0 * prepared.domain_halfheight_r), prepared.tracers, LabConfig.population_bound(prepared)]
	view.set_config(prepared, theory)
	var curves: Array = []
	for i in range(LEVELS.size()):
		var condition: Dictionary
		if LEVELS[i] == "Storm2015":
			var event := Omni.apply_row(config, Omni.peak(Omni.valid_rows()))
			if event.has("error"): continue
			condition = event.config
		else: condition = Config.wind_preset(config, LEVELS[i])
		var points: Array = []
		for p in Scaling.requirement_curve(condition, config.measurement_halfheight_r * config.radius_m, 6.6 * config.radius_m, 1.5e9): points.append({"x": p.x / config.radius_m, "y": p.y})
		curves.append({"name": _level_label(LEVELS[i]), "color": COLORS[i], "points": points, "dots": false})
	if is_finite(theory.required_moment): curves.append({"name": "현재", "color": Color.WHITE, "line": false, "points": [{"x": config.sat_distance_m / config.radius_m, "y": theory.required_moment}]})
	var references: Array = [{"axis": 1, "value": 8e22, "label": "지구 m"}]
	if config.planet == "Earth": references.append_array([{"axis": 0, "value": 6.6, "label": "GEO"}, {"axis": 0, "value": 1.5e9 / config.radius_m, "label": "L1"}])
	theory_chart.set_data(curves, references)
	theory_detail.text = "압력 균형 · (2B)²/(2µ₀)=P\n필요 원천장 B: %s nT\n압축 경계장 2B: %s nT\n현재 거품 반경: %s Rp\n그림자 길이: %s Rp\n행성에서 남은 그림자 반폭: %s Rp\n보호 단면에 필요한 반경: %s Rp\n필요 모멘트: %s A·m²\n지구 모멘트 대비: %s 배\n재충전 기울기 cₛ/U = %.4f\n이상적 토로이드는 코일 밖 B=0입니다." % [_fmt(theory.balance_field_t * 1e9), _fmt(theory.boundary_field_t * 1e9), _fmt(theory.bubble_m / config.radius_m), _fmt(theory.shadow.length_m / config.radius_m), _fmt(theory.shadow.half_width_at_planet_m / config.radius_m), _fmt(theory.required_radius_m / config.radius_m), _fmt(theory.required_moment), _fmt(theory.earth_moment_ratio), theory.shadow.slope]
	_update_probe()
	if not runner.frame.is_empty(): _published()

static func _fmt(value: float) -> String:
	return Format.number(value)

static func _level_label(level: String) -> String:
	return "2015-03-17 최대" if level == "Storm2015" else Lang.text(level)

func _published() -> void:
	if view == null or runner.frame.is_empty(): return
	var frame: Dictionary = runner.frame
	view.set_frame(frame)
	time_label.text = "Δt %s s" % _fmt(frame.elapsed_s)
	time_label.tooltip_text = "태양 방출 기준 절대 시각: %.3f s" % frame.time_s
	var row: Dictionary = frame.row
	live_detail.text = "위성 %s\n플럭스(누적 평균): %s m⁻²s⁻¹\n에너지 플럭스: %s W/m²\n통과 추적 입자: %d\n동압: %s nPa\n활성 추적 입자: %d\n위성 영향 반경: %s Rp\n수치 한도 퇴역: %d" % ["ON" if frame.shield_on else "OFF", _fmt(row.particle_flux_m2_s), _fmt(row.energy_flux_w_m2), row.crossing_tracers, _fmt(row.dynamic_pressure_pa * 1e9), row.active_tracers, _fmt(theory.get("influence", {}).get("satellite_m", NAN) / config.radius_m), frame.overflow_retired]
	if frame.overflow_retired > 0.05 * maxi(row.crossing_tracers, 1): live_detail.text += "\n주의: 수치 한도 퇴역이 측정 통과의 5% 초과"
	_update_probe()

func _update_probe() -> void:
	if probe_label == null or view == null: return
	var p: Dictionary = view.observation_values()
	if p.is_empty(): return
	probe_label.text = "관측점 (%s, %s) Rp\n|B| 합성 %s nT\n행성 %s · 위성 %s · IMF %s nT" % [_fmt(p.x_r), _fmt(p.y_r), _fmt(p.total_t * 1e9), _fmt(p.planet_t * 1e9), _fmt(p.satellite_t * 1e9), _fmt(p.imf_t * 1e9)]

# ---------- recording ----------

func selected_channels() -> Array:
	var keys: Array = []
	for index in channel_list.get_selected_items(): keys.append(Recorder.CHANNELS[index].key)
	return keys

func start_recording() -> void:
	if not _debounce.is_stopped(): reset_simulation()
	var error: String = runner.start_recording(record_duration.value, record_interval.value, record_warmup.value, record_fast.button_pressed)
	if not error.is_empty(): _message(error); return
	play_button.text = "⏸ 정지" if runner.playing else "▶ 재생"
	_graph_dirty = true
	_message("기록 시작 · %s 모드 · 간격 %s s · %s s" % ["고속" if record_fast.button_pressed else "실시간", _fmt(record_interval.value), _fmt(runner.recorder.duration_s)])

func stop_recording() -> void:
	runner.stop_recording()
	play_button.text = "▶ 재생"
	_message("기록을 중지했습니다. 지금까지의 표본은 내보낼 수 있습니다.")

func _recording_changed() -> void:
	if record_start_button == null: return
	var busy: bool = runner.recording_busy()
	record_start_button.disabled = busy
	record_stop_button.disabled = not busy
	record_duration.editable = not busy; record_interval.editable = not busy; record_warmup.editable = not busy; record_fast.disabled = busy
	if not runner.playing: play_button.text = "▶ 재생"
	_graph_dirty = true
	var recorder = runner.recorder
	match recorder.state:
		"done": _message("기록 완료 · 표본 %d개 · %.1f s 걸림 (%s)" % [recorder.row_count(), recorder.wall_s, "고속" if recorder.fast else "실시간"])
		"cancelled": _message("기록 중지 · 표본 %d개" % recorder.row_count())
		"error": _message("기록 오류: " + recorder.error)

func _update_graph() -> void:
	var recorder = runner.recorder
	var rows: int = recorder.row_count()
	var event_count: int = recorder.events_copy().size()
	if not _graph_dirty and rows == _graph_rows and event_count == _graph_events: return
	_graph_dirty = false; _graph_rows = rows; _graph_events = event_count
	var keys := selected_channels()
	for key in charts.keys():
		if not key in keys:
			charts[key].queue_free(); charts.erase(key)
	var all_rows: Array = recorder.rows_since(0)
	var all_events: Array = recorder.events_copy()
	for i in range(keys.size()):
		var key: String = keys[i]
		if not charts.has(key):
			var chart: Control = Chart.new(); chart.x_title = "기록 경과 시간 · s"; chart.y_title = Recorder.label_of(key)
			chart.custom_minimum_size = Vector2(220, 170); chart.empty_text = "기록을 시작하면 표시됩니다"
			chart_box.add_child(chart); charts[key] = chart
		charts[key].set_data(Recorder.compare_series(key, all_rows, loaded, Recorder.COLORS[i % Recorder.COLORS.size()]), Recorder.compare_markers(all_events, loaded))
		chart_box.move_child(charts[key], i)

func export_results() -> void:
	var keys := selected_channels()
	var result: Dictionary = runner.export_recording(keys if not keys.is_empty() else Recorder.DEFAULT_CHANNELS, loaded)
	_message(result.get("error", "기록 저장: " + result.get("csv", "") + " (+ .json, .png)"))

func save_settings() -> void:
	var error := IO.save_config(settings_path.text, _prepared(config))
	_message(error if not error.is_empty() else "설정 저장: " + settings_path.text)

func load_settings() -> void:
	var result := IO.load_config(settings_path.text)
	if result.has("error"): _message(result.error); return
	config = result.config
	config.sat_distance_m = Config.satellite_distance(config)
	config.placement = "Fixed axis"
	reset_simulation(); view.focus_all()
	_message("설정을 불러왔습니다: " + settings_path.text)

func _message(message: String) -> void:
	if status_label == null: return
	status_label.text = message; status_label.tooltip_text = message

func _process(delta: float) -> void:
	if runner == null or backend_label == null: return
	_status_clock += delta
	if _status_clock < 0.25: return
	_status_clock = 0
	backend_label.text = "%s · %d fps · %.1f ms" % [runner.frame.get("backend", "준비 중"), Engine.get_frames_per_second(), runner.last_job_ms]
	var recorder = runner.recorder
	record_progress.value = 100.0 * recorder.progress()
	match recorder.state:
		"warmup": record_label.text = "준비 구간 계산 중…"
		"recording": record_label.text = "기록 중 · 표본 %d/%d · 위성 %s" % [recorder.row_count(), recorder.sample_count, "ON" if config.shield_on else "OFF"]
		"done": record_label.text = "완료 · 표본 %d개 · 위성 전환 %d회" % [recorder.row_count(), recorder.events_copy().size()]
		"cancelled": record_label.text = "중지됨 · 표본 %d개" % recorder.row_count()
		"error": record_label.text = "오류 · " + recorder.error
	_update_graph()
	if not runner.playing: play_button.text = "▶ 재생"
	if shield_switch.button_pressed != config.shield_on: shield_switch.set_pressed_no_signal(config.shield_on)

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or runner == null: return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit: return
	match event.keycode:
		KEY_SPACE: toggle_play()
		KEY_ESCAPE: runner.set_playing(false); play_button.text = "▶ 재생"
		KEY_R: view.focus_all()
		KEY_F: view.focus_planet()
		KEY_S: view.focus_satellite()
		KEY_Q: view.rotate_camera(-0.1)
		KEY_E: view.rotate_camera(0.1)
		_: return
	get_viewport().set_input_as_handled()
