extends SceneTree
const Config = preload("res://scripts/model/config.gd")
const Sim = preload("res://scripts/controller/simulation.gd")
const IO = preload("res://scripts/controller/data_io.gd")
const Store = preload("res://scripts/shield/checkpoint_store.gd")
const Exporter = "res://tools/Export-RustLegacy.gd"
const Wire = preload("res://tools/rust_oracle.gd")

func _initialize() -> void:
	var c := Config.defaults()
	c.compute_backend = "GDScript"
	c.source_mode = "Local boundary"
	c.tracers = 16
	c.planet_field_enabled = false
	c.satellite_enabled = false
	c.imf_1au_t = 0.0
	var sim := Sim.new(c)
	sim.start_recording()
	if not sim.step() or not sim.step():
		quit(1)
		return
	var base := "res://.scratch/rust-headless/legacy-" + str(Time.get_ticks_usec())
	var input := base + ".json"
	if not IO.save_recording(input, sim).is_empty():
		quit(1)
		return
	var result := []
	var output := "res://rust/fixtures/legacy-recording-state.json"
	if FileAccess.file_exists(output):
		output = base + "-state.json"
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", Exporter, "--", "recording", input, output], result, true)
	if code != 0:
		printerr(result)
		quit(1)
		return
	var exported: Dictionary = IO.read_json(output)
	if sim.frames.size()<2 or exported.get("schema") != "solar-wind-state/1" or exported.provenance.input_sha256 != FileAccess.get_sha256(input) or exported.state != Wire.wire(sim.frames.back().state):
		quit(1)
		return
	var checkpoint := Store.write(base, 1, {"base": c, "geometries": ["Dipole"], "distances_m": [4e7], "levels": ["Quiet"], "moments": [1e16], "gate_halfheight_r": 1.0}, [], 1, 0.0, "cancelled", Store.fingerprints())
	if checkpoint.has("error"):
		quit(1)
		return
	var cells_output := "res://rust/fixtures/legacy-experiment.json"
	if FileAccess.file_exists(cells_output):
		cells_output = base + "-cells.json"
	code = OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", Exporter, "--", "experiment", checkpoint.path, cells_output], result, true)
	if code != 0:
		printerr(result)
		quit(1)
		return
	var cells: Dictionary = IO.read_json(cells_output)
	if cells.get("schema") != "solar-wind-cells/1" or cells.provenance.input_sha256 != FileAccess.get_sha256(checkpoint.path):
		quit(1)
		return
	print("LEGACY EXPORT: recording Variant/base64 and verified experiment checkpoint passed")
	quit(0)
