extends SceneTree
const Config = preload("res://scripts/model/config.gd")
const Sim = preload("res://scripts/controller/simulation.gd")
const Fields = preload("res://scripts/physics/fields.gd")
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

func near(a: float,b: float, tolerance: float=1e-10) -> bool:
	return absf(a-b)<=maxf(1e-20,absf(b)*tolerance)

func fixture() -> Dictionary:
	var c := Config.defaults()
	c.source_mode="Local boundary"
	c.radius_m=1000.0
	c.mass_kg=1e20
	c.sat_distance_m=5000.0
	c.sat_radius_m=100.0
	c.planet_b_t=0.0
	c.sat_moment_am2=0.0
	c.imf_1au_t=0.0
	c.speed_m_s=1000.0
	c.temperature_1au_k=1.0
	c.tracers=16
	c.dt_s=0.1
	return c

func independent_fields() -> void:
	var c := fixture()
	c.sat_moment_am2=1e7
	c.planet_b_t=3e-5
	c.planet_field_enabled=false
	var f := Fields.new(c)
	var p := EM.vec(-5000.0,1000.0)
	check(EM.length(f.planet_field(p))==0.0 and EM.length(f.satellite_field(p,0))>0.0,"Satellite-only condition removes planetary field but keeps independent source")
	check(f.magnetic(p,0,true)==f.satellite_field(p,0) and EM.length(f.magnetic(p,0,false))==0.0,"Satellite-only ON/OFF isolates the artificial field")
	c.satellite_enabled=false
	check(EM.length(f.magnetic(p,0,true))==0.0,"Physical satellite switch removes source rather than changing display branch")
	c.satellite_enabled=true
	c.planet_field_enabled=true
	check(EM.length(f.planet_field(p))>0.0,"Planet field can be restored independently")
	var old := c.duplicate(true)
	old.erase("planet_field_enabled")
	old.erase("satellite_enabled")
	check(Config.migrate(old).planet_field_enabled and Config.migrate(old).satellite_enabled,"Older saved configurations preserve both original field sources")
	c=Config.defaults()
	c.source_mode="Local boundary"
	f=Fields.new(c)
	var before: float=f.estimates(0).magnetopause_m
	c.density_1au_m3*=64.0
	check(near(f.estimates(0).magnetopause_m/before,0.5,0.002),"Pressure-balance guide visibly contracts with increased wind pressure")

func live_conditions() -> void:
	var sim := Sim.new(fixture())
	for i in range(8): sim.step()
	var particles: Array=sim.on.snapshot().particles
	var rng: String=sim.on.snapshot().rng_state
	var time: float=sim.on.time_s
	var steps: int=sim.step_index
	var domain: Dictionary=sim.on.fields.domain().duplicate()
	var error: String=sim.apply_live_satellite({"sat_moment_am2":1e6,"sat_distance_m":6000.0,"sat_angle_deg":40.0})
	check(error.is_empty() and sim.on.time_s==time and sim.step_index==steps,"Live satellite edit preserves current clock and integration step")
	check(sim.on.snapshot().particles==particles and sim.on.snapshot().rng_state==rng,"Live edit keeps existing particle positions, velocities, weights and RNG")
	check(sim.on.config.sat_moment_am2==1e6 and sim.off.config.sat_distance_m==6000.0 and sim.on.active_artificial_field,"Live field changes reach both engines before next integration")
	check(sim.on.fields.domain()==domain and sim.off.fields.domain()==domain,"Live satellite movement retains fixed injection and measurement domain")
	check(sim.on.measurement_epoch_s==time and sim.on.measured_number==0 and sim.live_events.size()==1,"Live conditions start an explicitly recorded new measurement window")
	var old: Dictionary=sim.snapshot()
	check(not sim.apply_live_satellite({"sat_distance_m":1e8}).is_empty() and sim.snapshot()==old,"Out-of-domain live movement is rejected atomically")
	check(not sim.apply_live_satellite({"speed_m_s":2000.0}).is_empty() and sim.snapshot()==old,"Live satellite interface cannot silently change solar wind")
	check(sim.step() and near(sim.on.telemetry().measurement_elapsed_s,0.1),"New measurement time excludes all previous satellite conditions")
	sim.start_recording()
	sim.apply_live_satellite({"satellite_enabled":false})
	check(sim.frames.back().state.config.satellite_enabled==false and sim.frames.back().state.step_index==sim.step_index,"Recording captures live change at its exact timestamp without fake physical step")
	sim.step()
	sim.recording=false
	var path := IO.directory().path_join("continuous-recording.json")
	var saved := IO.save_recording(path,sim)
	var data := IO.load_recording(path)
	check(saved.is_empty() and not data.has("error"),"Recording with evolving field configuration validates and loads")
	if not data.has("error"):
		var restored := Sim.new(data.config)
		restored.frames=data.frames
		restored.seek(restored.frames.size()-1)
		check(restored.snapshot()==sim.snapshot() and not restored.config.satellite_enabled,"Replay restores exact historical configuration, domain and measurement epoch")
		restored.resume_from_replay()
		sim.step()
		restored.step()
		check(restored.snapshot()==sim.snapshot(),"Numerical continuation after live-state replay stays deterministic")
	var exported := IO.export_run(sim,"continuous-test")
	if not exported.has("error"):
		var meta := IO.read_json(exported.json)
		check(meta.parameter_events.size()==2 and meta.initial_config.satellite_enabled and not meta.config.satellite_enabled and meta.measurement.window_start_s==sim.on.measurement_epoch_s,"Export preserves initial/final conditions and separate live-change events")
	else: check(false,"Export preserves initial/final conditions and separate live-change events")

func rollback_and_accuracy() -> void:
	var c := fixture()
	var sim := Sim.new(c)
	var before: Dictionary=sim.snapshot()
	var checkpoint: Dictionary=sim.off.checkpoint()
	sim.off.step()
	sim.off.restore_checkpoint(checkpoint)
	check(sim.snapshot()==before,"Optimized transaction checkpoint restores full state without Float64 serialization")
	sim.on.config.sat_moment_am2=1e25
	sim.on.configure_field()
	check(not sim.step() and sim.off.snapshot()==before.off and sim.on.snapshot()==before.on,"ON branch failure rolls back already completed OFF branch exactly")
	var engine := Sim.new(c)
	var particle := {"id":0,"p":[-4000.0,2000.0,0.0],"v":[1000.0,0.0,0.0],"initial_v":[1000.0,0.0,0.0],"mass":EM.MP,"charge":EM.QE,"weight":1.0,"kind":"Protons","measured":false}
	var state: Dictionary=engine.on.snapshot()
	state.particles=[particle]
	state.next_id=1
	engine.on.restore(state)
	check(engine.on.step() and near(engine.on.particles[0].p[0],-3900.0),"Render optimization leaves exact field-free SI displacement unchanged")

func ui() -> void:
	var app := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	# 2026-10-21: launch now opens at first inlet arrival with the automatic planet camera,
	# so the overview flag is no longer the launch state; the single canvas is.
	check(app.view.visible and app.solar_view==app.view,"Sun and local trajectories share one continuous canvas from launch")
	check(not app.settings_window.visible and not app.telemetry_window.visible and app.view.size.x>1400,"Closed popups free the full observation width")
	app.toggle_popup(app.settings_window)
	check(app.settings_window.visible,"Settings open as a separate closable popup")
	app.settings_window.hide()
	app.pressure_input.value=2.676195077904
	check(near(app.pending.density_1au_m3,1e7,1e-8) and near(app.pending.speed_m_s,400000.0),"nPa strength input produces independently known density while retaining km/s speed")
	app.pending=Config.defaults()
	app.sync_inputs()
	app.play()
	# 2026-10-21: superseded by settings-open playback (2026-10-17, popup_playback_tests):
	# popups stay open and the camera stays usable while staged buttons lock.
	check(app.locked_buttons.all(func(b):return b.disabled) and app.view.mouse_filter==Control.MOUSE_FILTER_STOP,"Playback locks staged buttons while keeping the observation camera usable")
	var zoom: float=app.view.zoom
	var playing_state: Dictionary=app.sim.snapshot()
	var event := InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_WHEEL_UP
	event.pressed=true
	app.view._gui_input(event)
	check(app.view.zoom>zoom and app.sim.snapshot()==playing_state,"Mouse wheel zooms the observation camera during playback without touching numerical state")
	var time: float=app.sim.on.time_s
	app.live_moment.value=2.0
	check(app.sim.config.sat_moment_am2==2e16 and app.sim.on.time_s==time and app.sim.running,"Bottom satellite control changes live field without pausing or resetting")
	app.sim.running=false
	app.sync_lock()
	check(app.locked_buttons.all(func(b):return not b.disabled) and app.view.mouse_filter==Control.MOUSE_FILTER_STOP,"Pause restores popup and camera controls")
	var low: float=app.view.field_min_t
	var high: float=app.view.field_max_t
	app.view.field_unit="µT"
	app.sync_scale()
	# 2026-10-21: map_low/map_high spinboxes retired; the range is edited in the unified palette.
	check(app.view.field_min_t==low and app.view.field_max_t==high,"Changing field units preserves actual Tesla limits")
	var a: Color=app.view.field_color(low)
	var b: Color=app.view.field_color(high)
	check(Vector3(a.r,a.g,a.b).distance_to(Vector3(b.r,b.g,b.b))>0.5,"Weak and strong magnetic fields have visibly separated fixed colors")
	app.pending.planet_field_enabled=false
	app.sync_inputs()
	app.apply_settings()
	check(not app.sim.config.planet_field_enabled and app.sim.config.satellite_enabled,"Native settings apply a physical satellite-only experiment")
	app.queue_free()
	await process_frame

func run() -> void:
	independent_fields()
	live_conditions()
	rollback_and_accuracy()
	await ui()
	IO.write_json("res://docs/validation/continuous-results.json",{"passed":passed,"failed":failed,"checks":cases,"scope":"new continuous view, live-field conditions, optimized transaction and unit controls; prior successful suites not repeated"})
	print("VERIFICATION: %d passed, %d failed" % [passed,failed])
	quit(0 if failed==0 else 1)
