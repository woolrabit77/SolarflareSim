extends SceneTree
const IO=preload("res://scripts/controller/data_io.gd")
const Config=preload("res://scripts/model/config.gd")
const Solar=preload("res://scripts/physics/solar_source.gd")
var checks: Array=[]
var failed: int=0

func _initialize() -> void: run.call_deferred()

func check(ok: bool,name: String) -> void:
	checks.append({"name":name,"passed":ok})
	if not ok: failed+=1;printerr("FAIL: "+name)

# 2026-10-21 trim: wind-line zoom/density pool and the satellite/planet pressure-guide
# radii lived in the retired wind_paths.gd and were removed. "Fast arrival start opens at
# planetary plasma arrival" was superseded by the inlet arrival definition (first plasma
# visible at the domain inlet). Original in .runtime/baselines/20261021-fix/tests/.
func run() -> void:
	var app: Control=(load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	app.set_process(false)
	app.view.set_process(false)
	app.rate_input.value=123.5
	check(app.view.playback_rate==123.5,"Direct playback entry accepts an exact fractional multiplier")
	app.set_rate_unit("일/s")
	app.rate_input.value=7
	check(app.view.playback_rate==604800.0 and app.rate_input.max_value==7,"Direct days per second entry supports the full 7-day limit")
	app.pending.start_at_arrival=true
	app.sync_inputs()
	app.apply_settings()
	var inlet: float=app.sim.engine.fields.domain().xmin
	check(app.sim.engine.time_s==Solar.first_arrival(app.sim.config,inlet) and app.sim.engine.particles.is_empty(),"Arrival start skips only empty source transit without fabricating particles")
	check(app.view.display_time()==app.sim.engine.time_s and app.sim.engine.fields.wind(app.view.display_time(),inlet).present,"Arrival start opens when plasma is first present at the inlet")
	var legacy: Dictionary=Config.defaults()
	legacy.erase("start_at_arrival")
	check(not Config.migrate(legacy).start_at_arrival,"Older configurations retain their original start semantics")
	var numerical_time: float=app.sim.engine.time_s
	app.live_planet.button_pressed=false
	check(not app.sim.config.planet_field_enabled and app.sim.config.satellite_enabled,"Planet-off control leaves an independent satellite-only field")
	app.moment_slider.value=18
	check(is_equal_approx(app.sim.config.sat_moment_am2,1e18) and app.sim.engine.time_s==numerical_time,"Satellite moment change applies without advancing precise time")
	app.live_enabled.button_pressed=false
	check(not app.sim.config.satellite_enabled,"Satellite off removes its field source")
	app.toggle_popup(app.settings_window)
	check(app.settings_window.position.x>app.size.x*0.5 and app.settings_window.size.x<=500,"Settings popup docks compactly at the right")
	check(app.settings_window.transparent_bg and app.settings_window.theme.get_stylebox("panel","PanelContainer").bg_color.a<1.0,"Settings popup has a translucent native viewport and panel")
	app.view.reset_view()
	check(app.view.solar_radius()<=28 and app.view.screen(Vector2.ZERO).x>app.size.x*0.5,"Small Sun accompanies the main planetary observation area")
	app.queue_free()
	await process_frame
	IO.write_json("res://docs/validation/flow-detail-results.json",{"passed":checks.size()-failed,"failed":failed,"checks":checks,"scope":"2026-10-21 trimmed: rate entry, arrival start, satellite-only controls, popup docking and small Sun after GPU wind-line retirement"})
	print("VERIFICATION: %d passed, %d failed" % [checks.size()-failed,failed])
	quit(0 if failed==0 else 1)
