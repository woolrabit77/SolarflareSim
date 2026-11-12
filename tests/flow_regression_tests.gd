extends SceneTree
const IO=preload("res://scripts/controller/data_io.gd")
var checks: Array=[]
var failed: int=0

func _initialize() -> void: run.call_deferred()

func check(ok: bool,name: String) -> void:
	checks.append({"name":name,"passed":ok})
	if not ok: failed+=1;printerr("FAIL: "+name)

func settle(app: Control) -> void:
	for i in range(240):
		app.view.overlay.update(app.view)
		await process_frame
		if app.view.overlay.task<0 and not app.view.overlay.completed_key.is_empty(): return

# 2026-10-21 trim: the fast visual clock and the GPU wind-line CME slab shader
# (wind_paths.gd) were retired. Removed: visual-only 7 days/s clock, particle-toggle
# time switch, GPU CME slab uniforms. The launch now opens at first arrival, so the
# transit-jump check first reapplies a solar-release start. Original in
# .runtime/baselines/20261021-fix/tests/.
func run() -> void:
	var app: Control=(load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	app.set_process(false)
	app.view.set_process(false)
	check(app.view.playback_rate==100.0 and app.sim.speed==100.0 and app.sim.transit_speed==100.0,"Default requested playback rate is 100x in visual and precise controls")
	app.set_playback_rate(604800)
	check(app.sim.speed==604800.0 and app.sim.transit_speed==604800.0,"Maximum 7 days per second reaches the solver and transit rates")
	check(is_equal_approx(exp(app.rate_slider.max_value),604800.0) and app.rate_readout.text.contains("일/s"),"Rate slider reaches 7 days/s and displays understandable units")
	app.set_playback_rate(100)
	app.pending.start_at_arrival=false
	app.sync_inputs()
	app.apply_settings()
	check(app.sim.in_transit(),"Solar-release start is still in source transit")
	app.view.overlay.clear()
	await settle(app)
	var before_key: String=app.view.overlay.completed_key
	app.jump_to_arrival()
	await settle(app)
	check(not app.sim.in_transit() and before_key!=app.view.overlay.completed_key,"Jump across source transit regenerates geometry for arrived IMF")
	app.sim.advance_transit(1234.0)
	app.sim.start_recording()
	app.sim.recording=false
	app.sim.seek(0)
	app.view.preview_time_s=999999
	app.continue_from_frame()
	check(app.view.preview_time_s==app.sim.engine.time_s and app.sim.replay_index<0,"Continue from recorded frame synchronizes the display clock")
	app.queue_free()
	await process_frame
	IO.write_json("res://docs/validation/flow-regression-results.json",{"passed":checks.size()-failed,"failed":failed,"checks":checks,"scope":"2026-10-21 trimmed: rate limits, transit-jump geometry and replay continuation after GPU wind-line retirement"})
	print("VERIFICATION: %d passed, %d failed" % [checks.size()-failed,failed])
	quit(0 if failed==0 else 1)
