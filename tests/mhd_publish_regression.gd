extends SceneTree
const Dataset=preload("res://scripts/model/research_dataset.gd")
const IO=preload("res://scripts/controller/data_io.gd")
func _initialize() -> void:run.call_deferred()
func run() -> void:
	var fields: Dictionary={}
	for key in Dataset.FIELDS:fields[key]=[1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0] if key in ["n_m3","p_pa"] else [0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0]
	var dataset:=Dataset.new()
	dataset.load_data({"schema":"solar-wind-research/1","kind":"mhd","metadata":{"title":"Numerical UI fixture only","source_url":"fixture","source_sha256":"a".repeat(64),"source_revision":"fixture","coordinate":Dataset.COORDINATE,"units":"SI","time_basis":"simulation_seconds","radius_m":1.0,"limitations":"Publication race fixture, not a physical result"},"axes_m":[[-1.0,1.0],[-1.0,1.0],[-1.0,1.0]],"frames":[{"time_s":0.0,"valid":[true,true,true,true,true,true,true,true],"fields":fields}]})
	var main: Control=load("res://scenes/main.tscn").instantiate();root.add_child(main);await process_frame
	var panel: Control=main.coupled_panel
	panel.compute_revision=main.research_player.revision
	panel.job.completed.emit(dataset,"numerical-fixture")
	var same: bool=main.research_active and main.research_player.dataset==dataset
	main.set_research_active(false)
	panel.job.completed.emit(dataset,"numerical-fixture")
	var preserved: bool=not main.research_active and not panel.open_completed_button.disabled
	panel.open_completed_button.pressed.emit()
	var explicit_open: bool=main.research_active and main.research_player.dataset==dataset
	var checks: Array=[{"name":"Unchanged selection accepts completion","passed":same},{"name":"Changed selection keeps its screen and enables saved result action","passed":preserved},{"name":"User can explicitly open the retained completed result","passed":explicit_open}]
	var failed: int=0
	for c in checks:
		if not c.passed:failed+=1
	IO.write_json("res://docs/validation/mhd-publish-regression.json",{"checks":checks,"passed":checks.size()-failed,"failed":failed,"scope":"Only newly found asynchronous selection overwrite; no real calculation or prior passing suites repeated"})
	main.queue_free();await process_frame
	print("VERIFICATION: %d passed, %d failed" % [checks.size()-failed,failed]);quit(0 if failed==0 else 1)
