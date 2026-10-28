extends RefCounted
const Config = preload("res://scripts/model/config.gd")
const Solar = preload("res://scripts/physics/solar_source.gd")
const EM = preload("res://scripts/physics/em.gd")
const VERSION := "1.2.0"

static func directory() -> String:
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

static func write_json(path: String, value: Dictionary) -> String:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return "Cannot write " + path
	file.store_string(JSON.stringify(clean_json(value), "\t", true, true))
	file.flush()
	return "" if file.get_error() == OK else "Write failed: " + path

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
	var out := {"schema": "solar-wind-lab/1", "app_version": VERSION, "godot": Engine.get_version_info().string, "model": "prescribed-field-2D3V-nonrelativistic", "units": "SI", "config": c, "solar_source": {"mode": c.get("source_mode","Local boundary"), "solar_radius_m": EM.RSUN, "inlet_x_m": inlet, "surface_to_inlet_m": Solar.flight_distance(c,inlet), "first_arrival_s": Solar.first_arrival(c,inlet), "quiet_arrival_s": Solar.quiet_arrival(c,inlet), "storm_arrival_s": Solar.storm_arrival(c,inlet), "transport": "radial constant terminal-speed bulk advection; local Maxwellian boundary resampling; no coronal acceleration/MHD", "visual_scale": "global distance axis compressed and object glyphs enlarged; local coordinates remain SI"}, "measurement": {"plane_x_m": c.measurement_x_r * c.radius_m, "half_height_m": c.measurement_halfheight_r * c.radius_m, "extrusion_depth_m": 1.0, "direction": "+x; first accepted crossing per tracer", "species": "ions" if c.species != "Electrons" else "electrons", "window_start_s": Solar.first_arrival(c,inlet), "flux": "sum(macroparticle weight) / area / measurement_elapsed_s", "energy_flux": "sum(weight * m * |v|^2 / 2) / area / measurement_elapsed_s", "comparison": "paired seed, identical source sampling; fields differ only by artificial source", "interpretation": "local finite-domain cumulative flux, not global protection"}, "limitations": ["No self-consistent MHD, charge/current feedback, reconnection, induced magnetospheres or atmosphere", "vz evolves but z position is fixed at zero", "Analytical boundaries do not exert forces", "Finite open transverse boundaries; oblique/thermal side inflow omitted", "Solar launch initializes the local domain empty; legacy Local boundary mode fills it uniformly", "Global transport carries bulk fronts, not individual Lorentz trajectories or solar-wind acceleration", "CME is a prescribed propagating slab; induced Faraday electric fields omitted"]}
	out["field_model"] = c.get("field_model", "vacuum")
	out.limitations[0] = "No self-consistent MHD, charge/current feedback, dynamic reconnection, induced magnetospheres or atmosphere"
	out["reconnection_entry"] = c.get("reconnection_entry", "off")
	if out.reconnection_entry == "literature":
		out["reconnection_approximation"] = {"rate_proxy": 0.1, "clock_factor": "sin^2(clock/2); clock=atan2(IMF local z, IMF local y), +y north", "angular_window_deg": 30.0, "scope": "static fitted normal-field proxy; 30 degrees is a published subsolar analysis window, not a measured universal width; no self-consistent reconnection or validated mass transfer"}
	out.measurement["kind"] = c.get("measurement_kind", "gate")
	if c.get("measurement_kind", "gate") == "planet_disk":
		out.measurement["interpretation"] = "planet disk particle flux at x=-1.05 Rp, half-height 1 Rp; 2D extrusion, not global protection"
	if c.get("measurement_kind", "gate") == "planet_exposure":
		out.measurement = {"kind": "planet_exposure", "curve": "r=r0*(2/(1+cos(theta)))^0.58+0.3*Rp; |theta|<pi/2", "offset_direction": "radial, not surface-normal", "extrusion_depth_m": 1.0, "direction": "first inward crossing per tracer", "species": "ions" if c.species != "Electrons" else "electrons", "normalization": "integral(curve_length_m * 1m dt) over measurement epoch", "flux": "sum(weight) / measured_area_time", "energy_flux": "sum(weight*m*|v|^2/2) / measured_area_time", "comparison": "paired seed, same planet boundary and incoming sample; satellite OFF/ON", "interpretation": "local dayside magnetosphere exposure; not global planetary protection"}
		if c.get("shadow_pressure_enabled", false): out.measurement.comparison = "paired seed and incoming sample; OFF upstream boundary, ON quasi-static feedback boundary; each flux normalized by its own area-time"
	if c.get("field_model", "vacuum") == "confined":
		out.limitations.erase("Analytical boundaries do not exert forces")
		out.limitations.append("Shue-shaped imposed boundary changes E/B; least-squares image currents fit only the z=0 meridian, retain residual normal B and do not model magnetosheath slowing")
	return out

static func export_run(sim: RefCounted, prefix: String = "run") -> Dictionary:
	var base := directory().path_join(prefix + "-" + stamp())
	var rows: Array = sim.history.filter(func(row): return row.time_s <= sim.on.time_s and int(row.get("segment",0))<=sim.live_events.size()).duplicate(true)
	var current: Dictionary = sim.current_row()
	current["measurement_start_s"] = sim.on.measurement_epoch_s
	current["segment"] = sim.live_events.size()
	if rows.is_empty() or absf(rows.back().time_s - current.time_s) > 1e-10:
		rows.append(current)
	var file := FileAccess.open(base + ".csv", FileAccess.WRITE)
	if file == null:
		return {"error": "Cannot open CSV output"}
	var columns: Array = current.keys()
	file.store_csv_line(PackedStringArray(columns))
	for row in rows:
		var values := PackedStringArray()
		for key in columns:
			var v: Variant = row.get(key)
			values.append("" if v == null or (v is float and not is_finite(v)) else JSON.stringify(v, "", true, true))
		file.store_csv_line(values)
	file.flush()
	if file.get_error() != OK:
		return {"error": "CSV write failed"}
	var info := metadata(sim.config, sim.on.fields.domain())
	info["initial_config"] = sim.initial_config
	info["parameter_events"] = sim.live_events
	info["fixed_domain"] = sim.on.fields.domain()
	info.measurement.window_start_s = sim.on.measurement_epoch_s
	info["samples"] = rows.size()
	info["final_state"] = sim.snapshot()
	info["magnetosphere_entry"] = {"definition": "first inward crossing of the 1.5 Rp circle, divided by first inward crossings of the dayside exposure curve in the same measurement window; weighted counts", "latitude": "asin(position unit vector dot planetary dipole axis)", "day": "x < 0; Sun is at negative x", "scope": "2D spatial meridian, 3 velocity components; no global mass-entry efficiency", "off": sim.off.entry_summary(), "on": sim.on.entry_summary()}
	var error := write_json(base + ".json", info)
	if not error.is_empty(): return {"error": error}
	var entry_file := FileAccess.open(base + "-entry.csv", FileAccess.WRITE)
	if entry_file == null: return {"error": "Cannot open entry CSV output"}
	entry_file.store_csv_line(PackedStringArray(["branch", "latitude_deg", "day", "weight", "boundary_theta_deg", "boundary_bn_ratio", "boundary_vz_fraction"]))
	for branch in [["OFF", sim.off], ["ON", sim.on]]:
		for event in branch[1].entry_events:
			var values := PackedStringArray([branch[0]])
			for key in ["latitude_deg", "day", "weight", "boundary_theta_deg", "boundary_bn_ratio", "boundary_vz_fraction"]:
				var value: Variant = event.get(key)
				values.append("" if value == null else str(value))
			entry_file.store_csv_line(values)
	entry_file.flush()
	if entry_file.get_error() != OK: return {"error": "Entry CSV write failed"}
	return {"csv": base + ".csv", "json": base + ".json", "entry_csv": base + "-entry.csv"}

static func save_config(path: String, c: Dictionary) -> String:
	return write_json(path, {"schema": "solar-wind-config/1", "config": c})

static func export_latitude(sim: RefCounted) -> Dictionary:
	var base: String=directory().path_join("latitude-"+stamp())
	var file:=FileAccess.open(base+".csv",FileAccess.WRITE)
	if file==null:return {"error":"Cannot create latitude CSV"}
	var off: Array=sim.off.latitude_rows()
	var on: Array=sim.on.latitude_rows()
	file.store_csv_line(PackedStringArray(["latitude_center_deg","off_samples","on_samples","off_number","on_number","off_particle_flux_m2_s","on_particle_flux_m2_s","off_energy_flux_w_m2","on_energy_flux_w_m2"]))
	for i in range(18):
		var values:=PackedStringArray()
		for value in [on[i].latitude_deg,off[i].samples,on[i].samples,off[i].number,on[i].number,off[i].particle_flux_m2_s,on[i].particle_flux_m2_s,off[i].energy_flux_w_m2,on[i].energy_flux_w_m2]:values.append(str(value) if is_finite(float(value)) else "")
		file.store_csv_line(values)
	file.flush()
	var error: String=write_json(base+".json",{"schema":"solar-wind-latitude/1","config":sim.config,"time_s":sim.on.time_s,"measurement_epoch_s":sim.on.measurement_epoch_s,"bin_width_deg":10,"latitude_definition":"atan2(y, abs(x)) on the 2D meridian; +y is north","area_definition":"two meridian arcs: 2*R*(10deg in radians)*1m extrusion depth; not a full 3D latitude ring","species":"ions" if sim.config.species!="Electrons" else "electrons","off":off,"on":on,"limitations":"prescribed fields; no atmosphere, reconnection or global latitudinal prediction"})
	return {"error":error} if not error.is_empty() else {"csv":base+".csv","json":base+".json"}

static func load_config(path: String) -> Dictionary:
	var data := read_json(path)
	if data.has("error"):
		return data
	if data.get("schema") != "solar-wind-config/1" or not data.get("config") is Dictionary:
		return {"error": "Unsupported configuration schema"}
	data.config = Config.migrate(data.config)
	var error := Config.validate(data.config)
	return {"error": error} if not error.is_empty() else {"config": data.config}

static func save_recording(path: String, sim: RefCounted) -> String:
	if sim.frames.is_empty():
		return "No recording available"
	var data := metadata(sim.initial_config, sim.on.fields.domain())
	data.schema = "solar-wind-recording/1"
	data["capture_hz"] = 15
	data["capture_policy"] = "completed particle step or analytical empty-domain transport segment; physical step_index and analytical_segments are separate; actual timestamps stored"
	# Godot's JSON decimal parser may round a Float64 by one ULP. The lossless
	# Variant payload preserves exact numerical/RNG state without executable objects.
	data["state_encoding"] = "Godot Variant bytes (objects disabled), base64"
	data["config_base64"] = Marshalls.raw_to_base64(var_to_bytes(sim.initial_config))
	data["origin_base64"] = Marshalls.raw_to_base64(var_to_bytes(sim.record_origin))
	data["origin_step"] = sim.record_initial_step
	var frames: Array = []
	for frame in sim.frames:
		frames.append({"step": frame.step, "time_s": frame.state.on.time_s, "state_base64": Marshalls.raw_to_base64(var_to_bytes(frame.state)), "telemetry": frame.telemetry})
	data["frames"] = frames
	return write_json(path, data)

static func validate_snapshot(state: Variant) -> String:
	if not state is Dictionary or not state.has_all(["off", "on", "step_index"]):
		return "Invalid paired state"
	if not (state.step_index is float or state.step_index is int) or state.step_index < 0 or state.step_index != floorf(state.step_index):
		return "Invalid recorded step index"
	var segments: Variant = state.get("analytical_segments", 0)
	if not (segments is float or segments is int) or not is_finite(float(segments)) or segments < 0 or segments != floorf(segments):
		return "Invalid recorded analytical segment count"
	if state.has("config"):
		if not state.config is Dictionary:
			return "Invalid frame configuration"
		var config_error := Config.validate(Config.migrate(state.config))
		if not config_error.is_empty():
			return config_error
	if state.has("fixed_domain"):
		if not state.fixed_domain is Dictionary or not state.fixed_domain.has_all(["xmin", "xmax", "height"]):
			return "Invalid fixed domain"
		for value in state.fixed_domain.values():
			if not (value is float or value is int) or not is_finite(float(value)):
				return "Invalid fixed domain value"
		if state.fixed_domain.xmin >= state.fixed_domain.xmax or state.fixed_domain.height <= 0:
			return "Invalid fixed domain dimensions"
	if state.has("live_events") and (not state.live_events is Array or state.live_events.size() > 1024):
		return "Invalid live parameter events"
	for branch in [state.off, state.on]:
		if branch is Dictionary and branch.has("compute_backend_actual") and not branch.compute_backend_actual is String:return "Invalid numerical backend metadata"
		if branch is Dictionary and branch.has("latitude_number"):
			for key in ["latitude_number","latitude_energy","latitude_samples"]:
				if not branch.get(key) is Array or branch[key].size()!=18:return "Invalid latitude-bin array"
				for value in branch[key]:
					if not (value is float or value is int) or not is_finite(float(value)) or value<0:return "Invalid latitude-bin value"
		if branch is Dictionary and branch.has("measurement_epoch_s") and (not (branch.measurement_epoch_s is float or branch.measurement_epoch_s is int) or not is_finite(float(branch.measurement_epoch_s)) or branch.measurement_epoch_s < 0):
			return "Invalid measurement epoch"
		if not branch is Dictionary or not branch.has_all(["time_s", "rng_state", "emission_remainder", "next_id", "number", "energy_j", "crossings", "deflection_sum", "impacts", "impact_points", "max_gyro", "injected", "particles"]):
			return "Incomplete recorded state"
		if not branch.rng_state is String or not branch.rng_state.is_valid_int():
			return "Invalid recorded random-generator state"
		if branch.has("expired_tracers"):
			var expired: Variant=branch.expired_tracers
			if not (expired is float or expired is int) or not is_finite(float(expired)) or expired<0 or floorf(float(expired))!=expired:
				return "Invalid recorded expiry counter"
		for key in ["time_s", "emission_remainder", "next_id", "number", "energy_j", "crossings", "deflection_sum", "impacts", "max_gyro", "injected"]:
			if not (branch[key] is float or branch[key] is int) or not is_finite(float(branch[key])) or branch[key] < 0.0:
				return "Invalid recorded value: " + key
		if not branch.particles is Array or branch.particles.size() > 10000 or not branch.impact_points is Array:
			return "Invalid recorded particle array"
		for point in branch.impact_points:
			if not point is Array or point.size() != 2:
				return "Invalid recorded impact point"
			for v in point:
				if not (v is float or v is int) or not is_finite(float(v)):
					return "Invalid recorded impact coordinates"
		for p in branch.particles:
			if not p is Dictionary or not p.has_all(["id", "p", "v", "initial_v", "mass", "charge", "weight", "kind", "measured"]):
				return "Incomplete recorded particle"
			for key in ["p", "v", "initial_v"]:
				if not p[key] is Array or p[key].size() != 3:
					return "Invalid recorded vector"
				for v in p[key]:
					if not (v is float or v is int) or not is_finite(float(v)):
						return "Non-finite recorded vector"
			for key in ["mass", "charge", "weight", "id"]:
				if not (p[key] is float or p[key] is int) or not is_finite(float(p[key])):
					return "Invalid recorded particle property"
			if p.mass <= 0.0 or p.weight < 0.0 or not p.measured is bool or not p.kind in ["Protons", "Electrons"]:
				return "Invalid recorded particle properties"
			if p.has("born_time_s") and (not (p.born_time_s is float or p.born_time_s is int) or not is_finite(float(p.born_time_s)) or p.born_time_s>branch.time_s):
				return "Invalid recorded particle birth time"
	return ""

static func load_recording(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 268435456:
		return {"error": "Recording is unreadable or exceeds 256 MiB"}
	file.close()
	var data := read_json(path)
	if data.has("error"):
		return data
	if data.get("schema") != "solar-wind-recording/1" or not data.get("config") is Dictionary or not data.get("frames") is Array or not data.has_all(["origin_base64", "origin_step", "config_base64"]):
		return {"error": "Unsupported or incomplete recording"}
	if not data.origin_base64 is String or not data.config_base64 is String:
		return {"error": "Invalid lossless recording payload"}
	data.config = bytes_to_var(Marshalls.base64_to_raw(data.config_base64))
	data["origin"] = bytes_to_var(Marshalls.base64_to_raw(data.origin_base64))
	if not data.config is Dictionary:
		return {"error": "Invalid recorded configuration payload"}
	data.config = Config.migrate(data.config)
	var error := Config.validate(data.config)
	if not error.is_empty():
		return {"error": error}
	if data.frames.is_empty() or data.frames.size() > 900:
		return {"error": "Recording must contain 1–900 frames"}
	error = validate_snapshot(data.origin)
	if not error.is_empty():
		return {"error": error}
	var previous_time := -1.0
	for frame in data.frames:
		if not frame is Dictionary or not frame.has_all(["step", "state_base64", "telemetry"]) or not frame.telemetry is Dictionary or not frame.state_base64 is String:
			return {"error": "Incomplete recording frame"}
		frame["state"] = bytes_to_var(Marshalls.base64_to_raw(frame.state_base64))
		for key in frame.telemetry:
			if frame.telemetry[key] == null:
				frame.telemetry[key] = NAN
		if not frame.telemetry.has_all(["time_s", "particle_flux_m2_s", "off_particle_flux_m2_s", "dynamic_pressure_pa"]):
			return {"error": "Recording telemetry is incomplete"}
		for key in frame.telemetry:
			var value: Variant = frame.telemetry[key]
			if key == "field_model":
				if value not in ["vacuum", "confined"]: return {"error": "Invalid recorded telemetry field model"}
			elif key == "measurement_kind":
				if value not in ["gate", "planet_disk", "planet_exposure"]: return {"error": "Invalid recorded telemetry measurement kind"}
			elif not (value is float or value is int):
				return {"error": "Recording telemetry must be numeric, null, or a recognized model/measurement label"}
		error = validate_snapshot(frame.state)
		if not error.is_empty():
			return {"error": error}
		if frame.state.on.time_s < previous_time or frame.state.on.time_s != frame.state.off.time_s:
			return {"error": "Recording timestamps must be ordered and paired"}
		previous_time = frame.state.on.time_s
	return data
