extends RefCounted
## Opt-in display-only regression for B lines over the completed MHD field.
const IO=preload("res://scripts/controller/data_io.gd")

func snapshot(shell: Control,path: String) -> Image:
	await shell.get_tree().process_frame
	await RenderingServer.frame_post_draw
	var picture: Image=shell.get_viewport().get_texture().get_image()
	picture.save_png(path)
	return picture

func run(shell: Control,folder: String) -> bool:
	DirAccess.make_dir_recursive_absolute(folder)
	shell.get_window().size=Vector2i(1500,950)
	shell.coupled_panel.open_event_case()
	for i in range(600):
		await shell.get_tree().process_frame
		if shell.coupled_panel.load_task<0:break
	if not shell.result_context.is_mhd():push_error("Completed MHD result did not load");return false
	var epoch: float=shell.research_player.dataset.times[-1]
	shell.research_player.seek(epoch);shell.workspace.fit_result()
	shell.result_context.palette.set_range("b",0,80e-9,false);shell.workspace.sync_palette()
	if not await preload("res://scripts/diagnostics/event_render_capture.gd").new().settle(shell,epoch):push_error("MHD line capture field did not publish");return false
	var viewer: Control=shell.research_view
	if not viewer.show_magnetic or viewer.magnetic_lines.is_empty():push_error("MHD B geometry missing");return false
	var line_count: int=viewer.magnetic_lines.size()
	# Toggle only drawing, preserving the exact published geometry and scalar map.
	viewer.set_process(false)
	var positions_before: PackedByteArray=var_to_bytes(viewer.magnetic_lines)
	var visible_picture: Image=await snapshot(shell,folder.path_join("mhd-magnetic-lines.png"))
	viewer.show_magnetic=false;viewer.queue_redraw()
	var hidden_picture: Image=await snapshot(shell,folder.path_join("mhd-magnetic-lines-off.png"))
	var rect: Rect2i=Rect2i(viewer.get_global_rect()).grow(-8)
	# Actual rendered pixels, not style constants: B must remain distinguishable
	# with the saturated map, fluid paths and velocity streamlines all enabled.
	var changed: int=0
	var strong: int=0
	for y in range(rect.position.y+50,rect.end.y):
		for x in range(rect.position.x,rect.end.x):
			var a: Color=visible_picture.get_pixel(x,y);var b: Color=hidden_picture.get_pixel(x,y)
			var difference: float=maxf(absf(a.r-b.r),maxf(absf(a.g-b.g),absf(a.b-b.b)))
			if difference>0.08:changed+=1
			if difference>0.35:strong+=1
	viewer.show_magnetic=true;viewer.show_map=false;viewer.queue_redraw()
	await snapshot(shell,folder.path_join("mhd-magnetic-lines-no-map.png"))
	var unchanged: bool=positions_before==var_to_bytes(viewer.magnetic_lines) and viewer.geometry_field_time==epoch and shell.result_context.display_time()==epoch
	var passed: bool=changed>2500 and strong>1200 and unchanged
	IO.write_json(folder.path_join("mhd-line-visibility.json"),{"passed":passed,"magnetic_half_paths":line_count,"changed_pixels_above_0_08":changed,"strong_pixels_above_0_35":strong,"geometry_and_epoch_unchanged":unchanged,"field_time_utc_s":epoch,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"captures":["mhd-magnetic-lines.png","mhd-magnetic-lines-off.png","mhd-magnetic-lines-no-map.png"],"scope":"Only B visibility in the exported MHD result over saturated color map and other enabled lines. No solver, particle or previously successful scientific check rerun."})
	if not passed:push_error("MHD B lines remain indistinguishable or changed the published result")
	return passed
