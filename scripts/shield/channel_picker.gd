extends AcceptDialog
## Channel chooser: searchable, grouped list of the recorder channels. Each channel has a raw
## check box and, when it has one, a moving-average ("이동평균") check box. Uncertainty
## (relative error) channels are not listed: the charts draw them as an error band on their parent.
## The description of a channel is its tooltip.
const Recorder = preload("res://scripts/shield/recorder.gd")
const ChannelDocs = preload("res://scripts/shield/channel_docs.gd")
signal keys_changed(keys: Array)
var tree: Tree
var search: LineEdit
var count_label: Label
var keys: Array = []
var _filter: String = ""
var _building: bool = false
var _items: Dictionary = {} # key -> TreeItem (raw row)

func _init() -> void:
	title = "채널 선택"
	ok_button_text = "닫기"
	min_size = Vector2i(520, 420)
	var box := VBoxContainer.new(); box.custom_minimum_size = Vector2(520, 380); add_child(box)
	search = LineEdit.new(); search.placeholder_text = "채널 검색 (이름 · 설명)"; search.clear_button_enabled = true
	search.text_changed.connect(set_filter)
	box.add_child(search)
	tree = Tree.new(); tree.size_flags_vertical = Control.SIZE_EXPAND_FILL; tree.hide_root = true; tree.columns = 3
	tree.column_titles_visible = true
	tree.set_column_title(0, "채널"); tree.set_column_title(1, "원본"); tree.set_column_title(2, "이동평균")
	tree.set_column_expand(0, true); tree.set_column_expand(1, false); tree.set_column_expand(2, false)
	tree.set_column_custom_minimum_width(1, 56); tree.set_column_custom_minimum_width(2, 84)
	tree.item_edited.connect(_edited)
	box.add_child(tree)
	count_label = Label.new(); count_label.theme_type_variation = "Muted"; box.add_child(count_label)
	add_button("기본 채널", false, "defaults")
	add_button("모두 해제", false, "clear")
	custom_action.connect(func(action: StringName):
		keys = Recorder.DEFAULT_CHANNELS.duplicate() if action == "defaults" else []
		rebuild(); keys_changed.emit(keys.duplicate()))

## Listed channels: everything except smoothed copies and uncertainty channels.
static func listed() -> Array:
	var out: Array = []
	for item in Recorder.CHANNELS:
		if str(item.get("role", "")) == "": out.append(item)
	return out

func open_with(selected: Array) -> void:
	keys = selected.duplicate()
	search.text = ""
	_filter = ""
	rebuild()
	var logical := Vector2(get_tree().root.size) / get_tree().root.content_scale_factor
	popup_centered(Vector2i(mini(560, int(logical.x) - 60), mini(560, int(logical.y) - 60)))
	search.grab_focus()

func set_filter(text: String) -> void:
	_filter = text.strip_edges().to_lower()
	rebuild()

func _matches(item: Dictionary) -> bool:
	if _filter.is_empty(): return true
	for part in _filter.split(" ", false):
		var hay := ("%s %s %s" % [item.label, item.key, item.get("desc", "")]).to_lower()
		if not hay.contains(part): return false
	return true

## Keys of the channels shown with the current search text.
func visible_keys() -> Array:
	var out: Array = []
	for item in listed():
		if _matches(item): out.append(item.key)
	return out

func group_titles() -> Array:
	var out: Array = []
	var root := tree.get_root()
	if root == null: return out
	for child in root.get_children(): out.append(child.get_text(0))
	return out

func rebuild() -> void:
	_building = true
	tree.clear()
	_items.clear()
	var root := tree.create_item()
	var groups: Dictionary = {}
	var order: Array = []
	for item in listed():
		if not _matches(item): continue
		var group: String = str(item.get("group", ""))
		if not groups.has(group):
			groups[group] = []
			order.append(group)
		groups[group].append(item)
	for group in order:
		var head := tree.create_item(root)
		var selected_here := 0
		for item in groups[group]:
			if item.key in keys or Recorder.smoothed_key(item.key) in keys: selected_here += 1
		head.set_text(0, "%s  ·  %d개%s" % [ChannelDocs.GROUP_TEXT.get(group, group), groups[group].size(), "  ·  선택 %d" % selected_here if selected_here > 0 else ""])
		head.set_selectable(0, false); head.set_selectable(1, false); head.set_selectable(2, false)
		head.set_custom_color(0, tree.get_theme_color("title_button_color", "Tree"))
		for item in groups[group]:
			var row := tree.create_item(head)
			row.set_text(0, item.label)
			row.set_tooltip_text(0, ChannelDocs.describe(item.key))
			row.set_metadata(0, item.key)
			row.set_cell_mode(1, TreeItem.CELL_MODE_CHECK); row.set_editable(1, true); row.set_checked(1, item.key in keys)
			row.set_tooltip_text(1, "원본 값")
			var smooth := Recorder.smoothed_key(item.key)
			if smooth != "":
				row.set_cell_mode(2, TreeItem.CELL_MODE_CHECK); row.set_editable(2, true); row.set_checked(2, smooth in keys)
				row.set_tooltip_text(2, "최근 표본의 이동평균 (기록 설정의 창)")
				row.set_metadata(2, smooth)
			_items[item.key] = row
		head.collapsed = _filter.is_empty() and selected_here == 0
	_building = false
	count_label.text = "선택한 채널 %d개 · 표시 %d개" % [keys.size(), _items.size()]

func _edited() -> void:
	if _building: return
	var row := tree.get_edited()
	var column := tree.get_edited_column()
	if row == null or column < 1: return
	var key: String = str(row.get_metadata(0)) if column == 1 else str(row.get_metadata(2))
	toggle(key, row.is_checked(column))

## Programmatic form of a click (also used by the tests).
func toggle(key: String, on: bool) -> void:
	if on and not key in keys: keys.append(key)
	elif not on: keys.erase(key)
	count_label.text = "선택한 채널 %d개 · 표시 %d개" % [keys.size(), _items.size()]
	keys_changed.emit(keys.duplicate())
