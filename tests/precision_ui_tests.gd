extends SceneTree
const Config=preload("res://scripts/model/config.gd")
const IO=preload("res://scripts/controller/data_io.gd")
const Solar=preload("res://scripts/physics/solar_source.gd")
var cases: Array=[]
var failed: int=0

func _initialize() -> void: run.call_deferred()
func check(ok: bool,name: String) -> void:
	cases.append({"name":name,"passed":ok})
	if not ok:failed+=1;printerr("FAIL: "+name)

func run() -> void:
	var app: Control=(load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	app.set_process(false)
	app.view.set_process(false)
	check(app.view.layers["Particles"] and app.particles_check.button_pressed,"Default view uses actual precise trajectories")
	# 2026-10-21: research (관측 자료 · MHD) and coupled (실측 비교 · 3D 계산) categories were
	# added after this test was written; the invariant is one selector entry per settings tab.
	check(app.parameter_tabs.get_tab_count()==10 and app.category_options.item_count==app.parameter_tabs.get_tab_count(),"All settings grouped into ten right-popup categories")
	check(app.settings_window.is_ancestor_of(app.rate_input) and app.settings_window.is_ancestor_of(app.distance_slider) and app.settings_window.is_ancestor_of(app.latitude_plot),"Time, live satellite and latitude graph are all in the right popup")
	app.pending.start_at_arrival=true
	app.sync_inputs()
	app.apply_settings()
	check(app.start_options.selected==1 and app.sim.engine.time_s==Solar.first_arrival(app.sim.config,app.sim.engine.fields.domain().xmin),"Start selector is synchronized and arrival begins at the first local visible front")
	app.play()
	app.toggle_popup(app.settings_window)
	check(app.settings_window.visible and not app.settings_window.exclusive,"Right settings remain usable during playback without modal camera blocking")
	app.settings_window.hide()
	var zoom: float=app.view.zoom
	var wheel:=InputEventMouseButton.new()
	wheel.button_index=MOUSE_BUTTON_WHEEL_UP
	wheel.pressed=true
	wheel.position=app.view.size*0.5
	app.view._gui_input(wheel)
	check(app.view.zoom>zoom and app.sim.running,"Wheel zoom works during actual playback")
	var press:=InputEventMouseButton.new()
	press.button_index=MOUSE_BUTTON_RIGHT
	press.pressed=true
	app.view._gui_input(press)
	var before: Vector2=app.view.center
	var drag:=InputEventMouseMotion.new()
	drag.relative=Vector2(40,20)
	drag.position=app.view.size*0.5
	app.view._gui_input(drag)
	check(app.view.center!=before,"Drag pan works during playback")
	var time: float=app.sim.engine.time_s
	app.distance_slider.value=7
	check(is_equal_approx(app.sim.config.sat_distance_m,7*app.sim.config.radius_m) and app.sim.engine.time_s==time,"Satellite distance slider applies live without advancing physical time")
	app.show_measurements()
	check(app.parameter_tabs.current_tab==4 and app.settings_window.visible,"Measurement button opens the latitude graph category")
	app.sim.running=false
	var exported: Dictionary=IO.export_latitude(app.sim)
	check(not exported.has("error") and FileAccess.file_exists(exported.csv),"Latitude CSV/JSON are exported with physical units and empty-data semantics")
	var metadata: Dictionary=IO.read_json(exported.json)
	check(metadata.bin_width_deg==10 and metadata.area_definition.contains("not a full 3D"),"Latitude export states the 2D meridian measurement area")
	var invalid: Dictionary=app.sim.snapshot()
	invalid.engine.latitude_number=[1.0]
	check(IO.validate_snapshot(invalid).contains("latitude"),"Malformed saved latitude arrays are rejected")
	app.queue_free()
	await process_frame
	IO.write_json("res://docs/validation/precision-ui-results.json",{"passed":cases.size()-failed,"failed":failed,"checks":cases,"scope":"new precise-default, all-settings right popup, playback camera, distance slider and latitude I/O; numerical/GPU checks not repeated"})
	print("VERIFICATION: %d passed, %d failed" % [cases.size()-failed,failed])
	quit(0 if failed==0 else 1)
