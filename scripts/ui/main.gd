extends Control
const Config = preload("res://scripts/model/config.gd")
const Simulation = preload("res://scripts/controller/simulation.gd")
const IO = preload("res://scripts/controller/data_io.gd")
const Sweep = preload("res://scripts/controller/sweep.gd")
const View = preload("res://scripts/view/simulation_view.gd")
const SolarView = preload("res://scripts/view/solar_system_view.gd")
const Solar = preload("res://scripts/physics/solar_source.gd")
const Plot = preload("res://scripts/view/plot.gd")
const Heatmap = preload("res://scripts/view/heatmap.gd")
const EM = preload("res://scripts/physics/em.gd")
const Num = preload("res://scripts/model/number_format.gd")
const Lang = preload("res://scripts/ui/language.gd")
var sim := Simulation.new()
var sweep := Sweep.new()
var pending: Dictionary = {}
var inputs: Dictionary = {}
var telemetry_labels: Dictionary = {}
var view: Control
var solar_view: Control
var follow_arrival: bool = true
var rotation_buttons: Array[Button] = []
var plot: Control
var heatmap: Control
var status: Label
var clock_label: Label
var mode_label: Label
var sweep_label: Label
var record_button: Button
var timeline: HSlider
var dialog: FileDialog
var custom_editor: TextEdit
var comparison_label: Label
var environment_label: Label
var distances_input: LineEdit
var moments_input: LineEdit
var sweep_duration: SpinBox
var ui_sync: bool = false
var ui_elapsed: float = 0.0
var last_shown_error := ""
var load_kind := "config"
var custom_dirty: bool = false
var planet_options: OptionButton
var placement_options: OptionButton
var geometry_options: OptionButton
var species_options: OptionButton
var wind_options: OptionButton
var shield_check: CheckBox
var parameter_tabs: TabContainer
var parameter_root: Node
var left_panel: Control
var right_panel: Control
var help_dialog: AcceptDialog

func _ready() -> void:
	pending = sim.config.duplicate(true)
	make_theme()
	build_ui()
	sync_inputs()
	view.reset_view()
	solar_view.reset_view()
	if not Solar.enabled(sim.config):
		show_local_view(false)
	update_telemetry()
	initialize_camera.call_deferred()
	if "--check-mhd-package" in OS.get_cmdline_user_args():
		var check:=preload("res://scripts/controller/mhd_package_check.gd").new()
		add_child(check);check.run.call_deferred()
	# Optional dedicated offscreen screenshot route for reproducible visual review.
	if "--capture-ui" in OS.get_cmdline_user_args():
		capture_ui.call_deferred()

func initialize_camera() -> void:
	await get_tree().process_frame
	view.reset_view()

func make_theme() -> void:
	var t := Theme.new()
	t.default_font_size = 14
	t.default_font = Lang.font()
	for type in ["Label", "Button", "OptionButton", "CheckBox", "LineEdit", "TextEdit", "TabContainer"]:
		t.set_color("font_color", type, Color("d6e3ef"))
		t.set_color("font_unselected_color", type, Color("8d9fb2"))
		t.set_color("font_selected_color", type, Color("87dcf4"))
	for type in ["Button", "OptionButton", "CheckBox"]:
		for key in ["font_pressed_color", "font_hover_color", "font_hover_pressed_color", "font_focus_color"]:
			t.set_color(key, type, Color("a6e7f8"))
	for type in ["Button", "OptionButton", "LineEdit", "TextEdit"]:
		for state in ["normal", "hover", "pressed", "focus"]:
			var box := StyleBoxFlat.new()
			box.bg_color = Color("173349") if state == "pressed" else Color("14202e")
			box.border_color = Color("367b99") if state in ["hover", "focus"] else Color("27394b")
			box.set_border_width_all(1)
			box.set_corner_radius_all(5)
			box.content_margin_left = 9
			box.content_margin_right = 9
			box.content_margin_top = 6
			box.content_margin_bottom = 6
			t.set_stylebox(state, type, box)
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("101925")
	panel.border_color = Color("213446")
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(9)
	panel.content_margin_left = 14
	panel.content_margin_right = 14
	panel.content_margin_top = 12
	panel.content_margin_bottom = 12
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "PopupMenu", panel)
	t.set_color("font_color", "PopupMenu", Color("d6e3ef"))
	t.set_color("font_hover_color", "PopupMenu", Color("87dcf4"))
	t.set_stylebox("panel", "Panel", panel)
	t.set_stylebox("embedded_border", "Window", panel)
	t.set_color("title_color", "Window", Color("d6e3ef"))
	var tab_panel := panel.duplicate() as StyleBoxFlat
	tab_panel.set_border_width_all(0)
	tab_panel.content_margin_left = 3
	tab_panel.content_margin_right = 3
	t.set_stylebox("panel", "TabContainer", tab_panel)
	for state in ["tab_selected", "tab_unselected", "tab_hovered"]:
		var tab := StyleBoxFlat.new()
		tab.bg_color = Color("1a344a") if state == "tab_selected" else Color("101925")
		tab.content_margin_left = 7
		tab.content_margin_right = 7
		tab.content_margin_top = 9
		tab.content_margin_bottom = 9
		t.set_stylebox(state, "TabContainer", tab)
	t.set_constant("separation", "VBoxContainer", 7)
	t.set_constant("separation", "HBoxContainer", 7)
	theme = t

func label(parent: Node, text: String, font_size: int = 13, color: String = "263f55") -> Label:
	var n := Label.new()
	n.text = Lang.text(text)
	n.add_theme_font_size_override("font_size", maxi(12, font_size))
	var palette := {"263f55":"d6e3ef", "173d53":"ecf5ff", "17475d":"d8e8f8", "667f92":"8b9fb2", "6c8194":"8298ac", "75899a":"8198ae", "294c63":"d4e5f3", "119580":"70ddcc"}
	n.add_theme_color_override("font_color", Color(palette.get(color, color)))
	parent.add_child(n)
	return n

func note(parent: Node, text: String) -> Label:
	var n := label(parent, text, 11, "6c8194")
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return n

func button(parent: Node, text: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = Lang.text(text)
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func row(parent: Node) -> HBoxContainer:
	var n := HBoxContainer.new()
	parent.add_child(n)
	return n

func section(parent: Node, title: String, expanded: bool = false) -> VBoxContainer:
	if parent == parameter_root and parameter_tabs != null:
		var tab_body := VBoxContainer.new()
		tab_body.name = Lang.text(title)
		parameter_tabs.add_child(tab_body)
		return tab_body
	var wrapper := VBoxContainer.new()
	parent.add_child(wrapper)
	var heading := Button.new()
	heading.text = Lang.text(title) + "  ▾"
	heading.alignment = HORIZONTAL_ALIGNMENT_LEFT
	heading.toggle_mode = true
	heading.button_pressed = expanded
	wrapper.add_child(heading)
	var body := VBoxContainer.new()
	body.visible = expanded
	wrapper.add_child(body)
	heading.toggled.connect(func(on): body.visible = on)
	return body

func option(parent: Node, values: Array, callback: Callable) -> OptionButton:
	var n := OptionButton.new()
	for value in values:
		n.add_item(Lang.text(str(value)))
		n.set_item_metadata(n.item_count - 1, str(value))
	n.item_selected.connect(func(index): callback.call(n.get_item_metadata(index)))
	parent.add_child(n)
	return n

func numeric(parent: Node, key: String, title: String, unit: String, low: float, high: float, step_value: float, scale: float = 1.0, logarithmic: bool = false) -> SpinBox:
	parameter_caption(parent,key,title,unit)
	var r := row(parent)
	var slider := HSlider.new()
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size.x = 65
	slider.min_value = log(low) / log(10.0) if logarithmic else low
	slider.max_value = log(high) / log(10.0) if logarithmic else high
	slider.step = 0.01 if logarithmic else step_value
	r.add_child(slider)
	var spin := SpinBox.new()
	spin.custom_minimum_size.x = 155
	spin.min_value = low
	spin.max_value = high
	spin.step = step_value
	spin.suffix = unit
	spin.update_on_text_changed = false
	spin.value = pending[key] / scale
	r.add_child(spin)
	slider.value = log(maxf(spin.value, low)) / log(10.0) if logarithmic else spin.value
	slider.value_changed.connect(func(v):
		spin.value = pow(10.0, v) if logarithmic else v
	)
	spin.value_changed.connect(func(v):
		refresh_spin_text(spin)
		slider.set_value_no_signal(log(maxf(v, low)) / log(10.0) if logarithmic else v)
		if not ui_sync:
			pending[key] = v * scale
			if key in ["sat_radius_m", "sat_moment_am2"]:
				update_equivalent_field()
			if key in ["speed_m_s", "density_1au_m3", "temperature_1au_k", "imf_1au_t"]:
				update_wind_selection()
	)
	inputs[key] = {"spin": spin, "slider": slider, "scale": scale, "log": logarithmic, "low": low}
	return spin

func parameter_caption(parent: Node, _key: String, title: String, _unit: String) -> void:
	label(parent,title,12)

func scroll_panel(parent: Node, width: float) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = width
	parent.add_child(panel)
	if left_panel == null:
		left_panel = panel
	else:
		right_panel = panel
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	return body

func build_ui() -> void:
	var background := ColorRect.new()
	background.color = Color("080e16")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	add_child(margin)
	var root := VBoxContainer.new()
	margin.add_child(root)
	var header := row(root)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(titles)
	label(titles, "SOLAR WIND LAB", 23, "173d53")
	label(titles, "태양풍 · 자기권 · 인공 자기장 실험실", 12, "667f92")
	mode_label = label(header, "PAUSED", 12, "159c8b")
	button(header, "Save settings", save_settings)
	button(header, "Load settings", func(): open_file("config"))
	button(header, "Export CSV + JSON", export_data)
	button(header, "사용 안내", show_help)
	var content := row(root)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left := scroll_panel(content, 290)
	build_parameters(left)
	var middle := VBoxContainer.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(middle)
	var camera_bar := HFlowContainer.new()
	middle.add_child(camera_bar)
	button(camera_bar, "☰ 설정", func(): left_panel.visible = not left_panel.visible; view.invalidate())
	button(camera_bar, "태양·행성 전체", show_overview)
	button(camera_bar, "태양 확대", func(): show_overview(); solar_view.focus_sun())
	button(camera_bar, "자기권 관측", func(): show_local_view(false))
	button(camera_bar, "Planet", func(): show_local_view(true))
	button(camera_bar, "Satellite", func(): show_local_view(false); view.focus_satellite())
	rotation_buttons.append(button(camera_bar, "↶ 15°", func(): view.rotation_view -= PI / 12; view.invalidate()))
	rotation_buttons.append(button(camera_bar, "↷ 15°", func(): view.rotation_view += PI / 12; view.invalidate()))
	for rotation_button in rotation_buttons:
		rotation_button.hide()
	button(camera_bar, "관측 패널", func(): right_panel.visible = not right_panel.visible; view.invalidate())
	solar_view = SolarView.new()
	solar_view.sim = sim
	solar_view.inspect_planet.connect(func(): show_local_view(false))
	middle.add_child(solar_view)
	view = View.new()
	view.sim = sim
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_child(view)
	view.visible = false
	var layer_section := section(middle, "Visualization layers & field selection", false)
	var select_row := row(layer_section)
	label(select_row, "Field:", 12)
	option(select_row, ["Combined", "Planet", "Satellite"], func(value): view.field_layer = value; view.invalidate())
	var layer_grid := GridContainer.new()
	layer_grid.columns = 3
	layer_section.add_child(layer_grid)
	for key in view.layers:
		var check := CheckBox.new()
		check.text = Lang.text(key)
		check.button_pressed = view.layers[key]
		check.toggled.connect(func(value): view.layers[key] = value; view.invalidate())
		layer_grid.add_child(check)
	note(layer_section, "Field lines show the in-plane projection. Boundaries are analytical nose estimates with guide curves. Spectrum waves are educational graphics and never affect particle measurements.")
	var right := scroll_panel(content, 295)
	build_telemetry(right)
	var bottom := PanelContainer.new()
	root.add_child(bottom)
	var controls := VBoxContainer.new()
	bottom.add_child(controls)
	var transport := HFlowContainer.new()
	controls.add_child(transport)
	button(transport, "Play / Resume", play)
	button(transport, "Pause", func(): sim.running = false)
	button(transport, "Step", single_step)
	button(transport, "Reset", func(): apply_settings())
	label(transport, "Speed", 12)
	var speed := SpinBox.new()
	speed.min_value = 0.1
	speed.max_value = 10000
	speed.step = 0.1
	speed.value = sim.speed
	speed.suffix = "s/s"
	speed.custom_minimum_size.x = 120
	speed.value_changed.connect(func(value): sim.speed = value)
	transport.add_child(speed)
	label(transport, "전파 배율", 12)
	var transit_speed := SpinBox.new()
	transit_speed.min_value = 1
	transit_speed.max_value = 1e8
	transit_speed.step = 1
	transit_speed.value = sim.transit_speed
	transit_speed.suffix = "s/s"
	transit_speed.custom_minimum_size.x = 150
	transit_speed.value_changed.connect(func(value): sim.transit_speed = value)
	transport.add_child(transit_speed)
	record_button = button(transport, "Record", toggle_recording)
	clock_label = label(transport, "t = 0 s", 12)
	clock_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var recording_section := section(controls, "Recording & timeline", false)
	var recording_row := row(recording_section)
	button(recording_row, "Replay 15 FPS", replay)
	button(recording_row, "Save recording", save_recording)
	button(recording_row, "Load recording", func(): open_file("recording"))
	var timeline_row := row(recording_section)
	button(timeline_row, "◀ Frame", func(): sim.running = false; sim.seek(maxi(0, sim.replay_index - 1)))
	timeline = HSlider.new()
	timeline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	timeline.step = 1
	timeline.max_value = 1
	timeline.value_changed.connect(func(value):
		if not ui_sync and not sim.frames.is_empty():
			sim.running = false
			sim.seek(int(value))
	)
	timeline_row.add_child(timeline)
	button(timeline_row, "Frame ▶", func(): sim.running = false; sim.seek(sim.replay_index + 1))
	button(timeline_row, "Continue from frame", func(): sim.resume_from_replay(); set_status("Resumed live state at selected frame."))
	status = note(root, "Ready. Adjust settings, Apply & reset, then Play. Data exports are available from the top bar.")
	status.custom_minimum_size.y = 31
	dialog = FileDialog.new()
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.filters = PackedStringArray(["*.json ; JSON configuration / recording"])
	dialog.file_selected.connect(load_file)
	add_child(dialog)
	help_dialog = AcceptDialog.new()
	help_dialog.title = "Solar Wind Lab 사용 안내"
	help_dialog.dialog_text = "1. 설정을 적용하고 재생하면 태양 표면에서 태양풍 방출이 시작됩니다.\n2. ‘전파 배율’은 긴 태양–행성 비행 구간의 재생 속도입니다.\n3. 행성 주변 도착 시 자기권 입자 추적으로 전환합니다.\n4. ‘태양·행성 전체’ 또는 ‘자기권 관측’으로 시점을 전환합니다.\n5. 측정 결과는 데이터 내보내기로 CSV와 JSON에 저장합니다.\n\nSpace: 재생 / 일시정지    F: 행성 확대    R: 태양·행성 전체\n‘한 단계’: 전파 중에는 1시간, 국소 계산 중에는 설정한 dt만 진행합니다.\n\n전역 구간은 일정속도 방사형 전파 근사입니다.\n태양 코로나와 표면 모양은 시각 효과이며 MHD 계산이 아닙니다."
	add_child(help_dialog)

func show_help() -> void:
	help_dialog.popup_centered(Vector2i(620, 360))

func show_overview() -> void:
	view.visible = false
	for rotation_button in rotation_buttons:
		rotation_button.hide()
	solar_view.set_compact(false)
	solar_view.reset_view()
	follow_arrival = false

func show_local_view(closeup: bool = false) -> void:
	solar_view.set_compact(true)
	view.visible = true
	for rotation_button in rotation_buttons:
		rotation_button.show()
	if closeup:
		view.focus_planet()
	else:
		view.reset_view()
	follow_arrival = false

func build_parameters(parent: Node) -> void:
	label(parent, "SCENARIO", 14, "17475d")
	note(parent, "Parameter edits take effect together with Apply & reset. Both comparison branches restart from the same seed.")
	button(parent, "Apply & reset", apply_settings)
	parameter_root = parent
	parameter_tabs = TabContainer.new()
	parameter_tabs.use_hidden_tabs_for_min_size = false
	parameter_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(parameter_tabs)
	var p := section(parent, "Planetary environment", true)
	planet_options = option(p, Config.PLANETS.keys(), func(value):
		if not ui_sync:
			pending = Config.planet(pending, value)
			sync_inputs()
	)
	numeric(p, "radius_m", "Mean radius", "km", 1, 1000000, 0.1, 1000, true)
	numeric(p, "distance_au", "Sun–planet distance", "AU", 0.1, 100, 0.001, 1, true)
	numeric(p, "planet_b_t", "Equatorial dipole field", "µT", 0, 100000, 0.01, 1e-6)
	numeric(p, "planet_angle_deg", "Dipole angle in plane", "°", -180, 180, 0.1)
	environment_label = note(p, "")
	var advanced_p := section(p, "Advanced planet parameters")
	numeric(advanced_p, "mass_kg", "Mass", "10²⁴ kg", 1e-9, 1e6, 0.000001, 1e24, true)
	numeric(advanced_p, "planet_elevation_deg", "Dipole out-of-plane tilt", "°", -90, 90, 0.1)
	var w := section(parent, "Solar wind", true)
	label(w, "태양풍 시작 방식", 12)
	var source_options := option(w, ["Solar launch", "Local boundary"], func(value): pending.source_mode = value)
	inputs["source_mode"] = {"option": source_options}
	note(w, "기본값은 태양에서 방출합니다. 국소 정상 상태는 이전 실험 구성과의 호환을 위한 모드입니다.")
	wind_options = option(w, Config.WIND.keys() + ["Custom"], func(value):
		if value != "Custom":
			pending = Config.wind_preset(pending, value)
			sync_inputs()
	)
	numeric(w, "speed_m_s", "Bulk speed", "km/s", 1, 5000, 0.1, 1000)
	numeric(w, "density_1au_m3", "Ion density at 1 AU", "/cm³", 0.000001, 1e6, 0.0, 1e6, true)
	numeric(w, "temperature_1au_k", "Ion temperature at 1 AU", "K", 1, 1e8, 1, 1, true)
	numeric(w, "imf_1au_t", "IMF magnitude at 1 AU", "nT", 0, 100000, 0.1, 1e-9)
	numeric(w, "imf_angle_deg", "IMF angle in plane", "°", -180, 180, 1)
	var aw := section(w, "Advanced plasma properties")
	species_options = option(aw, ["Protons", "Electrons", "Both"], func(value): pending.species = value)
	numeric(aw, "wind_angle_deg", "Propagation angle", "°", -75, 75, 0.1)
	numeric(aw, "imf_elevation_deg", "IMF out-of-plane tilt", "°", -90, 90, 0.1)
	numeric(aw, "electron_temperature_1au_k", "Electron temperature at 1 AU", "K", 1, 1e7, 1, 1, true)
	numeric(aw, "ion_mass_kg", "Ion mass", "proton masses", 0.1, 100, 0.01, EM.MP)
	numeric(aw, "ion_charge_c", "Ion charge", "+e", 0.1, 30, 0.1, EM.QE)
	note(aw, "Electron integration resolves the true electron gyrofrequency and can require a much smaller dt. Both mode exports ion flux. No charge feedback is solved.")
	var s := section(parent, "Artificial magnetic satellite", true)
	shield_check = CheckBox.new()
	shield_check.text = "인공 자기장 켜기 · ON 분기 보기"
	shield_check.toggled.connect(func(value):
		if not ui_sync:
			pending.shield_on = value
			sim.config.shield_on = value
			sim.field_revision += 1
			view.invalidate()
	)
	s.add_child(shield_check)
	geometry_options = option(s, ["Dipole", "Toroidal", "Multipole", "Custom"], func(value): pending.geometry = value)
	placement_options = option(s, ["Fixed axis", "L1 region", "GEO orbit"], func(value): pending.placement = value)
	numeric(s, "sat_distance_m", "Sunward distance from center", "Mm", 0.001, 100000, 0.001, 1e6, true)
	numeric(s, "sat_radius_m", "Source radius / toroid major R", "km", 0.001, 1e6, 0.001, 1000, true)
	var moment_spin := numeric(s, "sat_moment_am2", "Dipole moment · 로그 슬라이더", "10¹⁶ A·m²", 1e-10, 1e14, 0, 1e16, true)
	moment_spin.min_value=0
	var field_strength := SpinBox.new()
	field_strength.min_value = 0
	field_strength.max_value = 1e12
	field_strength.step = 0.001
	field_strength.suffix = "µT"
	label(s, "Equivalent equatorial B at source radius", 12)
	s.add_child(field_strength)
	inputs["equivalent_b"] = {"spin": field_strength}
	field_strength.value_changed.connect(func(value):
		if not ui_sync:
			pending.sat_moment_am2 = value * 1e-6 * pow(pending.sat_radius_m, 3.0) * 4.0 * PI / EM.MU0
			var item: Dictionary = inputs.sat_moment_am2
			assign_spin(item.spin, pending.sat_moment_am2 / item.scale)
			item.slider.set_value_no_signal(log(maxf(pending.sat_moment_am2/item.scale,item.low))/log(10.0))
	)
	numeric(s, "sat_angle_deg", "Magnetic axis angle", "°", -180, 180, 0.1)
	var sa := section(s, "Advanced field geometry")
	numeric(sa, "sat_elevation_deg", "Axis out-of-plane tilt", "°", -90, 90, 0.1)
	numeric(sa, "sat_y_m", "Transverse position", "Mm", -100000, 100000, 0.01, 1e6)
	numeric(sa, "sat_ampere_turns", "Toroid NI", "10⁸ A·turns", -1e7, 1e7, 0.01, 1e8)
	numeric(sa, "orbit_phase_deg", "Initial GEO orbital phase", "°", -180, 180, 1)
	note(sa, "L1 is a fixed Sun–Earth regional placement. GEO moves on a circular orbit, beginning at the chosen phase. An ideal toroid has zero external field; its minor radius is 0.25 R. Multipole = two opposite separated dipoles.")
	custom_editor = TextEdit.new()
	custom_editor.custom_minimum_size.y = 150
	custom_editor.placeholder_text = '[{"x_m":0,"y_m":0,"radius_m":100000,"moment_am2":1e16,"angle_deg":90,"elevation_deg":0}]'
	custom_editor.text_changed.connect(func(): if not ui_sync: custom_dirty = true)
	sa.add_child(custom_editor)
	note(sa, "Custom: array of finite dipoles with offsets in meters relative to the satellite. Opposite moments and arbitrary orientations can be combined.")
	var storm := section(w, "태양풍 폭풍 · CME", true)
	var enabled := CheckBox.new()
	enabled.text = Lang.text("Enable propagating CME slab")
	enabled.toggled.connect(func(value): if not ui_sync: pending.storm_enabled = value)
	storm.add_child(enabled)
	inputs["storm_enabled"] = {"check": enabled}
	numeric(storm, "storm_start_s", "CME 방출 시작 시각", "s", 0, 1e9, 1)
	numeric(storm, "storm_duration_s", "Slab duration", "s", 0.01, 1e9, 1)
	numeric(storm, "storm_speed_m_s", "Front / disturbed bulk speed", "km/s", 1, 5000, 0.1, 1000)
	numeric(storm, "storm_density_factor", "Density enhancement", "×", 0.01, 100, 0.1)
	numeric(storm, "storm_b_factor", "IMF enhancement", "×", 0, 100, 0.1)
	numeric(storm, "storm_temperature_factor", "Temperature enhancement", "×", 0.01, 100, 0.1)
	numeric(storm, "storm_imf_angle_deg", "Disturbed IMF angle", "°", -180, 180, 1)
	note(storm, "태양 출발 모드에서는 태양 표면의 방출 시각입니다. 국소 경계 모드에서는 입구 경계의 방출 시각입니다. CME는 설정한 속도로 이동하는 유한한 플라스마 구간입니다.")
	var n := section(parent, "Numerics & measurement gate")
	numeric(n, "dt_s", "Physics time step", "s", 1e-8, 10, 0.00000001, 1, true)
	numeric(n, "gyro_limit_rad", "Maximum gyro angle/substep", "rad", 0.01, 0.5, 0.01)
	numeric(n, "max_substeps", "Substeps per particle/tick", "", 8, 8192, 1)
	numeric(n, "tracers", "Initial tracers per species", "", 16, 2000, 1)
	numeric(n, "seed", "Random seed", "", 0, 2147483647, 1)
	numeric(n, "measurement_x_r", "Measurement plane x", "Rp", -999, 999, 0.01)
	numeric(n, "measurement_halfheight_r", "Gate half-height", "Rp", 0.01, 1000, 0.01)
	numeric(n, "domain_upstream_r", "Upstream extent (minimum)", "Rp", 3, 1000, 0.1)
	numeric(n, "domain_downstream_r", "Downstream extent", "Rp", 2, 1000, 0.1)
	numeric(n, "domain_halfheight_r", "Domain half-height", "Rp", 3, 1000, 0.1)
	note(n, "Tracers carry physical weights per 1 m extrusion depth. Flux counts each tracer's first +x gate crossing. Increase samples and establish warm-up/convergence independently. Playback speed is a target and slows under numerical load.")

func build_telemetry(parent: Node) -> void:
	label(parent, "LIVE MEASUREMENTS", 14, "17475d")
	var detailed := section(parent, "Detailed telemetry", false)
	for pair in [["speed", "Wind speed"], ["density", "Ion density"], ["temperature", "Ion temperature"], ["pressure", "Dynamic pressure"], ["thermal", "Thermal pressure"], ["flux", "Cumulative particle flux"], ["energy", "Cumulative energy flux"], ["crossings", "Gate crossings OFF / ON"], ["deflection", "Mean crossing deflection"], ["mp", "Magnetopause estimate"], ["shock", "Bow shock estimate"], ["sat", "Satellite distance / moment"], ["numerics", "Time step / max gyro angle"]]:
		var target: Node = parent if pair[0] in ["pressure", "flux", "energy", "mp"] else detailed
		label(target, pair[1], 11, "75899a")
		telemetry_labels[pair[0]] = label(target, "—", 15, "294c63")
	var compare := section(parent, "Paired OFF / ON comparison", true)
	comparison_label = label(compare, "Waiting for baseline crossings", 13, "119580")
	comparison_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note(compare, "Relative reduction = (1 − ON/OFF) × 100%. N/A means zero baseline flux. This is local gate exposure, not planetary protection. Gray OFF overlay is available under visualization layers.")
	option(compare, ["Flux", "Pressure"], func(value): plot.metric = value; plot.queue_redraw())
	plot = Plot.new()
	plot.sim = sim
	compare.add_child(plot)
	var experiments := section(parent, "Automatic parameter sweep")
	note(experiments, "Dipole sweep · identical seed per cell. Distances in Rp, moments in 10¹⁶ A·m². Radius stays fixed; field strength follows the moment.")
	label(experiments, "Distances (comma separated)", 11)
	distances_input = LineEdit.new()
	distances_input.text = "3, 6, 9"
	experiments.add_child(distances_input)
	label(experiments, "Moments (comma separated)", 11)
	moments_input = LineEdit.new()
	moments_input.text = "0.1, 1, 10"
	experiments.add_child(moments_input)
	label(experiments, "Duration per cell", 11)
	sweep_duration = SpinBox.new()
	sweep_duration.min_value = 0.1
	sweep_duration.max_value = 1e6
	sweep_duration.value = 300
	sweep_duration.step = 0.1
	sweep_duration.suffix = "s"
	experiments.add_child(sweep_duration)
	var buttons := row(experiments)
	button(buttons, "Start", start_sweep)
	button(buttons, "Cancel", func(): sweep.active = false; sim.busy = false)
	button(buttons, "Export", func(): show_export(sweep.export_results()))
	sweep_label = note(experiments, "No sweep running")
	heatmap = Heatmap.new()
	heatmap.sweep = sweep
	experiments.add_child(heatmap)
	var help := section(parent, "Model & data notes")
	note(help, "Computed: prescribed E/B, Lorentz trajectories, weighted gate crossings and kinetic energy. Analytical: pressure-balance magnetopause and gasdynamic shock nose. Educational: spectrum waves. No MHD, reconnection, atmosphere, induced magnetosphere, or magnetic shielding of photons.")
	note(help, "The domain is open at its transverse edges and has x-plane injection only. Oblique flow and electron thermal escape are finite-domain tests. Use matched controls and convergence checks before interpreting data.")
	note(help, "Recording stores full paired states at up to 15 Hz of simulation time, at completed numerical steps. Replay uses 15 display FPS. Actual timestamps are preserved. Maximum 900 frames per recording.")
	button(help, "Open exports folder", func(): OS.shell_open(IO.directory()))
	button(help, "Open physics reference", func(): OS.shell_open(ProjectSettings.globalize_path("res://docs/PHYSICS.md")))

func refresh_spin_text(spin: SpinBox) -> void:
	# SpinBox defers its display update. Keep apply() from reading the previous
	# displayed value when a preset and Apply happen in the same frame.
	var text := JSON.stringify(spin.value, "", true, true)
	if not spin.prefix.is_empty():
		text = spin.prefix + " " + text
	if not spin.suffix.is_empty():
		text += " " + spin.suffix
	spin.get_line_edit().text = text

func assign_spin(spin: SpinBox, value: float) -> void:
	var previous_sync := ui_sync
	ui_sync = true
	spin.value = value
	refresh_spin_text(spin)
	ui_sync = previous_sync

func update_equivalent_field() -> void:
	if inputs.has("equivalent_b"):
		assign_spin(inputs.equivalent_b.spin, EM.MU0 / (4.0 * PI) * pending.sat_moment_am2 / pow(pending.sat_radius_m, 3.0) * 1e6)

func sync_inputs() -> void:
	ui_sync = true
	for key in inputs:
		var item: Dictionary = inputs[key]
		if item.has("option"):
			for i in range(item.option.item_count):
				if item.option.get_item_metadata(i) == pending[key]:
					item.option.select(i)
		elif key == "equivalent_b":
			assign_spin(item.spin, EM.MU0 / (4.0 * PI) * pending.sat_moment_am2 / pow(pending.sat_radius_m, 3.0) * 1e6)
		elif item.has("check"):
			item.check.set_pressed_no_signal(pending[key])
		else:
			var v: float = pending[key] / item.scale
			assign_spin(item.spin, v)
			item.slider.set_value_no_signal(log(maxf(v, item.low)) / log(10.0) if item.log else v)
	for pair in [[planet_options, "planet"], [placement_options, "placement"], [geometry_options, "geometry"], [species_options, "species"]]:
		if pair[0] != null:
			for i in range(pair[0].item_count):
				if pair[0].get_item_metadata(i) == pending[pair[1]]:
					pair[0].select(i)
	if shield_check != null:
		shield_check.set_pressed_no_signal(pending.shield_on)
	update_wind_selection()
	if custom_editor != null and not custom_dirty:
		custom_editor.text = JSON.stringify(pending.custom_sources, "\t")
	if environment_label != null:
		environment_label.text = Config.PLANETS.get(pending.planet, [0, 0, 0, 0, 0, "Custom planet"])[5] + ". Wind: n ∝ r⁻², T ∝ r⁻⁰·⁷; IMF radial r⁻² / transverse r⁻¹."
	ui_sync = false

func update_wind_selection() -> void:
	if wind_options == null:
		return
	var selected := "Custom"
	var keys := ["density_1au_m3", "speed_m_s", "temperature_1au_k", "imf_1au_t"]
	for preset_name in Config.WIND:
		var matches := true
		for i in range(keys.size()):
			var expected: float = Config.WIND[preset_name][i]
			matches = matches and absf(pending[keys[i]] - expected) <= maxf(absf(expected) * 1e-10, 1e-30)
		if matches:
			selected = preset_name
	for i in range(wind_options.item_count):
		if wind_options.get_item_metadata(i) == selected:
			wind_options.select(i)

func collect_pending() -> String:
	# A focused numerical input may still contain an unsubmitted edit.
	for key in inputs:
		if key != "equivalent_b" and inputs[key].has("spin"):
			inputs[key].spin.apply()
	var parsed := JSON.new()
	if parsed.parse(custom_editor.text) != OK or not parsed.data is Array:
		return "Custom sources must be a valid JSON array, even when another geometry is selected."
	pending.custom_sources = parsed.data
	custom_dirty = false
	return Config.validate(pending)

func apply_settings() -> void:
	if sweep.active:
		set_status("Cancel the active sweep before resetting the main experiment.", true)
		return
	var error := collect_pending()
	if not error.is_empty():
		set_status(error, true)
		return
	sim.reset(pending)
	follow_arrival = true
	view.visible = false
	solar_view.set_compact(false)
	solar_view.reset_view()
	if not Solar.enabled(sim.config):
		show_local_view(false)
	view.trails.clear()
	view.invalidate()
	last_shown_error = ""
	set_status("Settings applied. Both branches reset with seed %d." % int(pending.seed))
	update_telemetry()

func play() -> void:
	if sweep.active:
		set_status("The sweep owns the compute budget. Cancel it to run the main experiment.")
		return
	sim.running = true

func single_step() -> void:
	sim.running = false
	if sweep.active:
		return
	if sim.replay_index >= 0:
		sim.seek(sim.replay_index + 1)
	else:
		if sim.in_transit():
			sim.advance_transit(sim.on.time_s + 3600.0)
		else:
			sim.step()
	update_telemetry()

func toggle_recording() -> void:
	if sim.recording:
		sim.recording = false
		set_status("Recording stopped; save JSON or inspect the timeline.")
	else:
		if sim.replay_index >= 0:
			set_status("Continue from the selected frame before starting a new recording.")
			return
		sim.start_recording()
		set_status("Recording paired full states. Press Play to advance; 900-frame limit.")

func replay() -> void:
	if sim.frames.is_empty():
		set_status("Record a run or load a recording first.")
		return
	sim.seek(0)
	sim.running = true

func save_recording() -> void:
	var path := IO.directory().path_join("recording-" + IO.stamp() + ".json")
	var error := IO.save_recording(path, sim)
	set_status(error if not error.is_empty() else "Recording saved: " + path, not error.is_empty())

func save_settings() -> void:
	var error := collect_pending()
	if not error.is_empty():
		set_status(error, true)
		return
	var path := IO.directory().path_join("settings-" + IO.stamp() + ".json")
	error = IO.save_config(path, pending)
	set_status(error if not error.is_empty() else "Settings saved: " + path, not error.is_empty())

func open_file(kind: String) -> void:
	load_kind = kind
	dialog.current_dir = IO.directory()
	dialog.popup_centered_ratio(0.65)

func load_file(path: String) -> void:
	if sweep.active:
		set_status("Cancel the sweep before loading a file.", true)
		return
	if load_kind == "config":
		var data := IO.load_config(path)
		if data.has("error"):
			set_status(data.error, true)
			return
		pending = data.config
		custom_dirty = false
		sync_inputs()
		apply_settings()
	else:
		var data := IO.load_recording(path)
		if data.has("error"):
			set_status(data.error, true)
			return
		pending = data.config
		custom_dirty = false
		sim.reset(pending)
		sim.record_origin = data.origin
		sim.record_initial_step = int(data.origin_step)
		sim.frames = data.frames
		sim.history = data.frames.map(func(frame): return frame.telemetry)
		sim.seek(0)
		if Solar.enabled(sim.config) and sim.on.time_s < Solar.first_arrival(sim.config, sim.on.fields.domain().xmin):
			show_overview()
			follow_arrival = true
		else:
			show_local_view(false)
		sync_inputs()
		view.invalidate()
		set_status("Recording loaded. Use Replay or frame controls; Continue from frame resumes numerical integration.")

func export_data() -> void:
	show_export(IO.export_run(sim))

func show_export(result: Dictionary) -> void:
	if result.has("error"):
		set_status(result.error, true)
	else:
		set_status("Exported CSV + JSON: " + result.csv)

func list_values(text: String, scale: float) -> Array:
	var out: Array = []
	for value in text.split(","):
		if not value.strip_edges().is_valid_float() or not is_finite(value.to_float()) or value.to_float() <= 0:
			return []
		out.append(value.to_float() * scale)
	return out

func start_sweep() -> void:
	var error := collect_pending()
	if not error.is_empty():
		set_status(error, true)
		return
	var ds := list_values(distances_input.text, pending.radius_m)
	var ms := list_values(moments_input.text, 1e16)
	if ds.is_empty() or ms.is_empty() or ds.size() * ms.size() > 100:
		set_status("Sweep needs positive comma-separated numbers and at most 100 cells.", true)
		return
	sim.running = false
	sim.busy = true
	sweep.start(pending, ds, ms, sweep_duration.value)
	sim.busy = sweep.active
	set_status("Sweep running with full numerical integration. You can cancel and export partial results.")

func set_status(message: String, error: bool = false) -> void:
	status.text = Lang.text(message)
	status.add_theme_color_override("font_color", Color("ffb29d") if error else Color("8da7bc"))

func fmt(value: float, unit: String, factor: float = 1.0) -> String:
	return "N/A" if not is_finite(value) else "%s %s" % [Num.number(value * factor), unit]

func update_telemetry() -> void:
	var engine: RefCounted = sim.on if sim.config.shield_on else sim.off
	var t: Dictionary = engine.telemetry()
	telemetry_labels.speed.text = fmt(t.speed_m_s, "km/s", 1e-3)
	telemetry_labels.density.text = fmt(t.density_m3, "/cm³", 1e-6)
	telemetry_labels.temperature.text = fmt(t.temperature_k, "K")
	telemetry_labels.pressure.text = fmt(t.dynamic_pressure_pa, "nPa", 1e9)
	telemetry_labels.thermal.text = fmt(t.thermal_pressure_pa, "nPa", 1e9)
	telemetry_labels.flux.text = fmt(t.particle_flux_m2_s, "/m²/s")
	telemetry_labels.energy.text = fmt(t.energy_flux_w_m2, "W/m²")
	telemetry_labels.crossings.text = "%d / %d (weighted flux above)" % [sim.off.measured_tracers, sim.on.measured_tracers]
	telemetry_labels.deflection.text = fmt(t.deflection_deg, "°")
	telemetry_labels.mp.text = fmt(t.magnetopause_m / sim.config.radius_m, "Rp · analytical")
	telemetry_labels.shock.text = fmt(t.bow_shock_m / sim.config.radius_m, "Rp · analytical")
	var sat: PackedFloat64Array = engine.fields.satellite_position(engine.time_s)
	telemetry_labels.sat.text = "%s Mm / %s A·m²" % [Num.number(EM.length(sat) / 1e6, 4), Num.number(sim.config.sat_moment_am2, 3)]
	telemetry_labels.numerics.text = "%s s / %s rad" % [Num.number(sim.config.dt_s), Num.number(t.max_gyro_angle_rad, 3)]
	var red: Dictionary = sim.reductions()
	comparison_label.text = "입자 플럭스 감소  %s\n에너지 플럭스 감소  %s" % [fmt(red.particle_pct, "%"), fmt(red.energy_pct, "%")]
	mode_label.text = Lang.text("REPLAY" if sim.replay_index >= 0 else ("RUNNING" if sim.running else "PAUSED"))
	clock_label.text = "t = %s   ·   %d 입자" % [solar_view.elapsed_text(engine.time_s), engine.particles.size()]
	if sim.in_transit():
		mode_label.text = "태양풍 전파 중" if sim.running else ("태양풍 방출 대기" if engine.time_s == 0.0 else "전파 일시정지")
	record_button.text = Lang.text("Stop recording" if sim.recording else "Record")
	ui_sync = true
	timeline.max_value = maxi(1, sim.frames.size() - 1)
	timeline.value = sim.replay_index if sim.replay_index >= 0 else sim.frames.size() - 1
	ui_sync = false
	if plot.is_visible_in_tree(): plot.queue_redraw()
	if heatmap.is_visible_in_tree(): heatmap.queue_redraw()
	if sweep.active:
		sweep_label.text = "조건 %d/%d · %s / %s s" % [sweep.index + 1, sweep.distances.size() * sweep.moments.size(), Num.number(sweep.sim.on.time_s - sweep.start_time_s, 3), Num.number(sweep.duration, 3)]
	elif not sweep.results.is_empty():
		sweep_label.text = "%d cells finished · %s" % [sweep.results.size(), "complete" if sweep.index == sweep.distances.size() * sweep.moments.size() else "partial"]
	if not sim.last_error.is_empty() and sim.last_error != last_shown_error:
		last_shown_error = sim.last_error
		set_status(sim.last_error, true)
	if not sweep.error.is_empty():
		set_status(sweep.error, true)

func _process(delta: float) -> void:
	if sweep.active:
		sweep.tick()
		sim.busy = sweep.active
	sim.tick(delta)
	solar_view.show_streams = view.layers["Particles"]
	if follow_arrival and Solar.enabled(sim.config) and sim.on.time_s >= Solar.first_arrival(sim.config,sim.on.fields.domain().xmin):
		show_local_view(false)
	ui_elapsed += delta
	if ui_elapsed >= 0.15:
		ui_elapsed = 0.0
		update_telemetry()

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if get_viewport().gui_get_focus_owner() is LineEdit or get_viewport().gui_get_focus_owner() is TextEdit:
		return
	if (dialog != null and dialog.visible) or (help_dialog != null and help_dialog.visible):
		return
	match event.keycode:
		KEY_SPACE:
			if sim.running:
				sim.running = false
			else:
				play()
		KEY_F:
			show_local_view(true)
		KEY_R:
			show_overview()
		KEY_ESCAPE:
			sim.running = false
		_:
			return
	get_viewport().set_input_as_handled()

func capture_ui() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if "--check-ui" in OS.get_cmdline_user_args():
		var checks: Array = []
		var focus_button := Button.new()
		focus_button.text = "Capture focus probe"
		add_child(focus_button)
		focus_button.grab_focus()
		var before_time: float = sim.on.time_s
		var event := InputEventKey.new()
		event.keycode = KEY_SPACE
		event.pressed = true
		get_viewport().push_input(event)
		checks.append({"name": "Space takes precedence over focused button without reset", "passed": sim.running and sim.on.time_s == before_time})
		sim.running = false
		sweep.active = true
		get_viewport().push_input(event)
		checks.append({"name": "Space respects active sweep playback guard", "passed": not sim.running})
		sweep.active = false
		focus_button.queue_free()
		inputs.speed_m_s.spin.value = 401.0
		checks.append({"name": "Manual wind edit selects Custom while preserving metadata", "passed": wind_options.get_item_metadata(wind_options.selected) == "Custom" and pending.speed_m_s == 401000.0})
		pending = sim.config.duplicate(true)
		sync_inputs()
		set_status("Ready. Adjust settings, Apply & reset, then Play. Data exports are available from the top bar.")
		var failed := checks.filter(func(item): return not item.passed).size()
		var report_path := ProjectSettings.globalize_path("res://docs/validation/redesign-ui-results.json")
		for argument in OS.get_cmdline_user_args():
			if argument.begins_with("--capture-path="):
				report_path = argument.trim_prefix("--capture-path=").get_base_dir().path_join("redesign-ui-results.json")
		IO.write_json(report_path, {"passed": checks.size() - failed, "failed": failed, "checks": checks})
		if failed > 0:
			push_error("Redesign UI regression failed")
			get_tree().quit(1)
			return
		await get_tree().process_frame
		await get_tree().process_frame
	var image := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/validation"))
	var capture_path := ProjectSettings.globalize_path("res://docs/validation/interface.png")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-path="):
			capture_path = argument.trim_prefix("--capture-path=")
	image.save_png(capture_path)
	if "--capture-sun" in OS.get_cmdline_user_args() and sim.in_transit():
		sim.advance_transit(sim.next_source_event() * 0.52)
		await get_tree().process_frame
		await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(capture_path.get_base_dir().path_join("solar-wind-flight.png"))
	show_local_view(true)
	await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(capture_path.get_base_dir().path_join("planet-closeup.png"))
	get_tree().quit()
