extends SceneTree
const Job=preload("res://scripts/controller/mhd_job.gd")
const IO=preload("res://scripts/controller/data_io.gd")
func _initialize() -> void:
	var checks: Array=[
		{"name":"Numerical initialization is not physical elapsed time","passed":Job.describe_progress("Speed is 1 after 2 s at N = 500").contains("실제 물리 시간은 아직 0초")},
		{"name":"Scientific-notation physical clock and boundary pulse format for users","passed":Job.describe_progress("Speed is 1 after 2 s at N = 1400 ( 2.1534E+02 s)").contains("03:35 / 20:00 · 상류 밀도 20")},
		{"name":"Latest progress line wins over prior steady iterations","passed":Job.describe_progress("at N = 1200\nat N = 1250 ( 9.1836E+00 s)").contains("00:09 / 20:00 · 상류 밀도 5")}
	]
	var failed: int=0
	for c in checks:
		if not c.passed:failed+=1
	IO.write_json("res://docs/validation/mhd-progress-results.json",{"checks":checks,"passed":checks.size()-failed,"failed":failed,"scope":"New human-readable progress clock only; prior successful process/physics suites not repeated"})
	print("VERIFICATION: %d passed, %d failed" % [checks.size()-failed,failed]);quit(0 if failed==0 else 1)
