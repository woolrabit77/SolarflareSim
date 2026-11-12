extends SceneTree
const IO=preload("res://scripts/controller/data_io.gd")
const Output=preload("res://scripts/model/mhd_output.gd")
var checks: Array=[]
var failed: int=0
func _initialize() -> void:run.call_deferred()
func check(ok: bool,title: String) -> void:
	checks.append({"name":title,"passed":ok})
	if not ok:failed+=1;printerr("FAIL: "+title)
func run() -> void:
	var sim:=preload("res://scripts/controller/simulation.gd").new()
	var state: Dictionary=sim.snapshot()
	var rejects: bool=true
	for invalid in [{},-1,0.5,INF]:
		state.engine.expired_tracers=invalid
		rejects=rejects and not IO.validate_snapshot(state).is_empty()
	check(rejects,"Malformed/negative/fractional/nonfinite expiry counts rejected before state restoration")
	state.engine.erase("expired_tracers")
	check(IO.validate_snapshot(state).is_empty(),"Legacy recording without optional expiry counter still accepted")
	var folder: String=ProjectSettings.globalize_path("user://write-failure-"+str(Time.get_ticks_usec()))
	var directory: String=folder.path_join("GM/IO2")
	DirAccess.make_dir_recursive_absolute(directory)
	# A directory at the desired output file forces a real open failure.
	DirAccess.make_dir_recursive_absolute(folder.path_join("research.json"))
	var param:=FileAccess.open(folder.path_join("PARAM.in"),FileAccess.WRITE);param.store_string("fixture only");param.close()
	var stem: String=directory.path_join("cut_fixture_t00000001")
	var h:=FileAccess.open(stem+".h",FileAccess.WRITE);h.store_string("#PLOTRANGE\n0\n2\n0\n2\n0\n2\n#PLOTRESOLUTION\n1\n1\n1\n");h.close()
	var f:=FileAccess.open(stem+".out",FileAccess.WRITE)
	f.store_string("fixture; R R R Mp/cc km/s km/s km/s nT nT nT nPa uA/m2 uA/m2 uA/m2\n2 1.25 3 4 11\n2 2 2\n6378000 0 1.666667 5995.8\nx y z Rho Ux Uy Uz Bx By Bz P jx jy jz xSI r g clight\n")
	for i in range(8):f.store_string("99 99 99 5 -400 20 30 7 8 9 0.2 1 2 3\n")
	f.close()
	var parser:=Output.new();parser.convert(folder)
	check(not parser.result.error.is_empty() and not parser.result.has("path"),"Actual output write failure cannot publish a successful saved path")
	IO.write_json("res://docs/validation/coupled-review-regression.json",{"checks":checks,"passed":checks.size()-failed,"failed":failed,"scope":"Only newly found review failures: optional retirement counter and real JSON write error. Prior passing scopes not repeated."})
	print("VERIFICATION: %d passed, %d failed" % [checks.size()-failed,failed]);quit(0 if failed==0 else 1)
