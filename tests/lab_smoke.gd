extends SceneTree
## Shield-lab UI smoke test: live and fast recording, satellite switch and export through the real scene.
const LabConfig = preload("res://scripts/shield/lab_config.gd")
const Config = preload("res://scripts/model/config.gd")
const Recorder = preload("res://scripts/shield/recorder.gd")
const LabTheme = preload("res://scripts/shield/lab_theme.gd")
const Prefs = preload("res://scripts/shield/prefs.gd")
const IO = preload("res://scripts/controller/data_io.gd")
const UndoStack = preload("res://scripts/shield/undo_stack.gd")
const ChannelDocs = preload("res://scripts/shield/channel_docs.gd")
const LabelLayout = preload("res://scripts/shield/label_layout.gd")
const Lang = preload("res://scripts/shield/lang.gd")
const Chart = preload("res://scripts/shield/chart.gd")
const Experiments = preload("res://scripts/shield/experiments.gd")
const LAB_SCENE := "res://scenes/shield_lab.tscn"
var passed := 0
var failed := 0
var prefs_file := ""
func _initialize() -> void:
	# The tests never touch the real user preferences.
	prefs_file = ProjectSettings.globalize_path("user://").path_join("lab-smoke-prefs-%d.json" % Time.get_ticks_msec())
	Prefs.path_override = prefs_file
	run.call_deferred()
func check(ok: bool, title: String) -> void:
	if ok: passed += 1
	else: failed += 1; printerr("FAIL: " + title)
func frames(n: int) -> void:
	for i in range(n): await process_frame
## Every visible control must lie inside the window (in UI pixels): no clipped-away or off-window widgets.
func outside(lab: Control) -> Array:
	var bounds := Rect2(Vector2.ZERO, Vector2(root.size) / root.content_scale_factor).grow(1.0)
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
	var summary_root: TreeItem = lab.summary_tree.get_root()
	check(lab.summary_rows().size() == 3 and summary_root.get_child_count() == 3 and lab.summary_head.text.contains("결과 요약") and summary_root.get_child(0).get_text(1) in ["신뢰 가능", "참고용", "표본 부족", "해당 없음", "도달 없음"] and summary_root.get_child(0).get_text(0) == Recorder.channel(lab.selected_channels()[0]).label, "the table tab shows a result summary with a verdict for every selected channel")
	lab.set_channels(["active_tracers"])
	await frames(5)
	guard = 0
	while lab.charts.size() != 1 and guard < 600: await process_frame; guard += 1
	check(lab.charts.size() == 1 and lab.chart_box.get_child_count() == 1 and lab.selected_channels() == ["active_tracers"], "channel menu selection rebuilds one chart panel")
	lab.set_channels(Recorder.DEFAULT_CHANNELS)
	guard = 0
	while lab.charts.size() != 3 and guard < 600: await process_frame; guard += 1
	check(lab.charts.size() == 3, "channels back to the default three")
	check(lab.export_pending, "a finished recording counts as not exported yet")
	lab.auto_answers = ["cancel"]
	lab.record_fast.button_pressed = true
	lab.record_duration.value = 20
	lab.start_recording()
	check(not lab.runner.recording_busy() and lab.asked_log.size() == 1 and lab.runner.recorder.row_count() == 7, "starting a new recording asks first and cancel keeps the old recording")
	lab.auto_answers = ["discard"]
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
		check(lab.get_global_rect().size.x >= root.size.x / root.content_scale_factor - 1.0 and lab.get_global_rect().size.y >= root.size.y / root.content_scale_factor - 1.0, "lab fills the %s window (%s)" % [window_size, lab.get_global_rect().size])
	root.size = Vector2i(1500, 920)
	check(layout_notes.is_empty(), "no control outside the window at 1100x700, 1500x920 and 2200x1100 for every tab and editor: " + str(layout_notes.slice(0, 4)))
	# --- settings panel: folded, to the right, the map keeps room
	await frames(2)
	check(lab.view_box.size.y >= 0.44 * lab.centre_split.size.y, "the map keeps at least 45 %% of the height below which the settings scroll (%s of %s)" % [lab.view_box.size.y, lab.centre_split.size.y])
	lab.set_editor_folded(true)
	await frames(3)
	check(not lab.editor_scroll.visible and lab.editor_panel.size.y < 60.0 and lab.editor_fold_button.text == "펼치기", "folding leaves only the bar of the settings panel (%s)" % lab.editor_panel.size)
	lab.show_section(2)
	await frames(2)
	check(not lab.editor_folded and lab.editor_scroll.visible, "choosing a section unfolds the settings panel")
	lab.set_editor_side(true)
	await frames(3)
	check(not lab.centre_split.vertical and lab.editor_panel.size.x >= 330.0 and lab.view_box.size.y > 400.0 and lab.collect_prefs().editor.side, "the settings panel can sit right of the map at full height (%s)" % lab.view_box.size)
	var side_prefs: Dictionary = Prefs.sanitize(JSON.parse_string(JSON.stringify(lab.collect_prefs())))
	check(side_prefs.editor.side and not side_prefs.editor.folded, "the placement of the settings panel is a preference")
	lab.set_editor_side(false)
	await frames(2)
	check(lab.centre_split.vertical, "and back below the map")
	check(String(lab.inputs.radius_m.get_meta("row").get_child(0).text).ends_with("⟲") and not String(lab.inputs.sat_distance_m.get_meta("row").get_child(0).text).ends_with("⟲") and lab.editor_lock.text.contains("⟲"), "rows that restart the run carry ⟲, live ones (satellite distance) do not, and the bar explains it")
	check(lab._short_label("근접 영역 B · 밀도 비 · 이동평균").ends_with("이동평균") and lab._short_label("상류 기준 플럭스 · 구간 · 이동평균").ends_with("구간 · 이동평균") and lab._short_label("상류 기준 플럭스 · 누적 평균").ends_with("누적 평균"), "chip names keep the suffix that tells the variants apart")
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
	await run_features()
	DirAccess.remove_absolute(prefs_file)
	print("VERIFICATION: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)


# ---------- new UI behaviour ----------

func new_lab() -> Control:
	var lab: Control = (load(LAB_SCENE) as PackedScene).instantiate()
	root.add_child(lab)
	return lab

func free_lab(lab: Control) -> void:
	lab.queue_free()
	await frames(2)

func key_event(text: String) -> InputEventKey:
	var parsed := Commands.parse_shortcut(text)
	var event := InputEventKey.new()
	event.pressed = true; event.keycode = parsed.code; event.physical_keycode = parsed.code
	event.ctrl_pressed = parsed.ctrl; event.shift_pressed = parsed.shift; event.alt_pressed = parsed.alt
	return event

const Commands = preload("res://scripts/shield/commands.gd")

func rect_ids_overlap(rects: Array) -> Array:
	var clashes: Array = []
	for i in range(rects.size()):
		for j in range(i + 1, rects.size()):
			if rects[i].rect.intersects(rects[j].rect): clashes.append("%s x %s" % [rects[i].id, rects[j].id])
	return clashes

func run_features() -> void:
	DirAccess.remove_absolute(prefs_file)
	# --- preferences: round trip, corrupt and partly invalid files, atomic save, failure never raises
	var lab := new_lab()
	await frames(3)
	check(Prefs.path() == prefs_file and not FileAccess.file_exists(prefs_file), "tests use their own preferences file")
	lab.set_dark(false)
	lab.set_channels(["active_tracers", "impacts"])
	lab.set_include_all_channels(true)
	lab._layer_checks.grid.button_pressed = false
	lab.set_parameter("speed_m_s", 5.5e5)
	lab.record_duration.value = 90; lab.record_interval.value = 2.0; lab.record_warmup.value = 30; lab.record_fast.button_pressed = true
	lab.show_section(3)
	lab.tabs.current_tab = 2
	lab.set_ui_scale(1.25)
	lab.outer_split.split_offset = 36
	lab.settings_path.text = prefs_file.get_base_dir().path_join("smoke-settings.json")
	lab.set_export_dir(prefs_file.get_base_dir())
	check(lab.save_prefs().is_empty() and FileAccess.file_exists(prefs_file) and not FileAccess.file_exists(prefs_file + ".tmp"), "preferences are written atomically (no temp file left)")
	check(lab.save_prefs().is_empty(), "preferences can be overwritten")
	await free_lab(lab)
	lab = new_lab()
	await frames(3)
	check(not lab.dark and lab.theme.get_color("font_color", "Label").get_luminance() < 0.3, "theme is restored")
	check(lab.selected_channels() == ["impacts", "active_tracers"] or lab.selected_channels() == ["active_tracers", "impacts"], "selected channels are restored (%s)" % str(lab.selected_channels()))
	check(not lab.view.layers.grid and lab.view.layers.map and not lab._layer_checks.grid.button_pressed, "layer toggles are restored")
	check(lab.include_all_channels and lab.export_all_check.button_pressed and lab.export_all_files.button_pressed, "the 'all channels' export choice is restored")
	lab.set_include_all_channels(false)
	check(not lab.export_all_check.button_pressed and not lab.export_all_files.button_pressed, "both 'all channels' check boxes follow the choice")
	check(lab.config.speed_m_s == 5.5e5 and lab.runner.sim.config.speed_m_s == 5.5e5, "the last configuration is restored and used by the run")
	check(lab.record_duration.value == 90 and lab.record_interval.value == 2.0 and lab.record_warmup.value == 30 and lab.record_fast.button_pressed, "recorder settings are restored")
	check(lab.nav.current == 3 and lab.pages[3].visible and lab.tabs.current_tab == 2, "selected tree item and result tab are restored")
	check(lab.ui_scale_request == 1.25 and lab.outer_split.split_offset == 36 and lab.export_dir == prefs_file.get_base_dir(), "UI scale, splitter position and export folder are restored")
	check(lab.settings_path.text.ends_with("smoke-settings.json") and lab.dirty, "settings path and the unsaved flag are restored")
	await free_lab(lab)
	# corrupt file
	var corrupt := FileAccess.open(prefs_file, FileAccess.WRITE); corrupt.store_string("{not json at all"); corrupt.close()
	lab = new_lab()
	await frames(3)
	check(lab.dark and lab.config.speed_m_s == lab.default_config().speed_m_s and lab.banner.visible and not lab._startup_notes.is_empty(), "a corrupt preferences file gives the defaults and a visible note")
	await free_lab(lab)
	# partly invalid: wrong types are ignored per field, an invalid configuration falls back with a message
	var mixed := FileAccess.open(prefs_file, FileAccess.WRITE)
	mixed.store_string(JSON.stringify({"version": 1, "dark": "yes", "ui_scale": "big", "nav": 4, "splits": {"outer": "x", "main": 12}, "layers": {"grid": false, "map": 3}, "recorder": {"duration": -5, "interval": 2.5}, "config": {"speed_m_s": "fast", "radius_m": 1e-3}, "future_field": [1, 2]}))
	mixed.close()
	lab = new_lab()
	await frames(3)
	check(lab.dark and lab.ui_scale_request == 0.0 and lab.nav.current == 4 and lab.main_split.split_offset == 12 and lab.outer_split.split_offset == 0, "invalid preference fields fall back one by one")
	check(not lab.view.layers.grid and lab.view.layers.map and lab.record_interval.value == 2.5 and lab.record_duration.value >= 0.5, "valid fields next to invalid ones are kept")
	check(lab.config.radius_m == lab.default_config().radius_m and lab.banner.visible and lab.message_label.text.contains("저장된 구성"), "an invalid stored configuration falls back to the defaults with a message (%s)" % lab.message_label.text)
	await free_lab(lab)
	var real_override := Prefs.path_override
	var blocked_dir := prefs_file.get_base_dir().path_join("smoke-blocked-%d" % Time.get_ticks_msec())
	DirAccess.make_dir_recursive_absolute(blocked_dir)
	Prefs.path_override = blocked_dir # a directory in place of the file: the final rename cannot succeed
	var save_error := Prefs.save(Prefs.defaults())
	DirAccess.remove_absolute(blocked_dir); DirAccess.remove_absolute(blocked_dir + ".tmp")
	Prefs.path_override = real_override
	check(not save_error.is_empty(), "a preferences write failure is returned as text (%s)" % save_error)
	DirAccess.remove_absolute(prefs_file)

	# --- commands
	lab = new_lab()
	await frames(3)
	var commands_ok := true
	var clashes: Array = []
	var seen := {}
	for id in lab.commands.order:
		var item: Dictionary = lab.commands.items[id]
		commands_ok = commands_ok and not String(item.label).is_empty() and item.action is Callable and not item.action.is_null()
		if not item.shortcut.is_empty():
			commands_ok = commands_ok and not item.keys.is_empty()
			for key in item.keys:
				var signature := "%d/%s/%s/%s" % [key.code, key.ctrl, key.shift, key.alt]
				if seen.has(signature): clashes.append("%s = %s" % [id, seen[signature]])
				seen[signature] = id
	check(commands_ok and clashes.is_empty(), "every command has a label and an action, shortcuts are unique %s" % str(clashes))
	var expected := {"Space": "run", "Ctrl+R": "reset", "S": "satellite", "R": "record", "Ctrl+S": "save", "Ctrl+O": "load", "Ctrl+E": "export", "F": "fit", "T": "theme", "Ctrl+1": "nav1", "Ctrl+8": "nav8", "Ctrl+Tab": "next_tab", "F1": "help", "Esc": "cancel", "Ctrl+Z": "undo", "Ctrl+Y": "redo"}
	var map_ok := true
	for text in expected: map_ok = map_ok and lab.commands.match_event(key_event(text)) == expected[text]
	check(map_ok and lab.commands.match_event(key_event("Ctrl+Shift+Z")) == "redo", "the documented shortcuts map to their commands")
	check(not lab.commands.items.has("step") and lab.get("step_button") == null and lab.commands.match_event(key_event(".")) == "", "the single-step command, its shortcut and its button are gone")
	check(lab.commands.tip("run").contains("Space") and lab.play_button.tooltip_text.contains("Space") and lab.undo_button.tooltip_text.contains("Ctrl+Z"), "labels and tooltips show the shortcut automatically")
	var before_shield: bool = lab.config.shield_on
	lab.settings_path.grab_focus()
	await process_frame
	Input.parse_input_event(key_event("S"))
	await frames(2)
	check(lab.config.shield_on == before_shield, "a shortcut does not fire while a text field has focus")
	lab.settings_path.release_focus()
	await process_frame
	Input.parse_input_event(key_event("S"))
	await frames(2)
	check(lab.config.shield_on != before_shield, "the same shortcut fires without a focused text field (S toggles the satellite)")
	lab.commands.run("satellite")
	Input.parse_input_event(key_event("Ctrl+2"))
	await frames(2)
	check(lab.nav.current == 1, "Ctrl+2 selects the second tree item")
	var tab_before: int = lab.tabs.current_tab
	lab.commands.run("next_tab")
	check(lab.tabs.current_tab == (tab_before + 1) % lab.tabs.get_tab_count(), "Ctrl+Tab cycles the result tabs")
	lab.show_help()
	await frames(2)
	check(lab.help_dialog.visible and lab.help_dialog.tabs.get_tab_count() == 4 and lab.help_dialog.shortcut_text.text.contains("Ctrl+Z") and lab.help_dialog.about_text.text.contains("Godot"), "help dialog lists the shortcuts and the About section")
	check(ChannelDocs.missing().is_empty() and lab.help_dialog.licence_string().contains("Godot Engine"), "every channel has a description and the licence text exists")
	lab.help_dialog.hide()
	# --- undo / redo
	await frames(2)
	lab.undo.clear()
	var speed_spin: SpinBox = lab.inputs.speed_m_s
	var start_speed: float = lab.config.speed_m_s
	speed_spin.value = 410; speed_spin.value = 420; speed_spin.value = 430
	check(lab.undo.undo_list.size() == 1 and absf(lab.config.speed_m_s - 430e3) < 1.0, "a quick series of slider edits is one undo step (%d)" % lab.undo.undo_list.size())
	lab.undo_edit()
	check(lab.config.speed_m_s == start_speed and lab.undo.can_redo(), "undo restores the value before the whole drag")
	lab.redo_edit()
	check(absf(lab.config.speed_m_s - 430e3) < 1.0 and not lab.undo.can_redo(), "redo applies it again")
	lab.geometry_option.select(1); lab.geometry_option.item_selected.emit(1)
	check(lab.config.geometry == "Toroidal" and lab.undo.undo_list.size() == 2, "a dropdown edit is its own step")
	lab.undo_edit()
	check(lab.config.geometry == "Dipole" and lab.geometry_option.selected == 0, "undo of a dropdown edit also moves the dropdown")
	lab._slider_dragging = true
	speed_spin.value = 500
	lab._edit_ms -= 5000
	speed_spin.value = 510
	lab._slider_dragging = false
	check(lab.undo.undo_list.size() == 2, "edits during one slider drag merge even when they are slow (%d)" % lab.undo.undo_list.size())
	for i in range(130):
		lab.undo.push("x", "k%d" % i, {"a": i}, {"a": i + 1})
	check(lab.undo.undo_list.size() == UndoStack.LIMIT, "the undo history is limited to %d steps" % UndoStack.LIMIT)
	lab.undo.clear()
	speed_spin.value = 350
	lab.runner.speed = 1
	lab.record_duration.value = 60; lab.record_interval.value = 1; lab.record_warmup.value = 0; lab.record_fast.button_pressed = false
	lab.start_recording()
	await frames(2)
	check(lab.runner.recording_busy() and not lab.can_undo() and not lab.commands.is_enabled("undo"), "undo is disabled while recording")
	lab.stop_recording_now()
	await frames(2)
	check(lab.can_undo(), "undo is available again after the recording")
	lab.reset_simulation()
	lab.request_reset_group("wind")
	check(lab.config.speed_m_s == lab.default_config().speed_m_s and lab.undo.can_undo(), "a group reset returns that group to the defaults and can be undone")
	lab.auto_answers = ["cancel"]
	await lab.request_reset_all()
	check(lab.undo.can_undo() and lab.asked_log.back().title.contains("기본값"), "resetting everything asks first and cancel keeps the settings and the undo history")
	lab.auto_answers = ["reset", "discard", "discard"]
	await lab.request_reset_all()
	check(lab.asked_log.size() <= 5 and not lab.undo.can_undo() and not lab.undo.can_redo(), "undo history is cleared by the reset to defaults")
	# --- unsaved changes, dialogs
	lab.auto_answers.clear()
	await lab.request_reset()
	var saved_path: String = prefs_file.get_base_dir().path_join("smoke-settings-save.json")
	lab.settings_path.text = saved_path
	lab.save_settings()
	check(not lab.dirty and not lab.get_window().title.contains("●") and not String(lab.nav.items[7].sub).contains("변경됨"), "saving clears the unsaved flag in title and tree")
	lab.set_parameter("sat_radius_m", 2.0e5)
	check(lab.dirty and lab.get_window().title.contains("●") and String(lab.nav.items[7].sub).contains("변경됨") and lab.nav.items[7].mark, "an edit sets the unsaved flag in title and tree")
	lab.undo_edit()
	check(not lab.dirty, "undoing back to the saved state clears the flag")
	lab.set_parameter("sat_radius_m", 2.0e5)
	lab.auto_answers = ["cancel"]
	await lab.load_settings()
	check(lab.dirty and lab.config.sat_radius_m == 2.0e5, "load asks first and cancel keeps the unsaved configuration")
	lab.auto_answers = ["discard"]
	await lab.load_settings()
	check(not lab.dirty and lab.config.sat_radius_m == 1e5, "load with discard replaces the configuration (%s)" % str(lab.config.sat_radius_m))
	lab.set_parameter("sat_radius_m", 2.0e5)
	var quit_state := [false]
	lab.quit_action = func(): quit_state[0] = true
	lab.auto_answers = ["cancel"]
	await lab.request_quit()
	check(not quit_state[0] and lab.asked_log.back().title.contains("저장하지 않은"), "quit with unsaved changes asks and cancel stays")
	lab.auto_answers = ["save"]
	await lab.request_quit()
	check(quit_state[0] and not lab.dirty and FileAccess.file_exists(prefs_file), "quit with save writes the settings, the preferences and quits")
	lab._closing = false
	# unexported recording
	lab.record_duration.value = 6; lab.record_interval.value = 1.0; lab.record_warmup.value = 0; lab.record_fast.button_pressed = true
	lab.start_recording()
	var guard := 0
	while lab.runner.recording_busy() and guard < 3000: await process_frame; guard += 1
	await frames(3)
	check(lab.export_pending and lab.runner.recorder.row_count() == 7, "a finished recording is pending export")
	var loaded_before: int = lab.loaded.size()
	lab.pin_current_recording()
	check(lab.loaded.size() == loaded_before + 1 and lab.loaded.back().get("pinned", false) and lab.loaded.back().rows.size() == 7 and lab._is_pinned() and lab.pin_button.disabled, "the current recording can be pinned for comparison without a file")
	check(await lab._guard_recording("기록 시작"), "a pinned recording is not lost by the next recording, so nothing is asked")
	lab.remove_loaded(lab.loaded.size() - 1)
	check(not lab._is_pinned(), "removing the pinned recording unpins it")
	lab.auto_answers = ["cancel"]
	await lab.request_reset()
	check(lab.runner.recorder.row_count() == 7 and lab.export_pending, "reset asks first; cancel keeps the recording")
	# --- export: progress, folder, failure banner
	var export_folder: String = prefs_file.get_base_dir().path_join("smoke-export-%d" % Time.get_ticks_msec())
	DirAccess.make_dir_recursive_absolute(export_folder)
	lab.set_export_dir(export_folder)
	await lab.export_results()
	var written: Array = []
	for name in DirAccess.get_files_at(export_folder): written.append(name.get_extension())
	written.sort()
	check(written == ["csv", "json", "png"] and not lab.export_pending and lab.banner.visible and lab.banner.kind == "info" and lab._banner_folder == export_folder, "export writes three files, shows the folder action and clears the pending flag (%s)" % str(written))
	var chosen_csv := ""
	for name in DirAccess.get_files_at(export_folder):
		if name.ends_with(".csv"): chosen_csv = export_folder.path_join(name)
	var chosen := Recorder.read_csv(chosen_csv)
	check(chosen.keys.size() < 3 + Recorder.CHANNELS.size() and chosen.keys.size() >= 3 + lab.selected_channels().size() and "zone_density_ratio_b_ma" in chosen.keys and not "particle_flux_m2_s" in chosen.keys and chosen.comments.size() > 5 and lab.banner.detail.contains("선택한 채널"), "by default the export holds the selected channels (and their error columns) with a description block (%d columns)" % chosen.keys.size())
	for name in DirAccess.get_files_at(export_folder): DirAccess.remove_absolute(export_folder.path_join(name))
	lab.set_include_all_channels(true)
	await lab.export_results()
	for name in DirAccess.get_files_at(export_folder):
		if name.ends_with(".csv"): chosen_csv = export_folder.path_join(name)
	check(Recorder.read_csv(chosen_csv).keys.size() == 3 + Recorder.CHANNELS.size() and lab.banner.detail.contains("모든 채널"), "with '모든 채널 포함' every channel is exported")
	lab.set_include_all_channels(false)
	for name in DirAccess.get_files_at(export_folder): DirAccess.remove_absolute(export_folder.path_join(name))
	DirAccess.remove_absolute(export_folder)
	lab.banner.dismiss()
	lab.set_export_dir(prefs_file.get_base_dir().path_join("smoke-missing-folder-%d" % Time.get_ticks_msec()))
	await lab.export_results()
	check(lab.banner.visible and lab.banner.kind == "error" and lab.banner.title.contains("내보내기") and lab.message_label.text.contains("내보내기에 실패"), "a failed export shows the error banner (%s)" % lab.banner.detail)
	lab.set_export_dir("")
	lab.banner.dismiss()
	lab.settings_path.text = ProjectSettings.globalize_path("res://project.godot").path_join("blocked/settings.json")
	lab.save_settings()
	check(lab.banner.visible and lab.banner.kind == "error" and lab.banner.detail.contains("blocked") and not lab.banner.detail.begins_with("Cannot"), "a failed settings save names the path in Korean (%s)" % lab.banner.detail)
	lab.banner.dismiss()
	lab.settings_path.text = prefs_file.get_base_dir().path_join("does-not-exist.json")
	await lab.load_settings()
	check(lab.banner.visible and lab.banner.detail.contains("does-not-exist") and lab.banner.title.contains("불러오지"), "a failed settings load shows the error with the path (%s)" % lab.banner.detail)
	lab.banner.dismiss()
	lab._runner_failed("Population budget exceeded. Reduce dt/tracers or increase domain length; state was rolled back.")
	check(lab.banner.visible and lab.banner.detail.contains("입자 수") and not lab.banner.detail.contains("Population") and lab.state_label.text != "", "a kernel failure shows a Korean banner")
	lab._banner_action("reset")
	await frames(2)
	check(not lab.banner.visible, "the 초기화 action of the banner resets and closes it")
	check(Lang.explain("Cannot write C:/x/y.json").contains("C:/x/y.json") and Lang.explain("Out of supported range: radius_m").contains("행성 반지름") and Lang.explain("Something unknown").contains("원문"), "engine strings are explained in Korean")

	# --- view: labels, interaction
	lab.show_section(0)
	lab.reset_simulation()
	lab.view.focus_all()
	await frames(6)
	var view = lab.view
	var rects: Array = view.label_rects
	var ids: Array = rects.map(func(item): return item.id)
	check("planet" in ids and "satellite" in ids and "gate" in ids and "axis" in ids, "planet, satellite, gate and axis labels are drawn (%s)" % str(ids))
	var clash_list := rect_ids_overlap(rects)
	check(clash_list.is_empty(), "no two view labels overlap in the default state %s" % str(clash_list))
	var inside := true
	for item in rects: inside = inside and Rect2(Vector2.ZERO, view.size).grow(0.5).encloses(item.rect)
	check(inside, "all view labels stay inside the view")
	var wide := LabelLayout.place([{"id": "a", "size": Vector2(80, 16), "anchor": Vector2(50, 50), "offsets": [Vector2.ZERO], "priority": 0}, {"id": "b", "size": Vector2(80, 16), "anchor": Vector2(55, 52), "offsets": [Vector2.ZERO], "priority": 1}, {"id": "tick", "size": Vector2(30, 14), "anchor": Vector2(60, 56), "offsets": [Vector2.ZERO], "priority": 9, "optional": true}], Rect2(0, 0, 400, 300), [])
	check(wide[0].visible and wide[1].visible and not wide[1].rect.intersects(wide[0].rect) and not wide[2].visible, "label collision: fixed labels move apart, an optional tick number under a label is hidden")
	var world_before: Vector2 = view.screen_to_world(Vector2(120, 80))
	view.zoom_at(Vector2(120, 80), 1.18)
	check(view.screen_to_world(Vector2(120, 80)).distance_to(world_before) < 1e-4, "wheel zoom keeps the point under the cursor")
	var double := InputEventMouseButton.new(); double.button_index = MOUSE_BUTTON_LEFT; double.pressed = true; double.double_click = true; double.position = Vector2(100, 100)
	view.pixels_per_r = 3.0
	view._gui_input(double)
	check(view.pixels_per_r > 3.0, "double click fits the whole box")
	var bar: float = view.scale_bar_length()
	check(bar > 0 and bar * view.pixels_per_r >= 55.0 and bar * view.pixels_per_r <= 230.0, "scale bar has a round length of about 110 px (%s Rp)" % str(bar))
	view._update_cursor(Vector2(80, 80))
	check(is_finite(view.cursor_b) and view.cursor_b > 0.0 and is_finite(view.cursor_world.x), "cursor readout has a position and |B|")
	await frames(2)
	check(view.label_rects.any(func(item): return item.id == "cursor"), "cursor readout is drawn as a label")
	var press := InputEventMouseButton.new(); press.button_index = MOUSE_BUTTON_LEFT; press.pressed = true; press.position = Vector2(100, 100)
	view._gui_input(press)
	var motion := InputEventMouseMotion.new(); motion.position = Vector2(140, 120); motion.relative = Vector2(40, 20)
	var centre_before: Vector2 = view.center
	view._gui_input(motion)
	check(view.center != centre_before, "dragging with the left button pans the view")
	var release := InputEventMouseButton.new(); release.button_index = MOUSE_BUTTON_LEFT; release.pressed = false; release.position = Vector2(140, 120)
	var observation_before: Vector2 = view.observation
	view._gui_input(release)
	check(view.observation == observation_before, "a drag does not move the observation point")
	await free_lab(lab)

	# --- recorder features: channel chooser, recommended settings, row limit, schedule, ensemble
	lab = new_lab()
	await frames(3)
	lab.open_channel_picker()
	await frames(2)
	var picker = lab.channel_picker
	var all_listed: int = picker.visible_keys().size()
	var listed_ok := true
	for item in picker.listed(): listed_ok = listed_ok and str(item.get("role", "")) == ""
	check(picker.visible and all_listed > 30 and listed_ok and picker.group_titles().size() >= 5, "the channel chooser lists grouped channels without smoothed or uncertainty duplicates (%d channels, %d groups)" % [all_listed, picker.group_titles().size()])
	picker.set_filter("유입")
	var found: Array = picker.visible_keys()
	check(not found.is_empty() and found.size() < all_listed and found.all(func(key): return (Recorder.channel(key).label + Recorder.channel(key).desc + key).contains("유입") or key.contains("inflow")), "searching narrows the list (%d)" % found.size())
	picker.set_filter("zzzz-nothing")
	check(picker.visible_keys().is_empty() and picker.group_titles().is_empty(), "a search without a match shows no group")
	picker.set_filter("")
	picker.toggle("inflow_ratio", false)
	picker.toggle("impacts", true)
	picker.toggle(Recorder.smoothed_key("d_impacts"), true)
	check("impacts" in lab.selected_channels() and Recorder.smoothed_key("d_impacts") in lab.selected_channels() and not "inflow_ratio" in lab.selected_channels(), "raw and moving-average check boxes change the selection")
	check(ChannelDocs.describe("impacts").contains(Recorder.channel("impacts").desc) and ChannelDocs.describe("impacts").contains("설계상 0") and not ChannelDocs.describe("active_tracers").contains("설계상 0"), "channel tooltips use the recorder description plus the surface note where it applies")
	picker.show_description("inflow_ratio_cum")
	check(picker.description.text.contains(Recorder.channel("inflow_ratio_cum").label) and picker.description.text.contains("누적") and picker.description.text.contains(Recorder.channel("inflow_ratio_cum").desc), "the description panel shows label, kind and description of a channel")
	var first_row: TreeItem = picker.tree.get_root().get_child(0).get_child(0)
	first_row.select(0)
	await process_frame
	check(picker.current_key == str(first_row.get_metadata(0)) and picker.description.text.contains(Recorder.channel(picker.current_key).label), "highlighting a row fills the description panel")
	picker.choose_purpose("shield")
	check(Experiments.matching(lab.selected_channels()) == "shield" and lab.record_purpose.selected == 1 and picker.purpose_option.selected == 1 and lab.record_purpose_note.text.contains("방패") and lab.record_purpose_note.text.contains("비교"), "choosing a purpose in the chooser selects its channels and shows its question and tip")
	picker.toggle("impacts", true)
	check(lab.record_purpose.selected == Experiments.SETS.size() and picker.purpose_option.selected == Experiments.SETS.size() and picker.purpose_id() == Experiments.CUSTOM, "changing a channel by hand turns the purpose into 사용자 지정")
	check(lab.record_purpose.item_count == Experiments.SETS.size() + 1 and lab.record_purpose.get_item_text(Experiments.SETS.size()) == "사용자 지정", "the recording settings offer every purpose plus 사용자 지정")
	lab.record_purpose.item_selected.emit(2)
	check(lab.selected_channels().size() == 3 and Experiments.matching(lab.selected_channels()) == "zones" and lab.record_purpose.selected == 2, "choosing a purpose in the recording settings selects its channels")
	picker.hide()
	await frames(2)
	lab.set_channels(Recorder.DEFAULT_CHANNELS)
	lab.reset_simulation()
	await frames(2)
	lab.record_warmup.value = 0.0
	lab._update_record_note()
	check(lab.record_hint.visible and lab.record_hint.text.contains("준비 구간"), "a warm-up of 0 shows a non-blocking hint")
	lab.record_warmup.value = 1.0
	lab.apply_recommended()
	var recommended: Dictionary = Recorder.recommend(lab._prepared(lab.config), lab.record_interval.value)
	check(lab.record_warmup.value == recommended.warmup_s and lab.record_smooth.value == recommended.smooth_window and lab.record_recommend_hint.text.contains("권장"), "권장값 적용 fills warm-up and smoothing window from Recorder.recommend")
	check(not lab.record_hint.visible or not lab.record_hint.text.contains("준비 구간"), "the recommended warm-up removes the warm-up hint")
	lab.record_duration.value = 100000; lab.record_interval.value = 0.5
	var limit_text: String = lab.record_problem()
	check(limit_text.contains("한도") and lab.record_note.visible, "too many samples give a clear message (%s)" % limit_text)
	await lab.start_recording()
	check(lab.banner.visible and lab.banner.kind == "error" and lab.banner.detail.contains("한도") and not lab.runner.recording_busy(), "starting with too many samples is refused with the banner")
	lab.banner.dismiss()
	lab.record_interval.step = 0.1
	lab.set_record_settings(60, 0.7, 0, true)
	lab.record_interval.step = 0.5
	check(lab.record_problem().contains("정수배"), "an interval that is not a multiple of the step is refused")
	# schedule round trip: protocol helper -> recorder -> events at the right rows
	lab.build_protocol(4, 4, 1, true)
	check(lab.record_duration.value == 8.0 and lab.schedule_editor.get_events().size() == 2 and lab.planned_events().size() == 2, "the protocol helper sets the schedule and the recording time, planned markers show before the run")
	lab.record_interval.value = 1.0; lab.record_warmup.value = 0; lab.record_fast.button_pressed = true
	lab.channel_picker.keys = []
	lab.set_channels(["active_tracers", "impacts", "d_impacts"])
	lab.auto_answers = ["discard"]
	await lab.start_recording()
	guard = 0
	while lab.runner.recording_busy() and guard < 3000: await process_frame; guard += 1
	await frames(30)
	guard = 0
	while (lab._graph_dirty or not lab.charts.has("active_tracers") or lab.charts.active_tracers.series[0].points.size() != 9) and guard < 600: await process_frame; guard += 1
	var rec = lab.runner.recorder
	var scheduled: Array = rec.schedule_copy()
	var applied_all := scheduled.size() == 2
	for item in scheduled: applied_all = applied_all and item.applied
	var rows_here: Array = rec.rows_since(0)
	var on_at_5: bool = false
	var off_at_2: bool = false
	for row in rows_here:
		if absf(row.elapsed_s - 5.0) < 1e-6: on_at_5 = bool(row.shield_on)
		if absf(row.elapsed_s - 2.0) < 1e-6: off_at_2 = not bool(row.shield_on)
	var sources: Array = rec.events_copy().map(func(e): return e.get("source", ""))
	check(applied_all and on_at_5 and off_at_2 and "schedule" in sources and lab.planned_events().is_empty(), "the schedule reaches the recorder, events land at the right rows and are no longer planned (%s)" % str(sources))
	check(lab.charts.impacts.get_meta("hint").visible and lab.charts.impacts.get_meta("hint").text.contains("0"), "a channel without any non-zero sample gets a muted hint")
	check(lab.charts.active_tracers.series[0].points.size() == 9, "charts use the decimated rows of the recording (%d points)" % lab.charts.active_tracers.series[0].points.size())
	# ensemble through the UI path
	lab.set_channels(["upstream_flux_ref_m2_s_ma", "active_tracers"])
	lab.record_runs.value = 3
	lab.auto_answers = ["discard"]
	await lab.start_recording()
	check(lab._ensemble_running() and lab._busy() and not lab.can_undo() and lab.record_start_button.text.contains("반복"), "an ensemble starts from the record button and locks the settings")
	guard = 0
	while lab._ensemble_running() and guard < 6000: await process_frame; guard += 1
	await frames(30)
	guard = 0
	while (lab.table_tree.columns != 5 or lab._graph_dirty) and guard < 600: await process_frame; guard += 1
	check(lab._result_kind == "ensemble" and int(lab.ensemble_result.n_ok) == 3 and lab.ensemble_result.rows.size() == 9, "three runs finish and aggregate (%s)" % str(lab.ensemble_result.get("n_ok")))
	var band_chart = lab.charts.upstream_flux_ref_m2_s_ma
	check(band_chart.series[0].name.contains("n=3") and Chart.is_band(band_chart.series[0]), "charts show the ensemble mean with a standard-deviation band")
	check(lab.table_tree.columns == 1 + 2 * 2 and lab.table_row_count() == 9, "the table has mean and std columns (%d columns, %d rows)" % [lab.table_tree.columns, lab.table_row_count()])
	var ensemble_folder: String = prefs_file.get_base_dir().path_join("smoke-ensemble-%d" % Time.get_ticks_msec())
	DirAccess.make_dir_recursive_absolute(ensemble_folder)
	lab.set_export_dir(ensemble_folder)
	await lab.export_results()
	var ensemble_files: Array = []
	for name in DirAccess.get_files_at(ensemble_folder): ensemble_files.append(name.get_extension() + ":" + name.get_basename().split("-")[0])
	ensemble_files.sort()
	check(ensemble_files == ["csv:ensemble", "json:ensemble", "png:ensemble"] and lab.banner.kind == "info", "the ensemble exports CSV, JSON and PNG (%s)" % str(ensemble_files))
	var ensemble_json := ""
	for name in DirAccess.get_files_at(ensemble_folder):
		if name.ends_with(".json"): ensemble_json = ensemble_folder.path_join(name)
	lab.record_runs.value = 1
	lab.auto_answers = ["discard"]
	await lab.request_reset()
	lab.load_recordings(PackedStringArray([ensemble_json]))
	await frames(30)
	check(lab.loaded.size() == 1 and lab.loaded[0].kind == "ensemble" and Chart.is_band(lab.charts.active_tracers.series[0]), "a loaded ensemble file draws its band in the comparison")
	lab.clear_loaded()
	for name in DirAccess.get_files_at(ensemble_folder): DirAccess.remove_absolute(ensemble_folder.path_join(name))
	DirAccess.remove_absolute(ensemble_folder)
	# failed export through the new API reaches the banner
	lab.set_export_dir(prefs_file.get_base_dir().path_join("smoke-missing-%d" % Time.get_ticks_msec()))
	lab.record_runs.value = 1
	lab.set_record_settings(6, 1.0, 0, true)
	lab.auto_answers = ["discard"]
	await lab.start_recording()
	while lab.runner.recording_busy(): await process_frame
	await frames(3)
	lab.banner.dismiss()
	await lab.export_results()
	check(lab.banner.visible and lab.banner.kind == "error" and lab.banner.detail.contains("폴더"), "a failed export (missing folder) shows the error banner with the reason (%s)" % lab.banner.detail)
	lab.set_export_dir("")
	lab.banner.dismiss()
	# one click: OFF/ON protocol recording and the effect on the result card
	lab.set_schedule([])
	lab.set_record_settings(6, 5.0, 0, true)
	lab.auto_answers = ["discard"]
	await lab.start_on_off_protocol()
	var plan: Array = lab.schedule_editor.get_events()
	check(plan.size() == 4 and not plan[0].shield_on and plan[1].shield_on and lab.record_duration.value >= 4.0 * 120.0 and lab.record_warmup.value > 0.0 and lab.runner.recording_busy(), "ON/OFF 비교 기록 builds OFF→ON→OFF→ON with the recommended warm-up and starts (%s s)" % lab.record_duration.value)
	check(lab.protocol_button.disabled and lab.editor_lock.text.contains("잠김"), "while recording the panel bar says why the settings are locked")
	guard = 0
	while lab.runner.recording_busy() and guard < 20000: await process_frame; guard += 1
	await frames(6)
	var effect: Dictionary = lab.effect_result()
	check(lab.runner.recorder.events_copy().size() == 4 and effect.get("reason", "") != "one_state" and effect.get("reason", "") != "empty" and not lab.effect_title.text.is_empty(), "after the protocol the card shows the ON/OFF effect from one recording: %s" % lab.effect_title.text)
	lab.set_schedule([])
	# runner level: start_ensemble, cancel, refusals
	var runner = lab.runner
	check(not runner.start_ensemble(0, 6, 1, 0).is_empty() and not runner.start_ensemble(2, 6, 1.7, 0).is_empty(), "runner.start_ensemble refuses bad run counts and intervals with a message")
	var started: String = runner.start_ensemble(2, 6, 1, 0)
	check(started.is_empty() and runner.ensemble.state == "running" and not runner.start_recording(6, 1, 0, true).is_empty(), "an ensemble blocks a normal recording")
	runner.cancel_ensemble()
	check(runner.ensemble.state == "cancelled", "runner.cancel_ensemble cancels")
	started = runner.start_ensemble(2, 6, 1, 0)
	guard = 0
	while runner.ensemble.state == "running" and guard < 6000: await process_frame; guard += 1
	var result: Dictionary = runner.ensemble.result
	check(runner.ensemble.state == "done" and result.n_ok == 2 and result.rows.size() == 7 and result.std_rows.size() == 7 and result.seeds.size() == 2 and result.seeds[0] != result.seeds[1], "runner.start_ensemble finishes with mean and std rows for distinct seeds")
	await free_lab(lab)

	# --- layout at both scales and several window sizes
	lab = new_lab()
	await frames(3)
	var notes: Array = []
	for scale in [1.0, 1.5]:
		lab.set_ui_scale(scale)
		for window_size in [Vector2i(1100, 700), Vector2i(1500, 920), Vector2i(3840, 2160)]:
			root.size = window_size
			await frames(4)
			var effective: float = root.content_scale_factor
			check(effective <= scale + 0.001 and effective >= 0.95, "UI scale %.2f at %s is limited to %.2f" % [scale, window_size, effective])
			for tab_index in range(lab.tabs.get_tab_count()):
				lab.tabs.current_tab = tab_index
				for section in range(lab.pages.size()):
					lab.show_section(section)
					await frames(2)
					notes.append_array(outside(lab).map(func(item): return "%.2f %s: %s" % [scale, window_size, item]))
			var logical := Vector2(root.size) / root.content_scale_factor
			check(lab.get_global_rect().size.x <= logical.x + 1.0 and lab.get_global_rect().size.y <= logical.y + 1.0, "layout minimum fits the window at scale %.2f, %s (lab %s, window %s)" % [scale, window_size, lab.get_global_rect().size, logical])
	check(notes.is_empty(), "no control outside the window at 1100x700 / 1500x920 / 3840x2160 with UI scale 1.0 and 1.5: " + str(notes.slice(0, 4)))
	root.size = Vector2i(1500, 920)
	lab.set_ui_scale(0.0)
	await frames(2)
	await free_lab(lab)
	DirAccess.remove_absolute(prefs_file)
	for name in DirAccess.get_files_at(prefs_file.get_base_dir()):
		if name.begins_with("smoke-settings"): DirAccess.remove_absolute(prefs_file.get_base_dir().path_join(name))
