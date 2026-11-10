extends SceneTree
const C=preload("res://scripts/model/config.gd")
const W=preload("res://tools/rust_oracle.gd")
const Solar=preload("res://scripts/physics/solar_source.gd")
const Trace=preload("res://tools/rust_source_trace.gd")
func _initialize() -> void:
	var cases:=[]
	for species in ["Protons","Electrons","Both"]:
		for mode in ["Local boundary","Solar launch"]:
			var c:=C.defaults()
			c.source_mode=mode;c.compute_backend="GDScript";c.species=species;c.tracers=16;c.dt_s=5.0
			c.storm_enabled=true;c.storm_duration_s=15.0;c.storm_start_s=20.0
			c.seed=17;c.wind_angle_deg=75.0
			c.ion_charge_c*=2.0;c.ion_mass_kg*=4.0
			c.domain_halfheight_r=3.0;c.domain_upstream_r=3.0;c.domain_downstream_r=2.0;c.sat_distance_m=2.0*c.radius_m
			var engine:=Trace.new(c,true)
			if not engine.verify_accepted():quit(1);return
			var initial:=engine.draws.duplicate(true)
			var dom:Dictionary=engine.fields.domain()
			var first:float=Solar.first_arrival(c,dom.xmin)
			var frames:=[]
			for i in range(64):
				engine.time_s=first+(i-4)*c.dt_s if mode=="Solar launch" else i*c.dt_s
				engine.draws.clear()
				var start:float=engine.time_s
				if not engine.step():printerr(engine.last_error);quit(1);return
				if not engine.verify_accepted():quit(1);return
				frames.append({"time_s":start,"draws":engine.draws.duplicate(true),"rng_state":str(engine.rng.state),"next_id":engine.next_id,"remainder":engine.emission_remainder})
			cases.append({"config":c,"initial":initial,"frames":frames})
	var text:=JSON.stringify(W.wire(cases),"",true)+"\n"
	var path:="res://rust/fixtures/godot-injection-extended-v1.json"
	if FileAccess.file_exists(path):
		if FileAccess.get_file_as_string(path)!=text:quit(1);return
	else:
		var file:=FileAccess.open(path,FileAccess.WRITE);file.store_string(text)
	print("EXTENDED SOURCE ORACLE: Protons/Electrons/Both, charge state 2, storm front and absent wind")
	quit(0)
