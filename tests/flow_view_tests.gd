extends SceneTree
const IO=preload("res://scripts/controller/data_io.gd")
var checks: Array=[]
var failed: int=0

func _initialize() -> void: run.call_deferred()

func check(ok: bool,name: String) -> void:
	checks.append({"name":name,"passed":ok})
	if not ok: failed+=1;printerr("FAIL: "+name)

# 2026-10-21 trim: the persistent GPU wind-line view (wind_paths.gd) and its separate
# visual clock were retired; paths now come only from particle/MHD results and
# display_time() is the solver clock. Checks for default wind-only mode, 10x/20x visual
# clock, line-mesh reuse and the five-tab layout were removed. Remaining checks cover
# controls that still exist. Original: .runtime/baselines/20261021-fix/tests/.
func run() -> void:
	var app: Control=(load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	app.set_process(false)
	app.view.set_process(false)
	check(app.view.display_time()==app.sim.engine.time_s,"Display uses the solver clock; no separate visual clock")
	app.play()
	app.view.focus_planet()
	var earth_zoom: float=app.view.zoom
	app.set_zoom(earth_zoom*2.0)
	check(app.view.zoom==earth_zoom*2.0 and app.sim.running,"Bottom zoom works during playback")
	app.view.focus_satellite()
	var satellite_zoom: float=app.view.zoom
	app.set_zoom(satellite_zoom*0.5)
	check(app.view.zoom==satellite_zoom*0.5,"Satellite focus also supports zoom out")
	app.moment_slider.value=18
	check(is_equal_approx(app.sim.config.sat_moment_am2,1e18),"Log moment slider applies SI moment immediately")
	app.live_moment.value=2.5
	check(is_equal_approx(app.sim.config.sat_moment_am2,2.5e18),"Scientific coefficient preserves the selected exponent")
	app.live_moment.value=0
	check(app.sim.config.sat_moment_am2==0.0,"Zero dipole moment remains available")
	var wind_tab: Node=app.parameter_tabs.get_child(1)
	check(wind_tab.is_ancestor_of(app.inputs.storm_duration_s.spin) and wind_tab.is_ancestor_of(app.inputs.speed_m_s.spin),"Ordinary wind and finite CME settings share the same tab")
	check(app.info_buttons.storm_duration_s.tooltip_text.contains("일반 태양풍은 계속"),"Duration info explains finite CME duration versus continuous quiet supply")
	app.info_buttons.storm_duration_s.pressed.emit()
	check(app.parameter_help.dialog_text.contains("CME"),"Info icon opens a native explanatory popup")
	app.parameter_help.hide()
	app.sim.running=false
	app.particles_check.button_pressed=false
	var held: Dictionary=app.sim.snapshot()
	app.single_step()
	check(app.sim.snapshot()==held,"Single-step holds numerical state while particle calculation is off")
	app.toggle_recording()
	check(not app.sim.recording,"Particle-off mode cannot record fake particle frames")
	app.particles_check.button_pressed=true
	app.queue_free()
	await process_frame
	IO.write_json("res://docs/validation/flow-view-results.json",{"passed":checks.size()-failed,"failed":failed,"checks":checks,"scope":"2026-10-21 trimmed: remaining zoom/moment/settings-tab/particle-off controls after GPU wind-line view retirement"})
	print("VERIFICATION: %d passed, %d failed" % [checks.size()-failed,failed])
	quit(0 if failed==0 else 1)
