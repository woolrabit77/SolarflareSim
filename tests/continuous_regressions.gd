extends SceneTree
const Config = preload("res://scripts/model/config.gd")
const Simulation = preload("res://scripts/controller/simulation.gd")
const Fields = preload("res://scripts/physics/fields.gd")
const Geometry = preload("res://scripts/view/field_geometry.gd")
const EM = preload("res://scripts/physics/em.gd")
const IO = preload("res://scripts/controller/data_io.gd")
var passed: int=0
var failed: int=0
var cases: Array=[]

func _initialize() -> void: run.call_deferred()

func check(ok: bool, name: String) -> void:
	cases.append({"name":name,"passed":ok})
	if ok: passed+=1
	else: failed+=1;printerr("FAIL: "+name)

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

func review_regressions() -> void:
	var c := fixture()
	c.planet_b_t=3e-5
	var f := Fields.new(c)
	var geometry := Geometry.new()
	geometry.generate(c,0,"Planet",12,f.domain())
	var aligned := true
	for i in range(0,geometry.result.vertices.size(),2):
		var a: Vector3=geometry.result.vertices[i]
		var b: Vector3=geometry.result.vertices[i+1]
		var delta: float=geometry.result.uv[i+1].x-geometry.result.uv[i].x
		var mid: Vector3 = (a+b)*0.5*c.radius_m
		var field: PackedFloat64Array=f.planet_field(EM.vec(mid.x,mid.y))
		aligned=aligned and delta*Vector2(b.x-a.x,b.y-a.y).dot(Vector2(field[0],field[1]))>=-1e-20
	check(aligned and not geometry.result.vertices.is_empty(),"Signed line arclength makes animated phase follow B on both integration halves")
	c.storm_enabled=true
	c.storm_start_s=0
	c.storm_duration_s=1
	c.storm_speed_m_s=1000
	f=Fields.new(c)
	check(f.storm_arrival(f.domain().xmax)==28.0 and f.wind(28.5,f.domain().xmax).storm,"Legacy CME geometry update interval includes travel across the full domain")
	var sim := Simulation.new(fixture())
	sim.start_recording()
	sim.apply_live_satellite({"sat_moment_am2":1e6})
	sim.apply_live_satellite({"sat_moment_am2":2e6})
	sim.seek(1)
	sim.resume_from_replay()
	check(sim.live_events.size()==1 and sim.history.all(func(row):return int(row.get("segment",0))<=1),"Continuing an earlier same-time live state removes discarded future segments")
	var output := IO.export_run(sim,"review-regression")
	var csv_ok := not output.has("error")
	if csv_ok:
		var file := FileAccess.open(output.csv,FileAccess.READ)
		var columns := file.get_csv_line()
		while not file.eof_reached():
			var row := file.get_csv_line()
			if row.size()==columns.size(): csv_ok=csv_ok and row[columns.find("segment")].to_int()<=1
	check(csv_ok,"CSV cannot export a discarded future configuration sharing the current timestamp")

func async_physics() -> void:
	var c := fixture()
	var serial := Simulation.new(c)
	var origin: Dictionary=serial.snapshot()
	serial.step()
	var job := preload("res://scripts/controller/physics_job.gd").new()
	var controls := {"last_history_time":0.0,"speed":1.0,"accumulator":0.0,"recording":false,"record_phase":0.0,"recording_bytes":0,"frame_count":0}
	job.advance(c,origin,controls,0.1)
	check(job.result.state==serial.snapshot(),"Isolated worker preserves exact serial Float64 state and numerical step")
	check(origin.on.time_s==0 and origin.off.time_s==0,"Worker never mutates its input state or live scene")
	controls.recording=true
	controls.frame_count=899
	job.advance(c,origin,controls,0.1)
	check(job.result.frames.size()==1 and not job.result.recording,"Worker recording honors global 900-frame limit across batches")
	var runner := preload("res://scripts/controller/physics_runner.gd").new()
	root.add_child(runner)
	var sim := Simulation.new(c)
	sim.running=true
	runner.tick(sim,0.1)
	sim.apply_live_satellite({"sat_moment_am2":1e6})
	sim.running=false
	var changed: Dictionary=sim.snapshot()
	for i in range(200):
		if WorkerThreadPool.is_task_completed(runner.task): break
		await create_timer(0.01).timeout
	runner.tick(sim,0)
	check(sim.snapshot()==changed,"Completed old worker state cannot overwrite a live edit or paused time")
	sim.running=true
	runner.tick(sim,0.1)
	for i in range(200):
		if WorkerThreadPool.is_task_completed(runner.task): break
		await create_timer(0.01).timeout
	# Do not launch a third batch; pause immediately after the published one.
	runner.tick(sim,0)
	sim.running=false
	check(sim.step_index>0 and sim.config.sat_moment_am2==1e6 and runner.published_batches==1,"Current worker batch publishes paired state while preserving edited field")
	runner.queue_free()
	await process_frame

func ui_regressions() -> void:
	var app := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	# 2026-10-21: the map_low/map_high color-range spinboxes were retired from the immersive
	# shell (the unified workspace palette owns the range, see unified_color_cache_regressions).
	# Their two checks were removed; sync_scale() must remain a safe no-op.
	app.view.field_min_t=1e-14
	app.view.field_max_t=1e-6
	app.view.field_unit="T"
	app.sync_scale()
	check(app.map_low==null and app.view.field_min_t==1e-14 and app.view.field_max_t==1e-6,"Retired color-range inputs leave the actual Tesla range untouched")
	check(app.view.layers["Coordinate grid"] and app.view.layers["Coordinate readout"],"Continuous view preserves default Cartesian grid, basis and coordinate aids")
	app.sweep.start(fixture(),[5000.0],[0.0],100000.0)
	app.sim.busy=true
	app._process(0)
	check(app.cancel_sweep_button.visible and not app.cancel_sweep_button.disabled and not app.telemetry_window.visible,"Active sweep retains a reachable bottom cancellation control while popup is locked")
	app.cancel_sweep_button.pressed.emit()
	check(not app.sweep.active and not app.sim.busy,"Bottom cancellation releases sweep ownership immediately")
	app.queue_free()
	await process_frame

func run() -> void:
	review_regressions()
	await async_physics()
	await ui_regressions()
	IO.write_json("res://docs/validation/continuous-regressions.json",{"passed":passed,"failed":failed,"checks":cases,"scope":"newly discovered review/render issues and isolated physics worker only; prior 33-check success not repeated"})
	print("VERIFICATION: %d passed, %d failed" % [passed,failed])
	quit(0 if failed==0 else 1)
