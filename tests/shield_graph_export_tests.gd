extends SceneTree
const Chart = preload("res://scripts/shield/chart.gd")
const GraphExport = preload("res://scripts/shield/graph_export.gd")
const ReportBundle = preload("res://scripts/shield/report_bundle.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const Config = preload("res://scripts/model/config.gd")
var passed := 0
var failed := 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, title: String) -> void:
	if ok: passed += 1
	else: failed += 1; printerr("FAIL: " + title)
func run() -> void:
	var chart := Chart.new(); root.add_child(chart)
	chart.x_title = "자기 모멘트 · A·m²"; chart.y_title = "감소율 · %"; chart.log_x = true
	chart.set_data([{"name": "진공 OFF", "color": Color("65d2df"), "points": [{"x": 1e20, "y": 10.0, "lo": 5.0, "hi": 15.0}, {"x": 1e22, "y": 80.0, "lo": 70.0, "hi": 90.0}]}], [{"value": 50.0, "label": "목표 50%"}])
	var base := ProjectSettings.globalize_path("res://.scratch/shield-experiments/graph-export-test")
	var png_error := GraphExport.save_png(chart, base + ".png")
	var csv_error := GraphExport.save_csv(chart, base + ".csv")
	check(png_error.is_empty() and csv_error.is_empty(), "headless graph PNG and CSV are generated")
	var image := Image.new(); var loaded := image.load(base + ".png")
	check(loaded == OK and image.get_width() == 1200 and image.get_height() > 650, "PNG decodes at its intended resolution")
	var file := FileAccess.open(base + ".csv", FileAccess.READ)
	check(file != null and file.get_csv_line().has("series") and file.get_csv_line()[1] == "진공 OFF", "CSV preserves series labels and data")
	var c := Config.defaults(); c.planet_field_enabled = false; c.measurement_kind = "planet_disk"; c.measurement_x_r = -1.05; c.measurement_halfheight_r = 1.0
	var runner := Experiment.new()
	runner.spec = {"base": c, "gate_halfheight_r": 1.0, "tracers": 16, "metric_key": "eta_disk_particle_pct", "preview": true, "export_base": base + "-bundle"}
	runner.results = [{"geometry": "Dipole", "distance_m": 12 * c.radius_m, "level": "Quiet", "moment": 1e20, "planet": "Earth", "planet_radius_m": c.radius_m, "distance_au": 1.0, "field_model": "vacuum", "measurement_kind": "planet_disk", "eta_particle_pct": 50.0, "eta_disk_particle_pct": 50.0, "eta_surface_energy_pct": 30.0, "off_crossings": 100, "on_crossings": 50, "off_surface_samples": 80, "on_surface_samples": 56, "preview": true}]
	runner.total = 1
	var bundle := ReportBundle.save(runner, {"sample": {"chart": chart, "title": "시험 그래프"}}, 50.0)
	var html := FileAccess.get_file_as_string(bundle.get("html", ""))
	check(not bundle.has("error") and FileAccess.file_exists(base + "-bundle.json") and FileAccess.file_exists(base + "-bundle-sample.png") and FileAccess.file_exists(base + "-bundle-sample.csv") and FileAccess.file_exists(base + "-bundle.html"), "bundle contains the scientific data, graph PNG/CSV and summary HTML")
	check(html.contains("미리보기") and html.contains("수치 신뢰 부족") and not html.contains("<script") and not html.contains("https://"), "offline summary retains reliability warnings without external scripts")
	runner.free()
	chart.queue_free(); await process_frame
	print("VERIFICATION: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)
