extends RefCounted
## Opt-in exported renderer check for the user's running-particle issue only.
const Config=preload("res://scripts/model/config.gd")
const IO=preload("res://scripts/controller/data_io.gd")

func save(shell: Control,path: String) -> void:
	await RenderingServer.frame_post_draw
	shell.get_viewport().get_texture().get_image().save_png(path)

func run(shell: Control,folder: String) -> bool:
	DirAccess.make_dir_recursive_absolute(folder)
	shell.get_window().size=Vector2i(1500,950)
	var c: Dictionary=Config.defaults();c.tracers=48;c.dt_s=0.05;c.source_mode="Local boundary";c.start_at_arrival=false;c.placement="GEO orbit";c.compute_backend="Native CPU"
	if not shell.sim.reset(c):push_error(shell.sim.last_error);return false
	shell.pending=c.duplicate(true);shell.sync_inputs();shell.sync_live()
	for i in range(4000):
		if not shell.sim.step():push_error(shell.sim.last_error);return false
		if i%12==0:shell.view.update_trails()
	shell.view.focus_planet();shell.workspace.line_density.value=16;shell.workspace._process(0);shell.view.invalidate()
	for i in range(300):
		await shell.get_tree().process_frame
		if shell.view.overlay.lines.visible and not shell.view.overlay.pending:break
	if not shell.view.overlay.lines.visible:push_error("Initial particle B geometry missing");return false
	shell.sim.speed=100.0;shell.sim.running=true
	var last_batch: int=shell.physics_runner.published_batches
	var visible_batches: int=0;var exact_batches: int=0;var batches: int=0
	var densities: Array=[]
	var captured_64: bool=false;var captured_24: bool=false
	var capture_epochs: Dictionary={}
	for i in range(240):
		if i==5:shell.workspace.line_density.value=64
		await shell.get_tree().process_frame
		await RenderingServer.frame_post_draw
		if shell.physics_runner.published_batches!=last_batch:
			last_batch=shell.physics_runner.published_batches;batches+=1
			if shell.view.overlay.lines.visible:
				visible_batches+=1
				if shell.view.overlay.generation_time==shell.sim.engine.time_s:exact_batches+=1
			if shell.view.overlay.completed_key.ends_with(":"+str(shell.view.line_density)) and not shell.view.line_density in densities:densities.append(shell.view.line_density)
		if not shell.view.overlay.pending and shell.view.overlay.lines.visible:
			if shell.view.line_density==64 and not captured_64:
				shell.workspace.refresh_readout()
				await save(shell,folder.path_join("particle-lines-64-running.png"))
				captured_64=true;capture_epochs["64"]=shell.sim.engine.time_s
				shell.workspace.line_density.value=24
			elif shell.view.line_density==24 and captured_64:
				shell.workspace.refresh_readout()
				await save(shell,folder.path_join("particle-lines-24-running.png"))
				captured_24=true;capture_epochs["24"]=shell.sim.engine.time_s
				if batches>=4:break
	shell.sim.running=false
	var passed: bool=batches>=4 and visible_batches==batches and exact_batches==batches and 64 in densities and 24 in densities and captured_64 and captured_24
	IO.write_json(folder.path_join("particle-lines-render.json"),{"passed":passed,"fixture":{"tracers":48,"dt_s":0.05,"source_mode":"Local boundary","placement":"GEO orbit","initial_elapsed_s":200.0,"density_edits":[16,64,24]},"published_batches":batches,"visible_batches":visible_batches,"exact_epoch_batches":exact_batches,"applied_densities":densities,"capture_epochs_s":capture_epochs,"captures_after_density_applied":captured_64 and captured_24,"geometry_ms":shell.view.overlay.generation_ms,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"captures":["particle-lines-64-running.png","particle-lines-24-running.png"],"scope":"Focused native follow-up for review-found misleading pending text and screenshots taken before requested density applied. Same bounded fixture; old numerical/physics/CUDA/MHD checks not rerun."})
	if not passed:push_error("Running particle B geometry disappeared after density edits")
	return passed
