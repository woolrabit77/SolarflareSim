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
const Prefs = preload("res://scripts/shield/prefs.gd")
const Commands = preload("res://scripts/shield/commands.gd")
const UndoStack = preload("res://scripts/shield/undo_stack.gd")
const ChannelDocs = preload("res://scripts/shield/channel_docs.gd")
const Banner = preload("res://scripts/shield/lab_banner.gd")
const HelpDialog = preload("res://scripts/shield/help_dialog.gd")
const ChannelPicker = preload("res://scripts/shield/channel_picker.gd")
const Experiments = preload("res://scripts/shield/experiments.gd")
const ResultSummary = preload("res://scripts/shield/result_summary.gd")
const ScheduleEditor = preload("res://scripts/shield/schedule_editor.gd")
const SafeIO = preload("res://scripts/shield/safe_io.gd")
const ShieldEffect = preload("res://scripts/shield/shield_effect.gd")
const LEVELS := ["Quiet", "Moderate", "Severe", "Extreme", "Storm2015"]
const PLANET_CHOICES := ["Earth", "Mars", "Venus", "Custom"]
const COLORS := [Color("65d2df"), Color("8fabef"), Color("e9b978"), Color("f58f9b"), Color("b3a0ef")]
const SECTIONS := ["행성", "태양풍", "위성", "측정", "주입 영역", "표시", "기록 설정", "파일"]
const GROUPS := ["planet", "wind", "satellite", "gate", "box", "display", "record"] # the first seven pages have a "기본값" button
const LAYERS := [["map", "자기장 세기 log|B|"], ["lines", "자기력선"], ["particles", "입자"], ["tails", "궤적 꼬리"], ["impacts", "표면 충돌점"], ["gate", "측정면"], ["box", "주입 영역 경계"], ["grid", "좌표 격자"], ["axis", "태양–행성 축"], ["legend", "범례 · 축척 막대"]]
const LABEL_W := 112
const TABLE_ROWS_MAX := 5000
## The layout is designed for this logical window size; the UI scale is limited so that a window never gets smaller.
const MIN_LOGICAL := Vector2(920, 560)
const MIN_WINDOW := Vector2i(1100, 700)
const SCALE_CHOICES := [1.0, 1.25, 1.5, 2.0]
const SHORT_REGIME := {"fluid": "시험 입자보다 압력 균형 이론이 더 믿을 만합니다.", "kinetic": "전자와 이온이 분리되며 생기는 전기장이 계산에 빠져 있습니다.", "transition": "정확한 값이 아니라 대략적인 범위로만 해석하세요.", "none": "이상적인 외부 자기장 가정이 맞는지 확인하세요."}
signal asked(title: String)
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
var ui_scale_option: OptionButton
var shield_switch: Button
var play_button: Button
var reset_button: Button
var undo_button: Button
var redo_button: Button
var export_button: Button
var menu_button: MenuButton
var speed_slider: HSlider
var speed_spin: SpinBox
var theme_button: Button
var state_label: Label
var state_dot: ColorRect
var message_label: Label
var time_label: Label
var particles_label: Label
var backend_label: Label
var perf_label: Label
var status_progress: ProgressBar
var pressure_label: Label
var planet_warning: Label
var regime_title: Label
var regime_values: Label
var regime_detail: Label
var regime_card: Control
var probe_label: Label
var box_label: Label
var scale_hint: Label
var theory_chart: Control
var moment_slider: HSlider
var moment_edit: LineEdit
var settings_path: LineEdit
var export_path: LineEdit
var tabs: TabContainer
var nav: Control
var nav_head: Control
var editor_scroll: ScrollContainer
var editor_stack: VBoxContainer
var pages: Array = []
var record_duration: SpinBox
var record_interval: SpinBox
var record_warmup: SpinBox
var record_fast: CheckBox
var record_runs: SpinBox
var record_smooth: SpinBox
var record_gate: SpinBox
var record_zones: Array = []
var record_recommend: Button
var record_recommend_hint: Label
var record_note: Label
var record_hint: Label
var record_purpose: OptionButton
var record_purpose_note: Label
## Export only the selected channels (false) or every channel (true) in CSV and JSON.
var include_all_channels: bool = false
var export_all_check: CheckBox
var export_all_files: CheckBox
var summary_head: Label
var summary_tree: Tree
var summary_note: Label
var _summary: Array = []
var _summary_signature: Array = []
var _summary_ms: int = 0
var schedule_editor: VBoxContainer
var channel_picker: AcceptDialog
## Latest ensemble result (Ensemble.result) and which kind of result the graph / table / export show:
## "recording", "ensemble_running" or "ensemble".
var ensemble_result: Dictionary = {}
var _result_kind: String = "recording"
var record_start_button: Button
var record_stop_button: Button
var record_progress: ProgressBar
var channel_menu: Button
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
var dir_dialog: FileDialog
var centre_split: SplitContainer # vertical (settings below the map) or horizontal (settings right of it)
var main_split: HSplitContainer
var outer_split: HSplitContainer
var banner: PanelContainer
var help_dialog: AcceptDialog
var commands: RefCounted
var undo: RefCounted = UndoStack.new()
var prefs: Dictionary = {}
var ui_scale_request: float = 0.0 # 0 = automatic (screen DPI)
var export_dir: String = ""
## Unsaved changes of the configuration relative to the last saved / loaded settings file.
var dirty: bool = false
## A finished recording that was not exported yet (lost by a reset or a new recording).
var export_pending: bool = false
## Tests answer dialogs through this queue (ids of the choices, "cancel"); asked_log records what was asked.
var auto_answers: Array = []
var asked_log: Array = []
var _grids: Array = []
var _channels: Array = Recorder.DEFAULT_CHANNELS.duplicate()
var _locked_controls: Array = []
var _layer_checks: Dictionary = {}
var _toolbar_compactables: Array = []
var _debounce: Timer
var _prefs_timer: Timer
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
var _saved_sig: Dictionary = {}
var _startup_notes: Array = []
var _edit_key: String = ""
var _edit_ms: int = 0
var _slider_dragging: bool = false
var _applying_snapshot: bool = false
var _export_busy: bool = false
var _export_cancel: bool = false
var _prefs_error_shown: bool = false
var _modal_open: int = 0
var _normal_window: Dictionary = {}
var _closing: bool = false
var _last_scale: float = 0.0
var _banner_folder: String = ""
var _app_window: Control
# result card on the graph tab (ON/OFF effect + verdict) and the in-memory baseline
var effect_title: Label
var effect_detail: Label
var verdict_line: Label
var pin_button: Button
var protocol_button: Button
var _effect: Dictionary = {}
var _effect_signature: Array = []
var _effect_ms: int = 0
var _pinned_signature: Array = []
var _pin_count: int = 0
# settings panel: bar with the lock reason, side / bottom placement and collapse
var editor_panel: PanelContainer
var editor_bar: HBoxContainer
var editor_lock: Label
var editor_side_button: Button
var editor_fold_button: Button
var editor_side: bool = false
var editor_folded: bool = false
var _unfolded_offset: int = 0
var view_box: VBoxContainer

func _ready() -> void:
	commands = Commands.new()
	var stored := Prefs.load_file()
	prefs = stored.data
	if stored.status == "corrupt": _startup_notes.append("저장된 환경설정을 읽을 수 없어 기본값으로 시작합니다. " + stored.error)
	dark = prefs.dark
	include_all_channels = prefs.export_all_channels
	ui_scale_request = prefs.ui_scale
	export_dir = prefs.dirs.export
	config = default_config()
	var restored := restore_config(prefs.config)
	if restored.has("error"): _startup_notes.append(restored.error)
	elif restored.has("config"): config = restored.config
	if not export_dir.is_empty() and not DirAccess.dir_exists_absolute(export_dir):
		_startup_notes.append("저장된 내보내기 폴더를 찾을 수 없어 기본 폴더를 사용합니다: " + export_dir)
		export_dir = ""
	IO.export_override = export_dir
	runner = Runner.new(); add_child(runner)
	runner.speed = prefs.speed
	theme = LabTheme.build(dark)
	_setup_window()
	_build_commands()
	_build()
	_debounce = Timer.new(); _debounce.one_shot = true; _debounce.wait_time = 0.3
	add_child(_debounce); _debounce.timeout.connect(_debounced_reset)
	_prefs_timer = Timer.new(); _prefs_timer.one_shot = true; _prefs_timer.wait_time = 1.0
	add_child(_prefs_timer); _prefs_timer.timeout.connect(func(): save_prefs())
	runner.published.connect(_published)
	runner.failed.connect(_runner_failed)
	runner.recording_changed.connect(_recording_changed)
	runner.ensemble_changed.connect(_ensemble_changed)
	_apply_prefs_ui()
	if not prefs.has_recorder: apply_recommended()
	_sync_inputs()
	reset_simulation()
	_init_baseline()
	view.focus_all.call_deferred()
	_message("재생하면 입자가 들어오기 시작합니다. 위성은 실행 중에도 켜고 끌 수 있습니다.")
	show_section(prefs.nav)
	if prefs.editor.side: set_editor_side(true)
	if prefs.editor.folded: set_editor_folded(true)
	_update_editor_bar()
	_channels_changed()
	_compare_changed()
	resized.connect(_responsive)
	get_viewport().size_changed.connect(_responsive.call_deferred)
	get_window().size_changed.connect(_apply_scale)
	get_tree().auto_accept_quit = false
	_apply_scale()
	_responsive.call_deferred()
	_update_title()
	if not _startup_notes.is_empty():
		_message(_startup_notes[0], "warn")
		banner.show_message("info", "저장된 상태를 일부 복원하지 못했습니다", "\n".join(PackedStringArray(_startup_notes)), [])

func _exit_tree() -> void:
	if get_tree() != null: get_tree().auto_accept_quit = true

## The configuration the lab starts with (and "기본값으로 되돌리기" returns to).
static func default_config() -> Dictionary:
	var c := Config.wind_preset(Config.defaults(), "Quiet")
	c.planet_field_enabled = true
	c.sat_distance_m = 12.0 * c.radius_m
	return c

## Tolerant restore of a stored configuration: unknown keys are ignored, wrong types fall back to the
## defaults per key, and the result must pass the normal validation. Returns {config} or {error}.
static func restore_config(raw: Dictionary) -> Dictionary:
	if raw.is_empty(): return {}
	var base := default_config()
	var merged := base.duplicate(true)
	var migrated := Config.migrate(raw)
	for key in base:
		if not migrated.has(key): continue
		var want: Variant = base[key]
		var got: Variant = migrated[key]
		if (want is float or want is int) and (got is float or got is int): merged[key] = got
		elif typeof(want) == typeof(got): merged[key] = got
	for key in ["seed", "tracers", "max_substeps", "box_tracers_override"]: merged[key] = int(merged[key])
	if migrated.get("omni_utc_s") is float or migrated.get("omni_utc_s") is int: merged["omni_utc_s"] = migrated["omni_utc_s"]
	merged.sat_distance_m = Config.satellite_distance(merged)
	merged.placement = "Fixed axis"
	var error := Config.validate(LabConfig.prepare(merged))
	if not error.is_empty(): return {"error": "저장된 구성이 올바르지 않아 기본값을 사용합니다: " + Lang.explain(error)}
	return {"config": merged}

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

func _separator(parent: Node) -> Control:
	var separator := VSeparator.new()
	parent.add_child(separator)
	return separator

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
	_app_window = window
	var pad := MarginContainer.new(); pad.theme_type_variation = "Pad8"; window.add_child(pad)
	var root := VBoxContainer.new(); root.add_theme_constant_override("separation", 6); pad.add_child(root)
	_build_toolbar(root)
	banner = Banner.new(); root.add_child(banner)
	banner.action_pressed.connect(_banner_action)
	outer_split = HSplitContainer.new(); outer_split.size_flags_vertical = Control.SIZE_EXPAND_FILL; root.add_child(outer_split)
	_build_tree_panel(outer_split)
	main_split = HSplitContainer.new(); main_split.size_flags_horizontal = Control.SIZE_EXPAND_FILL; outer_split.add_child(main_split)
	_build_centre(main_split)
	_build_results(main_split)
	_build_status(root)
	for split in [outer_split, main_split, centre_split]:
		split.dragged.connect(func(_offset: int): _mark_prefs())
		split.gui_input.connect(_split_input.bind(split))
	help_dialog = HelpDialog.new()
	add_child(help_dialog)
	help_dialog.setup(commands, func() -> Dictionary: return {"backend": str(runner.frame.get("backend", "준비 중"))})
	dir_dialog = FileDialog.new(); dir_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR; dir_dialog.access = FileDialog.ACCESS_FILESYSTEM
	dir_dialog.title = "내보내기 폴더 선택"; dir_dialog.ok_button_text = "이 폴더 사용"; dir_dialog.cancel_button_text = "취소"
	dir_dialog.dir_selected.connect(set_export_dir)
	add_child(dir_dialog)

## Double click on a splitter bar puts it back to its default position.
func _split_input(event: InputEvent, split: SplitContainer) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.double_click and event.button_index == MOUSE_BUTTON_LEFT): return
	if split.get_child_count() < 2: return
	var first: Control = split.get_child(0)
	var second: Control = split.get_child(1)
	var bar := Rect2(first.position, first.size).merge(Rect2(second.position, second.size))
	var gap := Rect2()
	if split.vertical: gap = Rect2(0, first.position.y + first.size.y, split.size.x, second.position.y - first.position.y - first.size.y)
	else: gap = Rect2(first.position.x + first.size.x, 0, second.position.x - first.position.x - first.size.x, split.size.y)
	if gap.grow(4.0).has_point(event.position) and bar.size.x > 0.0:
		split.split_offset = 0
		_mark_prefs()
		accept_event()

func _layout_editor() -> void:
	if editor_scroll == null: return
	# Two columns only with real room; the switch back happens above the two-column minimum width
	# (about 708 px) so that a wide layout can never keep the window from shrinking.
	var width := editor_scroll.size.x
	var columns: int = 1
	if not _grids.is_empty() and _grids[0].columns == 2: columns = 2 if width >= 764.0 else 1
	else: columns = 2 if width >= 780.0 else 1
	for grid in _grids:
		if grid.columns != columns: grid.columns = columns

func _responsive() -> void:
	_layout_editor()
	if nav == null: return
	var logical := get_viewport_rect().size # the window in UI pixels (the lab itself can be larger than the window)
	var compact := logical.x < 1040.0 or logical.y < 680.0
	nav.set_compact(compact)
	nav_head.visible = not compact
	var narrow := logical.x < 1180.0
	for item in _toolbar_compactables: item.visible = not narrow
	# A container that was widened by a larger minimum size does not always shrink back by itself.
	if _app_window.size.x > size.x + 0.5 or _app_window.size.y > size.y + 0.5:
		_app_window.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

## Button wired to a command (label, tooltip with shortcut and enabled state come from the registry).
func _cmd_button(parent: Node, id: String, text: String, variation: String = "", manage: bool = true) -> Button:
	var button := Button.new(); button.text = text
	if not variation.is_empty(): button.theme_type_variation = variation
	parent.add_child(button)
	commands.bind(button, id, true, manage)
	_release_after_click(button)
	return button

## A mouse click must not keep the keyboard focus on a toolbar button (Space would press it again).
func _release_after_click(control: Control) -> void:
	control.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT: control.release_focus.call_deferred())

func _build_toolbar(root: VBoxContainer) -> void:
	var bar := PanelContainer.new(); bar.theme_type_variation = "Bar"; root.add_child(bar)
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 6); bar.add_child(row)
	play_button = _cmd_button(row, "run", "▶ 재생")
	reset_button = _cmd_button(row, "reset", "⟲ 초기화")
	_toolbar_compactables.append(_separator(row))
	_toolbar_compactables.append(_label(row, "배속", "Secondary"))
	speed_slider = HSlider.new(); speed_slider.min_value = 0; speed_slider.max_value = log(2000.0) / log(10.0); speed_slider.step = 0.001
	speed_slider.custom_minimum_size = Vector2(64, 0); speed_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(speed_slider)
	speed_spin = SpinBox.new(); speed_spin.min_value = 1; speed_spin.max_value = 2000; speed_spin.value = runner.speed; speed_spin.suffix = "×"; speed_spin.custom_minimum_size.x = 84
	speed_spin.get_line_edit().alignment = HORIZONTAL_ALIGNMENT_RIGHT
	speed_spin.tooltip_text = "재생 속도 배율 (1× = 실시간)"
	row.add_child(speed_spin)
	speed_slider.value = log(speed_spin.value) / log(10.0)
	speed_slider.value_changed.connect(func(v: float): speed_spin.value = pow(10.0, v))
	speed_spin.value_changed.connect(func(v: float): runner.speed = v; speed_slider.set_value_no_signal(log(v) / log(10.0)); _mark_prefs())
	speed_spin.get_line_edit().text_submitted.connect(func(_t: String): speed_spin.get_line_edit().release_focus())
	_separator(row)
	shield_switch = Button.new(); shield_switch.toggle_mode = true; shield_switch.theme_type_variation = "SwitchButton"
	shield_switch.button_pressed = config.shield_on; shield_switch.custom_minimum_size.x = 88
	row.add_child(shield_switch); shield_switch.toggled.connect(_shield_toggled)
	commands.bind(shield_switch, "satellite", false, true)
	_release_after_click(shield_switch)
	_update_switch_text()
	_separator(row)
	var rec := VBoxContainer.new(); rec.add_theme_constant_override("separation", 2); row.add_child(rec)
	var rec_row := HBoxContainer.new(); rec_row.add_theme_constant_override("separation", 4); rec.add_child(rec_row)
	record_start_button = Button.new(); record_start_button.theme_type_variation = "RecordButton"; record_start_button.text = "● 기록"
	rec_row.add_child(record_start_button); commands.bind(record_start_button, "record", true, false); _release_after_click(record_start_button)
	record_start_button.custom_minimum_size.x = 132; record_start_button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	record_stop_button = _cmd_button(rec_row, "record", "■ 중지", "", false)
	record_stop_button.disabled = true
	record_progress = ProgressBar.new(); record_progress.custom_minimum_size.y = 4; record_progress.show_percentage = false; record_progress.max_value = 100
	rec.add_child(record_progress)
	_spacer(row)
	undo_button = _cmd_button(row, "undo", "↶", "ToolButton")
	redo_button = _cmd_button(row, "redo", "↷", "ToolButton")
	_toolbar_compactables.append(_separator(row))
	export_button = _cmd_button(row, "export", "내보내기")
	_toolbar_compactables.append(speed_slider); _toolbar_compactables.append(export_button)
	menu_button = MenuButton.new(); menu_button.text = "메뉴 ▾"; menu_button.flat = false; menu_button.tooltip_text = "파일 · 편집 · 보기 · 도움말"
	row.add_child(menu_button)
	var popup := menu_button.get_popup()
	commands.fill_menu(popup, ["save", "load", "-", "export", "export_dir", "open_export_dir", "-", "undo", "redo", "reset_defaults", "-", "view_png", "fit", "theme", "-", "help", "about"])
	popup.about_to_popup.connect(func(): commands.refresh_menu(popup))
	popup.id_pressed.connect(func(index: int): commands.run(str(popup.get_item_metadata(popup.get_item_index(index)))))
	theme_button = _cmd_button(row, "theme", "◐", "ToolButton")
	_cmd_button(row, "help", "?", "ToolButton")

func _build_tree_panel(parent: Control) -> void:
	var panel := PanelContainer.new(); panel.size_flags_horizontal = Control.SIZE_FILL; parent.add_child(panel)
	var box := VBoxContainer.new(); box.add_theme_constant_override("separation", 4); panel.add_child(box)
	nav_head = VBoxContainer.new(); nav_head.add_theme_constant_override("separation", 0); box.add_child(nav_head)
	_label(nav_head, "방패 위성 실험실", "Title").clip_text = true
	_label(nav_head, "시험 입자 · 압력 균형 · 기록", "Muted").clip_text = true
	var separator := HSeparator.new(); nav_head.add_child(separator)
	nav = LabNav.new(); nav.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var list: Array = []
	for title in SECTIONS: list.append({"title": title, "sub": ""})
	nav.set_items(list)
	nav.selected.connect(show_section)
	box.add_child(nav)

func _build_centre(parent: Control) -> void:
	centre_split = SplitContainer.new(); centre_split.vertical = true; centre_split.size_flags_horizontal = Control.SIZE_EXPAND_FILL; centre_split.size_flags_stretch_ratio = 1.6
	centre_split.custom_minimum_size.x = 400; parent.add_child(centre_split)
	view_box = VBoxContainer.new(); view_box.size_flags_vertical = Control.SIZE_EXPAND_FILL; view_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL; view_box.custom_minimum_size.y = 220; view_box.size_flags_stretch_ratio = 1.7
	view_box.add_theme_constant_override("separation", 6); centre_split.add_child(view_box)
	var strip := HBoxContainer.new(); strip.add_theme_constant_override("separation", 4); view_box.add_child(strip)
	_cmd_button(strip, "fit", "전체", "ToolButton")
	_cmd_button(strip, "focus_planet", "행성", "ToolButton")
	_cmd_button(strip, "focus_satellite", "위성", "ToolButton")
	_cmd_button(strip, "rot_left", "⟲", "ToolButton")
	_cmd_button(strip, "rot_right", "⟳", "ToolButton")
	_cmd_button(strip, "view_png", "화면 PNG", "ToolButton")
	probe_label = _label(strip, "클릭하면 관측점 표시", "Muted"); _fixed(probe_label, 40, HORIZONTAL_ALIGNMENT_RIGHT)
	probe_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL; probe_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; probe_label.mouse_filter = Control.MOUSE_FILTER_PASS
	view = ShieldView.new(); view.size_flags_vertical = Control.SIZE_EXPAND_FILL; view_box.add_child(view)
	view.observation_changed.connect(func(_point: Vector2): _update_probe())
	editor_panel = PanelContainer.new(); editor_panel.custom_minimum_size.y = 180; editor_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL; editor_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	editor_panel.size_flags_stretch_ratio = 1.0; centre_split.add_child(editor_panel)
	var editor_box := VBoxContainer.new(); editor_box.add_theme_constant_override("separation", 4); editor_panel.add_child(editor_box)
	editor_bar = HBoxContainer.new(); editor_bar.add_theme_constant_override("separation", 4); editor_box.add_child(editor_bar)
	editor_lock = _label(editor_bar, "", "Hint"); editor_lock.size_flags_horizontal = Control.SIZE_EXPAND_FILL; editor_lock.custom_minimum_size.x = 40
	editor_lock.clip_text = true; editor_lock.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; editor_lock.mouse_filter = Control.MOUSE_FILTER_PASS
	editor_side_button = _button(editor_bar, "오른쪽에 두기", func(): set_editor_side(not editor_side), "ToolButton", "설정 패널을 지도 오른쪽에 둘지 아래에 둘지 바꿉니다. 오른쪽에 두면 지도가 세로로 길게 보입니다.")
	editor_fold_button = _button(editor_bar, "접기", func(): set_editor_folded(not editor_folded), "ToolButton", "설정 패널을 접어 지도를 크게 봅니다. 왼쪽 목록에서 항목을 고르면 다시 펼쳐집니다.")
	_release_after_click(editor_side_button); _release_after_click(editor_fold_button)
	editor_scroll = ScrollContainer.new(); editor_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; editor_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL; editor_box.add_child(editor_scroll)
	centre_split.resized.connect(_keep_map_visible)
	editor_stack = VBoxContainer.new(); editor_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL; editor_scroll.add_child(editor_stack)
	editor_scroll.resized.connect(_layout_editor)
	_build_inputs()

## Settings below the map: the map always keeps at least 45 % of the height (the panel scrolls instead).
func _keep_map_visible() -> void:
	if view_box == null or centre_split == null: return
	var want := 220.0
	if not editor_side and not editor_folded: want = maxf(220.0, floorf(0.45 * centre_split.size.y))
	if editor_side: want = 0.0
	if absf(view_box.custom_minimum_size.y - want) > 0.5: view_box.custom_minimum_size.y = want

## Settings panel to the right of the map (true) or below it (false).
func set_editor_side(on: bool) -> void:
	editor_side = on
	var folded := editor_folded
	if folded: set_editor_folded(false, false)
	centre_split.vertical = not on
	centre_split.split_offset = 0
	view_box.custom_minimum_size = Vector2(260, 0) if on else Vector2(0, 220)
	editor_panel.custom_minimum_size = Vector2(330, 0) if on else Vector2(0, 180)
	editor_side_button.text = "아래에 두기" if on else "오른쪽에 두기"
	if folded: set_editor_folded(true, false)
	_keep_map_visible()
	_layout_editor.call_deferred()
	_mark_prefs()

## Folds the settings panel to its bar (the map gets the room); choosing a section unfolds it.
func set_editor_folded(on: bool, remember: bool = true) -> void:
	if on == editor_folded and remember: return
	editor_folded = on
	editor_scroll.visible = not on
	if on:
		_unfolded_offset = centre_split.split_offset
		editor_panel.custom_minimum_size = Vector2.ZERO
		if editor_side: editor_panel.size_flags_horizontal = Control.SIZE_FILL
		else: editor_panel.size_flags_vertical = Control.SIZE_FILL
	else:
		editor_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL; editor_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		editor_panel.custom_minimum_size = Vector2(330, 0) if editor_side else Vector2(0, 180)
		centre_split.split_offset = _unfolded_offset
	centre_split.dragger_visibility = SplitContainer.DRAGGER_HIDDEN if on else SplitContainer.DRAGGER_VISIBLE
	editor_fold_button.text = "펼치기" if on else "접기"
	editor_side_button.visible = not on
	editor_lock.visible = not (on and editor_side) # a folded side panel is only its button
	_update_editor_bar()
	_keep_map_visible()
	if remember: _mark_prefs()

## The bar of the settings panel: why everything is locked while recording, else the meaning of ⟲.
func _update_editor_bar() -> void:
	if editor_lock == null: return
	var busy := runner != null and _busy()
	var section: String = SECTIONS[nav.current] if nav != null and nav.current < SECTIONS.size() else ""
	if busy:
		editor_lock.text = "잠김 · 기록 중에는 설정을 바꿀 수 없습니다. ■ 중지 후 바꾸세요."
		editor_lock.theme_type_variation = "Warn"
	elif editor_folded:
		editor_lock.text = "설정 · %s (접힘)" % section
		editor_lock.theme_type_variation = "Hint"
	else:
		editor_lock.text = "⟲ 표시 값은 바꾸면 계산이 처음부터 다시 시작됩니다 · 나머지는 즉시 반영"
		editor_lock.theme_type_variation = "Hint"
	editor_lock.tooltip_text = editor_lock.text + "\n⟲가 없는 값(위성 거리·모멘트·반지름·축 방향·형상, 표시, 기록 설정)은 입자를 유지한 채 바로 적용됩니다."

func _build_status(root: VBoxContainer) -> void:
	var bar := PanelContainer.new(); bar.theme_type_variation = "Bar"; root.add_child(bar)
	var row := HBoxContainer.new(); bar.add_child(row)
	state_dot = ColorRect.new(); state_dot.custom_minimum_size = Vector2(8, 8); state_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER; row.add_child(state_dot)
	state_label = _fixed(_label(row, "대기", "StatusStrong"), 84, HORIZONTAL_ALIGNMENT_LEFT)
	message_label = _label(row, "", "StatusText"); message_label.clip_text = true; message_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL; message_label.custom_minimum_size.x = 48
	message_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; message_label.mouse_filter = Control.MOUSE_FILTER_PASS
	status_progress = ProgressBar.new(); status_progress.custom_minimum_size = Vector2(90, 8); status_progress.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status_progress.show_percentage = false; status_progress.max_value = 100; status_progress.visible = false; row.add_child(status_progress)
	_separator(row)
	time_label = _fixed(_label(row, "계산 시간 0 s", "StatusText"), 96); time_label.mouse_filter = Control.MOUSE_FILTER_PASS
	particles_label = _fixed(_label(row, "입자 0", "StatusText"), 64)
	backend_label = _fixed(_label(row, "", "StatusText"), 60, HORIZONTAL_ALIGNMENT_LEFT); backend_label.mouse_filter = Control.MOUSE_FILTER_PASS
	perf_label = _fixed(_label(row, "", "StatusText"), 110); perf_label.mouse_filter = Control.MOUSE_FILTER_PASS
	for label in [time_label, particles_label, backend_label, perf_label]: label.clip_text = false
	# Backend and frame time are for diagnosis: hidden from the bar, shown in the tooltip of the time and in 도움말 → 정보.
	backend_label.visible = false; perf_label.visible = false

## Status field: grows to its text (never shrinks, so the bar does not jitter) and shows the full text as tooltip.
func _status_text(label: Label, text: String) -> void:
	if label.text == text: return
	label.text = text; label.tooltip_text = text
	var font := label.get_theme_default_font()
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
	label.custom_minimum_size.x = maxf(label.custom_minimum_size.x, ceilf(width) + 4.0)

# ---------- window, scale ----------

func _setup_window() -> void:
	var win := get_window()
	if win == null: return
	win.min_size = MIN_WINDOW
	var forced := false
	for argument in OS.get_cmdline_args():
		if argument.begins_with("--resolution") or argument.begins_with("--position") or argument.begins_with("--fullscreen") or argument.begins_with("--maximized") or argument == "--windowed": forced = true
	if win != get_tree().root or forced or DisplayServer.get_name() == "headless" or prefs.window.is_empty(): return
	var saved: Dictionary = prefs.window
	var window_size := Vector2i(maxi(saved.w, MIN_WINDOW.x), maxi(saved.h, MIN_WINDOW.y))
	var position := Vector2i(saved.x, saved.y)
	var visible_enough := false
	for i in range(DisplayServer.get_screen_count()):
		var area := DisplayServer.screen_get_usable_rect(i).intersection(Rect2i(position, window_size))
		if area.size.x >= 160 and area.size.y >= 80: visible_enough = true
	win.size = window_size
	if visible_enough: win.position = position
	if saved.maximized: win.mode = Window.MODE_MAXIMIZED

static func _snap_scale(value: float) -> float:
	var best := 1.0
	for candidate in [1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0]:
		if absf(candidate - value) < absf(best - value): best = candidate
	return best

## Scale that matches the screen (Windows display scaling / DPI), snapped to common steps.
func auto_scale() -> float:
	var screen := DisplayServer.window_get_current_screen()
	var factor := DisplayServer.screen_get_scale(screen)
	if factor <= 1.01: factor = float(DisplayServer.screen_get_dpi(screen)) / 96.0
	return _snap_scale(maxf(factor, 1.0))

## Requested scale limited so that the window never gets smaller than MIN_LOGICAL (steps of 5 %).
func effective_scale() -> float:
	var win := get_window()
	var wanted := ui_scale_request if ui_scale_request > 0.0 else auto_scale()
	if win == null: return wanted
	var limit := minf(float(win.size.x) / MIN_LOGICAL.x, float(win.size.y) / MIN_LOGICAL.y)
	return clampf(floorf(minf(wanted, limit) * 20.0 + 1e-6) / 20.0, 0.5, 4.0)

func _apply_scale() -> void:
	var win := get_window()
	if win == null or _closing: return
	var scale := effective_scale()
	if absf(win.content_scale_factor - scale) > 0.001: win.content_scale_factor = scale
	_last_scale = scale
	if scale_hint != null:
		var wanted := ui_scale_request if ui_scale_request > 0.0 else auto_scale()
		var text := "현재 표시 배율 %d%%" % roundi(scale * 100.0)
		if scale < wanted - 0.001: text += " · 창이 작아 원하는 %d%% 배율을 줄였습니다. 창을 키우면 다시 커집니다." % roundi(wanted * 100.0)
		_set_hint(scale_hint, text)
	if ui_scale_option != null: ui_scale_option.set_item_text(0, "자동 (시스템 %d%%)" % roundi(auto_scale() * 100.0))

func set_ui_scale(value: float) -> void:
	ui_scale_request = value
	if ui_scale_option != null:
		var index := 0
		for i in range(SCALE_CHOICES.size()):
			if absf(SCALE_CHOICES[i] - value) < 0.001: index = i + 1
		ui_scale_option.select(index)
	_apply_scale()
	_mark_prefs()

# ---------- property editor ----------

func _page(title: String) -> Dictionary:
	var box := VBoxContainer.new(); box.size_flags_horizontal = Control.SIZE_EXPAND_FILL; box.visible = false; box.name = title; editor_stack.add_child(box)
	var head := HBoxContainer.new(); box.add_child(head)
	_label(head, title, "SectionTitle")
	_spacer(head)
	var index := pages.size()
	var reset: Button = null
	if index < GROUPS.size():
		var group: String = GROUPS[index]
		reset = _button(head, "기본값으로 되돌리기", func(): request_reset_group(group), "ToolButton", "이 그룹의 값만 기본값으로 되돌립니다.")
		if group != "display": _locked_controls.append(reset)
	var hint := _label(box, "", "Hint"); hint.clip_text = true; hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; hint.mouse_filter = Control.MOUSE_FILTER_PASS; hint.visible = false
	var grid := GridContainer.new(); grid.columns = 1; grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 32); grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid); _grids.append(grid)
	pages.append(box)
	return {"box": box, "head": head, "hint": hint, "grid": grid, "reset": reset}

func _set_hint(hint: Label, text: String, tooltip: String = "") -> void:
	hint.text = text; hint.visible = not text.is_empty(); hint.tooltip_text = tooltip if not tooltip.is_empty() else text

## A labelled dropdown row of the editor.
func _option_row(page: Dictionary, caption: String, option: OptionButton, restart: bool = true) -> void:
	var row := _row(page.grid, _mark_title(caption, restart), _mark_tip(option.tooltip_text if not option.tooltip_text.is_empty() else caption, restart))
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL; option.clip_text = true; option.fit_to_longest_item = false
	option.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(option)
	_locked_controls.append(option)

func show_section(index: int) -> void:
	index = clampi(index, 0, pages.size() - 1)
	if editor_folded: set_editor_folded(false)
	for i in range(pages.size()): pages[i].visible = i == index
	if nav != null and nav.current != index: nav.select(index, false)
	if editor_scroll != null: editor_scroll.scroll_vertical = 0
	_layout_editor()
	_update_editor_bar()
	_mark_prefs()

func _row(grid: Control, title: String, tooltip: String = "") -> HBoxContainer:
	var row := HBoxContainer.new(); row.size_flags_horizontal = Control.SIZE_EXPAND_FILL; grid.add_child(row)
	var label := _label(row, title, ""); label.custom_minimum_size.x = LABEL_W; label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.tooltip_text = tooltip if not tooltip.is_empty() else title; label.mouse_filter = Control.MOUSE_FILTER_PASS
	return row

func _unit(row: Control, text: String) -> void:
	_fixed(_label(row, text, "Unit"), 50, HORIZONTAL_ALIGNMENT_LEFT)

func _slider_spin(row: Control, minimum: float, maximum: float, step: float, value: float, logarithmic: bool) -> SpinBox:
	var low: float = minimum if minimum > 0.0 else 0.5
	var slider := HSlider.new(); slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL; slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size.x = 56
	slider.min_value = log(low) / log(10.0) if logarithmic else minimum
	slider.max_value = log(maximum) / log(10.0) if logarithmic else maximum
	slider.step = 0.001 if logarithmic else step
	row.add_child(slider)
	var spin := SpinBox.new(); spin.min_value = minimum; spin.max_value = maximum; spin.step = step; spin.value = value
	spin.custom_minimum_size.x = 96; spin.update_on_text_changed = false; spin.select_all_on_focus = true
	spin.get_line_edit().alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# Enter leaves the field, so the single-key shortcuts work again.
	spin.get_line_edit().text_submitted.connect(func(_t: String): spin.get_line_edit().release_focus())
	row.add_child(spin)
	slider.value = log(maxf(value, 1e-30)) / log(10.0) if logarithmic else value
	spin.set_meta("slider", slider); spin.set_meta("logarithmic", logarithmic); spin.set_meta("row", row)
	slider.drag_started.connect(func(): _slider_dragging = true)
	slider.drag_ended.connect(func(_changed: bool): _slider_dragging = false)
	slider.value_changed.connect(func(v: float): spin.value = pow(10.0, v) if logarithmic else v)
	spin.value_changed.connect(func(v: float): slider.set_value_no_signal(log(maxf(v, 1e-30)) / log(10.0) if logarithmic else v))
	return spin

const RESTART_MARK := " ⟲"
## Rows whose edit restarts the run carry ⟲ (the bar of the panel explains it); the tooltip says it in words.
static func _mark_title(title: String, restart: bool) -> String:
	return title + RESTART_MARK if restart else title

static func _mark_tip(tooltip: String, restart: bool) -> String:
	return tooltip + ("\n⟲ 바꾸면 계산이 처음부터 다시 시작됩니다(입자 분포가 초기화됩니다)." if restart else "\n바꾸면 입자를 유지한 채 바로 반영됩니다.")

func _number(grid: Control, title: String, key: String, minimum: float, maximum: float, step: float, value: float, factor: float, logarithmic: bool, live_apply: bool, unit: String, tooltip: String = "") -> SpinBox:
	var row := _row(grid, _mark_title(title, not live_apply), _mark_tip(tooltip if not tooltip.is_empty() else title, not live_apply))
	var spin := _slider_spin(row, minimum, maximum, step, value, logarithmic)
	_unit(row, unit)
	spin.set_meta("factor", factor); spin.set_meta("title", title)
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

## A row with only a spin box (no slider).
func _simple_spin(grid: Control, title: String, minimum: float, maximum: float, step: float, value: float, unit: String, tooltip: String = "") -> SpinBox:
	var row := _row(grid, title, tooltip)
	var spin := SpinBox.new(); spin.min_value = minimum; spin.max_value = maximum; spin.step = step; spin.value = value
	spin.custom_minimum_size.x = 96; spin.update_on_text_changed = false; spin.select_all_on_focus = true
	spin.get_line_edit().alignment = HORIZONTAL_ALIGNMENT_RIGHT
	spin.get_line_edit().text_submitted.connect(func(_t: String): spin.get_line_edit().release_focus())
	row.add_child(spin)
	_unit(row, unit)
	spin.set_meta("row", row)
	_locked_controls.append(spin)
	return spin

func _check(grid: Control, text: String, pressed: bool, tooltip: String = "") -> CheckBox:
	var check := CheckBox.new(); check.text = text; check.button_pressed = pressed; check.tooltip_text = tooltip if not tooltip.is_empty() else text
	check.clip_text = true; check.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	grid.add_child(check)
	return check

func _build_inputs() -> void:
	# --- 행성
	var planet := _page("행성")
	planet_option = OptionButton.new()
	for item in ["지구 · 1 AU", "화성 · 1.52 AU", "금성 · 0.72 AU", "사용자 정의"]: planet_option.add_item(item)
	planet_option.tooltip_text = "행성을 고르면 지구는 고유 자기장이 켜지고, 화성과 금성은 꺼집니다. 위성 거리는 Rp 값이 그대로 유지되고, 실제 거리(km)는 새 행성의 반지름에 맞춰 바뀝니다."
	planet_option.item_selected.connect(select_planet)
	_option_row(planet, "행성", planet_option)
	var custom_tip := "'사용자 정의' 행성을 고른 경우에만 바꿀 수 있습니다."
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
		wind_option.get_popup().set_item_tooltip(3, "'극심함'의 동압은 2015-03-17 최대 동압의 약 %.1f배입니다." % (extreme / Omni.dynamic_pressure(peak)))
	wind_option.item_selected.connect(func(index: int):
		if _sync or index >= LEVELS.size(): return
		if _busy(): _message("기록 중에는 설정을 바꿀 수 없습니다."); _sync_inputs(); return
		var before := config.duplicate(true)
		var candidate: Dictionary
		if LEVELS[index] == "Storm2015":
			var event := Omni.apply_row(config, Omni.peak(Omni.valid_rows()))
			if event.has("error"): _message(Lang.explain(event.error), "error"); _sync_inputs(); return
			candidate = event.config; candidate["omni_utc_s"] = event.utc_s
		else: candidate = Config.wind_preset(config, LEVELS[index]); candidate.erase("omni_utc_s")
		config = candidate
		_record_edit("태양풍 프리셋 변경: " + _level_label(LEVELS[index]), "wind_preset", before)
		_sync_inputs(); _update_theory(); _debounce.start())
	_option_row(wind, "프리셋", wind_option)
	pressure_label = wind.hint
	_number(wind.grid, "속도", "speed_m_s", 10, 5000, 1, config.speed_m_s / 1000, 1000, false, false, "km/s")
	_number(wind.grid, "밀도", "density_1au_m3", 0.01, 1000, 0.01, config.density_1au_m3 / 1e6, 1e6, false, false, "cm⁻³")
	_number(wind.grid, "이온 온도", "temperature_1au_k", 100, 1e7, 100, config.temperature_1au_k, 1, true, false, "K")
	_number(wind.grid, "전자 온도", "electron_temperature_1au_k", 100, 1e7, 100, config.electron_temperature_1au_k, 1, true, false, "K")
	_number(wind.grid, "IMF 세기", "imf_1au_t", 0, 1000, 0.1, config.imf_1au_t / 1e-9, 1e-9, false, false, "nT")
	_number(wind.grid, "IMF 방향", "imf_angle_deg", -180, 180, 1, config.imf_angle_deg, 1, false, false, "°")
	_number(wind.grid, "IMF 면외각", "imf_elevation_deg", -90, 90, 1, config.imf_elevation_deg, 1, false, false, "°", "2차원 단면 바깥쪽을 향하는 IMF 성분의 각도")
	# --- 위성
	var satellite := _page("위성")
	geometry_option = OptionButton.new()
	for geometry in ["Dipole", "Toroidal", "Multipole"]: geometry_option.add_item(Lang.text(geometry))
	geometry_option.item_selected.connect(func(index: int):
		if not _sync: set_parameter("geometry", ["Dipole", "Toroidal", "Multipole"][index], true))
	_option_row(satellite, "형상", geometry_option, false)
	preset = OptionButton.new()
	for text in ["근접 · 12 Rp", "정지궤도 · 6.6 Rp", "L1 · 약 235 Rp", "사용자"]: preset.add_item(text)
	preset.select(0); preset.tooltip_text = "위성 위치를 바로 지정합니다. 정지궤도는 정오 위치로 고정되고, L1은 지구에서만 사용할 수 있습니다. 고르면 계산이 초기화됩니다."
	preset.item_selected.connect(select_preset)
	_option_row(satellite, "위치", preset)
	_number(satellite.grid, "태양 방향 거리", "sat_distance_m", 2, 300, 0.01, 12, config.radius_m, true, true, "Rp")
	var moment_row := _row(satellite.grid, "자기 모멘트", _mark_tip("토로이드는 등가 모멘트 m = NI·πa²을 입력합니다. 예: 1e16, 8e22", false))
	moment_slider = HSlider.new(); moment_slider.min_value = 12; moment_slider.max_value = 25; moment_slider.step = 0.01
	moment_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL; moment_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER; moment_slider.custom_minimum_size.x = 56
	moment_row.add_child(moment_slider)
	moment_edit = LineEdit.new(); moment_edit.custom_minimum_size.x = 96; moment_edit.alignment = HORIZONTAL_ALIGNMENT_RIGHT; moment_edit.select_all_on_focus = true
	moment_row.add_child(moment_edit)
	_unit(moment_row, "A·m²")
	moment_slider.value_changed.connect(func(v: float):
		if not _sync: set_parameter("sat_moment_am2", pow(10.0, v), true); _sync_moment())
	moment_slider.drag_started.connect(func(): _slider_dragging = true)
	moment_slider.drag_ended.connect(func(_changed: bool): _slider_dragging = false)
	moment_edit.text_submitted.connect(func(text: String): _moment_input(text); moment_edit.release_focus())
	moment_edit.focus_exited.connect(func(): _moment_input(moment_edit.text))
	_locked_controls.append(moment_slider); _locked_controls.append(moment_edit)
	_number(satellite.grid, "축 방향", "sat_angle_deg", -180, 180, 1, config.sat_angle_deg, 1, false, true, "°")
	_number(satellite.grid, "위성 반지름", "sat_radius_m", 1, 5000, 1, config.sat_radius_m / 1000, 1000, true, true, "km")
	# --- 측정
	var gate := _page("측정")
	measurement_option = OptionButton.new(); measurement_option.add_item("위성 단독 측정면 · x=−1.1 Rp"); measurement_option.add_item("행성 원반 · x=−1.05 Rp, ±1 Rp")
	measurement_option.item_selected.connect(func(index: int):
		if not _sync: set_parameter("measurement_kind", ["gate", "planet_disk"][index]))
	_option_row(gate, "보호 대상", measurement_option)
	planet_warning = gate.hint
	_number(gate.grid, "측정면 반폭", "measurement_halfheight_r", 0.1, 30, 0.1, 2, 1.0, false, false, "Rp", "행성 원반을 고르면 1 Rp로 고정됩니다.")
	_number(gate.grid, "난수 seed", "seed", 0, 2147483647, 1, config.seed, 1.0, false, false, "")
	var field_check := _check(gate.grid, "행성 고유 자기장 포함" + RESTART_MARK, config.planet_field_enabled, _mark_tip("행성 쌍극자 자기장, 위성 자기장, IMF를 단순히 겹쳐서 더합니다. 켜면 입자가 행성 표면에 닿지 않아 표면·유입 채널은 0이 됩니다.", true))
	inputs.planet_field_enabled = field_check
	field_check.toggled.connect(func(value: bool):
		if not _sync: set_parameter("planet_field_enabled", value))
	# --- 주입 영역
	var box := _page("주입 영역")
	box_label = box.hint
	var zero_tip := "0 = 자동"
	_number(box.grid, "반높이", "box_halfheight_override_r", 0, 1000, 0.5, 0, 1.0, false, false, "Rp", "0 = 자동. 반높이는 측정면 반폭보다 작아질 수 없습니다.")
	_number(box.grid, "상류 길이", "box_upstream_override_r", 0, 1000, 0.5, 0, 1.0, false, false, "Rp", "태양 쪽으로 뻗는 길이. 0 = 자동")
	_number(box.grid, "하류 길이", "box_downstream_override_r", 0, 1000, 0.5, 0, 1.0, false, false, "Rp", "태양 반대쪽으로 뻗는 길이. 0 = 자동")
	_number(box.grid, "추적 입자 수", "box_tracers_override", 0, 2000, 1, 0, 1.0, false, false, "개", zero_tip)
	# --- 표시
	var display := _page("표시")
	scale_hint = display.hint
	for pair in LAYERS:
		var check := _check(display.grid, pair[1], true)
		_layer_checks[pair[0]] = check
		check.toggled.connect(func(value: bool): view.set_layer(pair[0], value); _nav_refresh(); _mark_prefs())
	var theme_row := _row(display.grid, "화면 테마")
	theme_option = OptionButton.new(); theme_option.add_item("어두운 테마"); theme_option.add_item("밝은 테마"); theme_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	theme_option.tooltip_text = "시뮬레이션 화면은 두 테마에서 모두 어둡게 유지됩니다. 그래프 PNG는 항상 밝은 배경으로 저장됩니다."
	theme_option.select(0 if dark else 1); theme_option.clip_text = true; theme_option.fit_to_longest_item = false
	theme_row.add_child(theme_option)
	theme_option.item_selected.connect(func(index: int): set_dark(index == 0))
	var scale_row := _row(display.grid, "화면 배율", "글자와 화면 요소의 크기입니다. 창이 작으면 자동으로 줄어듭니다.")
	ui_scale_option = OptionButton.new(); ui_scale_option.add_item("자동")
	for choice in SCALE_CHOICES: ui_scale_option.add_item("%d%%" % roundi(choice * 100.0))
	ui_scale_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL; ui_scale_option.clip_text = true; ui_scale_option.fit_to_longest_item = false
	ui_scale_option.tooltip_text = "'자동'을 고르면 시스템의 화면 배율(DPI)을 따릅니다."
	scale_row.add_child(ui_scale_option)
	ui_scale_option.item_selected.connect(func(index: int): set_ui_scale(0.0 if index == 0 else SCALE_CHOICES[index - 1]))
	# --- 기록 설정
	var record := _page("기록 설정")
	_set_hint(record.hint, "시간은 시뮬레이션 시간(초) 기준입니다. 기록 중에는 바꿀 수 없습니다.")
	var purpose_box := VBoxContainer.new(); purpose_box.add_theme_constant_override("separation", 4)
	record.box.add_child(purpose_box); record.box.move_child(purpose_box, record.grid.get_index())
	var purpose_row := _row(purpose_box, "측정 목적", "알고 싶은 내용을 고르면 그에 맞는 채널이 선택됩니다. 채널을 직접 바꾸면 '사용자 지정'으로 바뀝니다.")
	record_purpose = OptionButton.new(); record_purpose.size_flags_horizontal = Control.SIZE_EXPAND_FILL; record_purpose.clip_text = true; record_purpose.fit_to_longest_item = false
	record_purpose.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for entry in Experiments.all(): record_purpose.add_item(entry.title)
	record_purpose.add_item(Experiments.CUSTOM_TITLE)
	record_purpose.item_selected.connect(func(index: int):
		if index < Experiments.SETS.size(): set_channels(Experiments.SETS[index].keys)
		else: _sync_purpose_ui())
	purpose_row.add_child(record_purpose)
	record_purpose_note = _label(purpose_box, "", "Hint", true)
	var rd: Dictionary = prefs.recorder
	record_duration = _plain_number(record.grid, "기록 시간", 0.5, 1000000, 0.5, rd.duration, "s")
	record_interval = _plain_number(record.grid, "표본 간격", 0.5, 100000, 0.5, rd.interval, "s", "계산 간격 dt의 정수배여야 합니다. 표본은 최대 %d개까지 만들 수 있습니다." % Recorder.MAX_ROWS)
	record_warmup = _plain_number(record.grid, "준비 구간", 0, 1000000, 0.5, rd.warmup, "s", "태양풍이 행성에 도달할 때까지 기록하지 않고 계산만 하는 시간")
	record_fast = _check(record.grid, "고속 모드", rd.fast, "별도의 작업 스레드에서 네이티브 코드로 계산하므로 훨씬 빠릅니다. 기록이 끝날 때까지 화면의 입자는 갱신되지 않고 그래프만 진행됩니다. 스케줄은 고속 모드에서도 같은 시각에 적용됩니다.")
	_locked_controls.append(record_fast)
	record_runs = _simple_spin(record.grid, "반복 실행", 1, 32, 1, rd.runs, "회", "1이면 일반 기록입니다. 2회 이상이면 seed를 바꿔 여러 번 고속으로 실행한 뒤 평균 ± 표준편차를 그립니다. 이때 화면은 갱신되지 않습니다.")
	record_smooth = _simple_spin(record.grid, "이동평균 창", 1, 1000, 1, rd.smooth_window, "표본", "이동평균을 낼 때 평균하는 최근 표본의 수입니다(구간 채널의 ‘이동평균’ 버전에 적용).")
	record_gate = _simple_spin(record.grid, "측정면 높이", 0, 1, 0.05, rd.gate_fraction, "× 영역", "0이면 '측정' 항목에서 정한 측정면을 그대로 씁니다. 0보다 크면 측정면 반폭을 주입 영역 반높이에 이 비율을 곱한 값으로 바꿉니다(1 = 영역 전체 높이).")
	var zone_names := ["A", "B", "C"]
	record_zones = []
	for i in range(3):
		record_zones.append(_simple_spin(record.grid, "근접 영역 %s 반경" % zone_names[i], 1.5, 1000, 0.5, rd.zones[i], "Rp", "행성 중심에서 이 반경 안의 입자 밀도를 ‘근접 영역 %s · 밀도 비’ 채널로 기록합니다." % zone_names[i]))
	var recommend_row := HBoxContainer.new(); record.grid.add_child(recommend_row)
	record_recommend = _button(recommend_row, "권장값 적용", apply_recommended, "", "현재 설정에 맞는 준비 구간과 이동평균 창을 계산해 채웁니다.")
	_locked_controls.append(record_recommend)
	record_recommend_hint = _label(recommend_row, "", "Hint"); record_recommend_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL; record_recommend_hint.clip_text = true
	record_recommend_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; record_recommend_hint.mouse_filter = Control.MOUSE_FILTER_PASS
	record_note = _label(record.box, "", "Warn", true); record_note.visible = false
	record_hint = _label(record.box, "", "Warn", true); record_hint.visible = false
	schedule_editor = ScheduleEditor.new(); record.box.add_child(schedule_editor)
	schedule_editor.set_events(rd.schedule)
	schedule_editor.changed.connect(func(): _graph_dirty = true; _update_record_note(); _nav_refresh(); _mark_prefs())
	schedule_editor.protocol_built.connect(func(duration_s: float): record_duration.value = duration_s)
	for spin in [record_duration, record_interval, record_warmup, record_runs, record_smooth, record_gate] + record_zones: spin.value_changed.connect(func(_v: float): _update_record_note(); _nav_refresh(); _mark_prefs())
	record_fast.toggled.connect(func(_v: bool): _nav_refresh(); _mark_prefs())
	# --- 파일
	var files := _page("파일")
	_set_hint(files.hint, "설정을 저장하고 불러올 때 이 경로를 사용합니다. 저장하지 않은 변경이 있으면 ‘변경됨’으로 표시됩니다.")
	var path_row := _row(files.grid, "설정 파일")
	settings_path = LineEdit.new(); settings_path.text = IO.directory().path_join("shield-settings.json"); settings_path.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings_path.custom_minimum_size.x = 60; settings_path.tooltip_text = "설정(JSON)을 저장하고 불러올 파일 경로"
	path_row.add_child(settings_path)
	settings_path.text_changed.connect(func(_t: String): _nav_refresh(); _update_title(); _mark_prefs())
	_button(path_row, "찾아보기…", func(): _browse_settings(), "", "저장할 파일을 고릅니다")
	var export_row := _row(files.grid, "내보내기 폴더")
	export_path = LineEdit.new(); export_path.editable = false; export_path.size_flags_horizontal = Control.SIZE_EXPAND_FILL; export_path.custom_minimum_size.x = 60
	export_path.text = export_dir if not export_dir.is_empty() else "기본 폴더 (%s)" % IO.directory()
	export_path.tooltip_text = export_path.text
	export_row.add_child(export_path)
	_cmd_button(export_row, "export_dir", "선택…")
	_cmd_button(export_row, "open_export_dir", "폴더 열기")
	var file_row := HFlowContainer.new(); files.grid.add_child(file_row)
	_cmd_button(file_row, "save", "설정 저장")
	_cmd_button(file_row, "load", "불러오기")
	_cmd_button(file_row, "export", "기록 내보내기")
	export_all_files = _check(file_row, "모든 채널 포함", include_all_channels, "끄면 CSV와 JSON에 선택한 채널과 그 상대 오차만 저장하고, 켜면 모든 채널을 저장합니다.")
	export_all_files.toggled.connect(set_include_all_channels)
	_label(files.box, "모든 설정을 처음 상태로 되돌리려면 메뉴 ▾ → ‘기본값으로 되돌리기’를 쓰세요(확인을 묻습니다).", "Hint", true)

func _browse_settings() -> void:
	var dialog := FileDialog.new(); dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE; dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.title = "설정 파일 경로"; dialog.filters = PackedStringArray(["*.json ; 설정 JSON"]); dialog.ok_button_text = "선택"; dialog.cancel_button_text = "취소"
	if DirAccess.dir_exists_absolute(settings_path.text.get_base_dir()): dialog.current_dir = settings_path.text.get_base_dir()
	dialog.current_file = settings_path.text.get_file()
	dialog.file_selected.connect(func(path: String): settings_path.text = path; _nav_refresh(); _update_title(); _mark_prefs())
	dialog.visibility_changed.connect(func(): if not dialog.visible: dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered_ratio(0.7)

# ---------- result tabs ----------

func _build_results(parent: Control) -> void:
	var panel := PanelContainer.new(); panel.custom_minimum_size.x = 320; panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL; panel.size_flags_stretch_ratio = 1.0
	parent.add_child(panel)
	tabs = TabContainer.new(); tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL; panel.add_child(tabs)
	_build_graph_tab()
	_build_compare_tab()
	_build_table_tab()
	_build_live_tab()
	_build_theory_tab()
	tabs.tab_changed.connect(func(_index: int): _mark_prefs())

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
	channel_menu = Button.new(); channel_menu.size_flags_vertical = Control.SIZE_SHRINK_BEGIN; channel_menu.tooltip_text = "그래프에 그릴 채널을 고릅니다. 그룹별 목록에서 검색하고, 원본과 이동평균을 따로 고를 수 있습니다."
	channel_menu.pressed.connect(open_channel_picker)
	top.add_child(channel_menu)
	channel_picker = ChannelPicker.new(); add_child(channel_picker)
	channel_picker.keys_changed.connect(func(keys: Array): _channels = keys.duplicate(); _channels_changed())
	var top_hint := _label(top, "칩을 누르면 목록에서 뺍니다", "Hint"); top_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_hint.clip_text = true; top_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; top_hint.custom_minimum_size.x = 20
	# Chips on their own full-width line: a long name never pushes the panel wider.
	channel_chips = HFlowContainer.new(); channel_chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL; tab.add_child(channel_chips)
	var scroll := ScrollContainer.new(); scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL; scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tab.add_child(scroll)
	# The answer first (it scrolls with the charts, so a small window never runs out of height).
	var content := VBoxContainer.new(); content.size_flags_horizontal = Control.SIZE_EXPAND_FILL; content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	_build_result_card(content)
	chart_box = VBoxContainer.new(); chart_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL; chart_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(chart_box)
	var bottom := HBoxContainer.new(); tab.add_child(bottom)
	_button(bottom, "내보내기 · CSV + JSON + PNG", export_results, "", "선택한 채널을 CSV·JSON으로, 그래프를 밝은 배경 PNG로 저장합니다. CSV 앞부분에 열 설명과 결과 요약이 들어갑니다.")
	export_all_check = _check(bottom, "모든 채널 포함", include_all_channels, "끄면 CSV와 JSON에 선택한 채널과 그 상대 오차만 저장하고, 켜면 모든 채널을 저장합니다.")
	export_all_check.clip_text = false; export_all_check.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	export_all_check.toggled.connect(set_include_all_channels)

## The answer first: the ON/OFF effect in one line, the verdict of the summary, and the two one-click actions.
func _build_result_card(tab: Control) -> void:
	var card := PanelContainer.new(); card.theme_type_variation = "Raised"; tab.add_child(card)
	var box := VBoxContainer.new(); box.add_theme_constant_override("separation", 3); card.add_child(box)
	effect_title = _label(box, "", "Title", true)
	effect_title.mouse_filter = Control.MOUSE_FILTER_PASS
	effect_detail = _label(box, "", "Hint", true)
	verdict_line = _label(box, "", "Secondary", true)
	verdict_line.mouse_filter = Control.MOUSE_FILTER_PASS
	var actions := HFlowContainer.new(); box.add_child(actions)
	protocol_button = _button(actions, "ON/OFF 비교 기록", start_on_off_protocol, "", "같은 설정에서 위성 OFF → ON → OFF → ON 구간을 번갈아 기록합니다. 준비 구간은 권장값을 쓰고, 구간 길이는 입자가 새 자기장에 적응할 시간을 두고 정합니다. 기록이 끝나면 이 카드에 효과가 표시됩니다.")
	_release_after_click(protocol_button)
	pin_button = _button(actions, "기준으로 고정", pin_current_recording, "", "현재 기록을 파일로 내보내지 않고 '비교' 탭에 고정합니다. 위성을 바꿔 다시 기록하면 고정한 기록과 겹쳐 보고, 효과도 이 기준과 비교해 계산합니다.")
	_release_after_click(pin_button)
	var details := _button(actions, "결과 표", func(): _show_tab("표"), "ToolButton", "채널별 값 · 불확도 · 판정")
	_release_after_click(details)
	_update_effect_card()

func _show_tab(title: String) -> void:
	for i in range(tabs.get_tab_count()):
		if tabs.get_child(i).name == title: tabs.current_tab = i

## Seconds left out after every satellite switch: the recommended warm-up (about one transit time).
func _settle_s() -> float:
	if _prepared_cache.is_empty() or record_interval == null: return 0.0
	return float(Recorder.recommend(_prepared_cache, record_interval.value).warmup_s)

## Rows of the current result: the ensemble mean or the recording.
func _result_rows() -> Array:
	if _result_kind == "ensemble" and not ensemble_result.is_empty(): return ensemble_result.rows
	return runner.recorder.rows_since(0)

func _update_effect() -> void:
	if effect_title == null or runner == null: return
	var ensemble: bool = _result_kind == "ensemble" and not ensemble_result.is_empty()
	var recorder = runner.recorder
	var count: int = ensemble_result.rows.size() if ensemble else recorder.row_count()
	var live: bool = not ensemble and recorder.active()
	var signature: Array = [ensemble, recorder.get_instance_id(), recorder.start_time_s, count, selected_channels(), loaded.size(), ensemble_result.get("wall_s", 0.0) if ensemble else 0.0]
	if signature == _effect_signature: return
	if live and count > 1 and Time.get_ticks_msec() - _effect_ms < 1000: return
	_effect_signature = signature
	_effect_ms = Time.get_ticks_msec()
	_effect = ShieldEffect.evaluate(_result_rows() if count > 1 else [], selected_channels(), _settle_s(), loaded)
	if live and _effect.get("ok", false): _effect["live"] = true
	_update_effect_card()

## The current ON/OFF effect ({ok, percent, err, ...}, see shield_effect.gd).
func effect_result() -> Dictionary:
	return _effect

func _update_effect_card() -> void:
	if effect_title == null: return
	var e := _effect if not _effect.is_empty() else {"ok": false, "reason": "empty"}
	var head := ShieldEffect.headline(e)
	if e.get("live", false): head += " · 중간 결과"
	effect_title.text = head
	effect_title.tooltip_text = "위성 OFF 구간 평균 대비 ON 구간 평균의 변화입니다. 괄호 안은 표준오차(1σ)이고, 변화가 그 2배보다 작으면 '불확도 안의 차이'로 표시합니다.
이동평균·누적 채널은 전환 전후가 섞이므로 같은 채널의 표본 값으로 계산합니다."
	var good: bool = e.get("ok", false) and e.get("significant", false)
	effect_title.theme_type_variation = "Title" if good or not e.get("ok", false) else "Secondary"
	effect_detail.text = ShieldEffect.detail(e)
	effect_detail.visible = not effect_detail.text.is_empty()
	var busy := runner != null and _busy()
	if protocol_button != null: protocol_button.disabled = busy
	if pin_button != null:
		var rows := _export_rows() if runner != null else 0
		pin_button.disabled = busy or rows < 2 or _is_pinned()
		pin_button.text = "기준으로 고정됨" if rows >= 2 and _is_pinned() else "기준으로 고정"

func open_channel_picker() -> void:
	channel_picker.open_with(selected_channels())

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
	channel_menu.text = "채널 선택 · %d" % keys.size()
	for child in channel_chips.get_children(): channel_chips.remove_child(child); child.queue_free()
	for key in keys:
		var zero := _expect_zero(key)
		var chip := Button.new(); chip.theme_type_variation = "Chip"; chip.text = "%s%s  ✕" % [_short_label(Recorder.channel(key).label, CHIP_MAX - (6 if zero else 0)), " · 0 예상" if zero else ""]
		chip.tooltip_text = Recorder.channel(key).label + "\n" + ChannelDocs.describe(key) + ("\n행성 자기장이 켜져 있어 입자가 표면에 닿지 않으므로 이 채널은 0이 됩니다. '측정' 항목에서 행성 자기장을 끄거나 근접 영역 밀도 비를 쓰세요." if zero else "") + "\n클릭하면 목록에서 뺍니다"
		chip.pressed.connect(func(): _channels.erase(key); _channels_changed())
		channel_chips.add_child(chip)
	_graph_dirty = true
	_table_signature = []
	_summary_signature = []
	_sync_purpose_ui()
	_update_record_note()
	if not loaded.is_empty(): _compare_changed()
	_mark_prefs()

## The purpose dropdown follows the selection: a set when it matches exactly, else "사용자 지정".
## Surface / inflow channels are 0 by design while the planet's own field is on.
func _expect_zero(key: String) -> bool:
	return bool(config.get("planet_field_enabled", false)) and Experiments.needs_surface(key)

var _chip_field_on: Variant = null

func _sync_purpose_ui() -> void:
	if record_purpose == null: return
	var id := Experiments.matching(selected_channels())
	var index := Experiments.ids().find(id)
	record_purpose.select(index if index >= 0 else Experiments.SETS.size())
	var entry := Experiments.find(id)
	record_purpose_note.text = "%s\n방법: %s" % [entry.question, entry.tip] if not entry.is_empty() else "선택한 채널이 어떤 측정 목적과도 일치하지 않습니다. 그래프 탭의 '채널 선택'에서 직접 고른 채널입니다."

func set_include_all_channels(on: bool) -> void:
	include_all_channels = on
	for check in [export_all_check, export_all_files]:
		if check != null and check.button_pressed != on: check.set_pressed_no_signal(on)
	_mark_prefs()

## Options of the CSV / JSON export: the selected channels (empty list = every channel) and the channels of the summary.
func export_options() -> Dictionary:
	var keys := selected_channels()
	if keys.is_empty(): keys = Recorder.DEFAULT_CHANNELS.duplicate()
	return {"keys": [] if include_all_channels else keys, "summary": keys}

## Chip text. Channel variants differ only in their suffix ("· 구간", "· 구간 · 이동평균", "· 누적"), so a long
## name is shortened in its first part and the suffix always stays readable.
const CHIP_MAX := 22
static func _short_label(text: String, limit: int = CHIP_MAX) -> String:
	if text.length() <= limit: return text
	var parts := text.split(" · ")
	if parts.size() < 2: return text.left(limit - 1) + "…"
	var suffix := " · ".join(parts.slice(1))
	var room := limit - suffix.length() - 4
	var head := parts[0] if parts[0].length() <= room else parts[0].left(maxi(room, 4)) + "…"
	return head + " · " + suffix

func _channel_index(key: String) -> int:
	for i in range(Recorder.CHANNELS.size()):
		if Recorder.CHANNELS[i].key == key: return i
	return -1

func _build_compare_tab() -> void:
	var tab := _tab("비교")
	var row := HFlowContainer.new(); tab.add_child(row)
	_button(row, "현재 기록 고정", pin_current_recording, "", "현재 기록을 파일 없이 비교 목록에 추가합니다. 위성을 바꿔 다시 기록하면 겹쳐 볼 수 있습니다.")
	_button(row, "기록 불러오기", open_compare_dialog, "", "내보낸 기록이나 반복 실행 JSON을 불러와 겹쳐 봅니다")
	_button(row, "모두 지우기", clear_loaded)
	_button(row, "비교 PNG", export_compare_png, "", "비교 그래프를 밝은 배경 PNG로 저장")
	compare_status = _label(tab, "", "Warn"); compare_status.visible = false; compare_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	compare_empty = _label(tab, "비교할 기록이 없습니다. '현재 기록 고정'으로 지금 기록을 기준으로 남기거나, 내보낸 JSON을 불러와 현재 기록과 겹쳐 비교하세요.", "Hint", true)
	var scroll := ScrollContainer.new(); scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL; scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tab.add_child(scroll)
	compare_list = VBoxContainer.new(); compare_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	compare_list.add_theme_constant_override("separation", 12)
	scroll.add_child(compare_list)
	file_dialog = FileDialog.new(); file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES; file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.title = "기록 JSON 선택"; file_dialog.ok_button_text = "열기"; file_dialog.cancel_button_text = "취소"; file_dialog.filters = PackedStringArray(["*.json ; 기록 JSON"]); file_dialog.current_dir = IO.directory()
	file_dialog.files_selected.connect(load_recordings)
	add_child(file_dialog)

func _build_table_tab() -> void:
	var tab := _tab("표")
	summary_head = _label(tab, "결과 요약", "Accent"); summary_head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary_tree = Tree.new(); summary_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL; summary_tree.size_flags_stretch_ratio = 0.75; summary_tree.custom_minimum_size.y = 110
	summary_tree.hide_root = true; summary_tree.select_mode = Tree.SELECT_ROW; summary_tree.column_titles_visible = true; summary_tree.columns = 6
	var titles := ["채널", "판정", "값", "불확도", "표준편차", "입자 수"]
	var tips := ["선택한 채널", "신뢰 가능: 불확도 10 % 이하 / 참고용: 10~30 % / 표본 부족: 30 % 초과 또는 입자 0개 / 도달 없음: 상류 기준 입자는 충분한데 도달한 입자가 0개 / 해당 없음: 개수나 점검 값이라 판정하지 않음", "누적 채널은 마지막 값이고, 그 외 채널은 기록 구간의 평균입니다(반복 실행은 실행들의 평균).", "상대 불확도: 값의 통계적 불확실성을 값에 대한 비율로 나타낸 것입니다. 작을수록 믿을 수 있습니다.", "표본 값들의 표준편차입니다(반복 실행은 실행 사이의 표준편차이며, 누적 채널에는 없습니다).", "이 값을 계산하는 데 쓰인 추적 입자의 수입니다. 많을수록 정확합니다."]
	for i in range(6):
		summary_tree.set_column_title(i, titles[i]); summary_tree.set_column_title_tooltip_text(i, tips[i])
		summary_tree.set_column_expand(i, i == 0); summary_tree.set_column_clip_content(i, true)
		summary_tree.set_column_custom_minimum_width(i, [100, 66, 62, 62, 62, 52][i])
	summary_tree.item_selected.connect(_summary_selected)
	summary_tree.visible = false
	tab.add_child(summary_tree)
	summary_note = _label(tab, "", "Hint", true)
	table_info = _label(tab, "기록 표본이 없습니다.", "Muted")
	table_tree = Tree.new(); table_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL; table_tree.hide_root = true; table_tree.select_mode = Tree.SELECT_ROW
	table_tree.column_titles_visible = true; table_tree.columns = 1
	tab.add_child(table_tree)

func _kv(parent: Control, rows: Array) -> Dictionary:
	var grid := GridContainer.new(); grid.columns = 3; grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("v_separation", 6); parent.add_child(grid)
	var values := {}
	for item in rows:
		var name := _label(grid, item[1], "Secondary"); name.size_flags_horizontal = Control.SIZE_EXPAND_FILL; name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; name.custom_minimum_size.x = 60; name.tooltip_text = item[1]; name.mouse_filter = Control.MOUSE_FILTER_PASS
		values[item[0]] = _fixed(_label(grid, "—", ""), 104)
		_fixed(_label(grid, item[2], "Unit"), 62, HORIZONTAL_ALIGNMENT_LEFT)
	return values

func _build_live_tab() -> void:
	var box := _scroll(_tab("실시간"))
	var card := PanelContainer.new(); card.theme_type_variation = "Raised"; box.add_child(card)
	var inner := VBoxContainer.new(); card.add_child(inner)
	_label(inner, "측정 · 현재 상태", "Muted")
	live = _kv(inner, [["shield", "위성", ""], ["flux", "입자 플럭스 · 누적 평균", "m⁻²s⁻¹"], ["energy", "에너지 플럭스", "W/m²"], ["crossing", "통과 추적 입자", "개"], ["pressure", "동압", "nPa"], ["active", "활성 추적 입자", "개"], ["influence", "위성 영향 반경", "Rp"], ["overflow", "수치 한도 제외", "개"]])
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
	theory_values = _kv(inner, [["balance", "필요 원천장 B", "nT"], ["boundary", "압축 경계장 2B", "nT"], ["bubble", "현재 자기 거품 반경", "Rp"], ["shadow", "그림자 길이", "Rp"], ["shadow_half", "행성의 그림자 반폭", "Rp"], ["required_radius", "보호 단면에 필요한 반경", "Rp"], ["required_moment", "필요 모멘트", "A·m²"], ["ratio", "지구 모멘트 대비", "배"], ["slope", "재충전 기울기 cₛ/U", ""]])
	var note := _label(inner, "이상적인 토로이드는 코일 바깥의 자기장이 0입니다.", "Hint")
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL

func _export_graph(chart: Control, name: String, png: bool) -> void:
	var path := IO.directory().path_join(name + "-" + IO.stamp() + (".png" if png else ".csv"))
	var error := GraphExport.save_png(chart, path) if png else GraphExport.save_csv(chart, path)
	if error.is_empty(): _done("그래프를 저장했습니다", path)
	else: _fail("그래프를 저장하지 못했습니다", error)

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
		_add_loaded(rec)
	compare_status.text = "\n".join(messages)
	compare_status.visible = not messages.is_empty()
	if not messages.is_empty(): _message(_explain(messages[0]), "warn")
	_compare_changed()
	_mark_prefs()
	return messages

func _add_loaded(rec: Dictionary) -> void:
	var used: Array = []
	for item in loaded: used.append(item.color)
	rec["color"] = Recorder.CURRENT_COLOR
	for color in Recorder.COMPARE_COLORS:
		if not color in used: rec["color"] = color; break
	loaded.append(rec)

func _current_signature() -> Array:
	if _result_kind == "ensemble" and not ensemble_result.is_empty(): return ["ensemble", ensemble_result.get("wall_s", 0.0)]
	return [runner.recorder.get_instance_id(), runner.recorder.start_time_s, runner.recorder.row_count()]

func _is_pinned() -> bool:
	return not _pinned_signature.is_empty() and _pinned_signature == _current_signature()

## Keeps the current result in the comparison without a file: the same shape as a loaded recording.
func pin_current_recording() -> void:
	if _busy(): _message("기록이 끝난 뒤 고정하세요.", "warn"); return
	var rows := _result_rows()
	if rows.size() < 2: _message("고정할 기록이 없습니다. 먼저 기록하세요.", "warn"); return
	if _is_pinned(): _message("이 기록은 이미 기준으로 고정되어 있습니다."); return
	if loaded.size() >= Recorder.MAX_LOADED: _message("비교할 수 있는 기록은 최대 %d개입니다. '비교' 탭에서 하나를 지우세요." % Recorder.MAX_LOADED, "warn"); return
	var ensemble: bool = _result_kind == "ensemble" and not ensemble_result.is_empty()
	var recorder = runner.recorder
	var events: Array = (ensemble_result.events if ensemble else recorder.events_copy()).duplicate(true)
	var start_on: bool = ShieldEffect.state_of(rows[0]) != 0
	_pin_count += 1
	var states := ShieldEffect.by_state(rows, "elapsed_s", 0.0)
	var state_text := "ON/OFF" if states.on.n > 0 and states.off.n > 0 else ("ON" if states.on.n > 0 else "OFF")
	var rec := {"name": "기준 %d · 위성 %s" % [_pin_count, state_text], "path": "", "kind": "ensemble" if ensemble else "recording", "state": "pinned", "minor": Recorder.SCHEMA_MINOR,
		"duration_s": float(rows.back().elapsed_s), "interval_s": float(rows[1].elapsed_s) - float(rows[0].elapsed_s), "dt_s": float(_prepared_cache.get("dt_s", LabConfig.DT_S)), "warmup_s": record_warmup.value,
		"sample_count": rows.size(), "config": config.duplicate(true), "settings": {}, "schedule": [], "channels": rows[0].keys(), "rows": rows.duplicate(true), "events": events, "start_shield_on": start_on, "pinned": true}
	if ensemble: rec["std_rows"] = ensemble_result.std_rows.duplicate(true)
	_add_loaded(rec)
	_pinned_signature = _current_signature()
	_effect_signature = []
	_compare_changed()
	_update_effect_card()
	_message("'%s'을(를) 비교 기준으로 고정했습니다. 위성을 바꿔 다시 기록하면 겹쳐 보고 효과를 계산합니다(파일로 남기려면 내보내기)." % rec.name)

## One click: OFF → ON → OFF → ON with the recommended warm-up; segments long enough for the particles to follow.
func start_on_off_protocol() -> void:
	if _busy(): _message("기록이 끝난 뒤 시작하세요.", "warn"); return
	var recommended: Dictionary = Recorder.recommend(_prepared(config), record_interval.value)
	var interval: float = recommended.interval_s
	var settle := float(recommended.warmup_s)
	var segment: float = maxf(maxf(ceilf(2.0 * settle / interval) * interval, 20.0 * interval), 120.0)
	var plan: Array = []
	for i in range(4): plan.append({"elapsed_s": i * segment, "shield_on": i % 2 == 1})
	var current: Array = schedule_editor.get_events()
	var same := current.size() == plan.size()
	for i in range(mini(current.size(), plan.size())): same = same and absf(float(current[i].elapsed_s) - plan[i].elapsed_s) < 1e-6 and bool(current[i].shield_on) == plan[i].shield_on
	if not current.is_empty() and not same:
		var choice := await ask("스케줄을 바꿀까요?", "기록 설정의 위성 스케줄(%d개)을 OFF/ON 비교 스케줄로 바꿉니다." % current.size(), [{"id": "replace", "text": "바꾸고 기록"}], "취소")
		if choice != "replace": return
	if not _debounce.is_stopped(): reset_simulation()
	apply_recommended()
	build_protocol(segment, segment, 2, true)
	tabs.current_tab = 0
	_message("ON/OFF 비교 기록 · 구간 %s s × 4 (OFF→ON→OFF→ON) · 전환 직후 %s s는 효과 계산에서 뺍니다." % [_short(segment), _short(minf(settle, 0.5 * segment))])
	await start_recording()

func remove_loaded(index: int) -> void:
	if index < 0 or index >= loaded.size(): return
	if loaded[index].get("pinned", false): _pinned_signature = []
	loaded.remove_at(index)
	_compare_changed()

func clear_loaded() -> void:
	loaded.clear()
	_pinned_signature = []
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
		var fallback: String = item.path.get_file().get_basename() if not str(item.path).is_empty() else str(item.name)
		name_edit.text_changed.connect(func(text: String): item.name = text if not text.strip_edges().is_empty() else fallback; _graph_dirty = true)
		if item.get("pinned", false): name_edit.tooltip_text = "앱 안에 고정한 기록입니다(파일 아님). 앱을 닫으면 사라집니다."
		_button(row, "✕", func(): remove_loaded(loaded.find(item)), "ToolButton", "이 기록 제거")
		var info := _label(card, Recorder.describe(item, config), "Hint", true)
		info.tooltip_text = "이름 칸을 고치면 범례가 바뀝니다."
		var missing: Array = []
		for key in selected_channels():
			if not key in item.channels: missing.append(Recorder.channel(key).label)
		if not missing.is_empty():
			_label(card, "이 파일에는 선택한 채널 %d개가 들어 있지 않아 그래프에 나타나지 않습니다: %s%s" % [missing.size(), ", ".join(PackedStringArray(missing.slice(0, 3))), " …" if missing.size() > 3 else ""], "Warn", true)

func export_compare_png() -> void:
	var keys := selected_channels()
	var path := IO.directory().path_join("compare-" + IO.stamp() + ".png")
	var error: String = runner.recorder.save_png(path, keys if not keys.is_empty() else Recorder.DEFAULT_CHANNELS, loaded)
	if error.is_empty(): _done("비교 그래프를 저장했습니다", path)
	else: _fail("비교 그래프를 저장하지 못했습니다", error)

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
	if spin.has_meta("slider"): spin.get_meta("slider").editable = enabled
	if spin.has_meta("row"): spin.get_meta("row").modulate = Color(1, 1, 1, 1.0 if enabled else 0.6)

func _sync_preset() -> void:
	var rp: float = config.sat_distance_m / config.radius_m
	var index := 3
	if absf(rp - 12.0) < 1e-6: index = 0
	elif absf(config.sat_distance_m - 42164000.0) < 1.0: index = 1
	elif absf(config.sat_distance_m - 1.5e9) < 1.0: index = 2
	preset.select(index)

func _sync_inputs() -> void:
	_sync = true
	var busy: bool = runner != null and _busy()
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
	_sync_preset()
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

# ---------- undo / redo of configuration edits ----------

const PARAM_TITLES := {"sat_moment_am2": "자기 모멘트", "geometry": "위성 형상", "measurement_kind": "보호 대상", "planet_field_enabled": "행성 고유 자기장"}

func _title_of(key: String) -> String:
	if inputs.has(key) and inputs[key].has_meta("title"): return inputs[key].get_meta("title")
	return PARAM_TITLES.get(key, Lang.param(key))

## Records the edit that turned `before` into the current config. Edits of one key that follow each
## other (slider drag, repeated spin steps) become one undo step.
func _record_edit(label: String, key: String, before: Dictionary) -> void:
	if _applying_snapshot: return
	var now := Time.get_ticks_msec()
	var merge := key == _edit_key and (_slider_dragging or now - _edit_ms < 800)
	undo.push(label, key, before, config.duplicate(true), merge)
	_edit_key = key; _edit_ms = now

func can_undo() -> bool:
	return runner != null and not _busy() and undo.can_undo()

func can_redo() -> bool:
	return runner != null and not _busy() and undo.can_redo()

func undo_edit() -> void:
	if not can_undo(): return
	var entry: Dictionary = undo.step_back()
	_apply_snapshot(entry.before, "실행 취소: " + entry.label)

func redo_edit() -> void:
	if not can_redo(): return
	var entry: Dictionary = undo.step_forward()
	_apply_snapshot(entry.after, "다시 실행: " + entry.label)

func _apply_snapshot(snapshot: Dictionary, message: String, restart: bool = true) -> void:
	_applying_snapshot = true
	var keep_shield: bool = config.shield_on
	config = snapshot.duplicate(true)
	config.shield_on = keep_shield
	_edit_key = ""
	_sync_inputs(); _update_theory()
	if restart: _debounce.start()
	_applying_snapshot = false
	_message(message)

func set_parameter(key: String, value: Variant, live_apply: bool = false) -> void:
	if _busy():
		_message("기록 중에는 설정을 바꿀 수 없습니다. 기록을 멈춘 뒤 바꾸세요.", "warn"); _sync_inputs(); return
	var before := config.duplicate(true)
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
	if not error.is_empty(): _message(_explain(error), "error"); _sync_inputs(); return
	if live_apply and runner.sim != null and _debounce.is_stopped():
		var patch := {key: candidate[key]}
		if key in ["sat_moment_am2", "sat_radius_m", "geometry"]: patch.sat_ampere_turns = candidate.sat_ampere_turns
		error = runner.apply_satellite(patch)
		if not error.is_empty(): _message(_explain(error), "error"); _sync_inputs(); return
		_message("위성 변경을 적용했습니다. 입자는 유지되고 새 측정 구간이 시작됩니다(영역이 넓어지면 과도 상태가 포함될 수 있습니다).")
	else: _debounce.start()
	config = candidate
	_record_edit("%s 변경" % _title_of(key), key, before)
	_sync_inputs()
	if key in ["density_1au_m3", "speed_m_s", "temperature_1au_k", "imf_1au_t"]: wind_option.select(LEVELS.size())
	_update_theory()

## Validates and applies a whole new configuration as one undoable step (group resets).
func _commit_config(candidate: Dictionary, label: String, key: String, before: Dictionary) -> void:
	var error := Config.validate(_prepared(candidate))
	if not error.is_empty(): _message(_explain(error), "error"); return
	config = candidate
	_record_edit(label, key, before)
	_sync_inputs(); _update_theory(); _debounce.start()
	_message(label)

func reset_box_overrides() -> void:
	request_reset_group("box")

func request_reset_group(group: String) -> void:
	if group == "display": reset_display(); return
	if group == "record": reset_record_settings(); return
	if _busy(): _message("기록 중에는 설정을 바꿀 수 없습니다.", "warn"); return
	var before := config.duplicate(true)
	var d := default_config()
	var c := config.duplicate(true)
	match group:
		"planet":
			var distance_rp: float = c.sat_distance_m / c.radius_m
			c = Config.planet(c, "Earth")
			c.sat_distance_m = distance_rp * c.radius_m
			c.planet_field_enabled = true
		"wind":
			for key in ["density_1au_m3", "speed_m_s", "temperature_1au_k", "electron_temperature_1au_k", "imf_1au_t", "imf_angle_deg", "imf_elevation_deg"]: c[key] = d[key]
			c.erase("omni_utc_s")
		"satellite":
			for key in ["geometry", "sat_moment_am2", "sat_angle_deg", "sat_radius_m", "sat_ampere_turns"]: c[key] = d[key]
			c.sat_distance_m = 12.0 * c.radius_m; c.placement = "Fixed axis"; c.sat_y_m = 0.0
		"gate":
			for key in ["measurement_kind", "measurement_halfheight_r", "measurement_x_r", "seed"]: c[key] = d[key]
			c.planet_field_enabled = c.planet == "Earth"
		"box":
			for key in ["box_halfheight_override_r", "box_upstream_override_r", "box_downstream_override_r", "box_tracers_override"]: c[key] = d[key]
	_commit_config(c, "기본값으로 되돌림: %s" % SECTIONS[GROUPS.find(group)], "reset:" + group, before)

func reset_display() -> void:
	for key in _layer_checks: _layer_checks[key].button_pressed = true
	set_dark(true)
	set_ui_scale(0.0)
	_message("표시 설정을 기본값으로 되돌렸습니다.")

## Schedule of the recording: [{elapsed_s, shield_on}] (the editor shows it).
func set_schedule(list: Array) -> void:
	schedule_editor.set_events(list)
	_graph_dirty = true; _update_record_note(); _nav_refresh(); _mark_prefs()

## The protocol helper of the editor: off for off_s, on for on_s, repeated; the recording time follows.
func build_protocol(off_s: float, on_s: float, repeats: int, start_off: bool = true) -> void:
	schedule_editor.off_spin.value = off_s; schedule_editor.on_spin.value = on_s; schedule_editor.repeat_spin.value = repeats; schedule_editor.start_off.button_pressed = start_off
	schedule_editor.build_protocol()

## Splitter positions (offsets in UI pixels from the default position).
func set_split_offsets(outer: int, main: int, centre: int) -> void:
	outer_split.split_offset = outer; main_split.split_offset = main; centre_split.split_offset = centre
	_mark_prefs()

func open_menu() -> void:
	menu_button.show_popup()

func open_compare_dialog() -> void:
	file_dialog.popup_centered_ratio(0.7)

func set_runs(count: int) -> void:
	record_runs.value = count

func set_speed(value: float) -> void:
	speed_spin.value = value

## Sets the recorder fields in one call (scripts, tests, the capture host).
func set_record_settings(duration: float, interval: float, warmup: float, fast: bool = false) -> void:
	record_duration.value = duration; record_interval.value = interval; record_warmup.value = warmup; record_fast.button_pressed = fast

func reset_record_settings() -> void:
	if _busy(): _message("기록 중에는 설정을 바꿀 수 없습니다.", "warn"); return
	_reset_recorder_fields()
	_message("기록 설정을 기본값(권장값)으로 되돌렸습니다.")

func _reset_recorder_fields() -> void:
	var d: Dictionary = Prefs.defaults().recorder
	record_duration.value = d.duration; record_interval.value = d.interval; record_fast.button_pressed = d.fast
	record_runs.value = d.runs; record_gate.value = d.gate_fraction
	for i in range(3): record_zones[i].value = d.zones[i]
	schedule_editor.set_events([])
	apply_recommended()

## Everything the user can set (calculation, recording, layers, channels) back to the start state.
func reset_all_defaults() -> void:
	config = default_config()
	config.shield_on = shield_switch.button_pressed
	undo.clear(); _edit_key = ""
	var d: Dictionary = Prefs.defaults()
	_reset_recorder_fields()
	for key in _layer_checks: _layer_checks[key].button_pressed = true
	_channels = Recorder.DEFAULT_CHANNELS.duplicate()
	set_include_all_channels(false)
	speed_spin.value = d.speed
	_channels_changed()
	_sync_inputs()
	reset_simulation()
	view.focus_all()
	_message("모든 설정을 기본값으로 되돌렸습니다.")

func request_reset_all() -> void:
	if _busy(): _message("기록 중에는 되돌릴 수 없습니다. 먼저 기록을 멈추세요.", "warn"); return
	var sure := await ask("모든 설정을 기본값으로 되돌릴까요?", "계산 설정, 기록 설정(스케줄 포함), 표시 레이어, 채널이 처음 상태로 돌아가고 실행 취소 기록도 지워집니다. 입자 계산은 처음부터 다시 시작합니다.", [{"id": "reset", "text": "모두 되돌리기"}])
	if sure != "reset": return
	if not await _guard_unsaved("되돌리기"): return
	if not await _guard_recording("되돌리기"): return
	reset_all_defaults()

func select_planet(index: int) -> void:
	if _busy():
		_message("기록 중에는 행성을 바꿀 수 없습니다.", "warn"); _sync_inputs(); return
	if _sync or index < 0 or index >= PLANET_CHOICES.size(): return
	var before := config.duplicate(true)
	var distance_rp: float = config.sat_distance_m / config.radius_m
	var candidate := Config.planet(config, PLANET_CHOICES[index])
	candidate.sat_distance_m = distance_rp * candidate.radius_m
	candidate.placement = "Fixed axis"; candidate.sat_y_m = 0.0; candidate.planet_field_enabled = candidate.planet == "Earth"
	if candidate.planet != "Earth": candidate.erase("omni_utc_s")
	var error := Config.validate(_prepared(candidate))
	if not error.is_empty(): _message(_explain(error), "error"); _sync_inputs(); return
	config = candidate
	_record_edit("행성 변경: " + planet_option.get_item_text(index), "planet", before)
	_sync_inputs(); _update_theory(); _debounce.start()

func _prepared(c: Dictionary) -> Dictionary:
	return LabConfig.prepare(c)

func select_preset(index: int) -> void:
	if _sync or index < 0 or index > 2: return
	if _busy(): _message("기록 중에는 위치를 바꿀 수 없습니다.", "warn"); _sync_preset(); return
	if index in [1, 2] and config.planet != "Earth": _message("정지궤도와 L1 바로가기는 지구에서만 사용할 수 있습니다.", "warn"); _sync_preset(); return
	if not await _guard_recording("위치 바꾸기"):
		_sync_preset(); return
	var before := config.duplicate(true)
	config.sat_distance_m = [12.0 * config.radius_m, 42164000.0, 1.5e9][index]
	config.placement = "Fixed axis"; config.sat_y_m = 0.0
	_record_edit("위성 위치: " + preset.get_item_text(index), "preset", before)
	_sync_inputs(); reset_simulation(); view.focus_all()
	preset.select(index)

func _update_switch_text() -> void:
	shield_switch.text = "위성 ON" if shield_switch.button_pressed else "위성 OFF"

func _shield_toggled(value: bool) -> void:
	if _sync: return
	var error: String = runner.set_shield(value)
	if not error.is_empty():
		_message(_explain(error), "warn")
		shield_switch.set_pressed_no_signal(config.shield_on)
		_update_switch_text()
		return
	config.shield_on = value
	_update_switch_text()
	_update_theory()
	_message("위성을 %s. 시간과 입자는 그대로 이어집니다." % ("켰습니다" if value else "껐습니다"))

func reset_simulation() -> void:
	if _debounce != null: _debounce.stop()
	if _busy(): _message("기록 중에는 초기화할 수 없습니다. 먼저 기록을 멈추세요.", "warn"); return
	var was_playing: bool = runner.playing
	runner.set_playing(false)
	config = _prepared(config)
	var error: String = runner.configure(config)
	if not error.is_empty(): _fail("계산을 시작할 수 없습니다", error); return
	_error_active = false
	ensemble_result = {}; _result_kind = "recording"
	if banner != null and banner.visible and banner.kind == "error" and banner.title.begins_with("계산"): banner.dismiss()
	view.clear_trails()
	_update_theory(); _sync_inputs()
	runner.set_playing(was_playing)
	_sync_play_button()

## A parameter edit restarts the run 0.3 s later; if that would discard an unexported recording the user is asked.
func _debounced_reset() -> void:
	if export_pending and not _busy():
		var before: Dictionary = undo.undo_list.back().before if not undo.undo_list.is_empty() else {}
		if not await _guard_recording("계속"):
			if not before.is_empty(): undo.step_back(); _apply_snapshot(before, "변경을 취소했습니다. 기록은 그대로입니다.", false)
			return
	reset_simulation()

func request_reset() -> void:
	if not await _guard_recording("초기화"): return
	reset_simulation()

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
	nav.set_sub(6, "%s s · 간격 %s s%s%s%s" % [_short(record_duration.value), _short(record_interval.value), " · 고속" if record_fast.button_pressed else "", " · ×%d회" % int(record_runs.value) if int(record_runs.value) > 1 else "", " · 스케줄 %d" % schedule_editor.events.size() if not schedule_editor.events.is_empty() else ""])
	nav.set_sub(7, settings_path.text.get_file() + (" · 변경됨" if dirty else ""))
	nav.set_mark(7, dirty)

func _update_theory() -> void:
	if regime_title == null: return
	theory = Scaling.summary(config, config.measurement_halfheight_r * config.radius_m)
	var regime: Dictionary = theory.regime
	regime_title.text = regime.title
	regime_title.theme_type_variation = "Warn" if regime.id in ["fluid", "transition"] else "Title"
	regime_values.text = "시험 입자 %s · 이론 %s\n거품 %s km · dᵢ %s km · rɡ %s km" % [regime.particle, regime.theory, _fmt(theory.bubble_m / 1000), _fmt(regime.ion_inertial_m / 1000), _fmt(regime.boundary_gyroradius_m / 1000)]
	var detail: String = SHORT_REGIME.get(regime.id, SHORT_REGIME.none)
	if not config.planet_field_enabled: detail += "\n화성과 금성의 전리층 유도 자기권은 계산에 포함되지 않아, 위성 OFF일 때의 입자 노출이 실제보다 크게 나올 수 있습니다."
	regime_detail.text = detail
	regime_card.tooltip_text = regime.detail + "\n" + "\n".join(regime.notes)
	_set_hint(pressure_label, "동압 %s nPa · 총압 %s nPa" % [_fmt(theory.wind.dynamic_pressure_pa * 1e9), _fmt(theory.wind.total_pressure_pa * 1e9)])
	_set_hint(planet_warning, "행성 자기장 ON · 행성 쌍극자, 위성 자기장, IMF를 겹쳐 계산합니다" if config.planet_field_enabled else "위성 단독 조건 · 행성 자기장은 끄고, 행성 몸체의 입자 흡수만 계산합니다")
	var prepared := _prepared(config)
	_prepared_cache = prepared
	if _chip_field_on != null and _chip_field_on != bool(config.planet_field_enabled): _channels_changed()
	_chip_field_on = bool(config.planet_field_enabled)
	_refresh_dirty(prepared)
	_mark_prefs()
	_update_recommend_hint()
	_update_record_note()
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
	var references: Array = [{"axis": 1, "value": 8e22, "label": "지구 모멘트"}]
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
	_status_text(time_label, "계산 시간 %s s" % _fmt(frame.elapsed_s))
	time_label.tooltip_text = "시뮬레이션 시계: 마지막 초기화 이후 계산한 시간입니다(기록 경과 시간과 다릅니다).\n태양 방출 기준 절대 시각: %.3f s\n계산 방식: %s · %s" % [frame.time_s, backend_label.text, perf_label.text]
	_status_text(particles_label, "입자 %d" % frame.points.size())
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
	warn.text = "주의: 수치 한도로 제외된 입자가 측정 통과 입자의 5%를 넘었습니다."

func _update_probe() -> void:
	if probe_label == null or view == null or probe.is_empty(): return
	var p: Dictionary = view.observation_values()
	if p.is_empty(): return
	probe_label.text = "(%s, %s) Rp · %s nT" % [_fmt(p.x_r), _fmt(p.y_r), _fmt(p.total_t * 1e9)]
	probe_label.tooltip_text = "관측점 (화면을 클릭해 옮깁니다)\n위치 (%s, %s) Rp · 합성 |B| %s nT\n행성 %s · 위성 %s · IMF %s nT" % [_fmt(p.x_r), _fmt(p.y_r), _fmt(p.total_t * 1e9), _fmt(p.planet_t * 1e9), _fmt(p.satellite_t * 1e9), _fmt(p.imf_t * 1e9)]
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
	_graph_dirty = true
	_compare_changed()
	_nav_refresh()
	_message("%s 테마로 바꿨습니다. 시뮬레이션 화면은 어둡게 유지됩니다." % ("어두운" if dark else "밝은"))
	_mark_prefs()

# ---------- recording ----------

func _ensemble_running() -> bool:
	return runner != null and runner.ensemble != null and runner.ensemble.state == "running"

## Recording (live or fast) or ensemble in progress: the configuration is locked.
func _busy() -> bool:
	return runner != null and (runner.recording_busy() or _ensemble_running())

func toggle_recording() -> void:
	if _busy(): stop_recording()
	else: start_recording()

func record_options() -> Dictionary:
	var zones: Array = []
	for spin in record_zones: zones.append(spin.value)
	return {"smooth_window": int(record_smooth.value), "gate_fraction": record_gate.value, "zones_rp": zones, "schedule": schedule_editor.get_events()}

## "" or a Korean message about why the recorder settings cannot be used (row limit, step multiple, schedule).
func record_problem() -> String:
	var dt: float = float(_prepared_cache.get("dt_s", LabConfig.DT_S))
	var duration := record_duration.value
	var interval := record_interval.value
	var steps := interval / dt
	if steps < 1.0 - 1e-9 or absf(steps - roundf(steps)) > 1e-6: return "표본 간격은 계산 단계(%s s)의 정수배여야 합니다." % _short(dt)
	if duration < interval - 1e-9: return "기록 시간은 표본 간격 이상이어야 합니다."
	var count := int(floorf(duration / interval + 1e-9))
	if count + 1 > Recorder.MAX_ROWS:
		var suggestion := ceilf(duration / float(Recorder.MAX_ROWS - 1) / dt) * dt
		return "표본이 %d개로 한도(%d개)를 넘습니다. 표본 간격을 %s s 이상으로 늘리거나 기록 시간을 줄이세요." % [count + 1, Recorder.MAX_ROWS, _short(suggestion)]
	var schedule_error: String = schedule_editor.validate(float(count) * interval, dt)
	if not schedule_error.is_empty(): return schedule_error
	return ""

func _update_record_note() -> void:
	if record_note == null: return
	var problem := record_problem()
	record_note.text = problem; record_note.visible = not problem.is_empty()
	_update_record_hint()

## Everything the non-blocking recording hints depend on.
func _hint_context() -> Dictionary:
	var wanted := 0.0
	if not _prepared_cache.is_empty(): wanted = float(Recorder.recommend(_prepared_cache, record_interval.value).warmup_s)
	var engine = runner.sim.engine if runner != null and runner.sim != null else null
	return {"selected": selected_channels(), "warmup_s": record_warmup.value, "recommended_warmup_s": wanted, "sim_time_s": maxf(float(engine.time_s) - float(runner.origin_s), 0.0) if engine != null else 0.0,
		"planet_field_on": bool(config.get("planet_field_enabled", false)), "impacts": int(engine.impacts) if engine != null else -1}

## Advice about the warm-up and about channels that will probably stay empty (never blocks the recording).
func _update_record_hint() -> void:
	if record_hint == null: return
	var hints: Array = [] if _busy() else Experiments.record_hints(_hint_context())
	var text := "\n".join(PackedStringArray(hints))
	if record_hint.text != text: record_hint.text = text
	record_hint.visible = not text.is_empty()

func apply_recommended() -> void:
	var recommended: Dictionary = Recorder.recommend(_prepared(config), record_interval.value)
	record_warmup.value = recommended.warmup_s
	record_interval.value = recommended.interval_s
	record_smooth.value = recommended.smooth_window
	_message("권장값 적용: 준비 구간 %s s · 표본 간격 %s s · 이동평균 창 %d표본" % [_short(recommended.warmup_s), _short(recommended.interval_s), int(recommended.smooth_window)])

func _update_recommend_hint() -> void:
	if record_recommend_hint == null or _prepared_cache.is_empty(): return
	var recommended: Dictionary = Recorder.recommend(_prepared_cache, record_interval.value)
	var text := "권장: 준비 %s s · 창 %d표본" % [_short(recommended.warmup_s), int(recommended.smooth_window)]
	record_recommend_hint.text = text
	record_recommend_hint.tooltip_text = "%s\n준비 구간은 태양풍이 주입면에서 행성까지 가는 데 걸리는 시간의 1.25배로, 이동평균 창은 창 안에 추적 입자가 약 100개 들어오도록 정합니다." % text

func start_recording() -> void:
	if not await _guard_recording("기록 시작"): return
	if not _debounce.is_stopped(): reset_simulation()
	var problem := record_problem()
	if not problem.is_empty(): _fail("기록을 시작할 수 없습니다", problem); return
	var options := record_options()
	var runs := int(record_runs.value)
	if runs > 1:
		var failure: String = runner.start_ensemble(runs, record_duration.value, record_interval.value, record_warmup.value, options)
		if not failure.is_empty(): _fail("반복 실행을 시작할 수 없습니다", failure); return
		ensemble_result = {}; _result_kind = "ensemble_running"
		_error_active = false
		_apply_locks()
		_graph_dirty = true
		_message("반복 실행 시작 · %d회 · 고속 모드 · 표본 간격 %s s · 기록 시간 %s s" % [runs, _fmt(record_interval.value), _fmt(record_duration.value)])
		return
	var error: String = runner.start_recording(record_duration.value, record_interval.value, record_warmup.value, record_fast.button_pressed, options)
	if not error.is_empty(): _fail("기록을 시작할 수 없습니다", error); return
	ensemble_result = {}; _result_kind = "recording"
	_error_active = false
	_sync_play_button()
	_graph_dirty = true
	_message("기록 시작 · %s 모드 · 표본 간격 %s s · 기록 시간 %s s" % ["고속" if record_fast.button_pressed else "실시간", _fmt(record_interval.value), _fmt(runner.recorder.duration_s)])

## Stops after a confirmation: the recording (or the ensemble) is not finished yet.
func stop_recording() -> void:
	if not _busy(): return
	if _ensemble_running():
		var wish := await ask("반복 실행을 취소할까요?", "진행 중인 반복 실행(%d%%)이 취소되고 결과는 남지 않습니다." % int(round(100.0 * runner.ensemble.progress())), [{"id": "stop", "text": "반복 실행 취소"}], "계속 실행")
		if wish == "stop": stop_recording_now()
		return
	var status: Dictionary = runner.recorder.status()
	var choice := await ask("기록을 중지할까요?", "기록이 아직 끝나지 않았습니다 (%d%%). 중지해도 지금까지의 표본 %d개는 남아 내보낼 수 있습니다." % [int(round(100.0 * status.progress)), status.rows], [{"id": "stop", "text": "기록 중지"}], "계속 기록")
	if choice == "stop": stop_recording_now()

func stop_recording_now() -> void:
	if _ensemble_running():
		runner.cancel_ensemble()
		_apply_locks()
		_message("반복 실행을 취소했습니다.", "warn")
		return
	if not runner.recording_busy(): return
	runner.stop_recording()
	_sync_play_button()
	_message("기록을 중지했습니다. 지금까지의 표본은 내보낼 수 있습니다.")

func _apply_locks() -> void:
	var busy := _busy()
	record_stop_button.disabled = not busy
	for control in _locked_controls:
		if control is SpinBox:
			_set_row_enabled(control, not busy)
		elif control is HSlider or control is LineEdit: control.editable = not busy
		elif control is BaseButton: control.disabled = busy
	if schedule_editor != null: schedule_editor.set_locked(busy)
	_sync_inputs()
	_update_record_ui()
	_update_editor_bar()
	_update_effect_card()

func _recording_changed() -> void:
	if record_start_button == null: return
	_apply_locks()
	if not runner.playing: _sync_play_button()
	_graph_dirty = true
	var recorder = runner.recorder
	var status: Dictionary = recorder.status()
	match status.state:
		"idle":
			export_pending = false
			if not _ensemble_running(): ensemble_result = {}; _result_kind = "recording"
		"done":
			export_pending = status.rows > 0
			_message("기록 완료 · 표본 %d개 · 소요 시간 %.1f s (%s)" % [status.rows, status.wall_s, "고속" if recorder.fast else "실시간"])
		"cancelled":
			export_pending = status.rows > 0
			_message("기록 중지 · 표본 %d개" % status.rows)
		"error": _message("기록 오류: " + _explain(status.error), "error")

## The ensemble finished, was cancelled or failed (signal of the runner).
func _ensemble_changed() -> void:
	var e = runner.ensemble
	_apply_locks()
	_graph_dirty = true
	_table_signature = []
	if e == null: return
	match e.state:
		"done":
			ensemble_result = e.result; _result_kind = "ensemble"
			export_pending = true
			_message("반복 실행 완료 · 성공 %d/%d회 · 소요 시간 %.1f s" % [int(e.result.n_ok), int(e.result.n_runs), e.result.wall_s])
			if not e.result.failed.is_empty():
				var lines: PackedStringArray = []
				for item in e.result.failed: lines.append("실행 %d (seed %d): %s" % [int(item.index) + 1, int(item.seed), _explain(str(item.error))])
				_fail("일부 반복 실행이 실패했습니다 (%d/%d)" % [e.result.failed.size(), int(e.result.n_runs)], "\n".join(lines))
		"error":
			_result_kind = "recording"
			_fail("반복 실행에 실패했습니다", e.error)
		"cancelled":
			_result_kind = "recording"
			_message("반복 실행을 취소했습니다.", "warn")

func _ensemble_text() -> String:
	var parts: Array = runner.ensemble.run_progress()
	var finished := 0
	for p in parts: if p >= 1.0: finished += 1
	return "반복 %d/%d · %d%%" % [finished, parts.size(), int(round(100.0 * runner.ensemble.progress()))]

func _update_record_ui() -> void:
	_update_record_hint()
	var recorder = runner.recorder
	var status: Dictionary = recorder.status()
	var busy := _busy()
	var ensemble := _ensemble_running()
	record_progress.value = 100.0 * (runner.ensemble.progress() if ensemble else status.progress)
	record_progress.theme_type_variation = "RecProgress" if busy else ""
	record_start_button.theme_type_variation = "RecordActive" if busy else "RecordButton"
	record_start_button.disabled = busy
	if ensemble:
		record_start_button.text = "● " + _ensemble_text()
		var lines: PackedStringArray = []
		var parts: Array = runner.ensemble.run_progress()
		for i in range(parts.size()): lines.append("실행 %d: %s" % [i + 1, "완료" if parts[i] >= 1.0 else ("%d%%" % int(round(100.0 * parts[i])) if parts[i] > 0.0 else "대기")])
		record_start_button.tooltip_text = "\n".join(lines)
		return
	match status.state:
		"warmup": record_start_button.text = "준비 구간…"
		"recording":
			var elapsed: float = maxf(float(status.rows - 1) * recorder.interval_s, 0.0)
			record_start_button.text = "● %7.1f / %.1f s" % [elapsed, recorder.duration_s]
		_: record_start_button.text = "● 기록" if int(record_runs.value) <= 1 else "● 기록 ×%d" % int(record_runs.value)

func _message(message: String, kind: String = "info") -> void:
	if message_label == null: return
	message_label.text = message; message_label.tooltip_text = message
	message_label.theme_type_variation = {"error": "Danger", "warn": "Warn"}.get(kind, "StatusText")
	if kind == "error": _error_active = true

static func _explain(text: String) -> String:
	return Lang.explain(text)

## Error surface: status bar message plus a dismissible banner; `raw` is explained in Korean.
func _fail(title: String, raw: String = "", actions: Array = []) -> void:
	var detail := _explain(raw)
	_message("%s: %s" % [title, detail.split("\n")[0]] if not detail.is_empty() else title, "error")
	if banner != null: banner.show_message("error", title, detail, actions)

func _done(title: String, path: String, detail: String = "") -> void:
	_banner_folder = path.get_base_dir()
	_message("%s: %s" % [title, path])
	banner.show_message("info", title, detail if not detail.is_empty() else path, [{"id": "open_folder", "text": "폴더 열기"}])

func _runner_failed(text: String) -> void:
	_fail("계산 중 오류가 발생했습니다", text, [{"id": "reset", "text": "초기화"}])

func _banner_action(id: String) -> void:
	match id:
		"open_folder": OS.shell_open(_banner_folder)
		"reset":
			banner.dismiss()
			request_reset()

func _refresh_status() -> void:
	var recorder = runner.recorder
	var status: Dictionary = recorder.status()
	var text := "대기"
	var color: Color = LabTheme.palette(dark).muted
	var p: Dictionary = LabTheme.palette(dark)
	var ensemble := _ensemble_running()
	if _error_active: text = "오류"; color = p.red
	elif _export_busy: text = "내보내는 중"; color = p.accent
	elif ensemble: text = _ensemble_text(); color = p.red
	elif runner.recording_busy():
		text = "준비 구간" if status.state == "warmup" else "기록 중 %d%%" % int(round(100.0 * status.progress)); color = p.red
	elif runner.playing: text = "실행 중"; color = p.accent
	elif status.state == "done" or (_result_kind == "ensemble" and not ensemble_result.is_empty()): text = "완료"; color = p.text2
	elif status.state == "cancelled": text = "중지됨"; color = p.text2
	state_label.text = text
	state_dot.color = color
	var busy: bool = runner.recording_busy() or ensemble
	status_progress.visible = busy or _export_busy
	if ensemble: status_progress.value = 100.0 * runner.ensemble.progress()
	elif runner.recording_busy(): status_progress.value = 100.0 * status.progress

func _update_graph() -> void:
	var recorder = runner.recorder
	var state: Dictionary = recorder.status()
	var ensemble: bool = _result_kind == "ensemble" and not ensemble_result.is_empty()
	var rows: int = ensemble_result.rows.size() if ensemble else state.rows
	var event_count: int = ensemble_result.events.size() if ensemble else state.events
	if not _graph_dirty and rows == _graph_rows and event_count == _graph_events: return
	_graph_dirty = false; _graph_rows = rows; _graph_events = event_count
	var keys := selected_channels()
	for key in charts.keys():
		if not key in keys:
			var gone: Node = charts[key].get_meta("panel")
			chart_box.remove_child(gone); gone.queue_free()
			charts.erase(key); chart_values.erase(key)
	var all_rows: Array = _decimate(ensemble_result.rows, 1500) if ensemble else recorder.rows_decimated(1500)
	var std_rows: Array = _decimate(ensemble_result.std_rows, 1500) if ensemble else []
	var all_events: Array = ensemble_result.events if ensemble else recorder.events_copy()
	var markers := _ui_markers(all_events)
	var finished: bool = ensemble or not recorder.active()
	for i in range(keys.size()):
		var key: String = keys[i]
		var color: Color = Recorder.COLORS[i % Recorder.COLORS.size()]
		if not charts.has(key): _make_chart_panel(key)
		var chart: Control = charts[key]
		chart.set_data(_series_for(key, color, all_rows, std_rows), markers)
		chart.get_meta("swatch").color = LabTheme.adapt(color, not dark)
		chart_box.move_child(chart.get_meta("panel"), i)
		_zero_hint(key, all_rows, finished)
	if keys.is_empty() and chart_box.get_child_count() == 0: _label(chart_box, "채널을 선택하면 그래프가 표시됩니다.", "Hint", true)
	elif not keys.is_empty() and chart_box.get_child_count() > keys.size():
		for child in chart_box.get_children():
			if child is Label:
				chart_box.remove_child(child); child.queue_free()

static func _decimate(list: Array, limit: int) -> Array:
	if list.size() <= limit: return list
	var out: Array = []
	var stride := float(list.size() - 1) / float(limit - 1)
	for i in range(limit): out.append(list[mini(int(roundf(float(i) * stride)), list.size() - 1)])
	return out

## Series of one channel: the current recording (with an error band from its relative-error channel),
## or the ensemble mean with a ± standard deviation band, plus the loaded recordings.
func _series_for(key: String, color: Color, rows: Array, std_rows: Array) -> Array:
	if not std_rows.is_empty():
		var list: Array = Recorder.band_series_for(key, rows, std_rows, color)
		list[0].name = "현재 반복 실행 (n=%d)" % int(ensemble_result.n_ok)
		if not loaded.is_empty(): list.append_array(Recorder.compare_series(key, [], loaded, color))
		return list
	var series: Array = Recorder.compare_series(key, rows, loaded, color)
	if loaded.is_empty(): _add_uncertainty(series, key, rows)
	return series

## Relative-error channel of `key` (when the recorder has one) as an interval on every point.
func _add_uncertainty(series: Array, key: String, rows: Array) -> void:
	var ukey := Recorder.uncertainty_key(key)
	if ukey.is_empty() or series.is_empty() or series[0].points.size() != rows.size(): return
	var points: Array = series[0].points
	var count := 0
	for i in range(points.size()):
		var y: float = points[i].y
		var err: float = float(rows[i].get(ukey, NAN))
		if is_finite(y) and is_finite(err) and err >= 0.0:
			points[i]["lo"] = y * (1.0 - err)
			points[i]["hi"] = y * (1.0 + err)
			count += 1
	if count == 0: return
	series[0]["error_channel"] = ukey

## Muted note under a chart whose channel never had a non-zero sample.
func _zero_hint(key: String, rows: Array, finished: bool) -> void:
	var hint: Label = charts[key].get_meta("hint")
	var all_zero := rows.size() >= 3 and finished
	if all_zero:
		for row in rows:
			var v: float = float(row.get(key, NAN))
			if is_finite(v) and v != 0.0: all_zero = false; break
	hint.visible = all_zero
	if not all_zero: return
	var text := "이 채널은 기록 전체에서 0(또는 값 없음)입니다."
	if ChannelDocs.shows_surface_note(key) and config.get("planet_field_enabled", true): text += " 행성 자기장이 켜져 있으면 입자가 표면에 닿지 않아 설계상 0입니다."
	hint.text = text
	hint.tooltip_text = ChannelDocs.describe(key)

## Satellite markers: applied events (accent ON / muted OFF), loaded recordings in their colour,
## and the planned events of the schedule that have not happened yet (muted, "예정").
func _ui_markers(events: Array) -> Array:
	var marks: Array = Recorder.compare_markers(events, loaded)
	var p: Dictionary = LabTheme.palette(dark)
	var mine: int = events.size()
	for i in range(mini(mine, marks.size())): marks[i]["color"] = p.accent if events[i].get("shield_on", true) else p.muted
	for item in planned_events():
		marks.append({"axis": 0, "value": item.t, "label": "예정 ON" if item.on else "예정 OFF", "color": p.amber})
	return marks

## Schedule events not applied yet: from the recorder while it has a schedule, else the editor's rows.
func planned_events() -> Array:
	var out: Array = []
	if _result_kind == "ensemble" and not ensemble_result.is_empty(): return out
	var scheduled: Array = runner.recorder.schedule_copy()
	if not scheduled.is_empty():
		for item in scheduled:
			if not item.get("applied", false): out.append({"t": float(item.actual_s), "on": bool(item.set.get("shield_on", true))})
	elif runner.recorder.row_count() == 0 and schedule_editor != null:
		for item in schedule_editor.get_events(): out.append({"t": float(item.elapsed_s), "on": bool(item.shield_on)})
	return out

func _make_chart_panel(key: String) -> void:
	var panel := PanelContainer.new(); panel.theme_type_variation = "Plain"; panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chart_box.add_child(panel)
	var box := VBoxContainer.new(); box.add_theme_constant_override("separation", 4); panel.add_child(box)
	var head := HBoxContainer.new(); box.add_child(head)
	var swatch := ColorRect.new(); swatch.custom_minimum_size = Vector2(10, 10); swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER; head.add_child(swatch)
	var name := _label(head, Recorder.channel(key).label, "Secondary"); name.size_flags_horizontal = Control.SIZE_EXPAND_FILL; name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; name.custom_minimum_size.x = 60
	name.tooltip_text = ChannelDocs.describe(key); name.mouse_filter = Control.MOUSE_FILTER_PASS
	var value := _label(head, "—", "BigNumber"); _fixed(value, 84); value.clip_text = false
	_fixed(_label(head, _pretty_unit(Recorder.channel(key).unit), "Unit"), 44, HORIZONTAL_ALIGNMENT_LEFT).clip_text = false
	var chart: Control = Chart.new(); chart.compact = true; chart.x_title = "기록 경과 시간 · s"; chart.y_title = Recorder.label_of(key)
	chart.custom_minimum_size = Vector2(220, 110); chart.size_flags_vertical = Control.SIZE_EXPAND_FILL; chart.empty_text = "기록을 시작하면 표시됩니다"
	box.add_child(chart)
	var hint := _label(box, "", "Hint", true); hint.visible = false
	chart.set_meta("panel", panel); chart.set_meta("swatch", swatch); chart.set_meta("value", value); chart.set_meta("hint", hint)
	charts[key] = chart
	chart_values[key] = value

func _update_readouts() -> void:
	var recorder = runner.recorder
	var last: Dictionary = recorder.last_row()
	if _result_kind == "ensemble" and not ensemble_result.is_empty(): last = ensemble_result.rows.back()
	for key in chart_values:
		var label: Label = chart_values[key]
		if last.is_empty(): label.text = "—"; continue
		var v: float = last.get(key, NAN)
		label.text = _cell(v)

func _update_table() -> void:
	var recorder = runner.recorder
	var keys := selected_channels()
	if _result_kind == "ensemble" and not ensemble_result.is_empty():
		_update_ensemble_table(keys)
		return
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
	table_info.text = "표본 %d개 · 최신 표본이 맨 아래" % n if n > 0 else "기록 표본이 없습니다."

## Ensemble: per channel a mean column and a standard-deviation column.
func _update_ensemble_table(keys: Array) -> void:
	var signature: Array = ["ensemble", ensemble_result.wall_s, keys]
	if signature == _table_signature: return
	_table_signature = signature; _table_keys = keys
	table_tree.clear()
	table_tree.columns = 1 + 2 * keys.size()
	table_tree.set_column_title(0, "시간 · s")
	table_tree.set_column_expand(0, false); table_tree.set_column_custom_minimum_width(0, 74)
	for i in range(keys.size()):
		var label: String = Recorder.channel(keys[i]).label
		table_tree.set_column_title(1 + 2 * i, "%s · 평균" % label); table_tree.set_column_title(2 + 2 * i, "%s · 표준편차" % label)
		for column in [1 + 2 * i, 2 + 2 * i]:
			table_tree.set_column_title_tooltip_text(column, Recorder.label_of(keys[i]))
			table_tree.set_column_expand(column, true); table_tree.set_column_custom_minimum_width(column, 112); table_tree.set_column_clip_content(column, true)
	_table_root = table_tree.create_item()
	var mean_rows: Array = ensemble_result.rows
	var std_rows: Array = ensemble_result.std_rows
	for r in range(mini(mean_rows.size(), TABLE_ROWS_MAX)):
		var item := table_tree.create_item(_table_root)
		item.set_text(0, "%.2f" % mean_rows[r].elapsed_s); item.set_text_alignment(0, HORIZONTAL_ALIGNMENT_RIGHT)
		for i in range(keys.size()):
			item.set_text(1 + 2 * i, _cell(mean_rows[r].get(keys[i], NAN))); item.set_text_alignment(1 + 2 * i, HORIZONTAL_ALIGNMENT_RIGHT)
			item.set_text(2 + 2 * i, _cell(std_rows[r].get(keys[i], NAN))); item.set_text_alignment(2 + 2 * i, HORIZONTAL_ALIGNMENT_RIGHT)
	_table_shown = mean_rows.size()
	table_info.text = "반복 실행 %d회(성공 %d) · 표본 %d개 · 평균과 표준편차" % [int(ensemble_result.n_runs), int(ensemble_result.n_ok), mean_rows.size()]

## Result summary above the table: per selected channel the value, spread, uncertainty, tracer count and verdict.
## While a recording runs it is a provisional summary (refreshed about once a second).
func _update_summary() -> void:
	if summary_tree == null or runner == null: return
	var ensemble: bool = _result_kind == "ensemble" and not ensemble_result.is_empty()
	var recorder = runner.recorder
	var keys := selected_channels()
	var count: int = ensemble_result.rows.size() if ensemble else recorder.row_count()
	var live: bool = not ensemble and recorder.active()
	var signature: Array = [ensemble, recorder.get_instance_id(), count, "" if ensemble else recorder.state, keys, ensemble_result.get("wall_s", 0.0) if ensemble else 0.0]
	if signature == _summary_signature: return
	if live and count > 1 and Time.get_ticks_msec() - _summary_ms < 1000: return
	_summary_signature = signature
	_summary_ms = Time.get_ticks_msec()
	_summary = []
	if ensemble: _summary = ResultSummary.summarize_ensemble(ensemble_result, keys)
	elif count > 1: _summary = ResultSummary.summarize(recorder.rows_since(0), keys)
	_fill_summary(ensemble, live, count)

func summary_rows() -> Array:
	return _summary

func _verdict_color(verdict: String) -> Color:
	var p := LabTheme.palette(dark)
	match verdict:
		"good": return LabTheme.adapt(Color("6fdc9a"), not dark)
		"ref": return p.amber
		"poor": return p.red
		"none": return p.accent
	return p.muted

func _fill_summary(ensemble: bool, live: bool, count: int) -> void:
	summary_tree.clear()
	var root := summary_tree.create_item()
	summary_tree.visible = not _summary.is_empty()
	if verdict_line != null: verdict_line.visible = not _summary.is_empty()
	if _summary.is_empty():
		summary_head.text = "결과 요약 · 기록을 시작하면 여기에 표시됩니다."
		summary_note.text = ""
		summary_note.visible = false
		return
	var counts := {"good": 0, "none": 0, "ref": 0, "poor": 0}
	for row in _summary:
		if counts.has(row.verdict): counts[row.verdict] += 1
		var item := summary_tree.create_item(root)
		var label: String = Recorder.channel(row.key).label
		item.set_text(0, label); item.set_tooltip_text(0, ChannelDocs.describe(row.key))
		item.set_text(1, row.verdict_text); item.set_text(2, _cell(row.value)); item.set_text(3, ResultSummary.uncertainty_text(row)); item.set_text(4, _cell(row.sd)); item.set_text(5, ResultSummary.count_text(row.tracers))
		for column in [2, 3, 4, 5]: item.set_text_alignment(column, HORIZONTAL_ALIGNMENT_RIGHT)
		item.set_custom_color(1, _verdict_color(row.verdict))
		var tip := "%s\n값 %s · 표준편차 %s · 상대 불확도 %s · 입자 %s\n판정: %s" % [label, _cell(row.value), _cell(row.sd), ResultSummary.uncertainty_text(row), ResultSummary.count_text(row.tracers), row.verdict_text]
		if not str(row.advice).is_empty(): tip += "\n" + str(row.advice)
		for column in range(6): item.set_tooltip_text(column, tip)
		item.set_metadata(0, row.advice)
	var what := "반복 실행 %d회 평균" % int(ensemble_result.get("n_ok", 0)) if ensemble else ("중간 요약 · 표본 %d개" % count if live else "결과 요약 · 표본 %d개" % count)
	summary_head.text = "%s · 신뢰 가능 %d · 도달 없음 %d · 참고용 %d · 표본 부족 %d" % [what, counts.good, counts.none, counts.ref, counts.poor]
	if verdict_line != null:
		verdict_line.text = "%s · 신뢰 가능 %d · 도달 없음 %d · 참고용 %d · 표본 부족 %d" % [what, counts.good, counts.none, counts.ref, counts.poor]
		verdict_line.tooltip_text = _default_summary_note()
	summary_note.text = _default_summary_note()
	summary_note.visible = not summary_note.text.is_empty()

func _default_summary_note() -> String:
	for wanted in ["poor", "ref", "none"]:
		for row in _summary:
			if row.verdict == wanted and not str(row.advice).is_empty(): return "제안 · %s: %s" % [Recorder.channel(row.key).label, row.advice]
	return "표시한 채널이 모두 신뢰 가능하거나 통계 대상이 아닙니다." if not _summary.is_empty() else ""

func _summary_selected() -> void:
	var item := summary_tree.get_selected()
	if item == null: return
	var advice := str(item.get_metadata(0))
	summary_note.text = "%s: %s" % [item.get_text(0), advice] if not advice.is_empty() else "%s: %s" % [item.get_text(0), "추가로 할 일이 없습니다." if item.get_text(1) != "해당 없음" else "개수·점검 값이라 판정하지 않습니다."]

func table_row_count() -> int:
	return 0 if _table_root == null else _table_root.get_child_count()

# ---------- dialogs and guards ----------

## Asks the user: choices = [{id, text}] (the first one is the default button), plus a cancel button.
## Returns the id of the chosen answer or "cancel". Tests answer through `auto_answers`.
func ask(title: String, text: String, choices: Array, cancel_text: String = "취소") -> String:
	var ids: Array = []
	for choice in choices: ids.append(choice.id)
	asked_log.append({"title": title, "text": text, "choices": ids})
	asked.emit(title)
	if not auto_answers.is_empty():
		var chosen: String = auto_answers.pop_front()
		return chosen if chosen in ids else "cancel"
	if DisplayServer.get_name() == "headless": return "cancel"
	var dialog := ConfirmationDialog.new()
	dialog.title = title; dialog.dialog_text = text; dialog.dialog_autowrap = true
	dialog.ok_button_text = choices[0].text; dialog.cancel_button_text = cancel_text
	dialog.min_size = Vector2i(420, 0)
	dialog.add_user_signal("answered")
	var answer := ["cancel"]
	for i in range(1, choices.size()): dialog.add_button(choices[i].text, false, choices[i].id)
	dialog.confirmed.connect(func(): answer[0] = choices[0].id; dialog.emit_signal("answered"))
	dialog.canceled.connect(func(): dialog.emit_signal("answered"))
	dialog.custom_action.connect(func(action: StringName): answer[0] = String(action); dialog.hide(); dialog.emit_signal("answered"))
	add_child(dialog)
	_modal_open += 1
	dialog.popup_centered()
	await Signal(dialog, "answered")
	_modal_open -= 1
	dialog.queue_free()
	return answer[0]

## Unsaved configuration changes: true when it is fine to continue.
func _guard_unsaved(action: String) -> bool:
	if not dirty: return true
	var choice := await ask("저장하지 않은 설정이 있습니다", "설정이 마지막으로 저장하거나 불러온 파일(%s)과 다릅니다." % settings_path.text.get_file(), [{"id": "save", "text": "저장 후 " + action}, {"id": "discard", "text": "저장하지 않고 " + action}])
	if choice == "save":
		save_settings()
		return not dirty
	return choice == "discard"

## A finished recording that was not exported: true when it is fine to continue.
func _guard_recording(action: String) -> bool:
	if not export_pending or _busy(): return true
	if _is_pinned() and action != "종료": return true # kept in the comparison
	var count: int = runner.recorder.row_count()
	var choice := await ask("내보내지 않은 기록이 있습니다", "표본 %d개의 기록을 아직 내보내지 않았습니다. 계속하면 이 기록이 사라집니다." % count, [{"id": "export", "text": "내보낸 뒤 " + action}, {"id": "discard", "text": "내보내지 않고 " + action}])
	if choice == "export":
		await export_results()
		return not export_pending
	return choice == "discard"

func request_quit() -> void:
	if _closing: return
	if _busy():
		var choice := await ask("기록 중입니다", "종료하면 진행 중인 기록이 중지됩니다.", [{"id": "quit", "text": "중지하고 종료"}], "계속 기록")
		if choice != "quit": return
		stop_recording_now()
	if not await _guard_unsaved("종료"): return
	if not await _guard_recording("종료"): return
	_closing = true
	save_prefs()
	if quit_action.is_null(): get_tree().quit()
	else: quit_action.call()

var quit_action: Callable = Callable()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST: request_quit()
	elif what == NOTIFICATION_WM_DPI_CHANGE: _apply_scale()

func _dialog_open() -> bool:
	if _modal_open > 0: return true
	for child in get_children():
		if child is Window and child.visible: return true
	return help_dialog != null and help_dialog.licence_dialog.visible

# ---------- commands ----------

func _build_commands() -> void:
	var c := commands
	c.add("run", "재생 · 정지", "Space", toggle_play, func(): return runner.fast_task_id < 0)
	c.add("reset", "초기화", "Ctrl+R", request_reset, func(): return not _busy(), "입자와 시간을 처음으로 되돌립니다.")
	c.add("satellite", "위성 켜기 · 끄기", "S", func(): shield_switch.button_pressed = not shield_switch.button_pressed, func(): return runner.fast_task_id < 0, "계산을 멈추지 않고 위성 자기장을 전환합니다. 기록 중이면 전환 시점이 그래프에 표시됩니다.")
	c.add("record", "기록 시작 · 중지", "R", toggle_recording, Callable(), "설정한 시간 동안 측정 채널을 기록합니다. 중지하면 확인을 묻습니다.")
	c.add("save", "설정 저장", "Ctrl+S", save_settings, Callable(), "‘파일’ 항목의 경로에 설정을 저장합니다.")
	c.add("load", "설정 불러오기", "Ctrl+O", load_settings, func(): return not _busy(), "‘파일’ 항목의 경로에서 설정을 불러옵니다.")
	c.add("export", "내보내기 (CSV · JSON · PNG)", "Ctrl+E", export_results, func(): return not _export_busy and _export_rows() > 0 and runner.fast_task_id < 0, "현재 기록을 CSV · JSON · PNG로 저장합니다. CSV · JSON에는 선택한 채널만 들어갑니다(‘모든 채널 포함’으로 바꿀 수 있습니다).")
	c.add("export_dir", "내보내기 폴더 선택…", "", choose_export_dir)
	c.add("open_export_dir", "내보내기 폴더 열기", "", open_export_dir)
	c.add("fit", "전체 보기", "F", func(): view.focus_all(), Callable(), "주입 영역 전체가 보이도록 맞춥니다. 화면을 더블클릭해도 됩니다.")
	c.add("focus_planet", "행성으로 이동", "", func(): view.focus_planet())
	c.add("focus_satellite", "위성으로 이동", "", func(): view.focus_satellite())
	c.add("rot_left", "왼쪽으로 회전", "Q", func(): view.rotate_camera(-0.1))
	c.add("rot_right", "오른쪽으로 회전", "E", func(): view.rotate_camera(0.1))
	c.add("view_png", "화면 PNG 저장", "", save_view_png, Callable(), "지금 보이는 시뮬레이션 화면을 PNG로 저장합니다.")
	c.add("theme", "테마 전환", "T", func(): set_dark(not dark), Callable(), "어두운 테마와 밝은 테마를 번갈아 바꿉니다.")
	for i in range(SECTIONS.size()):
		c.add("nav%d" % (i + 1), "%s 항목" % SECTIONS[i], "Ctrl+%d" % (i + 1), func(): nav.select(i))
	c.add("next_tab", "다음 결과 탭", "Ctrl+Tab", func(): _cycle_tab(1))
	c.add("prev_tab", "이전 결과 탭", "Ctrl+Shift+Tab", func(): _cycle_tab(-1))
	c.add("undo", "실행 취소", "Ctrl+Z", undo_edit, can_undo)
	c.add("redo", "다시 실행", "Ctrl+Y|Ctrl+Shift+Z", redo_edit, can_redo)
	c.set_label_fn("undo", func(): return "실행 취소" + (": " + undo.undo_label() if undo.can_undo() else ""))
	c.set_label_fn("redo", func(): return "다시 실행" + (": " + undo.redo_label() if undo.can_redo() else ""))
	c.add("reset_defaults", "기본값으로 되돌리기", "", request_reset_all, func(): return not _busy(), "계산 설정, 기록 설정, 표시 레이어, 채널을 처음 상태로 되돌립니다.")
	c.add("help", "도움말", "F1", func(): show_help(0))
	c.add("about", "정보", "", func(): show_help(3))
	c.add("cancel", "취소 · 닫기", "Esc", cancel_current, func(): return _export_busy or (banner != null and banner.visible), "진행 중인 내보내기를 취소하거나 알림을 닫습니다.")

func show_help(tab: int = 0) -> void:
	help_dialog.open_help(tab)

func _cycle_tab(step: int) -> void:
	tabs.current_tab = posmod(tabs.current_tab + step, tabs.get_tab_count())

func cancel_current() -> void:
	if _export_busy:
		_export_cancel = true
		_message("내보내기를 취소하는 중…")
	elif banner.visible: banner.dismiss()

## Shortcuts: never while a text field has focus or a dialog is open; Space/Enter keep activating a focused button.
func _input(event: InputEvent) -> void:
	if runner == null: return
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and _wheel_scrolls_page(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed:
		var focus := get_viewport().gui_get_focus_owner()
		if focus is LineEdit and not focus.get_global_rect().has_point(focus.get_global_mouse_position()): focus.release_focus()
		return
	if not event is InputEventKey: return
	var id: String = commands.match_event(event)
	if id.is_empty() or _dialog_open(): return
	var holder := get_viewport().gui_get_focus_owner()
	if holder is LineEdit or holder is TextEdit: return
	if holder is BaseButton and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]: return
	if commands.run(id): get_viewport().set_input_as_handled()

## The wheel over a slider or spin box that is not focused scrolls the page instead of changing the value.
func _wheel_scrolls_page(event: InputEventMouseButton) -> bool:
	var hovered := get_viewport().gui_get_hovered_control()
	var target: Control = null
	var node: Node = hovered
	while node != null and node != self:
		if node is SpinBox or node is HSlider: target = node; break
		node = node.get_parent()
	if target == null: return false
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and (focus == target or target.is_ancestor_of(focus)): return false
	var scroller: Node = target.get_parent()
	while scroller != null and not scroller is ScrollContainer: scroller = scroller.get_parent()
	if scroller == null: return false
	scroller.scroll_vertical += (-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1) * 64
	return true

# ---------- preferences, unsaved state, title ----------

func _mark_prefs() -> void:
	if _prefs_timer != null and not _closing: _prefs_timer.start()

func collect_prefs() -> Dictionary:
	var data := Prefs.defaults()
	data.dark = dark
	data.ui_scale = ui_scale_request
	var win := get_window()
	if win != null and win == get_tree().root and not _normal_window.is_empty():
		data.window = _normal_window.duplicate()
		data.window.maximized = win.mode == Window.MODE_MAXIMIZED
	data.splits = {"outer": outer_split.split_offset, "main": main_split.split_offset, "centre": _unfolded_offset if editor_folded else centre_split.split_offset}
	data.editor = {"side": editor_side, "folded": editor_folded}
	data.nav = nav.current
	data.tab = tabs.current_tab
	data.channels = selected_channels()
	data.layers = view.layers.duplicate()
	data.dirs = {"export": export_dir, "settings": settings_path.text.get_base_dir(), "compare": file_dialog.current_dir}
	var zones: Array = []
	for spin in record_zones: zones.append(spin.value)
	data.recorder = {"duration": record_duration.value, "interval": record_interval.value, "warmup": record_warmup.value, "fast": record_fast.button_pressed,
		"smooth_window": int(record_smooth.value), "gate_fraction": record_gate.value, "zones": zones, "runs": int(record_runs.value), "schedule": schedule_editor.get_events()}
	data.has_recorder = true
	data.export_all_channels = include_all_channels
	data.speed = runner.speed
	data.settings_path = settings_path.text
	data.dirty = dirty
	data.config = IO.clean_json(config.duplicate(true))
	return data

## Writes the preferences (atomic, small); a failure is reported once in the status bar and never raises.
func save_prefs() -> String:
	var error := Prefs.save(collect_prefs())
	if not error.is_empty() and not _prefs_error_shown:
		_prefs_error_shown = true
		_message("환경설정을 저장하지 못했습니다: " + error, "warn")
	elif error.is_empty(): _prefs_error_shown = false
	return error

func _apply_prefs_ui() -> void:
	for key in prefs.layers:
		if _layer_checks.has(key): _layer_checks[key].button_pressed = prefs.layers[key]
	if not prefs.channels.is_empty():
		var keys: Array = []
		for key in prefs.channels:
			if not Recorder.channel(key).is_empty(): keys.append(key)
		if not keys.is_empty(): _channels = keys
	if not prefs.settings_path.is_empty(): settings_path.text = prefs.settings_path
	elif DirAccess.dir_exists_absolute(prefs.dirs.settings): settings_path.text = prefs.dirs.settings.path_join("shield-settings.json")
	if DirAccess.dir_exists_absolute(prefs.dirs.compare): file_dialog.current_dir = prefs.dirs.compare
	for pair in [["outer", outer_split], ["main", main_split], ["centre", centre_split]]:
		if prefs.splits.has(pair[0]): pair[1].split_offset = int(prefs.splits[pair[0]])
	tabs.current_tab = clampi(prefs.tab, 0, tabs.get_tab_count() - 1)
	theme_option.select(0 if dark else 1)
	set_ui_scale_silent(ui_scale_request)

func set_ui_scale_silent(value: float) -> void:
	var index := 0
	for i in range(SCALE_CHOICES.size()):
		if absf(SCALE_CHOICES[i] - value) < 0.001: index = i + 1
	ui_scale_option.select(index)

func _signature(c: Dictionary) -> Dictionary:
	var p := _prepared(c)
	p.erase("shield_on")
	return p

## The baseline of the unsaved-changes flag: the settings file when the last session ended with
## unsaved changes, otherwise the configuration that was restored.
func _init_baseline() -> void:
	_saved_sig = _signature(config)
	if prefs.dirty:
		var stored := IO.load_config(settings_path.text) if FileAccess.file_exists(settings_path.text) else {}
		if stored.has("config"):
			var base: Dictionary = stored.config
			base.sat_distance_m = Config.satellite_distance(base); base.placement = "Fixed axis"
			_saved_sig = _signature(base)
		else: _saved_sig = _signature(default_config())
	_refresh_dirty()

func _refresh_dirty(prepared: Dictionary = {}) -> void:
	if _saved_sig.is_empty(): return
	var sig: Dictionary = prepared.duplicate() if not prepared.is_empty() else _prepared(config)
	sig.erase("shield_on")
	var now := not UndoStack.same(sig, _saved_sig)
	if now == dirty: return
	dirty = now
	_update_title()
	_nav_refresh()
	_mark_prefs()

func _mark_saved() -> void:
	_saved_sig = _signature(config)
	dirty = false
	_update_title(); _nav_refresh(); _mark_prefs()

func _update_title() -> void:
	var win := get_window()
	if win == null or settings_path == null: return
	var file := settings_path.text.get_file()
	win.title = "%s — %s%s" % [HelpDialog.app_info().name, file if not file.is_empty() else "새 설정", "  ●" if dirty else ""]

# ---------- export, save, load ----------

func _export_rows() -> int:
	if _result_kind == "ensemble" and not ensemble_result.is_empty(): return ensemble_result.rows.size()
	return runner.recorder.row_count()

func export_results() -> void:
	if _export_busy: return
	var recorder = runner.recorder
	var ensemble: bool = _result_kind == "ensemble" and not ensemble_result.is_empty()
	if _export_rows() == 0: _fail("내보낼 기록이 없습니다", "먼저 기록을 시작해 표본을 만드세요."); return
	if runner.fast_task_id >= 0: _message("고속 기록이 끝난 뒤 내보내세요.", "warn"); return
	_export_busy = true; _export_cancel = false
	var keys := selected_channels()
	if keys.is_empty(): keys = Recorder.DEFAULT_CHANNELS.duplicate()
	var base := IO.directory().path_join(("ensemble-" if ensemble else "record-") + IO.stamp())
	var failure := ""
	_progress("내보내는 중 · CSV와 JSON", 0.05)
	# CSV and JSON are plain data writes: a worker thread keeps the window responsive.
	var job := {"error": ""}
	var source = runner.ensemble if ensemble else recorder
	var options := export_options()
	var task := WorkerThreadPool.add_task(func():
		var written: Dictionary = source.save_csv(base + ".csv", options) if ensemble else source.export_csv(base + ".csv", options)
		if not written.has("error"): written = source.save_json(base + ".json", true, options) if ensemble else source.export_json(base + ".json", options)
		job.error = str(written.get("error", "")))
	while not WorkerThreadPool.is_task_completed(task): await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	failure = job.error
	if failure.is_empty() and not _export_cancel:
		var chart_list: Array = _export_charts(keys, ensemble)
		var images: Array = []
		for i in range(chart_list.size()):
			_progress("내보내는 중 · PNG 그래프 %d/%d" % [i + 1, chart_list.size()], 0.3 + 0.6 * float(i) / maxf(chart_list.size(), 1))
			await get_tree().process_frame
			if _export_cancel: break
			var image := GraphExport.render(chart_list[i])
			if image == null: failure = "그래프 범례가 너무 많아 그릴 수 없습니다. 표시할 채널이나 기록 수를 줄여 주세요."; break
			images.append(image)
		for chart in chart_list: chart.free()
		if failure.is_empty() and not _export_cancel:
			_progress("내보내는 중 · PNG 저장", 0.95)
			await get_tree().process_frame
			var saved: Dictionary = SafeIO.write_with(base + ".png", func(temp: String) -> String: return GraphExport.save_images(images, temp))
			failure = str(saved.get("error", ""))
	_export_busy = false
	status_progress.visible = false
	if _export_cancel or not failure.is_empty():
		for extension in [".csv", ".json", ".png"]:
			if FileAccess.file_exists(base + extension): DirAccess.remove_absolute(base + extension)
	if _export_cancel:
		_message("내보내기를 취소했습니다. 만들던 파일은 지웠습니다.", "warn")
		return
	if not failure.is_empty():
		_fail("내보내기에 실패했습니다", failure)
		return
	export_pending = false
	_done("기록을 내보냈습니다" if not ensemble else "반복 실행 결과를 내보냈습니다", base + ".csv", "%s  (+ .json, .png) · %s" % [base + ".csv", "모든 채널" if include_all_channels else "선택한 채널 %d개와 오차 열" % keys.size()])

## The charts of the PNG: the recording (or the ensemble mean with its band) plus the loaded recordings.
func _export_charts(keys: Array, ensemble: bool) -> Array:
	if not ensemble: return runner.recorder.charts_for(keys, loaded)
	var out: Array = []
	var markers := _ui_markers(ensemble_result.events)
	for i in range(keys.size()):
		var chart: Control = Chart.new()
		chart.x_title = "기록 경과 시간 · s"; chart.y_title = Recorder.label_of(keys[i])
		chart.set_data(_series_for(keys[i], Recorder.COLORS[i % Recorder.COLORS.size()], ensemble_result.rows, ensemble_result.std_rows), markers)
		out.append(chart)
	return out

func _progress(text: String, fraction: float) -> void:
	status_progress.visible = true
	status_progress.value = 100.0 * fraction
	_message(text)

func choose_export_dir() -> void:
	dir_dialog.current_dir = export_dir if not export_dir.is_empty() and DirAccess.dir_exists_absolute(export_dir) else IO.directory()
	dir_dialog.popup_centered_ratio(0.7)

func set_export_dir(path: String) -> void:
	export_dir = path
	IO.export_override = path
	if export_path != null:
		export_path.text = path if not path.is_empty() else "기본 폴더 (%s)" % IO.directory()
		export_path.tooltip_text = export_path.text
	_message("내보내기 폴더: " + path)
	_mark_prefs()

func open_export_dir() -> void:
	var folder := IO.directory()
	var error := OS.shell_open(folder)
	if error != OK: _fail("폴더를 열 수 없습니다", "폴더를 열 수 없습니다: " + folder)

func save_view_png() -> void:
	var path := IO.directory().path_join("view-" + IO.stamp() + ".png")
	var error: String = await view.save_png(path)
	if error.is_empty(): _done("화면을 저장했습니다", path)
	else: _fail("화면을 저장하지 못했습니다", error)

func save_settings() -> void:
	var path := settings_path.text.strip_edges()
	if path.is_empty(): _fail("설정을 저장하지 못했습니다", "저장 경로가 비어 있습니다."); return
	var error := IO.save_config(path, _prepared(config))
	if not error.is_empty(): _fail("설정을 저장하지 못했습니다", error); return
	_mark_saved()
	_message("설정 저장: " + path)

func load_settings() -> void:
	var path := settings_path.text.strip_edges()
	if _busy(): _message("기록 중에는 불러올 수 없습니다. 먼저 기록을 멈추세요.", "warn"); return
	var result := IO.load_config(path)
	if result.has("error"):
		var explained := _explain(result.error)
		_fail("설정을 불러오지 못했습니다", explained if path in explained else "%s\n경로: %s" % [explained, path])
		return
	if not await _guard_unsaved("불러오기"): return
	if not await _guard_recording("불러오기"): return
	config = result.config
	config.sat_distance_m = Config.satellite_distance(config)
	config.placement = "Fixed axis"
	undo.clear(); _edit_key = ""
	reset_simulation(); view.focus_all()
	_mark_saved()
	_message("설정을 불러왔습니다: " + path)

func _process(delta: float) -> void:
	if runner == null or backend_label == null: return
	_status_clock += delta
	if _status_clock < 0.25: return
	_status_clock = 0
	var win := get_window()
	if win != null and win.mode == Window.MODE_WINDOWED: _normal_window = {"x": win.position.x, "y": win.position.y, "w": win.size.x, "h": win.size.y}
	_status_text(backend_label, str(runner.frame.get("backend", "준비 중")))
	_status_text(perf_label, "%d fps · %.1f ms" % [Engine.get_frames_per_second(), runner.last_job_ms])
	_refresh_live()
	_update_record_ui()
	_refresh_status()
	_update_graph()
	_update_readouts()
	_update_table()
	_update_summary()
	_update_effect()
	commands.refresh()
	if not runner.playing: _sync_play_button()
	if shield_switch.button_pressed != config.shield_on:
		shield_switch.set_pressed_no_signal(config.shield_on); _update_switch_text()
