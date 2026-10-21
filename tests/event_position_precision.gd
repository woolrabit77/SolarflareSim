extends SceneTree
const Observer=preload("res://scripts/model/mhd_observer_match.gd")
const IO=preload("res://scripts/controller/data_io.gd")
func _initialize() -> void:run.call_deferred()
func run() -> void:
	var actual: Dictionary=Observer.read_completed(ProjectSettings.globalize_path("res://.runtime/mhd-jobs/event-20230424-constant-20261019-r2"))
	if not actual.error.is_empty():push_error(actual.error);quit(1);return
	var reference: Dictionary=IO.read_json(Observer.REFERENCE)
	var all_colocated: bool=true;var displaced_rejected: bool=true;var maximum_offset: float=0.0
	for row in reference.rows:
		var value: Dictionary=Observer.sample(actual.rows,row.time_s)
		all_colocated=all_colocated and Observer.same_position(value,row.position_m)
		var shifted: Array=row.position_m.duplicate();shifted[0]+=2000.0
		displaced_rejected=displaced_rejected and not Observer.same_position(value,shifted)
		var square: float=0.0
		for k in range(3):square+=pow(value.position_m[k]-row.position_m[k],2)
		maximum_offset=maxf(maximum_offset,sqrt(square))
	var checks: Array=[{"name":"Actual official coordinates match all eight definitive MMS positions within their printed precision","passed":all_colocated},{"name":"A genuine 2 km orbit displacement remains rejected","passed":displaced_rejected},{"name":"Native five-decimal E+01 position formatting gives the independent 0.5e-4 RE per-axis rounding bound","passed":absf(actual.rows[0].position_rounding_bound_m-318.9*sqrt(3.0))<1e-4}]
	var failed: int=0
	for check in checks:
		if not check.passed:failed+=1;printerr(check.name)
	IO.write_json("res://docs/validation/event-position-precision.json",{"passed":checks.size()-failed,"failed":failed,"checks":checks,"maximum_actual_printed_position_difference_m":maximum_offset,"scope":"New coordinate print-precision audit on completed native output; no solver or prior successful test suite rerun"})
	print("EVENT POSITION: %d passed, %d failed; max printed offset %.3f m" % [checks.size()-failed,failed,maximum_offset]);quit(0 if failed==0 else 1)
