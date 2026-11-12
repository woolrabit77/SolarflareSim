extends RefCounted
const Confined = preload("res://scripts/shield/confined_field.gd")
const CurvedFit = preload("res://scripts/shield/curved_shield_fit.gd")
## c[0..49]: original ABI, unchanged. New named slots:
const FIELD_MODEL: int = 50
const PLANET_QUIET: int = 51
const PLANET_STORM: int = 52
const PLANET_ABSENT: int = 53
const SATELLITE_QUIET: int = 54
const SATELLITE_STORM: int = 55
const SATELLITE_ABSENT: int = 56
const SHUE_ALPHA: int = 57
const MEASUREMENT_KIND: int = 58
const EXPOSURE_OFFSET: int = 59
const IMAGE_POSITIONS: int = 60 # 17 x/y normalized positions
const PLANET_IMAGES_QUIET: int = 94 # 17 x/y/z moments per phase
const PLANET_IMAGES_STORM: int = 145
const SATELLITE_IMAGES_QUIET: int = 196
const SATELLITE_IMAGES_STORM: int = 247
const PRESSURE_PROBE_ENABLED: int = 298
const PRESSURE_PROBE_X: int = 299
const PRESSURE_PROBE_HALFHEIGHT: int = 300
const SATELLITE_ABSORBING: int = 301
const CONSTANT_COUNT: int = 302
## Particle slots 24..38 carry diagnostic state and events, shared with kernel_model.h.
const PARTICLE_STRIDE: int = 39
const BATCH_HEADER: int = 16
const BATCH_PARTICLE_STRIDE: int = PARTICLE_STRIDE + 2
const BATCH_EVENT_STRIDE: int = BATCH_PARTICLE_STRIDE + 1
## CPU and CUDA execute the same Float64 subcycled Boris kernel.
var kernel: RefCounted
var constants:=PackedFloat64Array()
var sources:=PackedFloat64Array()
var backend_label: String="GDScript Float64"
var multi_kernel_us: int = 0

func _init() -> void:
	if ClassDB.class_exists("SolarWindKernel"): kernel=ClassDB.instantiate("SolarWindKernel")

func configure(c: Dictionary,shield: bool) -> void:
	constants=PackedFloat64Array([
		c.radius_m,c.planet_b_t,c.planet_angle_deg,c.planet_elevation_deg,c.distance_au,c.speed_m_s,c.density_1au_m3,c.temperature_1au_k,c.electron_temperature_1au_k,c.imf_1au_t,c.imf_angle_deg,c.imf_elevation_deg,c.wind_angle_deg,c.ion_mass_kg,c.ion_charge_c,
		c.sat_moment_am2,c.sat_angle_deg,c.sat_elevation_deg,c.sat_radius_m,c.sat_ampere_turns,c.sat_distance_m,c.sat_y_m,["Fixed axis","L1 region","GEO orbit"].find(c.placement),c.orbit_phase_deg,c.mass_kg,["Dipole","Toroidal","Multipole","Custom"].find(c.geometry),float(c.planet_field_enabled),float(c.satellite_enabled),float(shield),float(c.source_mode=="Solar launch"),
		float(c.storm_enabled),c.storm_start_s,c.storm_duration_s,c.storm_speed_m_s,c.storm_density_factor,c.storm_b_factor,c.storm_temperature_factor,c.storm_imf_angle_deg,0,0,0,0,c.dt_s,c.gyro_limit_rad,c.max_substeps,c.measurement_x_r,c.measurement_halfheight_r,float(c.species=="Electrons"),0,c.custom_sources.size()
	])
	var model := Confined.new(c) if c.get("field_model", "vacuum") == "confined" else null
	constants.append(float(model != null))
	constants.append_array(model.planet_r0 if model != null else PackedFloat64Array([0, 0, INF]))
	constants.append_array(model.satellite_r0 if model != null else PackedFloat64Array([0, 0, INF]))
	constants.append(Confined.ALPHA)
	constants.append(float(c.get("measurement_kind", "gate") == "planet_exposure"))
	constants.append(0.3 * c.radius_m)
	if model != null:
		for point in CurvedFit.table().image_positions: constants.append_array(PackedFloat64Array(point))
		for values in [model.planet_images[0], model.planet_images[1], model.satellite_images[0], model.satellite_images[1]]: constants.append_array(values)
	else:
		constants.resize(PRESSURE_PROBE_ENABLED)
	constants.append(float(c.get("pressure_probe_enabled", false)))
	constants.append(c.get("pressure_probe_x_m", 0.0))
	constants.append(c.get("pressure_probe_halfheight_m", 0.0))
	constants.append(float(c.get("satellite_absorbing", false)))
	sources=PackedFloat64Array()
	for source in c.custom_sources: sources.append_array(PackedFloat64Array([source.x_m,source.y_m,source.radius_m,source.moment_am2,source.angle_deg,source.elevation_deg]))

func enabled(c: Dictionary) -> bool:
	return kernel!=null and c.get("compute_backend","GDScript")!="GDScript"

static func pack_batch_particle(target: PackedFloat64Array, offset: int, p: Dictionary, default_birth: float) -> void:
	var position: PackedFloat64Array = p.p; var velocity: PackedFloat64Array = p.v; var initial: PackedFloat64Array = p.initial_v
	for i in range(3): target[offset + i] = position[i]; target[offset + 3 + i] = velocity[i]; target[offset + 6 + i] = initial[i]
	target[offset + 9] = p.mass; target[offset + 10] = p.charge; target[offset + 11] = p.weight
	target[offset + 12] = float(p.kind == "Electrons"); target[offset + 13] = float(p.measured); target[offset + 14] = p.id
	target[offset + 24] = float(p.get("entry_shell_seen", false)); target[offset + 25] = float(p.get("entry_boundary_seen", false))
	target[offset + 26] = p.get("entry_boundary_theta_deg", 0.0); target[offset + 27] = p.get("entry_boundary_bn_ratio", 0.0); target[offset + 28] = p.get("entry_boundary_vz_fraction", 0.0)
	target[offset + 32] = float(p.get("entry_exposure_seen", false))
	target[offset + PARTICLE_STRIDE] = p.get("born_time_s", default_birth)
	target[offset + PARTICLE_STRIDE + 1] = p.get("source_y_m", NAN)

static func unpack_batch_particle(source: PackedFloat64Array, offset: int) -> Dictionary:
	var p := {"id": int(source[offset + 14]), "born_time_s": source[offset + PARTICLE_STRIDE],
		"p": PackedFloat64Array([source[offset], source[offset + 1], source[offset + 2]]),
		"v": PackedFloat64Array([source[offset + 3], source[offset + 4], source[offset + 5]]),
		"initial_v": PackedFloat64Array([source[offset + 6], source[offset + 7], source[offset + 8]]),
		"mass": source[offset + 9], "charge": source[offset + 10], "weight": source[offset + 11],
		"kind": "Electrons" if source[offset + 12] != 0.0 else "Protons", "measured": bool(source[offset + 13])}
	if is_finite(source[offset + PARTICLE_STRIDE + 1]): p["source_y_m"] = source[offset + PARTICLE_STRIDE + 1]
	if bool(source[offset + 24]): p["entry_shell_seen"] = true
	if bool(source[offset + 25]):
		p["entry_boundary_seen"] = true; p["entry_boundary_theta_deg"] = source[offset + 26]
		p["entry_boundary_bn_ratio"] = source[offset + 27]; p["entry_boundary_vz_fraction"] = source[offset + 28]
	if bool(source[offset + 32]): p["entry_exposure_seen"] = true
	return p

func advance_many(c: Dictionary, domain: Dictionary, particles: Variant, injections: Array, attempts: Array, time: float) -> Dictionary:
	if kernel == null or not kernel.has_method("advance_many"): return {"fallback": true}
	var initial_count: int = int(particles.size() / BATCH_PARTICLE_STRIDE) if particles is PackedFloat64Array else particles.size()
	if particles is PackedFloat64Array and particles.size() % BATCH_PARTICLE_STRIDE != 0: return {"error": "Invalid packed particle state."}
	var steps := attempts.size(); var capacity := initial_count + injections.size()
	if steps < 1 or steps > 64 or capacity > 20000: return {"fallback": true}
	var event_capacity := maxi(128, 3 * capacity)
	var state_start := BATCH_HEADER + steps
	var inject_start := state_start + capacity * BATCH_PARTICLE_STRIDE
	var event_start := inject_start + injections.size() * BATCH_EVENT_STRIDE
	var buffer := PackedFloat64Array(); buffer.resize(state_start)
	if particles is PackedFloat64Array: buffer.append_array(particles)
	else:
		buffer.resize(state_start + initial_count * BATCH_PARTICLE_STRIDE)
		for i in range(initial_count): pack_batch_particle(buffer, state_start + i * BATCH_PARTICLE_STRIDE, particles[i], time)
	buffer.resize(event_start + event_capacity * BATCH_EVENT_STRIDE)
	buffer[0] = steps; buffer[1] = initial_count; buffer[2] = injections.size(); buffer[3] = capacity; buffer[4] = event_capacity
	for i in range(steps): buffer[BATCH_HEADER + i] = attempts[i]
	for i in range(injections.size()):
		var at := inject_start + i * BATCH_EVENT_STRIDE
		buffer[at] = injections[i].step
		pack_batch_particle(buffer, at + 1, injections[i].particle, time)
	constants[38] = domain.xmin; constants[39] = domain.xmax; constants[40] = domain.height; constants[41] = time
	var kernel_start := Time.get_ticks_usec()
	var output: Variant = kernel.call("advance_many", constants, sources, buffer)
	if c.get("profile_multi", false): multi_kernel_us += Time.get_ticks_usec() - kernel_start
	if c.has("kernel_capture_dir"): _capture_call(c, buffer, output)
	backend_label = kernel.call("backend")
	if not output is PackedFloat64Array or output.size() != buffer.size(): return {"error": "Native multi-step kernel rejected the batch."}
	var error := int(output[5])
	if error == 101 or error == 103: return {"fallback": true}
	if error != 0:
		var messages := {2: "Numerical step underflow", 3: "Nonrelativistic validity limit/non-finite state", 102: "Population budget exceeded"}
		return {"error": messages.get(error, "Native multi-step error " + str(error))}
	var survivors: PackedFloat64Array = output.slice(state_start, state_start + int(output[7]) * BATCH_PARTICLE_STRIDE)
	var events: Array = []
	for i in range(int(output[6])):
		var at := event_start + i * BATCH_EVENT_STRIDE
		var offset := at + 1
		var p := unpack_batch_particle(output, offset)
		var entry := {}
		if bool(output[offset + 29]):
			entry = {"latitude_deg": output[offset + 30], "day": bool(output[offset + 31]), "weight": p.weight, "boundary_theta_deg": p.get("entry_boundary_theta_deg"), "boundary_bn_ratio": p.get("entry_boundary_bn_ratio"), "boundary_vz_fraction": p.get("entry_boundary_vz_fraction")}
		var overflow := int(output[offset + 15]) == 1
		events.append({"time_s": output[at], "particle": p, "overflow": overflow, "alive": bool(output[offset + 16]) and not overflow, "hit": bool(output[offset + 17]), "satellite_hit": bool(output[offset + 38]), "elapsed": output[offset + 23], "number": output[offset + 18], "energy": output[offset + 19], "count": int(output[offset + 20]), "deflection": output[offset + 21], "gyro": output[offset + 22], "entry_event": entry, "exposure_event": bool(output[offset + 33]), "probe_number": output[offset + 35], "probe_momentum": output[offset + 36], "probe_count": int(output[offset + 37])})
	return {"packed_particles": survivors, "events": events, "expired": int(output[8]), "injected": int(output[9]), "particle_steps": int(output[10]), "max_gyro": output[11], "time_s": output[12]}

## Opt-in fixture capture for native/kernel_replay.c. Raw little-endian Float64
## files per call: constants, sources, input buffer, output buffer. The zero-filled
## tail of the event region is dropped (the replay tool restores it).
func _capture_call(c: Dictionary, input: PackedFloat64Array, output: Variant) -> void:
	var seen: int = int(Engine.get_meta("kernel_capture_seen", 0))
	Engine.set_meta("kernel_capture_seen", seen + 1)
	var index: int = int(Engine.get_meta("kernel_capture_index", 0))
	if seen < int(c.get("kernel_capture_skip", 0)) or index >= int(c.get("kernel_capture_max", 8)) or not output is PackedFloat64Array: return
	Engine.set_meta("kernel_capture_index", index + 1)
	var dir: String = c.kernel_capture_dir
	DirAccess.make_dir_recursive_absolute(dir)
	var stem := dir.path_join("call%03d_" % index)
	var used: int = BATCH_HEADER + int(input[0]) + int(input[3]) * BATCH_PARTICLE_STRIDE + int(input[2]) * BATCH_EVENT_STRIDE
	var parts := {"constants": constants, "sources": sources, "input": input.slice(0, used), "output": (output as PackedFloat64Array).slice(0, used + int(output[6]) * BATCH_EVENT_STRIDE)}
	for key in parts:
		var f := FileAccess.open(stem + key + ".f64", FileAccess.WRITE)
		if f == null: continue
		f.store_buffer((parts[key] as PackedFloat64Array).to_byte_array()); f.close()

func advance(c: Dictionary,domain: Dictionary,particles: Array,time: float) -> Array:
	constants[38]=domain.xmin
	constants[39]=domain.xmax
	constants[40]=domain.height
	constants[41]=time
	constants[48]=particles.size()
	var packed:=PackedFloat64Array()
	packed.resize(particles.size()*PARTICLE_STRIDE)
	for i in range(particles.size()):
		var p: Dictionary=particles[i]
		var offset: int=i*PARTICLE_STRIDE
		var position: PackedFloat64Array=p.p
		var velocity: PackedFloat64Array=p.v
		var initial: PackedFloat64Array=p.initial_v
		packed[offset]=position[0]
		packed[offset+1]=position[1]
		packed[offset+2]=position[2]
		packed[offset+3]=velocity[0]
		packed[offset+4]=velocity[1]
		packed[offset+5]=velocity[2]
		packed[offset+6]=initial[0]
		packed[offset+7]=initial[1]
		packed[offset+8]=initial[2]
		packed[offset+9]=p.mass
		packed[offset+10]=p.charge
		packed[offset+11]=p.weight
		packed[offset+12]=float(p.kind=="Electrons")
		packed[offset+13]=float(p.measured)
		packed[offset+14]=p.id
		packed[offset+24]=float(p.get("entry_shell_seen", false))
		packed[offset+25]=float(p.get("entry_boundary_seen", false))
		packed[offset+26]=p.get("entry_boundary_theta_deg", 0.0)
		packed[offset+27]=p.get("entry_boundary_bn_ratio", 0.0)
		packed[offset+28]=p.get("entry_boundary_vz_fraction", 0.0)
		packed[offset+32]=float(p.get("entry_exposure_seen", false))
	# On this workload the measured native CPU outperforms FP64 CUDA on RTX 4060.
	# Auto therefore chooses CPU; CUDA remains an explicit, verified option.
	var mode: int=1 if c.compute_backend=="CUDA GPU" else 0
	var output: Variant=kernel.call("advance",constants,sources,packed,mode)
	backend_label=kernel.call("backend")
	if not output is PackedFloat64Array or output.size()!=packed.size(): return [{"error":"Native kernel rejected the batch; state was rolled back."}]
	var results: Array=[]
	for i in range(particles.size()):
		var offset: int=i*PARTICLE_STRIDE
		var error: int=int(output[offset+15])
		var overflow: bool=error==1 and c.get("substep_overflow","error")=="retire"
		if error!=0 and not overflow:
			var messages: Array=["","Substep budget exceeded","Numerical step underflow","Nonrelativistic validity limit/non-finite state","CUDA batch failed: "+backend_label]
			return [{"error":messages[clampi(error,1,4)]+". State was rolled back."}]
		var p: Dictionary=particles[i] if c.get("batch_discard_on_error",false) else particles[i].duplicate()
		p.p=PackedFloat64Array([output[offset],output[offset+1],output[offset+2]])
		p.v=PackedFloat64Array([output[offset+3],output[offset+4],output[offset+5]])
		p.measured=bool(output[offset+13])
		if bool(output[offset+24]): p["entry_shell_seen"] = true
		if bool(output[offset+25]):
			p["entry_boundary_seen"] = true
			p["entry_boundary_theta_deg"] = output[offset+26]
			p["entry_boundary_bn_ratio"] = output[offset+27]
			p["entry_boundary_vz_fraction"] = output[offset+28]
		if bool(output[offset+32]): p["entry_exposure_seen"] = true
		var entry_event := {}
		if bool(output[offset+29]):
			entry_event = {"latitude_deg": output[offset+30], "day": bool(output[offset+31]), "weight": p.weight, "boundary_theta_deg": p.get("entry_boundary_theta_deg"), "boundary_bn_ratio": p.get("entry_boundary_bn_ratio"), "boundary_vz_fraction": p.get("entry_boundary_vz_fraction")}
		results.append({"particle":p,"overflow":overflow,"alive":bool(output[offset+16]) and not overflow,"hit":bool(output[offset+17]),"satellite_hit":bool(output[offset+38]),"elapsed":output[offset+23],"number":output[offset+18],"energy":output[offset+19],"count":int(output[offset+20]),"deflection":output[offset+21],"gyro":output[offset+22],"entry_event":entry_event,"exposure_event":bool(output[offset+33]),"probe_number":output[offset+35],"probe_momentum":output[offset+36],"probe_count":int(output[offset+37])})
	return results
