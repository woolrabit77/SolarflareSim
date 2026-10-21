extends SceneTree
const IO=preload("res://scripts/controller/data_io.gd")
func _initialize() -> void:run.call_deferred()
func run() -> void:
	var main: Control=load("res://scenes/main.tscn").instantiate();root.add_child(main);await process_frame
	main.set_particles_enabled(false)
	var before: float=main.view.display_time()
	main.sim.running=true;main.view.advance_preview(1.0);main.sim.running=false
	main.view.wind_paths.update_paths(main.view,0.0)
	var checks: Array=[{"name":"Disabling integration preserves the selected physical result clock","passed":main.view.display_time()==before},{"name":"Disabling integration never substitutes the obstacle-only approximate flow","passed":not main.view.wind_paths.visible}]
	var passed: int=0
	for item in checks:
		if item.passed:passed+=1
	IO.write_json("res://docs/validation/approximate-flow-regression.json",{"passed":passed,"failed":checks.size()-passed,"checks":checks,"scope":"New reported approximate-flow substitution and separate-clock regression; previous successful suites not rerun"})
	print("APPROXIMATE FLOW: %d passed, %d failed" % [passed,checks.size()-passed])
	main.queue_free();await process_frame;quit(0 if passed==checks.size() else 1)
