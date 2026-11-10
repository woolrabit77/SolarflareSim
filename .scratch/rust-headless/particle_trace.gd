extends RefCounted
var oracle_events:Array=[]
var oracle_h:Array=[]
var oracle_retries:Array=[]
## 2D space, 3 velocity components; no self-consistent plasma/current solver.
const EM = preload("res://scripts/physics/em.gd")
const Fields = preload("res://scripts/physics/fields.gd")
const Solar = preload("res://scripts/physics/solar_source.gd")
const Confined = preload("res://scripts/shield/confined_field.gd")
var config: Dictionary
var fields: RefCounted
var shield: bool
var time_s: float = 0.0
var particles: Array = []
var native_batch_particles := PackedFloat64Array()
var native_batch_active := false
var rng := RandomNumberGenerator.new()
var emission_remainder: float = 0.0
var next_id: int = 0
var measured_number: float = 0.0
var measured_energy_j: float = 0.0
var measured_tracers: int = 0
var deflection_sum_deg: float = 0.0
var impacts: int = 0
var satellite_impacts: int = 0
var impact_points: Array = []
var max_gyro_angle: float = 0.0
var last_error: String = ""
var injected_tracers: int = 0
var expired_tracers: int = 0
## Opt-in (config.substep_overflow == "retire"): particles that exhaust the
## substep budget deep in a strong field are removed and counted instead of
## rolling back the whole step. Default behaviour is unchanged.
var overflow_retired: int = 0
var satellite_boundary_overflows: int = 0
var satellite_boundary_unmeasured_overflows: int = 0
var satellite_overflow_samples: Array = []
var active_artificial_field: bool = false
var measurement_epoch_s: float = 0.0
var measured_number_sq: float = 0.0
var measured_energy_sq: float = 0.0
var measured_area_time: float = 0.0
var accelerator:=preload("res://scripts/physics/native_accelerator.gd").new()
const LATITUDE_BINS: int=18
var latitude_number:=PackedFloat64Array()
var latitude_energy:=PackedFloat64Array()
var latitude_samples:=PackedInt32Array()
var entry_exposure_weight: float = 0.0
var entry_exposure_tracers: int = 0
var entry_shell_weight: float = 0.0
var entry_events: Array = []
var pressure_probe_number: float = 0.0
var pressure_probe_momentum: float = 0.0
var pressure_probe_crossings: int = 0

func _init(c: Dictionary, enabled: bool) -> void:
	config = c.duplicate(true)
	if not enabled: config.erase("planet_effective_pressure_pa")
	fields = Fields.new(config)
	shield = enabled
	configure_field()
	measurement_epoch_s = Solar.first_arrival(config, fields.domain().xmin)
	rng.seed = int(config.seed)
	reset_latitude()
	initialize_population()

func reset_latitude() -> void:
	latitude_number.resize(LATITUDE_BINS)
	latitude_energy.resize(LATITUDE_BINS)
	latitude_samples.resize(LATITUDE_BINS)
	latitude_number.fill(0)
	latitude_energy.fill(0)
	latitude_samples.fill(0)

func latitude_rows() -> Array:
	var elapsed: float=maxf(time_s-measurement_epoch_s,0.0)
	# Both meridian arcs, each extruded by 1 m. This is not a spherical ring.
	var area: float=2.0*config.radius_m*PI/LATITUDE_BINS
	var rows: Array=[]
	for i in range(LATITUDE_BINS):
		rows.append({"latitude_deg":-85.0+i*10.0,"samples":latitude_samples[i],"number":latitude_number[i],"energy_j":latitude_energy[i],"particle_flux_m2_s":latitude_number[i]/(area*elapsed) if elapsed>0 else NAN,"energy_flux_w_m2":latitude_energy[i]/(area*elapsed) if elapsed>0 else NAN})
	return rows

func configure_field() -> void:
	fields.config = config
	accelerator.configure(config,shield)
	active_artificial_field = shield and config.get("satellite_enabled", true) and ((config.geometry in ["Dipole", "Multipole"] and config.sat_moment_am2 != 0.0) or (config.geometry == "Toroidal" and config.sat_ampere_turns != 0.0))
	if shield and config.get("satellite_enabled", true) and config.geometry == "Custom":
		for source in config.custom_sources:
			active_artificial_field = active_artificial_field or source.moment_am2 != 0.0

func start_measurement(epoch: float) -> void:
	measurement_epoch_s = epoch
	measured_number = 0.0
	measured_energy_j = 0.0
	measured_tracers = 0
	measured_number_sq = 0.0
	measured_energy_sq = 0.0
	measured_area_time = 0.0
	deflection_sum_deg = 0.0
	impacts = 0
	satellite_impacts = 0
	impact_points = []
	max_gyro_angle = 0.0
	reset_latitude()
	entry_exposure_weight = 0.0
	entry_exposure_tracers = 0
	entry_shell_weight = 0.0
	entry_events = []
	pressure_probe_number = 0.0
	pressure_probe_momentum = 0.0
	pressure_probe_crossings = 0

func entry_summary() -> Dictionary:
	var regions := {}
	for band in ["polar", "mid", "low"]:
		for side in ["day", "night"]: regions[band + "_" + side] = {"count": 0, "weight": 0.0}
	for event in entry_events:
		var latitude: float = absf(event.latitude_deg)
		var band := "polar" if latitude >= 60.0 else ("mid" if latitude >= 45.0 else "low")
		var key: String = band + ("_day" if event.day else "_night")
		regions[key].count += 1
		regions[key].weight += event.weight
	return {"exposure_weight": entry_exposure_weight, "exposure_tracers": entry_exposure_tracers,
		"shell_weight": entry_shell_weight, "shell_tracers": entry_events.size(),
		"ratio": entry_shell_weight / entry_exposure_weight if entry_exposure_weight > 0.0 else NAN,
		"regions": regions, "events": entry_events.duplicate(true)}

func species_list() -> Array:
	if config.species == "Both":
		return ["Protons", "Electrons"]
	return [config.species]

func sample_particle(x: float, initial: bool, species: String) -> Dictionary:
	var dom: Dictionary = fields.domain()
	var w: Dictionary = fields.wind(time_s, x)
	var mass: float = EM.ME if species == "Electrons" else config.ion_mass_kg
	var charge: float = -EM.QE if species == "Electrons" else config.ion_charge_c
	var temp: float = w.electron_temperature if species == "Electrons" else w.temperature
	var sigma := sqrt(EM.KB * temp / mass)
	var velocity := EM.vec(w.u[0] + rng.randfn(0.0, sigma), w.u[1] + rng.randfn(0.0, sigma), rng.randfn(0.0, sigma))
	var y := rng.randf_range(-dom.height, dom.height)
	var length_x: float = dom.xmax - dom.xmin
	var weight: float
	# Per-species quasi-neutral electron density is scaled by ion charge state.
	var density: float = w.density * (config.ion_charge_c / EM.QE if species == "Electrons" else 1.0)
	if initial:
		weight = density * length_x * 2.0 * dom.height / float(config.tracers)
	else:
		# Maxwellian velocity proposals, positive crossing flux carried in the weight.
		var rate: float = float(config.tracers) * config.speed_m_s / length_x
		weight = density * maxf(velocity[0], 0.0) * 2.0 * dom.height / rate
	var particle := {"id": next_id, "born_time_s":time_s, "p": EM.vec(x, y), "source_y_m": y, "v": velocity, "initial_v": velocity.duplicate(), "mass": mass, "charge": charge, "weight": weight, "kind": species, "measured": false}
	next_id += 1
	return particle

func initialize_population() -> void:
	if Solar.enabled(config):
		return
	var dom: Dictionary = fields.domain()
	for i in range(int(config.tracers)):
		var x := rng.randf_range(dom.xmin, dom.xmax)
		# Draw for every species even if a candidate is inside the planet.
		for species in species_list():
			var p := sample_particle(x, true, species)
			if EM.length(p.p) >= config.radius_m:
				particles.append(p)

static func satellite_hit_fraction(old: PackedFloat64Array, next: PackedFloat64Array, center_old: PackedFloat64Array, center_next: PackedFloat64Array, radius: float) -> float:
	var a := EM.add(old, EM.mul(center_old, -1.0))
	var b := EM.add(next, EM.mul(center_next, -1.0))
	if (a[0] > radius and b[0] > radius) or (a[0] < -radius and b[0] < -radius) or (a[1] > radius and b[1] > radius) or (a[1] < -radius and b[1] < -radius): return 2.0
	var dx: float = b[0] - a[0]; var dy: float = b[1] - a[1]
	var denom := dx * dx + dy * dy
	var nearest := clampf(-(a[0] * dx + a[1] * dy) / maxf(denom, 1e-30), 0.0, 1.0)
	var closest := sqrt(pow(a[0] + nearest * dx, 2.0) + pow(a[1] + nearest * dy, 2.0))
	if closest > radius: return 2.0
	var qb: float = 2.0 * (a[0] * dx + a[1] * dy)
	var qc: float = a[0] * a[0] + a[1] * a[1] - radius * radius
	return clampf((-qb - sqrt(maxf(qb * qb - 4.0 * denom * qc, 0.0))) / maxf(2.0 * denom, 1e-30), 0.0, 1.0)

func inside_satellite_boundary(point: PackedFloat64Array, epoch: float) -> bool:
	if not shield or fields.confinement == null or not config.get("satellite_enabled", true): return false
	var center: PackedFloat64Array = fields.satellite_position(epoch)
	var radii: PackedFloat64Array = fields.confinement.radii_at(epoch)
	if fields.confinement.nested(center, radii): return false
	return Confined.contains(EM.add(point, EM.mul(center, -1.0)), radii[1])

func advance_particle(input: Dictionary, dt: float) -> Dictionary:
	oracle_events.clear()
	oracle_h.clear()
	oracle_retries.clear()
	var p: Dictionary = input.duplicate(true)
	var remaining := dt
	var elapsed := 0.0
	var substeps := 0
	var event_number := 0.0
	var event_energy := 0.0
	var event_deflection := 0.0
	var event_count := 0
	var hit := false
	var satellite_hit := false
	var angle_max := 0.0
	var entry_event: Dictionary = {}
	var exposure_event := false
	var probe_number := 0.0
	var probe_momentum := 0.0
	var probe_count := 0
	var dom: Dictionary = fields.domain()
	var qm: float = p.charge / p.mass
	while remaining > dt * 1e-12:
		if substeps >= int(config.max_substeps):
			if config.get("substep_overflow", "error") == "retire":
				oracle_events.append({"kind":"substep_retired","fraction":0.0,"time_s":time_s+elapsed,"substep":substeps})
				return {"particle": p, "alive": false, "hit": false, "satellite_hit": false, "overflow": true, "elapsed": elapsed, "number": event_number, "energy": event_energy, "count": event_count, "deflection": event_deflection, "gyro": angle_max, "entry_event": entry_event, "exposure_event": exposure_event, "probe_number": probe_number, "probe_momentum": probe_momentum, "probe_count": probe_count}
			oracle_events.append({"kind":"error","fraction":0.0,"time_s":time_s+elapsed,"substep":substeps})
			return {"error": "Substep budget exceeded (particle %d, %s). Reduce dt or field strength; state was rolled back." % [p.id, p.kind]}
		var now := time_s + elapsed
		var b: PackedFloat64Array = fields.magnetic(p.p, now, shield)
		var gyro := absf(qm) * EM.length(b)
		var length_scale := maxf(EM.length(p.p), config.radius_m)
		if active_artificial_field:
			var sr: PackedFloat64Array = EM.add(p.p, EM.mul(fields.satellite_position(now), -1.0))
			length_scale = minf(length_scale, maxf(EM.length(sr), config.sat_radius_m * 0.25))
			for source in config.custom_sources if config.geometry == "Custom" else []:
				var rr := EM.add(sr, EM.vec(-source.x_m, -source.y_m))
				length_scale = minf(length_scale, maxf(EM.length(rr), source.radius_m))
		var h := minf(remaining, config.gyro_limit_rad / maxf(gyro, 1e-30))
		length_scale = minf(length_scale, fields.boundary_length_scale(p.p, now, shield))
		h = minf(h, 0.08 * length_scale / maxf(EM.length(p.v), 1.0))
		# Respect both sides of a moving slab discontinuity in the chosen time step.
		var midpoint: PackedFloat64Array
		var wm: Dictionary
		var bm: PackedFloat64Array
		var oracle_retry_count:=0
		for retry in range(12):
			oracle_retry_count=retry+1
			midpoint = EM.add(p.p, EM.mul(p.v, h * 0.5))
			midpoint[2] = 0.0
			wm = fields.wind(now + h * 0.5, midpoint[0], midpoint[1], shield)
			bm = fields.magnetic(midpoint, now + h * 0.5, shield)
			var midgyro := absf(qm) * EM.length(bm)
			if midgyro * h <= config.gyro_limit_rad * 1.001:
				break
			h = minf(h * 0.5, config.gyro_limit_rad / maxf(midgyro, 1e-30))
		oracle_h.append(h)
		oracle_retries.append(oracle_retry_count)
		if h < 1e-16 or not is_finite(h):
			oracle_events.append({"kind":"error","fraction":0.0,"time_s":time_s+elapsed,"substep":substeps})
			return {"error": "Numerical step underflow. State was rolled back."}
		var old_position: PackedFloat64Array = p.p
		var new_velocity := EM.boris_velocity(p.v, wm.e, bm, qm, h)
		var new_position := EM.add(midpoint, EM.mul(new_velocity, h * 0.5))
		new_position[2] = 0.0
		if not is_finite(EM.length(new_velocity)) or EM.length(new_velocity) > 0.1 * 299792458.0:
			oracle_events.append({"kind":"error","fraction":0.0,"time_s":time_s+elapsed,"substep":substeps})
			return {"error": "Nonrelativistic validity limit (v > 0.1 c) or non-finite state. Reduce temperature/field/dt."}
		angle_max = maxf(angle_max, absf(qm) * EM.length(bm) * h)
		# Segment-circle intersection prevents particles tunneling through the planet.
		var dx: float = new_position[0] - old_position[0]
		var dy: float = new_position[1] - old_position[1]
		var denom := dx * dx + dy * dy
		var nearest := clampf(-(old_position[0] * dx + old_position[1] * dy) / maxf(denom, 1e-30), 0.0, 1.0)
		var minimum_r := sqrt(pow(old_position[0] + nearest * dx, 2.0) + pow(old_position[1] + nearest * dy, 2.0))
		var hit_fraction := 2.0
		if minimum_r <= config.radius_m:
			var qb: float = 2.0 * (old_position[0] * dx + old_position[1] * dy)
			var qc: float = pow(EM.length(old_position), 2.0) - config.radius_m * config.radius_m
			hit_fraction = clampf((-qb - sqrt(maxf(qb * qb - 4.0 * denom * qc, 0.0))) / maxf(2.0 * denom, 1e-30), 0.0, 1.0)
		var planet_fraction := hit_fraction
		var satellite_fraction := 2.0
		if config.get("satellite_enabled", true) and config.get("satellite_absorbing", false):
			satellite_fraction = satellite_hit_fraction(old_position, new_position, fields.satellite_position(now), fields.satellite_position(now + h), config.sat_radius_m)
			hit_fraction = minf(hit_fraction, satellite_fraction)
		if config.get("pressure_probe_enabled", false) and old_position[0] < config.pressure_probe_x_m and new_position[0] >= config.pressure_probe_x_m and dx > 0.0:
			var probe_f: float = (config.pressure_probe_x_m - old_position[0]) / dx
			var probe_y: float = old_position[1] + probe_f * dy
			if probe_f <= hit_fraction and absf(probe_y) <= config.pressure_probe_halfheight_m:
				probe_number += p.weight
				probe_momentum += p.weight * p.mass * maxf(lerpf(p.v[0], new_velocity[0], probe_f), 0.0)
				probe_count += 1
				oracle_events.append({"kind":"probe","fraction":probe_f,"time_s":now + probe_f*h,"substep":substeps})
		if config.get("field_model", "vacuum") == "confined" and config.planet_field_enabled:
			if not p.get("entry_exposure_seen", false):
				var exposure_f: float = fields.confinement.crossing_fraction(old_position, new_position, now, h)
				if exposure_f <= hit_fraction and exposure_f <= 1.0:
					p["entry_exposure_seen"] = true
					exposure_event = true
					oracle_events.append({"kind":"exposure","fraction":exposure_f,"time_s":now + exposure_f*h,"substep":substeps})
			if not p.get("entry_boundary_seen", false):
				var boundary_f: float = fields.confinement.boundary_crossing_fraction(old_position, new_position, now, h)
				if boundary_f <= hit_fraction and boundary_f <= 1.0:
					var cross := EM.vec(old_position[0] + boundary_f * dx, old_position[1] + boundary_f * dy)
					var normal := Confined.boundary_normal(cross)
					var inside := EM.add(cross, EM.mul(normal, -1e-8 * config.radius_m))
					var field: PackedFloat64Array = fields.magnetic(inside, now + boundary_f * h, shield)
					p["entry_boundary_seen"] = true
					p["entry_boundary_theta_deg"] = rad_to_deg(atan2(cross[1], -cross[0]))
					p["entry_boundary_bn_ratio"] = absf(EM.dot(field, normal)) / maxf(EM.length(field), 1e-30)
					p["entry_boundary_vz_fraction"] = absf(new_velocity[2]) / maxf(EM.length(new_velocity), 1e-30)
					oracle_events.append({"kind":"boundary","fraction":boundary_f,"time_s":now + boundary_f*h,"substep":substeps})
			if not p.get("entry_shell_seen", false) and EM.length(old_position) > 1.5 * config.radius_m and minimum_r <= 1.5 * config.radius_m:
				var qb: float = 2.0 * (old_position[0] * dx + old_position[1] * dy)
				var qc: float = pow(EM.length(old_position), 2.0) - pow(1.5 * config.radius_m, 2.0)
				var shell_f := clampf((-qb - sqrt(maxf(qb * qb - 4.0 * denom * qc, 0.0))) / maxf(2.0 * denom, 1e-30), 0.0, 1.0)
				if shell_f <= hit_fraction:
					var crossing := EM.vec(old_position[0] + shell_f * dx, old_position[1] + shell_f * dy)
					var axis := EM.direction(config.planet_angle_deg, config.planet_elevation_deg)
					p["entry_shell_seen"] = true
					entry_event = {"latitude_deg": rad_to_deg(asin(clampf(EM.dot(crossing, axis) / maxf(EM.length(crossing), 1e-30), -1.0, 1.0))), "day": crossing[0] < 0.0, "weight": p.weight, "boundary_theta_deg": p.get("entry_boundary_theta_deg"), "boundary_bn_ratio": p.get("entry_boundary_bn_ratio"), "boundary_vz_fraction": p.get("entry_boundary_vz_fraction")}
					oracle_events.append({"kind":"shell","fraction":shell_f,"time_s":now + shell_f*h,"substep":substeps})
		var plane: float = config.measurement_x_r * config.radius_m
		if not p.measured and config.get("measurement_kind", "gate") == "planet_exposure":
			var fraction: float = fields.confinement.crossing_fraction(old_position, new_position, now, h)
			if fraction <= hit_fraction and fraction <= 1.0:
				p.measured = true
				oracle_events.append({"kind":"measurement","fraction":fraction,"time_s":now + fraction*h,"substep":substeps})
				if p.kind == "Protons" or config.species == "Electrons":
					event_number += p.weight
					event_energy += p.weight * 0.5 * p.mass * EM.dot(new_velocity, new_velocity)
					event_deflection = rad_to_deg(acos(clampf(EM.dot(p.initial_v, new_velocity) / maxf(EM.length(p.initial_v) * EM.length(new_velocity), 1e-30), -1.0, 1.0)))
					event_count += 1
		elif not p.measured and old_position[0] < plane and new_position[0] >= plane and dx > 0.0:
			var f := (plane - old_position[0]) / dx
			var crossing_y: float = old_position[1] + f * dy
			if f <= hit_fraction and absf(crossing_y) <= config.measurement_halfheight_r * config.radius_m:
				p.measured = true
				oracle_events.append({"kind":"measurement","fraction":f,"time_s":now + f*h,"substep":substeps})
				# Flux telemetry refers to ions unless electron-only mode is selected.
				if p.kind == "Protons" or config.species == "Electrons":
					event_number += p.weight
					event_energy += p.weight * 0.5 * p.mass * EM.dot(new_velocity, new_velocity)
					event_deflection = rad_to_deg(acos(clampf(EM.dot(p.initial_v, new_velocity) / maxf(EM.length(p.initial_v) * EM.length(new_velocity), 1e-30), -1.0, 1.0)))
					event_count += 1
		p.p = new_position
		p.v = new_velocity
		if hit_fraction <= 1.0:
			p.p = EM.vec(old_position[0] + hit_fraction * dx, old_position[1] + hit_fraction * dy)
			satellite_hit = satellite_fraction < planet_fraction
			hit = not satellite_hit
			oracle_events.append({"kind":"satellite_impact" if satellite_hit else "planet_impact","fraction":hit_fraction,"time_s":now+hit_fraction*h,"substep":substeps})
			break
		remaining -= h
		elapsed += h
		substeps += 1
		if new_position[0] < dom.xmin or new_position[0] > dom.xmax or absf(new_position[1]) > dom.height:
			break
	var outside: bool = p.p[0] < dom.xmin or p.p[0] > dom.xmax or absf(p.p[1]) > dom.height
	if outside and not hit and not satellite_hit:
		oracle_events.append({"kind":"domain_exit","fraction":1.0,"time_s":time_s+elapsed,"substep":maxi(substeps-1,0)})
	return {"particle": p, "alive": not hit and not satellite_hit and not outside, "hit": hit, "satellite_hit": satellite_hit, "elapsed": elapsed, "number": event_number, "energy": event_energy, "count": event_count, "deflection": event_deflection, "gyro": angle_max, "entry_event": entry_event, "exposure_event": exposure_event, "probe_number": probe_number, "probe_momentum": probe_momentum, "probe_count": probe_count}


func residence_limit_s() -> float:
	# Numerical residence cutoff, not a physical loss mechanism or an Earth impact.
	var dom: Dictionary=fields.domain()
	return 3.0*(dom.xmax-dom.xmin)/config.speed_m_s

func active_particle_count() -> int:
	return int(native_batch_particles.size() / accelerator.BATCH_PARTICLE_STRIDE) if native_batch_active else particles.size()

func flush_batch_particles() -> void:
	if not native_batch_active: return
	particles = []
	for i in range(active_particle_count()): particles.append(accelerator.unpack_batch_particle(native_batch_particles, i * accelerator.BATCH_PARTICLE_STRIDE))
	native_batch_particles = PackedFloat64Array(); native_batch_active = false

func accumulate_result(result: Dictionary, epoch: float) -> void:
	var event_particle: Dictionary = result.particle
	if event_particle.kind == "Protons" or config.species == "Electrons":
		if result.get("probe_number", 0.0) > 0.0:
			pressure_probe_number += result.probe_number; pressure_probe_momentum += result.probe_momentum; pressure_probe_crossings += int(result.get("probe_count", 0))
		if result.get("exposure_event", false): entry_exposure_weight += event_particle.weight; entry_exposure_tracers += 1
		var event: Dictionary = result.get("entry_event", {})
		if not event.is_empty():
			entry_shell_weight += event_particle.weight; entry_events = entry_events.duplicate(); entry_events.append(event)
	if result.get("overflow", false):
		overflow_retired += 1
		var overflow_time: float = epoch + result.get("elapsed", 0.0)
		if inside_satellite_boundary(event_particle.p, overflow_time):
			satellite_boundary_overflows += 1
			if not event_particle.measured: satellite_boundary_unmeasured_overflows += 1
			if config.get("collect_trapped_candidates", false) and satellite_overflow_samples.size() < 100:
				satellite_overflow_samples = satellite_overflow_samples.duplicate()
				satellite_overflow_samples.append({"time_s": overflow_time, "particle": event_particle.duplicate(true)})
	if result.get("satellite_hit", false): satellite_impacts += 1
	if result.hit:
		impacts += 1
		if event_particle.kind == "Protons" or config.species == "Electrons":
			var latitude: float = rad_to_deg(atan2(event_particle.p[1], absf(event_particle.p[0])))
			var bin_index: int = clampi(int(floor((latitude + 90.0) / 10.0)), 0, LATITUDE_BINS - 1)
			latitude_number[bin_index] += event_particle.weight
			latitude_energy[bin_index] += event_particle.weight * 0.5 * event_particle.mass * EM.dot(event_particle.v, event_particle.v)
			latitude_samples[bin_index] += 1
		impact_points.append([event_particle.p[0], event_particle.p[1]])
		if impact_points.size() > 256: impact_points.pop_front()
	measured_number += result.number; measured_energy_j += result.energy
	measured_number_sq += result.number * result.number; measured_energy_sq += result.energy * result.energy
	measured_tracers += result.count; deflection_sum_deg += result.deflection; max_gyro_angle = maxf(max_gyro_angle, result.gyro)

## Experiment-only path; all source candidates are drawn in the original RNG
## order before the same native integrator advances up to 64 macro steps.
func step_many(steps: int) -> Dictionary:
	if steps < 1 or steps > 64 or config.get("compute_backend", "GDScript") == "CUDA GPU" or not accelerator.enabled(config) or config.get("substep_overflow", "error") != "retire" or not config.get("batch_discard_on_error", false): return {"fallback": true}
	var saved_time := time_s; var saved_rng := rng.state; var saved_id := next_id
	var dom: Dictionary = fields.domain(); var remainder := emission_remainder; var area_time := measured_area_time
	var injections: Array = []; var attempts: Array = []
	for k in range(steps):
		var rate: float = float(config.tracers) * config.speed_m_s / (dom.xmax - dom.xmin)
		if not fields.wind(time_s, dom.xmin).present: rate = 0.0
		remainder += rate * config.dt_s
		attempts.append(int(floorf(remainder)) * species_list().size())
		while remainder >= 1.0:
			for species in species_list():
				var p := sample_particle(dom.xmin, false, species)
				if p.weight > 0.0: injections.append({"step": k, "particle": p})
			remainder -= 1.0
		if config.get("measurement_kind", "gate") == "planet_exposure":
			var a: float = measurement_area(time_s); var b: float = measurement_area(time_s + config.dt_s)
			if is_finite(a) and is_finite(b): area_time += 0.5 * (a + b) * maxf(0, time_s + config.dt_s - maxf(time_s, measurement_epoch_s))
		time_s += config.dt_s
	time_s = saved_time
	var previous_backend: String = accelerator.backend_label
	var state: Variant = native_batch_particles if native_batch_active else particles
	var batch: Dictionary = accelerator.advance_many(config, dom, state, injections, attempts, saved_time)
	if batch.has("error") or batch.get("fallback", false):
		rng.state = saved_rng; next_id = saved_id; accelerator.backend_label = previous_backend
		return batch
	impact_points = impact_points.duplicate(); latitude_number = latitude_number.duplicate(); latitude_energy = latitude_energy.duplicate(); latitude_samples = latitude_samples.duplicate()
	for event in batch.events: accumulate_result(event, event.time_s)
	native_batch_particles = batch.packed_particles; native_batch_active = true
	expired_tracers += batch.expired; injected_tracers += batch.injected
	emission_remainder = remainder; measured_area_time = area_time; time_s = batch.time_s
	max_gyro_angle = maxf(max_gyro_angle, batch.max_gyro)
	return {"steps": steps, "particle_steps": batch.particle_steps}

func step() -> bool:
	flush_batch_particles()
	last_error = ""
	var previous_backend: String=accelerator.backend_label
	var saved_rng := rng.state
	var saved_id := next_id
	var dom: Dictionary = fields.domain()
	var rate: float = float(config.tracers) * config.speed_m_s / (dom.xmax - dom.xmin)
	if not fields.wind(time_s, dom.xmin).present:
		rate = 0.0
	var remainder: float = emission_remainder + rate * config.dt_s
	var candidates: Array=[]
	var expired: int=0
	var lifetime: float=residence_limit_s()
	for p in particles:
		if time_s-p.get("born_time_s",time_s)>=lifetime:
			expired+=1
		else:
			# Both integrators copy before updating a particle. Share immutable input
			# dictionaries here; only legacy snapshots need a birth-time migration.
			if p.has("born_time_s"):
				candidates.append(p)
			else:
				var candidate: Dictionary=p.duplicate()
				candidate.born_time_s=time_s
				candidates.append(candidate)
	var emitted := 0
	if floorf(remainder) * species_list().size() + candidates.size() > 10000:
		last_error = "Population budget exceeded. Reduce dt/tracers or increase domain length; state was rolled back."
		return false
	while remainder >= 1.0:
		for species in species_list():
			var p := sample_particle(dom.xmin, false, species)
			if p.weight > 0.0:
				candidates.append(p)
				emitted += 1
		remainder -= 1.0
	if candidates.size() > 10000:
		last_error = "Population budget exceeded. Reset with fewer tracers; state was rolled back."
		rng.state = saved_rng
		next_id = saved_id
		return false
	var results: Array = []
	if accelerator.enabled(config):
		results=accelerator.advance(config,dom,candidates,time_s)
	else:
		for p in candidates: results.append(advance_particle(p,config.dt_s))
	for result in results:
		if result.has("error"):
			last_error = result.error
			accelerator.backend_label=previous_backend
			rng.state = saved_rng
			next_id = saved_id
			return false
	particles = []
	impact_points = impact_points.duplicate()
	latitude_number=latitude_number.duplicate()
	latitude_energy=latitude_energy.duplicate()
	latitude_samples=latitude_samples.duplicate()
	for result in results:
		if result.alive:
			particles.append(result.particle)
		accumulate_result(result, time_s)
	emission_remainder = remainder
	expired_tracers+=expired
	injected_tracers += emitted
	if config.get("measurement_kind", "gate") == "planet_exposure":
		var a: float = measurement_area(time_s)
		var b: float = measurement_area(time_s + config.dt_s)
		if is_finite(a) and is_finite(b): measured_area_time += 0.5 * (a + b) * maxf(0, time_s + config.dt_s - maxf(time_s, measurement_epoch_s))
	time_s += config.dt_s
	return true

func measurement_area(epoch: float) -> float:
	if config.get("measurement_kind", "gate") == "planet_exposure": return fields.confinement.exposure(epoch).length_m
	return 2.0 * config.measurement_halfheight_r * config.radius_m

func telemetry() -> Dictionary:
	var w: Dictionary = fields.wind(time_s)
	var estimate: Dictionary = fields.estimates(time_s)
	var area: float = measurement_area(time_s) # times 1 m extrusion depth
	var arrival := Solar.first_arrival(config, fields.domain().xmin)
	var measurement_time := maxf(time_s - measurement_epoch_s, 0.0)
	var normalization: float = measured_area_time if config.get("measurement_kind", "gate") == "planet_exposure" else area * measurement_time
	var probe_area_time: float = 2.0 * config.get("pressure_probe_halfheight_m", 0.0) * measurement_time
	return {"time_s": time_s, "measurement_elapsed_s": measurement_time, "solar_arrival_s": arrival, "dt_s": config.dt_s, "active_tracers": active_particle_count(), "crossing_tracers": measured_tracers, "number_crossed": measured_number, "energy_crossed_j": measured_energy_j, "measurement_kind": config.get("measurement_kind", "gate"), "field_model": config.get("field_model", "vacuum"), "measurement_area_m2": area, "measurement_number_sq": measured_number_sq, "measurement_energy_sq": measured_energy_sq, "particle_flux_m2_s": measured_number / normalization if normalization > 0 else NAN, "energy_flux_w_m2": measured_energy_j / normalization if normalization > 0 else NAN, "deflection_deg": deflection_sum_deg / measured_tracers if measured_tracers > 0 else NAN, "impacts": impacts, "satellite_impacts": satellite_impacts, "overflow_retired": overflow_retired, "density_m3": w.density, "speed_m_s": w.speed, "temperature_k": w.temperature, "dynamic_pressure_pa": w.dynamic_pressure, "thermal_pressure_pa": w.thermal_pressure, "magnetopause_m": estimate.magnetopause_m, "bow_shock_m": estimate.bow_shock_m, "max_gyro_angle_rad": max_gyro_angle, "entry_ratio": entry_shell_weight / entry_exposure_weight if entry_exposure_weight > 0.0 else NAN, "entry_shell_weight": entry_shell_weight, "entry_shell_tracers": entry_events.size(), "entry_exposure_weight": entry_exposure_weight, "entry_exposure_tracers": entry_exposure_tracers, "probe_crossings": pressure_probe_crossings, "probe_number_flux_m2_s": pressure_probe_number / probe_area_time if probe_area_time > 0 else NAN, "probe_momentum_flux_pa": pressure_probe_momentum / probe_area_time if probe_area_time > 0 else NAN}

func serialized_overflow_samples() -> Array:
	var samples: Array = []
	for sample in satellite_overflow_samples:
		var item: Dictionary = sample.particle.duplicate(true)
		item.p = Array(item.p); item.v = Array(item.v); item.initial_v = Array(item.initial_v)
		samples.append({"time_s": sample.time_s, "particle": item})
	return samples

func snapshot() -> Dictionary:
	flush_batch_particles()
	var ps: Array = []
	for p in particles:
		var item: Dictionary = p.duplicate()
		item.p = Array(p.p)
		item.v = Array(p.v)
		item.initial_v = Array(p.initial_v)
		ps.append(item)
	return {"compute_backend_actual": accelerator.backend_label, "time_s": time_s, "measurement_epoch_s": measurement_epoch_s, "measured_number_sq": measured_number_sq, "measured_energy_sq": measured_energy_sq, "measured_area_time": measured_area_time, "rng_state": str(rng.state), "emission_remainder": emission_remainder, "next_id": next_id, "number": measured_number, "energy_j": measured_energy_j, "crossings": measured_tracers, "deflection_sum": deflection_sum_deg, "impacts": impacts, "satellite_impacts": satellite_impacts, "impact_points": impact_points.duplicate(true), "max_gyro": max_gyro_angle, "injected": injected_tracers, "expired_tracers":expired_tracers, "overflow_retired":overflow_retired, "satellite_boundary_overflows": satellite_boundary_overflows, "satellite_boundary_unmeasured_overflows": satellite_boundary_unmeasured_overflows, "satellite_overflow_samples": serialized_overflow_samples(), "latitude_number": Array(latitude_number), "latitude_energy": Array(latitude_energy), "latitude_samples": Array(latitude_samples), "entry_exposure_weight": entry_exposure_weight, "entry_exposure_tracers": entry_exposure_tracers, "entry_shell_weight": entry_shell_weight, "entry_events": entry_events.duplicate(true), "pressure_probe_number": pressure_probe_number, "pressure_probe_momentum": pressure_probe_momentum, "pressure_probe_crossings": pressure_probe_crossings, "particles": ps}

func checkpoint() -> Dictionary:
	# Step commits replace arrays; previous Float64 particle arrays can be shared
	# until both branches succeed, avoiding serialization on every numerical tick.
	return {"accelerator_backend": accelerator.backend_label, "particles": particles, "native_batch_particles": native_batch_particles, "native_batch_active": native_batch_active, "impact_points": impact_points, "time_s": time_s, "measurement_epoch_s": measurement_epoch_s, "measured_number_sq": measured_number_sq, "measured_energy_sq": measured_energy_sq, "measured_area_time": measured_area_time, "rng_state": rng.state, "emission_remainder": emission_remainder, "next_id": next_id, "measured_number": measured_number, "measured_energy_j": measured_energy_j, "measured_tracers": measured_tracers, "deflection_sum_deg": deflection_sum_deg, "impacts": impacts, "satellite_impacts": satellite_impacts, "max_gyro_angle": max_gyro_angle, "injected_tracers": injected_tracers, "expired_tracers":expired_tracers, "overflow_retired": overflow_retired, "satellite_boundary_overflows": satellite_boundary_overflows, "satellite_boundary_unmeasured_overflows": satellite_boundary_unmeasured_overflows, "satellite_overflow_samples": satellite_overflow_samples, "latitude_number": latitude_number, "latitude_energy": latitude_energy, "latitude_samples": latitude_samples, "entry_exposure_weight": entry_exposure_weight, "entry_exposure_tracers": entry_exposure_tracers, "entry_shell_weight": entry_shell_weight, "entry_events": entry_events, "pressure_probe_number": pressure_probe_number, "pressure_probe_momentum": pressure_probe_momentum, "pressure_probe_crossings": pressure_probe_crossings}

func restore_checkpoint(state: Dictionary) -> void:
	for key in state:
		if key=="accelerator_backend":accelerator.backend_label=state[key]
		elif key != "rng_state":
			set(key, state[key])
	rng.state = state.rng_state

func restore(s: Dictionary) -> void:
	native_batch_particles = PackedFloat64Array(); native_batch_active = false
	time_s = s.time_s
	measured_number_sq = s.get("measured_number_sq", 0.0)
	measured_energy_sq = s.get("measured_energy_sq", 0.0)
	measured_area_time = s.get("measured_area_time", 0.0)
	measurement_epoch_s = s.get("measurement_epoch_s", Solar.first_arrival(config, fields.domain().xmin))
	rng.state = int(s.rng_state)
	emission_remainder = s.emission_remainder
	next_id = int(s.next_id)
	measured_number = s.number
	measured_energy_j = s.energy_j
	measured_tracers = int(s.crossings)
	deflection_sum_deg = s.deflection_sum
	impacts = int(s.impacts)
	satellite_impacts = int(s.get("satellite_impacts", 0))
	impact_points = s.impact_points.duplicate(true)
	max_gyro_angle = s.max_gyro
	accelerator.backend_label=s.get("compute_backend_actual","GDScript Float64")
	injected_tracers = int(s.injected)
	expired_tracers = int(s.get("expired_tracers",0))
	overflow_retired = int(s.get("overflow_retired",0))
	satellite_boundary_overflows = int(s.get("satellite_boundary_overflows", 0))
	satellite_boundary_unmeasured_overflows = int(s.get("satellite_boundary_unmeasured_overflows", 0))
	satellite_overflow_samples = []
	for sample in s.get("satellite_overflow_samples", []):
		var candidate: Dictionary = sample.particle.duplicate(true)
		candidate.p = PackedFloat64Array(candidate.p); candidate.v = PackedFloat64Array(candidate.v); candidate.initial_v = PackedFloat64Array(candidate.initial_v)
		satellite_overflow_samples.append({"time_s": sample.time_s, "particle": candidate})
	entry_exposure_weight = float(s.get("entry_exposure_weight", 0.0))
	entry_exposure_tracers = int(s.get("entry_exposure_tracers", 0))
	entry_shell_weight = float(s.get("entry_shell_weight", 0.0))
	entry_events = s.get("entry_events", []).duplicate(true)
	pressure_probe_number = float(s.get("pressure_probe_number", 0.0))
	pressure_probe_momentum = float(s.get("pressure_probe_momentum", 0.0))
	pressure_probe_crossings = int(s.get("pressure_probe_crossings", 0))
	reset_latitude()
	if s.has("latitude_number"):
		latitude_number=PackedFloat64Array(s.latitude_number)
		latitude_energy=PackedFloat64Array(s.latitude_energy)
		latitude_samples=PackedInt32Array(s.latitude_samples)
	particles.clear()
	for item in s.particles:
		var p: Dictionary = item.duplicate(true)
		p.p = PackedFloat64Array(item.p)
		p.v = PackedFloat64Array(item.v)
		p.initial_v = PackedFloat64Array(item.initial_v)
		p.born_time_s=item.get("born_time_s",time_s)
		particles.append(p)
