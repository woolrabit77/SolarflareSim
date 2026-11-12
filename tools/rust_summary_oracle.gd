extends SceneTree
const E=preload("res://scripts/shield/experiment.gd")
const O=preload("res://scripts/shield/omni_storm.gd")
const C=preload("res://scripts/model/config.gd")
const W=preload("res://tools/rust_oracle.gd")
var failed:=false
func check(ok:bool,msg:String)->void:
	if not ok:failed=true;printerr(msg)
func row(value:float,moment:float=1e16)->Dictionary:
	return {"geometry":"Dipole","distance_m":4e7,"level":"Quiet","moment":moment,"eta_particle_pct":value,"off_crossings":100,"on_crossings":50,"expected_seeds":1,"seed":20261015}
func record(name:String,rows:Array,key:String="eta_particle_pct",target:float=50.0)->Dictionary:
	for i in range(rows.size()):
		if not rows[i].has("seed"):rows[i].seed=20261015+7919*i
	var output:=E.aggregate(rows,key)
	var minimum:=E.minimum_moments(output,target)
	for result in minimum:result.metric_key=key # Original export_results adds this selected metric label.
	return {"name":name,"rows":rows.duplicate(true),"metric":key,"target":target,"summary":output,"minimum":minimum}
func _initialize()->void:
	var cases:=[]
	cases.append(record("single_counting",[row(50.0)]))
	var zero:=row(100.0);zero.on_crossings=0
	cases.append(record("zero_on",[zero]))
	cases.append(record("negative_raw_ci",[row(-50.0)]))
	cases.append(record("no_baseline_count",[{"geometry":"Dipole","distance_m":4e7,"level":"Quiet","moment":1e16,"eta_particle_pct":NAN,"off_crossings":0,"on_crossings":0,"seed":1}]))
	var many:=[]
	for i in range(3):
		var a:=row([40.0,50.0,60.0][i]);a.seed=1+i;a.expected_seeds=3;many.append(a)
	cases.append(record("student_three",many))
	var df:=[]
	for i in range(33):
		var a:=row(float(i));a.seed=i;a.expected_seeds=33;df.append(a)
	cases.append(record("student_df_cap",df))
	var identical:=[row(100.0),row(100.0)];identical[0].seed=1;identical[1].seed=2
	for a in identical:a.expected_seeds=2;a.on_crossings=0
	cases.append(record("identical_zero_on_seeds",identical))
	var special:=[]
	for i in range(3):
		var a:=row([1e16,1.0,-1e16][i]);a.seed=i;a.expected_seeds=3;special.append(a)
	cases.append(record("ordered_sum",special))
	for variant in ["missing_seed","preview","unreliable","nonconverged","error","nonfinite"]:
		var rows:=many.duplicate(true)
		match variant:
			"missing_seed":rows.pop_back()
			"preview":rows[1].preview=true
			"unreliable":rows[1].numerically_reliable=false
			"nonconverged":rows[1].shadow_converged=false
			"error":rows[1]={"geometry":"Dipole","distance_m":4e7,"level":"Quiet","moment":1e16,"seed":2,"expected_seeds":3,"error":"controlled failure"}
			"nonfinite":rows[1].eta_particle_pct=NAN
		cases.append(record(variant,rows))
	var surface:=row(75.0);surface.eta_surface_energy_pct=25.0;surface.off_surface_samples=8;surface.on_surface_samples=0
	cases.append(record("surface_counts",[surface],"eta_surface_energy_pct",20.0))
	for metric in ["eta_energy_pct","eta_disk_particle_pct","eta_entry_pct","eta_entry_weight_pct"]:
		var a:=row(20.0);a[metric]=70.0
		cases.append(record(metric,[a],metric,65.0))
	var curve:=[]
	for i in range(3):
		var a:=row([20.0,60.0,95.0][i],pow(10.0,16+i));a.off_crossings=100000;a.on_crossings=1000;curve.append(a)
	cases.append(record("minimum_interpolated",curve))
	var first:=row(90.0);first.off_crossings=100000;first.on_crossings=10
	cases.append(record("minimum_first_tested",[first], "eta_particle_pct",50.0))
	var mean_only:=row(50.0)
	cases.append(record("minimum_mean_only",[mean_only]))
	var blocked:=curve.duplicate(true);blocked[0].preview=true;blocked[1].preview=true
	cases.append(record("minimum_excluded_neighbor",blocked,"eta_particle_pct",90.0))
	cases.append(record("minimum_mean_interpolation_blocked",blocked.duplicate(true),"eta_particle_pct",95.0))
	var excluded:=curve.duplicate(true)
	for a in excluded:a.numerically_reliable=false
	cases.append(record("minimum_no_valid",excluded))
	var unreachable:=curve.duplicate(true)
	for a in unreachable:a.eta_particle_pct=10.0
	cases.append(record("minimum_unreached",unreachable))
	var separate:=[]
	for key in ["geometry","distance_m","level","field_model","measurement_kind","reconnection_entry","shadow_pressure_enabled","planet_field_enabled","comparison","omni_utc_s","planet","planet_radius_m","distance_au","moment"]:
		var a:=row(60.0);var b:=row(60.0)
		a.seed=1;b.seed=2
		match key:
			"geometry":b.geometry="Toroidal"
			"distance_m":b.distance_m=5e7
			"level":b.level="Moderate"
			"field_model":b.field_model="confined"
			"measurement_kind":b.measurement_kind="planet_disk"
			"reconnection_entry":b.reconnection_entry="literature"
			"shadow_pressure_enabled":b.shadow_pressure_enabled=true
			"planet_field_enabled":b.planet_field_enabled=true
			"comparison":b.comparison=true
			"omni_utc_s":b.omni_utc_s=1426591800.0
			"planet":b.planet="Mars"
			"planet_radius_m":b.planet_radius_m=3.3895e6
			"distance_au":b.distance_au=1.5
			"moment":b.moment=1e17
		var result:=record("separate_"+key,[a,b]);check(result.summary.size()==2,"condition merged: "+key);cases.append(result)
	# Reuse frozen 07 output through exact decoding, without running particle trajectories.
	var cell_data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://rust/fixtures/godot-cell-v3.json"))
	var real:=[]
	for index in [2,3,4,10]:
		var a:Dictionary=unwire(cell_data.cells[index].output)
		a.merge({"geometry":"Dipole","distance_m":4e7,"level":"Quiet","moment":pow(10.0,16+index),"seed":index,"expected_seeds":1})
		real.append(a)
	cases.append(record("stage7_measurements",real))
	var valid:=O.valid_rows();var selection:=O.representatives(valid);var peak:=O.peak(valid)
	var applies:=[]
	for source in valid:applies.append(O.apply_row(C.defaults(),source))
	var selections:=[]
	for times in [[],[selection[0].utc_s,peak.utc_s,peak.utc_s],[peak.utc_s+1]]:
		selections.append({"times":times,"output":O.select_times(valid,times)})
	var bad_planet:=C.defaults();bad_planet.planet="Mars"
	var bad_distance:=C.defaults();bad_distance.distance_au=1.01
	var bad_flag:Dictionary=peak.duplicate(true);bad_flag.sw_flag=0
	var errors:=[{"config":bad_planet,"row":peak,"output":O.apply_row(bad_planet,peak)},{"config":bad_distance,"row":peak,"output":O.apply_row(bad_distance,peak)},{"config":C.defaults(),"row":bad_flag,"output":O.apply_row(C.defaults(),bad_flag)}]
	var shue:=[]
	for source in valid:shue.append(O.shue_1998_rp(source))
	var counting:=[]
	for values in [[100.0,100,0],[50.0,0,0],[-50.0,100,150],[NAN,100,1]]:
		counting.append({"eta":values[0],"off":values[1],"on":values[2],"output":E.counting_interval(values[0],values[1],values[2])})
	var critical:=[]
	for n in [-1,0,1,2,29,30,31,100]:critical.append({"df":n,"output":E.t95(n)})
	var Filter=load("res://.scratch/rust-headless/omni_rows_trace.gd")
	var filter_inputs:=[valid[1].duplicate(true),valid[0].duplicate(true)]
	for key in ["valid","imf_flag","sw_flag","n_m3","speed_m_s","b_t"]:
		var invalid:Dictionary=valid[0].duplicate(true)
		invalid[key]=false if key=="valid" else ([1.0,2.0] if key=="b_t" else 0)
		filter_inputs.append(invalid)
	var filtered:Array=Filter.read_rows(filter_inputs)
	var tie_first:Dictionary=valid[0].duplicate(true);tie_first.utc_s=5400.0;tie_first.n_m3=2e7
	var tie_second:Dictionary=valid[0].duplicate(true);tie_second.utc_s=16200.0;tie_second.n_m3=1e7
	var tables:=[{"name":"quality_flags","input":filter_inputs,"rows":filtered,"representatives":O.representatives(filtered),"peak":O.peak(filtered)},
		{"name":"nearest_tie","input":[tie_second,tie_first],"rows":Filter.read_rows([tie_second,tie_first]),"representatives":O.representatives([tie_first,tie_second]),"peak":O.peak([tie_first,tie_second])},
		{"name":"empty","input":[],"rows":[],"representatives":[],"peak":{}}]
	var zero_b:Dictionary=peak.duplicate(true);zero_b.b_t=[0.0,0.0,0.0]
	var synthetic_apply:=[{"row":zero_b,"output":O.apply_row(C.defaults(),zero_b)}]
	if failed:quit(1);return
	var data:={"schema":"solar-wind-summary-oracle/1","godot":Engine.get_version_info().hash,"cases":cases,"counting":counting,"critical":critical,
		"omni":{"config":C.defaults(),"rows":valid,"peak":peak,"representatives":selection,"selections":selections,"applies":applies,"errors":errors,"shue":shue,"tables":tables,"synthetic_apply":synthetic_apply}}
	var text:=JSON.stringify(W.wire(data),"",true)+"\n";var path:="res://rust/fixtures/godot-summary-v2.json"
	if FileAccess.file_exists(path):check(FileAccess.get_file_as_string(path)==text,"Frozen summary oracle differs")
	else:
		var file:=FileAccess.open(path,FileAccess.WRITE);file.store_string(text)
	print("SUMMARY ORACLE: %d aggregation cases, %d OMNI rows" % [cases.size(),valid.size()])
	quit(1 if failed else 0)
func unwire(v:Variant)->Variant:
	if v is String and v.begins_with("f:"):return PackedByteArray(v.substr(2).hex_decode()).to_float64_array()[0]
	if v is String and v.begins_with("i:"):return int(v.substr(2))
	if v is Dictionary:
		var result:={}
		for key in v:result[key]=unwire(v[key])
		return result
	if v is Array:
		var result:=[]
		for item in v:result.append(unwire(item))
		return result
	return v
