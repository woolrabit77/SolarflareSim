extends SceneTree
func _initialize() -> void: run.call_deferred()
func save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var error := image.save_png("res://docs/validation/" + name)
	print("SCREENSHOT: ", name, " error=", error)
func run() -> void:
	var lab: Control = load("res://scenes/shield_lab.tscn").instantiate()
	root.add_child(lab)
	for i in range(20): await process_frame
	lab.set_parameter("sat_moment_am2", 3e22, true)
	lab.runner.speed = 2000
	lab.toggle_play()
	var deadline := Time.get_ticks_msec() + 15000
	while lab.runner.frame.elapsed_s < 800 and Time.get_ticks_msec() < deadline: await process_frame
	lab.runner.set_playing(false)
	for i in range(20): await process_frame
	await save("shield-lab-main.png")
	lab.tabs.current_tab = 1
	for i in range(5): await process_frame
	await save("shield-lab-theory.png")
	if FileAccess.file_exists("res://docs/validation/shield-experiment-example.json"):
		var example: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/shield-experiment-example.json"))
		lab.experiment.spec = example.spec; lab.experiment.results = example.cells; lab.experiment.total = example.cells.size()
		lab._experiment_updated(); lab.tabs.current_tab = 2
		for i in range(5): await process_frame
		lab.tabs.get_child(2).scroll_vertical = 10000
		for i in range(5): await process_frame
		await save("shield-lab-experiment.png")
	lab.tabs.current_tab = 1
	root.size = Vector2i(1100, 700); root.content_scale_size = Vector2i(1100, 700)
	for i in range(10): await process_frame
	await save("shield-lab-minimum.png")
	lab.queue_free(); await process_frame
	quit()
