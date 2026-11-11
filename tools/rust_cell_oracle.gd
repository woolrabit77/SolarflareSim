extends SceneTree
const C=preload("res://scripts/model/config.gd")
const Job=preload("res://scripts/shield/cell_job.gd")
const Shadow=preload("res://scripts/shield/shadow_pressure.gd")
const Trapped=preload("res://scripts/shield/trapped_validation.gd")
const Sim=preload("res://scripts/controller/simulation.gd")
const W=preload("res://tools/rust_oracle.gd")
const EM=preload("res://scripts/physics/em.gd")
var failed:=false
func check(ok:bool,msg:String)->void:
	if not ok:failed=true;printerr(msg)
func clean(value:Variant)->Variant:
	if value is Dictionary:
		var result:={}
		for key in value:
			if key not in ["wall_s","profile_kernel_s"]:result[key]=clean(value[key])
		return result
	if value is Array:
		var result:=[]
		for v in value:result.append(clean(v))
		return result
	return value
func base()->Dictionary:
	var c:=C.defaults()
	c.compute_backend="GDScript";c.source_mode="Local boundary";c.tracers=16;c.dt_s=0.5
	c.domain_upstream_r=3.0;c.domain_downstream_r=2.0;c.domain_halfheight_r=3.0;c.sat_distance_m=2*c.radius_m
	c.planet_field_enabled=false;c.satellite_enabled=false;c.imf_1au_t=0.0;c.experiment_mode=true;c.substep_overflow="retire"
	return c
func _initialize()->void:
	var assessments:=[]
	for a in [[0,0,0],[99,99,0],[100,100,0],[100,100,1],[100,100,2],[100,99,0],[100,100,101],[100,101,0]]:
		assessments.append({"total":a[0],"completed":a[1],"reached":a[2],"output":Trapped.assess(a[0],a[1],a[2])})
	var cells:=[];var c:=base()
	for entry in [["zero_window",0.0,0.0],["zero_samples",0.0,0.1],["local_gate",10.25,80.25]]:
		var window:={"warm_s":entry[1],"measure_s":entry[2]}
		var row:=Job.run_reliable(c,window,null)
		cells.append({"name":entry[0],"config":c.duplicate(true),"timing":window,"output":clean(row)})
	var template:Dictionary=cells[2].output.duplicate(true)
	for metric in ["planet_disk","planet_exposure"]:
		var settings:=c.duplicate(true);settings.measurement_kind=metric
		if metric=="planet_exposure":
			settings.planet_field_enabled=true;settings.field_model="confined";settings.domain_upstream_r=18.0;settings.domain_halfheight_r=12.0
		var window:={"warm_s":0.0,"measure_s":4.25}
		cells.append({"name":metric,"config":settings.duplicate(true),"timing":window,"output":clean(Job.run_reliable(settings,window,null))})
	var both:=c.duplicate(true);both.species="Both"
	cells.append({"name":"both","config":both.duplicate(true),"timing":{"warm_s":1.0,"measure_s":2.0},"output":clean(Job.run_reliable(both,{"warm_s":1.0,"measure_s":2.0},null))})
	var solar:=c.duplicate(true);solar.source_mode="Solar launch";solar.start_at_arrival=false
	cells.append({"name":"solar_empty_window","config":solar.duplicate(true),"timing":{"warm_s":0.0,"measure_s":10.0},"output":clean(Job.run_reliable(solar,{"warm_s":0.0,"measure_s":10.0},null))})
	solar.start_at_arrival=true
	cells.append({"name":"solar_arrival","config":solar.duplicate(true),"timing":{"warm_s":0.25,"measure_s":2.25},"output":clean(Job.run_reliable(solar,{"warm_s":0.25,"measure_s":2.25},null))})
	var hard:=c.duplicate(true);hard.satellite_enabled=true;hard.sat_moment_am2=1e21;hard.max_substeps=8
	cells.append({"name":"actual_retirement_retry","config":hard.duplicate(true),"timing":{"warm_s":0.0,"measure_s":1.0},"output":clean(Job.run_reliable(hard,{"warm_s":0.0,"measure_s":1.0},null))})
	hard.substep_overflow="error"
	cells.append({"name":"actual_particle_error","config":hard.duplicate(true),"timing":{"warm_s":0.0,"measure_s":1.0},"output":clean(Job.run_reliable(hard,{"warm_s":0.0,"measure_s":1.0},null))})
	var retries:=[]
	for scenario in [["four_percent",100,4],["five_percent",100,5],["above_five_percent",100,6],["no_crossings_no_retired",0,0],["no_crossings_retired",0,1],["two_retries",100,10],["failed_second",100,10]]:
		var inputs:=[]
		for i in range(3):
			var row:=template.duplicate(true)
			row.off_crossings=scenario[1];row.on_crossings=0;row.overflow_retired=scenario[2];row.overflow_retired_raw=scenario[2]
			row.particle_steps=10+i
			if scenario[0]=="two_retries" and i==2:row.overflow_retired=4;row.overflow_retired_raw=4
			if scenario[0]=="failed_second" and i==1:row={"error":"controlled attempt failure"}
			inputs.append(row)
		var cursor:=[0];var seen:=[]
		var attempt:=func(settings,_w,_f):
			seen.append(settings.dt_s);var row:Dictionary=inputs[cursor[0]].duplicate(true);cursor[0]+=1;return row
		var result:=Job.run_reliable(c,{"warm_s":0.0,"measure_s":1.0},null,attempt)
		retries.append({"name":scenario[0],"config":c.duplicate(true),"inputs":inputs,"seen_dt":seen,"output":clean(result)})
	var feedback:=c.duplicate(true);feedback.planet_field_enabled=true;feedback.field_model="confined";feedback.measurement_kind="planet_exposure";feedback.shadow_pressure_enabled=true
	feedback.sat_distance_m=30*feedback.radius_m;feedback.domain_upstream_r=40.0;feedback.domain_halfheight_r=30.0;feedback.satellite_enabled=true;feedback.sat_moment_am2=0.0
	var shadows:=[]
	for name in ["converged","oscillating","unreliable_iteration","pressure_error","attempt_error","overlap"]:
		var settings:=feedback.duplicate(true)
		if name=="overlap":settings.sat_distance_m=2*settings.radius_m
		var seen:=[];var inputs:=[]
		var attempt:=func(cfg,_w,_f):
			var i:=seen.size();seen.append(cfg.duplicate(true))
			var row:=template.duplicate(true)
			var ratio:float=0.5 if name=="oscillating" and i%2==0 else 1.0
			var pressure:float=cfg.get("planet_effective_pressure_pa",preload("res://scripts/shield/scaling.gd").upstream(cfg).total_pressure_pa)
			row.off_probe_momentum_flux_pa=2.0;row.on_probe_momentum_flux_pa=2.0*ratio;row.off_probe_number_flux_m2_s=4.0;row.on_probe_number_flux_m2_s=4.0*ratio
			row.on_standoff_m=Shadow.standoff(cfg,pressure);row.numerically_reliable=not(name=="unreliable_iteration" and i==0)
			row.off_entry.exposure_weight=100.0;row.off_entry.shell_weight=10.0;row.on_entry.exposure_weight=50.0;row.on_entry.shell_weight=8.0
			if name=="pressure_error":row.off_probe_momentum_flux_pa=0.0
			if name=="attempt_error":row={"error":"controlled shadow failure"}
			inputs.append(row.duplicate(true));return row
		var row:=Shadow.run(settings,{"warm_s":0.0,"measure_s":1.0},null,attempt)
		shadows.append({"name":name,"config":settings.duplicate(true),"inputs":inputs,"seen_configs":seen,"output":clean(row)})
	var traces:=[];var trap:=hard.duplicate(true);trap.substep_overflow="retire";trap.field_model="confined";trap.planet_field_enabled=false
	var engine:=Sim.new(trap).on
	for name in ["ninety_nine","physical_exits","one_percent","above_one_percent","residence_unresolved","timeout_unresolved","invalid_origin"]:
		var samples:=[]
		for i in range(99 if name=="ninety_nine" else 100):
			var p:={"id":i,"born_time_s":0.0,"p":EM.vec(-trap.sat_distance_m,engine.fields.domain().height-1.0),"v":EM.vec(0,1e6),"initial_v":EM.vec(0,1e6),"mass":EM.MP,"charge":0.0,"weight":1.0,"kind":"Protons","measured":(name=="one_percent" and i==0) or (name=="above_one_percent" and i<2)}
			if name=="invalid_origin" and i==0:p.p=EM.vec(1e20)
			var epoch:float=engine.residence_limit_s() if name=="residence_unresolved" else 0.0
			samples.append({"time_s":epoch,"particle":p})
		var wall_limit:float=0.0 if name=="timeout_unresolved" else 60.0
		var result:=Trapped.trace(trap,samples,null,wall_limit)
		traces.append({"name":name,"config":trap.duplicate(true),"samples":samples,"wall_limit_s":wall_limit,"output":clean(result)})
	for name in ["reached_by_motion","planet_absorption","satellite_absorption","integration_unresolved","budget_unresolved"]:
		var cfg:=trap.duplicate(true)
		if name=="satellite_absorption":cfg.satellite_absorbing=true
		var samples:=[]
		for i in range(100):
			var p:={"id":i,"born_time_s":0.0,"p":EM.vec(-1.2*cfg.radius_m),"v":EM.vec(4e5),"initial_v":EM.vec(4e5),"mass":EM.MP,"charge":0.0,"weight":1.0,"kind":"Protons","measured":false}
			if name=="planet_absorption":p.p=EM.vec(-1.00001*cfg.radius_m)
			if name=="satellite_absorption":p.p=EM.vec(-cfg.sat_distance_m-cfg.sat_radius_m-1.0)
			if name=="integration_unresolved":p.v=EM.vec(4e7);p.initial_v=p.v.duplicate()
			if name=="budget_unresolved":
				p.p=EM.vec(-cfg.sat_distance_m);p.v=EM.vec(3e5);p.initial_v=p.v.duplicate();p.charge=EM.QE;p.measured=i>0
			samples.append({"time_s":0.0,"particle":p})
		var output:=Trapped.trace(cfg,samples,null,60.0)
		if name=="budget_unresolved":check(output.completed==99,"budget fixture did not remain unresolved")
		traces.append({"name":name,"config":cfg.duplicate(true),"samples":samples,"wall_limit_s":60.0,"output":clean(output)})
	check(retries[5].seen_dt==[0.5,0.25,0.125],"missing two retries")
	check(shadows[0].output.shadow_converged and not shadows[1].output.shadow_converged,"shadow decision fixtures failed")
	check(traces[1].output.accepted and traces[2].output.accepted and not traces[3].output.accepted,"trace boundary fixtures failed")
	check(cells[8].output.retry_count==2 and cells[9].output.has("error"),"actual retries/error not exercised")
	var actual_shadow:=feedback.duplicate(true)
	actual_shadow.planet_b_t=2e-7;actual_shadow.sat_distance_m=15*actual_shadow.radius_m
	actual_shadow.domain_upstream_r=18.0;actual_shadow.domain_halfheight_r=12.0;actual_shadow.tracers=128;actual_shadow.dt_s=2.0
	var shadow_window:={"warm_s":10.25,"measure_s":200.25}
	var shadow_result:=Shadow.run(actual_shadow,shadow_window,null,func(cfg,window,flag):return Job.run_reliable(cfg,window,flag))
	check(not shadow_result.has("error") and shadow_result.shadow_converged,"actual shadow cell did not converge")
	cells.append({"name":"actual_shadow","config":actual_shadow.duplicate(true),"timing":shadow_window,"output":clean(shadow_result)})
	var storm:=c.duplicate(true);storm.storm_enabled=true;storm.storm_start_s=0.5;storm.storm_duration_s=1.0;storm.dt_s=0.25
	var storm_window:={"warm_s":0.25,"measure_s":3.25}
	cells.append({"name":"storm_front","config":storm.duplicate(true),"timing":storm_window,"output":clean(Job.run_reliable(storm,storm_window,null))})
	if failed:quit(1);return
	var text:=JSON.stringify(W.wire({"schema":"solar-wind-cell-oracle/1","godot":Engine.get_version_info().hash,"assessments":assessments,"cells":cells,"retries":retries,"shadows":shadows,"traces":traces}),"",true)+"\n"
	var path:="res://rust/fixtures/godot-cell-v3.json"
	if FileAccess.file_exists(path):check(FileAccess.get_file_as_string(path)==text,"Frozen cell oracle differs")
	else:
		var f:=FileAccess.open(path,FileAccess.WRITE);f.store_string(text)
	print("CELL ORACLE: %d cells, %d retries, %d shadow policies, %d traces, %d assessments" % [cells.size(),retries.size(),shadows.size(),traces.size(),assessments.size()])
	quit(1 if failed else 0)
