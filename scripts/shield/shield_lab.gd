extends Control
const Config = preload("res://scripts/model/config.gd")
const Scaling = preload("res://scripts/shield/scaling.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const Runner = preload("res://scripts/shield/lab_runner.gd")
const ShieldView = preload("res://scripts/shield/shield_view.gd")
const Chart = preload("res://scripts/shield/chart.gd")
const IO = preload("res://scripts/controller/data_io.gd")
const Lang = preload("res://scripts/ui/language.gd")
const Format = preload("res://scripts/shield/format.gd")
const Confined = preload("res://scripts/shield/confined_field.gd")
const Omni = preload("res://scripts/shield/omni_storm.gd")
const GraphExport = preload("res://scripts/shield/graph_export.gd")
const ReportBundle = preload("res://scripts/shield/report_bundle.gd")
const LEVELS := ["Quiet", "Moderate", "Severe", "Extreme", "Storm2015"]
const PLANET_CHOICES := ["Earth", "Mars", "Venus", "Custom"]
const COLORS := [Color("65d2df"), Color("8fabef"), Color("e9b978"), Color("f58f9b"), Color("b3a0ef")]
var config: Dictionary
var theory: Dictionary = {}
var runner: Node
var experiment: Node
var view: Control
var inputs: Dictionary = {}
var experiment_inputs: Dictionary = {}
var geometry_checks: Dictionary = {}
var level_checks: Dictionary = {}
var preset: OptionButton
var wind_option: OptionButton
var geometry_option: OptionButton
var planet_option: OptionButton
var metric_option: OptionButton
var model_option: OptionButton
var reconnection_option: OptionButton
var measurement_option: OptionButton
var both_models: CheckBox
var quick_preview: CheckBox
var sample_label: Label
var result_sample_label: Label
var play_button: Button
var time_label: Label
var status_label: Label
var backend_label: Label
var pressure_label: Label
var planet_warning: Label
var regime_title: Label
var regime_values: Label
var regime_detail: Label
var eta_label: Label
var live_detail: Label
var entry_events_tree: Tree
var entry_events_signature: int = 0
var probe_label: Label
var theory_detail: Label
var estimate_label: Label
var progress_label: Label
var progress_bar: ProgressBar
var minima: Tree
var live_chart: Control
var theory_chart: Control
var experiment_chart: Control
var checkpoint_input: LineEdit
var experiment_kind: int = 0
var comparison_dialog: FileDialog
var comparison_paths: Array = []
var comparison_curves: Array = []
var comparison_omitted: int = 0
var experiment_chart_warning: Label
var storm_chart: Control
var storm_detail: Label
var experiment1_panel: VBoxContainer
var experiment2_panel: VBoxContainer
var standoff_chart: Control
var entry_regions_chart: Control
var surface_latitude_chart: Control
var earth_detail: Label
var entry_regions_detail: Label
var surface_latitude_detail: Label
var storm_series_check: CheckBox
var storm_times: LineEdit
var distance_list: LineEdit
var include_geo: CheckBox
var include_l1: CheckBox
var settings_path: LineEdit
var coefficient: SpinBox
var exponent: SpinBox
var moment_slider: HSlider
var tabs: TabContainer
var left_scroll: ScrollContainer
var right_panel: VBoxContainer
var _debounce: Timer
var _sync: bool = false
var _history: Array = []
var _last_sample: float = -1.0
var _status_clock: float = 0.0

func _ready() -> void:
	if "--classic" in OS.get_cmdline_user_args():
		get_tree().change_scene_to_file.call_deferred("res://scenes/main.tscn")
		return
	config = Config.wind_preset(Config.defaults(), "Quiet")
	config.planet_field_enabled = false
	config.sat_distance_m = 12.0 * config.radius_m
	config.tracers = 120
	runner = Runner.new(); add_child(runner)
	experiment = Experiment.new(); add_child(experiment)
	_theme()
	_build()
	_debounce = Timer.new(); _debounce.one_shot = true; _debounce.wait_time = 0.3
	add_child(_debounce); _debounce.timeout.connect(reset_simulation)
	runner.published.connect(_published)
	runner.failed.connect(_message)
	experiment.progressed.connect(_experiment_updated)
	experiment.finished.connect(_experiment_finished)
	_sync_inputs()
	reset_simulation()
	view.focus_all.call_deferred()
	_update_estimate()
	_message("위성 단독 조건 · 재생하면 입자가 유입됩니다. 점선과 색지도는 이론·정상상태 표시입니다.")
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
	_label(heading, "시험 입자 · 압력 균형 · 자동 실험", 12, false).modulate = Color("829cb8")
	var toolbar := HBoxContainer.new(); root.add_child(toolbar)
	preset = OptionButton.new()
	for text in ["실험 1 · 폭풍 + 지구 자기장 + 위성", "실험 2 · 자기장 없는 행성 + 위성", "근접 · 12 Rp", "정지궤도 · 6.6 Rp (정오 고정)", "L1 · 약 235 Rp", "사용자"]: preset.add_item(text)
	preset.select(2)
	toolbar.add_child(preset); preset.item_selected.connect(select_preset)
	play_button = _button(toolbar, "▶ 재생", toggle_play)
	_button(toolbar, "한 단계", func(): runner.step_once())
	_button(toolbar, "⟲ 초기화", reset_simulation)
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
	_button(toolbar, "결과 내보내기", export_results)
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
	_label(planet_settings, "행성 선택 시 고유 자기장은 꺼집니다.\n위성 거리의 Rp 숫자는 유지되며 실제 거리는 새 반지름에 맞춰 바뀝니다.", 11)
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
		_sync_inputs(); _update_theory(); _update_estimate(); _debounce.start())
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
	model_option = OptionButton.new(); model_option.add_item("진공 자기장"); model_option.add_item("가둔 자기장 · Shue 함수형 가정")
	gate.add_child(model_option)
	model_option.item_selected.connect(func(index: int):
		if not _sync: set_parameter("field_model", "vacuum" if index == 0 else "confined"))
	reconnection_option = OptionButton.new()
	reconnection_option.add_item("재결합 유입 근사 끔")
	reconnection_option.add_item("재결합 유입 · 문헌 기반 근사")
	reconnection_option.tooltip_text = "정규화 재결합률과 태양 방향 ±30°의 문헌 분석 범위를 이용한 정적 법선장 근사입니다. 실제 재결합을 직접 계산하지 않습니다."
	gate.add_child(reconnection_option)
	reconnection_option.item_selected.connect(func(index: int):
		if not _sync: set_parameter("reconnection_entry", "off" if index == 0 else "literature"))
	var shadow := CheckBox.new(); shadow.text = "위성 그림자 압력으로 행성 경계 반복"; gate.add_child(shadow); inputs.shadow_pressure_enabled = shadow
	shadow.tooltip_text = "자동 실험에서 입자 운동량·입자 수 비율로 ON 경계를 최대 3회 재계산하는 준정적 근사입니다."
	shadow.toggled.connect(func(value: bool):
		if not _sync: set_parameter("shadow_pressure_enabled", value))
	measurement_option = OptionButton.new(); measurement_option.add_item("위성 단독 측정면 · x=−1.1 Rp"); measurement_option.add_item("지구 자기권 노출 · 경계 +0.3 Rp"); measurement_option.add_item("행성 원반 · x=−1.05 Rp, 반폭 1 Rp")
	gate.add_child(measurement_option)
	measurement_option.item_selected.connect(func(index: int):
		if not _sync: set_parameter("measurement_kind", ["gate", "planet_exposure", "planet_disk"][index]))
	_number(gate, "측정면 반폭 · Rp", "measurement_halfheight_r", 0.1, 30, 0.1, 2)
	var planet := CheckBox.new(); planet.text = "행성 고유 자기장 포함"; gate.add_child(planet); inputs.planet_field_enabled = planet
	planet.toggled.connect(func(value: bool):
		if not _sync: set_parameter("planet_field_enabled", value))
	planet_warning = _label(gate, "", 11); planet_warning.modulate = Color("edb874")
	_number(gate, "추적 입자 수", "tracers", 16, 2000, 1, config.tracers)
	_number(gate, "난수 seed", "seed", 0, 2147483647, 1, config.seed)
	var display := _section(parent, "표시 레이어")
	for pair in [["map", "자기장 세기 · 정상상태 log|B|"], ["lines", "자기력선"], ["particles", "ON 입자"], ["tails", "궤적 꼬리 · 최근 24점"], ["off", "OFF 비교 입자"], ["impacts", "표면 충돌점"], ["gate", "측정면"], ["bubble", "이론 자기 거품"], ["shadow", "그림자 · 음속 재충전 근사"], ["magnetopause", "행성 자기권계면 이론"], ["grid", "좌표 격자"], ["axis", "태양–행성 축"]]:
		var check := CheckBox.new(); check.text = pair[1]; check.button_pressed = true; display.add_child(check)
		check.toggled.connect(func(value: bool): view.set_layer(pair[0], value))
	var files := _section(parent, "설정 파일 경로")
	settings_path = LineEdit.new(); settings_path.text = IO.directory().path_join("shield-settings.json"); files.add_child(settings_path)
	_label(files, "상단의 저장·불러오기는 이 경로를 사용합니다.", 11)

func _build_results(parent: VBoxContainer) -> void:
	var card := PanelContainer.new(); parent.add_child(card)
	var applicability := VBoxContainer.new(); card.add_child(applicability)
	_label(applicability, "물리 적용 범위", 13)
	regime_title = _label(applicability, "", 17)
	regime_values = _label(applicability, "", 11)
	regime_detail = _label(applicability, "", 11)
	tabs = TabContainer.new(); tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL; parent.add_child(tabs)
	var live := _scroll(tabs, "실시간")
	eta_label = _label(live, "η  N/A", 24)
	live_detail = _label(live, "기준 통과를 기다립니다.", 12)
	_label(live, "내부 유입 입자별 최초 경계 통과", 12)
	entry_events_tree = Tree.new(); entry_events_tree.columns = 5; entry_events_tree.hide_root = true; entry_events_tree.column_titles_visible = true; entry_events_tree.custom_minimum_size.y = 140; live.add_child(entry_events_tree)
	var event_titles := ["분기", "경계각 °", "|Bn|/|B|", "자기위도 °", "낮/밤"]
	for i in range(event_titles.size()): entry_events_tree.set_column_title(i, event_titles[i]); entry_events_tree.set_column_custom_minimum_width(i, 70)
	live_chart = Chart.new(); live_chart.x_title = "측정 시각 · s"; live_chart.y_title = "입자 감소율 η · %"; live.add_child(live_chart)
	_graph_controls(live, live_chart, "live")
	probe_label = _label(live, "화면을 클릭하여 관측점을 선택하세요.", 12)
	var theory_box := _scroll(tabs, "이론")
	_label(theory_box, "Chapman–Ferraro 근사 · 압축 계수 2", 12)
	theory_chart = Chart.new(); theory_chart.log_x = true; theory_chart.log_y = true; theory_chart.x_title = "태양 방향 거리 · Rp"; theory_chart.y_title = "필요 모멘트 · A·m²"; theory_box.add_child(theory_chart)
	_graph_controls(theory_box, theory_chart, "theory")
	theory_detail = _label(theory_box, "", 12)
	var automatic := _scroll(tabs, "자동 실험")
	_build_experiment(automatic)

func _exp_number(parent: Node, label: String, key: String, low: float, high: float, step: float, value: float) -> SpinBox:
	var row := HBoxContainer.new(); parent.add_child(row)
	var title := _label(row, label, 12); title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var spin := SpinBox.new(); spin.min_value = low; spin.max_value = high; spin.step = step; spin.value = value; spin.custom_minimum_size.x = 104; row.add_child(spin)
	experiment_inputs[key] = spin
	spin.value_changed.connect(func(_v: float): _update_estimate())
	return spin

func _build_experiment(parent: VBoxContainer) -> void:
	var shapes := HBoxContainer.new(); parent.add_child(shapes)
	for geometry in ["Dipole", "Toroidal", "Multipole"]:
		var check := CheckBox.new(); check.text = Lang.text(geometry); check.button_pressed = geometry == "Dipole"; shapes.add_child(check); geometry_checks[geometry] = check
		check.toggled.connect(func(_v: bool): _update_estimate())
	_label(parent, "거리 목록 · Rp (쉼표로 구분)", 12)
	distance_list = LineEdit.new(); distance_list.text = "12"; parent.add_child(distance_list); distance_list.text_changed.connect(func(_v: String): _update_estimate())
	var distances := HBoxContainer.new(); parent.add_child(distances)
	include_geo = CheckBox.new(); include_geo.text = "+ 정지궤도"; distances.add_child(include_geo)
	include_l1 = CheckBox.new(); include_l1.text = "+ L1"; distances.add_child(include_l1)
	for check in [include_geo, include_l1]: check.toggled.connect(func(_v: bool): _update_estimate())
	var levels := GridContainer.new(); levels.columns = 2; parent.add_child(levels)
	for level in LEVELS:
		var check := CheckBox.new(); check.text = _level_label(level); check.button_pressed = level == "Quiet"; levels.add_child(check); level_checks[level] = check
		check.toggled.connect(func(_v: bool): _update_estimate())
	storm_series_check = CheckBox.new(); storm_series_check.text = "2015 사건: 선택 시각별 정상 상태"; parent.add_child(storm_series_check)
	storm_series_check.tooltip_text = "품질 확인된 관측 시각을 독립된 정상 상태 칸으로 계산합니다."
	storm_times = LineEdit.new(); parent.add_child(storm_times)
	var default_times: Array = []
	for row in Omni.representatives(Omni.valid_rows()): default_times.append(Time.get_time_string_from_unix_time(int(row.utc_s)).substr(0, 5))
	storm_times.text = ", ".join(default_times)
	storm_times.placeholder_text = "UTC 시각: 00:00, 03:00, …"; storm_times.tooltip_text = "2015-03-17 UTC, 관측된 시각을 쉼표로 구분하세요."
	storm_series_check.toggled.connect(func(_v: bool): _update_estimate())
	storm_times.text_changed.connect(func(_v: String): _update_estimate())
	_exp_number(parent, "최소 모멘트 · 10^", "moment_min_exp", 12, 25, 0.1, 21)
	_exp_number(parent, "최대 모멘트 · 10^", "moment_max_exp", 12, 25, 0.1, 23)
	_exp_number(parent, "모멘트 개수 · 로그 간격", "moment_count", 1, 20, 1, 3)
	metric_option = OptionButton.new(); metric_option.add_item("기준 지표 · 원반/측정면 입자 감소율"); metric_option.add_item("기준 지표 · 표면 에너지 감소율"); parent.add_child(metric_option)
	metric_option.item_selected.connect(func(_index: int):
		if not experiment.spec.is_empty(): experiment.spec["metric_key"] = _metric_key(experiment.spec.base)
		_refresh_comparisons()
		if not experiment.spec.is_empty(): _experiment_updated()
		else: experiment_chart.set_data(comparison_curves))
	both_models = CheckBox.new(); both_models.text = "두 자기장 모델 모두 실행 · 비용 2배"; parent.add_child(both_models)
	both_models.toggled.connect(func(_v: bool): _update_estimate())
	quick_preview = CheckBox.new(); quick_preview.text = "빠른 미리보기 · 정량 사용 불가"; parent.add_child(quick_preview)
	quick_preview.toggled.connect(set_statistics_preview)
	_exp_number(parent, "seed 수", "seeds", 1, 30, 1, Experiment.DEFAULT_SEEDS)
	_exp_number(parent, "목표 감소율 η · %", "target_pct", 0, 100, 1, 50)
	_exp_number(parent, "목표 OFF 통과 수", "target_crossings", 1, 10000, 1, Experiment.DEFAULT_CROSSINGS)
	_exp_number(parent, "추적 입자 수 / 칸", "tracers", 16, 2000, 1, Experiment.DEFAULT_TRACERS)
	sample_label = _label(parent, "정량 설정", 12)
	estimate_label = _label(parent, "", 12)
	var controls := HBoxContainer.new(); parent.add_child(controls)
	_button(controls, "실험 시작", func(): start_experiment())
	_button(controls, "이어서 계산", func(): resume_experiment())
	_button(controls, "중단", func(): experiment.cancel(); _message("현재 계산 단계를 마치면 중단합니다. 완료된 칸은 내보낼 수 있습니다."))
	_button(controls, "실험 내보내기", export_experiment)
	var compare_controls := HBoxContainer.new(); parent.add_child(compare_controls)
	_button(compare_controls, "실험 JSON 비교", func(): comparison_dialog.popup_centered_ratio(0.7))
	_button(compare_controls, "비교 지우기", func():
		comparison_paths.clear(); comparison_curves.clear(); comparison_omitted = 0
		if not experiment.spec.is_empty(): _experiment_updated()
		else: experiment_chart.set_data([]))
	comparison_dialog = FileDialog.new(); comparison_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES; comparison_dialog.access = FileDialog.ACCESS_FILESYSTEM
	comparison_dialog.filters = PackedStringArray(["*.json ; 실험 결과 JSON"]); add_child(comparison_dialog)
	comparison_dialog.files_selected.connect(func(paths: PackedStringArray): load_comparisons(Array(paths)))
	checkpoint_input = LineEdit.new(); checkpoint_input.placeholder_text = "체크포인트 경로 · 비워 두면 가장 최근 파일"; parent.add_child(checkpoint_input)
	progress_bar = ProgressBar.new(); progress_bar.custom_minimum_size.y = 16; parent.add_child(progress_bar)
	progress_label = _label(parent, "실험 대기 중", 12)
	experiment_chart = Chart.new(); experiment_chart.log_x = true; experiment_chart.x_title = "자기 모멘트 · A·m²"; experiment_chart.y_title = "입자 감소율 η · % (95% 구간)"; parent.add_child(experiment_chart)
	experiment_chart_warning = _label(parent, "", 11)
	_graph_controls(parent, experiment_chart, "experiment")
	experiment1_panel = VBoxContainer.new(); parent.add_child(experiment1_panel)
	_label(experiment1_panel, "실험 1 · 지구 경계와 유입", 15)
	earth_detail = _label(experiment1_panel, "지구 경계 결과를 기다립니다.", 12)
	standoff_chart = Chart.new(); standoff_chart.log_x = true; standoff_chart.x_title = "자기 모멘트 · A·m²"; standoff_chart.y_title = "지구 코 거리 · Rp"; experiment1_panel.add_child(standoff_chart)
	_graph_controls(experiment1_panel, standoff_chart, "standoff")
	storm_chart = Chart.new(); storm_chart.x_title = "2015-03-17 UTC · 시"; storm_chart.y_title = "지구 코 거리 · Rp"; experiment1_panel.add_child(storm_chart)
	_graph_controls(experiment1_panel, storm_chart, "storm")
	storm_detail = _label(experiment1_panel, "사건 시계열은 각 시각의 정상 상태이며, 수렴하지 않은 칸은 제외합니다.", 11)
	entry_regions_chart = Chart.new(); entry_regions_chart.x_title = "유입 지역 · 아래 범례"; entry_regions_chart.y_title = "내부 껍질 가중 유입 수"; experiment1_panel.add_child(entry_regions_chart)
	_graph_controls(experiment1_panel, entry_regions_chart, "entry-regions")
	entry_regions_detail = _label(experiment1_panel, "1 극 낮 · 2 극 밤 · 3 중 낮 · 4 중 밤 · 5 저 낮 · 6 저 밤", 11)
	experiment2_panel = VBoxContainer.new(); parent.add_child(experiment2_panel)
	_label(experiment2_panel, "실험 2 · 표면 위도별 에너지", 15)
	surface_latitude_chart = Chart.new(); surface_latitude_chart.x_title = "표면 위도 · °"; surface_latitude_chart.y_title = "표면 에너지 플럭스 · W/m²"; experiment2_panel.add_child(surface_latitude_chart)
	_graph_controls(experiment2_panel, surface_latitude_chart, "surface-latitude")
	surface_latitude_detail = _label(experiment2_panel, "각 위도 구간의 OFF/ON 에너지 플럭스입니다.", 11)
	_sync_experiment_panels()
	result_sample_label = _label(parent, "결과 없음", 12)
	_label(parent, "최소 모멘트 · 표를 가로로 스크롤할 수 있습니다.", 12)
	minima = Tree.new(); minima.columns = 5; minima.hide_root = true; minima.column_titles_visible = true; minima.custom_minimum_size = Vector2(0, 170); parent.add_child(minima)
	var titles := ["형상 / 거리 / 강도", "CI 기준", "평균 보간", "같은 조건 이론", "상태 / 주의"]
	for i in range(5): minima.set_column_title(i, titles[i]); minima.set_column_custom_minimum_width(i, 130 if i == 0 or i == 4 else 115)
	_label(parent, "기준 0 → N/A. seed ≥2: Student t 95%, seed 1: 계수 근사. 수치 퇴역은 물리적 차폐가 아닙니다.", 11)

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
	model_option.select(1 if config.field_model == "confined" else 0)
	reconnection_option.select(1 if config.reconnection_entry == "literature" else 0)
	measurement_option.select(maxi(["gate", "planet_exposure", "planet_disk"].find(config.measurement_kind), 0))
	both_models.disabled = config.measurement_kind == "planet_exposure" or config.reconnection_entry == "literature"
	if both_models.disabled: both_models.set_pressed_no_signal(false)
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
	var candidate := config.duplicate(true)
	candidate[key] = value
	if key == "radius_m": candidate.sat_distance_m = config.sat_distance_m / config.radius_m * float(value)
	if key in ["speed_m_s", "density_1au_m3", "temperature_1au_k", "imf_1au_t", "imf_angle_deg", "imf_elevation_deg"]: candidate.erase("omni_utc_s")
	if key == "reconnection_entry" and value == "literature": candidate.field_model = "confined"; candidate.planet_field_enabled = true
	if key == "shadow_pressure_enabled" and value: candidate.field_model = "confined"; candidate.planet_field_enabled = true; candidate.measurement_kind = "planet_exposure"
	if key == "measurement_kind" and value == "planet_exposure": candidate.field_model = "confined"; candidate.planet_field_enabled = true
	if key == "measurement_kind" and value == "planet_disk": candidate.measurement_x_r = -1.05; candidate.measurement_halfheight_r = 1.0
	if (key == "field_model" and value == "vacuum") or (key == "planet_field_enabled" and not value):
		if candidate.measurement_kind == "planet_exposure": candidate.measurement_kind = "gate"
		candidate.reconnection_entry = "off"; candidate.shadow_pressure_enabled = false
	if key == "measurement_kind" and value != "planet_exposure": candidate.shadow_pressure_enabled = false
	if key in ["seed", "tracers"]: candidate[key] = int(value)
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
		_history.clear(); _last_sample = -1
		live_chart.set_data([])
		_message("위성 변경 · 입자 유지 · 새 측정 창. 영역이 넓어지는 이동 직후에는 과도 상태가 포함됩니다.")
	else: _debounce.start()
	config = candidate
	_sync_inputs()
	if key in ["density_1au_m3", "speed_m_s", "temperature_1au_k", "imf_1au_t"]: wind_option.select(LEVELS.size())
	preset.select(5)
	_update_theory()
	_update_estimate()

func select_planet(index: int) -> void:
	if _sync or index < 0 or index >= PLANET_CHOICES.size(): return
	var distance_rp: float = config.sat_distance_m / config.radius_m
	var candidate := Config.planet(config, PLANET_CHOICES[index])
	candidate.sat_distance_m = distance_rp * candidate.radius_m
	candidate.placement = "Fixed axis"; candidate.sat_y_m = 0.0; candidate.planet_field_enabled = false
	candidate.reconnection_entry = "off"; candidate.shadow_pressure_enabled = false
	if candidate.measurement_kind == "planet_exposure": candidate.measurement_kind = "planet_disk"; candidate.measurement_x_r = -1.05; candidate.measurement_halfheight_r = 1.0
	if candidate.planet != "Earth": candidate.erase("omni_utc_s")
	var error := Config.validate(_prepared(candidate))
	if not error.is_empty(): _message(error); _sync_inputs(); return
	config = candidate
	_sync_inputs(); _update_theory(); _update_estimate(); _debounce.start()
	preset.select(5)

func _prepared(c: Dictionary) -> Dictionary:
	var prepared := Experiment.cell_config(c, c.geometry, c.sat_distance_m, "Custom", c.sat_moment_am2, c.seed, c.measurement_halfheight_r, c.tracers, false)
	return prepared

func select_preset(index: int) -> void:
	if _sync or index < 0 or index > 4: return
	if index <= 1:
		select_experiment_preset(index + 1)
		return
	if index in [3, 4] and config.planet != "Earth": _message("정지궤도와 L1 지름길은 지구에서만 사용합니다."); preset.select(5); return
	config.sat_distance_m = [12.0 * config.radius_m, 42164000.0, 1.5e9][index - 2]
	config.placement = "Fixed axis"; config.sat_y_m = 0.0
	_sync_inputs(); reset_simulation(); view.focus_all()
	preset.select(index)

func select_experiment_preset(kind: int) -> void:
	_sync = true
	if kind == 1:
		config = Config.planet(config, "Earth")
		var event := Omni.apply_row(config, Omni.peak(Omni.valid_rows()))
		if event.has("error"): _sync = false; _message(event.error); return
		config = event.config; config["omni_utc_s"] = event.utc_s
		config.planet_field_enabled = true; config.field_model = "confined"; config.reconnection_entry = "literature"
		config.measurement_kind = "planet_exposure"; config.shadow_pressure_enabled = true; config.sat_distance_m = 30.0 * config.radius_m
	else:
		config.planet_field_enabled = false; config.field_model = "vacuum"; config.reconnection_entry = "off"; config.shadow_pressure_enabled = false
		config.measurement_kind = "planet_disk"; config.measurement_x_r = -1.05; config.measurement_halfheight_r = 1.0
		config.sat_distance_m = 12.0 * config.radius_m; config = Config.wind_preset(config, "Quiet"); config.erase("omni_utc_s")
	config.placement = "Fixed axis"; config.sat_y_m = 0.0; config.geometry = "Dipole"
	experiment_kind = kind
	_sync_experiment_panels()
	for geometry in geometry_checks: geometry_checks[geometry].set_pressed_no_signal(geometry == "Dipole")
	for level in level_checks: level_checks[level].set_pressed_no_signal(level in (["Severe", "Storm2015", "Extreme"] if kind == 1 else ["Quiet", "Severe", "Extreme"]))
	distance_list.text = "15, 30, 100" if kind == 1 else "12, 30, 100"
	include_geo.set_pressed_no_signal(false); include_l1.set_pressed_no_signal(false); storm_series_check.set_pressed_no_signal(false)
	experiment_inputs.moment_min_exp.set_value_no_signal(20); experiment_inputs.moment_max_exp.set_value_no_signal(25); experiment_inputs.moment_count.set_value_no_signal(6)
	experiment_inputs.seeds.set_value_no_signal(Experiment.DEFAULT_SEEDS); experiment_inputs.target_crossings.set_value_no_signal(Experiment.DEFAULT_CROSSINGS); experiment_inputs.tracers.set_value_no_signal(Experiment.DEFAULT_TRACERS)
	quick_preview.set_pressed_no_signal(false); metric_option.select(0); both_models.set_pressed_no_signal(kind == 2)
	_sync = false
	_sync_inputs(); reset_simulation(); _update_estimate(); view.focus_all(); tabs.current_tab = 2; preset.select(kind - 1)
	_message("실험 1 · 지구 자기장과 위성 그림자 압력" if kind == 1 else "실험 2 · 행성 자기장 OFF와 위성 차폐")

func reset_simulation() -> void:
	if _debounce != null: _debounce.stop()
	var was_playing: bool = runner.playing
	runner.set_playing(false)
	config = _prepared(config)
	var error: String = runner.configure(config)
	if not error.is_empty(): _message(error); return
	_history.clear(); _last_sample = -1.0; view.trails.clear()
	live_chart.set_data([])
	_update_theory(); _sync_inputs()
	runner.set_playing(was_playing)
	play_button.text = "⏸ 정지" if was_playing else "▶ 재생"

func toggle_play() -> void:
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
	regime_detail.text += "\n" + {"fluid": "유체 영역: 가둔 모델을 우선 해석합니다.", "kinetic": "비자화 산란: 진공 모델은 한쪽 경계입니다. 전자–이온 분리 전기장이 빠집니다.", "transition": "전이 영역: 두 모델의 값을 범위로만 해석합니다."}.get(regime.id, "이상적 외부장 가정을 확인하세요.")
	if not config.planet_field_enabled: regime_detail.text += "\n화성·금성의 전리층 유도 자기권은 제외되어 OFF 기준 노출이 실제보다 클 수 있습니다."
	if config.field_model == "confined": regime_detail.text += "\nShue 함수형 가정 · α=0.58 · 곡면 영상 전류 근사"
	pressure_label.text = "동압 %s nPa · 총압 %s nPa" % [_fmt(theory.wind.dynamic_pressure_pa * 1e9), _fmt(theory.wind.total_pressure_pa * 1e9)]
	planet_warning.text = ("행성 경계 바깥 노출 및 1.5 Rp 유입 측정 · 내부 E=0" if config.measurement_kind == "planet_exposure" else "행성 장 ON: 내부 유입은 별도로 측정하고 표본·적용 범위를 확인하세요.") if config.planet_field_enabled else "위성 단독 조건 · 행성 몸체의 흡수는 유지"
	if config.reconnection_entry == "literature": planet_warning.text += "\n재결합 근사: 정적 법선장 대용값 · 실제 재결합을 직접 풀지 않음"
	if theory.inside_planet_magnetosphere: planet_warning.text += "\n위성 중심은 이론 자기권계면 내부"
	if config.field_model == "confined" and config.planet_field_enabled:
		var model := Confined.new(config)
		var epoch: float = runner.frame.get("time_s", 0.0)
		if model.nested(model.satellite_position(epoch), model.radii_at(epoch)): planet_warning.text += "\n위성 코가 행성 내부 · 내부 위성 장은 진공 규칙"
	view.set_config(config, theory)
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
	var boundary_label := "보정 자기권계면" if config.planet_field_enabled else "가상 자기권계면 · 행성장 ON 가정"
	var position_label := ("이론 자기권계면 내부" if theory.inside_planet_magnetosphere else "이론 자기권계면 외부") if config.planet_field_enabled else "행성 고유 자기장 OFF"
	theory_detail.text = "압력 균형 · (2B)²/(2µ₀)=P\n필요 원천장 B: %s nT\n압축 경계장 2B: %s nT\n현재 거품 반경: %s Rp\n그림자 길이: %s Rp\n행성에서 남은 그림자 반폭: %s Rp\n보호 단면에 필요한 반경: %s Rp\n필요 모멘트: %s A·m²\n지구 모멘트 대비: %s 배\n%s: %s Rp\n위치: %s\n재충전 기울기 cₛ/U = %.4f\n이상적 토로이드는 코일 밖 B=0입니다." % [_fmt(theory.balance_field_t * 1e9), _fmt(theory.boundary_field_t * 1e9), _fmt(theory.bubble_m / config.radius_m), _fmt(theory.shadow.length_m / config.radius_m), _fmt(theory.shadow.half_width_at_planet_m / config.radius_m), _fmt(theory.required_radius_m / config.radius_m), _fmt(theory.required_moment), _fmt(theory.earth_moment_ratio), boundary_label, _fmt(theory.planet_standoff_m / config.radius_m), position_label, theory.shadow.slope]
	_update_probe()
	if not runner.frame.is_empty(): _published()

static func _fmt(value: float) -> String:
	return Format.number(value)

static func _level_label(level: String) -> String:
	return "2015-03-17 최대" if level == "Storm2015" else Lang.text(level)

static func _interval(eta: float, off: int, on: int) -> String:
	if not is_finite(eta) or off == 0: return "N/A"
	var interval := Experiment.counting_interval(eta, off, on)
	return "[%.1f, %.1f]%%" % [interval.low_pct, interval.high_pct]

func _published() -> void:
	if view == null or runner.frame.is_empty(): return
	var frame: Dictionary = runner.frame
	view.set_frame(frame)
	time_label.text = "Δt %s s" % _fmt(frame.elapsed_s)
	time_label.tooltip_text = "태양 방출 기준 절대 시각: %.3f s" % frame.time_s
	var row: Dictionary = frame.row
	var particle: float = row.particle_pct; var energy: float = row.energy_pct
	eta_label.text = "η 입자  %s%%\nη 에너지  %s%%" % [_fmt(particle), _fmt(energy)]
	if not is_finite(particle): eta_label.text = "η 입자  N/A\nη 에너지  N/A"
	var reliability: String = theory.get("regime", {}).get("particle", "낮음")
	eta_label.text += "\n시험 입자 신뢰도: " + reliability + (" · 참고값" if reliability == "낮음" else "")
	eta_label.modulate = Color("98a1ae") if reliability == "낮음" else Color.WHITE
	var off: int = row.off_crossing_tracers; var on: int = row.crossing_tracers
	var boundary_label := "보정 자기권계면" if config.planet_field_enabled else "가상 자기권계면 · 행성장 ON 가정"
	var shock_label := "충격파 코" if config.planet_field_enabled else "가상 충격파 코 · 행성장 ON 가정"
	live_detail.text = "95%% 계수 근사: %s\n에너지 95%% 계수 근사: %s\nOFF / ON 통과: %d / %d\n플럭스 OFF: %s m⁻²s⁻¹\n플럭스 ON: %s m⁻²s⁻¹\n동압: %s nPa\n%s: %s Rp\n%s: %s Rp (Farris–Russell 근사)\n위성 거품: %s km\n수치 한도 퇴역: %d" % [_interval(particle, off, on), _interval(energy, off, on), off, on, _fmt(row.off_particle_flux_m2_s), _fmt(row.particle_flux_m2_s), _fmt(row.dynamic_pressure_pa * 1e9), boundary_label, _fmt(theory.get("planet_standoff_m", NAN) / config.radius_m), shock_label, _fmt(theory.get("bow_shock_m", NAN) / config.radius_m), _fmt(theory.get("bubble_m", NAN) / 1000), frame.overflow_retired]
	if config.field_model == "confined" and config.planet_field_enabled:
		var a: Dictionary = frame.off_entry
		var b: Dictionary = frame.on_entry
		live_detail.text += "\n1.5 Rp 유입 비율 OFF / ON: %s / %s%%\n내부 통과 표본 OFF / ON: %d / %d" % [_fmt(a.ratio * 100.0), _fmt(b.ratio * 100.0), a.shell_tracers, b.shell_tracers]
		for region in [["polar", "극"], ["mid", "중위도"], ["low", "저위도"]]:
			live_detail.text += "\n%s 낮/밤 (OFF→ON): %d/%d → %d/%d" % [region[1], a.regions[region[0] + "_day"].count, a.regions[region[0] + "_night"].count, b.regions[region[0] + "_day"].count, b.regions[region[0] + "_night"].count]
	_update_entry_events(frame.off_entry.get("events", []), frame.on_entry.get("events", []))
	if frame.overflow_retired > 0.05 * maxi(off + on, 1): live_detail.text += "\n주의: 수치 한도 퇴역이 측정 통과의 5% 초과"
	if is_finite(particle) and frame.time_s != _last_sample:
		_history.append({"x": row.measurement_elapsed_s, "y": particle})
		if _history.size() > 400: _history.pop_front()
		live_chart.set_data([{"name": "입자 η", "color": COLORS[0], "points": _history}], [{"value": 0, "label": "0%"}])
		_last_sample = frame.time_s
	_update_probe()

func _update_entry_events(off: Array, on: Array) -> void:
	var signature := hash([off, on])
	if signature == entry_events_signature: return
	entry_events_signature = signature
	entry_events_tree.clear(); var root := entry_events_tree.create_item()
	for branch in [["OFF", off], ["ON", on]]:
		for event in branch[1]:
			var item := entry_events_tree.create_item(root)
			var values := [branch[0], _fmt(event.get("boundary_theta_deg", NAN)), _fmt(event.get("boundary_bn_ratio", NAN)), _fmt(event.get("latitude_deg", NAN)), "낮" if event.get("day", false) else "밤"]
			for i in range(values.size()): item.set_text(i, values[i]); item.set_tooltip_text(i, values[i])

func _update_probe() -> void:
	if probe_label == null or view == null: return
	var p: Dictionary = view.observation_values()
	if p.is_empty(): return
	probe_label.text = "관측점 (%s, %s) Rp\n|B| 합성 %s nT\n행성 %s · 위성 %s · IMF %s nT" % [_fmt(p.x_r), _fmt(p.y_r), _fmt(p.total_t * 1e9), _fmt(p.planet_t * 1e9), _fmt(p.satellite_t * 1e9), _fmt(p.imf_t * 1e9)]

func experiment_spec() -> Dictionary:
	var geometries: Array = []; var levels: Array = []; var distances: Array = []
	for geometry in geometry_checks:
		if geometry_checks[geometry].button_pressed: geometries.append(geometry)
	for level in level_checks:
		if level_checks[level].button_pressed: levels.append(level)
	for text in distance_list.text.split(",", false):
		if not text.strip_edges().is_valid_float(): return {"error": "거리 목록에 숫자와 쉼표를 입력하세요."}
		var value: float = text.to_float() * config.radius_m
		if value < 2 * config.radius_m or value > 300 * config.radius_m: return {"error": "거리 범위: 2–300 Rp"}
		if not value in distances: distances.append(value)
	if include_geo.button_pressed and not 42164000.0 in distances: distances.append(42164000.0)
	if include_l1.button_pressed and not 1.5e9 in distances: distances.append(1.5e9)
	if geometries.is_empty() or levels.is_empty() or distances.is_empty(): return {"error": "형상·거리·폭풍 강도를 하나 이상 선택하세요."}
	var count := int(experiment_inputs.moment_count.value)
	var low: float = experiment_inputs.moment_min_exp.value; var high: float = experiment_inputs.moment_max_exp.value
	if high < low: return {"error": "모멘트 최댓값은 최솟값 이상이어야 합니다."}
	var moments: Array = []
	for i in range(count):
		var moment := pow(10, lerpf(low, high, float(i) / maxi(count - 1, 1)))
		if not moment in moments: moments.append(moment)
	var event_times: Array = []
	if storm_series_check.button_pressed:
		if not "Storm2015" in levels: return {"error": "사건 시계열을 쓰려면 2015-03-17 강도를 선택하세요."}
		for text in storm_times.text.split(",", false):
			var time := text.strip_edges()
			var matches := Omni.valid_rows().filter(func(row): return Time.get_time_string_from_unix_time(int(row.utc_s)).substr(0, 5) == time)
			if matches.is_empty(): return {"error": "품질 확인된 UTC 관측 시각이 아닙니다: " + time}
			if not matches[0].utc_s in event_times: event_times.append(matches[0].utc_s)
		if event_times.is_empty(): return {"error": "관측 시각을 하나 이상 입력하세요."}
	return {"base": config.duplicate(true), "experiment_kind": experiment_kind, "geometries": geometries, "distances_m": distances, "levels": levels, "event_times": event_times, "moments": moments, "metric_key": _metric_key(config), "seeds": int(experiment_inputs.seeds.value), "gate_halfheight_r": config.measurement_halfheight_r, "target_crossings": int(experiment_inputs.target_crossings.value), "tracers": int(experiment_inputs.tracers.value), "target_pct": experiment_inputs.target_pct.value, "both_models": both_models.button_pressed, "preview": quick_preview.button_pressed}

func _metric_key(base: Dictionary) -> String:
	if metric_option.selected == 1: return "eta_surface_energy_pct"
	return "eta_disk_particle_pct" if base.get("measurement_kind", "gate") == "planet_disk" else "eta_particle_pct"

func set_statistics_preview(value: bool) -> void:
	experiment_inputs.seeds.value = 2 if value else Experiment.DEFAULT_SEEDS
	experiment_inputs.target_crossings.value = 60 if value else Experiment.DEFAULT_CROSSINGS
	experiment_inputs.tracers.value = 120 if value else Experiment.DEFAULT_TRACERS
	_update_estimate()

func _update_estimate() -> void:
	if _sync or estimate_label == null or not experiment_inputs.has("tracers"): return
	var spec := experiment_spec()
	if spec.has("error"): estimate_label.text = spec.error; return
	var estimate: Dictionary = experiment.estimate(spec)
	if sample_label != null: sample_label.text = "미리보기 · 정량 사용 불가" if Experiment.is_preview(spec) else "정량 설정 · seed 5 이상 / OFF 목표 400 이상"
	estimate_label.text = "%d칸 · 예상 %s\n%.2f µs/입자·단계 기준 · 그림자 최대 3회\n강한 장의 계산량·수치 재시도/포획 검증에 따라 더 오래 걸릴 수 있습니다." % [estimate.cells, _duration(estimate.wall_s), estimate.microseconds_per_particle_step]
	if estimate.invalid > 0: estimate_label.text += "\n조건 오류: " + estimate.first_error
	elif estimate.wall_s > 1800: estimate_label.text += "\n주의: 30분을 넘는 계산입니다. 범위를 줄일 수 있습니다."

static func _duration(seconds: float) -> String:
	if not is_finite(seconds): return "계산 중"
	return "%.0f초" % seconds if seconds < 60 else "%.1f분" % (seconds / 60)

func start_experiment(override_spec: Dictionary = {}) -> String:
	var spec := experiment_spec() if override_spec.is_empty() else override_spec
	if spec.has("error"): _message(spec.error); return spec.error
	var error: String = experiment.start(spec)
	if not error.is_empty(): _message(error); return error
	_refresh_comparisons()
	runner.set_playing(false); play_button.text = "▶ 재생"
	checkpoint_input.text = experiment.checkpoint_path
	_experiment_updated()
	_message("자동 실험을 시작했습니다. 완료된 칸부터 결과가 표시됩니다.")
	tabs.current_tab = 2
	return ""

func resume_experiment(path: String = "") -> String:
	var source := path if not path.is_empty() else checkpoint_input.text.strip_edges()
	var error: String = experiment.resume(source)
	if not error.is_empty(): _message(error); return error
	runner.set_playing(false); play_button.text = "▶ 재생"
	config = Config.migrate(experiment.spec.base); experiment_kind = int(experiment.spec.get("experiment_kind", 0))
	_sync_inputs(); _restore_experiment_controls(experiment.spec); _refresh_comparisons(); _update_theory(); _update_estimate(); _experiment_updated()
	checkpoint_input.text = experiment.checkpoint_path; tabs.current_tab = 2
	_message("저장된 조건으로 이어서 계산합니다: %d/%d칸 완료" % [experiment.results.size(), experiment.total])
	return ""

func _restore_experiment_controls(saved: Dictionary) -> void:
	for geometry in geometry_checks: geometry_checks[geometry].set_pressed_no_signal(geometry in saved.geometries)
	for level in level_checks: level_checks[level].set_pressed_no_signal(level in saved.levels)
	var distances: Array = []
	for distance in saved.distances_m: distances.append(str(float(distance) / saved.base.radius_m))
	distance_list.text = ", ".join(distances); include_geo.set_pressed_no_signal(false); include_l1.set_pressed_no_signal(false)
	var moments: Array = saved.moments.duplicate(); moments.sort()
	if not moments.is_empty():
		experiment_inputs.moment_min_exp.set_value_no_signal(log(moments.front()) / log(10.0)); experiment_inputs.moment_max_exp.set_value_no_signal(log(moments.back()) / log(10.0)); experiment_inputs.moment_count.set_value_no_signal(moments.size())
	for key in ["seeds", "target_crossings", "tracers", "target_pct"]: experiment_inputs[key].set_value_no_signal(saved.get(key, experiment_inputs[key].value))
	quick_preview.set_pressed_no_signal(saved.get("preview", false)); both_models.set_pressed_no_signal(saved.get("both_models", false))
	metric_option.select(1 if saved.get("metric_key", "") == "eta_surface_energy_pct" else 0)
	var times: Array = []
	for t in saved.get("event_times", []): times.append(Time.get_time_string_from_unix_time(int(t)).substr(0, 5))
	storm_series_check.set_pressed_no_signal(not times.is_empty())
	if not times.is_empty(): storm_times.text = ", ".join(times)

func _experiment_updated() -> void:
	checkpoint_input.text = experiment.checkpoint_path
	_sync_experiment_panels()
	var metric: String = experiment.spec.get("metric_key", "eta_particle_pct")
	var aggregate: Array = Experiment.aggregate(experiment.results, metric)
	experiment_chart.y_title = "표면 에너지 감소율 η · % (95% 구간)" if metric == "eta_surface_energy_pct" else "입자 감소율 η · % (95% 구간)"
	result_sample_label.text = Experiment.sample_label(experiment.spec) + " · 물리 적용 범위와 수치 신뢰를 확인하세요."
	var groups := {}; var omitted := 0
	for row in aggregate:
		if not _plot_usable(row): omitted += 1; continue
		var time_label_text := " " + Time.get_time_string_from_unix_time(int(row.omni_utc_s)).substr(0, 5) if row.get("omni_utc_s", 0) > 0 else ""
		var sample_note := " · 미리보기" if row.get("preview", false) else (" · seed 4개" if str(row.get("sample_label", "")).contains("seed 4개") else "")
		var name := "%s %s %.1fRp %s%s · %s · %s%s" % [row.planet, Lang.text(row.geometry), row.distance_m / row.planet_radius_m, _level_label(row.level), time_label_text, "진공" if row.field_model == "vacuum" else "가둔", "노출" if row.measurement_kind == "planet_exposure" else ("원반" if row.measurement_kind == "planet_disk" else "측정면"), sample_note]
		if not groups.has(name): groups[name] = []
		groups[name].append({"x": row.moment, "y": row.mean_pct, "lo": row.display_ci_low_pct, "hi": row.display_ci_high_pct})
	var curves: Array = []
	for name in groups: curves.append({"name": name, "color": COLORS[curves.size() % COLORS.size()], "points": groups[name]})
	curves.append_array(comparison_curves)
	experiment_chart_warning.text = "%d점 제외 · 수치/미수렴/표본 부족 또는 값 없음 (비교 파일 %d점 포함)" % [omitted + comparison_omitted, comparison_omitted] if omitted + comparison_omitted > 0 else "표시된 점은 요청한 seed가 모두 유효한 결과입니다."
	var target: float = experiment.spec.get("target_pct", experiment_inputs.target_pct.value)
	experiment_chart.set_data(curves, [{"value": target, "label": "목표 %.0f%%" % target}])
	_update_storm_chart()
	_update_experiment_panels()
	minima.clear(); var root := minima.create_item()
	for row in Experiment.minimum_moments(aggregate, target):
		var item := minima.create_item(root)
		var theory_base: Dictionary = experiment.spec.base.duplicate(true)
		if row.get("omni_utc_s", 0) > 0: theory_base["omni_selected_utc_s"] = row.omni_utc_s
		var c := Experiment.cell_config(theory_base, row.geometry, row.distance_m, row.level, 1e16, experiment.spec.base.seed, experiment.spec.gate_halfheight_r, experiment.spec.tracers)
		var theoretical := Scaling.summary(c, c.measurement_halfheight_r * c.radius_m)
		var warning := false
		for cell in experiment.results:
			if not cell.has("error") and Experiment.group_id(cell, false) == Experiment.group_id(row, false):
				warning = warning or cell.get("overflow_retired", 0) > 0.05 * (cell.off_crossings + cell.on_crossings)
		var values := ["%s / %.1f Rp / %s / %s" % [Lang.text(row.geometry), row.distance_m / row.planet_radius_m, _level_label(row.level), "진공" if row.field_model == "vacuum" else "가둔"], _fmt(row.min_moment_ci), _fmt(row.min_moment_mean), _fmt(theoretical.required_moment), row.status + (" · 수치 신뢰 부족" if warning else "")]
		for i in range(5): item.set_text(i, values[i]); item.set_tooltip_text(i, values[i])
		if warning: item.set_custom_color(4, Color("edb874"))
	progress_bar.value = 100.0 * experiment.results.size() / maxi(experiment.total, 1)

func load_comparisons(paths: Array) -> void:
	comparison_paths = paths.duplicate()
	var rejected := _refresh_comparisons()
	if not experiment.spec.is_empty(): _experiment_updated()
	else:
		experiment_chart.set_data(comparison_curves)
		experiment_chart_warning.text = "비교 파일 %d점 제외 · 수치/미수렴/표본 부족 또는 값 없음" % comparison_omitted if comparison_omitted > 0 else "표시된 점은 요청한 seed가 모두 유효한 결과입니다."
	_message("비교 곡선 %d개%s" % [comparison_curves.size(), " · 읽지 못하거나 지표가 다른 파일 %d개" % rejected if rejected > 0 else ""])

static func _plot_usable(row: Dictionary) -> bool:
	var value: Variant = row.get("mean_pct")
	return (value is float or value is int) and is_finite(float(value)) and int(row.get("excluded_numerical_cells", 0)) == 0 and int(row.get("error_cells", 0)) == 0 and int(row.get("seeds", 0)) >= int(row.get("expected_seeds", 1))

func _refresh_comparisons() -> int:
	comparison_curves.clear(); comparison_omitted = 0
	var metric: String = experiment.spec.get("metric_key", _metric_key(config)) if not experiment.spec.is_empty() else _metric_key(config)
	var rejected := 0
	for path in comparison_paths:
		var data := IO.read_json(str(path))
		var saved: Dictionary = data.get("shield_experiment", {})
		if data.has("error") or saved.is_empty(): rejected += 1; continue
		var rows: Array = []
		if metric == "eta_surface_energy_pct": rows = saved.get("surface_summary", [])
		elif metric == "eta_disk_particle_pct": rows = saved.get("disk_summary", [])
		elif saved.get("selected_metric", "eta_particle_pct") == metric: rows = saved.get("summary", [])
		if rows.is_empty(): rejected += 1; continue
		var groups := {}
		for row in rows:
			if not _plot_usable(row): comparison_omitted += 1; continue
			var radius: float = row.get("planet_radius_m", saved.get("spec", {}).get("base", {}).get("radius_m", 6371000.0))
			var stamp := " " + Time.get_time_string_from_unix_time(int(row.omni_utc_s)).substr(0, 5) if row.get("omni_utc_s", 0) > 0 else ""
			var sample_note := " · 미리보기" if row.get("preview", false) else (" · seed 4개" if str(row.get("sample_label", "")).contains("seed 4개") else "")
			var label := "%s · %s %s %.1fRp %s%s · %s · %s%s" % [str(path).get_file(), row.get("planet", "Earth"), row.geometry, row.distance_m / radius, _level_label(row.level), stamp, row.get("field_model", "vacuum"), row.get("measurement_kind", "gate"), sample_note]
			if not groups.has(label): groups[label] = []
			var point := {"x": row.moment, "y": row.mean_pct}
			var lower: Variant = row.get("ci_low_pct", row.get("display_ci_low_pct"))
			var upper: Variant = row.get("ci_high_pct", row.get("display_ci_high_pct"))
			if (lower is float or lower is int) and (upper is float or upper is int): point["lo"] = lower; point["hi"] = upper
			groups[label].append(point)
		for label in groups:
			groups[label].sort_custom(func(a, b): return a.x < b.x)
			comparison_curves.append({"name": label, "color": COLORS[comparison_curves.size() % COLORS.size()], "points": groups[label]})
	return rejected

func _sync_experiment_panels() -> void:
	if experiment1_panel == null or experiment2_panel == null: return
	var kind := experiment_kind
	if kind == 0: kind = 1 if config.get("measurement_kind", "gate") == "planet_exposure" else 2
	experiment1_panel.visible = kind == 1; experiment2_panel.visible = kind == 2

func _update_experiment_panels() -> void:
	var groups := {}; var latest := {}; var latest_valid := {}
	for row in experiment.results:
		if row.has("error"): latest = row; continue
		latest = row
		if not row.get("numerically_reliable", true) or not row.get("shadow_converged", true): continue
		latest_valid = row
		if row.measurement_kind != "planet_exposure": continue
		var event_time := " " + Time.get_time_string_from_unix_time(int(row.omni_utc_s)).substr(0, 5) if row.get("omni_utc_s", 0) > 0 else ""
		var label := "%s %.1f Rp %s%s%s" % [Lang.text(row.geometry), row.distance_m / row.planet_radius_m, _level_label(row.level), event_time, " · 미리보기" if row.get("preview", false) else ""]
		if not groups.has(label): groups[label] = {}
		if not groups[label].has(row.moment): groups[label][row.moment] = {"off": 0.0, "on": 0.0, "n": 0, "expected": row.get("expected_seeds", 1)}
		groups[label][row.moment].off += row.off_standoff_m / row.planet_radius_m
		groups[label][row.moment].on += row.on_standoff_m / row.planet_radius_m
		groups[label][row.moment].n += 1
	var standoff: Array = []; var incomplete_standoff := 0
	for label in groups:
		var moments: Array = groups[label].keys(); moments.sort()
		var off: Array = []; var on: Array = []
		for moment in moments:
			var v: Dictionary = groups[label][moment]
			if v.n < v.expected: incomplete_standoff += 1; continue
			off.append({"x": moment, "y": v.off / v.n}); on.append({"x": moment, "y": v.on / v.n})
		if not off.is_empty():
			standoff.append({"name": label + " OFF", "color": COLORS[standoff.size() % COLORS.size()], "points": off})
			standoff.append({"name": label + " ON", "color": COLORS[standoff.size() % COLORS.size()], "points": on})
	standoff_chart.set_data(standoff, [{"value": 6.6, "label": "정지궤도 6.6 Rp"}])
	earth_detail.text = "지구 경계 결과를 기다립니다."
	if not latest.is_empty():
		if latest.has("error"): earth_detail.text = "최근 칸 제외: " + str(latest.error)
		elif latest.get("measurement_kind", "") == "planet_exposure":
			var radius: float = latest.get("planet_radius_m", experiment.spec.base.radius_m)
			var off_rp: float = latest.get("off_standoff_m", NAN) / radius; var on_rp: float = latest.get("on_standoff_m", NAN) / radius
			var off_geo := "N/A" if not is_finite(off_rp) else ("노출" if off_rp < 6.6 else "비노출")
			var on_geo := "N/A" if not is_finite(on_rp) else ("노출" if on_rp < 6.6 else "비노출")
			earth_detail.text = "최근 칸 · %s · %.1f Rp · %s A·m²%s\n코 OFF %s → ON %s Rp · 정지궤도 %s / %s\n경계 입자 %s%% · 경계 에너지 %s%% · 유입 비율 감소 %s%%\n상태: %s · %s" % [_level_label(latest.level), latest.distance_m / radius, _fmt(latest.moment), " · 미리보기" if latest.get("preview", false) else "", _fmt(off_rp), _fmt(on_rp), off_geo, on_geo, _fmt(latest.get("eta_particle_pct", NAN)), _fmt(latest.get("eta_energy_pct", NAN)), _fmt(latest.get("eta_entry_pct", NAN)), latest.get("numerical_status", "미확인"), latest.get("shadow_status", "그림자 반복 끔")]
	if incomplete_standoff > 0: earth_detail.text += "\n코 그래프에서 표본 부족/제외 %d점 생략" % incomplete_standoff
	var regions := ["polar_day", "polar_night", "mid_day", "mid_night", "low_day", "low_night"]
	var regional_series: Array = []
	if not latest_valid.is_empty() and latest_valid.get("measurement_kind", "") == "planet_exposure":
		for branch in ["off", "on"]:
			var points: Array = []
			for i in range(regions.size()): points.append({"x": i + 1, "y": latest_valid.get(branch + "_entry", {}).get("regions", {}).get(regions[i], {}).get("weight", 0.0)})
			regional_series.append({"name": branch.to_upper() + (" · 미리보기" if latest_valid.get("preview", false) else ""), "color": COLORS[regional_series.size()], "points": points, "line": false, "dots": false, "bars": true, "bar_offset": -4.0 if branch == "off" else 4.0})
	entry_regions_chart.set_data(regional_series, [{"value": 0.0, "label": ""}])
	entry_regions_detail.text = ("미리보기 · 정량 사용 불가 · " if latest_valid.get("preview", false) else "최근 유효 한 칸(개별 seed) · ") + "1 극 낮 · 2 극 밤 · 3 중 낮 · 4 중 밤 · 5 저 낮 · 6 저 밤"
	_update_surface_latitudes(latest_valid)

func _update_surface_latitudes(latest: Dictionary) -> void:
	var curves: Array = []; var grouped := {}
	if not latest.is_empty() and latest.get("measurement_kind", "") == "planet_disk":
		for row in experiment.results:
			if row.has("error") or not row.get("numerically_reliable", true) or not row.get("shadow_converged", true): continue
			if row.geometry != latest.geometry or row.distance_m != latest.distance_m or row.level != latest.level or row.moment != latest.moment or row.get("planet", "Earth") != latest.get("planet", "Earth") or row.get("omni_utc_s", 0) != latest.get("omni_utc_s", 0): continue
			for branch in ["off", "on"]:
				var key: String = ("진공" if row.field_model == "vacuum" else "가둔") + " " + branch.to_upper() + (" · 미리보기" if row.get("preview", false) else "")
				var bins: Array = row.get(branch + "_surface_latitudes", [])
				if bins.size() != 18: continue
				if not grouped.has(key): grouped[key] = {"sums": PackedFloat64Array(), "n": 0, "expected": row.get("expected_seeds", 1)}; grouped[key].sums.resize(18)
				for i in range(18): grouped[key].sums[i] += bins[i].energy_flux_w_m2
				grouped[key].n += 1
	for key in grouped:
		var points: Array = []
		for i in range(18): points.append({"x": -85 + 10 * i, "y": grouped[key].sums[i] / grouped[key].n})
		var count_label := " · 유효 %d/%d seed%s" % [grouped[key].n, grouped[key].expected, " · 표본 부족/제외" if grouped[key].n < grouped[key].expected else ""]
		curves.append({"name": key + count_label, "color": COLORS[curves.size() % COLORS.size()], "points": points})
	surface_latitude_chart.set_data(curves)
	surface_latitude_detail.text = "각 위도 구간의 OFF/ON 에너지 플럭스를 기다립니다."
	if not latest.is_empty() and latest.get("measurement_kind", "") == "planet_disk": surface_latitude_detail.text = "%s · %.1f Rp · %s%s · %s A·m² · 수치 유효 seed 평균%s" % [latest.get("planet", "Earth"), latest.distance_m / latest.planet_radius_m, _level_label(latest.level), " " + Time.get_time_string_from_unix_time(int(latest.omni_utc_s)).substr(0, 5) + " UTC" if latest.get("omni_utc_s", 0) > 0 else "", _fmt(latest.moment), " · 미리보기 · 정량 사용 불가" if latest.get("preview", false) else ""]

func _update_storm_chart() -> void:
	var grouped := {}; var reference := {}; var excluded := 0
	for row in experiment.results:
		if row.get("level", "") != "Storm2015" or row.get("omni_utc_s", 0) <= 0: continue
		var t: float = row.omni_utc_s
		reference[t] = row.get("shue_rp", NAN)
		if row.has("error") or not row.get("numerically_reliable", true) or not row.get("shadow_converged", true): excluded += 1; continue
		var key := "%s · %.1f Rp · %s A·m²%s" % [Lang.text(row.geometry), row.distance_m / experiment.spec.base.radius_m, _fmt(row.moment), " · 미리보기" if row.get("preview", false) else ""]
		if not grouped.has(key): grouped[key] = {}
		if not grouped[key].has(t): grouped[key][t] = {"off": 0.0, "on": 0.0, "n": 0, "expected": row.get("expected_seeds", 1)}
		grouped[key][t].off += row.get("off_standoff_m", NAN) / experiment.spec.base.radius_m
		grouped[key][t].on += row.get("on_standoff_m", NAN) / experiment.spec.base.radius_m
		grouped[key][t].n += 1
	var series: Array = []; var incomplete := 0
	for key in grouped:
		var times: Array = grouped[key].keys(); times.sort()
		var off: Array = []; var on: Array = []
		for t in times:
			var entry: Dictionary = grouped[key][t]
			if entry.n < entry.expected: incomplete += 1; continue
			var hour := fmod(float(t), 86400.0) / 3600.0
			off.append({"x": hour, "y": entry.off / entry.n}); on.append({"x": hour, "y": entry.on / entry.n})
		if not off.is_empty():
			series.append({"name": key + " OFF", "color": COLORS[series.size() % COLORS.size()], "points": off})
			series.append({"name": key + " ON", "color": COLORS[series.size() % COLORS.size()], "points": on})
	var times: Array = reference.keys(); times.sort()
	var shue: Array = []
	for t in times: shue.append({"x": fmod(float(t), 86400.0) / 3600.0, "y": reference[t]})
	if not shue.is_empty(): series.append({"name": "Shue 1998", "color": Color("d9dce7"), "points": shue})
	storm_chart.set_data(series, [{"value": 6.6, "label": "정지궤도 6.6 Rp"}])
	storm_detail.text = "각 시각의 정상 상태 평균 · Shue 1998 관측 입력 · 제외 %d칸(오류/수치/미수렴), 표본 부족 %d점" % [excluded, incomplete]

func _experiment_finished() -> void:
	_experiment_updated()
	_message("실험 %s · %d/%d칸 · %s%s" % ["중단" if experiment.flag.cancelled else "완료", experiment.results.size(), experiment.total, _duration(experiment.elapsed_s()), " · " + experiment.last_error if not experiment.last_error.is_empty() else ""])

func export_experiment() -> void:
	if experiment.spec.is_empty(): _message("내보낼 실험이 없습니다."); return
	var charts := {"live": {"chart": live_chart, "title": "실시간 입자 감소율"}, "theory": {"chart": theory_chart, "title": "필요 모멘트 이론"}, "experiment": {"chart": experiment_chart, "title": "선택 지표와 모멘트"}, "standoff": {"chart": standoff_chart, "title": "지구 경계 코 거리"}, "storm": {"chart": storm_chart, "title": "2015년 사건 시각별 코 거리"}, "entry-regions": {"chart": entry_regions_chart, "title": "자기권 유입 지역"}, "surface-latitude": {"chart": surface_latitude_chart, "title": "표면 위도별 에너지"}}
	var result: Dictionary = ReportBundle.save(experiment, charts, experiment.spec.get("target_pct", 50.0))
	_message(result.get("error", "CSV·JSON·그래프·결과 HTML 저장: " + result.get("html", "")))

func export_results() -> void:
	var result: Dictionary = runner.export_run()
	_message(result.get("error", "실시간 결과 저장: " + result.get("csv", "")))

func save_settings() -> void:
	var error := IO.save_config(settings_path.text, _prepared(config))
	_message(error if not error.is_empty() else "설정 저장: " + settings_path.text)

func load_settings() -> void:
	var result := IO.load_config(settings_path.text)
	if result.has("error"): _message(result.error); return
	config = result.config
	config.sat_distance_m = Config.satellite_distance(config)
	config.placement = "Fixed axis"
	reset_simulation(); _update_estimate(); view.focus_all()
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
	if experiment.active: progress_label.text = "%d/%d칸 · 남은 시간 %s (완료 칸 비용으로 보정)" % [experiment.results.size(), experiment.total, _duration(experiment.eta_remaining_s())]
	else: progress_label.text = "%d/%d칸 · %s" % [experiment.results.size(), experiment.total, "중단" if experiment.flag.cancelled else "대기 / 완료"]
	if not runner.playing: play_button.text = "▶ 재생"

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
