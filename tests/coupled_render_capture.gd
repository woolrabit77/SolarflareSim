extends SceneTree
const IO=preload("res://scripts/controller/data_io.gd")
func _initialize() -> void:run.call_deferred()
func run() -> void:
	# Environment limit (2026-10-21): needs a real renderer; frame_post_draw never fires headless.
	if DisplayServer.get_name()=="headless":print("SKIPPED: rendered capture requires a non-headless run");quit(0);return
	var main: Control=load("res://scenes/main.tscn").instantiate();root.add_child(main)
	await process_frame
	main.research_panel.open_data("res://assets/research/mhd-20230424.json")
	main.research_view.field="b"
	for i in range(900):
		await process_frame
		if main.research_view.texture!=null and main.research_view.geometry_task<0:break
	if main.research_view.texture==null:push_error("New same-event MHD geometry did not publish");quit(1);return
	main.parameter_tabs.current_tab=9;main.category_options.select(9)
	main.toggle_popup(main.settings_window)
	for i in range(8):await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://docs/validation/coupled-comparison.png")
	var folder: String=main.coupled_panel.job.folder
	main.coupled_panel.start_button.pressed.emit()
	for i in range(50):await process_frame
	var active: bool=main.coupled_panel.job.state in ["solving","converting"]
	main.coupled_panel.cancel_button.pressed.emit()
	for i in range(300):
		await process_frame
		if main.coupled_panel.job.state=="cancelled":break
	var cancelled: bool=main.coupled_panel.job.state=="cancelled"
	root.size=Vector2i(1100,700)
	for i in range(10):await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://docs/validation/coupled-comparison-narrow.png")
	IO.write_json("res://docs/validation/coupled-render-results.json",{"compute_button_started":active,"cancel_button_completed":cancelled,"same_event_geometry_ms":main.research_view.sampling_ms,"renderer":RenderingServer.get_current_rendering_method(),"captures":["coupled-comparison.png","coupled-comparison-narrow.png"],"scope":"New native same-event comparison screen and real compute/cancel buttons; previous popup/keyboard/physics suites not repeated"})
	main.queue_free();await process_frame
	quit(0 if active and cancelled else 1)
