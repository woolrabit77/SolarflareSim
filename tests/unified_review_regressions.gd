extends SceneTree
## New review findings only; previously passing suites are deliberately not rerun.
const Dataset=preload("res://scripts/model/research_dataset.gd")
const Palette=preload("res://scripts/model/result_palette.gd")
const Job=preload("res://scripts/view/research_geometry_job.gd")
const Config=preload("res://scripts/model/config.gd")
const IO=preload("res://scripts/controller/data_io.gd")
var checks: Array=[]
var failures: int=0

class CountingResult extends RefCounted:
	var metadata: Dictionary={"radius_m":1000.0,"time_basis":"simulation_seconds"}
	var axes: Array=[PackedFloat64Array([0,10000]),PackedFloat64Array([0,10000]),PackedFloat64Array([0,10000])]
	var times:=PackedFloat64Array([0,10])
	var sample_calls: int=0
	func sample_fields(_p: PackedFloat64Array,_t: float,_keys: Array) -> Dictionary:
		sample_calls+=1;return {}

func _initialize() -> void:run.call_deferred()
func check(ok: bool,name: String) -> void:
	checks.append({"name":name,"passed":ok})
	if not ok:failures+=1;printerr("FAIL: "+name)

func fixture() -> Dictionary:
	var fields: Dictionary={}
	for key in Dataset.FIELDS:fields[key]=[2e-8 if key=="by" else (100.0 if key=="ux" else 1.0 if key=="n_m3" else 0.0)]
	for key in fields:
		for i in range(7):fields[key].append(fields[key][0])
	return {"schema":"solar-wind-research/1","kind":"mhd","axes_m":[[0,10000],[0,10000],[0,10000]],"frames":[{"time_s":0.0,"valid":[true,true,true,true,true,true,true,true],"fields":fields}],"metadata":{"title":"review-only uniform B fixture","body_name":"Earth","source_url":"independent numerical fixture","source_sha256":"b".repeat(64),"source_revision":"1","coordinate":Dataset.COORDINATE,"units":"SI","time_basis":"steady_state","radius_m":1000.0,"inner_boundary_rp":0.0,"limitations":"not observational evidence"}}

func wait_for_worker(view: Control) -> void:
	while view.overlay.task>=0 and not WorkerThreadPool.is_task_completed(view.overlay.task):await process_frame

func run() -> void:
	var main: Control=load("res://scenes/main.tscn").instantiate();root.add_child(main);await process_frame
	main.set_process(false);main.view.set_process(false);main.workspace.set_process(false);main.research_view.set_process(false)
	var d:=Dataset.new();var candidate: Dictionary=fixture();d.load_data(candidate)
	main.coupled_panel.publish_dataset(d);main.workspace._process(0)
	main.result_context.palette.set_range("b",0,5e-8,false);main.workspace.last_style="";main.workspace._process(0)
	var nT_bounds:=Vector2(main.research_view.low,main.research_view.high)
	main.result_context.palette.magnetic_unit="µT";main.workspace._process(0)
	check(Vector2(main.research_view.low,main.research_view.high)==nT_bounds and is_equal_approx(main.research_view.high,5e-8),"MHD worker receives invariant SI bounds when nT changes to microtesla")
	var job:=Job.new();job.run(d,0,{"field":"b","plane":2,"density":1,"show_magnetic":false,"show_velocity":true,"show_paths":false,"show_map":true,"automatic_range":false,"low":main.research_view.low,"high":main.research_view.high})
	var expected: Color=Palette.color(2e-8,0,5e-8,false)
	var actual: Color=job.result.image.get_pixel(0,0)
	check(absf(actual.r-expected.r)<0.005 and absf(actual.g-expected.g)<0.005 and absf(actual.b-expected.b)<0.005,"MHD map color uses SI values with the common palette after a unit switch")
	check(not job.result.line_values.velocity.is_empty() and is_equal_approx(job.result.line_values.velocity[0][0],2e-8),"MHD streamline colors carry the same SI magnetic magnitude as the map")
	main.view.planet_renderer.set_planet("Mars");main.workspace._process(0)
	check(main.workspace.body_renderer.planet_name=="Earth" and main.research_view.planet_texture==main.workspace.body_renderer.texture and main.view.planet_renderer.planet_name=="Mars","Earth MHD owns its body renderer independently of an inactive Mars experiment")
	d.metadata.erase("body_name");main.workspace._process(0)
	check(main.research_view.planet_texture==null,"Unknown imported body is rendered neutrally instead of borrowing another model's planet")
	main.workspace.plot.rows=[{"time_s":0.0,"value_si":1e-8},{"time_s":1.0,"value_si":2e-7},{"time_s":2.0,"value_si":4e-7}];main.workspace.plot.update_y_range()
	check(main.workspace.plot.y_low<1e-8 and main.workspace.plot.y_high>4e-7,"Plot preserves values beyond the map color range rather than flattening them at its ceiling")
	var counter:=CountingResult.new();var empty_job:=Job.new();empty_job.run(counter,0,{"field":"b","show_map":false,"show_magnetic":false,"show_velocity":false,"show_paths":false,"automatic_range":false,"density":8,"low":0,"high":5e-8})
	check(counter.sample_calls==0,"All hidden spatial layers request zero field samples")
	main.set_research_active(false)
	main.view.set_process(false)
	var c: Dictionary=Config.defaults();c.tracers=16;c.source_mode="Local boundary";c.placement="GEO orbit";c.compute_backend="GDScript"
	main.sim.reset(c);main.view.overlay.clear();main.view.field_layer="Combined";main.view.line_density=8;main.view.layers["Field lines"]=true
	await wait_for_worker(main.view)
	main.view.overlay.update(main.view);await wait_for_worker(main.view)
	main.sim.engine.time_s+=10.0
	main.view.overlay.update(main.view)
	check(not main.view.overlay.lines.visible and main.view.overlay.pending,"Late GEO field-line geometry is hidden instead of being relabeled with the current time")
	await wait_for_worker(main.view);main.view.overlay.update(main.view)
	check(main.view.overlay.lines.visible and main.view.overlay.generation_time==main.sim.engine.time_s,"Paused dynamic field lines publish at the exact same epoch as the map and probe")
	main.view.layers["Field lines"]=false;main.view.show_trajectories=false
	main.view.trails.clear();main.view.trail_time=-1
	main.sim.engine.particles=[{"id":17,"kind":"proton","p":PackedFloat64Array([1e7,0,0])}]
	for i in range(3):
		main.sim.engine.time_s=20.0+i;main.sim.engine.particles[0].p[1]=float(i*i)*1e6;main.view.invalidate();main.view._process(0)
	check(main.view.trails.has(17) and main.view.trails[17].points.size()==3 and main.view.trails[17].points[1].y>0,"Hidden particle trajectories still record each published position without inventing a reappearance chord")
	main.queue_free();await process_frame
	IO.write_json("res://docs/validation/unified-review-regressions.json",{"passed":checks.size()-failures,"failed":failures,"checks":checks,"scope":"Only newly discovered SI-unit, hidden-history, stale-epoch, body-source, graph-clipping and hidden-work regressions; no previous successful suite or physical solver rerun"})
	print("UNIFIED REVIEW: %d passed, %d failed" % [checks.size()-failures,failures]);quit(0 if failures==0 else 1)
