extends Control
## Item tree of the lab: one row per settings group, a title and a muted line with the group's
## key current value. Mouse click and Up/Down/Home/End select; `selected(index)` fires on change.
signal selected(index: int)
const ROW_FULL := 64.0 # title + a summary of up to two lines
const ROW_COMPACT := 34.0
const PAD := 6.0
var items: Array = [] # {title, sub, mark}
var current: int = 0
## Compact mode (small windows): one line per item, no summary line; the tooltip still shows it.
var compact: bool = false
var ROW_H: float = ROW_FULL
var _hover: int = -1

func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(150, 0)

func set_items(list: Array) -> void:
	items = list.duplicate(true)
	for item in items: item["mark"] = false
	_resize()

func _resize() -> void:
	ROW_H = ROW_COMPACT if compact else ROW_FULL
	custom_minimum_size = Vector2(112.0 if compact else 150.0, PAD * 2.0 + ROW_H * items.size())
	queue_redraw()

func set_compact(value: bool) -> void:
	if compact == value: return
	compact = value
	_resize()

## A small marker dot on an item (unsaved changes).
func set_mark(index: int, value: bool) -> void:
	if index < 0 or index >= items.size() or items[index].mark == value: return
	items[index].mark = value
	queue_redraw()

func set_sub(index: int, text: String) -> void:
	if index < 0 or index >= items.size() or items[index].sub == text: return
	items[index].sub = text
	queue_redraw()

func select(index: int, notify: bool = true) -> void:
	index = clampi(index, 0, maxi(items.size() - 1, 0))
	if index == current and notify: return
	current = index
	queue_redraw()
	if notify: selected.emit(index)

func _row_at(at: Vector2) -> int:
	var row := int((at.y - PAD) / ROW_H)
	return row if at.y >= PAD and row >= 0 and row < items.size() else -1

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		grab_focus()
		var row := _row_at(event.position)
		if row >= 0: select(row)
		accept_event()
	elif event is InputEventMouseMotion:
		var row := _row_at(event.position)
		if row != _hover:
			_hover = row; queue_redraw()
	elif event.is_action_pressed("ui_down"): select(current + 1); accept_event()
	elif event.is_action_pressed("ui_up"): select(current - 1); accept_event()
	elif event.is_action_pressed("ui_home"): select(0); accept_event()
	elif event.is_action_pressed("ui_end"): select(items.size() - 1); accept_event()

func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT: _hover = -1; queue_redraw()
	elif what in [NOTIFICATION_FOCUS_ENTER, NOTIFICATION_FOCUS_EXIT, NOTIFICATION_THEME_CHANGED]: queue_redraw()

func _get_tooltip(at_position: Vector2) -> String:
	var row := _row_at(at_position)
	if row < 0: return ""
	return "%s\n%s" % [items[row].title, items[row].sub] if not String(items[row].sub).is_empty() else items[row].title

func _line(text: String, size: int, color: Color, width: float, at: Vector2) -> void:
	var line := TextLine.new()
	line.add_string(text, get_theme_default_font(), size)
	line.width = width
	line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.draw(get_canvas_item(), at, color)

## The summary line wraps to a second line instead of being cut (it is the point of the line).
func _para(text: String, size: int, color: Color, width: float, at: Vector2) -> void:
	var para := TextParagraph.new()
	para.add_string(text, get_theme_default_font(), size)
	para.width = width
	para.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	para.max_lines_visible = 2
	para.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	para.draw(get_canvas_item(), at, color)

func _draw() -> void:
	var accent: Color = get_theme_color("accent", "NavList")
	for i in range(items.size()):
		var rect := Rect2(0, PAD + ROW_H * i, size.x, ROW_H - 4.0)
		var active := i == current
		if active: draw_style_box(_fill(get_theme_color("selected", "NavList")), rect)
		elif i == _hover: draw_style_box(_fill(get_theme_color("hover", "NavList")), rect)
		if active: draw_rect(Rect2(rect.position.x, rect.position.y + 8, 3, rect.size.y - 16), accent)
		var width := size.x - 26.0 - (10.0 if items[i].mark else 0.0)
		if compact: _line(items[i].title, 14, get_theme_color("text", "NavList"), width, Vector2(rect.position.x + 14, rect.position.y + 5))
		else:
			_line(items[i].title, 14, get_theme_color("text", "NavList"), width, Vector2(rect.position.x + 14, rect.position.y + 7))
			_para(items[i].sub, 12, get_theme_color("sub", "NavList"), width, Vector2(rect.position.x + 14, rect.position.y + 25))
		if items[i].mark: draw_circle(Vector2(size.x - 14.0, rect.position.y + 14.0), 3.5, get_theme_color("mark", "NavList"))
	if has_focus():
		var ring := StyleBoxFlat.new()
		ring.draw_center = false; ring.set_border_width_all(1); ring.border_color = get_theme_color("focus", "NavList"); ring.set_corner_radius_all(5)
		draw_style_box(ring, Rect2(0, PAD + ROW_H * current, size.x, ROW_H - 4.0))

func _fill(color: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color; s.set_corner_radius_all(5)
	return s
