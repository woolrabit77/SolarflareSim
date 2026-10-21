extends RefCounted
## Explicit, opt-in native release UI capture. Never runs during ordinary use.
const Config=preload("res://scripts/model/config.gd")
const IO=preload("res://scripts/controller/data_io.gd")

func settle_mhd(shell: Control,target: float) -> bool:
	for i in range(180):
		await shell.get_tree().process_frame
		if shell.research_view.texture!=null and shell.research_view.geometry_field_time==target:
			await RenderingServer.frame_post_draw
			return true
	push_error("Unified capture did not publish the requested saved field time")
	return false

func save(shell: Control,path: String) -> void:
	await shell.get_tree().process_frame
	await RenderingServer.frame_post_draw
	shell.get_viewport().get_texture().get_image().save_png(path)

func run(shell: Control,folder: String) -> bool:
	DirAccess.make_dir_recursive_absolute(folder)
	shell.get_window().size=Vector2i(1430,900)
	if not "--capture-resume-mhd" in OS.get_cmdline_user_args():
		var c: Dictionary=Config.defaults();c.tracers=48;c.dt_s=0.05;c.source_mode="Local boundary";c.compute_backend="Native CPU"
		shell.sim.reset(c);shell.pending=c.duplicate(true);shell.sync_inputs();shell.sync_live()
		for i in range(1600):
			if not shell.sim.step():push_error(shell.sim.last_error);return false
			if i%2==0:shell.view.update_trails()
		shell.view.reset_view();shell.workspace.fit_result();shell.view.invalidate()
		await shell.settle_field_geometry()
		await save(shell,folder.path_join("unified-particles.png"))
	# Change an inactive experiment's appearance first to exercise model separation.
	shell.view.planet_renderer.set_planet("Mars")
	shell.coupled_panel.open_pressure_case()
	# This loader deliberately runs off the UI thread; wait for publication.
	for i in range(180):
		await shell.get_tree().process_frame
		if shell.coupled_panel.load_task<0 and shell.result_context.is_mhd():break
	if not shell.result_context.is_mhd():push_error("Stored MHD did not finish loading");return false
	var saved_time: float=shell.research_player.dataset.times[5]
	shell.research_player.seek(saved_time)
	for invalid_body in [null,[]]:
		shell.research_player.dataset.metadata.body_name=invalid_body;shell.workspace._process(0)
		if shell.research_view.planet_texture!=null:push_error("Invalid body attribution was not neutralized");return false
	shell.research_player.dataset.metadata.body_name="Earth";shell.workspace._process(0)
	shell.workspace.fit_result()
	if not await settle_mhd(shell,saved_time):return false
	await save(shell,folder.path_join("unified-mhd-wide.png"))
	shell.get_window().size=Vector2i(1100,720)
	await shell.get_tree().process_frame
	shell.workspace.fit_result();shell.toggle_popup(shell.settings_window)
	await save(shell,folder.path_join("unified-mhd-settings.png"))
	IO.write_json(folder.path_join("unified-render-results.json"),{"passed":true,"captures":["unified-particles.png","unified-mhd-wide.png","unified-mhd-settings.png"],"window_sizes":[[1430,900],[1100,720]],"published_mhd_time_s":shell.research_view.geometry_field_time,"common_time_s":shell.result_context.display_time(),"body":shell.workspace.body_renderer.planet_name,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"scope":"Native exported unified screen only: bounded 48-tracer rendering fixture and stored completed BATS-R-US field, shared controls at two sizes; no new production solver, CUDA benchmark or old suite rerun"})
	return true
