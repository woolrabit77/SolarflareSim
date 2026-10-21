extends SceneTree
const Dataset=preload("res://scripts/model/research_dataset.gd")
const Palette=preload("res://scripts/model/result_palette.gd")
const Job=preload("res://scripts/view/research_geometry_job.gd")
const Runner=preload("res://scripts/controller/physics_runner.gd")
const Simulation=preload("res://scripts/controller/simulation.gd")
const Config=preload("res://scripts/model/config.gd")
const IO=preload("res://scripts/controller/data_io.gd")
var checks: Array=[]
var failures: int=0
func _initialize() -> void:run.call_deferred()
func check(ok: bool, name: String) -> void:
	checks.append({"name":name,"passed":ok})
	if not ok:failures+=1;printerr("FAIL: "+name)

func fixture() -> Dictionary:
	var frames: Array=[]
	for t in [0.0,10.0,20.0]:
		var fields: Dictionary={}
		for key in Dataset.FIELDS:fields[key]=[]
		for i in range(8):
			for key in Dataset.FIELDS:fields[key].append(100.0 if key=="ux" and t==0 else (200.0 if key=="ux" else ((t+10.0)*1e-9 if key=="by" else (1.0 if key=="n_m3" else 0.0))))
		frames.append({"time_s":t,"valid":[true,true,true,true,true,true,true,true],"fields":fields})
	return {"schema":"solar-wind-research/1","kind":"mhd","axes_m":[[0.0,10000.0],[0.0,10000.0],[0.0,10000.0]],"frames":frames,"metadata":{"title":"independent uniform transient fixture","source_url":"test fixture","source_sha256":"b".repeat(64),"source_revision":"1","coordinate":Dataset.COORDINATE,"units":"SI","time_basis":"simulation_seconds","radius_m":1000.0,"inner_boundary_rp":0.0,"limitations":"numerical fixture, not observations"}}

func run() -> void:
	var main: Control=load("res://scenes/main.tscn").instantiate();root.add_child(main);await process_frame
	check(Engine.max_fps==15,"Presentation cap is 15 fps, not a changed integration step")
	var context: RefCounted=main.result_context
	var state: Dictionary=main.sim.snapshot()
	main.workspace.checks.trajectories.button_pressed=false;main.workspace._process(0)
	check(not main.view.show_trajectories and main.view.layers["Particles"] and main.sim.snapshot()==state,"Hiding paths preserves the calculator and the exact numerical state")
	check(main.workspace.checks.streamlines.disabled and not main.workspace.checks.streamlines.tooltip_text.is_empty(),"Prescribed-field particles cannot claim an unsupported plasma velocity field")
	check(main.view.get_parent()==main.workspace.canvas and main.research_view.get_parent()==main.workspace.canvas,"Both display adapters occupy one shared result canvas")
	context.palette.set_range("b",1e-9,1e-7,true);context.palette.magnetic_unit="µT";main.workspace.sync_palette()
	check(is_equal_approx(main.workspace.low.value,0.001) and is_equal_approx(main.workspace.high.value,0.1) and context.palette.ranges.b.high==1e-7,"Changing units preserves the physical color range")
	var dataset:=Dataset.new();var candidate: Dictionary=fixture()
	check(dataset.load_data(candidate).is_empty(),"Transient source fixture accepted for new common result contract")
	var p:=PackedFloat64Array([150,500,500])
	var full: Dictionary=dataset.sample(p,10)
	var partial: Dictionary=dataset.sample_fields(p,10,["ux","by"])
	check(partial.size()==2 and partial.ux==full.ux and partial.by==full.by,"Vector-only lookup preserves original interpolation while skipping unused quantities")
	var path: PackedVector3Array=dataset.pathline(Vector3(100,500,500),0,20,200.0)
	check(path.size()>2 and absf(path[-1].x-3100.0)<0.01 and path[-1].y==500.0,"MHD material path follows actual time-varying U and saved-time transitions")
	candidate.frames=candidate.frames.slice(0,1);candidate.metadata.time_basis="steady_state"
	var steady:=Dataset.new();steady.load_data(candidate)
	check(steady.pathline(Vector3(100,500,500),0,20,200).is_empty(),"A steady snapshot never invents a material trajectory")
	context.palette.set_range("b",0.0,5e-8,false);context.palette.magnetic_unit="nT"
	main.coupled_panel.publish_dataset(dataset)
	main.research_player.probe=p
	main.research_player.seek(20)
	main.research_view.texture=ImageTexture.create_from_image(Image.create(1,1,false,Image.FORMAT_RGBA8))
	main.research_view.geometry_field_time=10
	main.workspace._process(0)
	var shown: Dictionary=context.sample_display()
	check(shown.time_s==10 and absf(shown.value_si-2e-8)<1e-18,"Readout uses the published field time when playback requests a later frame")
	var rows: Array=context.graph_rows()
	check(rows.size()==3 and rows[1].value_si==shown.value_si and rows[1].time_s==shown.time_s,"Graph and on-canvas probe use the same point, time and sampling method")
	check(main.view.field_max_t==5e-8 and is_equal_approx(main.research_view.high,5e-8) and not main.research_view.automatic_range,"Both display adapters receive one SI-backed color range")
	var geometry:=Job.new();geometry.run(dataset,10,{"field":"b","plane":2,"offset_r":0.0,"density":8,"show_magnetic":false,"show_velocity":false,"show_paths":false,"automatic_range":false,"low":0.0,"high":5e-8,"logarithmic":false})
	var expected: Color=Palette.color(2e-8,0,5e-8,false)
	var actual: Color=geometry.result.image.get_pixel(0,0)
	check(absf(actual.r-expected.r)<0.005 and absf(actual.g-expected.g)<0.005 and absf(actual.b-expected.b)<0.005,"MHD map and shared physical palette use the same color transform")
	main.workspace.checks.map.button_pressed=false;main.workspace.checks.magnetic.button_pressed=false;main.workspace.checks.streamlines.button_pressed=false;main.workspace.checks.graph.button_pressed=false;main.workspace._process(0)
	check(not main.research_view.show_map and not main.research_view.show_magnetic and not main.research_view.show_velocity and not main.workspace.plot.visible,"Common checkboxes independently control map, field lines, velocity lines and graph")
	main.workspace.select_probe(PackedFloat64Array([700,800,0]))
	check(main.research_player.probe==context.probe_m and main.research_player.track.is_empty(),"A canvas-selected physical point is shared with observer tools")
	main.research_panel.open_data("res://assets/research/omni-event.json");main.workspace._process(0)
	check(context.is_observation() and main.workspace.checks.map.disabled and main.workspace.checks.trajectories.disabled and not main.workspace.checks.graph.disabled,"Observation input keeps source identity and disables unsupported spatial layers")
	main.set_research_active(false);main.workspace._process(0)
	check(not context.is_research() and context.palette.ranges.b.high==5e-8 and main.sim.snapshot()==state,"Returning to particles preserves its numerical result and the shared color criterion")
	var c: Dictionary=Config.defaults();c.source_mode="Local boundary";c.tracers=16;c.dt_s=0.01;c.compute_backend="GDScript"
	var sim:=Simulation.new(c);sim.running=true;sim.speed=1
	var runner:=Runner.new();root.add_child(runner)
	for i in range(1000):
		runner.tick(sim,0.001,true)
		if runner.task>=0:
			while not WorkerThreadPool.is_task_completed(runner.task):OS.delay_usec(100)
	check(runner.launched_batches>=10 and runner.launched_batches<=15,"Calculator dispatch is limited to 15 batches per second even with 1000 caller ticks")
	var launches: int=runner.launched_batches
	for i in range(100):runner.tick(sim,0.01,false)
	check(runner.launched_batches==launches,"Disabled calculation dispatches no new work")
	runner.queue_free();main.queue_free();await process_frame
	IO.write_json("res://docs/validation/unified-visualization-results.json",{"passed":checks.size()-failures,"failed":failures,"checks":checks,"dispatches_per_simulated_wall_second":launches,"scope":"New unified result/UI/palette/published-clock/material-path contract and 15 Hz dispatch cap; prior successful suites and production MHD solver not rerun"})
	print("UNIFIED: %d passed, %d failed" % [checks.size()-failures,failures]);quit(0 if failures==0 else 1)
