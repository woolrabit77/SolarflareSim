extends SceneTree
## Only the subsequently found sub-microtesla cache key and trajectory palette gap.
const IO=preload("res://scripts/controller/data_io.gd")
var checks: Array=[]
var failures: int=0
func _initialize() -> void:run.call_deferred()
func check(ok: bool,name: String) -> void:
	checks.append({"name":name,"passed":ok})
	if not ok:failures+=1;printerr("FAIL: "+name)
func run() -> void:
	var main: Control=load("res://scenes/main.tscn").instantiate();root.add_child(main);await process_frame
	main.research_panel.open_data("res://assets/research/mhd-case.json")
	main.research_view.high=5e-8;var first: String=main.research_view.style_key()
	main.research_view.high=8e-8
	check(first!=main.research_view.style_key(),"Changing nanotesla bounds invalidates geometry without six-decimal rounding collisions")
	main.set_research_active(false);main.view.field_min_t=2e-9;main.view.field_max_t=8e-8;main.view.overlay.update(main.view)
	var material: ShaderMaterial=main.view.trajectory_overlay.material
	check(material.get_shader_parameter("trajectory_pass")==true and material.get_shader_parameter("field_min_t")==2e-9 and material.get_shader_parameter("field_max_t")==8e-8,"Stored particle histories use the common GPU field formula and SI palette bounds")
	check(material.get_shader_parameter("planet_moment_b")==main.view.overlay.map_material.get_shader_parameter("planet_moment_b") and material.get_shader_parameter("satellite_position")==main.view.overlay.map_material.get_shader_parameter("satellite_position"),"Trajectory color sampling shares the map's actual field and current satellite position")
	main.queue_free();await process_frame
	IO.write_json("res://docs/validation/unified-color-cache-regressions.json",{"passed":checks.size()-failures,"failed":failures,"checks":checks,"scope":"New small-SI cache key and GPU trajectory color contract only; no repeat of the prior successful ten review checks or nineteen unified checks"})
	print("UNIFIED COLOR CACHE: %d passed, %d failed" % [checks.size()-failures,failures]);quit(0 if failures==0 else 1)
