extends SceneTree
const C=preload("res://scripts/model/config.gd")
const EM=preload("res://scripts/physics/em.gd")
const Particle=preload("res://scripts/physics/particle_engine.gd")
const W=preload("res://tools/rust_oracle.gd")
const Solar=preload("res://scripts/physics/solar_source.gd")
func _initialize()->void:
	var cases:=[]
	for pressure in [1e-8,1e-10]:
		for enabled in [false,true]:
			var c:=C.defaults()
			c.tracers=16;c.compute_backend="GDScript";c.source_mode="Local boundary";c.field_model="confined";c.planet_effective_pressure_pa=pressure
			var engine:=Particle.new(c,enabled)
			var f:RefCounted=engine.fields
			var radii:PackedFloat64Array=f.confinement.radii_at(0.0)
			var queries:=[]
			for p in [EM.vec(-c.radius_m),EM.vec(-5.0*c.radius_m),EM.vec(-radii[0]*(1.0-1e-8)),EM.vec(-radii[0]*(1.0+1e-8))]:
				queries.append({"p":p,"t":0.0,"shield":enabled,"wind":f.wind(0.0,p[0],p[1],enabled),"b":f.magnetic(p,0.0,enabled),"planet":f.magnetic(p,0.0,enabled,"Planet"),"satellite":f.magnetic(p,0.0,enabled,"Satellite"),"length_scale":f.boundary_length_scale(p,0.0,enabled),"radii":radii,"inside":f.confinement.inside(p,0.0,enabled)})
			cases.append({"config":c,"branch":enabled,"domain":f.domain(),"first_arrival":Solar.first_arrival(c,f.domain().xmin),"samples":queries})
	var text:=JSON.stringify(W.wire({"schema":"solar-wind-fields/1","godot":Engine.get_version_info().hash,"cases":cases}),"",true)+"\n"
	var path:="res://rust/fixtures/godot-branch-fields-v1.json"
	if FileAccess.file_exists(path):
		if FileAccess.get_file_as_string(path)!=text:quit(1);return
	else:
		var file:=FileAccess.open(path,FileAccess.WRITE);file.store_string(text)
	print("BRANCH FIELD ORACLE: actual Particle OFF/ON initialization, pressure override")
	quit(0)
