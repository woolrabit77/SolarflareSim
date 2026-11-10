extends SceneTree
const C = preload("res://scripts/model/config.gd")
const F = preload("res://scripts/physics/fields.gd")
const EM = preload("res://scripts/physics/em.gd")
const Solar = preload("res://scripts/physics/solar_source.gd")
const W = preload("res://tools/rust_oracle.gd")
func _initialize() -> void:
	var cases := []
	for model in ["vacuum", "confined"]:
		for geometry in ["Dipole", "Toroidal", "Multipole", "Custom"]:
			for solar in [false, true]:
				var c := C.defaults()
				c.source_mode = "Solar launch" if solar else "Local boundary"
				c.field_model = model
				c.geometry = geometry
				c.storm_enabled = true
				c.custom_sources = [{"x_m": 1e5, "y_m": -2e5, "radius_m": 1e5, "moment_am2": 1e16, "angle_deg": 60.0, "elevation_deg": 20.0}]
				var f := F.new(c)
				var samples := []
				var arrival := f.storm_arrival(-c.radius_m)
				for t in [0.0, arrival - 1e-6, arrival, arrival + c.storm_duration_s]:
					for p in [EM.vec(), EM.vec(-c.radius_m), EM.vec(-10.0*c.radius_m, c.radius_m), EM.vec(-c.sat_distance_m, c.sat_radius_m)]:
						for shield in [false,true]:
							samples.append({"p": p, "t": t, "shield": shield, "wind": f.wind(t,p[0],p[1],shield), "b": f.magnetic(p,t,shield), "planet": f.magnetic(p,t,shield,"Planet"), "satellite": f.magnetic(p,t,shield,"Satellite"), "length_scale": f.boundary_length_scale(p,t,shield)})
				cases.append({"config": c, "domain": f.domain(), "first_arrival": Solar.first_arrival(c,f.domain().xmin), "samples": samples})
	var constants := {"MU0":EM.MU0,"KB":EM.KB,"MP":EM.MP,"ME":EM.ME,"QE":EM.QE,"AU":EM.AU,"RSUN":EM.RSUN,"G":EM.G}
	var text := JSON.stringify(W.wire({"schema":"solar-wind-fields/1","godot":Engine.get_version_info().hash,"constants":constants,"cases":cases}),"",true)+"\n"
	var path := "res://rust/fixtures/godot-field-v1.json"
	if FileAccess.file_exists(path):
		if FileAccess.get_file_as_string(path)!=text:
			printerr("Frozen field oracle differs")
			quit(1)
			return
	else:
		var file := FileAccess.open(path,FileAccess.WRITE)
		file.store_string(text)
	print("FIELD ORACLE: %d configurations, 512 ordered queries" % cases.size())
	quit(0)
