extends SceneTree
## Writes the recorder's channel table (and the constants the documentation quotes) as JSON.
## Source of docs/generated/channels.json; tools/check-docs.py compares the documentation with it.
##   godot --headless --path <repo> --script res://tools/dump_channels.gd -- <output.json>
const Recorder = preload("res://scripts/shield/recorder.gd")
const ChannelDocs = preload("res://scripts/shield/channel_docs.gd")

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("usage: -- <output.json>")
		quit(2)
		return
	var channels: Array = []
	for item in Recorder.CHANNELS:
		channels.append({"key": item.key, "label": item.label, "unit": item.unit, "kind": item.kind, "group": item.get("group", ""), "role": item.get("role", ""), "desc": item.get("desc", ""), "default": bool(item.get("default", false))})
	var data := {
		"schema": Recorder.SCHEMA, "ensemble_schema": Recorder.ENSEMBLE_SCHEMA, "version": Recorder.SCHEMA_VERSION, "minor": Recorder.SCHEMA_MINOR,
		"max_rows": Recorder.MAX_ROWS, "max_loaded": Recorder.MAX_LOADED, "default_channels": Recorder.DEFAULT_CHANNELS,
		"smooth_window": Recorder.DEFAULT_SMOOTH_WINDOW, "max_smooth_window": Recorder.MAX_SMOOTH_WINDOW, "zones_rp": Recorder.DEFAULT_ZONES_RP,
		"groups": ChannelDocs.GROUP_TEXT, "channels": channels,
	}
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	if file == null:
		printerr("cannot write ", args[0])
		quit(1)
		return
	file.store_string(JSON.stringify(data, "  ", true, true) + "\n")
	file.close()
	print("wrote ", args[0], " (", channels.size(), " channels)")
	quit(0)
