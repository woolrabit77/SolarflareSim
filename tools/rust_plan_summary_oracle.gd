extends SceneTree
const E=preload("res://scripts/shield/experiment.gd")
const W=preload("res://tools/rust_oracle.gd")
func unwire(v:Variant)->Variant:
	if v is String and v.begins_with("f:"):return PackedByteArray(v.substr(2).hex_decode()).to_float64_array()[0]
	if v is String and v.begins_with("i:"):return int(v.substr(2))
	if v is Dictionary:
		var out:={}
		for k in v:out[k]=unwire(v[k])
		return out
	if v is Array:
		var out:=[]
		for x in v:out.append(unwire(x))
		return out
	return v
func record(name:String,rows:Array)->Dictionary:
	var summary:=E.aggregate(rows,"eta_particle_pct");var minimum:=E.minimum_moments(summary,50.0)
	for m in minimum:m.metric_key="eta_particle_pct"
	return {"name":name,"rows":rows,"metric":"eta_particle_pct","target":50.0,"summary":summary,"minimum":minimum}
func row(moment:float,value:float)->Dictionary:
	return {"geometry":"Dipole","distance_m":4e7,"level":"Custom wind","moment":moment,"seed":1,"eta_particle_pct":value,"off_crossings":100000,"on_crossings":50000,"expected_seeds":1}
func _initialize()->void:
	var source:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://rust/fixtures/godot-plan-v1.json"))
	var cases:=[record("actual_zero_moment_rows",unwire(source.actual_results)),record("custom_level",[row(1e16,60.0)]),record("zero_log_neighbor",[row(0.0,10.0),row(1e16,50.0)]),record("zero_first_reaches",[row(0.0,95.0)])]
	var text:=JSON.stringify(W.wire({"cases":cases}),"",true)+"\n";var path:="res://rust/fixtures/godot-plan-summary-v1.json"
	if FileAccess.file_exists(path):
		if FileAccess.get_file_as_string(path)!=text:printerr("Frozen plan summary differs");quit(1);return
	else:
		var file:=FileAccess.open(path,FileAccess.WRITE);file.store_string(text)
	print("PLAN SUMMARY ORACLE: %d cases" % cases.size());quit()
