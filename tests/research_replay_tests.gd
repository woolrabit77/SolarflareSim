extends SceneTree
const Dataset=preload("res://scripts/model/research_dataset.gd")
const Player=preload("res://scripts/controller/research_player.gd")
const IO=preload("res://scripts/controller/data_io.gd")
var cases: Array=[]
var failures: int=0

func _initialize() -> void:run.call_deferred()
func check(ok: bool,name: String) -> void:
	cases.append({"name":name,"passed":ok})
	if not ok:failures+=1;printerr("FAIL: "+name)

func fixture() -> Dictionary:
	var fields: Dictionary={}
	for key in Dataset.FIELDS:fields[key]=[]
	for z in [0.0,2.0]:
		for y in [0.0,2.0]:
			for x in [0.0,2.0]:
				for key in Dataset.FIELDS:fields[key].append(10.0+x+2.0*y+3.0*z if key=="n_m3" else (1.0 if key in ["ux","uy","uz"] else 0.1))
	return {"schema":"solar-wind-research/1","kind":"mhd","axes_m":[[0.0,2.0],[0.0,2.0],[0.0,2.0]],"frames":[{"time_s":0.0,"valid":[true,true,true,true,true,true,true,true],"fields":fields}],"metadata":{"title":"affine numerical fixture","source_url":"test fixture","source_sha256":"a".repeat(64),"source_revision":"1","coordinate":Dataset.COORDINATE,"units":"SI","time_basis":"steady_state","radius_m":1.0,"limitations":"numerical fixture, not observations"}}

func run() -> void:
	var d:=Dataset.new()
	var c: Dictionary=fixture()
	check(d.load_data(c).is_empty(),"3D SI data accepted")
	var s: Dictionary=d.sample(PackedFloat64Array([0.5,1.0,1.5]),0.0)
	check(absf(s.get("n_m3",0)-17.0)<1e-12,"Independent affine 3D trilinear golden value")
	check(d.sample(PackedFloat64Array([-0.1,1,1]),0).is_empty(),"Outside volume is missing, not extrapolated")
	check(d.sample(PackedFloat64Array([1,1,1]),1).is_empty(),"Outside physical time is missing")
	var trace: PackedVector3Array=d.streamline(Vector3(0.1,0.1,0.1),0,"u",0.1,4)
	check(trace.size()==4 and trace[-1].z>trace[0].z and absf(trace[-1].z-trace[-1].x)<1e-6,"Actual velocity trace advances in all three dimensions")
	c.frames[0].valid[0]=false
	d.load_data(c)
	check(d.sample(PackedFloat64Array([1,1,1]),0).is_empty(),"Masked interpolation corner invalidates result")
	c=fixture();c.metadata.units="nT"
	check(not d.load_data(c).is_empty(),"Unconverted units rejected")
	c=fixture();c.metadata.coordinate="GSM"
	check(not d.load_data(c).is_empty(),"Unconverted coordinates rejected")
	c=fixture();c.frames.append(c.frames[0].duplicate(true))
	check(not d.load_data(c).is_empty(),"Steady cases cannot masquerade as a time sequence")
	var real:=Dataset.new()
	check(real.load_path("res://assets/research/omni-event.json").is_empty(),"Real OMNI event opens offline")
	check(real.metadata.cadence_s==300 and real.metadata.extra_delay_s==0 and real.rows.size()>100,"Five-minute source and zero duplicate delay preserved")
	var obs: Dictionary=real.data.duplicate(true)
	obs.rows[0].valid=false
	real.load_data(obs)
	check(real.observation_at(real.times[0]).is_empty(),"Invalid observation stays missing")
	obs.metadata.extra_delay_s=100.0
	check(not real.load_data(obs).is_empty(),"Duplicate OMNI propagation delay rejected")
	obs=real.data.duplicate(true)
	obs.rows[1].utc_s=obs.rows[0].utc_s
	check(not real.load_data(obs).is_empty(),"Duplicate observation epochs rejected")
	var player:=Player.new()
	check(player.open("res://assets/research/mhd-case.json").is_empty(),"Actual author-deposited global 3D MHD case opens")
	check(player.dataset.shape==Vector3i(65,41,21) and player.dataset.metadata.source_cells==1939456 and player.dataset.metadata.time_basis=="steady_state","Source cells, 3D grid and steady-state provenance kept")
	player.play()
	check(not player.running and player.time==0,"Single steady case cannot invent field evolution")
	player.probe=PackedFloat64Array([-12.0*6.371e6,0,0])
	check(not player.probe_rows()[0].fields.is_empty(),"3D virtual observer samples real MHD fields")
	var track: Dictionary={"coordinate":Dataset.COORDINATE,"units":"SI","time_basis":"steady_state","rows":[{"time_s":0.0,"position_m":[-14.0*6.371e6,0,0]},{"time_s":100.0,"position_m":[-5.0*6.371e6,0,0]}]}
	IO.write_json("user://research-track-test.json",track)
	check(player.load_track("user://research-track-test.json").is_empty(),"3D observer trajectory loads with explicit time basis")
	player.play();player.tick(0.2)
	check(player.running and player.time>0 and player.field_time(player.time)==0,"Observer clock moves through a fixed steady field")
	var rows: Array=player.probe_rows()
	check(rows.size()==257 and rows[-1].observer_time_s==100 and rows[-1].field_time_s==0,"Observer profile has distinct observer and physical field times")
	check(player.export_probe("user://research-observer-test").is_empty() and FileAccess.get_file_as_string("user://research-observer-test.csv").contains("physical_field_time_s"),"Virtual observer CSV and metadata preserve definitions")
	var ui: Control=load("res://scenes/main.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	await process_frame
	var before: Dictionary=ui.sim.snapshot()
	ui.research_panel.open_data("res://assets/research/omni-event.json")
	ui.play()
	await process_frame
	ui.show_overview()
	ui.show_local_view(true)
	check(ui.research_active and not ui.view.visible and ui.research_view.visible and ui.sim.snapshot()==before,"Research playback and camera selection preserve hidden physics state")
	ui.live_change({"sat_moment_am2":1e18})
	check(ui.sim.snapshot()==before and ui.live_enabled.disabled,"Precomputed results reject artificial-field edits")
	var wheel:=InputEventMouseButton.new()
	wheel.pressed=true;wheel.button_index=MOUSE_BUTTON_WHEEL_UP;wheel.position=Vector2(200,200)
	var zoom: float=ui.research_view.zoom
	ui.research_view._gui_input(wheel)
	check(ui.research_view.zoom>zoom,"Research camera zoom remains usable during playback")
	ui.set_research_active(false)
	check(ui.sim.snapshot()==before and ui.view.visible and not ui.research_view.visible,"Returning restores precise view without resetting state")
	ui.queue_free()
	await process_frame
	IO.write_json("res://docs/validation/research-replay-results.json",{"passed":cases.size()-failures,"failed":failures,"checks":cases,"scope":"new data/replay/observer/UI scope only; no MHD solver, observational fidelity or convergence claim"})
	print("VERIFICATION: %d passed, %d failed" % [cases.size()-failures,failures])
	quit(0 if failures==0 else 1)
