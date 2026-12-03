extends RefCounted
## User preferences of the shield lab: one versioned JSON file in user://.
## load_file() never fails: a missing, unreadable or corrupt file gives the defaults and a status;
## every field is validated individually, so one bad value never discards the others.
## save() is atomic (temp file, then rename) and returns an error text instead of raising.
const VERSION := 1
const FILE_NAME := "shield-lab-prefs.json"
const LAYER_KEYS := ["map", "lines", "particles", "tails", "impacts", "gate", "box", "grid", "axis"]
## Tests and the capture host redirect the file; the real preferences stay untouched.
static var path_override: String = ""

static func path() -> String:
	if not path_override.is_empty(): return path_override
	var env := OS.get_environment("SHIELD_LAB_PREFS")
	if not env.is_empty(): return env
	return ProjectSettings.globalize_path("user://" + FILE_NAME)

static func defaults() -> Dictionary:
	return {
		"version": VERSION,
		"dark": true,
		"ui_scale": 0.0, # 0 = automatic (screen DPI)
		"window": {}, # {x, y, w, h, maximized}
		"splits": {}, # {outer, main, centre}: split offsets in logical pixels
		"editor": {"side": false, "folded": false}, # settings panel right of the map / folded to its bar
		"nav": 0,
		"tab": 0,
		"channels": [],
		"layers": {},
		"dirs": {"export": "", "settings": "", "compare": ""},
		"recorder": {"duration": 600.0, "interval": 5.0, "warmup": 400.0, "fast": false, "smooth_window": 12, "gate_fraction": 0.0, "zones": [2.0, 4.0, 8.0], "runs": 1, "schedule": []},
		"export_all_channels": false, # CSV / JSON: false = only the selected channels
		"has_recorder": false, # false: the recorder fields were never stored (the lab then uses the recommended values)
		"speed": 100.0,
		"settings_path": "",
		"dirty": false,
		"config": {},
	}

static func _num(source: Dictionary, key: String, low: float, high: float, fallback: float) -> float:
	var value: Variant = source.get(key, fallback)
	if (value is float or value is int) and is_finite(float(value)): return clampf(float(value), low, high)
	return fallback

static func _text(source: Dictionary, key: String, fallback: String) -> String:
	var value: Variant = source.get(key, fallback)
	return value if value is String and value.length() < 2000 else fallback

static func _flag(source: Dictionary, key: String, fallback: bool) -> bool:
	var value: Variant = source.get(key, fallback)
	return value if value is bool else fallback

## Field-by-field tolerant merge of untrusted data over the defaults.
static func sanitize(raw: Variant) -> Dictionary:
	var out := defaults()
	if not raw is Dictionary: return out
	var src: Dictionary = raw
	out.dark = _flag(src, "dark", true)
	out.ui_scale = _num(src, "ui_scale", 0.0, 4.0, 0.0)
	out.nav = int(_num(src, "nav", 0, 63, 0))
	out.tab = int(_num(src, "tab", 0, 63, 0))
	out.speed = _num(src, "speed", 1.0, 2000.0, 100.0)
	out.settings_path = _text(src, "settings_path", "")
	out.dirty = _flag(src, "dirty", false)
	out.export_all_channels = _flag(src, "export_all_channels", false)
	if src.get("window") is Dictionary:
		var w: Dictionary = src.window
		var window := {}
		if w.get("w") is float or w.get("w") is int:
			window = {"w": int(_num(w, "w", 400, 16000, 1360)), "h": int(_num(w, "h", 300, 16000, 840)), "x": int(_num(w, "x", -16000, 16000, 0)), "y": int(_num(w, "y", -16000, 16000, 0)), "maximized": _flag(w, "maximized", false)}
		out.window = window
	if src.get("splits") is Dictionary:
		for key in ["outer", "main", "centre"]:
			if src.splits.get(key) is float or src.splits.get(key) is int: out.splits[key] = _num(src.splits, key, -4000, 4000, 0)
	if src.get("editor") is Dictionary:
		out.editor = {"side": _flag(src.editor, "side", false), "folded": _flag(src.editor, "folded", false)}
	if src.get("channels") is Array:
		for key in src.channels:
			if key is String and not key in out.channels and out.channels.size() < 64: out.channels.append(key)
	if src.get("layers") is Dictionary:
		for key in LAYER_KEYS:
			if src.layers.get(key) is bool: out.layers[key] = src.layers[key]
	if src.get("dirs") is Dictionary:
		for key in ["export", "settings", "compare"]: out.dirs[key] = _text(src.dirs, key, "")
	if src.get("recorder") is Dictionary:
		var r: Dictionary = src.recorder
		var zones: Array = [2.0, 4.0, 8.0]
		if r.get("zones") is Array and r.zones.size() == 3:
			var parsed: Array = []
			for z in r.zones:
				if (z is float or z is int) and is_finite(float(z)) and float(z) > 1.0 and float(z) <= 1000.0: parsed.append(float(z))
			if parsed.size() == 3: zones = parsed
		var schedule: Array = []
		if r.get("schedule") is Array:
			for item in r.schedule:
				if schedule.size() >= 500: break
				if item is Dictionary and (item.get("elapsed_s") is float or item.get("elapsed_s") is int) and is_finite(float(item.elapsed_s)) and float(item.elapsed_s) >= 0.0 and item.get("shield_on") is bool:
					schedule.append({"elapsed_s": float(item.elapsed_s), "shield_on": item.shield_on})
		out.recorder = {"duration": _num(r, "duration", 0.5, 1e6, 600.0), "interval": _num(r, "interval", 0.5, 1e5, 5.0), "warmup": _num(r, "warmup", 0.0, 1e6, 400.0), "fast": _flag(r, "fast", false),
			"smooth_window": int(_num(r, "smooth_window", 1, 1000, 12)), "gate_fraction": _num(r, "gate_fraction", 0.0, 1.0, 0.0), "zones": zones, "runs": int(_num(r, "runs", 1, 32, 1)), "schedule": schedule}
		out.has_recorder = true
	if src.get("config") is Dictionary: out.config = src.config
	return out

## {data, status: "ok" | "missing" | "corrupt", error}
static func load_file() -> Dictionary:
	var file_path := path()
	if not FileAccess.file_exists(file_path): return {"data": defaults(), "status": "missing", "error": ""}
	var file := FileAccess.open(file_path, FileAccess.READ)
	if file == null: return {"data": defaults(), "status": "corrupt", "error": "읽을 수 없습니다: " + file_path}
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK or not parser.data is Dictionary:
		return {"data": defaults(), "status": "corrupt", "error": "설정 파일이 손상되었습니다 (%s)" % parser.get_error_message()}
	return {"data": sanitize(parser.data), "status": "ok", "error": ""}

## Atomic write: temp file in the same folder, then rename over the target. Returns "" or a Korean error.
static func save(data: Dictionary) -> String:
	var target := path()
	var directory := target.get_base_dir()
	if not directory.is_empty() and not DirAccess.dir_exists_absolute(directory):
		var made := DirAccess.make_dir_recursive_absolute(directory)
		if made != OK: return "설정 폴더를 만들 수 없습니다: " + directory
	var temp := target + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null: return "설정을 쓸 수 없습니다: " + temp
	file.store_string(JSON.stringify(data, "\t", true, true))
	file.flush()
	var failed := file.get_error() != OK
	file.close()
	if failed:
		DirAccess.remove_absolute(temp)
		return "설정 쓰기에 실패했습니다: " + temp
	var renamed := DirAccess.rename_absolute(temp, target)
	if renamed != OK and FileAccess.file_exists(target):
		DirAccess.remove_absolute(target)
		renamed = DirAccess.rename_absolute(temp, target)
	if renamed != OK:
		DirAccess.remove_absolute(temp)
		return "설정 파일을 교체할 수 없습니다: " + target
	return ""
