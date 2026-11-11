extends SceneTree
const C=preload("res://scripts/model/config.gd")
const Sim=preload("res://scripts/controller/simulation.gd")
const EM=preload("res://scripts/physics/em.gd")
const W=preload("res://tools/rust_oracle.gd")
var failed:=false
func check(ok:bool,msg:String)->void:
	if not ok:failed=true;printerr(msg)
func base()->Dictionary:
	var c:=C.defaults()
	c.compute_backend="GDScript";c.source_mode="Local boundary";c.tracers=16;c.dt_s=0.5
	c.domain_upstream_r=3.0;c.domain_downstream_r=2.0;c.domain_halfheight_r=3.0;c.sat_distance_m=2*c.radius_m
	c.planet_field_enabled=false;c.satellite_enabled=false;c.imf_1au_t=0.0
	return c
func particle(id:int,p:PackedFloat64Array,v:PackedFloat64Array,q:float=0.0)->Dictionary:
	return {"id":id,"born_time_s":0.0,"p":p,"v":v,"initial_v":v.duplicate(),"mass":EM.MP,"charge":q,"weight":3.5,"kind":"Protons","measured":false,"source_y_m":p[1]}
func seed_particles(sim:RefCounted,particles:Array)->void:
	for e in [sim.off,sim.on]:
		e.particles=particles.duplicate(true);e.next_id=1000;e.emission_remainder=0.99
		e.measured_number=7.0;e.measured_energy_j=0.125;e.measured_tracers=2;e.latitude_samples[3]=2;e.latitude_number[3]=7.0
func action(sim:RefCounted,a:Dictionary)->Dictionary:
	var ok:=true;var error:=""
	match a.kind:
		"step":
			for i in range(a.count):
				if not sim.step():ok=false;error=sim.last_error;break
		"measurement":
			for e in [sim.off,sim.on]:e.start_measurement(a.epoch)
		"patch":
			error=sim.apply_live_satellite(a.patch);ok=error.is_empty()
		"transit":ok=sim.advance_transit(a.target)
	return {"action":a.duplicate(true),"ok":ok,"error":error,"state":sim.snapshot()}
func record(name:String,sim:RefCounted,actions:Array,fresh:bool=false)->Dictionary:
	var initial:Dictionary=sim.snapshot()
	var frames:=[]
	for a in actions:frames.append(action(sim,a))
	return {"name":name,"fresh":fresh,"initial":initial,"frames":frames}
func step(count:int)->Dictionary:return {"kind":"step","count":count}
func _initialize()->void:
	var cases:=[];var c:=base();c.species="Both"
	var long:=Sim.new(c)
	var series:=record("local_1000",long,[step(1),step(1),step(6),step(56),step(336),step(600)],true)
	var resumed:=Sim.new(c);resumed.restore(series.frames[4].state)
	for i in range(600):check(resumed.step(),"Godot restart failed")
	check(W.wire(resumed.snapshot())==W.wire(long.snapshot()),"Godot 1000 vs 400+600 mismatch")
	check(series.frames.back().state.off.injected>0 and long.off.impacts>0 and series.frames.back().state.off.crossings>0,"long run lacks accumulation")
	cases.append(series)
	var patch_run:=Sim.new(c)
	cases.append(record("measurement_live_patch",patch_run,[step(80),{"kind":"measurement","epoch":40.0},{"kind":"patch","patch":{"sat_y_m":1000.0}},step(5),{"kind":"patch","patch":{"sat_y_m":1000.0}},{"kind":"patch","patch":{"sat_y_m":1e10}},step(5)]))
	for auto in [false,true]:
		var solar:=base();solar.source_mode="Solar launch";solar.start_at_arrival=auto
		var s:=Sim.new(solar);var arrival:float=s.next_source_event()
		var acts:=[]
		if not auto:acts=[{"kind":"transit","target":100.0},{"kind":"transit","target":50.0},{"kind":"transit","target":arrival+1000.0}]
		acts.append(step(8));cases.append(record("solar_"+str(auto),s,acts,true))
	# Branch-specific failure after new source draws and provisional OFF measurements.
	for branch in ["off","on","on_second"]:
		var hard:=base();hard.satellite_enabled=true;hard.sat_moment_am2=1e21;hard.max_substeps=8
		var x:float=-hard.sat_distance_m-2*hard.sat_radius_m
		hard.pressure_probe_enabled=true;hard.pressure_probe_x_m=x+1000.0;hard.pressure_probe_halfheight_m=hard.radius_m;hard.measurement_x_r=(x+1500.0)/hard.radius_m
		var s:=Sim.new(hard)
		var bad:=particle(901,EM.vec(x),EM.vec(4e7 if branch=="off" else 3e5),EM.QE)
		seed_particles(s,[particle(900,EM.vec(x,2*hard.radius_m),EM.vec(3e5)),bad] if branch=="on_second" else [bad])
		var before:Dictionary=s.snapshot();var off_rng:int=s.off.rng.state
		if branch!="off":
			check(s.off.step(),"OFF must succeed before ON failure")
			check(s.off.rng.state!=off_rng and s.off.next_id>before.off.next_id and s.off.measured_number>before.off.number,"OFF must draw and accumulate")
			s.restore(before)
		var result:=record("rollback_"+branch,s,[step(1),step(1)])
		check(not result.frames[0].ok and W.wire(before)==W.wire(s.snapshot()),"pair rollback failed: "+branch)
		cases.append(result)
	# Confined exposure/shell/impact accounting with neutral controlled particles.
	var exposure:=C.defaults();exposure.compute_backend="GDScript";exposure.source_mode="Local boundary";exposure.tracers=16;exposure.dt_s=1.0
	exposure.field_model="confined";exposure.measurement_kind="planet_exposure";exposure.satellite_enabled=false
	var e:=Sim.new(exposure);var r0:float=e.on.fields.confinement.planet_r0[0]
	seed_particles(e,[particle(900,EM.vec(-r0-0.6*exposure.radius_m),EM.vec(12e6,0,2e4))])
	cases.append(record("exposure_shell",e,[step(1),step(7),{"kind":"measurement","epoch":8.0},step(2)]))
	var absorb:=base();absorb.satellite_enabled=true;absorb.satellite_absorbing=true;absorb.sat_moment_am2=0.0
	var a:=Sim.new(absorb);seed_particles(a,[particle(900,EM.vec(-absorb.sat_distance_m-2*absorb.sat_radius_m),EM.vec(1e6))])
	cases.append(record("satellite_absorption",a,[step(1),step(2)]))
	var magnetic:=base();magnetic.satellite_enabled=true;magnetic.imf_1au_t=5e-9;magnetic.sat_moment_am2=1e16;magnetic.dt_s=0.05
	var m:=Sim.new(magnetic);seed_particles(m,[particle(900,EM.vec(-magnetic.sat_distance_m-3*magnetic.sat_radius_m,2*magnetic.sat_radius_m),EM.vec(3e5,1e4,2e4),EM.QE)])
	cases.append(record("charged_divergent",m,[step(1),step(7)]))
	var life:=Sim.new(base())
	seed_particles(life,[particle(900,EM.vec(-2*c.radius_m,2*c.radius_m),EM.vec())])
	life.off.time_s=life.off.residence_limit_s();life.on.time_s=life.off.time_s
	cases.append(record("residence_expiry",life,[step(1)]))
	var retire:=C.defaults();retire.compute_backend="GDScript";retire.source_mode="Local boundary";retire.tracers=16;retire.dt_s=0.5
	retire.max_substeps=8;retire.substep_overflow="retire";retire.sat_moment_am2=1e21;retire.planet_field_enabled=false;retire.field_model="confined";retire.collect_trapped_candidates=true
	var t:=Sim.new(retire);seed_particles(t,[particle(900,EM.vec(-retire.sat_distance_m-2*retire.sat_radius_m),EM.vec(3e5),EM.QE)])
	cases.append(record("overflow_retire",t,[step(1),{"kind":"measurement","epoch":0.5},{"kind":"patch","patch":{"sat_y_m":1.0}},step(2)]))
	var budget:=base();budget.radius_m=1000.0;budget.sat_radius_m=10.0;budget.sat_distance_m=2000.0;budget.tracers=2000;budget.speed_m_s=5e6;budget.dt_s=10.0
	check(C.validate(budget).is_empty(),"invalid budget config")
	var b:=Sim.new(budget);seed_particles(b,[]);cases.append(record("population_budget",b,[step(1)]))
	if failed:quit(1);return
	var content:=JSON.stringify(W.wire({"schema":"solar-wind-paired-oracle/1","godot":Engine.get_version_info().hash,"godot_restart_exact":true,"cases":cases}),"",true)+"\n"
	var path:="res://rust/fixtures/godot-paired-v2.json"
	if FileAccess.file_exists(path):check(FileAccess.get_file_as_string(path)==content,"Frozen paired oracle differs")
	else:
		var f:=FileAccess.open(path,FileAccess.WRITE);f.store_string(content)
	print("PAIRED ORACLE: %d cases, 1000 == 400+600, rollback and live actions" % cases.size())
	quit(1 if failed else 0)
