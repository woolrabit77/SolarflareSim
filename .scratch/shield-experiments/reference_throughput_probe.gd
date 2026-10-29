extends SceneTree
## A real reference-condition cell; independent processes use separate tags.
const Config = preload("res://scripts/model/config.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const Job = preload("res://scripts/shield/cell_job.gd")
const IO = preload("res://scripts/controller/data_io.gd")

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty(): printerr("A unique tag is required."); quit(1); return
	var tag: String = args[0]
	if not tag.is_valid_identifier(): printerr("Tag must be an identifier."); quit(1); return
	var moment := 1e23 if tag.begins_with("strong") else 1e20
	var c := Config.defaults(); c.planet_field_enabled = false; c.field_model = "confined"; c.measurement_kind = "planet_disk"; c.sat_radius_m = 100000.0
	c = Experiment.cell_config(c, "Dipole", 12.0 * c.radius_m, "Quiet", moment, c.seed, 2.0, 300)
	var timing := Experiment.timing_for(c, 400)
	var started := Time.get_ticks_usec()
	var row := Job.run_reliable(c, timing, null)
	var wall := float(Time.get_ticks_usec() - started) / 1e6
	var path := "res://docs/validation/shield-experiments/reference-probe-" + tag + ".json"
	var error := IO.write_json(path, {"tag": tag, "config": c, "timing": timing, "result": row, "wall_s": wall,
		"purpose": "Observed duration of a full-size reference cell including numerical retries; independent process, no physical tuning."})
	if not error.is_empty() or row.has("error"): printerr("Probe failed: ", error, " ", row.get("error", "")); quit(1); return
	print("PROBE ", tag, ": ", wall, " s, retries=", row.get("retry_count", -1), ", reliable=", row.get("numerically_reliable", false), ", raw retirements=", row.get("overflow_retired_raw", -1))
	quit(0)
