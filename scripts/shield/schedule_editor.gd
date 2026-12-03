extends VBoxContainer
## Editor of the recording schedule: a small table of rows (time, satellite ON/OFF) plus a protocol
## helper ("끄기 T1 → 켜기 T2 × n"). `events` is [{elapsed_s, shield_on}] in the order of the rows;
## get_events() returns them sorted. Validation is the recorder's own (Schedule.normalize).
const Schedule = preload("res://scripts/shield/schedule.gd")
signal changed
## Emitted by the protocol helper with the protocol's length (the lab sets the recording time).
signal protocol_built(duration_s: float)
var events: Array = []
var rows_box: VBoxContainer
var summary: Label
var off_spin: SpinBox
var on_spin: SpinBox
var repeat_spin: SpinBox
var start_off: CheckBox
var _locked: bool = false

func _init() -> void:
	add_theme_constant_override("separation", 6)
	var head := HBoxContainer.new(); add_child(head)
	var title := Label.new(); title.text = "위성 스케줄"; title.theme_type_variation = "SectionTitle"; head.add_child(title)
	summary = Label.new(); summary.theme_type_variation = "Hint"; summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL; summary.clip_text = true
	summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; head.add_child(summary)
	rows_box = VBoxContainer.new(); rows_box.add_theme_constant_override("separation", 4); add_child(rows_box)
	var buttons := HBoxContainer.new(); add_child(buttons)
	var add := Button.new(); add.text = "행 추가"; add.pressed.connect(func(): add_row()); buttons.add_child(add)
	var clear := Button.new(); clear.text = "모두 지우기"; clear.pressed.connect(func(): set_events([]); changed.emit()); buttons.add_child(clear)
	var helper := HFlowContainer.new(); add_child(helper)
	_caption(helper, "프로토콜")
	off_spin = _spin(helper, 1, 100000, 60, "끄기", " s")
	on_spin = _spin(helper, 1, 100000, 60, "켜기", " s")
	repeat_spin = _spin(helper, 1, 100, 2, "반복", " 회")
	start_off = CheckBox.new(); start_off.text = "위성 끄기부터 시작"; start_off.button_pressed = true; helper.add_child(start_off)
	var build := Button.new(); build.text = "프로토콜 만들기"; build.tooltip_text = "끄기 → 켜기를 반복하는 스케줄을 만들고 기록 시간을 그 길이에 맞춥니다."
	build.pressed.connect(func(): build_protocol()); helper.add_child(build)
	_refresh()

func _caption(parent: Control, text: String) -> void:
	var label := Label.new(); label.text = text; label.theme_type_variation = "Muted"; label.size_flags_vertical = Control.SIZE_SHRINK_CENTER; parent.add_child(label)

func _spin(parent: Control, low: float, high: float, value: float, caption: String, suffix: String) -> SpinBox:
	_caption(parent, caption)
	var spin := SpinBox.new(); spin.min_value = low; spin.max_value = high; spin.value = value; spin.step = 1; spin.suffix = suffix; spin.custom_minimum_size.x = 92
	spin.select_all_on_focus = true
	parent.add_child(spin)
	return spin

func set_events(list: Array) -> void:
	events = []
	for item in list:
		if item is Dictionary and item.has("elapsed_s"):
			var on: bool = item.get("shield_on", item.get("set", {}).get("shield_on", true))
			events.append({"elapsed_s": float(item.elapsed_s), "shield_on": on})
	_rebuild()

func get_events() -> Array:
	var out := events.duplicate(true)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.elapsed_s < b.elapsed_s)
	return out

func add_row(time_s: float = -1.0, on: bool = false) -> void:
	if events.size() >= Schedule.MAX_EVENTS: return
	if time_s < 0.0: time_s = (events.back().elapsed_s + 60.0) if not events.is_empty() else 0.0
	events.append({"elapsed_s": time_s, "shield_on": on})
	_rebuild()
	changed.emit()

## Builds the protocol; returns its duration (also emitted).
func build_protocol() -> float:
	var list := Schedule.off_on(off_spin.value, on_spin.value, int(repeat_spin.value), start_off.button_pressed)
	set_events(list)
	var duration := Schedule.off_on_duration(off_spin.value, on_spin.value, int(repeat_spin.value))
	protocol_built.emit(duration)
	changed.emit()
	return duration

## "" or the Korean message of the recorder's validation for a recording of this length.
func validate(duration_s: float, dt_s: float) -> String:
	if events.is_empty(): return ""
	var checked := Schedule.normalize(get_events(), dt_s, duration_s)
	return str(checked.get("error", ""))

func set_locked(value: bool) -> void:
	_locked = value
	_apply_lock(self)

func _apply_lock(node: Node) -> void:
	for child in node.get_children():
		if child is SpinBox: child.editable = not _locked
		elif child is BaseButton: child.disabled = _locked
		elif child is OptionButton: child.disabled = _locked
		_apply_lock(child)

func _refresh() -> void:
	summary.text = "예정된 변경 없음" if events.is_empty() else "%d개 · 시각은 기록 시작 기준" % events.size()

func _rebuild() -> void:
	for child in rows_box.get_children():
		rows_box.remove_child(child)
		child.queue_free()
	for i in range(events.size()):
		var row := HBoxContainer.new(); rows_box.add_child(row)
		var time := SpinBox.new(); time.min_value = 0; time.max_value = 1000000; time.step = 0.5; time.suffix = " s"; time.value = events[i].elapsed_s; time.custom_minimum_size.x = 112
		time.select_all_on_focus = true
		time.value_changed.connect(func(v: float): events[i].elapsed_s = v; _refresh(); changed.emit())
		row.add_child(time)
		var state := OptionButton.new(); state.add_item("위성 켜기"); state.add_item("위성 끄기"); state.select(0 if events[i].shield_on else 1); state.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		state.item_selected.connect(func(index: int): events[i].shield_on = index == 0; changed.emit())
		row.add_child(state)
		var remove := Button.new(); remove.text = "✕"; remove.theme_type_variation = "ToolButton"; remove.tooltip_text = "이 행 삭제"
		remove.pressed.connect(func(): events.remove_at(i); _rebuild(); changed.emit())
		row.add_child(remove)
	_refresh()
	if _locked: _apply_lock(self)
