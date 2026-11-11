extends SceneTree
const C=preload("res://scripts/model/config.gd")
const P=preload("res://scripts/physics/particle_engine.gd")
const S=preload("res://scripts/shield/shadow_pressure.gd")
const W=preload("res://tools/rust_oracle.gd")
func summary(events:Array,exposure:float,shell:float)->Dictionary:
	var c:=C.defaults();c.compute_backend="GDScript";c.source_mode="Local boundary";c.tracers=16
	var p:=P.new(c,true);p.entry_events=events.duplicate(true);p.entry_exposure_weight=exposure;p.entry_shell_weight=shell;p.entry_exposure_tracers=2
	return p.entry_summary()
func _initialize()->void:
	var events:=[]
	for angle in [-60.000001,-60.0,-59.999999,-45.000001,-45.0,-44.999999,44.999999,45.0,45.000001,59.999999,60.0,60.000001]:
		for day in [false,true]:events.append({"latitude_deg":angle,"day":day,"weight":float(events.size()+1),"boundary_theta_deg":null,"boundary_bn_ratio":null,"boundary_vz_fraction":null})
	var small:=[{"latitude_deg":30.0,"day":true,"weight":2.0,"boundary_theta_deg":null,"boundary_bn_ratio":null,"boundary_vz_fraction":null}]
	var summaries:=[]
	for entry in [["five_two",small,5.0,2.0],["all_regions",events,1000.0,300.0],["zero_exposure",small,0.0,2.0]]:
		summaries.append({"name":entry[0],"events":entry[1].duplicate(true),"exposure":entry[2],"shell":entry[3],"output":summary(entry[1],entry[2],entry[3])})
	var off:Dictionary=summaries[1].output.duplicate(true);var on:=off.duplicate(true)
	on.exposure_weight=500.0;on.shell_weight=240.0
	for name in on.regions:on.regions[name].weight*=0.8
	var reductions:=[{"name":"different_exposure","off":off,"on":on,"output":S.entry_metrics(off,on)},
		{"name":"zero_baseline","off":summaries[2].output,"on":summaries[0].output,"output":S.entry_metrics(summaries[2].output,summaries[0].output)}]
	var text:=JSON.stringify(W.wire({"schema":"solar-wind-cell-entry/1","summaries":summaries,"reductions":reductions}),"",true)+"\n"
	var path:="res://rust/fixtures/godot-cell-entry-v1.json"
	if FileAccess.file_exists(path):
		if FileAccess.get_file_as_string(path)!=text:printerr("Frozen entry fixture differs");quit(1);return
	else:
		var file:=FileAccess.open(path,FileAccess.WRITE);file.store_string(text)
	print("CELL ENTRY ORACLE: 3 summaries, 24 boundary/day-night events, 2 reductions")
	quit(0)
