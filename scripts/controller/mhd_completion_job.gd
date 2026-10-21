extends RefCounted
## All heavy output and native-observer comparison work stays off the UI thread.
const Output=preload("res://scripts/model/mhd_output.gd")
const Match=preload("res://scripts/model/mhd_observer_match.gd")
const IO=preload("res://scripts/controller/data_io.gd")
var result: Dictionary={}

func convert(folder: String) -> void:
	if FileAccess.file_exists(folder.path_join("event-job.json")) and not FileAccess.file_exists(folder.path_join("BATSRUS.SUCCESS")):
		result={"error":"실제 사건 해석기가 정상 완료되지 않아 결과를 게시하지 않습니다."};return
	var output:=Output.new();output.convert(folder);result=output.result
	if not result.error.is_empty() or result.dataset.metadata.get("case_kind","")!="observed_event":return
	var comparison: Dictionary=Match.from_folder(folder)
	if not comparison.error.is_empty():result["comparison_error"]=comparison.error;return
	var path: String=folder.path_join("observation-comparison.json")
	var issue: String=IO.write_json(path,comparison.data)
	if not issue.is_empty():result["comparison_error"]=issue
	else:result["comparison_path"]=path
