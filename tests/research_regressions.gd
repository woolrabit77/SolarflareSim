extends SceneTree
const Dataset=preload("res://scripts/model/research_dataset.gd")
const Player=preload("res://scripts/controller/research_player.gd")
const Geometry=preload("res://scripts/view/research_geometry_job.gd")
const IO=preload("res://scripts/controller/data_io.gd")
var checks: Array=[]
var failed: int=0
func _initialize() -> void:run.call_deferred()
func check(ok: bool,name: String) -> void:
	checks.append({"name":name,"passed":ok})
	if not ok:failed+=1;printerr("FAIL: "+name)
func tiny() -> Dictionary:
	var fields: Dictionary={}
	for key in Dataset.FIELDS:fields[key]=[1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0]
	return {"schema":"solar-wind-research/1","kind":"mhd","axes_m":[[-5.0,5.0],[-5.0,5.0],[-5.0,5.0]],"frames":[{"time_s":0.0,"valid":[true,true,true,true,true,true,true,true],"fields":fields}],"metadata":{"title":"numerical fixture","source_url":"test fixture","source_sha256":"b".repeat(64),"source_revision":"1","coordinate":Dataset.COORDINATE,"units":"SI","time_basis":"steady_state","radius_m":1.0,"inner_boundary_rp":2.0,"limitations":"numerical fixture"}}
func run() -> void:
	var c: Dictionary=tiny()
	c.metadata.inner_boundary_rp="2"
	check(not Dataset.validate(c).is_empty(),"Malformed internal radius rejected before render")
	c=tiny();c.metadata.time_basis="simulation_seconds"
	for time in [1.0,2.0]:
		var f: Dictionary=c.frames[0].duplicate(true);f.time_s=time;c.frames.append(f)
	var d:=Dataset.new();d.load_data(c)
	var player:=Player.new();player.dataset=d
	check(player.field_time(0.5)==0.0 and player.field_time(1.5)==1.0,"Held MHD snapshot reports its actual saved field time")
	var geometry:=Geometry.new()
	geometry.run(d,0.0,{"plane":2,"offset_r":100.0})
	check(geometry.result.velocity.is_empty() and not geometry.result.message.is_empty() and geometry.result.bounds.size==Vector2.ZERO,"Outside slice is missing instead of clamped")
	var viewer: Control=preload("res://scripts/view/research_view.gd").new()
	viewer.player=player;viewer.size=Vector2(1000,700)
	root.add_child(viewer)
	viewer.set_process(false)
	viewer._process(0)
	player.time=2.0
	for i in range(300):
		if WorkerThreadPool.is_task_completed(viewer.geometry_task):break
		await process_frame
	viewer._process(0)
	check(viewer.texture!=null and viewer.geometry_field_time==0.0,"Completed geometry publishes with its own time during faster playback")
	viewer.queue_free();await process_frame
	var ui: Control=load("res://scenes/main.tscn").instantiate()
	root.add_child(ui);await process_frame;await process_frame
	var steady:=Dataset.new();steady.load_data(tiny())
	ui.research_player.dataset=steady;ui.research_player.time=0.0
	ui.research_panel.show_current_data()
	await process_frame
	var plus: Button
	for control in ui.observation_tab.find_children("*","Button",true,false):
		if control.text=="+":plus=control;break
	ui.research_view.zoom=1.0
	var before: float=ui.active_zoom()
	plus.pressed.emit();plus.pressed.emit()
	check(is_equal_approx(ui.active_zoom(),before*1.5625),"Repeated real plus-button signals use active research camera")
	var track: Dictionary={"coordinate":Dataset.COORDINATE,"units":"SI","time_basis":"steady_state","rows":[{"time_s":0,"position_m":[-12e6,0,0]},{"time_s":100,"position_m":[-20e6,0,0]}]}
	IO.write_json("user://research-regression-track.json",track)
	ui.research_player.load_track("user://research-regression-track.json")
	ui.single_step()
	check(ui.research_player.time==100 and ui.research_player.field_time(100)==0,"One step moves observer to next track point without advancing steady field")
	ui.research_panel.probe_plot.refresh()
	ui.research_panel.open_data("res://assets/research/omni-event.json")
	ui.research_panel.probe_plot.refresh()
	check(ui.research_panel.probe_plot.samples.is_empty(),"Switch to observations clears previous MHD observer curve")
	ui.queue_free();await process_frame
	IO.write_json("res://docs/validation/research-regression-results.json",{"passed":checks.size()-failed,"failed":failed,"checks":checks,"scope":"review-discovered scientific display and metadata regressions only; previous successful suites not rerun"})
	print("VERIFICATION: %d passed, %d failed" % [checks.size()-failed,failed]);quit(0 if failed==0 else 1)
