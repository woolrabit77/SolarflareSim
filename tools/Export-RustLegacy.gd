extends SceneTree
## Read an existing Godot recording/checkpoint through its original validator.
const IO = preload("res://scripts/controller/data_io.gd")
const Store = preload("res://scripts/shield/checkpoint_store.gd")
const Simulation = preload("res://scripts/controller/simulation.gd")
const Wire = preload("res://tools/rust_oracle.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3 or args[0] not in ["recording", "experiment"]:
		printerr("Expected -- recording|experiment INPUT OUTPUT")
		quit(2)
		return
	var input := ProjectSettings.globalize_path(args[1])
	var output := ProjectSettings.globalize_path(args[2])
	if input == output or FileAccess.file_exists(output):
		printerr("Output must be a new file")
		quit(2)
		return
	var result: Dictionary
	if args[0] == "recording":
		var data := IO.load_recording(input)
		if data.has("error"):
			printerr(data.error)
			quit(1)
			return
		# Original lossless state, latest recorded boundary. Restore applies legacy defaults.
		var sim := Simulation.new(data.config)
		sim.restore(data.frames.back().state)
		result = {"schema": "solar-wind-state/1", "state": Wire.wire(sim.snapshot())}
	else:
		var hashes := Store.fingerprints()
		var data := Store.read(input, hashes)
		if data.has("error"):
			printerr(data.error)
			quit(1)
			return
		var checkpoint := {}
		for key in ["spec", "results", "total", "sequence", "status", "elapsed_s"]:
			checkpoint[key] = data[key]
		checkpoint["source_sha256"] = hashes
		result = {"schema": "solar-wind-cells/1", "checkpoint": Wire.wire(checkpoint)}
	var provenance := {"input_sha256": FileAccess.get_sha256(input), "godot_hash": Engine.get_version_info().hash, "selection": "last completed recording frame" if args[0] == "recording" else "completed cells only"}
	result["provenance"] = provenance
	var file := FileAccess.open(output, FileAccess.WRITE)
	if file == null:
		printerr("Cannot create output")
		quit(1)
		return
	file.store_string(JSON.stringify(result, "", true) + "\n")
	quit(0)
