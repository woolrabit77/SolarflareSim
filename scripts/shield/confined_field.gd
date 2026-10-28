extends RefCounted
## Prescribed Shue-shaped current-sheet approximation, not a self-consistent field.
## Independent of Fields/Scaling to avoid a physics <-> diagnostics import cycle.
const EM = preload("res://scripts/physics/em.gd")
const Config = preload("res://scripts/model/config.gd")
const Solar = preload("res://scripts/physics/solar_source.gd")
const CurvedFit = preload("res://scripts/shield/curved_shield_fit.gd")
const ALPHA: float = 0.58
const BOUNDARY_RESOLUTION: float = 1e-6
var c: Dictionary
var planet_r0 := PackedFloat64Array()
var satellite_r0 := PackedFloat64Array()
var planet_sources: Array = []
var satellite_sources: Array = []
var planet_images: Array = []
var satellite_images: Array = []
var inlet_x: float
var exposure_cache: Dictionary = {}

func _init(settings: Dictionary) -> void:
	c = settings.duplicate(true)
	inlet_x = Config.domain(c).xmin
	var pm: float = c.planet_b_t * pow(c.radius_m, 3.0) * 4.0 * PI / EM.MU0
	planet_sources = [{"offset": EM.vec(), "moment": EM.mul(EM.direction(c.planet_angle_deg, c.planet_elevation_deg), pm), "radius": c.radius_m}]
	var axis := EM.direction(c.sat_angle_deg, c.sat_elevation_deg)
	var moment := EM.mul(axis, c.sat_moment_am2)
	match c.geometry:
		"Dipole": satellite_sources = [{"offset": EM.vec(), "moment": moment, "radius": c.sat_radius_m}]
		"Multipole":
			var offset := EM.mul(axis, c.sat_radius_m * 1.5)
			satellite_sources = [{"offset": EM.mul(offset, -1), "moment": moment, "radius": c.sat_radius_m * 0.5}, {"offset": offset, "moment": EM.mul(moment, -1), "radius": c.sat_radius_m * 0.5}]
		"Custom":
			for source in c.custom_sources:
				satellite_sources.append({"offset": EM.vec(source.x_m, source.y_m), "moment": EM.mul(EM.direction(source.angle_deg, source.elevation_deg), source.moment_am2), "radius": source.radius_m})
	for storm in [false, true]:
		var p := pressure(c, storm)
		var planet_pressure: float = c.get("planet_effective_pressure_pa", p)
		planet_r0.append(balance_radius(planet_sources, c.radius_m, planet_pressure) if c.planet_field_enabled else 0.0)
		satellite_r0.append(balance_radius(satellite_sources, c.sat_radius_m, p) if c.satellite_enabled and c.geometry != "Toroidal" else 0.0)
	planet_r0.append(INF); satellite_r0.append(INF)
	for index in range(3):
		var fitted := CurvedFit.coefficients(planet_sources, planet_r0[index])
		if index < 2 and c.get("reconnection_entry", "off") == "literature":
			fitted = CurvedFit.reconnection_coefficients(planet_sources, planet_r0[index], fitted, CurvedFit.clock_factor(c, index == 1))
		planet_images.append(fitted)
		satellite_images.append(CurvedFit.coefficients(satellite_sources, satellite_r0[index]))

static func pressure(config: Dictionary, storm: bool = false) -> float:
	var d: float = config.distance_au
	var n: float = config.density_1au_m3 / (d * d) * (config.storm_density_factor if storm else 1.0)
	var u: float = config.storm_speed_m_s if storm else config.speed_m_s
	var ti: float = config.temperature_1au_k * pow(d, -0.7) * (config.storm_temperature_factor if storm else 1.0)
	var te: float = config.electron_temperature_1au_k * pow(d, -0.7) * (config.storm_temperature_factor if storm else 1.0)
	var b1 := EM.mul(EM.direction(config.storm_imf_angle_deg if storm else config.imf_angle_deg, config.imf_elevation_deg), config.imf_1au_t * (config.storm_b_factor if storm else 1.0))
	var b := EM.vec(b1[0] / (d * d), b1[1] / d, b1[2] / d)
	return n * config.ion_mass_kg * u * u + n * EM.KB * (ti + te * config.ion_charge_c / EM.QE) + EM.magnetic_pressure(EM.length(b))

## Compute the same quiet planet nose without fitting the image field. Planning
## only needs the boundary geometry, not the expensive reconnection projector.
static func quiet_planet_radius(config: Dictionary) -> float:
	if not config.planet_field_enabled: return 0.0
	var moment: float = config.planet_b_t * pow(config.radius_m, 3.0) * 4.0 * PI / EM.MU0
	var sources := [{"offset": EM.vec(), "moment": EM.mul(EM.direction(config.planet_angle_deg, config.planet_elevation_deg), moment), "radius": config.radius_m}]
	return balance_radius(sources, config.radius_m, config.get("planet_effective_pressure_pa", pressure(config, false)))

static func source_sum(sources: Array, p: PackedFloat64Array) -> PackedFloat64Array:
	var b := EM.vec()
	for source in sources: b = EM.add(b, EM.dipole(EM.add(p, EM.mul(source.offset, -1)), source.moment, source.radius))
	return b

static func balance_radius(sources: Array, radius: float, p: float) -> float:
	if sources.is_empty(): return 0.0
	var target := sqrt(2.0 * EM.MU0 * maxf(p, 0)) / 2.0
	var inner := maxf(radius, 1)
	if target <= 0: return INF
	if EM.length(source_sum(sources, EM.vec(-inner))) < target: return 0.0
	var hi := inner
	for i in range(80):
		hi *= 2
		if EM.length(source_sum(sources, EM.vec(-hi))) < target: break
	var lo := hi * 0.5
	for i in range(60):
		var mid := sqrt(lo * hi)
		if EM.length(source_sum(sources, EM.vec(-mid))) >= target: lo = mid
		else: hi = mid
	return sqrt(lo * hi)

func satellite_position(t: float) -> PackedFloat64Array:
	if c.placement == "L1 region": return EM.vec(-1.5e9)
	if c.placement == "GEO orbit":
		var omega := sqrt(EM.G * c.mass_kg / pow(42164000.0, 3.0))
		return EM.mul(EM.direction(c.orbit_phase_deg + rad_to_deg(omega * t)), 42164000)
	return EM.vec(-c.sat_distance_m, c.sat_y_m)

func phase(t: float, origin_x: float, radii: PackedFloat64Array) -> int:
	var storm_x := origin_x - (radii[1] if is_finite(radii[1]) else 0.0)
	var arrival: float = Solar.storm_arrival(c, storm_x) if Solar.enabled(c) else c.storm_start_s + (storm_x - inlet_x) / c.storm_speed_m_s
	if c.storm_enabled and t >= arrival and t < arrival + c.storm_duration_s: return 1
	var quiet_x := origin_x - (radii[0] if is_finite(radii[0]) else 0.0)
	return 0 if not Solar.enabled(c) or t >= Solar.quiet_arrival(c, quiet_x) else 2

func radii_at(t: float) -> PackedFloat64Array:
	var pos := satellite_position(t)
	return PackedFloat64Array([planet_r0[phase(t, 0, planet_r0)], satellite_r0[phase(t, pos[0], satellite_r0)]])

static func boundary_radius(p: PackedFloat64Array, r0: float, offset: float = 0.0) -> float:
	if r0 <= 0: return 0.0
	if is_inf(r0): return INF
	var r := sqrt(p[0] * p[0] + p[1] * p[1])
	var cosine: float = -p[0] / maxf(r, 1e-30)
	return r0 * pow(2.0 / maxf(1.0 + cosine, 1e-12), ALPHA) + offset

static func contains(p: PackedFloat64Array, r0: float, offset: float = 0.0) -> bool:
	return r0 > 0 and is_finite(r0) and sqrt(p[0] * p[0] + p[1] * p[1]) <= boundary_radius(p, r0, offset)

func nested(sat: PackedFloat64Array, radii: PackedFloat64Array) -> bool:
	return c.planet_field_enabled and is_finite(radii[0]) and is_finite(radii[1]) and radii[1] > 0 and contains(EM.add(sat, EM.vec(-radii[1])), radii[0])

func inside(p: PackedFloat64Array, t: float, shield: bool) -> bool:
	var radii := radii_at(t)
	var sat := satellite_position(t)
	return (c.planet_field_enabled and contains(p, radii[0])) or (shield and c.satellite_enabled and not nested(sat, radii) and contains(EM.add(p, EM.mul(sat, -1)), radii[1]))

static func image_sum(sources: Array, p: PackedFloat64Array, center: PackedFloat64Array, r0: float) -> PackedFloat64Array:
	return CurvedFit.field(p, center, r0, CurvedFit.coefficients(sources, r0))

func magnetic(p: PackedFloat64Array, t: float, shield: bool, imf: PackedFloat64Array, layer: String) -> PackedFloat64Array:
	var radii := radii_at(t)
	var sat := satellite_position(t)
	var planet_inside: bool = c.planet_field_enabled and contains(p, radii[0])
	var embedded := nested(sat, radii)
	var local := EM.add(p, EM.mul(sat, -1))
	var sat_on: bool = shield and c.satellite_enabled
	var sat_inside := sat_on and not embedded and contains(local, radii[1])
	var bp := EM.vec(); var bs := EM.vec()
	if c.planet_field_enabled:
		if planet_inside: bp = EM.add(source_sum(planet_sources, p), CurvedFit.field(p, EM.vec(), radii[0], planet_images[phase(t, 0, planet_r0)]))
		elif is_inf(radii[0]): bp = source_sum(planet_sources, p)
	if sat_on:
		if c.geometry == "Toroidal": bs = EM.toroid(local, EM.direction(c.sat_angle_deg, c.sat_elevation_deg), c.sat_radius_m, c.sat_radius_m * 0.25, c.sat_ampere_turns)
		elif embedded:
			if planet_inside: bs = source_sum(satellite_sources, local)
		elif sat_inside: bs = EM.add(source_sum(satellite_sources, local), CurvedFit.field(p, sat, radii[1], satellite_images[phase(t, sat[0], satellite_r0)]))
		elif is_inf(radii[1]): bs = source_sum(satellite_sources, local)
	if layer == "Planet": return bp
	if layer == "Satellite": return bs
	return EM.add(EM.add(bp, bs), EM.vec() if planet_inside or sat_inside else imf)

func length_scale(p: PackedFloat64Array, t: float, shield: bool) -> float:
	var radii := radii_at(t)
	var sat := satellite_position(t)
	var smallest := INF
	var values := [[p, radii[0]]]
	if shield and c.satellite_enabled and not nested(sat, radii): values.append([EM.add(p, EM.mul(sat, -1)), radii[1]])
	for entry in values:
		var radius: float = entry[1]
		if not is_finite(radius) or radius <= 0: continue
		var v: PackedFloat64Array = entry[0]
		var r := sqrt(v[0] * v[0] + v[1] * v[1])
		var cosine: float = -v[0] / maxf(r, 1e-30)
		var slope := ALPHA * v[1] / maxf(r * (1.0 + cosine), 1e-12)
		var distance := absf(r - boundary_radius(v, radius)) / sqrt(1.0 + slope * slope)
		smallest = minf(smallest, maxf(distance, BOUNDARY_RESOLUTION * radius))
	return smallest

static func exposure_geometry(r0: float, offset: float) -> Dictionary:
	var length := 0.0
	var points := PackedVector2Array()
	var previous := PackedFloat64Array()
	for i in range(1025):
		var theta := -PI * 0.5 + PI * i / 1024.0
		var r := r0 * pow(2.0 / (1.0 + cos(theta)), ALPHA) + offset
		var x := -r * cos(theta); var y := r * sin(theta)
		if not previous.is_empty(): length += sqrt(pow(x - previous[0], 2) + pow(y - previous[1], 2))
		previous = EM.vec(x, y)
		points.append(Vector2(x, y))
	return {"length_m": length, "projected_width_m": 2 * (r0 * pow(2.0, ALPHA) + offset), "points_m": points}

func exposure(t: float) -> Dictionary:
	var state := phase(t, 0, planet_r0)
	if not exposure_cache.has(state):
		var r0: float = planet_r0[state]
		exposure_cache[state] = exposure_geometry(r0, 0.3 * c.radius_m) if is_finite(r0) and r0 > 0 else {"length_m": NAN, "projected_width_m": NAN, "points_m": PackedVector2Array()}
	return exposure_cache[state]

func exposure_value(p: PackedFloat64Array, t: float) -> float:
	var r0: float = planet_r0[phase(t, 0, planet_r0)]
	if r0 <= 0 or not is_finite(r0): return INF
	return sqrt(p[0] * p[0] + p[1] * p[1]) - boundary_radius(p, r0, 0.3 * c.radius_m)

func crossing_fraction(a: PackedFloat64Array, b: PackedFloat64Array, t: float, h: float) -> float:
	if exposure_value(a, t) <= 0 or exposure_value(b, t + h) > 0: return 2.0
	var lo := 0.0; var hi := 1.0
	for i in range(32):
		var mid := (lo + hi) * 0.5
		var p := EM.add(a, EM.mul(EM.add(b, EM.mul(a, -1)), mid))
		if exposure_value(p, t + h * mid) > 0: lo = mid
		else: hi = mid
	var fraction := (lo + hi) * 0.5
	return fraction if a[0] + fraction * (b[0] - a[0]) < 0 else 2.0

## First inward crossing of the actual planet boundary, on either flank.
func boundary_crossing_fraction(a: PackedFloat64Array, b: PackedFloat64Array, t: float, h: float) -> float:
	var ra: float = planet_r0[phase(t, 0, planet_r0)]
	var rb: float = planet_r0[phase(t + h, 0, planet_r0)]
	if ra <= 0 or rb <= 0 or not is_finite(ra) or not is_finite(rb): return 2.0
	if contains(a, ra) or not contains(b, rb): return 2.0
	var lo := 0.0; var hi := 1.0
	var delta := EM.add(b, EM.mul(a, -1.0))
	for i in range(32):
		var mid := (lo + hi) * 0.5
		var radius: float = planet_r0[phase(t + h * mid, 0, planet_r0)]
		if contains(EM.add(a, EM.mul(delta, mid)), radius): hi = mid
		else: lo = mid
	return (lo + hi) * 0.5

## Normal of the 2D Shue curve in the z=0 meridian plane.
static func boundary_normal(p: PackedFloat64Array) -> PackedFloat64Array:
	var r := sqrt(p[0] * p[0] + p[1] * p[1])
	var cosine := -p[0] / maxf(r, 1e-30)
	var sine := p[1] / maxf(r, 1e-30)
	var slope := ALPHA * sine / maxf(1.0 + cosine, 1e-12)
	var normal := EM.vec(-cosine - slope * sine, sine - slope * cosine)
	return EM.mul(normal, 1.0 / maxf(EM.length(normal), 1e-30))
