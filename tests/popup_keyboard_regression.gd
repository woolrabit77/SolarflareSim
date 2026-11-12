extends SceneTree
const IO=preload("res://scripts/controller/data_io.gd")
var checks: Array=[]
var failed: int=0
func _initialize() -> void:run.call_deferred()
func check(ok: bool,title: String) -> void:
	checks.append({"name":title,"passed":ok})
	if not ok:failed+=1;printerr("FAIL: "+title)
func space() -> void:
	var down:=InputEventKey.new();down.keycode=KEY_SPACE;down.pressed=true
	Input.parse_input_event(down)
	await process_frame
	var up:=InputEventKey.new();up.keycode=KEY_SPACE;up.pressed=false
	Input.parse_input_event(up)
	await process_frame
func run() -> void:
	var ui: Control=load("res://scenes/main.tscn").instantiate()
	root.add_child(ui);await process_frame;await process_frame
	ui.set_process(false)
	ui.toggle_popup(ui.settings_window)
	ui.settings_window.grab_focus()
	ui.settings_play.grab_focus()
	await space()
	check(ui.sim.running,"Actual Space down/up activates focused popup playback exactly once")
	await space()
	check(not ui.sim.running,"Focused popup playback pauses exactly once")
	ui.parameter_tabs.current_tab=3;ui.category_options.select(3)
	await process_frame
	ui.live_enabled.grab_focus()
	var before: bool=ui.live_enabled.button_pressed
	await space()
	check(ui.live_enabled.button_pressed!=before and not ui.sim.running,"Focused satellite checkbox toggles without starting playback")
	ui.parameter_tabs.current_tab=0;ui.category_options.select(0)
	ui.pending.source_mode="Local boundary";ui.pending.tracers=16
	ui.apply_settings()
	ui.set_process(true);ui.play()
	for i in range(90):await process_frame
	ui.refresh_settings_transport()
	# Environment limit: the headless dummy renderer has no viewport texture; capture only when rendering.
	if DisplayServer.get_name()!="headless":root.get_texture().get_image().save_png("res://docs/validation/popup-playback.png")
	check(ui.sim.running and ui.sim.engine.time_s>0 and ui.settings_window.visible,"Settings stay open during advancing precise simulation")
	root.size=Vector2i(1100,700)
	for i in range(8):await process_frame
	ui.layout_popup(ui.settings_window)
	await process_frame
	if DisplayServer.get_name()!="headless":root.get_texture().get_image().save_png("res://docs/validation/popup-playback-small.png")
	ui.pause_playback();ui.queue_free();await process_frame
	IO.write_json("res://docs/validation/popup-keyboard-regression-results.json",{"checks":checks,"passed":checks.size()-failed,"failed":failed,"scope":"New review-discovered native Window/GUI keyboard interaction; previous 14 successful checks not repeated. Render capture uses 16-tracer local-boundary fixture, not a performance benchmark."})
	print("VERIFICATION: %d passed, %d failed" % [checks.size()-failed,failed]);quit(0 if failed==0 else 1)
