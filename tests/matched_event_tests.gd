extends SceneTree
const Event=preload("res://scripts/model/matched_event.gd")
const IO=preload("res://scripts/controller/data_io.gd")
var failed: int=0
var checks: Array=[]
func _initialize() -> void:run.call_deferred()
func check(ok: bool,title: String) -> void:
	checks.append({"name":title,"passed":ok})
	if not ok:failed+=1;printerr("FAIL: "+title)
func fixture() -> Dictionary:
	var source: Dictionary={"event_id":"numerical-fixture","source_url":"fixture","source_sha256":"a".repeat(64),"hash_scope":"fixture"}
	var candidate: Dictionary={"schema":"solar-wind-match/1","metadata":{"event_id":"numerical-fixture","title":"Numerical fixture, not observations","coordinate":"LOCAL_SUN_MINUS_X_NORTH_PLUS_Y","units":"SI","time_basis":"UTC","limitations":"numerical test only","sampling_method":"known paired vectors","max_time_difference_s":0.1,"observation":source.duplicate(),"model":source.duplicate()},"rows":[]}
	for i in range(1,5):candidate.rows.append({"time_s":1700000000.0+i*60,"field_time_s":1700000000.0+i*60,"position_m":[-6*6.371e6,0,0],"valid":i<4,"observed":{"bx":i*1e-9,"by":0.0,"bz":0.0},"modeled":{"bx":i*2e-9,"by":0.0,"bz":0.0}})
	return candidate
func run() -> void:
	var event:=Event.new();var c: Dictionary=fixture()
	check(event.load_data(c).is_empty(),"Explicit same-event UTC/SI vectors load")
	var s: Dictionary=event.statistics("bx")
	check(s.n==3 and is_equal_approx(s.bias,2.0) and is_equal_approx(s.mae,2.0) and is_equal_approx(s.rmse,2.160246899469287),"Bias/MAE/RMSE match independently worked 1,2,3 nT errors; flagged row excluded")
	check(event.statistics("b")==s,"Total field uses magnitude of paired mean vectors")
	check(event.statistics("n_m3").n==0,"Unavailable density stays unavailable instead of zero")
	check(event.statistics("bx","baseline").n==s.n,"Prescribed baseline uses identical paired population")
	c.metadata.model.event_id="different-event"
	check(not Event.validate(c).is_empty(),"Different event identities rejected")
	c=fixture();c.rows[0].field_time_s+=10
	check(not Event.validate(c).is_empty(),"Frame mismatch outside declared time tolerance rejected")
	c=fixture();c.metadata.coordinate="SM"
	check(not Event.validate(c).is_empty(),"Unconverted SM cannot be relabeled as GSM")
	var folder: String="user://matched-fixture"
	check(event.export_to(folder).is_empty() and IO.read_json(folder+".json").statistics.b.mhd.n==3,"CSV and provenance JSON export same accepted population")
	IO.write_json("res://docs/validation/matched-event-results.json",{"passed":checks.size()-failed,"failed":failed,"checks":checks,"scope":"New paired-event contract and worked-example statistics only; not observational accuracy or original solver verification"})
	print("VERIFICATION: %d passed, %d failed" % [checks.size()-failed,failed]);quit(0 if failed==0 else 1)
