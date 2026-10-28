extends SceneTree
const IO = preload("res://scripts/controller/data_io.gd")
func _initialize() -> void: run.call_deferred()
func run() -> void:
	if DisplayServer.get_name() == "headless": printerr("A graphical renderer is required for the UI capture."); quit(1); return
	root.title = "Solar Wind Lab · experiment UI verification"
	root.size = Vector2i(1600, 900); root.content_scale_size = Vector2i(1600, 900)
	var lab: Control = load("res://scenes/shield_lab.tscn").instantiate(); root.add_child(lab)
	await process_frame; await process_frame
	for kind in [1, 2]:
		lab.select_preset(kind - 1)
		for i in range(8): await process_frame
		await RenderingServer.frame_post_draw
		var path := "res://docs/validation/shield-experiments/ui-experiment%d.png" % kind
		var error := root.get_texture().get_image().save_png(path)
		if error != OK: printerr("Capture failed: ", path, " error ", error); quit(1); return
		print("CAPTURED ", path)
		var evidence := IO.read_json("res://docs/validation/shield-experiments/shadow-nonzero.json" if kind == 1 else "res://docs/validation/shield-experiments/planet-zero-field.json")
		var c: Dictionary = evidence.config; var row: Dictionary = evidence.result
		if row.get("eta_entry_pct") == null: row["eta_entry_pct"] = NAN
		row.merge({"geometry": "Dipole", "distance_m": c.sat_distance_m, "level": "Quiet", "moment": c.sat_moment_am2, "planet": c.planet, "planet_radius_m": c.radius_m, "distance_au": c.distance_au, "seed": c.seed, "expected_seeds": 1, "preview": true}, true)
		lab.experiment.spec = {"base": c, "gate_halfheight_r": c.measurement_halfheight_r, "tracers": c.tracers, "target_pct": 50.0, "preview": true, "metric_key": "eta_particle_pct" if kind == 1 else "eta_disk_particle_pct"}
		lab.experiment.results = [row]; lab.experiment.total = 1
		lab._experiment_updated()
		var scroll: ScrollContainer = lab.tabs.get_child(2)
		for i in range(4): await process_frame
		scroll.ensure_control_visible(lab.earth_detail if kind == 1 else lab.surface_latitude_chart)
		for i in range(4): await process_frame
		await RenderingServer.frame_post_draw
		path = "res://docs/validation/shield-experiments/ui-experiment%d-results.png" % kind
		error = root.get_texture().get_image().save_png(path)
		if error != OK: printerr("Capture failed: ", path, " error ", error); quit(1); return
		print("CAPTURED ", path, " (saved diagnostic evidence)")
	lab.queue_free(); await process_frame
	quit(0)
