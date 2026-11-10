extends SceneTree
const C=preload("res://scripts/model/config.gd")
const EM=preload("res://scripts/physics/em.gd")
const Particle=preload("res://scripts/physics/particle_engine.gd")
const W=preload("res://tools/rust_oracle.gd")
const Solar=preload("res://scripts/physics/solar_source.gd")
var failed:=false
func make_particle(id:int,p:PackedFloat64Array,v:PackedFloat64Array,charge:float=0.0,kind:String="Protons")->Dictionary:
	return {"id":id,"born_time_s":0.0,"p":p,"v":v,"initial_v":v.duplicate(),"mass":EM.ME if kind=="Electrons" else EM.MP,"charge":charge,"weight":3.5,"kind":kind,"measured":false,"source_y_m":p[1]}
func record_case(name:String,c:Dictionary,p:Dictionary,epoch:float,dt:float,steps:int,shield:bool=true,reverse_at:Variant=-1)->Dictionary:
	var Traced=load("res://.scratch/rust-headless/particle_trace.gd")
	var traced=Traced.new(c,shield)
	var original:=Particle.new(c,shield)
	traced.time_s=epoch;original.time_s=epoch
	var frames:=[]
	for i in range(steps):
		if (reverse_at is int and i==reverse_at) or (reverse_at is Array and i in reverse_at):
			p=p.duplicate(true);p.v=EM.mul(p.v,-1.0)
		var input:Dictionary=p.duplicate(true)
		var output:Dictionary=traced.advance_particle(input,dt)
		var expected:Dictionary=original.advance_particle(input,dt)
		if W.wire(output)!=W.wire(expected) or W.wire(input)!=W.wire(p):
			failed=true;printerr("Instrumentation or input mutation: ",name)
		frames.append({"input":input,"time_s":traced.time_s,"dt":dt,"output":output,"events":traced.oracle_events.duplicate(true),"substeps":traced.oracle_h.duplicate(),"retries":traced.oracle_retries.duplicate(),"inside_satellite":traced.inside_satellite_boundary(output.particle.p,traced.time_s+output.elapsed) if not output.has("error") else false})
		if output.has("error") or not output.alive:break
		p=output.particle
		traced.time_s+=dt;original.time_s+=dt
	return {"name":name,"config":c.duplicate(true),"shield":shield,"domain":traced.fields.domain().duplicate(),"frames":frames,"reverse_frames":reverse_at if reverse_at is Array else ([reverse_at] if reverse_at>=0 else [])}
func _initialize()->void:
	var cases:=[]
	var c:=C.defaults()
	c.source_mode="Local boundary";c.compute_backend="GDScript";c.tracers=16
	c.planet_field_enabled=false;c.satellite_enabled=false;c.imf_1au_t=0.0;c.dt_s=1.0
	var r:float=c.radius_m
	cases.append(record_case("free_stream_vz",c,make_particle(1,EM.vec(-2*r,2*r),EM.vec(1e6,0,12345)),0.0,1.0,16))
	cases.append(record_case("planet_collision",c,make_particle(2,EM.vec(-1.05*r),EM.vec(1e6)),0.0,1.0,1))
	var coincident:=c.duplicate(true);coincident.pressure_probe_enabled=true;coincident.pressure_probe_x_m=-r;coincident.pressure_probe_halfheight_m=r;coincident.measurement_x_r=-1.0
	var tiny:=make_particle(27,EM.vec(-1.05*r),EM.vec(1e6));tiny.weight=1e-30
	cases.append(record_case("probe_measurement_at_impact",coincident,tiny,0.0,1.0,1))
	var probe:=c.duplicate(true)
	probe.pressure_probe_enabled=true;probe.pressure_probe_x_m=-2*r;probe.pressure_probe_halfheight_m=3*r
	cases.append(record_case("probe_repeat",probe,make_particle(3,EM.vec(-2.05*r,2*r),EM.vec(1e6,0,4e4)),0.0,1.0,6,true,[2,4]))
	var repeat:=probe.duplicate(true)
	cases.append(record_case("probe_forward_again",repeat,make_particle(4,EM.vec(-2.05*r,2*r),EM.vec(1e6)),0.0,1.0,1))
	cases.append(record_case("domain_exit",c,make_particle(5,EM.vec(9.99*r,2*r),EM.vec(1e6)),0.0,1.0,1))
	cases.append(record_case("transverse_exit",c,make_particle(6,EM.vec(-2*r,11.99*r),EM.vec(0,1e6)),0.0,1.0,1))
	cases.append(record_case("tangent_planet",c,make_particle(20,EM.vec(-1e6,r),EM.vec(2e6)),0.0,1.0,1))
	cases.append(record_case("stationary_surface",c,make_particle(21,EM.vec(-r),EM.vec()),0.0,0.05,1))
	cases.append(record_case("inside_planet",c,make_particle(22,EM.vec(-0.99*r),EM.vec(1e5)),0.0,0.05,1))
	cases.append(record_case("velocity_limit",c,make_particle(7,EM.vec(-2*r,2*r),EM.vec(4e7)),0.0,1.0,1))
	cases.append(record_case("zero_dt",c,make_particle(8,EM.vec(-2*r,2*r),EM.vec(1e6)),0.0,0.0,1))
	for kind in ["Protons","Electrons"]:
		for polarity in [-1.0,1.0]:
			var gyro:=c.duplicate(true)
			gyro.imf_1au_t=5e-9;gyro.imf_angle_deg=90.0;gyro.species=kind
			cases.append(record_case("boris_"+kind+str(polarity),gyro,make_particle(9,EM.vec(-2*r,3*r),EM.vec(4e5,2e4,3e4),polarity*EM.QE,kind),0.0,0.5,8))
	for geometry in ["Dipole","Toroidal","Multipole","Custom"]:
		var model:=c.duplicate(true);model.satellite_enabled=true;model.geometry=geometry
		model.sat_moment_am2=1e16
		model.custom_sources=[{"x_m":2e5,"y_m":1e5,"radius_m":1e5,"moment_am2":1e16,"angle_deg":70.0,"elevation_deg":25.0}]
		cases.append(record_case("source_"+geometry,model,make_particle(10,EM.vec(-model.sat_distance_m-3*model.sat_radius_m,2*model.sat_radius_m),EM.vec(3e5,1e4,2e4),EM.QE),0.0,0.05,4))
	var absorb:=c.duplicate(true);absorb.satellite_enabled=true;absorb.satellite_absorbing=true;absorb.sat_moment_am2=0.0
	for enabled in [false,true]:
		cases.append(record_case("satellite_absorption_"+str(enabled),absorb,make_particle(11,EM.vec(-absorb.sat_distance_m-2*absorb.sat_radius_m),EM.vec(1e6)),0.0,1.0,1,enabled))
	var close_body:=absorb.duplicate(true);close_body.sat_distance_m=r+close_body.sat_radius_m+1.0
	cases.append(record_case("satellite_before_planet",close_body,make_particle(23,EM.vec(-r-3*close_body.sat_radius_m),EM.vec(1e6)),0.0,1.0,1))
	cases.append(record_case("planet_before_satellite",close_body,make_particle(24,EM.vec(r+3*close_body.sat_radius_m),EM.vec(-1e6)),0.0,1.0,1))
	var moving:=absorb.duplicate(true);moving.placement="GEO orbit";moving.orbit_phase_deg=180.0
	var outside_body:=absorb.duplicate(true);outside_body.sat_y_m=outside_body.domain_halfheight_r*r+outside_body.sat_radius_m+10.0
	cases.append(record_case("outside_domain_absorber",outside_body,make_particle(25,EM.vec(-outside_body.sat_distance_m,outside_body.domain_halfheight_r*r-1.0),EM.vec(0,1e6)),0.0,1.0,1))
	var start:PackedFloat64Array=Particle.new(moving,true).fields.satellite_position(1000.0)
	cases.append(record_case("moving_geo_absorber",moving,make_particle(12,EM.add(start,EM.vec(-2*moving.sat_radius_m)),EM.vec(1e6)),1000.0,1.0,1))
	var exposure:=C.defaults();exposure.compute_backend="GDScript";exposure.tracers=16;exposure.source_mode="Local boundary"
	exposure.field_model="confined";exposure.measurement_kind="planet_exposure";exposure.satellite_enabled=false
	var tmp:=Particle.new(exposure,true)
	var r0:float=tmp.fields.confinement.planet_r0[0]
	cases.append(record_case("exposure_boundary_shell",exposure,make_particle(13,EM.vec(-r0-0.6*r),EM.vec(12e6,0,2e4)),0.0,1.0,8))
	cases.append(record_case("shell_without_boundary_diagnostics",exposure,make_particle(14,EM.vec(-1.6*r),EM.vec(1e6,0,1e4)),0.0,1.0,1))
	for measurement in ["gate","planet_disk"]:
		var gate:=c.duplicate(true);gate.measurement_kind=measurement
		for species in ["Both","Electrons"]:
			gate.species=species
			cases.append(record_case(measurement+"_"+species,gate,make_particle(15,EM.vec(-1.15*r,2*r),EM.vec(1e6,0,1e4),0.0,"Electrons"),0.0,1.0,1))
	for policy in ["error","retire"]:
		var hard:=C.defaults();hard.compute_backend="GDScript";hard.source_mode="Local boundary";hard.tracers=16
		hard.max_substeps=8;hard.substep_overflow=policy;hard.sat_moment_am2=1e21
		cases.append(record_case("substep_"+policy,hard,make_particle(16,EM.vec(-hard.sat_distance_m-2*hard.sat_radius_m),EM.vec(3e5),EM.QE),0.0,0.5,1))
	var provisional:=C.defaults();provisional.compute_backend="GDScript";provisional.source_mode="Local boundary";provisional.tracers=16
	provisional.max_substeps=8;provisional.sat_moment_am2=1e21;provisional.pressure_probe_enabled=true
	var px:float=-provisional.sat_distance_m-2*provisional.sat_radius_m
	provisional.pressure_probe_x_m=px+0.01;provisional.pressure_probe_halfheight_m=provisional.radius_m
	provisional.measurement_x_r=(px+0.012)/provisional.radius_m
	cases.append(record_case("failure_after_provisional_events",provisional,make_particle(26,EM.vec(px),EM.vec(3e5),EM.QE),0.0,0.5,1))
	var trapped:=C.defaults();trapped.compute_backend="GDScript";trapped.source_mode="Local boundary";trapped.tracers=16
	trapped.max_substeps=8;trapped.substep_overflow="retire";trapped.sat_moment_am2=1e21;trapped.planet_field_enabled=false;trapped.field_model="confined"
	cases.append(record_case("inside_satellite_retirement",trapped,make_particle(19,EM.vec(-trapped.sat_distance_m-2*trapped.sat_radius_m),EM.vec(3e5),EM.QE),0.0,0.5,1))
	var extreme:=C.defaults();extreme.compute_backend="GDScript";extreme.source_mode="Local boundary";extreme.tracers=16;extreme.sat_moment_am2=1e30
	cases.append(record_case("underflow",extreme,make_particle(17,EM.vec(-extreme.sat_distance_m),EM.vec(3e5),EM.QE),0.0,0.05,1))
	var storm:=C.defaults();storm.compute_backend="GDScript";storm.source_mode="Local boundary";storm.tracers=16;storm.storm_enabled=true;storm.sat_moment_am2=0.0;storm.planet_field_enabled=false
	var sf:=Particle.new(storm,true).fields
	var sx:float=-2*r
	var arrival:float=sf.storm_arrival(sx)
	cases.append(record_case("slab_midpoint",storm,make_particle(18,EM.vec(sx,3*r),EM.vec(4e5,0,3e4),EM.QE),arrival-0.01,0.1,6))
	var solar:=storm.duplicate(true);solar.source_mode="Solar launch"
	var solar_fields:=Particle.new(solar,true).fields
	for mode in ["quiet","storm"]:
		var epoch:float=Solar.quiet_arrival(solar,sx)-0.01 if mode=="quiet" else solar_fields.storm_arrival(sx)-0.01
		var incoming:=make_particle(28,EM.vec(sx,3*r),EM.vec(4e5,0,3e4),EM.QE);incoming.born_time_s=epoch
		cases.append(record_case("solar_"+mode+"_front",solar,incoming,epoch,0.1,6))
	var residence:=[]
	for factor in [1.0-1e-12,1.0,1.0+1e-12]:
		var engine:=Particle.new(c,true)
		engine.particles=[make_particle(900,EM.vec(-2*r,2*r),EM.vec())];engine.next_id=1000
		engine.time_s=engine.residence_limit_s()*factor
		var epoch:float=engine.time_s
		if not engine.step():failed=true
		residence.append({"config":c,"domain":engine.fields.domain(),"particle":make_particle(900,EM.vec(-2*r,2*r),EM.vec()),"time_s":epoch,"expired":engine.expired_tracers==1})
	if failed:quit(1);return
	var text:=JSON.stringify(W.wire({"schema":"solar-wind-particle/1","godot":Engine.get_version_info().hash,"cases":cases,"residence":residence}),"",true)+"\n"
	var path:="res://rust/fixtures/godot-particle-v5.json"
	if FileAccess.file_exists(path):
		if FileAccess.get_file_as_string(path)!=text:printerr("Frozen particle oracle differs");quit(1);return
	else:
		var file:=FileAccess.open(path,FileAccess.WRITE);file.store_string(text)
	print("PARTICLE ORACLE: %d cases, original/instrumented output parity, ordered event trace" % cases.size())
	quit(0)
