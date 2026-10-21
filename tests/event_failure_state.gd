extends SceneTree
const Main=preload("res://scripts/ui/immersive_main.gd")
const IO=preload("res://scripts/controller/data_io.gd")
func _initialize() -> void:run.call_deferred()
func run() -> void:
	var shell:=Main.new();root.add_child(shell);await process_frame
	var panel: Control=shell.coupled_panel
	var checks: Array=[]
	# Real failure/cancel notifications reach the UI; no scientific process starts.
	for state in ["failed","cancelled"]:
		panel.driver_event.rows=[{"previous":true}];panel.driver_event.metadata={"previous":true}
		panel.job.case_info={"case_kind":"observed_event"};panel.job.state=state;panel.job.message="expected new-run "+state;panel.job.changed.emit()
		checks.append({"name":"New native "+state+" notification clears old comparison/export state","passed":panel.driver_event.rows.is_empty() and panel.driver_event.metadata.is_empty() and not panel.driver_plot.visible})
	panel.job.state="idle";shell.queue_free();await process_frame
	var failures: int=0
	for check in checks:
		if not check.passed:failures+=1;printerr(check.name)
	IO.write_json("res://docs/validation/event-failure-state.json",{"passed":checks.size()-failures,"failed":failures,"checks":checks,"scope":"New native failure and cancellation signal regressions only; no solver launched and no earlier passing scope rerun"})
	print("EVENT FAILURE STATE: %d passed, %d failed" % [checks.size()-failures,failures]);quit(0 if failures==0 else 1)
