extends SceneTree
const C=preload("res://scripts/model/config.gd")
const W=preload("res://tools/rust_oracle.gd")
const Trace=preload("res://tools/rust_source_trace.gd")
func _initialize() -> void:
	var cases := []
	for seed in [0,20261015,2147483647]:
		for mode in ["Local boundary","Solar launch"]:
			var c:=C.defaults()
			c.source_mode=mode
			c.seed=seed
			c.compute_backend="GDScript"
			c.species="Both"
			c.tracers=16
			c.dt_s=5.0
			c.planet_field_enabled=false
			c.satellite_enabled=false
			c.imf_1au_t=0.0
			c.wind_angle_deg=75.0
			c.temperature_1au_k=1e8
			c.domain_halfheight_r=3.0
			c.domain_upstream_r=3.0
			c.domain_downstream_r=2.0
			c.sat_distance_m=2.0*c.radius_m
			var engine:=Trace.new(c,true)
			if not engine.verify_accepted():quit(1);return
			var initial:=engine.draws.duplicate(true)
			engine.time_s=engine.measurement_epoch_s
			var frames:=[]
			for i in range(64):
				engine.draws.clear()
				var start:float=engine.time_s
				if not engine.step():printerr(engine.last_error);quit(1);return
				if not engine.verify_accepted():quit(1);return
				frames.append({"time_s":start,"draws":engine.draws.duplicate(true),"rng_state":str(engine.rng.state),"next_id":engine.next_id,"remainder":engine.emission_remainder})
			cases.append({"config":c,"initial":initial,"frames":frames})
	var text:=JSON.stringify(W.wire(cases),"",true)+"\n"
	var path:="res://rust/fixtures/godot-injection64-v1.json"
	if FileAccess.file_exists(path):
		if FileAccess.get_file_as_string(path)!=text:
			quit(1)
			return
	else:
		var file:=FileAccess.open(path,FileAccess.WRITE)
		file.store_string(text)
	print("INJECTION ORACLE: 6 configurations, 64 generation steps each, including rejected candidates")
	quit(0)
