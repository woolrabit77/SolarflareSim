extends SceneTree
## Narrow review findings: real view-cache route, without manual overlay.update.
const Config=preload("res://scripts/model/config.gd")
const IO=preload("res://scripts/controller/data_io.gd")
var checks: Array=[]
var failures: int=0
func _initialize() -> void:run.call_deferred()
func check(ok: bool,name: String) -> void:
	checks.append({"name":name,"passed":ok})
	if not ok:failures+=1;printerr("FAIL: "+name)
func settle(main: Control) -> bool:
	for i in range(180):
		await process_frame;main._process(0);main.view._process(0)
		if main.physics_runner.task<0 and main.view.overlay.lines.visible and not main.view.overlay.pending:return true
	return false
func run() -> void:
	var main: Control=load("res://scenes/main.tscn").instantiate();root.add_child(main);await process_frame
	main.set_process(false);main.view.set_process(false);main.workspace.set_process(false);main.research_view.set_process(false)
	var c: Dictionary=Config.defaults();c.tracers=16;c.source_mode="Local boundary";c.start_at_arrival=false;c.placement="GEO orbit";c.compute_backend="Native CPU"
	main.sim.reset(c);main.workspace.line_density.value=8;main.workspace._process(0);main.view.invalidate()
	if not await settle(main):push_error("Pause regression initial geometry did not settle");quit(1);return
	main.sim.running=true;main._process(1.0/15.0)
	main.workspace.line_density.value=32;main.workspace._process(0);main.view._process(0)
	# Pause before publication: the outstanding numerical batch is discarded.
	main.sim.running=false
	var settled: bool=await settle(main)
	check(settled and main.view.line_density==32 and not main.view.overlay.coherent_updates,"Pause starts independent replacement geometry through the actual view cache after a pending density change")
	check(main.physics_runner.published_batches==0 and main.sim.engine.time_s==0.0,"The discarded pre-pause numerical state and its geometry do not publish late")
	# A geometry-only publication can have the same numerical epoch.
	main.sim.running=true;main.sim.speed=0.0
	main.workspace.line_density.value=48;main.workspace._process(0);main._process(1.0/15.0);main.view._process(0)
	check(await settle(main) and main.view.line_density==48 and main.sim.engine.time_s==0.0,"Same-epoch integrated geometry invalidates the view cache and becomes visible")
	main.sim.running=false
	main.queue_free();await process_frame
	IO.write_json("res://docs/validation/particle-line-pause.json",{"passed":checks.size()-failures,"failed":failures,"checks":checks,"scope":"New review-found pause and same-epoch view-cache transitions only; prior successful 5/8 playback/display checks not repeated"})
	print("PARTICLE LINE PAUSE: %d passed, %d failed" % [checks.size()-failures,failures]);quit(0 if failures==0 else 1)
