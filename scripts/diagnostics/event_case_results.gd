extends SceneTree
## Explicit offline scientific completion route; never invoked during normal UI.
const Observer=preload("res://scripts/model/mhd_observer_match.gd")
const Completion=preload("res://scripts/controller/mhd_completion_job.gd")
const Event=preload("res://scripts/model/matched_event.gd")
const IO=preload("res://scripts/controller/data_io.gd")
func _initialize() -> void:run.call_deferred()
func run() -> void:
	var observed: String="";var control: String=""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--observed="):observed=argument.trim_prefix("--observed=")
		elif argument.begins_with("--control="):control=argument.trim_prefix("--control=")
	if observed.is_empty() or control.is_empty():push_error("Two completed scientific folders are required");quit(1);return
	var native: Dictionary=Observer.read_completed(control)
	if not native.error.is_empty():push_error(native.error);quit(1);return
	var issue: String=IO.write_json(Observer.CONTROL,native)
	if not issue.is_empty():push_error(issue);quit(1);return
	var result:=Completion.new();result.convert(observed)
	if not result.result.error.is_empty():push_error(result.result.error);quit(1);return
	if not result.result.has("comparison_path"):push_error(result.result.get("comparison_error","Missing native comparison"));quit(1);return
	var dataset: RefCounted=result.result.dataset
	# Packaged data must resolve its definitive orbit away from the creator's disk.
	dataset.data.metadata.observer_track_path="res://assets/research/event-mms1-trajectory.json"
	issue=IO.write_json("res://assets/research/earth-event-20230424.json",dataset.data)
	if not issue.is_empty():push_error(issue);quit(1);return
	var comparison:=Event.new();issue=comparison.load_path(result.result.comparison_path)
	if not issue.is_empty():push_error(issue);quit(1);return
	issue=IO.write_json("res://assets/research/event-comparison-20230424.json",comparison.data)
	if not issue.is_empty():push_error(issue);quit(1);return
	var statistics: Dictionary={}
	for metric in ["b","bx","by","bz"]:statistics[metric]={"observed_driver":comparison.statistics(metric),"constant_driver":comparison.statistics(metric,"baseline")}
	var summary: Dictionary={"schema":"solar-wind-event-science/1","completed":true,"observed_job":observed,"control_job":control,"model_utc_s":Array(dataset.times),"frames":dataset.times.size(),"shape":[dataset.shape.x,dataset.shape.y,dataset.shape.z],"statistics":statistics,"source_metadata":comparison.metadata,"data_sha256":FileAccess.get_sha256("res://assets/research/earth-event-20230424.json"),"comparison_sha256":FileAccess.get_sha256("res://assets/research/event-comparison-20230424.json"),"scope":"Actual new paired physical MHD executions and native moving-observer magnetic comparison; not a repeated old validation suite or grid/initialization convergence certification"}
	IO.write_json("res://docs/validation/event-mhd-science.json",summary)
	print(JSON.stringify({"completed":true,"frames":dataset.times.size(),"statistics":statistics}));quit()
