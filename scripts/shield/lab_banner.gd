extends PanelContainer
## Dismissible inline banner under the toolbar: errors that need attention (red) and results
## worth acting on (blue, e.g. "폴더 열기" after an export). Esc or the close button dismisses it.
signal action_pressed(id: String)
signal dismissed
var kind: String = "info"
var title: String = ""
var detail: String = ""
var _icon: Label
var _title: Label
var _detail: Label
var _actions: HBoxContainer

func _init() -> void:
	visible = false
	theme_type_variation = "BannerInfo"
	var row := HBoxContainer.new(); add_child(row)
	_icon = Label.new(); _icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN; row.add_child(_icon)
	var text := VBoxContainer.new(); text.size_flags_horizontal = Control.SIZE_EXPAND_FILL; text.add_theme_constant_override("separation", 2); row.add_child(text)
	_title = Label.new(); _title.theme_type_variation = "StatusStrong"; _title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; text.add_child(_title)
	_detail = Label.new(); _detail.theme_type_variation = "Secondary"; _detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; text.add_child(_detail)
	_actions = HBoxContainer.new(); _actions.size_flags_vertical = Control.SIZE_SHRINK_BEGIN; row.add_child(_actions)
	var close := Button.new(); close.text = "✕"; close.theme_type_variation = "ToolButton"; close.tooltip_text = "닫기 (Esc)"; close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	close.pressed.connect(dismiss); row.add_child(close)

## actions: [{id, text}]
func show_message(new_kind: String, new_title: String, new_detail: String = "", actions: Array = []) -> void:
	kind = new_kind; title = new_title; detail = new_detail
	theme_type_variation = "BannerError" if kind == "error" else "BannerInfo"
	_icon.theme_type_variation = "Danger" if kind == "error" else "Accent"
	_icon.text = "⚠" if kind == "error" else "ⓘ"
	_title.text = title
	_detail.text = detail; _detail.visible = not detail.is_empty()
	_detail.tooltip_text = detail
	for child in _actions.get_children():
		_actions.remove_child(child); child.queue_free()
	for action in actions:
		var button := Button.new(); button.text = action.text
		var id: String = action.id
		button.pressed.connect(func(): action_pressed.emit(id))
		_actions.add_child(button)
	visible = true

func dismiss() -> void:
	if not visible: return
	visible = false
	dismissed.emit()
