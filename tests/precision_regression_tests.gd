extends SceneTree
const Config=preload("res://scripts/model/config.gd")
const Particle=preload("res://scripts/physics/particle_engine.gd")
const Simulation=preload("res://scripts/controller/simulation.gd")
const IO=preload("res://scripts/controller/data_io.gd")
var cases: Array=[]
var failed: int=0
func _initialize() -> void:run.call_deferred()
func check(ok: bool,name: String) -> void:
	cases.append({"name":name,"passed":ok})
	if not ok:failed+=1;printerr("FAIL: "+name)
func run() -> void:
	var c: Dictionary=Config.defaults()
	c.source_mode="Local boundary"
	c.tracers=16
	c.compute_backend="Native CPU"
	var cpu:=Particle.new(c,true)
	c.compute_backend="CUDA GPU"
	var gpu:=Particle.new(c,true)
	check(cpu.step() and gpu.step(),"Both verified native backends still execute after metadata fix")
	check(cpu.accelerator.kernel.call("backend")=="Native CPU Float64" and gpu.accelerator.kernel.call("backend")=="CUDA GPU Float64","Backend provenance belongs to each isolated kernel instance")
	c.compute_backend="Native CPU"
	c.planet_b_t=0
	c.sat_moment_am2=1e30
	c.max_substeps=8
	var sim:=Simulation.new(c)
	var before: Dictionary=sim.snapshot()
	check(not sim.step() and sim.snapshot()==before,"Paired failure rolls back backend provenance and latitude state together")
	var invalid: Dictionary=before.duplicate(true)
	invalid.engine.compute_backend_actual=[]
	check(IO.validate_snapshot(invalid).contains("backend"),"Malformed backend recording metadata is rejected before restore")
	var app: Control=(load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	app.set_process(false)
	app.view.set_process(false)
	app.view.reset_view()
	var inlet: Vector2=app.view.screen(Vector2(app.sim.engine.fields.domain().xmin/app.sim.config.radius_m,0))
	check(inlet.x>=0 and inlet.x<app.view.size.x,"Arrival-start camera includes the first visible source inlet")
	var snapshot: Dictionary=app.sim.snapshot()
	# 2026-10-21: density now reaches the view through unified_workspace._process (one frame later).
	app.wind_density.value=8
	await process_frame
	app.view.zoom=app.view.overview_zoom()
	var low: int=0
	for i in range(128):if app.view.trajectory_visible(i):low+=1
	app.wind_density.value=64
	await process_frame
	app.view.zoom=app.view.overview_zoom()
	var high: int=0
	for i in range(128):if app.view.trajectory_visible(i):high+=1
	app.view.zoom*=16
	var close: int=0
	for i in range(128):if app.view.trajectory_visible(i):close+=1
	check(high>low and close>high and app.sim.snapshot()==snapshot,"Precise trajectory display density and zoom reveal more actual paths without changing physics")
	app.queue_free()
	await process_frame
	IO.write_json("res://docs/validation/precision-regression-results.json",{"passed":cases.size()-failed,"failed":failed,"checks":cases,"scope":"found backend provenance/rollback/recording/density/arrival camera issues only; prior successful suites not repeated"})
	print("VERIFICATION: %d passed, %d failed" % [cases.size()-failed,failed])
	quit(0 if failed==0 else 1)
