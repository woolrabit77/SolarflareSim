extends SceneTree
## One persistent window for visual checks. Start once:
##   godot --path . --resolution 1100x700 --script res://tools/capture_host.gd
## Then write commands to .runtime/capture/cmd.json as {"id": N, "commands": [...]}.
## Each new id is executed once; results go to .runtime/capture/done.json.
## Commands (each a Dictionary with "do"):
##   shot {path}            save the viewport as PNG (path relative to .runtime/capture)
##   reload                 free the scene, re-read every script from disk, start it again
##   press {text}           press the first visible Button/CheckBox whose text contains text
##   tab {text}             select the tab whose title contains text
##   set {text, value}      set the SpinBox/Slider/LineEdit that follows a Label containing text
##   click {x, y}           left click at viewport coordinates
##   wait {seconds}
##   tree                   list visible controls with text and rectangles
const DIR := "res://.runtime/capture"
var scene: Node
var last_id := -1
var busy := false

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	_start_scene()

func _start_scene() -> void:
	var packed: PackedScene = ResourceLoader.load(ProjectSettings.get_setting("application/run/main_scene"), "", ResourceLoader.CACHE_MODE_REPLACE)
	scene = packed.instantiate()
	root.add_child(scene)

func _process(_delta: float) -> bool:
	if busy: return false
	var path := DIR + "/cmd.json"
	if not FileAccess.file_exists(path): return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or int(parsed.get("id", -1)) == last_id: return false
	last_id = int(parsed.id)
	busy = true
	_run(parsed.get("commands", []))
	return false

func _run(commands: Array) -> void:
	var results: Array = []
	for command in commands:
		var outcome: Variant = await _execute(command)
		results.append({"do": command.get("do", ""), "result": outcome})
	var file := FileAccess.open(DIR + "/done.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"id": last_id, "results": results}, "\t"))
	file.close()
	busy = false

func _execute(command: Dictionary) -> Variant:
	match str(command.get("do", "")):
		"shot":
			await process_frame
			await RenderingServer.frame_post_draw
			var target := ProjectSettings.globalize_path(DIR).path_join(str(command.get("path", "shot.png")))
			return error_string(root.get_texture().get_image().save_png(target))
		"wait":
			await create_timer(float(command.get("seconds", 0.5))).timeout
			return "ok"
		"reload":
			return await _reload()
		"press":
			for node in _controls():
				if node is BaseButton and "text" in node and str(node.text).contains(str(command.text)):
					if node.toggle_mode: node.button_pressed = not node.button_pressed
					else: node.pressed.emit()
					await process_frame
					return "pressed " + str(node.text)
			return "not found"
		"tab":
			for node in _all(root):
				if node is TabContainer:
					for i in range(node.get_tab_count()):
						if node.get_tab_title(i).contains(str(command.text)):
							node.current_tab = i
							await process_frame
							return "tab " + node.get_tab_title(i)
			return "not found"
		"set":
			var list := _controls()
			for i in range(list.size()):
				if list[i] is Label and str(list[i].text).contains(str(command.text)):
					for j in range(i + 1, mini(i + 6, list.size())):
						var target_node: Control = list[j]
						if target_node is Range:
							target_node.value = float(command.value)
							return "set " + str(target_node.value)
						if target_node is LineEdit:
							target_node.text = str(command.value)
							target_node.text_submitted.emit(target_node.text)
							return "set text"
			return "not found"
		"click":
			var position := Vector2(float(command.x), float(command.y))
			for pressed in [true, false]:
				var event := InputEventMouseButton.new()
				event.button_index = MOUSE_BUTTON_LEFT
				event.pressed = pressed
				event.position = position
				event.global_position = position
				root.push_input(event)
				await process_frame
			return "clicked"
		"tree":
			var rows: Array = []
			for node in _controls():
				var text := str(node.text) if "text" in node else ""
				if text.is_empty() and not node is Range: continue
				var rect: Rect2 = node.get_global_rect()
				rows.append("%s | %s | %d,%d %dx%d" % [node.get_class(), text.left(40), rect.position.x, rect.position.y, rect.size.x, rect.size.y])
			return rows
	return "unknown command"

func _reload() -> String:
	if scene != null:
		scene.queue_free()
		scene = null
	await process_frame
	await process_frame
	var failed: Array = []
	for path in _script_paths("res://scripts"):
		if not ResourceLoader.has_cached(path): continue
		var script: GDScript = load(path)
		script.source_code = FileAccess.get_file_as_string(path)
		if script.reload(false) != OK: failed.append(path)
	_start_scene()
	await process_frame
	return "reloaded" if failed.is_empty() else "reload errors: " + ", ".join(failed)

func _script_paths(folder: String) -> Array:
	var found: Array = []
	for name in DirAccess.get_files_at(folder):
		if name.ends_with(".gd"): found.append(folder.path_join(name))
	for sub in DirAccess.get_directories_at(folder): found.append_array(_script_paths(folder.path_join(sub)))
	return found

func _all(node: Node) -> Array:
	var found: Array = [node]
	for child in node.get_children(): found.append_array(_all(child))
	return found

func _controls() -> Array:
	return _all(root).filter(func(node): return node is Control and node.is_visible_in_tree())
