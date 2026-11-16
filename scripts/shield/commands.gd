extends RefCounted
## Command registry: one place that knows every user action (id, Korean label, shortcut,
## enabled predicate, action). Toolbar buttons, menus and keyboard shortcuts all go through it,
## so labels and tooltips show the shortcut automatically and a disabled command is disabled everywhere.
var items: Dictionary = {}
var order: Array = []
var _bound: Array = [] # {button, id}

## shortcut: "Ctrl+Shift+Z", several alternatives separated by "|" (the first is displayed), "" for none.
func add(id: String, label: String, shortcut: String, action: Callable, enabled: Callable = Callable(), tooltip: String = "") -> void:
	var keys: Array = []
	var shown := ""
	if not shortcut.is_empty():
		for part in shortcut.split("|"):
			var parsed := parse_shortcut(part)
			if not parsed.is_empty():
				keys.append(parsed)
				if shown.is_empty(): shown = part
	items[id] = {"id": id, "label": label, "shortcut": shown, "keys": keys, "action": action, "enabled": enabled, "tooltip": tooltip}
	if not order.has(id): order.append(id)

static func parse_shortcut(text: String) -> Dictionary:
	var out := {"code": KEY_NONE, "ctrl": false, "shift": false, "alt": false}
	for part in text.strip_edges().split("+"):
		match part.to_lower():
			"ctrl": out.ctrl = true
			"shift": out.shift = true
			"alt": out.alt = true
			"space": out.code = KEY_SPACE
			"esc", "escape": out.code = KEY_ESCAPE
			"tab": out.code = KEY_TAB
			".": out.code = KEY_PERIOD
			_: out.code = OS.find_keycode_from_string(part)
	return out if out.code != KEY_NONE else {}

func has(id: String) -> bool:
	return items.has(id)

## A label that changes with the state ("실행 취소: 위성 거리 변경").
func set_label_fn(id: String, fn: Callable) -> void:
	if items.has(id): items[id]["label_fn"] = fn

func label(id: String) -> String:
	if not items.has(id): return id
	var fn: Variant = items[id].get("label_fn")
	if fn is Callable and not fn.is_null(): return str(fn.call())
	return items[id].label

func shortcut_text(id: String) -> String:
	return items[id].shortcut if items.has(id) else ""

## "재생 · 정지 (Space)" plus an optional explanation line.
func tip(id: String) -> String:
	if not items.has(id): return ""
	var item: Dictionary = items[id]
	var text: String = item.label if item.shortcut.is_empty() else "%s (%s)" % [item.label, item.shortcut]
	return text if item.tooltip.is_empty() else text + "\n" + item.tooltip

func is_enabled(id: String) -> bool:
	if not items.has(id): return false
	var predicate: Callable = items[id].enabled
	return true if predicate.is_null() else bool(predicate.call())

func run(id: String) -> bool:
	if not is_enabled(id): return false
	items[id].action.call()
	return true

## The id of the command whose shortcut equals the key event ("" for none). Modifiers must match exactly.
func match_event(event: InputEventKey) -> String:
	if not event.pressed or event.echo: return ""
	var ctrl: bool = event.ctrl_pressed or event.meta_pressed
	for id in order:
		for key in items[id].keys:
			if key.ctrl != ctrl or key.shift != event.shift_pressed or key.alt != event.alt_pressed: continue
			if event.keycode == key.code or event.physical_keycode == key.code: return id
	return ""

## Connects a button to a command; refresh() keeps its tooltip (and, with `manage`, its enabled state) current.
## connect = false only tracks the tooltip (toggle buttons that already have their own handler).
func bind(button: BaseButton, id: String, connect: bool = true, manage: bool = true) -> void:
	if connect: button.pressed.connect(func(): run(id))
	_bound.append({"button": button, "id": id, "manage": manage})
	button.tooltip_text = tip(id)

func refresh() -> void:
	for entry in _bound:
		var button: BaseButton = entry.button
		if not is_instance_valid(button): continue
		if entry.manage:
			var enabled := is_enabled(entry.id)
			if button.disabled == enabled: button.disabled = not enabled
		var text := tip(entry.id)
		if button.tooltip_text != text: button.tooltip_text = text

## Fills a PopupMenu with the commands (shortcut shown as accelerator text); ids are kept as metadata.
func fill_menu(popup: PopupMenu, ids: Array) -> void:
	popup.clear()
	for id in ids:
		if id == "-":
			popup.add_separator()
			continue
		var index := popup.item_count
		popup.add_item(label(id), index)
		popup.set_item_metadata(index, id)
		var shortcut := shortcut_text(id)
		if not shortcut.is_empty(): popup.set_item_tooltip(index, "%s (%s)" % [label(id), shortcut])

func refresh_menu(popup: PopupMenu) -> void:
	for i in range(popup.item_count):
		var id: Variant = popup.get_item_metadata(i)
		if id is String and not popup.is_item_separator(i):
			popup.set_item_disabled(i, not is_enabled(id))
			var shortcut := shortcut_text(id)
			popup.set_item_text(i, label(id) + ("    " + shortcut if not shortcut.is_empty() else ""))
