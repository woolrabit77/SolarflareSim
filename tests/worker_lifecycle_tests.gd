extends SceneTree
const Config = preload("res://scripts/model/config.gd")
const Simulation = preload("res://scripts/controller/simulation.gd")
const Runner = preload("res://scripts/controller/physics_runner.gd")
const IO = preload("res://scripts/controller/data_io.gd")
var passed: int=0
var failed: int=0
var cases: Array=[]

func _initialize() -> void: run.call_deferred()

func check(ok: bool, name: String) -> void:
	cases.append({"name":name,"passed":ok})
	if ok: passed+=1
	else: failed+=1;printerr("FAIL: "+name)

func wait_task(task_id: int) -> void:
	var deadline: int=Time.get_ticks_msec()+2000
	while not WorkerThreadPool.is_task_completed(task_id) and Time.get_ticks_msec()<deadline:
		OS.delay_msec(1)

func fixture() -> Dictionary:
	var c := Config.defaults()
	c.source_mode="Local boundary"
	c.radius_m=1000.0
	c.mass_kg=1e20
	c.sat_distance_m=5000.0
	c.sat_radius_m=100.0
	c.planet_b_t=0
	c.sat_moment_am2=0
	c.imf_1au_t=0
	c.speed_m_s=1000
	c.temperature_1au_k=1
	c.tracers=16
	c.dt_s=0.1
	return c

func run() -> void:
	var sim := Simulation.new(fixture())
	var runner := Runner.new()
	root.add_child(runner)
	sim.start_recording()
	sim.running=true
	runner.tick(sim,0.1)
	sim.recording=false
	sim.start_recording()
	wait_task(runner.task)
	runner.tick(sim,0)
	check(sim.step_index==0 and sim.frames.size()==1 and sim.record_phase==0.0,"Restarting a one-frame recording rejects outstanding previous-generation frames")
	sim.running=false
	runner.queue_free()
	await process_frame
	runner=Runner.new()
	root.add_child(runner)
	sim=Simulation.new(fixture())
	sim.running=true
	runner.tick(sim,0.1)
	var other := Simulation.new(fixture())
	other.running=true
	wait_task(runner.task)
	runner.tick(other,0)
	check(other.step_index==0 and other.on.time_s==0.0,"A canceled or replaced sweep cell cannot receive another simulation's outstanding state")
	other.running=false
	runner.queue_free()
	await process_frame
	var sweep := preload("res://scripts/controller/sweep.gd").new()
	runner=Runner.new()
	root.add_child(runner)
	sweep.start(fixture(),[5000.0,6000.0],[0.0],0.2)
	for i in range(100):
		if not sweep.active: break
		sweep.tick_background(runner,0.01)
		if runner.task>=0: wait_task(runner.task)
	check(not sweep.active and sweep.error.is_empty() and sweep.results.size()==2 and absf(sweep.results[0].measurement_elapsed_s-0.2)<1e-12 and absf(sweep.results[1].measurement_elapsed_s-0.2)<1e-12,"Background sweep completes both requested measurement windows without batch overshoot")
	runner.queue_free()
	await process_frame
	var app := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	app.sim.reset(fixture())
	app.pending=app.sim.config.duplicate(true)
	app.sync_inputs()
	app.sim.running=true
	app.physics_runner.tick(app.sim,0.1)
	app.sim.running=false
	app.shield_check.button_pressed=false
	wait_task(app.physics_runner.task)
	app.sim.running=true
	app.physics_runner.tick(app.sim,0)
	check(not app.sim.config.shield_on and app.sim.step_index==0,"Native ON/OFF display change survives publication after a pending-job pause and resume")
	app.sim.running=false
	app.sim.config.shield_on=true
	var state: Dictionary=app.sim.on.snapshot()
	state.particles=[{"id":999,"p":[-15000.0,2000.0,0.0],"source_y_m":2000.0,"v":[1000.0,0.0,0.0],"initial_v":[1000.0,0.0,0.0],"mass":1.67262192369e-27,"charge":1.602176634e-19,"weight":1.0,"kind":"Protons","measured":false}]
	state.next_id=1000
	app.sim.on.restore(state)
	app.view.trails.clear()
	app.view.trail_time=-1.0
	app.view.update_trails()
	var first: Vector2=app.view.trails[999].points[0]
	for i in range(220):
		app.sim.on.step()
		app.view.update_trails()
	# 2026-10-21: trails now keep only consecutive recent samples (<=192, <=70 s) and never
	# reconnect thinned old history with chords, so the earliest point is intentionally dropped.
	var tracked: Array=app.sim.on.particles.filter(func(p):return p.id==999)
	var track: Dictionary=app.view.trails.get(999,{"points":[first],"times":[]})
	var latest: Vector2=Vector2(tracked[0].p[0],tracked[0].p[1])/app.sim.config.radius_m if not tracked.is_empty() else Vector2.INF
	check(not tracked.is_empty() and track.points.size()<=192 and track.points.size()==track.times.size() and track.points.back()==latest and track.points[0]!=first,"Bounded trajectory window keeps only consecutive recent computed positions")
	app.queue_free()
	await process_frame
	IO.write_json("res://docs/validation/worker-lifecycle-results.json",{"passed":passed,"failed":failed,"checks":cases,"scope":"newly found worker lifecycle and trace issues plus asynchronous sweep; earlier passed checks not repeated"})
	print("VERIFICATION: %d passed, %d failed" % [passed,failed])
	quit(0 if failed==0 else 1)
