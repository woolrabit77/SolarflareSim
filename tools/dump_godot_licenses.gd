extends SceneTree
## Writes the licence texts of the Godot engine build that runs this script (the engine and
## its bundled third-party components) to a text file, for the release package.
##   godot --headless --path <repo> --script res://tools/dump_godot_licenses.gd -- <output.txt>
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("usage: -- <output.txt>")
		quit(2)
		return
	var out := PackedStringArray()
	out.append("Godot Engine %s" % Engine.get_version_info().string)
	out.append("This application is built with, and its executable contains, the Godot Engine.")
	out.append("The texts below are generated from the engine itself (Engine.get_license_text and Engine.get_license_info).")
	out.append("")
	out.append("=".repeat(78))
	out.append("GODOT ENGINE LICENSE")
	out.append("=".repeat(78))
	out.append(Engine.get_license_text())
	out.append("")
	out.append("=".repeat(78))
	out.append("THIRD-PARTY COMPONENTS BUNDLED IN THE ENGINE")
	out.append("=".repeat(78))
	for part in Engine.get_copyright_info():
		out.append("")
		out.append("## " + str(part.get("name", "")))
		for item in part.get("parts", []):
			out.append("Files: " + ", ".join(PackedStringArray(item.get("files", []))))
			for line in item.get("copyright", []):
				out.append("Copyright: " + str(line))
			out.append("License: " + str(item.get("license", "")))
	out.append("")
	out.append("=".repeat(78))
	out.append("LICENSE TEXTS")
	out.append("=".repeat(78))
	var info: Dictionary = Engine.get_license_info()
	var names := info.keys()
	names.sort()
	for key in names:
		out.append("")
		out.append("-".repeat(78))
		out.append(str(key))
		out.append("-".repeat(78))
		out.append(str(info[key]))
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	if file == null:
		printerr("cannot write ", args[0])
		quit(1)
		return
	file.store_string("\n".join(out) + "\n")
	file.close()
	print("wrote ", args[0], " (", out.size(), " lines)")
	quit(0)
