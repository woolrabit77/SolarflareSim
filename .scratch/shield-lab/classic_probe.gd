extends SceneTree
func _initialize() -> void: run.call_deferred()
func run() -> void:
	change_scene_to_file("res://scenes/shield_lab.tscn")
	for i in range(10): await process_frame
	var ok: bool = current_scene != null and current_scene.scene_file_path == "res://scenes/main.tscn"
	print("CLASSIC ROUTE: ", current_scene.scene_file_path if current_scene != null else "none")
	print("VERIFICATION: %d passed, %d failed" % [1 if ok else 0, 0 if ok else 1])
	quit(0 if ok else 1)
