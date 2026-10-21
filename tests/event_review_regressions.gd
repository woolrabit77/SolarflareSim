extends SceneTree
const Main=preload("res://scripts/ui/immersive_main.gd")
const Observer=preload("res://scripts/model/mhd_observer_match.gd")
const Dataset=preload("res://scripts/model/research_dataset.gd")
const IO=preload("res://scripts/controller/data_io.gd")
var checks: Array=[]
var failed: int=0
func _initialize() -> void:run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks.append({"name":label,"passed":ok})
	if not ok:failed+=1;printerr("FAIL: "+label)
func fixture(title: String) -> Dictionary:
	var fields: Dictionary={}
	for key in Dataset.FIELDS:fields[key]=[1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0]
	return {"schema":"solar-wind-research/1","kind":"mhd","metadata":{"title":title,"source_url":"fixture","source_sha256":"a".repeat(64),"source_revision":"fixture","coordinate":Dataset.COORDINATE,"units":"SI","time_basis":"UTC","radius_m":6378000.0,"limitations":"Tiny independent UI fixture"},"axes_m":[[-1,1],[-1,1],[-1,1]],"frames":[{"time_s":1682329200,"valid":[true,true,true,true,true,true,true,true],"fields":fields}]}
func run() -> void:
	var base: String="res://.runtime/mhd-jobs/event-20230424-"
	var observed: String=FileAccess.get_file_as_string(base+"observed-20261019-r3/PARAM.in")
	var control: String=FileAccess.get_file_as_string(base+"constant-20261019-r3/PARAM.in")
	var key: String=Observer.conditions_hash(observed,"same-orbit")
	check(key==Observer.conditions_hash(control,"same-orbit"),"Actual paired parameters differ only in upstream forcing")
	check(key!=Observer.conditions_hash(control.replace("0.2\t\tCflExpl","0.6\t\tCflExpl"),"same-orbit") and key!=Observer.conditions_hash(control,"different-orbit"),"Actual numeric settings and orbit enter the comparison condition fingerprint")
	var shell:=Main.new();root.add_child(shell);await process_frame
	var panel: Control=shell.coupled_panel
	check(panel.case_options.selected==0 and panel.observed_case.issue.is_empty() and not panel.start_button.disabled,"Real application loads audited observed input as its default new calculation")
	panel.driver_event.rows=[{"fixture":true}];panel.driver_event.metadata={"stale":true}
	panel.clear_event_comparison("expected failure")
	check(panel.driver_event.rows.is_empty() and panel.driver_event.metadata.is_empty() and not panel.driver_plot.visible,"Failed new comparison clears previous statistics and export data")
	var first: String="res://.runtime/event-ui-first.json";var last: String="res://.runtime/event-ui-last.json"
	IO.write_json(first,fixture("first"));IO.write_json(last,fixture("last"))
	panel.queue_saved(first);panel.queue_saved(last)
	for i in range(180):
		await process_frame
		if panel.load_task<0:break
	check(panel.load_task<0 and shell.research_player.dataset.metadata.title=="last","Rapid source changes publish the last requested background dataset")
	panel.queue_saved(first);panel.queue_saved(last);shell.research_player.revision+=1
	for i in range(180):
		await process_frame
		if panel.load_task<0:break
	check(panel.load_task<0 and shell.research_player.dataset.metadata.title=="last","Leaving a queued load prevents stale publication over a newer user choice")
	shell.queue_free();await process_frame
	IO.write_json("res://docs/validation/event-review-regressions.json",{"passed":checks.size()-failed,"failed":failed,"checks":checks,"scope":"New comparison-state, numerical-condition fingerprint and rapid background-source regressions only; earlier successful event prep/observer/unified scopes not rerun"})
	print("EVENT REVIEW: %d passed, %d failed" % [checks.size()-failed,failed]);quit(0 if failed==0 else 1)
