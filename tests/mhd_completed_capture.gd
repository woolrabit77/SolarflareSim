extends SceneTree
const IO=preload("res://scripts/controller/data_io.gd")
func _initialize() -> void:run.call_deferred()
func ready_geometry(main: Control) -> bool:
	for i in range(2400):
		await process_frame
		if main.research_active and main.research_player.dataset!=null and main.research_view.texture!=null and main.research_view.geometry_task<0 and is_equal_approx(main.research_view.geometry_field_time,main.research_player.field_time(main.research_player.time)):return true
	return false
func run() -> void:
	# Environment limit (2026-10-21): needs a real renderer; frame_post_draw never fires headless.
	if DisplayServer.get_name()=="headless":print("SKIPPED: rendered capture requires a non-headless run");quit(0);return
	var main: Control=load("res://scenes/main.tscn").instantiate();root.add_child(main);await process_frame
	main.coupled_panel.open_pressure_case()
	if not await ready_geometry(main):push_error("Initial computed MHD field did not render");quit(1);return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://docs/validation/mhd-pressure-before.png")
	main.research_player.seek(main.research_player.end_time())
	if not await ready_geometry(main):push_error("Final computed MHD field did not render");quit(1);return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://docs/validation/mhd-pressure-after.png")
	IO.write_json("res://docs/validation/mhd-completed-render-results.json",{"passed":true,"field_time_s":main.research_view.geometry_field_time,"field":"total B nT","range":[main.research_view.low,main.research_view.high],"source_sha256":main.research_player.dataset.metadata.source_sha256,"scope":"New completed direct-3D physical evolution at the same 0-100 nT scale; not a repeat of paired-event UI captures"})
	main.queue_free();await process_frame;quit(0)
