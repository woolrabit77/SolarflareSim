extends Node
## Opt-in release-path check; production launches never enter this route.
const Job=preload("res://scripts/controller/mhd_job.gd")

func run() -> void:
	var job:=Job.new();add_child(job)
	var folder: String=OS.get_executable_path().get_base_dir()
	var paths_ok: bool=OS.has_feature("template")
	for name in ["BATSRUS.exe","PostIDL.exe","mhd_launcher.exe"]:
		paths_ok=paths_ok and job.executable(name)==folder.path_join("mhd/"+name) and FileAccess.file_exists(job.executable(name))
	var parameter_ok: bool=FileAccess.get_file_as_string("res://assets/research/earth-pressure-pulse.in").contains("#TIMEACCURATE")
	var issue: String=job.start() if paths_ok and parameter_ok else "Packaged files unavailable"
	if issue.is_empty():
		await get_tree().create_timer(0.6).timeout;job.cancel()
		for i in range(200):
			await get_tree().create_timer(0.05).timeout
			if job.state in ["cancelled","failed","complete"]:break
	var ok: bool=paths_ok and parameter_ok and issue.is_empty() and job.state=="cancelled"
	var f:=FileAccess.open(folder.path_join("docs/validation/mhd-packaged-results.json"),FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"passed":ok,"template_paths":paths_ok,"embedded_parameter":parameter_ok,"start_error":issue,"final_state":job.state,"scope":"New release-template path regression only: real bundled calculator starts/cancels from exported EXE. Prior source lifecycle/UI/scientific suites not repeated."},"\t"));f.close()
	else:ok=false
	job.queue_free();await get_tree().process_frame
	get_tree().quit(0 if ok else 1)
