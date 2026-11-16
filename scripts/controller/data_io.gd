extends RefCounted
const Config = preload("res://scripts/model/config.gd")
const Solar = preload("res://scripts/physics/solar_source.gd")
const EM = preload("res://scripts/physics/em.gd")
const AppInfo = preload("res://scripts/shield/app_info.gd")
const VERSION := AppInfo.VERSION

## Export folder chosen in the UI. When set it is used as it is: a folder that cannot be written
## makes the export fail visibly instead of silently going somewhere else.
static var export_override: String = ""

static func directory() -> String:
	if not export_override.is_empty():
		return export_override
	var project := ProjectSettings.globalize_path("res://")
	var path := project.path_join("exports")
	if OS.has_feature("template"):
		path = OS.get_executable_path().get_base_dir().path_join("exports")
	var error := DirAccess.make_dir_recursive_absolute(path)
	if error != OK:
		path = ProjectSettings.globalize_path("user://exports")
		DirAccess.make_dir_recursive_absolute(path)
	return path

static func stamp() -> String:
	return Time.get_datetime_string_from_system().replace(":", "-") + "-" + str(Time.get_ticks_msec())

static func clean_json(value: Variant) -> Variant:
	if value is float and not is_finite(value):
		return null
	if value is Dictionary:
		var out := {}
		for key in value:
			out[key] = clean_json(value[key])
		return out
	if value is Array:
		var out: Array = []
		for item in value:
			out.append(clean_json(item))
		return out
	return value

## Atomic: the data goes to a temp file next to the target and is renamed over it, so a failed or
## interrupted write never leaves a half-written settings or recording file behind.
static func write_json(path: String, value: Dictionary) -> String:
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return "Cannot write " + path
	file.store_string(JSON.stringify(clean_json(value), "	", true, true))
	file.flush()
	var failed := file.get_error() != OK
	file.close()
	if failed:
		DirAccess.remove_absolute(temp)
		return "Write failed: " + path
	var renamed := DirAccess.rename_absolute(temp, path)
	if renamed != OK and FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
		renamed = DirAccess.rename_absolute(temp, path)
	if renamed != OK:
		DirAccess.remove_absolute(temp)
		return "Write failed: " + path
	return ""

static func read_json(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"error": "Cannot read " + path}
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK or not parser.data is Dictionary:
		return {"error": "Invalid JSON object: " + parser.get_error_message()}
	return parser.data

static func metadata(c: Dictionary, frozen_domain: Dictionary = {}) -> Dictionary:
	var inlet: float = (Config.domain(c) if frozen_domain.is_empty() else frozen_domain).xmin
	var out := {"schema": "solar-wind-lab/1", "app_version": VERSION, "godot": Engine.get_version_info().string, "model": "prescribed-field-2D3V-nonrelativistic", "units": "SI", "config": c, "solar_source": {"mode": c.get("source_mode","Local boundary"), "solar_radius_m": EM.RSUN, "inlet_x_m": inlet, "surface_to_inlet_m": Solar.flight_distance(c,inlet), "first_arrival_s": Solar.first_arrival(c,inlet), "quiet_arrival_s": Solar.quiet_arrival(c,inlet), "storm_arrival_s": Solar.storm_arrival(c,inlet), "transport": "radial constant terminal-speed bulk advection; local Maxwellian boundary resampling; no coronal acceleration/MHD", "visual_scale": "global distance axis compressed and object glyphs enlarged; local coordinates remain SI"}, "measurement": {"plane_x_m": c.measurement_x_r * c.radius_m, "half_height_m": c.measurement_halfheight_r * c.radius_m, "extrusion_depth_m": 1.0, "direction": "+x; first accepted crossing per tracer", "species": "ions" if c.species != "Electrons" else "electrons", "window_start_s": Solar.first_arrival(c,inlet), "flux": "sum(macroparticle weight) / area / measurement_elapsed_s", "energy_flux": "sum(weight * m * |v|^2 / 2) / area / measurement_elapsed_s", "interpretation": "local finite-domain cumulative flux, not global protection"}, "limitations": ["No self-consistent MHD, charge/current feedback, reconnection, induced magnetospheres or atmosphere", "vz evolves but z position is fixed at zero", "Analytical boundaries do not exert forces", "Finite open transverse boundaries; oblique/thermal side inflow omitted", "Solar launch initializes the local domain empty; legacy Local boundary mode fills it uniformly", "Global transport carries bulk fronts, not individual Lorentz trajectories or solar-wind acceleration", "CME is a prescribed propagating slab; induced Faraday electric fields omitted"]}
	out.limitations[0] = "No self-consistent MHD, charge/current feedback, dynamic reconnection, induced magnetospheres or atmosphere"
	out.measurement["kind"] = c.get("measurement_kind", "gate")
	if c.get("measurement_kind", "gate") == "planet_disk":
		out.measurement["interpretation"] = "planet disk particle flux at x=-1.05 Rp, half-height 1 Rp; 2D extrusion, not global protection"
	return out

static func save_config(path: String, c: Dictionary) -> String:
	return write_json(path, {"schema": "solar-wind-config/1", "config": c})

static func load_config(path: String) -> Dictionary:
	var data := read_json(path)
	if data.has("error"):
		return data
	if data.get("schema") != "solar-wind-config/1" or not data.get("config") is Dictionary:
		return {"error": "Unsupported configuration schema"}
	data.config = Config.migrate(data.config)
	var error := Config.validate(data.config)
	return {"error": error} if not error.is_empty() else {"config": data.config}
