extends SceneTree
const IO=preload("res://scripts/controller/data_io.gd")
var checks: Array=[]
var failed: int=0
func _initialize() -> void:run.call_deferred()
func check(ok: bool,title: String) -> void:
	checks.append({"name":title,"passed":ok})
	if not ok:failed+=1;printerr("FAIL: "+title)
func run() -> void:
	var ui: Control=load("res://scenes/main.tscn").instantiate()
	root.add_child(ui)
	await process_frame;await process_frame
	ui.set_process(false)
	ui.toggle_popup(ui.settings_window)
	await process_frame
	var event:=InputEventKey.new();event.keycode=KEY_SPACE;event.pressed=true
	ui._input(event)
	check(ui.sim.running and ui.settings_window.visible,"Space starts playback while settings remain open")
	ui._input(event)
	check(not ui.sim.running and ui.settings_window.visible,"Space pauses without closing settings")
	ui.settings_window.window_input.emit(event)
	check(ui.sim.running,"Focused settings Window routes playback shortcut")
	ui.settings_play.pressed.emit()
	check(not ui.sim.running,"Pinned popup button pauses playback")
	ui.settings_play.pressed.emit()
	check(ui.sim.running and ui.settings_window.visible,"Pinned popup button resumes with panel open")
	ui.sync_lock()
	check(ui.live_distance.editable and ui.distance_slider.editable,"Live satellite controls remain available during playback")
	check(not ui.inputs.speed_m_s.spin.editable,"Initial wind conditions stay locked during playback")
	ui.pause_playback()
	ui.sync_lock()
	var input: LineEdit=ui.rate_input.get_line_edit()
	input.grab_focus()
	ui.settings_window.window_input.emit(event)
	check(not ui.sim.running,"Typing in a focused numeric field does not start playback")
	input.release_focus()
	ui.category_options.select(3)
	ui.category_options.item_selected.emit(3)
	await process_frame;await process_frame
	ui.refresh_settings_transport()
	check(ui.settings_apply.visible,"Apply/reset is visible for staged satellite settings")
	check(ui.settings_scroll.size.y>200 and ui.settings_play.get_global_rect().end.y<ui.settings_scroll.get_global_rect().position.y,"Playback header stays above scrolling settings")
	for dimensions in [Vector2(1100,700),Vector2(1920,1080)]:
		var rect: Rect2i=ui.popup_bounds(dimensions,dimensions.y-90)
		check(rect.position.x>=dimensions.x*0.55 and rect.end.x<=dimensions.x-12 and rect.end.y<dimensions.y-90,"Right popup leaves scene and bottom transport clear at %dx%d" % [dimensions.x,dimensions.y])
	ui.research_panel.open_data("res://assets/research/omni-event.json")
	ui.settings_play.pressed.emit()
	check(ui.research_player.running and ui.settings_window.visible,"Pinned playback also controls actual observation replay")
	ui.settings_window.window_input.emit(event)
	check(not ui.research_player.running,"Popup shortcut pauses research replay")
	if DisplayServer.get_name()!="headless":
		ui.set_research_active(false)
		ui.category_options.select(0);ui.parameter_tabs.current_tab=0
		ui.play()
		for i in range(20):await process_frame
		root.get_texture().get_image().save_png("res://docs/validation/popup-playback.png")
		root.size=Vector2i(1100,700)
		for i in range(8):await process_frame
		ui.layout_popup(ui.settings_window)
		root.get_texture().get_image().save_png("res://docs/validation/popup-playback-small.png")
		print("LAYOUT ",ui.size," window=",root.size," popup=",ui.settings_window.position," ",ui.settings_window.size," bottom=",ui.bottom_panel.get_global_rect())
	ui.queue_free();await process_frame
	IO.write_json("res://docs/validation/popup-playback-results.json",{"checks":checks,"passed":checks.size()-failed,"failed":failed,"scope":"Changed settings playback and layout only; old successful suites not rerun"})
	print("VERIFICATION: %d passed, %d failed" % [checks.size()-failed,failed]);quit(0 if failed==0 else 1)
