extends SceneTree
const A=preload("res://scripts/shield/entry_assessment.gd")
const W=preload("res://tools/rust_oracle.gd")
func _initialize()->void:
	var cases:=[]
	for name in ["sample49","sample50","above_ten_percent","unreliable","undefined_ratio","zero_shell","south_not_greater","missing_low_day"]:
		var north:={"samples":50,"ratio":0.05,"shell_weight":100.0,"regions":{"low_day":{"weight":10.0,"count":1}},"unreliable_seed_count":0}
		var south:=north.duplicate(true);south.ratio=0.08
		match name:
			"sample49":north.samples=49
			"above_ten_percent":south.regions.low_day.weight=10.000001
			"unreliable":north.unreliable_seed_count=1;north.samples=49
			"undefined_ratio":north.ratio=NAN
			"zero_shell":south.shell_weight=0.0
			"south_not_greater":south.ratio=0.05
			"missing_low_day":north.regions={}
		cases.append({"name":name,"north":north,"south":south,"output":A.assess(north,south)})
	var text:=JSON.stringify(W.wire({"schema":"solar-wind-entry-assessment/1","cases":cases}),"",true)+"\n"
	var path:="res://rust/fixtures/godot-entry-assessment-v1.json"
	if FileAccess.file_exists(path):
		if FileAccess.get_file_as_string(path)!=text:printerr("Frozen assessment oracle differs");quit(1);return
	else:
		var file:=FileAccess.open(path,FileAccess.WRITE);file.store_string(text)
	print("ENTRY ASSESSMENT ORACLE: 8 sample/numerical/denominator/physical gates")
	quit(0)
