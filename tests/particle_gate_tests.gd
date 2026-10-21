extends SceneTree
const IO = preload("res://scripts/controller/data_io.gd")
var cases: Array=[]
var failed: int=0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, name: String) -> void:
	cases.append({"name":name,"passed":ok})
	if not ok: failed+=1;printerr("FAIL: "+name)

func run() -> void:
	var app := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	app.play()
	app.particles_check.button_pressed=false
	var before: Dictionary=app.sim.snapshot()
	app._process(10.0)
	check(app.sim.snapshot()==before and not app.view.layers["Particles"],"Particle switch off holds numerical time, positions, velocities and source transit")
	app.single_step()
	check(app.sim.snapshot()==before and not app.sim.running,"Single-step cannot integrate while particles are disabled")
	app.start_sweep()
	check(not app.sweep.active and not app.sim.busy,"Automatic experiments cannot bypass the disabled particle computation")
	app.live_moment.value=2.0
	# 2026-10-21: default launch is at first inlet arrival, not t=0; compare to the held clock.
	check(app.sim.config.sat_moment_am2==2e16 and app.sim.on.time_s==before.on.time_s,"Field and satellite edits still apply while particle motion is held")
	app.particles_check.button_pressed=true
	app.play()
	# Physics publishes from a worker thread; wait (bounded) for the first resumed batch.
	for i in range(300):
		if app.sim.on.time_s>before.on.time_s: break
		await process_frame
	# 2026-10-21: the popup "Particles" layer checkbox was retired (layer_checks has no entry);
	# particles_check is the single switch.
	check(app.sim.on.time_s>before.on.time_s and app.view.layers["Particles"] and app.particles_check.button_pressed and not app.layer_checks.has("Particles"),"Re-enabling particles resumes saved state with a single synchronized switch")
	app.sim.running=false
	app.queue_free()
	await process_frame
	IO.write_json("res://docs/validation/particle-gate-results.json",{"passed":cases.size()-failed,"failed":failed,"checks":cases,"scope":"latest user-requested particle-computation gate only; prior successful checks not repeated"})
	print("VERIFICATION: %d passed, %d failed" % [cases.size()-failed,failed])
	quit(0 if failed==0 else 1)
