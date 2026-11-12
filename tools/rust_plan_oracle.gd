extends SceneTree
const E=preload("res://scripts/shield/experiment.gd")
const C=preload("res://scripts/model/config.gd")
const O=preload("res://scripts/shield/omni_storm.gd")
const J=preload("res://scripts/shield/cell_job.gd")
const W=preload("res://tools/rust_oracle.gd")
var failed:=false
func check(ok:bool,msg:String)->void:
	if not ok:failed=true;printerr(msg)
func spec()->Dictionary:
	return {"base":C.defaults(),"geometries":["Dipole"],"distances_m":[4e7],"levels":["Quiet"],"moments":[0.0,1e16,0.0],"gate_halfheight_r":1.5,"seeds":2,"tracers":16,"target_crossings":4}
func record(e:Node,name:String,s:Dictionary)->Dictionary:
	return {"name":name,"spec":s,"cells":e.build_cells(s)}
func clean(v:Variant)->Variant:
	if v is Dictionary:
		var out:={}
		for k in v:
			if k not in ["wall_s","profile_kernel_s"]:out[k]=clean(v[k])
		return out
	if v is Array:
		var out:=[]
		for x in v:out.append(clean(x))
		return out
	return v
func _initialize()->void:
	var e:=E.new();var cases:=[];var s:=spec()
	cases.append(record(e,"order_dedup",s.duplicate(true)))
	s=spec();s.geometries=["Toroidal","Multipole","Custom"];s.base.custom_sources=[{"x_m":0.0,"y_m":0.0,"radius_m":100.0,"moment_am2":-1e15,"angle_deg":90.0,"elevation_deg":0.0}];s.moments=[2e16];s.base.seed=2147483647
	cases.append(record(e,"geometry_seed_wrap",s))
	s=spec();s.levels=["Quiet","Moderate","Severe","Extreme","Custom wind"];s.moments=[1e16];s.seeds=1;s.both_models=true;s.exclude=[{"level":"Severe"}]
	cases.append(record(e,"levels_models_exclusion",s))
	s=spec();s.moments=[1e16];s.conditions=[{"field_model":"confined","measurement_kind":"planet_exposure","planet_field_enabled":true,"shadow_pressure_enabled":true,"reconnection_entry":"literature"},{"field_model":"vacuum","measurement_kind":"planet_disk","planet_field_enabled":false,"satellite_absorbing":false,"comparison":true}]
	cases.append(record(e,"conditions_exposure_disk",s))
	s=spec();s.moments=[1e16];s.levels=["Storm2015"];s.event_times=[1426591800.0,1426584600.0]
	cases.append(record(e,"omni_selected",s))
	for mode in ["quantitative","reduced_reference","preview"]:
		s=spec();s.moments=[1e16];s.seeds=4 if mode=="reduced_reference" else 5;s.tracers=300;s.target_crossings=400;s.reference_budget_reduced_seeds=mode=="reduced_reference";s.preview=mode=="preview"
		cases.append(record(e,mode,s))
	s=spec();s.moments=[0.0];s.base.radius_m=1e5;s.base.mass_kg=1e15;s.base.planet_b_t=0.0;s.base.planet_field_enabled=false;s.base.sat_radius_m=10.0;s.distances_m=[4e5];s.base.imf_1au_t=0.0
	var actual:=record(e,"actual_two_cells",s);cases.append(actual)
	var results:=[]
	for cell in actual.cells:
		check(cell.error.is_empty(),"Invalid actual plan: "+cell.error)
		var config:Dictionary=cell.config.duplicate(true);config.compute_backend="GDScript"
		var row:=J.run_reliable(config,cell.timing,null);row.merge(cell.meta,true);results.append(clean(row))
	var data:={"schema":"solar-wind-plan-oracle/1","godot":Engine.get_version_info().hash,"observations":O.valid_rows(),"cases":cases,"actual_results":results}
	var text:=JSON.stringify(W.wire(data),"",true)+"\n";var path:="res://rust/fixtures/godot-plan-v1.json"
	if FileAccess.file_exists(path):check(FileAccess.get_file_as_string(path)==text,"Frozen plan oracle differs")
	else:
		var file:=FileAccess.open(path,FileAccess.WRITE);file.store_string(text)
	print("PLAN ORACLE: %d cases; %d actual cells" % [cases.size(),results.size()]);e.free();quit(1 if failed else 0)
