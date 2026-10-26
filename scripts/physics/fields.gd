extends RefCounted
const EM = preload("res://scripts/physics/em.gd")
const Config = preload("res://scripts/model/config.gd")
const Solar = preload("res://scripts/physics/solar_source.gd")
const Confined = preload("res://scripts/shield/confined_field.gd")
var confinement: RefCounted
var config: Dictionary:
	set(value):
		config = value
		confinement = Confined.new(value) if value.get("field_model", "vacuum") == "confined" else null
var fixed_domain: Dictionary

func _init(c: Dictionary = {}) -> void:
	config = c
	fixed_domain = Config.domain(c)

func satellite_position(t: float) -> PackedFloat64Array:
	if config.placement == "L1 region":
		return EM.vec(-1.5e9, 0.0)
	if config.placement == "GEO orbit":
		var r := 42164000.0
		var omega := sqrt(EM.G * config.mass_kg / pow(r, 3.0))
		return EM.mul(EM.direction(config.orbit_phase_deg + rad_to_deg(omega * t)), r)
	return EM.vec(-config.sat_distance_m, config.sat_y_m)

func domain() -> Dictionary:
	return fixed_domain

func storm_arrival(x: float) -> float:
	return Solar.storm_arrival(config,x) if Solar.enabled(config) else config.storm_start_s+(x-fixed_domain.xmin)/config.storm_speed_m_s

func wind(t: float, x: float = 0.0, y: float = 0.0, shield: bool = true) -> Dictionary:
	var values := _wind_vacuum(t, x)
	if confinement != null and confinement.inside(EM.vec(x, y), t, shield):
		values.b = EM.vec()
		values.e = EM.vec()
	return values

func _wind_vacuum(t: float, x: float = 0.0) -> Dictionary:
	var c := config
	var d: float = c.distance_au
	var dom := domain()
	if confinement != null: confinement.inlet_x = dom.xmin
	# Solar mode uses surface release time; legacy mode uses local inlet time.
	var arrival: float = storm_arrival(x)
	var storm: bool = c.storm_enabled and t >= arrival and t < arrival + c.storm_duration_s
	var present: bool = not Solar.enabled(c) or t >= Solar.quiet_arrival(c, x) or storm
	var factor: float = c.storm_density_factor if storm else 1.0
	var speed: float = c.storm_speed_m_s if storm else c.speed_m_s
	var n: float = c.density_1au_m3 / (d * d) * factor
	if not present:
		n = 0.0
	var temp: float = c.temperature_1au_k * pow(d, -0.7) * (c.storm_temperature_factor if storm else 1.0)
	var te: float = c.electron_temperature_1au_k * pow(d, -0.7) * (c.storm_temperature_factor if storm else 1.0)
	var u := EM.mul(EM.direction(c.wind_angle_deg), speed)
	# Parker-inspired component scaling: radial 1/r², transverse 1/r.
	var b1 := EM.mul(EM.direction(c.storm_imf_angle_deg if storm else c.imf_angle_deg, c.imf_elevation_deg), c.imf_1au_t * (c.storm_b_factor if storm else 1.0))
	var b := EM.vec(b1[0] / (d * d), b1[1] / d, b1[2] / d)
	if not present:
		b = EM.vec()
	return {"density": n, "speed": speed, "temperature": temp, "electron_temperature": te, "u": u, "b": b, "e": EM.mul(EM.cross(u, b), -1.0), "dynamic_pressure": n * c.ion_mass_kg * speed * speed, "thermal_pressure": n * EM.KB * (temp + te * c.ion_charge_c / EM.QE), "storm": storm, "present": present}

func planet_field(p: PackedFloat64Array) -> PackedFloat64Array:
	if not config.get("planet_field_enabled", true):
		return EM.vec()
	var moment: float = config.planet_b_t * pow(config.radius_m, 3.0) * 4.0 * PI / EM.MU0
	return EM.dipole(p, EM.mul(EM.direction(config.planet_angle_deg, config.planet_elevation_deg), moment), config.radius_m)

func satellite_field(p: PackedFloat64Array, t: float) -> PackedFloat64Array:
	if not config.get("satellite_enabled", true):
		return EM.vec()
	var c := config
	var r := EM.add(p, EM.mul(satellite_position(t), -1.0))
	var axis := EM.direction(c.sat_angle_deg, c.sat_elevation_deg)
	var moment := EM.mul(axis, c.sat_moment_am2)
	match c.geometry:
		"Dipole":
			return EM.dipole(r, moment, c.sat_radius_m)
		"Toroidal":
			return EM.toroid(r, axis, c.sat_radius_m, c.sat_radius_m * 0.25, c.sat_ampere_turns)
		"Multipole":
			var offset := EM.mul(axis, c.sat_radius_m * 1.5)
			return EM.add(EM.dipole(EM.add(r, offset), moment, c.sat_radius_m * 0.5), EM.dipole(EM.add(r, EM.mul(offset, -1.0)), EM.mul(moment, -1.0), c.sat_radius_m * 0.5))
		"Custom":
			var result := EM.vec()
			for source in c.custom_sources:
				var rs := EM.add(r, EM.vec(-source.x_m, -source.y_m))
				var m := EM.mul(EM.direction(source.angle_deg, source.elevation_deg), source.moment_am2)
				result = EM.add(result, EM.dipole(rs, m, source.radius_m))
			return result
	return EM.vec()

func magnetic(p: PackedFloat64Array, t: float, shield: bool = true, layer: String = "Combined") -> PackedFloat64Array:
	if confinement != null: return confinement.magnetic(p, t, shield, _wind_vacuum(t, p[0]).b, layer)
	if layer == "Planet":
		return planet_field(p)
	if layer == "Satellite":
		return satellite_field(p, t) if shield else EM.vec()
	var w := wind(t, p[0])
	var b := EM.add(planet_field(p), w.b)
	if shield:
		b = EM.add(b, satellite_field(p, t))
	return b

func boundary_length_scale(p: PackedFloat64Array, t: float, shield: bool) -> float:
	return confinement.length_scale(p, t, shield) if confinement != null else INF

func estimates(t: float) -> Dictionary:
	var w := wind(t)
	if w.density <= 0.0:
		return {"magnetopause_m": NAN, "bow_shock_m": NAN, "mach_fast_upper": NAN, "collapsed": false}
	var pressure: float = w.dynamic_pressure + w.thermal_pressure + EM.magnetic_pressure(EM.length(w.b))
	# Centered vacuum dipole, evaluated along the upstream axis. No current enhancement.
	var surface_b := EM.length(planet_field(EM.vec(-config.radius_m, 0.0)))
	var rm: float = config.radius_m * pow(EM.magnetic_pressure(surface_b) / maxf(pressure, 1e-30), 1.0 / 6.0)
	var va2: float = pow(EM.length(w.b), 2.0) / (EM.MU0 * w.density * config.ion_mass_kg)
	var cs2: float = (5.0 / 3.0) * w.thermal_pressure / (w.density * config.ion_mass_kg)
	var mach: float = w.speed / sqrt(maxf(va2 + cs2, 1e-30))
	var rb := NAN
	# Farris/Russell gasdynamic nose-offset approximation, gamma=5/3, curvature=rm.
	if rm >= config.radius_m and mach > 1.05:
		var gamma := 5.0 / 3.0
		rb = rm * (1.0 + 0.81 * ((gamma - 1.0) * mach * mach + 2.0) / ((gamma + 1.0) * (mach * mach - 1.0)))
	return {"magnetopause_m": rm if rm >= config.radius_m else NAN, "bow_shock_m": rb, "mach_fast_upper": mach, "collapsed": rm > 0.0 and rm < config.radius_m}

func satellite_estimate(t: float) -> float:
	if not config.get("satellite_enabled", true) or config.geometry!="Dipole":
		return NAN
	var pos := satellite_position(t)
	var w := wind(t,pos[0])
	if not w.present:
		return NAN
	var pressure: float=w.dynamic_pressure+w.thermal_pressure+EM.magnetic_pressure(EM.length(w.b))
	var sample := EM.add(pos,EM.vec(-config.sat_radius_m,0))
	var b := satellite_field(sample,t)
	var distance: float=config.sat_radius_m*pow(EM.magnetic_pressure(EM.length(b))/maxf(pressure,1e-30),1.0/6.0)
	return distance if distance>=config.sat_radius_m else NAN
