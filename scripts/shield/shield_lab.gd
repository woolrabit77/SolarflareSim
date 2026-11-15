extends Control
## Workbench layout: toolbar, item tree | view + property editor | result tabs, status bar.
## Everything is built in code; styling comes from LabTheme (one Theme applied to this root).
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
const LabTheme = preload("res://scripts/shield/lab_theme.gd")
const LabNav = preload("res://scripts/shield/lab_nav.gd")
const LEVELS := ["Quiet", "Moderate", "Severe", "Extreme", "Storm2015"]
const PLANET_CHOICES := ["Earth", "Mars", "Venus", "Custom"]
const COLORS := [Color("65d2df"), Color("8fabef"), Color("e9b978"), Color("f58f9b"), Color("b3a0ef")]
const SECTIONS := ["행성", "태양풍", "위성", "측정", "주입 영역", "표시", "기록 설정", "파일"]
const LAYERS := [["map", "자기장 세기 log|B|"], ["lines", "자기력선"], ["particles", "입자"], ["tails", "궤적 꼬리"], ["impacts", "표면 충돌점"], ["gate", "측정면"], ["box", "주입 영역 경계"], ["grid", "좌표 격자"], ["axis", "태양–행성 축"]]
const LABEL_W := 120
const TABLE_ROWS_MAX := 5000
const SHORT_REGIME := {"fluid": "압력 균형 이론이 더 믿을 만합니다.", "kinetic": "전자–이온 분리 전기장이 빠져 있습니다.", "transition": "결과를 범위로만 해석합니다.", "none": "이상적 외부장 가정을 확인하세요."}
var config: Dictionary
var theory: Dictionary = {}
var runner: Node
var view: Control
var inputs: Dictionary = {}
var dark: bool = true
var preset: OptionButton
var wind_option: OptionButton
var geometry_option: OptionButton
var planet_option: OptionButton
var measurement_option: OptionButton
var theme_option: OptionButton
var shield_switch: Button
var play_button: Button
var theme_button: Button
var state_label: Label
var state_dot: ColorRect
var message_label: Label
var time_label: Label
var particles_label: Label
var backend_label: Label
var perf_label: Label
var pressure_label: Label
var planet_warning: Label
var regime_title: Label
var regime_values: Label
var regime_detail: Label
var regime_card: Control
var probe_label: Label
var box_label: Label
var theory_chart: Control
var moment_slider: HSlider
var moment_edit: LineEdit
var settings_path: LineEdit
var tabs: TabContainer
var nav: Control
var editor_scroll: ScrollContainer
var editor_stack: VBoxContainer
var pages: Array = []
var record_duration: SpinBox
var record_interval: SpinBox
var record_warmup: SpinBox
var record_fast: CheckBox
var record_start_button: Button
var record_stop_button: Button
var record_progress: ProgressBar
var channel_menu: MenuButton
var channel_chips: HFlowContainer
var chart_box: VBoxContainer
var charts: Dictionary = {}
var chart_values: Dictionary = {}
var table_tree: Tree
var table_info: Label
var live: Dictionary = {}
var probe: Dictionary = {}
var theory_values: Dictionary = {}
var loaded: Array = [] # loaded recordings for the comparison: Recorder.load_json result + {color}
var compare_list: VBoxContainer
var compare_empty: Label
var compare_status: Label
var file_dialog: FileDialog
var centre_split: VSplitContainer
var main_split: HSplitContainer
var outer_split: HSplitContainer
var _grids: Array = []
var _channels: Array = Recorder.DEFAULT_CHANNELS.duplicate()
var _locked_controls: Array = []
var _debounce: Timer
var _sync: bool = false
var _status_clock: float = 0.0
var _graph_rows: int = -1
var _graph_events: int = -1
var _graph_dirty: bool = true
var _table_signature: Array = []
var _table_keys: Array = []
var _table_shown: int = 0
var _table_root: TreeItem
var _error_active: bool = false
var _prepared_cache: Dictionary = {}

func _ready() -> void:
	config = Config.wind_preset(Config.defaults(), "Quiet")
	config.planet_field_enabled = true
	config.sat_distance_m = 12.0 * config.radius_m
	runner = Runner.new(); add_child(runner)
	theme = LabTheme.build(dark)
	_build()
	_debounce = Timer.new(); _debounce.one_shot = true; _debounce.wait_time = 0.3
	add_child(_debounce); _debounce.timeout.connect(reset_simulation)
	runner.published.connect(_published)
	runner.failed.connect(func(text: String): _message(text, "error"))
	runner.recording_changed.connect(_recording_changed)
	_sync_inputs()
	reset_simulation()
	view.focus_all.call_deferred()
	_message("재생하면 입자가 유입됩니다. 위성 스위치는 실행 중에도 켜고 끌 수 있습니다.")
	show_section(0)
	_channels_changed()
	_compare_changed()
	resized.connect(_responsive)
	_responsive.call_deferred()
	_initial_layout.call_deferred()

# ---------- small builders ----------

func _label(parent: Node, text: String, variation: String = "", wrap: bool = false) -> Label:
	var label := Label.new(); label.text = text
	if not variation.is_empty(): label.theme_type_variation = variation
	if wrap: label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(label)
	return label

func _button(parent: Node, text: String, action: Callable, variation: String = "", tooltip: String = "") -> Button:
	var button := Button.new(); button.text = text; button.tooltip_text = tooltip
	if not variation.is_empty(): button.theme_type_variation = variation
	parent.add_child(button)
	button.pressed.connect(action)
	return button

func _spacer(parent: Node) -> Control:
	var spacer := Control.new(); spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL; spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(spacer)
	return spacer

func _separator(parent: Node) -> void:
	parent.add_child(VSeparator.new())

func _fixed(label: Label, width: int, align: int = HORIZONTAL_ALIGNMENT_RIGHT) -> Label:
	label.custom_minimum_size.x = width
	label.horizontal_alignment = align
	label.clip_text = true
	return label

func _pretty_unit(unit: String) -> String:
	return "" if unit == "1" else unit.replace("m^-2", "m⁻²").replace("s^-1", "s⁻¹")

# ---------- layout ----------

func _build() -> void:
	var window := PanelContainer.new(); window.theme_type_variation = "AppWindow"
	window.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); add_child(window)
	var pad := MarginContainer.new(); pad.theme_type_variation = "Pad8"; window.add_child(pad)
	var root := VBoxContainer.new(); pad.add_child(root)
	_build_toolbar(root)
	outer_split = HSplitContainer.new(); outer_split.size_flags_vertical = Control.SIZE_EXPAND_FILL; root.add_child(outer_split)
	_build_tree_panel(outer_split)
	main_split = HSplitContainer.new(); main_split.size_flags_horizontal = Control.SIZE_EXPAND_FILL; outer_split.add_child(main_split)
	_build_centre(main_split)
	_build_results(main_split)
	_build_status(root)

func _initial_layout() -> void:
	# Splits start from their stretch ratios (view 1.7 : editor 1.0, centre 1.6 : results 1.0); dragging moves them.
	pass

func _responsive() -> void:
	_layout_editor()

func _layout_editor() -> void:
	if editor_scroll == null: return
	var columns := 2 if editor_scroll.size.x >= 700.0 else 1
	for grid in _grids:
		if grid.columns != columns: grid.columns = columns

func _build_toolbar(root: VBoxContainer) -> void:
	var bar := PanelContainer.new(); bar.theme_type_variation = "Bar"; root.add_child(bar)
	var row := HBoxContainer.new(); bar.add_child(row)
	play_button = _button(row, "▶ 재생", toggle_play, "", "재생 · 정지 (Space)")
	_button(row, "한 단계", func(): runner.step_once(), "", "계산 한 단계만 진행")
	_button(row, "⟲ 초기화", reset_simulation, "", "입자와 시간을 처음으로")
	_separator(row)
	_label(row, "배속", "Secondary")
	var speed_slider := HSlider.new(); speed_slider.min_value = 0; speed_slider.max_value = log(2000.0) / log(10.0); speed_slider.step = 0.001
	speed_slider.custom_minimum_size = Vector2(70, 0); speed_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(speed_slider)
	var speed := SpinBox.new(); speed.min_value = 1; speed.max_value = 2000; speed.value = runner.speed; speed.suffix = "×"; speed.custom_minimum_size.x = 84
	speed.get_line_edit().alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(speed)
	speed_slider.value = log(speed.value) / log(10.0)
	speed_slider.value_changed.connect(func(v: float): speed.value = pow(10.0, v))
	speed.value_changed.connect(func(v: float): runner.speed = v; speed_slider.set_value_no_signal(log(v) / log(10.0)))
	_separator(row)
	shield_switch = Button.new(); shield_switch.toggle_mode = true; shield_switch.theme_type_variation = "SwitchButton"
	shield_switch.button_pressed = config.shield_on; shield_switch.custom_minimum_size.x = 92
	shield_switch.tooltip_text = "위성 자기장을 계산을 멈추지 않고 켜고 끕니다. 기록 중이면 전환 시점이 그래프에 표시됩니다."
	row.add_child(shield_switch); shield_switch.toggled.connect(_shield_toggled)
	_update_switch_text()
	_separator(row)
	var rec := VBoxContainer.new(); rec.add_theme_constant_override("separation", 2); row.add_child(rec)
	var rec_row := HBoxContainer.new(); rec.add_child(rec_row)
	record_start_button = _button(rec_row, "● 기록", start_recording, "RecordButton", "설정한 시간 동안 측정 채널을 기록")
	record_start_button.custom_minimum_size.x = 168; record_start_button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	record_stop_button = _button(rec_row, "■ 중지", stop_recording, "", "기록 중지 (지금까지의 표본은 보존)")
	record_stop_button.disabled = true
	record_progress = ProgressBar.new(); record_progress.custom_minimum_size.y = 4; record_progress.show_percentage = false; record_progress.max_value = 100
	rec.add_child(record_progress)
	_spacer(row)
	_button(row, "설정 저장", save_settings, "", "설정을 '파일' 항목의 경로에 저장")
	_button(row, "불러오기", load_settings, "", "'파일' 항목의 경로에서 설정 불러오기")
	_button(row, "내보내기", export_results, "", "기록을 CSV · JSON · PNG로 저장")
	_separator(row)
	theme_button = _button(row, "◐ 테마", func(): set_dark(not dark), "", "어두운 · 밝은 화면 전환")

func _build_tree_panel(parent: Control) -> void:
	var panel := PanelContainer.new(); panel.custom_minimum_size.x = 210; panel.size_flags_horizontal = Control.SIZE_FILL; parent.add_child(panel)
	var box := VBoxContainer.new(); box.add_theme_constant_override("separation", 4); panel.add_child(box)
	var head := VBoxContainer.new(); head.add_theme_constant_override("separation", 0); box.add_child(head)
	_label(head, "방패 위성 실험실", "Title")
	_label(head, "시험 입자 · 압력 균형 · 기록", "Muted")
	box.add_child(HSeparator.new())
	nav = LabNav.new(); nav.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var list: Array = []
	for title in SECTIONS: list.append({"title": title, "sub": ""})
	nav.set_items(list)
	nav.selected.connect(show_section)
	box.add_child(nav)

func _build_centre(parent: Control) -> void:
	centre_split = VSplitContainer.new(); centre_split.size_flags_horizontal = Control.SIZE_EXPAND_FILL; centre_split.size_flags_stretch_ratio = 1.6
	centre_split.custom_minimum_size.x = 400; parent.add_child(centre_split)
	var view_box := VBoxContainer.new(); view_box.size_flags_vertical = Control.SIZE_EXPAND_FILL; view_box.custom_minimum_size.y = 230; view_box.size_flags_stretch_ratio = 1.7
	view_box.add_theme_constant_override("separation", 6); centre_split.add_child(view_box)
	var strip := HBoxContainer.new(); strip.add_theme_constant_override("separation", 4); view_box.add_child(strip)
	_button(strip, "전체 R", func(): view.focus_all(), "ToolButton", "주입 영역 전체 보기 (R)")
	_button(strip, "행성 F", func(): view.focus_planet(), "ToolButton", "행성으로 이동 (F)")
	_button(strip, "위성 S", func(): view.focus_satellite(), "ToolButton", "위성으로 이동 (S)")
	_button(strip, "↶ Q", func(): view.rotate_camera(-0.1), "ToolButton", "왼쪽으로 회전 (Q)")
	_button(strip, "↷ E", func(): view.rotate_camera(0.1), "ToolButton", "오른쪽으로 회전 (E)")
	probe_label = _label(strip, "화면을 클릭하면 관측점", "Muted"); _fixed(probe_label, 120, HORIZONTAL_ALIGNMENT_RIGHT)
	probe_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view = ShieldView.new(); view.size_flags_vertical = Control.SIZE_EXPAND_FILL; view_box.add_child(view)
	view.observation_changed.connect(func(_point: Vector2): _update_probe())
	var editor := PanelContainer.new(); editor.custom_minimum_size.y = 190; editor.size_flags_vertical = Control.SIZE_EXPAND_FILL; editor.size_flags_stretch_ratio = 1.0; centre_split.add_child(editor)
	editor_scroll = ScrollContainer.new(); editor_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; editor.add_child(editor_scroll)
	editor_stack = VBoxContainer.new(); editor_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL; editor_scroll.add_child(editor_stack)
	editor_scroll.resized.connect(_layout_editor)
	_build_inputs()

func _build_status(root: VBoxContainer) -> void:
	var bar := PanelContainer.new(); bar.theme_type_variation = "Bar"; root.add_child(bar)
	var row := HBoxContainer.new(); bar.add_child(row)
	state_dot = ColorRect.new(); state_dot.custom_minimum_size = Vector2(8, 8); state_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER; row.add_child(state_dot)
	state_label = _fixed(_label(row, "대기", "StatusStrong"), 78, HORIZONTAL_ALIGNMENT_LEFT)
	message_label = _label(row, "", "StatusText"); message_label.clip_text = true; message_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	message_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; message_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_separator(row)
	time_label = _fixed(_label(row, "Δt 0 s", "StatusText"), 112); time_label.mouse_filter = Control.MOUSE_FILTER_PASS
	particles_label = _fixed(_label(row, "입자 0", "StatusText"), 80)
	backend_label = _fixed(_label(row, "", "StatusText"), 160, HORIZONTAL_ALIGNMENT_LEFT); backend_label.mouse_filter = Control.MOUSE_FILTER_PASS
	perf_label = _fixed(_label(row, "", "StatusText"), 124)

# ---------- property editor ----------

func _page(title: String) -> Dictionary:
	var box := VBoxContainer.new(); box.size_flags_horizontal = Control.SIZE_EXPAND_FILL; box.visible = false; box.name = title; editor_stack.add_child(box)
	var head := HBoxContainer.new(); box.add_child(head)
	_label(head, title, "SectionTitle")
	_spacer(head)
	var hint := _label(box, "", "Hint"); hint.clip_text = true; hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; hint.mouse_filter = Control.MOUSE_FILTER_PASS; hint.visible = false
	var grid := GridContainer.new(); grid.columns = 1; grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 32); grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid); _grids.append(grid)
	pages.append(box)
	return {"box": box, "head": head, "hint": hint, "grid": grid}

func _set_hint(hint: Label, text: String, tooltip: String = "") -> void:
	hint.text = text; hint.visible = not text.is_empty(); hint.tooltip_text = tooltip if not tooltip.is_empty() else text

func _head_option(page: Dictionary, caption: String, option: OptionButton) -> void:
	if not caption.is_empty(): _label(page.head, caption, "Muted")
	page.head.add_child(option)
	_locked_controls.append(option)

func show_section(index: int) -> void:
	index = clampi(index, 0, pages.size() - 1)
	for i in range(pages.size()): pages[i].visible = i == index
	if nav != null and nav.current != index: nav.select(index, false)
	if editor_scroll != null: editor_scroll.scroll_vertical = 0
	_layout_editor()

func _row(grid: Control, title: String, tooltip: String = "") -> HBoxContainer:
	var row := HBoxContainer.new(); row.size_flags_horizontal = Control.SIZE_EXPAND_FILL; grid.add_child(row)
	var label := _label(row, title, ""); label.custom_minimum_size.x = LABEL_W; label.clip_text = true
	label.tooltip_text = tooltip; label.mouse_filter = Control.MOUSE_FILTER_PASS
	return row

func _unit(row: Control, text: String) -> void:
	_fixed(_label(row, text, "Unit"), 50, HORIZONTAL_ALIGNMENT_LEFT)

func _slider_spin(row: Control, minimum: float, maximum: float, step: float, value: float, logarithmic: bool) -> SpinBox:
	var low: float = minimum if minimum > 0.0 else 0.5
	var slider := HSlider.new(); slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL; slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size.x = 60
	slider.min_value = log(low) / log(10.0) if logarithmic else minimum
	slider.max_value = log(maximum) / log(10.0) if logarithmic else maximum
	slider.step = 0.001 if logarithmic else step
	row.add_child(slider)
	var spin := SpinBox.new(); spin.min_value = minimum; spin.max_value = maximum; spin.step = step; spin.value = value
	spin.custom_minimum_size.x = 96; spin.update_on_text_changed = false; spin.select_all_on_focus = true
	spin.get_line_edit().alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(spin)
	slider.value = log(maxf(value, 1e-30)) / log(10.0) if logarithmic else value
	spin.set_meta("slider", slider); spin.set_meta("logarithmic", logarithmic); spin.set_meta("row", row)
	slider.value_changed.connect(func(v: float): spin.value = pow(10.0, v) if logarithmic else v)
	spin.value_changed.connect(func(v: float): slider.set_value_no_signal(log(maxf(v, 1e-30)) / log(10.0) if logarithmic else v))
	return spin

func _number(grid: Control, title: String, key: String, minimum: float, maximum: float, step: float, value: float, factor: float, logarithmic: bool, live_apply: bool, unit: String, tooltip: String = "") -> SpinBox:
	var row := _row(grid, title, tooltip)
	var spin := _slider_spin(row, minimum, maximum, step, value, logarithmic)
	_unit(row, unit)
	spin.set_meta("factor", factor)
	inputs[key] = spin
	spin.value_changed.connect(func(v: float):
		if not _sync: set_parameter(key, v * factor, live_apply))
	return spin

func _plain_number(grid: Control, title: String, minimum: float, maximum: float, step: float, value: float, unit: String, tooltip: String = "") -> SpinBox:
	var row := _row(grid, title, tooltip)
	var spin := _slider_spin(row, minimum, maximum, step, value, true)
	_unit(row, unit)
	_locked_controls.append(spin)
	return spin

func _check(grid: Control, text: String, pressed: bool, tooltip: String = "") -> CheckBox:
	var check := CheckBox.new(); check.text = text; check.button_pressed = pressed; check.tooltip_text = tooltip
	grid.add_child(check)
	return check

func _build_inputs() -> void:
	# --- 행성
	var planet := _page("행성")
	planet_option = OptionButton.new()
	for item in ["지구 · 1 AU", "화성 · 1.52 AU", "금성 · 0.72 AU", "사용자 정의"]: planet_option.add_item(item)
	planet_option.tooltip_text = "지구는 고유 자기장을 켜고 화성·금성은 끕니다. 위성 거리의 Rp 값은 유지되고 실제 거리는 새 반지름에 맞춰집니다."
	planet_option.item_selected.connect(select_planet)
	_head_option(planet, "", planet_option)
	var custom_tip := "사용자 정의 행성에서만 편집할 수 있습니다."
	_number(planet.grid, "반지름", "radius_m", 1, 1000000, 1, config.radius_m / 1000, 1000, true, false, "km", custom_tip)
	_number(planet.grid, "질량", "mass_kg", 1e-9, 1e6, 0.000001, config.mass_kg / 1e24, 1e24, true, false, "10²⁴ kg", custom_tip)
	_number(planet.grid, "태양 거리", "distance_au", 0.1, 100, 0.001, config.distance_au, 1.0, false, false, "AU", custom_tip)
	# --- 태양풍
	var wind := _page("태양풍")
	wind_option = OptionButton.new()
	for level in LEVELS: wind_option.add_item(_level_label(level))
	wind_option.add_item("사용자 설정")
	var peak := Omni.peak(Omni.valid_rows())
	if not peak.is_empty():
		var extreme: float = Scaling.upstream(Config.wind_preset(Config.defaults(), "Extreme")).dynamic_pressure_pa
		wind_option.get_popup().set_item_tooltip(3, "극심함 동압은 2015-03-17 동압 최대의 약 %.1f배입니다." % (extreme / Omni.dynamic_pressure(peak)))
	wind_option.item_selected.connect(func(index: int):
		if _sync or index >= LEVELS.size(): return
		if runner.recording_busy(): _message("기록 중에는 설정을 바꿀 수 없습니다."); _sync_inputs(); return
		if LEVELS[index] == "Storm2015":
			var event := Omni.apply_row(config, Omni.peak(Omni.valid_rows()))
			if event.has("error"): _message(event.error, "error"); _sync_inputs(); return
			config = event.config; config["omni_utc_s"] = event.utc_s
		else: config = Config.wind_preset(config, LEVELS[index]); config.erase("omni_utc_s")
		_sync_inputs(); _update_theory(); _debounce.start())
	_head_option(wind, "프리셋", wind_option)
	pressure_label = _label(wind.head, "", "Muted")
	_number(wind.grid, "속도", "speed_m_s", 10, 5000, 1, config.speed_m_s / 1000, 1000, false, false, "km/s")
	_number(wind.grid, "밀도", "density_1au_m3", 0.01, 1000, 0.01, config.density_1au_m3 / 1e6, 1e6, false, false, "cm⁻³")
	_number(wind.grid, "이온 온도", "temperature_1au_k", 100, 1e7, 100, config.temperature_1au_k, 1, true, false, "K")
	_number(wind.grid, "전자 온도", "electron_temperature_1au_k", 100, 1e7, 100, config.electron_temperature_1au_k, 1, true, false, "K")
	_number(wind.grid, "IMF 세기", "imf_1au_t", 0, 1000, 0.1, config.imf_1au_t / 1e-9, 1e-9, false, false, "nT")
	_number(wind.grid, "IMF 방향", "imf_angle_deg", -180, 180, 1, config.imf_angle_deg, 1, false, false, "°")
	_number(wind.grid, "IMF 면외각", "imf_elevation_deg", -90, 90, 1, config.imf_elevation_deg, 1, false, false, "°", "단면 밖으로 향하는 IMF 성분의 각도")
	# --- 위성
	var satellite := _page("위성")
	geometry_option = OptionButton.new()
	for geometry in ["Dipole", "Toroidal", "Multipole"]: geometry_option.add_item(Lang.text(geometry))
	geometry_option.item_selected.connect(func(index: int):
		if not _sync: set_parameter("geometry", ["Dipole", "Toroidal", "Multipole"][index], true))
	_head_option(satellite, "형상", geometry_option)
	preset = OptionButton.new()
	for text in ["근접 · 12 Rp", "정지궤도 · 6.6 Rp", "L1 · 약 235 Rp", "사용자"]: preset.add_item(text)
	preset.select(0); preset.tooltip_text = "위치 바로가기. 정지궤도는 정오 고정, L1은 지구에서만 사용합니다. 고르면 계산을 초기화합니다."
	preset.item_selected.connect(select_preset)
	_head_option(satellite, "위치", preset)
	_number(satellite.grid, "태양 방향 거리", "sat_distance_m", 2, 300, 0.01, 12, config.radius_m, true, true, "Rp")
	var moment_row := _row(satellite.grid, "자기 모멘트", "토로이드는 등가 모멘트 m = NI·πa². 예: 1e16, 8e22")
	moment_slider = HSlider.new(); moment_slider.min_value = 12; moment_slider.max_value = 25; moment_slider.step = 0.01
	moment_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL; moment_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER; moment_slider.custom_minimum_size.x = 60
	moment_row.add_child(moment_slider)
	moment_edit = LineEdit.new(); moment_edit.custom_minimum_size.x = 96; moment_edit.alignment = HORIZONTAL_ALIGNMENT_RIGHT; moment_edit.select_all_on_focus = true
	moment_row.add_child(moment_edit)
	_unit(moment_row, "A·m²")
	moment_slider.value_changed.connect(func(v: float):
		if not _sync: set_parameter("sat_moment_am2", pow(10.0, v), true); _sync_moment())
	moment_edit.text_submitted.connect(_moment_input)
	moment_edit.focus_exited.connect(func(): _moment_input(moment_edit.text))
	_locked_controls.append(moment_slider); _locked_controls.append(moment_edit)
	_number(satellite.grid, "축 방향", "sat_angle_deg", -180, 180, 1, config.sat_angle_deg, 1, false, true, "°")
	_number(satellite.grid, "위성 반지름", "sat_radius_m", 1, 5000, 1, config.sat_radius_m / 1000, 1000, true, true, "km")
	# --- 측정
	var gate := _page("측정")
	measurement_option = OptionButton.new(); measurement_option.add_item("위성 단독 측정면 · x=−1.1 Rp"); measurement_option.add_item("행성 원반 · x=−1.05 Rp, ±1 Rp")
	measurement_option.item_selected.connect(func(index: int):
		if not _sync: set_parameter("measurement_kind", ["gate", "planet_disk"][index]))
	_head_option(gate, "보호 대상", measurement_option)
	planet_warning = gate.hint
	_number(gate.grid, "측정면 반폭", "measurement_halfheight_r", 0.1, 30, 0.1, 2, 1.0, false, false, "Rp", "행성 원반을 고르면 1 Rp로 고정됩니다.")
	_number(gate.grid, "난수 seed", "seed", 0, 2147483647, 1, config.seed, 1.0, false, false, "")
	var field_check := _check(gate.grid, "행성 고유 자기장 포함", config.planet_field_enabled, "행성 쌍극자와 위성 장, IMF를 단순히 겹칩니다.")
	inputs.planet_field_enabled = field_check
	field_check.toggled.connect(func(value: bool):
		if not _sync: set_parameter("planet_field_enabled", value))
	# --- 주입 영역
	var box := _page("주입 영역")
	box_label = box.hint
	_head_option_button(box, "자동으로 되돌리기", reset_box_overrides, "모든 값을 0(자동)으로")
	var zero_tip := "0 = 자동. 반높이는 측정면 반폭보다 작아지지 않습니다."
	_number(box.grid, "반높이", "box_halfheight_override_r", 0, 1000, 0.5, 0, 1.0, false, false, "Rp", zero_tip)
	_number(box.grid, "상류 길이", "box_upstream_override_r", 0, 1000, 0.5, 0, 1.0, false, false, "Rp", "태양 쪽. 0 = 자동")
	_number(box.grid, "하류 길이", "box_downstream_override_r", 0, 1000, 0.5, 0, 1.0, false, false, "Rp", zero_tip)
	_number(box.grid, "추적 입자 수", "box_tracers_override", 0, 2000, 1, 0, 1.0, false, false, "개", zero_tip)
	# --- 표시
	var display := _page("표시")
	for pair in LAYERS:
		var check := _check(display.grid, pair[1], true)
		check.toggled.connect(func(value: bool): view.set_layer(pair[0], value); _nav_refresh())
	var theme_row := _row(display.grid, "화면 테마")
	theme_option = OptionButton.new(); theme_option.add_item("어두운 테마"); theme_option.add_item("밝은 테마"); theme_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	theme_option.tooltip_text = "시뮬레이션 화면은 두 테마에서 모두 어둡게 유지됩니다. 그래프 PNG는 항상 밝은 배경으로 저장됩니다."
	theme_row.add_child(theme_option)
	theme_option.item_selected.connect(func(index: int): set_dark(index == 0))
	# --- 기록 설정
	var record := _page("기록 설정")
	_set_hint(record.hint, "계산 시간(시뮬레이션 초) 기준 · 기록 중에는 잠김")
	record_duration = _plain_number(record.grid, "기록 시간", 0.5, 1000000, 0.5, 600, "s")
	record_interval = _plain_number(record.grid, "표본 간격", 0.5, 100000, 0.5, 5.0, "s", "계산 단계 dt의 배수여야 합니다.")
	record_warmup = _plain_number(record.grid, "준비 구간", 0, 1000000, 0.5, 400, "s", "태양풍이 도달할 때까지 기록 없이 계산하는 시간")
	record_fast = _check(record.grid, "고속 모드", false, "작업 스레드에서 네이티브 다단계 계산으로 실행합니다. 끝나기 전까지 화면의 입자는 갱신되지 않고 그래프만 진행됩니다.")
	_locked_controls.append(record_fast)
	for spin in [record_duration, record_interval, record_warmup]: spin.value_changed.connect(func(_v: float): _nav_refresh())
	record_fast.toggled.connect(func(_v: bool): _nav_refresh())
	# --- 파일
	var files := _page("파일")
	_set_hint(files.hint, "상단의 저장 · 불러오기도 이 경로를 사용합니다.")
	var path_row := _row(files.grid, "설정 파일")
	settings_path = LineEdit.new(); settings_path.text = IO.directory().path_join("shield-settings.json"); settings_path.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	path_row.add_child(settings_path)
	settings_path.text_changed.connect(func(_t: String): _nav_refresh())
	var file_row := HBoxContainer.new(); files.grid.add_child(file_row)
	_button(file_row, "설정 저장", save_settings)
	_button(file_row, "불러오기", load_settings)
	_button(file_row, "기록 내보내기", export_results)

func _head_option_button(page: Dictionary, text: String, action: Callable, tooltip: String) -> void:
	_button(page.head, text, action, "", tooltip)

# ---------- result tabs ----------

func _build_results(parent: Control) -> void:
	var panel := PanelContainer.new(); panel.custom_minimum_size.x = 330; panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL; panel.size_flags_stretch_ratio = 1.0
	parent.add_child(panel)
	tabs = TabContainer.new(); tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL; panel.add_child(tabs)
	_build_graph_tab()
	_build_compare_tab()
	_build_table_tab()
	_build_live_tab()
	_build_theory_tab()

func _tab(title: String) -> VBoxContainer:
	var box := VBoxContainer.new(); box.name = title; box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_child(box)
	return box

func _scroll(parent: Control) -> VBoxContainer:
	var scroll := ScrollContainer.new(); scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var box := VBoxContainer.new(); box.size_flags_horizontal = Control.SIZE_EXPAND_FILL; box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	return box

func _build_graph_tab() -> void:
	var tab := _tab("그래프")
	var top := HBoxContainer.new(); tab.add_child(top)
	channel_menu = MenuButton.new(); channel_menu.flat = false; channel_menu.tooltip_text = "그래프에 그릴 채널을 고릅니다 (여러 개 선택)"
	top.add_child(channel_menu)
	var popup := channel_menu.get_popup(); popup.hide_on_checkable_item_selection = false
	for i in range(Recorder.CHANNELS.size()):
		var item: Dictionary = Recorder.CHANNELS[i]
		popup.add_check_item("%s [%s]" % [item.label, _pretty_unit(item.unit) if item.unit != "1" else "개수"], i)
	popup.add_separator()
	popup.add_item("기본 채널", 1000); popup.add_item("모두 해제", 1001)
	popup.id_pressed.connect(_channel_menu_pressed)
	channel_chips = HFlowContainer.new(); channel_chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(channel_chips)
	var scroll := ScrollContainer.new(); scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL; scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tab.add_child(scroll)
	chart_box = VBoxContainer.new(); chart_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL; chart_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(chart_box)
	var bottom := HBoxContainer.new(); tab.add_child(bottom)
	_button(bottom, "내보내기 · CSV + JSON + PNG", export_results, "", "현재 기록은 CSV·JSON, 그래프는 밝은 배경 PNG로 저장")

func _channel_menu_pressed(id: int) -> void:
	if id == 1000: _channels = Recorder.DEFAULT_CHANNELS.duplicate()
	elif id == 1001: _channels = []
	elif id >= 0 and id < Recorder.CHANNELS.size():
		var key: String = Recorder.CHANNELS[id].key
		if key in _channels: _channels.erase(key)
		else: _channels.append(key)
	_channels_changed()

func set_channels(keys: Array) -> void:
	_channels = keys.duplicate()
	_channels_changed()

func selected_channels() -> Array:
	var keys: Array = []
	for item in Recorder.CHANNELS:
		if item.key in _channels: keys.append(item.key)
	return keys

func _channels_changed() -> void:
	if channel_menu == null: return
	var keys := selected_channels()
	var popup := channel_menu.get_popup()
	for i in range(Recorder.CHANNELS.size()): popup.set_item_checked(i, Recorder.CHANNELS[i].key in keys)
	channel_menu.text = "채널 ▾  %d" % keys.size()
	for child in channel_chips.get_children(): channel_chips.remove_child(child); child.queue_free()
	for key in keys:
		var chip := Button.new(); chip.theme_type_variation = "Chip"; chip.text = "%s  ✕" % Recorder.channel(key).label
		chip.tooltip_text = "%s · 클릭하면 제거" % Recorder.label_of(key)
		chip.pressed.connect(func(): _channel_menu_pressed(_channel_index(key)))
		channel_chips.add_child(chip)
	_graph_dirty = true
	_table_signature = []

func _channel_index(key: String) -> int:
	for i in range(Recorder.CHANNELS.size()):
		if Recorder.CHANNELS[i].key == key: return i
	return -1

func _build_compare_tab() -> void:
	var tab := _tab("비교")
	var row := HBoxContainer.new(); tab.add_child(row)
	_button(row, "기록 불러오기", func(): file_dialog.popup_centered_ratio(0.7), "", "내보낸 record-*.json을 겹쳐 봅니다")
	_button(row, "모두 지우기", clear_loaded)
	_button(row, "비교 PNG", export_compare_png, "", "비교 그래프를 밝은 배경 PNG로 저장")
	compare_status = _label(tab, "", "Warn"); compare_status.visible = false; compare_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	compare_empty = _label(tab, "불러온 기록이 없습니다. 내보낸 JSON을 불러와 현재 기록과 겹쳐 비교하세요.", "Hint", true)
	var scroll := ScrollContainer.new(); scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL; scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tab.add_child(scroll)
	compare_list = VBoxContainer.new(); compare_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	compare_list.add_theme_constant_override("separation", 12)
	scroll.add_child(compare_list)
	file_dialog = FileDialog.new(); file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES; file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.title = "기록 JSON 선택"; file_dialog.filters = PackedStringArray(["*.json ; 기록 JSON"]); file_dialog.current_dir = IO.directory()
	file_dialog.files_selected.connect(load_recordings)
	add_child(file_dialog)

func _build_table_tab() -> void:
	var tab := _tab("표")
	table_info = _label(tab, "기록 표본이 없습니다.", "Muted")
	table_tree = Tree.new(); table_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL; table_tree.hide_root = true; table_tree.select_mode = Tree.SELECT_ROW
	table_tree.column_titles_visible = true; table_tree.columns = 1
	tab.add_child(table_tree)

func _kv(parent: Control, rows: Array) -> Dictionary:
	var grid := GridContainer.new(); grid.columns = 3; grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("v_separation", 6); parent.add_child(grid)
	var values := {}
	for item in rows:
		var name := _label(grid, item[1], "Secondary"); name.size_flags_horizontal = Control.SIZE_EXPAND_FILL; name.clip_text = true
		values[item[0]] = _fixed(_label(grid, "—", ""), 104)
		_fixed(_label(grid, item[2], "Unit"), 62, HORIZONTAL_ALIGNMENT_LEFT)
	return values

func _build_live_tab() -> void:
	var box := _scroll(_tab("실시간"))
	var card := PanelContainer.new(); card.theme_type_variation = "Raised"; box.add_child(card)
	var inner := VBoxContainer.new(); card.add_child(inner)
	_label(inner, "측정 · 현재 상태", "Muted")
	live = _kv(inner, [["shield", "위성", ""], ["flux", "입자 플럭스 · 누적 평균", "m⁻²s⁻¹"], ["energy", "에너지 플럭스", "W/m²"], ["crossing", "통과 추적 입자", "개"], ["pressure", "동압", "nPa"], ["active", "활성 추적 입자", "개"], ["influence", "위성 영향 반경", "Rp"], ["overflow", "수치 한도 퇴역", "개"]])
	var warn := _label(inner, "", "Warn", true); warn.visible = false; live["warn"] = warn
	var card2 := PanelContainer.new(); card2.theme_type_variation = "Raised"; box.add_child(card2)
	var inner2 := VBoxContainer.new(); card2.add_child(inner2)
	_label(inner2, "관측점 · 화면을 클릭해 선택", "Muted")
	probe = _kv(inner2, [["pos", "위치 (x, y)", "Rp"], ["total", "|B| 합성", "nT"], ["planet", "행성", "nT"], ["satellite", "위성", "nT"], ["imf", "IMF", "nT"]])

func _build_theory_tab() -> void:
	var box := _scroll(_tab("이론"))
	regime_card = PanelContainer.new(); regime_card.theme_type_variation = "Raised"; box.add_child(regime_card)
	var applicability := VBoxContainer.new(); applicability.add_theme_constant_override("separation", 4); regime_card.add_child(applicability)
	_label(applicability, "물리 적용 범위", "Muted")
	regime_title = _label(applicability, "", "Title")
	regime_values = _label(applicability, "", "Secondary", true)
	regime_detail = _label(applicability, "", "Hint", true)
	_label(box, "Chapman–Ferraro 근사 · 압축 계수 2", "Muted")
	theory_chart = Chart.new(); theory_chart.log_x = true; theory_chart.log_y = true; theory_chart.x_title = "태양 방향 거리 · Rp"; theory_chart.y_title = "필요 모멘트 · A·m²"
	theory_chart.custom_minimum_size = Vector2(240, 250); box.add_child(theory_chart)
	var row := HBoxContainer.new(); box.add_child(row)
	_button(row, "PNG 저장", func(): _export_graph(theory_chart, "theory", true), "", "밝은 배경 PNG")
	_button(row, "데이터 CSV", func(): _export_graph(theory_chart, "theory", false))
	var card := PanelContainer.new(); card.theme_type_variation = "Raised"; box.add_child(card)
	var inner := VBoxContainer.new(); card.add_child(inner)
	_label(inner, "압력 균형 · (2B)²/(2µ₀) = P", "Muted")
	theory_values = _kv(inner, [["balance", "필요 원천장 B", "nT"], ["boundary", "압축 경계장 2B", "nT"], ["bubble", "현재 거품 반경", "Rp"], ["shadow", "그림자 길이", "Rp"], ["shadow_half", "행성의 그림자 반폭", "Rp"], ["required_radius", "보호 단면에 필요한 반경", "Rp"], ["required_moment", "필요 모멘트", "A·m²"], ["ratio", "지구 모멘트 대비", "배"], ["slope", "재충전 기울기 cₛ/U", ""]])
	var note := _label(inner, "이상적 토로이드는 코일 밖 B = 0입니다.", "Hint")
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL

func _export_graph(chart: Control, name: String, png: bool) -> void:
	var path := IO.directory().path_join(name + "-" + IO.stamp() + (".png" if png else ".csv"))
	var error := GraphExport.save_png(chart, path) if png else GraphExport.save_csv(chart, path)
	_message(error if not error.is_empty() else "그래프 저장: " + path, "error" if not error.is_empty() else "info")

# ---------- comparison with exported recordings ----------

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
	compare_status.text = "\n".join(messages)
	compare_status.visible = not messages.is_empty()
	if not messages.is_empty(): _message(messages[0], "warn")
	_compare_changed()
	return messages

func remove_loaded(index: int) -> void:
	if index < 0 or index >= loaded.size(): return
	loaded.remove_at(index)
	_compare_changed()

func clear_loaded() -> void:
	loaded.clear()
	compare_status.text = ""; compare_status.visible = false
	_compare_changed()

func _compare_changed() -> void:
	_graph_dirty = true
	if compare_list == null: return
	compare_empty.visible = loaded.is_empty()
	var index := 0
	for i in range(tabs.get_tab_count()):
		if tabs.get_child(i).name == "비교": index = i
	tabs.set_tab_title(index, "비교" if loaded.is_empty() else "비교 · %d" % loaded.size())
	for child in compare_list.get_children(): compare_list.remove_child(child); child.queue_free()
	for i in range(loaded.size()):
		var item: Dictionary = loaded[i]
		var card := VBoxContainer.new(); card.add_theme_constant_override("separation", 4); compare_list.add_child(card)
		var row := HBoxContainer.new(); card.add_child(row)
		var swatch := ColorRect.new(); swatch.color = LabTheme.adapt(item.color, not dark); swatch.custom_minimum_size = Vector2(12, 12); swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER; row.add_child(swatch)
		var name_edit := LineEdit.new(); name_edit.text = item.name; name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL; name_edit.tooltip_text = item.path; row.add_child(name_edit)
		name_edit.text_changed.connect(func(text: String): item.name = text if not text.strip_edges().is_empty() else item.path.get_file().get_basename(); _graph_dirty = true)
		_button(row, "✕", func(): remove_loaded(loaded.find(item)), "ToolButton", "이 기록 제거")
		var info := _label(card, Recorder.describe(item, config), "Hint", true)
		info.tooltip_text = "이름 칸을 고치면 범례가 바뀝니다."

func export_compare_png() -> void:
	var keys := selected_channels()
	var path := IO.directory().path_join("compare-" + IO.stamp() + ".png")
	var error: String = runner.recorder.save_png(path, keys if not keys.is_empty() else Recorder.DEFAULT_CHANNELS, loaded)
	_message(error if not error.is_empty() else "비교 그래프 저장: " + path, "error" if not error.is_empty() else "info")

# ---------- configuration ----------

func _moment_input(value: Variant) -> void:
	if _sync: return
	var text := str(value).strip_edges()
	var m := text.to_float()
	if not is_finite(m) or m <= 0.0:
		_sync_moment(); return
	m = clampf(m, 1e12, 1e25)
	if absf(m - config.sat_moment_am2) <= 1e-9 * m: _sync_moment(); return
	set_parameter("sat_moment_am2", m, true)
	_sync_moment()

static func moment_text(m: float) -> String:
	m = maxf(m, 1e-30)
	var power := floori(log(m) / log(10.0) + 1e-9)
	var mantissa := m / pow(10.0, power)
	if absf(mantissa - roundf(mantissa)) < 0.005: return "%de%d" % [int(roundf(mantissa)), power]
	return "%.2fe%d" % [mantissa, power]

func _sync_moment() -> void:
	var was_sync := _sync; _sync = true
	var m: float = maxf(config.sat_moment_am2, 1e12)
	moment_slider.set_value_no_signal(log(m) / log(10.0))
	moment_edit.text = moment_text(m)
	_sync = was_sync

func _set_row_enabled(spin: SpinBox, enabled: bool) -> void:
	spin.editable = enabled
	spin.get_meta("slider").editable = enabled
	spin.get_meta("row").modulate = Color(1, 1, 1, 1.0 if enabled else 0.45)

func _sync_inputs() -> void:
	_sync = true
	var busy: bool = runner != null and runner.recording_busy()
	inputs.sat_distance_m.set_meta("factor", config.radius_m)
	for key in inputs:
		var control: Control = inputs[key]
		if control is CheckBox:
			control.set_pressed_no_signal(config[key]); control.disabled = busy; continue
		var enabled := not busy
		if key in ["radius_m", "mass_kg", "distance_au"]: enabled = enabled and config.planet == "Custom"
		if key == "measurement_halfheight_r": enabled = enabled and config.measurement_kind != "planet_disk"
		_set_row_enabled(control, enabled)
		var value: float = config[key] / control.get_meta("factor", 1.0)
		control.set_value_no_signal(value)
		var slider: HSlider = control.get_meta("slider")
		slider.set_value_no_signal(log(maxf(value, 1e-30)) / log(10.0) if control.get_meta("logarithmic") else value)
	for option in [planet_option, wind_option, geometry_option, preset, measurement_option]: option.disabled = busy
	moment_slider.editable = not busy; moment_edit.editable = not busy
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
	_nav_refresh()

func set_parameter(key: String, value: Variant, live_apply: bool = false) -> void:
	if runner.recording_busy():
		_message("기록 중에는 설정을 바꿀 수 없습니다. 기록을 멈춘 뒤 바꾸세요.", "warn"); _sync_inputs(); return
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
	if not error.is_empty(): _message(error, "error"); _sync_inputs(); return
	if live_apply and runner.sim != null and _debounce.is_stopped():
		var patch := {key: candidate[key]}
		if key in ["sat_moment_am2", "sat_radius_m", "geometry"]: patch.sat_ampere_turns = candidate.sat_ampere_turns
		error = runner.apply_satellite(patch)
		if not error.is_empty(): _message(error, "error"); _sync_inputs(); return
		_message("위성 변경 적용 · 입자 유지, 새 측정 창 (영역이 넓어지면 과도 상태 포함)")
	else: _debounce.start()
	config = candidate
	_sync_inputs()
	if key in ["density_1au_m3", "speed_m_s", "temperature_1au_k", "imf_1au_t"]: wind_option.select(LEVELS.size())
	preset.select(3)
	_update_theory()

func reset_box_overrides() -> void:
	if runner.recording_busy(): _message("기록 중에는 설정을 바꿀 수 없습니다.", "warn"); return
	for key in ["box_halfheight_override_r", "box_upstream_override_r", "box_downstream_override_r", "box_tracers_override"]: config[key] = 0 if key == "box_tracers_override" else 0.0
	_sync_inputs(); _update_theory(); _debounce.start()
	_message("주입 영역을 자동값으로 되돌렸습니다.")

func select_planet(index: int) -> void:
	if runner.recording_busy():
		_message("기록 중에는 행성을 바꿀 수 없습니다.", "warn"); _sync_inputs(); return
	if _sync or index < 0 or index >= PLANET_CHOICES.size(): return
	var distance_rp: float = config.sat_distance_m / config.radius_m
	var candidate := Config.planet(config, PLANET_CHOICES[index])
	candidate.sat_distance_m = distance_rp * candidate.radius_m
	candidate.placement = "Fixed axis"; candidate.sat_y_m = 0.0; candidate.planet_field_enabled = candidate.planet == "Earth"
	if candidate.planet != "Earth": candidate.erase("omni_utc_s")
	var error := Config.validate(_prepared(candidate))
	if not error.is_empty(): _message(error, "error"); _sync_inputs(); return
	config = candidate
	_sync_inputs(); _update_theory(); _debounce.start()
	preset.select(3)

func _prepared(c: Dictionary) -> Dictionary:
	return LabConfig.prepare(c)

func select_preset(index: int) -> void:
	if _sync or index < 0 or index > 2: return
	if runner.recording_busy(): _message("기록 중에는 위치를 바꿀 수 없습니다.", "warn"); preset.select(3); return
	if index in [1, 2] and config.planet != "Earth": _message("정지궤도와 L1 바로가기는 지구에서만 사용합니다.", "warn"); preset.select(3); return
	config.sat_distance_m = [12.0 * config.radius_m, 42164000.0, 1.5e9][index]
	config.placement = "Fixed axis"; config.sat_y_m = 0.0
	_sync_inputs(); reset_simulation(); view.focus_all()
	preset.select(index)

func _update_switch_text() -> void:
	shield_switch.text = "위성 ON" if shield_switch.button_pressed else "위성 OFF"

func _shield_toggled(value: bool) -> void:
	if _sync: return
	var error: String = runner.set_shield(value)
	if not error.is_empty():
		_message(error, "warn")
		shield_switch.set_pressed_no_signal(config.shield_on)
		_update_switch_text()
		return
	config.shield_on = value
	_update_switch_text()
	_update_theory()
	_message("위성 %s · 시간과 입자는 그대로 이어집니다." % ("ON" if value else "OFF"))

func reset_simulation() -> void:
	if _debounce != null: _debounce.stop()
	if runner.recording_busy(): _message("기록 중에는 초기화할 수 없습니다. 먼저 기록을 멈추세요.", "warn"); return
	var was_playing: bool = runner.playing
	runner.set_playing(false)
	config = _prepared(config)
	var error: String = runner.configure(config)
	if not error.is_empty(): _message(error, "error"); return
	_error_active = false
	view.clear_trails()
	_update_theory(); _sync_inputs()
	runner.set_playing(was_playing)
	_sync_play_button()

func _sync_play_button() -> void:
	play_button.text = "‖ 정지" if runner.playing else "▶ 재생"

func toggle_play() -> void:
	if runner.fast_task_id >= 0: return
	if not _debounce.is_stopped(): reset_simulation()
	runner.set_playing(not runner.playing)
	_error_active = false
	_sync_play_button()

# ---------- theory, live values ----------

func _nav_refresh() -> void:
	if nav == null or config.is_empty() or record_duration == null or settings_path == null: return
	var planet_name: String = "사용자 정의" if config.planet == "Custom" else Lang.text(config.planet)
	nav.set_sub(0, "%s · %s AU" % [planet_name, _short(config.distance_au)])
	nav.set_sub(1, "%s · %s km/s" % [wind_option.get_item_text(wind_option.selected), _short(config.speed_m_s / 1000.0)])
	nav.set_sub(2, "%s · %s Rp · %s A·m²" % [Lang.text(config.geometry), _short(config.sat_distance_m / config.radius_m), moment_text(config.sat_moment_am2)])
	nav.set_sub(3, "원반 · ±1 Rp" if config.measurement_kind == "planet_disk" else "측정면 · ±%s Rp" % _short(config.measurement_halfheight_r))
	var manual := 0
	for key in ["box_halfheight_override_r", "box_upstream_override_r", "box_downstream_override_r", "box_tracers_override"]:
		if float(config.get(key, 0)) > 0.0: manual += 1
	if not _prepared_cache.is_empty():
		nav.set_sub(4, "%s · %s × %s Rp" % ["수동 %d개" % manual if manual > 0 else "자동", _short(_prepared_cache.domain_upstream_r + _prepared_cache.domain_downstream_r), _short(2.0 * _prepared_cache.domain_halfheight_r)])
	var layers := 0
	if view != null:
		for key in view.layers:
			if view.layers[key]: layers += 1
	nav.set_sub(5, "레이어 %d/%d · %s" % [layers, LAYERS.size(), "어두운 테마" if dark else "밝은 테마"])
	nav.set_sub(6, "%s s · 간격 %s s%s" % [_short(record_duration.value), _short(record_interval.value), " · 고속" if record_fast.button_pressed else ""])
	nav.set_sub(7, settings_path.text.get_file())

func _update_theory() -> void:
	if regime_title == null: return
	theory = Scaling.summary(config, config.measurement_halfheight_r * config.radius_m)
	var regime: Dictionary = theory.regime
	regime_title.text = regime.title
	regime_title.theme_type_variation = "Warn" if regime.id in ["fluid", "transition"] else "Title"
	regime_values.text = "시험 입자 %s · 이론 %s\n거품 %s km · dᵢ %s km · rɡ %s km" % [regime.particle, regime.theory, _fmt(theory.bubble_m / 1000), _fmt(regime.ion_inertial_m / 1000), _fmt(regime.boundary_gyroradius_m / 1000)]
	var detail: String = SHORT_REGIME.get(regime.id, SHORT_REGIME.none)
	if not config.planet_field_enabled: detail += "\n화성·금성의 전리층 유도 자기권은 제외되어 OFF 기준 노출이 실제보다 클 수 있습니다."
	regime_detail.text = detail
	regime_card.tooltip_text = regime.detail + "\n" + "\n".join(regime.notes)
	pressure_label.text = "동압 %s nPa · 총압 %s nPa" % [_fmt(theory.wind.dynamic_pressure_pa * 1e9), _fmt(theory.wind.total_pressure_pa * 1e9)]
	_set_hint(planet_warning, "행성 장 ON · 행성 쌍극자 + 위성 장 + IMF 중첩" if config.planet_field_enabled else "위성 단독 조건 · 행성 몸체의 흡수는 유지")
	var prepared := _prepared(config)
	_prepared_cache = prepared
	var auto_box := LabConfig.auto_box(prepared)
	_set_hint(box_label, "0 = 자동 · 현재 %s × %s Rp · 추적 입자 %d개" % [_fmt(prepared.domain_upstream_r + prepared.domain_downstream_r), _fmt(2.0 * prepared.domain_halfheight_r), prepared.tracers],
		"자동 주입 영역: 반높이 %s · 상류 %s · 하류 %s Rp\n영향 반경(자기압=동압): 행성 %s Rp · 위성 %s Rp\n현재 적용: %s × %s Rp · 추적 입자 %d개 (정상 상태 최대 약 %d개)" % [_fmt(auto_box.halfheight_r), _fmt(auto_box.upstream_r), _fmt(auto_box.downstream_r), _fmt(auto_box.planet_influence_r), _fmt(auto_box.satellite_influence_r), _fmt(prepared.domain_upstream_r + prepared.domain_downstream_r), _fmt(2.0 * prepared.domain_halfheight_r), prepared.tracers, LabConfig.population_bound(prepared)])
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
	var shadow: Dictionary = theory.shadow
	theory_values.balance.text = _fmt(theory.balance_field_t * 1e9)
	theory_values.boundary.text = _fmt(theory.boundary_field_t * 1e9)
	theory_values.bubble.text = _fmt(theory.bubble_m / config.radius_m)
	theory_values.shadow.text = _fmt(shadow.length_m / config.radius_m)
	theory_values.shadow_half.text = _fmt(shadow.half_width_at_planet_m / config.radius_m)
	theory_values.required_radius.text = _fmt(theory.required_radius_m / config.radius_m)
	theory_values.required_moment.text = _fmt(theory.required_moment)
	theory_values.ratio.text = _fmt(theory.earth_moment_ratio)
	theory_values.slope.text = "%.4f" % shadow.slope
	_nav_refresh()
	_update_probe()
	if not runner.frame.is_empty(): _published()

static func _short(value: float) -> String:
	if absf(value) >= 1e5: return Format.number(value, 3)
	var text := "%.2f" % value
	return text.rstrip("0").rstrip(".") if "." in text else text

static func _cell(value: float) -> String:
	return "—" if not is_finite(value) else Format.number(value)

static func _fmt(value: float) -> String:
	return Format.number(value)

static func _level_label(level: String) -> String:
	return "2015-03-17 최대" if level == "Storm2015" else Lang.text(level)

func _published() -> void:
	if view == null or runner.frame.is_empty(): return
	view.set_frame(runner.frame)
	_refresh_live()

func _refresh_live() -> void:
	if live.is_empty() or runner.frame.is_empty(): return
	var frame: Dictionary = runner.frame
	var row: Dictionary = frame.row
	time_label.text = "시간 %s s" % _fmt(frame.elapsed_s)
	time_label.tooltip_text = "태양 방출 기준 절대 시각: %.3f s" % frame.time_s
	particles_label.text = "입자 %d" % frame.points.size()
	live.shield.text = "ON" if frame.shield_on else "OFF"
	live.flux.text = _cell(row.particle_flux_m2_s)
	live.energy.text = _cell(row.energy_flux_w_m2)
	live.crossing.text = str(row.crossing_tracers)
	live.pressure.text = _fmt(row.dynamic_pressure_pa * 1e9)
	live.active.text = str(row.active_tracers)
	live.influence.text = _fmt(theory.get("influence", {}).get("satellite_m", NAN) / config.radius_m)
	live.overflow.text = str(int(frame.overflow_retired))
	var warn: Label = live.warn
	warn.visible = frame.overflow_retired > 0.05 * maxi(row.crossing_tracers, 1)
	warn.text = "주의: 수치 한도 퇴역이 측정 통과의 5%를 넘었습니다."

func _update_probe() -> void:
	if probe_label == null or view == null or probe.is_empty(): return
	var p: Dictionary = view.observation_values()
	if p.is_empty(): return
	probe_label.text = "관측점 (%s, %s) Rp · |B| %s nT" % [_fmt(p.x_r), _fmt(p.y_r), _fmt(p.total_t * 1e9)]
	probe_label.tooltip_text = "행성 %s · 위성 %s · IMF %s nT" % [_fmt(p.planet_t * 1e9), _fmt(p.satellite_t * 1e9), _fmt(p.imf_t * 1e9)]
	probe.pos.text = "%s, %s" % [_fmt(p.x_r), _fmt(p.y_r)]
	probe.total.text = _fmt(p.total_t * 1e9)
	probe.planet.text = _fmt(p.planet_t * 1e9)
	probe.satellite.text = _fmt(p.satellite_t * 1e9)
	probe.imf.text = _fmt(p.imf_t * 1e9)

# ---------- theme ----------

func set_dark(value: bool) -> void:
	dark = value
	theme = LabTheme.build(dark)
	theme_option.select(0 if dark else 1)
	theme_button.tooltip_text = "화면 테마 전환 · 지금: %s" % ("어두움" if dark else "밝음")
	_graph_dirty = true
	_compare_changed()
	_nav_refresh()
	_message("%s 테마로 바꿨습니다. 시뮬레이션 화면은 어둡게 유지됩니다." % ("어두운" if dark else "밝은"))

# ---------- recording ----------

func start_recording() -> void:
	if not _debounce.is_stopped(): reset_simulation()
	var error: String = runner.start_recording(record_duration.value, record_interval.value, record_warmup.value, record_fast.button_pressed)
	if not error.is_empty(): _message(error, "error"); return
	_error_active = false
	_sync_play_button()
	_graph_dirty = true
	_message("기록 시작 · %s 모드 · 간격 %s s · %s s" % ["고속" if record_fast.button_pressed else "실시간", _fmt(record_interval.value), _fmt(runner.recorder.duration_s)])

func stop_recording() -> void:
	runner.stop_recording()
	_sync_play_button()
	_message("기록을 중지했습니다. 지금까지의 표본은 내보낼 수 있습니다.")

func _recording_changed() -> void:
	if record_start_button == null: return
	var busy: bool = runner.recording_busy()
	record_stop_button.disabled = not busy
	for control in _locked_controls:
		if control is SpinBox:
			_set_row_enabled(control, not busy)
		elif control is HSlider or control is LineEdit: control.editable = not busy
		elif control is OptionButton or control is CheckBox: control.disabled = busy
	_sync_inputs()
	_update_record_ui()
	if not runner.playing: _sync_play_button()
	_graph_dirty = true
	var recorder = runner.recorder
	match recorder.state:
		"done": _message("기록 완료 · 표본 %d개 · %.1f s 걸림 (%s)" % [recorder.row_count(), recorder.wall_s, "고속" if recorder.fast else "실시간"])
		"cancelled": _message("기록 중지 · 표본 %d개" % recorder.row_count())
		"error": _message("기록 오류: " + recorder.error, "error")

func _update_record_ui() -> void:
	var recorder = runner.recorder
	var busy: bool = runner.recording_busy()
	record_progress.value = 100.0 * recorder.progress()
	record_progress.theme_type_variation = "RecProgress" if busy else ""
	record_start_button.theme_type_variation = "RecordActive" if busy else "RecordButton"
	record_start_button.disabled = busy
	match recorder.state:
		"warmup": record_start_button.text = "준비 구간…"
		"recording":
			var elapsed: float = maxf(float(recorder.row_count() - 1) * recorder.interval_s, 0.0)
			record_start_button.text = "● %7.1f / %.1f s" % [elapsed, recorder.duration_s]
		_: record_start_button.text = "● 기록"

func _message(message: String, kind: String = "info") -> void:
	if message_label == null: return
	message_label.text = message; message_label.tooltip_text = message
	message_label.theme_type_variation = {"error": "Danger", "warn": "Warn"}.get(kind, "StatusText")
	if kind == "error": _error_active = true

func _refresh_status() -> void:
	var recorder = runner.recorder
	var text := "대기"
	var color: Color = LabTheme.palette(dark).muted
	var p: Dictionary = LabTheme.palette(dark)
	if _error_active: text = "오류"; color = p.red
	elif runner.recording_busy():
		text = "준비 구간" if recorder.state == "warmup" else "기록 중 %d%%" % int(round(100.0 * recorder.progress())); color = p.red
	elif runner.playing: text = "실행 중"; color = p.accent
	elif recorder.state == "done": text = "완료"; color = p.text2
	elif recorder.state == "cancelled": text = "중지됨"; color = p.text2
	state_label.text = text
	state_dot.color = color

func _update_graph() -> void:
	var recorder = runner.recorder
	var rows: int = recorder.row_count()
	var event_count: int = recorder.events_copy().size()
	if not _graph_dirty and rows == _graph_rows and event_count == _graph_events: return
	_graph_dirty = false; _graph_rows = rows; _graph_events = event_count
	var keys := selected_channels()
	for key in charts.keys():
		if not key in keys:
			var gone: Node = charts[key].get_meta("panel")
			chart_box.remove_child(gone); gone.queue_free()
			charts.erase(key); chart_values.erase(key)
	var all_rows: Array = recorder.rows_since(0)
	var all_events: Array = recorder.events_copy()
	var markers := _ui_markers(all_events)
	for i in range(keys.size()):
		var key: String = keys[i]
		var color: Color = Recorder.COLORS[i % Recorder.COLORS.size()]
		if not charts.has(key): _make_chart_panel(key)
		var chart: Control = charts[key]
		chart.set_data(Recorder.compare_series(key, all_rows, loaded, color), markers)
		chart.get_meta("swatch").color = LabTheme.adapt(color, not dark)
		chart_box.move_child(chart.get_meta("panel"), i)
	if keys.is_empty() and chart_box.get_child_count() == 0: _label(chart_box, "채널을 선택하면 그래프가 표시됩니다.", "Hint", true)
	elif not keys.is_empty() and chart_box.get_child_count() > keys.size():
		for child in chart_box.get_children():
			if child is Label:
				chart_box.remove_child(child); child.queue_free()

## Satellite on/off markers of the current recording: accent for ON, muted for OFF; loaded recordings keep their colour.
func _ui_markers(events: Array) -> Array:
	var marks: Array = Recorder.compare_markers(events, loaded)
	var p: Dictionary = LabTheme.palette(dark)
	var mine: int = events.size()
	for i in range(mini(mine, marks.size())): marks[i]["color"] = p.accent if events[i].get("shield_on", true) else p.muted
	return marks

func _make_chart_panel(key: String) -> void:
	var panel := PanelContainer.new(); panel.theme_type_variation = "Plain"; panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chart_box.add_child(panel)
	var box := VBoxContainer.new(); box.add_theme_constant_override("separation", 4); panel.add_child(box)
	var head := HBoxContainer.new(); box.add_child(head)
	var swatch := ColorRect.new(); swatch.custom_minimum_size = Vector2(10, 10); swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER; head.add_child(swatch)
	var name := _label(head, Recorder.channel(key).label, "Secondary"); name.size_flags_horizontal = Control.SIZE_EXPAND_FILL; name.clip_text = true
	name.tooltip_text = Recorder.label_of(key); name.mouse_filter = Control.MOUSE_FILTER_PASS
	var value := _label(head, "—", "BigNumber"); _fixed(value, 120)
	_fixed(_label(head, _pretty_unit(Recorder.channel(key).unit), "Unit"), 52, HORIZONTAL_ALIGNMENT_LEFT)
	var chart: Control = Chart.new(); chart.compact = true; chart.x_title = "기록 경과 시간 · s"; chart.y_title = Recorder.label_of(key)
	chart.custom_minimum_size = Vector2(220, 110); chart.size_flags_vertical = Control.SIZE_EXPAND_FILL; chart.empty_text = "기록을 시작하면 표시됩니다"
	box.add_child(chart)
	chart.set_meta("panel", panel); chart.set_meta("swatch", swatch); chart.set_meta("value", value)
	charts[key] = chart
	chart_values[key] = value

func _update_readouts() -> void:
	var recorder = runner.recorder
	var n: int = recorder.row_count()
	var last: Array = recorder.rows_since(n - 1) if n > 0 else []
	for key in chart_values:
		var label: Label = chart_values[key]
		if last.is_empty(): label.text = "—"; continue
		var v: float = last[0].get(key, NAN)
		label.text = _cell(v)

func _update_table() -> void:
	var recorder = runner.recorder
	var keys := selected_channels()
	var signature: Array = [recorder.get_instance_id(), recorder.start_time_s, keys]
	var n: int = recorder.row_count()
	if signature != _table_signature or n < _table_shown:
		_table_signature = signature; _table_keys = keys
		table_tree.clear()
		table_tree.columns = 1 + keys.size()
		table_tree.set_column_title(0, "시간 · s")
		table_tree.set_column_expand(0, false); table_tree.set_column_custom_minimum_width(0, 74)
		for i in range(keys.size()):
			table_tree.set_column_title(i + 1, Recorder.channel(keys[i]).label)
			table_tree.set_column_title_tooltip_text(i + 1, Recorder.label_of(keys[i]))
			table_tree.set_column_expand(i + 1, true); table_tree.set_column_custom_minimum_width(i + 1, 112); table_tree.set_column_clip_content(i + 1, true)
		_table_root = table_tree.create_item()
		_table_shown = 0
	if n > _table_shown:
		var fresh: Array = recorder.rows_since(_table_shown)
		var item: TreeItem = null
		for row in fresh:
			item = table_tree.create_item(_table_root)
			item.set_text(0, "%.2f" % row.elapsed_s); item.set_text_alignment(0, HORIZONTAL_ALIGNMENT_RIGHT)
			for i in range(_table_keys.size()):
				item.set_text(i + 1, _cell(row.get(_table_keys[i], NAN))); item.set_text_alignment(i + 1, HORIZONTAL_ALIGNMENT_RIGHT)
		_table_shown = n
		while _table_root.get_child_count() > TABLE_ROWS_MAX: _table_root.get_first_child().free()
		if item != null and recorder.active(): table_tree.scroll_to_item(item)
	table_info.text = "표본 %d개 · 최신이 아래" % n if n > 0 else "기록 표본이 없습니다."

func table_row_count() -> int:
	return 0 if _table_root == null else _table_root.get_child_count()

func export_results() -> void:
	var keys := selected_channels()
	var result: Dictionary = runner.export_recording(keys if not keys.is_empty() else Recorder.DEFAULT_CHANNELS, loaded)
	if result.has("error"): _message(result.error, "error")
	else: _message("기록 저장: " + result.get("csv", "") + " (+ .json, .png)")

func save_settings() -> void:
	var error := IO.save_config(settings_path.text, _prepared(config))
	_message(error if not error.is_empty() else "설정 저장: " + settings_path.text, "error" if not error.is_empty() else "info")

func load_settings() -> void:
	var result := IO.load_config(settings_path.text)
	if result.has("error"): _message(result.error, "error"); return
	config = result.config
	config.sat_distance_m = Config.satellite_distance(config)
	config.placement = "Fixed axis"
	reset_simulation(); view.focus_all()
	_message("설정을 불러왔습니다: " + settings_path.text)

func _process(delta: float) -> void:
	if runner == null or backend_label == null: return
	_status_clock += delta
	if _status_clock < 0.25: return
	_status_clock = 0
	backend_label.text = str(runner.frame.get("backend", "준비 중"))
	backend_label.tooltip_text = backend_label.text
	perf_label.text = "%d fps · %.1f ms" % [Engine.get_frames_per_second(), runner.last_job_ms]
	_refresh_live()
	_update_record_ui()
	_refresh_status()
	_update_graph()
	_update_readouts()
	_update_table()
	if not runner.playing: _sync_play_button()
	if shield_switch.button_pressed != config.shield_on:
		shield_switch.set_pressed_no_signal(config.shield_on); _update_switch_text()

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or runner == null: return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit: return
	match event.keycode:
		KEY_SPACE: toggle_play()
		KEY_ESCAPE: runner.set_playing(false); _sync_play_button()
		KEY_R: view.focus_all()
		KEY_F: view.focus_planet()
		KEY_S: view.focus_satellite()
		KEY_Q: view.rotate_camera(-0.1)
		KEY_E: view.rotate_camera(0.1)
		_: return
	get_viewport().set_input_as_handled()
