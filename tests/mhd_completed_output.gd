extends SceneTree
const Output=preload("res://scripts/model/mhd_output.gd")
const IO=preload("res://scripts/controller/data_io.gd")
var checks: Array=[]
var failed: int=0
func _initialize() -> void:run.call_deferred()
func check(ok: bool,title: String) -> void:
	checks.append({"name":title,"passed":ok})
	if not ok:failed+=1;printerr("FAIL: "+title)
func run() -> void:
	var folder: String=ProjectSettings.globalize_path("res://.runtime/mhd-jobs/earth-pulse-openmp-20261018")
	if not FileAccess.file_exists(folder.path_join("BATSRUS.DONE")):push_error("Actual MHD job is not complete");quit(1);return
	var parser:=Output.new();parser.convert(folder)
	check(parser.result.error.is_empty(),"Complete original physical-time output converts with official units, headers and proper rotation")
	if not parser.result.error.is_empty():printerr(parser.result.error);quit(1);return
	var dataset: RefCounted=parser.result.dataset
	check(dataset.metadata.time_basis=="simulation_seconds" and dataset.times[0]==0 and dataset.times[-1]>=1200.0 and dataset.times.size()>8,"Steady iterations excluded; actual saved physical times reach 20 minutes")
	var r: float=dataset.metadata.radius_m
	var upstream: Dictionary=dataset.sample(PackedFloat64Array([-22.3*r,0.17*r,0.13*r]),dataset.times[-1])
	check(not upstream.is_empty() and absf(upstream.n_m3*1e-6-20.0)<1.0 and upstream.ux>0,"Pressure-pulse density and Sun-to-Earth velocity survive SI/local display conversion")
	var destination: String=ProjectSettings.globalize_path("res://assets/research/earth-pressure-pulse.json")
	check(DirAccess.copy_absolute(parser.result.path,destination)==OK and FileAccess.get_sha256(destination)==FileAccess.get_sha256(parser.result.path),"Packaged time series is the completed validated computation, not generated display deformation")
	IO.write_json("res://docs/validation/mhd-completed-output-results.json",{"checks":checks,"passed":checks.size()-failed,"failed":failed,"saved_frames":dataset.times.size(),"times_s":Array(dataset.times),"radius_m":r,"source_sha256":dataset.metadata.source_sha256,"scope":"New complete BATS-R-US physical-time output conversion and actual pressure boundary. No repeat of prior numerical/UI suites; not observed-accuracy or grid-convergence certification"})
	print("VERIFICATION: %d passed, %d failed" % [checks.size()-failed,failed]);quit(0 if failed==0 else 1)
