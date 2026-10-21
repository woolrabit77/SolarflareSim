extends SceneTree
const Observer=preload("res://scripts/model/mhd_observer_match.gd")
const IO=preload("res://scripts/controller/data_io.gd")
func _initialize() -> void:run.call_deferred()
func run() -> void:
	var folder: String=ProjectSettings.globalize_path("res://.runtime/mhd-jobs/event-20230424-constant-20261019-r2")
	var parsed: Dictionary=Observer.read_completed(folder)
	var checks: Array=[]
	checks.append({"name":"Completed official dimensional GSM satellite file parses its actual UTC/elapsed columns","passed":parsed.error.is_empty() and parsed.rows.size()>250})
	var raw: String=FileAccess.get_file_as_string(folder.path_join("GM/IO2/sat_MMS1_n00001200.sat"))
	checks.append({"name":"Invalid field token cannot silently parse as zero magnetic field","passed":not Observer.read_satellite(raw.replace("7.43896E-003","bad-field"),1682328420).error.is_empty()})
	var broken: String=ProjectSettings.globalize_path("res://.runtime/event-native-missing-input")
	DirAccess.make_dir_recursive_absolute(broken)
	var marker:=FileAccess.open(broken.path_join("BATSRUS.SUCCESS"),FileAccess.WRITE);marker.close()
	IO.write_json(broken.path_join("event-job.json"),{"schema":"solar-wind-mhd-job/1","case_kind":"observed_event","start_utc_s":1682328420,"event_id":"2023-04-24","input_sha256":{}})
	checks.append({"name":"Missing input files and missing hashes cannot count as equal empty hashes","passed":not Observer.read_completed(broken).error.is_empty()})
	var failed: int=0
	for check in checks:
		if not check.passed:failed+=1;printerr("FAIL: "+check.name)
	IO.write_json("res://docs/validation/event-native-format.json",{"passed":checks.size()-failed,"failed":failed,"checks":checks,"scope":"New strict official-file numeric token and missing provenance regression; prior passed observer analytic/UTC/UI cases not rerun"})
	print("EVENT NATIVE: %d passed, %d failed" % [checks.size()-failed,failed]);quit(0 if failed==0 else 1)
