extends SceneTree
## Render inspectable graph specifications with the laboratory's normal chart exporter.
const IO = preload("res://scripts/controller/data_io.gd")
const Chart = preload("res://scripts/shield/chart.gd")
const GraphExport = preload("res://scripts/shield/graph_export.gd")

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or args.size() > 3:
		printerr("Usage: -- graph-data.json output-directory [partial-suffix]"); quit(1); return
	var graphs := IO.read_json(args[0])
	if graphs.has("error"): printerr(graphs.error); quit(1); return
	var directory: String = args[1]
	var suffix: String = args[2] if args.size() == 3 else ""
	if DirAccess.make_dir_recursive_absolute(directory) != OK: printerr("Cannot create graph directory."); quit(1); return
	for name in graphs:
		if not str(name).is_valid_filename(): printerr("Invalid graph name: ", name); quit(1); return
		var png := directory.path_join(str(name) + suffix + ".png")
		var csv := directory.path_join(str(name) + suffix + ".csv")
		if FileAccess.file_exists(png) or FileAccess.file_exists(csv): printerr("Existing graph will not be overwritten: ", name); quit(1); return
		var spec: Dictionary = graphs[name]
		var chart := Chart.new(); root.add_child(chart)
		chart.log_x = spec.get("log_x", false); chart.x_title = spec.get("x_title", ""); chart.y_title = spec.get("y_title", "")
		var series: Array = spec.get("series", []).duplicate(true)
		for item in series: item["color"] = Color(item.get("color", "65d2df"))
		chart.set_data(series, spec.get("references", []))
		var error := GraphExport.save_png(chart, png)
		if error.is_empty(): error = GraphExport.save_csv(chart, csv)
		chart.queue_free(); await process_frame
		if not error.is_empty(): printerr(error); quit(1); return
		print("GRAPH ", name, ": ", png)
	quit(0)
