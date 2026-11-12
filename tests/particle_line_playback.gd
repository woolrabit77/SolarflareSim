extends SceneTree
## Only the reported running-particle density-change disappearance.
const Config=preload("res://scripts/model/config.gd")
const IO=preload("res://scripts/controller/data_io.gd")
var checks: Array=[]
var failures: int=0
func _initialize() -> void:run.call_deferred()
func check(ok: bool,name: String) -> void:
	checks.append({"name":name,"passed":ok})
	if not ok:failures+=1;printerr("FAIL: "+name)
func wait_worker(id: int) -> void:
	while id>=0 and not WorkerThreadPool.is_task_completed(id):await process_frame
func run() -> void:
	var main: Control=load("res://scenes/main.tscn").instantiate();root.add_child(main);await process_frame
	main.set_process(false);main.workspace.set_process(false);main.view.set_process(false);main.research_view.set_process(false)
	var c: Dictionary=Config.defaults();c.tracers=16;c.source_mode="Local boundary";c.start_at_arrival=false;c.placement="GEO orbit";c.compute_backend="Native CPU"
	main.sim.reset(c);main.workspace.line_density.value=8;main.workspace.last_style="";main.workspace._process(0)
	await wait_worker(main.view.overlay.task)
	main.view.overlay.clear();main.view.overlay.update(main.view);await wait_worker(main.view.overlay.task);main.view.overlay.update(main.view)
	check(main.view.overlay.lines.visible,"Particle B geometry is visible before playback")
	main.sim.running=true
	# Use the real user-facing SpinBox signal, then the real numerical worker.
	main.workspace.line_density.value=32;main.workspace._process(0)
	var visible_batches: int=0
	var exact_batches: int=0
	for i in range(8):
		main._process(1.0/15.0)
		await wait_worker(main.physics_runner.task)
		main._process(0.0);main.view._process(0.0)
		if main.view.overlay.lines.visible:visible_batches+=1
		if main.view.overlay.lines.visible and main.view.overlay.generation_time==main.sim.engine.time_s:exact_batches+=1
	check(main.sim.engine.time_s>0 and main.physics_runner.published_batches>=8,"Actual numerical batches continue while line density changes")
	check(visible_batches>=7,"B lines remain visible during advancing playback after changing line count")
	check(exact_batches>=7,"Visible dynamic B lines share the exact published particle/map epoch")
	main.sim.running=false;await wait_worker(main.view.overlay.task);main.view.overlay.update(main.view)
	await wait_worker(main.view.overlay.task);main.view.overlay.update(main.view)
	check(main.view.overlay.lines.visible and not main.view.overlay.pending and main.view.line_density==32,"The requested density completes and remains visible after pause")
	main.queue_free();await process_frame
	IO.write_json("res://docs/validation/particle-line-playback.json",{"passed":checks.size()-failures,"failed":failures,"checks":checks,"visible_advancing_batches":visible_batches,"exact_epoch_batches":exact_batches,"scope":"Only reported density change during moving-satellite particle playback; old physics/CUDA/unified suites not rerun"})
	print("PARTICLE LINE PLAYBACK: %d passed, %d failed" % [checks.size()-failures,failures]);quit(0 if failures==0 else 1)
