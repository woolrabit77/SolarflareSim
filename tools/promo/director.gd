extends SceneTree
## Drives the lab through one scripted clip of the promo video while Godot's Movie Maker records it.
##   godot --path . --resolution 1920x1080 --fixed-fps 30 --write-movie out.avi --script res://tools/promo/director.gd -- <clip>
## Clips: intro, toggle, storm, record, ensemble, compare, outro. Preferences and exports go to .runtime/promo,
## never to the user's real preferences or exports folder.
const DIR := "res://.runtime/promo"
var lab: Node
var clip := "intro"

func _initialize() -> void:
	var folder := ProjectSettings.globalize_path(DIR)
	DirAccess.make_dir_recursive_absolute(folder.path_join("exports"))
	var prefs := folder.path_join("prefs-%s.json" % _clip_name())
	if FileAccess.file_exists(prefs): DirAccess.remove_absolute(prefs)
	OS.set_environment("SHIELD_LAB_PREFS", prefs)
	clip = _clip_name()
	var packed: PackedScene = load(ProjectSettings.get_setting("application/run/main_scene"))
	lab = packed.instantiate()
	root.add_child(lab)
	_run.call_deferred()

func _clip_name() -> String:
	var args := OS.get_cmdline_user_args()
	return args[0] if args.size() > 0 else "intro"

## Movie Maker renders slower than real time, so the live fps readout would show the
## recording speed, not the app's. Keep it blank in the video.
func _process(_delta: float) -> bool:
	if lab != null and lab.perf_label != null: lab.perf_label.modulate.a = 0.0
	return false

func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout

func _until(predicate: Callable, limit: float = 120.0) -> void:
	var waited := 0.0
	while not predicate.call() and waited < limit:
		await process_frame
		waited += 1.0 / 30.0

func _run() -> void:
	await process_frame
	await process_frame
	lab.set_ui_scale(1.25)
	# Quietly, so the status bar never shows a local path.
	lab.export_dir = ProjectSettings.globalize_path(DIR).path_join("exports")
	load("res://scripts/controller/data_io.gd").export_override = lab.export_dir
	lab.message_label.text = ""
	lab.auto_answers = ["discard", "discard", "discard", "discard"]
	lab.set_speed(100)
	await _wait(0.3)
	match clip:
		"intro": await _intro()
		"toggle": await _toggle()
		"storm": await _storm()
		"record": await _record()
		"ensemble": await _ensemble()
		"compare": await _compare()
		"outro": await _outro()
	quit()

func _play() -> void:
	if not lab.runner.playing: lab.toggle_play()

func _shield(on: bool) -> void:
	lab.shield_switch.button_pressed = on # emits toggled -> _shield_toggled

func _intro() -> void:
	_play()
	await _wait(22.0)

func _toggle() -> void:
	_play()
	lab.show_section(2) # 위성
	await _wait(4.0)
	_shield(false)
	await _wait(6.0)
	_shield(true)
	await _wait(6.0)

func _storm() -> void:
	lab.show_section(1) # 태양풍
	_play()
	await _wait(3.0)
	lab.wind_option.select(4)
	lab.wind_option.item_selected.emit(4) # 2015-03-17 storm (OMNI)
	lab.set_speed(250) # so the storm's particles reach the planet within the scene
	await _wait(14.0)

func _record() -> void:
	lab.show_section(6) # 기록 설정
	lab.set_speed(60)
	lab.build_protocol(150.0, 150.0, 2, true)
	lab.set_record_settings(600.0, 5.0, 0.0, false)
	await _wait(2.5)
	lab.start_recording()
	await _until(func(): return not lab._busy(), 60.0)
	await _wait(4.0)

func _ensemble() -> void:
	lab.show_section(6)
	lab.set_record_settings(600.0, 5.0, 0.0, true)
	lab.set_runs(5)
	await _wait(2.0)
	lab.start_recording()
	await _until(func(): return not lab._busy(), 120.0)
	await _wait(3.0)
	lab.tabs.current_tab = 2 # 표: summary
	await _wait(4.0)

func _compare() -> void:
	var paths := PackedStringArray()
	lab.set_record_settings(600.0, 5.0, 0.0, true)
	for on in [false, true]:
		_shield(on)
		await _wait(0.3)
		lab.start_recording()
		await _until(func(): return not lab._busy(), 60.0)
		await lab.export_results()
		var newest := ""
		for name in DirAccess.get_files_at(ProjectSettings.globalize_path(DIR).path_join("exports")):
			if name.begins_with("record-") and name.ends_with(".json") and name > newest: newest = name
		paths.append(ProjectSettings.globalize_path(DIR).path_join("exports").path_join(newest))
		# The app's own notice names the full local path; show the file name only.
		var shown := newest.get_basename() + ".csv"
		lab.message_label.text = "기록을 내보냈습니다: " + shown
		lab.banner.show_message("info", "기록을 내보냈습니다", shown + "  (+ .json, .png)", [{"id": "open_folder", "text": "폴더 열기"}])
		await _wait(1.5)
	lab.banner.dismiss()
	lab.load_recordings(paths)
	lab.tabs.current_tab = 1 # 비교
	await _wait(5.0)
	lab.tabs.current_tab = 0
	await _wait(4.0)

func _outro() -> void:
	# A quick fast-mode recording first, so the charts are not empty in the closing shots.
	lab.set_record_settings(600.0, 5.0, 0.0, true)
	lab.start_recording()
	await _until(func(): return not lab._busy(), 60.0)
	_play()
	await _wait(3.0)
	lab.set_dark(false)
	await _wait(5.0)
	lab.set_dark(true)
	await _wait(4.0)
