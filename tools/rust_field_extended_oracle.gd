extends SceneTree
const C=preload("res://scripts/model/config.gd")
const F=preload("res://scripts/physics/fields.gd")
const EM=preload("res://scripts/physics/em.gd")
const Solar=preload("res://scripts/physics/solar_source.gd")
const Scaling=preload("res://scripts/shield/scaling.gd")
const Confined=preload("res://scripts/shield/confined_field.gd")
const W=preload("res://tools/rust_oracle.gd")
func _initialize() -> void:
	var cases := []
	for variant in range(14):
		var c:=C.defaults()
		c.field_model="confined"
		c.source_mode="Solar launch" if variant%2==0 else "Local boundary"
		c.storm_enabled=true
		match variant:
			0:
				c.field_model="vacuum"; c.planet_field_enabled=false; c.satellite_enabled=false; c.imf_1au_t=0.0
			1:
				c.field_model="vacuum"; c.planet_elevation_deg=28.0; c.sat_elevation_deg=-39.0; c.wind_angle_deg=35.0; c.imf_elevation_deg=30.0
			2: c.placement="GEO orbit"; c.orbit_phase_deg=143.0
			3: c.placement="L1 region"
			4,5:
				c.reconnection_entry="literature"; c.imf_angle_deg=90.0 if variant==4 else -90.0; c.sat_distance_m=30.0*c.radius_m
			6: c.planet_effective_pressure_pa=1e-8
			7:
				c.geometry="Custom"; c.custom_sources=[{"x_m":2e5,"y_m":1e5,"radius_m":1e5,"moment_am2":2e16,"angle_deg":25.0,"elevation_deg":40.0}]
			8: c.planet_field_enabled=false
			9: c.geometry="Toroidal"; c.sat_elevation_deg=45.0
			10: c.sat_moment_am2=1e25
			11: c.planet_b_t=1e-12; c.sat_moment_am2=0.0
			12: c.geometry="Custom"; c.custom_sources=[]
			13: c.imf_1au_t=0.0; c.satellite_enabled=false
		if not C.validate(c).is_empty():
			printerr(C.validate(c)); quit(1); return
		var f:=F.new(c)
		# Restore a wider actual domain to exercise phase propagation independently of config.
		if variant==7: f.fixed_domain.xmin*=1.25
		var queries:=[]
		var arrival:=Solar.first_arrival(c,f.domain().xmin)
		var storm:=f.storm_arrival(0.0)
		for t in [0.0,arrival,arrival+100.0,storm-1e-6,storm,storm+c.storm_duration_s,4000.0]:
			var points:=[EM.vec(),EM.vec(-c.radius_m),EM.vec(-20.0*c.radius_m,c.radius_m),f.satellite_position(t)]
			if f.confinement!=null:
				var radii:PackedFloat64Array=f.confinement.radii_at(t)
				for r in [radii[0]]:
					if is_finite(r) and r>0.0:
						points.append(EM.vec(-r*(1.0-1e-8)))
						points.append(EM.vec(-r*(1.0+1e-8)))
				var pos:PackedFloat64Array=f.satellite_position(t)
				if is_finite(radii[1]) and radii[1]>0.0:
					points.append(EM.add(pos,EM.vec(-radii[1]*(1.0-1e-8))))
					points.append(EM.add(pos,EM.vec(-radii[1]*(1.0+1e-8))))
			for p in points:
				for shield in [false,true]:
					var query:={"p":p,"t":t,"shield":shield,"wind":f.wind(t,p[0],p[1],shield),"b":f.magnetic(p,t,shield),"planet":f.magnetic(p,t,shield,"Planet"),"satellite":f.magnetic(p,t,shield,"Satellite"),"length_scale":f.boundary_length_scale(p,t,shield)}
					query["estimates"]=f.estimates(t)
					query["satellite_estimate"]=f.satellite_estimate(t)
					query["next_inflow"]=Solar.next_inflow(c,t,f.domain().xmin)
					query["remaining"]=Solar.remaining(c,t,f.domain().xmin)
					if f.confinement!=null:
						query["radii"]=f.confinement.radii_at(t)
						query["inside"]=f.confinement.inside(p,t,shield)
						query["exposure_value"]=f.confinement.exposure_value(p,t)
						var exp:Dictionary=f.confinement.exposure(t)
						query["exposure_length"]=exp.length_m
						query["exposure_width"]=exp.projected_width_m
						query["normal"]=Confined.boundary_normal(p)
					queries.append(query)
		var width:float=c.measurement_halfheight_r*c.radius_m
		var curve:=[]
		for i in range(8):
			var d:float=1e7*pow(1e3,float(i)/7.0)
			var w:Dictionary=Scaling.upstream(c)
			var m:float=Scaling.required_moment(c,Scaling.required_radius(w,width,d),w.total_pressure_pa)
			if is_finite(m) and m>0.0:curve.append([d,m])
		cases.append({"config":c,"domain":f.domain(),"first_arrival":arrival,"samples":queries,"summary":Scaling.summary(c,width),"curve":curve})
	var text:=JSON.stringify(W.wire({"schema":"solar-wind-fields/1","godot":Engine.get_version_info().hash,"cases":cases}),"",true)+"\n"
	var path:="res://rust/fixtures/godot-field-extended-v1.json"
	if FileAccess.file_exists(path):
		if FileAccess.get_file_as_string(path)!=text:
			printerr("Frozen extended oracle differs"); quit(1); return
	else:
		var file:=FileAccess.open(path,FileAccess.WRITE)
		file.store_string(text)
	print("EXTENDED FIELD ORACLE: 14 configurations with boundary, phase and theory queries")
	quit(0)
