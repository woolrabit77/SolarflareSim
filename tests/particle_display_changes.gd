extends SceneTree
## New display-coupling/expired-history checks only, not the old physics suite.
const Config=preload("res://scripts/model/config.gd")
const Simulation=preload("res://scripts/controller/simulation.gd")
const Job=preload("res://scripts/controller/physics_job.gd")
const Geometry=preload("res://scripts/view/field_geometry.gd")
const IO=preload("res://scripts/controller/data_io.gd")
var checks: Array=[]
var failures: int=0
func _initialize() -> void:run.call_deferred()
func check(ok: bool,name: String) -> void:
	checks.append({"name":name,"passed":ok})
	if not ok:failures+=1;printerr("FAIL: "+name)
func run() -> void:
	var c: Dictionary=Config.defaults();c.tracers=16;c.source_mode="Local boundary";c.start_at_arrival=false;c.compute_backend="Native CPU"
	var sim:=Simulation.new(c)
	# Exactly one integration step, independent of the worker's wall-work cap.
	var controls: Dictionary={"last_history_time":sim.last_history_time,"speed":1.0,"accumulator":0.0,"recording":false,"record_phase":sim.record_phase,"recording_bytes":0,"frame_count":0}
	var without:=Job.new();without.advance(c,sim.snapshot(),controls,c.dt_s)
	var with_lines:=Job.new();controls.magnetic_geometry={"enabled":true,"layer":"Combined","count":8,"revision":sim.field_revision,"cached_key":""}
	with_lines.advance(c,sim.snapshot(),controls,c.dt_s)
	check(var_to_bytes(without.result.state)==var_to_bytes(with_lines.result.state) and var_to_bytes(without.result.history)==var_to_bytes(with_lines.result.history),"Enabling coupled B geometry leaves exact numerical state, RNG and measurements unchanged")
	check(not without.result.has("magnetic_geometry") and with_lines.result.has("magnetic_geometry"),"Hidden B lines request no extra geometry work")
	controls.magnetic_geometry.cached_key=with_lines.result.magnetic_geometry.key
	var cached:=Job.new();cached.advance(c,sim.snapshot(),controls,c.dt_s)
	check(not cached.result.has("magnetic_geometry"),"An unchanged static B shape is reused without retracing")
	c.storm_enabled=true
	var domain: Dictionary=Config.domain(c)
	var tail: float=c.storm_start_s+c.storm_duration_s+1.0
	check(Geometry.state_key(c,tail,"Combined",domain,1)!=Geometry.state_key(c,tail+1.0,"Combined",domain,1),"Local storm trailing edge remains dynamic while crossing the domain")
	var beyond_box: float=c.storm_start_s+c.storm_duration_s+(domain.xmax-domain.xmin)/c.storm_speed_m_s+2.0
	check(Geometry.state_key(c,beyond_box,"Combined",domain,1)!=Geometry.state_key(c,beyond_box+1.0,"Combined",domain,1),"A front beyond the particle box still updates B lines within their extended trace range")
	var main: Control=load("res://scenes/main.tscn").instantiate();root.add_child(main);await process_frame
	main.set_process(false);main.view.set_process(false);main.workspace.set_process(false)
	main.view.trails.clear();main.view.trail_time=-1;main.sim.engine.particles=[{"id":17,"kind":"Protons","p":PackedFloat64Array([0.0,0.0,0.0])}]
	var radius: float=main.sim.config.radius_m
	for i in range(250):
		main.sim.engine.time_s=i*0.1;main.sim.engine.particles[0].p=PackedFloat64Array([i*radius*0.01,sin(i*0.1)*radius,0.0]);main.view.update_trails()
	var track: Dictionary=main.view.trails[17]
	var consecutive: bool=track.points.size()==192
	for i in range(1,track.points.size()):consecutive=consecutive and is_equal_approx(track.points[i].x-track.points[i-1].x,0.01)
	check(consecutive and is_equal_approx(track.points[0].x,0.58),"Old samples are dropped; all retained recent points stay consecutive without decimation chords")
	main.view.overview=true;main.view.wind_paths.base_count=128
	main.view.draw_trajectories(main.sim.engine)
	check(main.view.trajectory_overlay.segments.size()==2*(track.points.size()-1) and main.view.trajectory_overlay.segments[0]==main.view.screen(track.points[0]),"Only recorded local path segments are drawn, with no synthetic Sun-to-inlet connector")
	main.sim.engine.time_s+=71.0;main.view.update_trails();main.view.draw_trajectories(main.sim.engine)
	check(main.view.trails[17].points.size()==1 and main.view.trajectory_overlay.segments.is_empty(),"An expired history disappears instead of bridging the time gap with a line")
	main.queue_free();await process_frame
	IO.write_json("res://docs/validation/particle-display-changes.json",{"passed":checks.size()-failures,"failed":failures,"checks":checks,"scope":"New coupled field geometry state independence/cache/gating and requested old path removal only; previous successful playback/physics/CUDA/MHD suites not repeated"})
	print("PARTICLE DISPLAY CHANGES: %d passed, %d failed" % [checks.size()-failures,failures]);quit(0 if failures==0 else 1)
