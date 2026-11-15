extends SceneTree
## Shield-lab UI smoke test: live and fast recording, satellite switch and export through the real scene.
const LabConfig = preload("res://scripts/shield/lab_config.gd")
const Config = preload("res://scripts/model/config.gd")
const Recorder = preload("res://scripts/shield/recorder.gd")
const LabTheme = preload("res://scripts/shield/lab_theme.gd")
var passed := 0
var failed := 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, title: String) -> void:
	if ok: passed += 1
	else: failed += 1; printerr("FAIL: " + title)
func frames(n: int) -> void:
	for i in range(n): await process_frame
## Every visible control must lie inside the lab rectangle (no clipped-away or off-window widgets).
func outside(lab: Control) -> Array:
	var bounds := lab.get_global_rect().grow(1.0)
	var bad: Array = []
	var stack: Array = [lab]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children(): stack.append(child)
		if node is Control and node != lab and node.is_visible_in_tree() and not node is Window:
			var rect: Rect2 = node.get_global_rect()
			if rect.size.x > 0 and rect.size.y > 0 and not bounds.encloses(rect) and not _scrolled(node): bad.append("%s %s %s" % [node.get_class(), node.name, rect])
	return bad

func _scrolled(node: Node) -> bool:
	var parent := node.get_parent()
	while parent != null:
		if parent is ScrollContainer or parent is Tree: return true
		parent = parent.get_parent()
	return false

func run() -> void:
	var lab: Control = (load("res://scenes/shield_lab.tscn") as PackedScene).instantiate()
	root.add_child(lab)
	await frames(3)
	check(lab.runner.sim != null and not lab.runner.frame.is_empty(), "lab starts with one simulation and a published frame")
	var auto_config: Dictionary = lab.runner.sim.config
	var box_now := LabConfig.auto_box(auto_config)
	check(absf(auto_config.domain_halfheight_r - box_now.halfheight_r) < 1e-9 and absf(auto_config.domain_upstream_r - box_now.upstream_r) < 1e-9 and lab.inputs.has("box_halfheight_override_r") and lab.inputs.has("box_tracers_override") and not lab.inputs.has("tracers"), "lab runs the automatic injection box and offers override controls")
	check(not lab.view.layers.has("magnetopause") and not lab.view.layers.has("bubble") and lab.view.layers.has("box"), "view has no boundary layers")
	# item tree: every entry shows its own property editor, keyboard navigation works
	check(lab.nav.items.size() == lab.pages.size() and lab.pages.size() == 8, "tree has one entry per settings page (%d)" % lab.pages.size())
	var editors_ok := true
	for i in range(lab.pages.size()):
		lab.nav.select(i)
		await process_frame
		var visible_pages := 0
		for page in lab.pages: visible_pages += 1 if page.visible else 0
		editors_ok = editors_ok and visible_pages == 1 and lab.pages[i].visible and lab.pages[i].get_global_rect().size.y > 10 and lab.nav.current == i and not String(lab.nav.items[i].sub).is_empty()
	check(editors_ok, "selecting each tree item shows exactly its editor, every entry has a summary line")
	lab.nav.select(0)
	var key_down := InputEventAction.new(); key_down.action = "ui_down"; key_down.pressed = true
	lab.nav._gui_input(key_down)
	await process_frame
	check(lab.nav.current == 1 and lab.pages[1].visible and not lab.pages[0].visible, "Down arrow in the tree moves to the next editor")
	lab.show_section(0)
	check(lab.nav.items[2].sub.contains("쌍극자") and lab.nav.items[2].sub.contains("1e16"), "satellite summary shows geometry, distance and moment (%s)" % lab.nav.items[2].sub)
	lab._moment_input("2.5e16")
	check(absf(lab.config.sat_moment_am2 - 2.5e16) < 1e6 and lab.moment_edit.text == "2.50e16" and lab.nav.items[2].sub.contains("2.5"), "moment field parses 2.5e16 and updates the summary (%s)" % lab.moment_edit.text)
	lab._moment_input("1e16")
	lab.view.focus_all()
	var domain_now := Config.domain(auto_config)
	check(lab.view.size.x <= 0 or ((domain_now.xmax - domain_now.xmin) / auto_config.radius_m * lab.view.pixels_per_r <= lab.view.size.x and 2.0 * domain_now.height / auto_config.radius_m * lab.view.pixels_per_r <= lab.view.size.y), "default framing shows the whole box")
	lab.set_parameter("box_tracers_override", 40)
	lab.set_parameter("box_halfheight_override_r", 20.0)
	lab.reset_simulation()
	check(lab.runner.sim.config.tracers == 40 and lab.runner.sim.config.domain_halfheight_r == 20.0, "changing the box overrides resets the run with the new box")
	lab.reset_box_overrides()
	lab.reset_simulation()
	check(lab.runner.sim.config.tracers == LabConfig.auto_tracers(lab.runner.sim.config), "automatic values come back")
	lab.record_duration.value = 6; lab.record_interval.value = 1.0; lab.record_warmup.value = 0
	lab.runner.speed = 8
	lab.start_recording()
	var guard := 0
	while lab.runner.recorder.row_count() < 3 and guard < 600: await process_frame; guard += 1
	lab._shield_toggled(false)
	check(lab.runner.sim.live_events.size() == 1 and not lab.config.shield_on, "satellite switch works during a live recording")
	while lab.runner.recorder.active() and guard < 3000: await process_frame; guard += 1
	check(lab.runner.recorder.state == "done" and lab.runner.recorder.row_count() == 7 and lab.runner.recorder.events.size() == 1, "live recording finishes by itself with 7 rows and 1 event")
	await frames(40)
	check(lab.charts.size() == 3 and lab.chart_box.get_child_count() == 3, "graph shows the selected channels")
	guard = 0
	while lab.table_row_count() != 7 and guard < 600: await process_frame; guard += 1
	check(lab.table_row_count() == lab.runner.recorder.row_count() and lab.table_row_count() == 7 and lab.table_tree.columns == 4, "table tab has one row per sample and time + 3 channel columns (rows %d)" % lab.table_row_count())
	var last_cell: String = lab.table_tree.get_root().get_child(6).get_text(0)
	check(last_cell == "6.00", "table shows elapsed time with fixed decimals, newest last (%s)" % last_cell)
	lab.set_channels(["active_tracers"])
	await frames(5)
	guard = 0
	while lab.charts.size() != 1 and guard < 600: await process_frame; guard += 1
	check(lab.charts.size() == 1 and lab.chart_box.get_child_count() == 1 and lab.selected_channels() == ["active_tracers"], "channel menu selection rebuilds one chart panel")
	lab.set_channels(Recorder.DEFAULT_CHANNELS)
	guard = 0
	while lab.charts.size() != 3 and guard < 600: await process_frame; guard += 1
	check(lab.charts.size() == 3, "channels back to the default three")
	lab.record_fast.button_pressed = true
	lab.record_duration.value = 20
	lab.start_recording()
	guard = 0
	while lab.runner.recording_busy() and guard < 3000: await process_frame; guard += 1
	check(lab.runner.recorder.state == "done" and lab.runner.recorder.row_count() == 21 and lab.runner.recorder.fast, "fast recording finishes on the worker (rows %d)" % lab.runner.recorder.row_count())
	var result: Dictionary = lab.runner.export_recording()
	check(not result.has("error") and FileAccess.file_exists(result.csv) and FileAccess.file_exists(result.png), "export button path writes files")
	var exported := Image.load_from_file(result.png)
	check(exported != null and lab.dark and exported.get_pixel(3, 3).get_luminance() > 0.9, "PNG export uses the light palette while the UI is dark")
	guard = 0
	while lab.table_row_count() != 21 and guard < 600: await process_frame; guard += 1
	check(lab.table_row_count() == 21, "table follows the fast recording (21 rows)")
	# comparison: load the exported recording twice (copy) plus a bad file
	var copy_path: String = result.json.get_base_dir().path_join("smoke-copy-%d.json" % Time.get_ticks_msec())
	DirAccess.copy_absolute(result.json, copy_path)
	var bad_path: String = result.json.get_base_dir().path_join("smoke-bad-%d.json" % Time.get_ticks_msec())
	var bad_file := FileAccess.open(bad_path, FileAccess.WRITE); bad_file.store_string('{"schema": "nope"}'); bad_file.close()
	var messages: PackedStringArray = lab.load_recordings(PackedStringArray([result.json, copy_path, bad_path, result.json]))
	check(lab.loaded.size() == 2 and messages.size() == 2 and lab.compare_list.get_child_count() == 2, "lab loads two recordings, rejects the bad file and the duplicate (%s)" % " | ".join(messages))
	await frames(40)
	var series_ok: bool = lab.charts.size() == 3
	for key in lab.charts: series_ok = series_ok and lab.charts[key].series.size() == 3 and lab.charts[key].series[0].name == "현재 기록" and lab.charts[key].series[1].color != lab.charts[key].series[2].color
	check(series_ok, "each channel chart holds the current recording plus 2 loaded series")
	var compare_png: String = result.json.get_base_dir().path_join("smoke-compare-%d.png" % Time.get_ticks_msec())
	check(lab.runner.recorder.save_png(compare_png, lab.selected_channels(), lab.loaded).is_empty() and FileAccess.get_file_as_bytes(compare_png).size() > 1000, "PNG export with overlaid series and legend")
	DirAccess.remove_absolute(compare_png)
	lab.remove_loaded(0)
	check(lab.loaded.size() == 1, "remove path removes one loaded recording")
	lab.clear_loaded()
	await frames(40)
	var cleared_ok: bool = lab.loaded.is_empty()
	for key in lab.charts: cleared_ok = cleared_ok and lab.charts[key].series.size() == 1
	check(cleared_ok, "clearing returns to the single current series")
	# comparison without a current recording
	lab.reset_simulation()
	lab.load_recordings(PackedStringArray([result.json, copy_path]))
	await frames(40)
	var alone_ok: bool = lab.loaded.size() == 2 and lab.runner.recorder.row_count() == 0 and lab.charts.size() == 3
	for key in lab.charts: alone_ok = alone_ok and lab.charts[key].series.size() == 2 and lab.charts[key].series[0].points.size() == 21
	check(alone_ok, "comparison works with no current recording (2 series of 21 points)")
	lab.clear_loaded()
	for path in [copy_path, bad_path]: DirAccess.remove_absolute(path)
	# theme toggle and layout at several window sizes
	var dark_font: Color = lab.theme.get_color("font_color", "Label")
	lab.set_dark(false)
	await frames(2)
	check(not lab.dark and lab.theme.get_color("font_color", "Label") != dark_font and lab.theme.get_color("font_color", "Label").get_luminance() < 0.3 and lab.theory_chart._light(), "light theme switches colours and charts follow")
	var light_png: String = result.json.get_base_dir().path_join("smoke-light-%d.png" % Time.get_ticks_msec())
	check(lab.runner.recorder.save_png(light_png, lab.selected_channels(), []).is_empty() and Image.load_from_file(light_png).get_pixel(3, 3).get_luminance() > 0.9, "PNG export is light in the light theme too")
	DirAccess.remove_absolute(light_png)
	lab.set_dark(true)
	await frames(2)
	check(lab.dark and lab.theme.get_color("font_color", "Label") == dark_font and not lab.theory_chart._light(), "dark theme comes back")
	var layout_notes: Array = []
	for window_size in [Vector2i(1100, 700), Vector2i(1500, 920), Vector2i(2200, 1100)]:
		root.size = window_size
		await frames(4)
		for tab_index in range(lab.tabs.get_tab_count()):
			lab.tabs.current_tab = tab_index
			for section in range(lab.pages.size()):
				lab.show_section(section)
				await frames(2)
				layout_notes.append_array(outside(lab).map(func(item): return "%s: %s" % [window_size, item]))
		check(lab.get_global_rect().size.x >= 1100 and lab.get_global_rect().size.y >= 700, "lab fills the %s window (%s)" % [window_size, lab.get_global_rect().size])
	root.size = Vector2i(1500, 920)
	check(layout_notes.is_empty(), "no control outside the window at 1100x700, 1500x920 and 2200x1100 for every tab and editor: " + str(layout_notes.slice(0, 4)))
	lab.tabs.current_tab = 0
	lab.show_section(0)
	# batched particle drawing
	var view = lab.view
	await frames(3)
	var published: int = lab.runner.frame.points.size()
	check(view.batch_count() == published, "batch instance count matches the published particle count after a real draw (%d)" % published)
	var cfg_speed: float = view.config.speed_m_s
	var sizes := [0, 1, 2000, 5, 0, 300, 2000]
	var batch_ok := true
	var epoch := 1e6
	for n in sizes:
		var pts := PackedVector2Array(); var spd := PackedFloat32Array(); var ids := PackedInt32Array()
		for i in range(n):
			pts.append(Vector2(-20.0 + 0.01 * i, sin(i) * 5.0)); spd.append(cfg_speed * (0.8 + 0.4 * float(i % 10) / 10.0)); ids.append(i)
		epoch += 1.0
		view.set_frame({"points": pts, "speeds": spd, "ids": ids, "time_s": epoch})
		batch_ok = batch_ok and view.build_batch() == n and view.batch_count() == n
	check(batch_ok, "view batch matches 0, 1, 2000, 5, 0, 300 and 2000 points")
	await frames(2)
	view.camera_angle = 0.7; view.center = Vector2(-3, 2); view.pixels_per_r = 31.0
	var map_ok := true
	for p in [Vector2.ZERO, Vector2(-12, 3), Vector2(5, -7.5)]: map_ok = map_ok and (view.world_matrix() * p).distance_to(view.world_to_screen(p)) < 1e-3
	check(map_ok, "batched world matrix equals world_to_screen")
	view.focus_all()
	var timings: Array = []
	var pts2000 := PackedVector2Array(); var spd2000 := PackedFloat32Array(); var ids2000 := PackedInt32Array()
	for i in range(2000): pts2000.append(Vector2(-20.0 + 0.01 * i, sin(i) * 5.0)); spd2000.append(cfg_speed * 1.1); ids2000.append(i)
	view.set_frame({"points": pts2000, "speeds": spd2000, "ids": ids2000, "time_s": epoch + 0.5})
	for rep in range(50):
		view.build_batch(); timings.append(view.last_batch_us)
	var started := Time.get_ticks_usec()
	for rep in range(50):
		for i in range(2000): pts2000[i] += Vector2(0.001, 0.0)
		epoch += 1.0
		view.set_frame({"points": pts2000, "speeds": spd2000, "ids": ids2000, "time_s": epoch + 1.0})
	var frame_us := float(Time.get_ticks_usec() - started) / 50.0
	timings.sort()
	print("view batch, 2000 points: dots build median %.2f ms (min %.2f, max %.2f); set_frame incl. trail update and the test's own 2000-point move %.2f ms per frame; headless: draw-call cost / frame rate not measured" % [timings[25] / 1000.0, timings[0] / 1000.0, timings.back() / 1000.0, frame_us / 1000.0])
	for key in ["csv", "json", "png"]: if result.has(key): DirAccess.remove_absolute(result[key])
	lab.queue_free()
	await frames(2)
	print("VERIFICATION: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)
