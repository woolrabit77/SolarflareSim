extends SceneTree
const Observer=preload("res://scripts/model/mhd_observer_match.gd")
const Event=preload("res://scripts/model/matched_event.gd")
const IO=preload("res://scripts/controller/data_io.gd")
var checks: Array=[]
var failed: int=0
func _initialize() -> void:run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks.append({"passed":ok,"name":label})
	if not ok:failed+=1;printerr("FAIL: "+label)
func run() -> void:
	var t: float=1682329200
	var header: String="Satellite fixture\nyear mo dy hr mn sc msc t X Y Z Rho Ux Uy Uz Bx By Bz P jx jy jz\n"
	var text: String=header+"2023 04 24 09 40 00 000 780 1.00000E+00 2.00000E+00 3.00000E+00 5 -400 0 0 1 2 3 1 0 0 0\n2023 04 24 09 40 05 000 785 1.00000E+00 2.00000E+00 3.00000E+00 5 -400 0 0 1 2 3 1 0 0 0\n"
	var parsed: Dictionary=Observer.read_satellite(text,t-780)
	check(parsed.error.is_empty() and parsed.rows[0].time_s==t and absf(parsed.rows[0].b_t[0]+1e-9)<1e-20 and absf(parsed.rows[0].b_t[1]-3e-9)<1e-20 and absf(parsed.rows[0].b_t[2]-2e-9)<1e-20,"Official satellite columns preserve UTC and proper GSM-to-local vector rotation")
	check(not Observer.read_satellite(text.replace("785","786"),t-780).error.is_empty(),"Native UTC cannot disagree with the physical elapsed time")
	var native: Dictionary={"error":"","metadata":{"event_id":"2023-04-24","source_url":"fixture","source_sha256":"a".repeat(64),"hash_scope":"analytic fixture","case_kind":"observed_event","second_order_cfl":0.2,"conditions_sha256":"c".repeat(64)},"rows":[]}
	for offset in range(-35,36,5):native.rows.append({"time_s":t+offset,"position_m":[0,0,0],"b_t":[(2.0+offset/60.0)*1e-9,0,0]})
	var reference: Dictionary={"schema":"solar-wind-observations/1","metadata":{"event_id":"2023-04-24","source_url":"fixture","source_sha256":"b".repeat(64),"hash_scope":"analytic fixture","coordinate":"LOCAL_SUN_MINUS_X_NORTH_PLUS_Y","units":"SI","time_basis":"UTC"},"rows":[{"time_s":t,"position_m":[0,0,0],"valid":true,"observed":{"bx":2e-9,"by":0,"bz":0}}]}
	var control: Dictionary=native.duplicate(true);control.metadata.case_kind="constant_control"
	for row in control.rows:row.b_t=[10e-9,0,0]
	var paired: Dictionary=Observer.compare(native,control,reference)
	check(paired.error.is_empty() and absf(paired.data.rows[0].modeled.bx-2e-9)<1e-20,"Equal 60-second windows reproduce the independently known linear-field mean")
	var event:=Event.new()
	var issue: String=event.load_data(paired.data)
	check(issue.is_empty() and absf(event.statistics("b").rmse)<1e-10 and absf(event.statistics("b","baseline").rmse-8)<1e-10,"An explicit native MHD control is retained instead of overwritten by the prescribed dipole")
	var gap: Dictionary=native.duplicate(true);gap.rows.remove_at(5)
	check(not Observer.compare(gap,control,reference).error.is_empty(),"Missing native observer coverage refuses a fabricated comparison mean")
	var displaced: Dictionary=native.duplicate(true)
	for row in displaced.rows:row.position_m=[1000,0,0]
	check(not Observer.compare(displaced,control,reference).error.is_empty(),"A mismatched physical observer position is rejected")
	var other: Dictionary=control.duplicate(true);other.metadata.second_order_cfl=0.6
	check(not Observer.compare(native,other,reference).error.is_empty(),"Unmatched numeric CFL settings cannot enter the paired forcing comparison")
	var empty: String=ProjectSettings.globalize_path("res://.runtime/not-a-finished-event")
	check(not Observer.read_completed(empty).error.is_empty(),"Unfinished or failed native jobs cannot publish observational accuracy")
	IO.write_json("res://docs/validation/event-observer-match.json",{"passed":checks.size()-failed,"failed":failed,"checks":checks,"scope":"New official native observer parsing and equal-window paired comparison only; existing passed event-preparation and unified/physics/CUDA suites not rerun"})
	print("EVENT OBSERVER: %d passed, %d failed" % [checks.size()-failed,failed]);quit(0 if failed==0 else 1)
