extends SceneTree
const IO=preload("res://scripts/controller/data_io.gd")
var checks: Array=[]
var failed: int=0
func _initialize() -> void:run.call_deferred()
func check(ok: bool,title: String) -> void:
	checks.append({"name":title,"passed":ok})
	if not ok:failed+=1;printerr("FAIL: "+title)
func run() -> void:
	var main: Control=load("res://scenes/main.tscn").instantiate();root.add_child(main)
	await process_frame
	main.coupled_panel.open_matched_case()
	var player: RefCounted=main.research_player
	var event: RefCounted=main.coupled_panel.event
	check(player.track.size()==20 and player.probe_label=="MMS1 실제 관측 궤도","Same-event action opens actual MMS1 orbit with explicit observer identity")
	check(Array(player.position_at(event.rows[0].time_s))==event.rows[0].position_m and Array(player.position_at(event.rows[-1].time_s))==event.rows[-1].position_m,"Orbit endpoints equal original colocated comparison positions without extrapolation")
	var base: String=ProjectSettings.globalize_path("user://matched-orbit-"+str(Time.get_ticks_usec()))
	var issue: String=player.export_probe(base)
	var exported: Dictionary=IO.read_json(base+".json")
	var clean: bool=issue.is_empty() and exported.get("excluded_fields",[]).has("jx")
	for r in exported.get("rows",[]):clean=clean and not r.fields.has("jx") and not r.fields.has("jy") and not r.fields.has("jz")
	check(clean,"Derived display current is omitted from exported source-field observations")
	check(main.research_panel.source_label.text.contains(str(player.dataset.metadata.source_hash_scope)),"Selected-index SHA scope is displayed explicitly after review fix")
	IO.write_json("res://docs/validation/matched-orbit-results.json",{"checks":checks,"passed":checks.size()-failed,"failed":failed,"scope":"New actual MMS orbit linkage and identified provenance/derived-current export fixes only. Prior successful comparison statistics and UI suites not repeated."})
	main.queue_free();await process_frame
	print("VERIFICATION: %d passed, %d failed" % [checks.size()-failed,failed]);quit(0 if failed==0 else 1)
