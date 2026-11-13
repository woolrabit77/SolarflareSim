extends RefCounted
## Normalizes a shield-lab configuration for the single-engine run: solar launch,
## native CPU, fixed dt and an injection box that sweeps the whole region where the
## fields matter. prepare() is idempotent: the box and tracer count depend only on the
## physical settings and the optional overrides, never on a previous result.
const Config = preload("res://scripts/model/config.gd")
const Scaling = preload("res://scripts/shield/scaling.gd")
const DT_S: float = 0.5
## Tracer count that the previous (narrow) box used by default; the automatic count scales it with the box area.
const BASE_TRACERS: int = 120
const TRACERS_MIN: int = 16
const TRACERS_MAX: int = 2000
## Half-height / downstream length as multiples of the largest influence extent from the Sun-planet line.
const HALFHEIGHT_FACTOR: float = 2.5
const DOWNSTREAM_FACTOR: float = 2.0
## Space upstream of the satellite's influence region, in planet radii.
const UPSTREAM_MARGIN_R: float = 4.0
const MIN_UPSTREAM_R: float = 8.0
const MIN_DOWNSTREAM_R: float = 8.0
## The box never gets narrower than this, so particles sweep the whole view even with weak fields.
const MIN_HALFHEIGHT_R: float = 12.0
const LIMIT_R: float = 1000.0

static func prepare(base: Dictionary) -> Dictionary:
	var c := base.duplicate(true)
	c.source_mode = "Solar launch"
	c.start_at_arrival = true
	c.compute_backend = "Native CPU"
	c.species = "Protons"
	c.storm_enabled = false
	c.satellite_enabled = true
	c.placement = "Fixed axis"
	c.sat_y_m = 0.0
	if c.geometry == "Toroidal":
		# Same-moment current loop of the source radius; the ideal toroid leaks no field outside the coil.
		c.sat_ampere_turns = c.sat_moment_am2 / (PI * c.sat_radius_m * c.sat_radius_m)
	c.dt_s = DT_S
	c.experiment_mode = false
	c.max_substeps = 8192
	c.substep_overflow = "retire"
	var disk: bool = c.get("measurement_kind", "gate") == "planet_disk"
	c.measurement_x_r = -1.05 if disk else -1.1
	var gate_halfheight_r: float = 1.0 if disk else c.measurement_halfheight_r
	c.measurement_halfheight_r = gate_halfheight_r
	var box := auto_box(c)
	var halfheight: float = box.halfheight_r
	var upstream: float = box.upstream_r
	var downstream: float = box.downstream_r
	if c.get("box_halfheight_override_r", 0.0) > 0.0: halfheight = maxf(c.box_halfheight_override_r, gate_halfheight_r)
	if c.get("box_upstream_override_r", 0.0) > 0.0: upstream = c.box_upstream_override_r
	if c.get("box_downstream_override_r", 0.0) > 0.0: downstream = c.box_downstream_override_r
	c.domain_halfheight_r = clampf(halfheight, 3.0, LIMIT_R)
	c.domain_upstream_r = clampf(upstream, 3.0, LIMIT_R)
	c.domain_downstream_r = clampf(downstream, 2.0, LIMIT_R)
	if c.get("box_tracers_override", 0) > 0:
		c.tracers = clampi(int(c.box_tracers_override), TRACERS_MIN, TRACERS_MAX)
	else:
		c.tracers = auto_tracers(c)
	return c

## Automatic box (planet radii) from the influence radii of the active bodies.
## Pure function of the physical settings; also returns the numbers it was built from.
static func auto_box(c: Dictionary) -> Dictionary:
	var r: float = c.radius_m
	var w := Scaling.upstream(c)
	var influence := Scaling.influence(c)
	var planet_r: float = influence.planet_m / r
	var satellite_r: float = influence.satellite_m / r
	var distance_r: float = c.sat_distance_m / r
	var gate_h: float = c.measurement_halfheight_r
	# Extent measured from the Sun-planet line: planet body, planet influence, satellite offset + influence.
	var extent_r: float = maxf(maxf(1.0, planet_r), absf(c.sat_y_m) / r + satellite_r)
	var upstream_r: float = maxf(MIN_UPSTREAM_R, maxf(distance_r + satellite_r + UPSTREAM_MARGIN_R, 1.5 * planet_r + 2.0))
	var downstream_r: float = maxf(MIN_DOWNSTREAM_R, DOWNSTREAM_FACTOR * extent_r)
	# Thermal spread of the injected beam over the box (kept from the narrow box so the gate stays covered).
	var length_r: float = upstream_r + downstream_r
	var spread_r: float = length_r * w.thermal_speed_m_s / w.speed_m_s
	var halfheight_r: float = maxf(MIN_HALFHEIGHT_R, maxf(HALFHEIGHT_FACTOR * extent_r, gate_h + maxf(3.0 * spread_r, 2.0) + satellite_r))
	return {"halfheight_r": minf(halfheight_r, LIMIT_R), "upstream_r": minf(upstream_r, LIMIT_R), "downstream_r": minf(downstream_r, LIMIT_R),
		"extent_r": extent_r, "planet_influence_r": planet_r, "satellite_influence_r": satellite_r}

## Box of the previous lab version: gate half-height plus margin, 4 Rp downstream.
static func legacy_area_r2(c: Dictionary) -> float:
	var r: float = c.radius_m
	var w := Scaling.upstream(c)
	var satellite_r: float = Scaling.influence(c).satellite_m / r
	var upstream_r: float = maxf(8.0, c.sat_distance_m / r + 4.0)
	var length_r: float = upstream_r + 4.0
	var spread_r: float = length_r * w.thermal_speed_m_s / w.speed_m_s
	var halfheight_r: float = clampf(c.measurement_halfheight_r + maxf(3.0 * spread_r, 2.0) + satellite_r, c.measurement_halfheight_r + 2.0, LIMIT_R)
	return length_r * 2.0 * halfheight_r

## Tracer count that keeps the on-screen density of the previous default box.
static func auto_tracers(c: Dictionary) -> int:
	var area: float = (c.domain_upstream_r + c.domain_downstream_r) * 2.0 * c.domain_halfheight_r
	return clampi(roundi(BASE_TRACERS * area / maxf(legacy_area_r2(c), 1e-9)), TRACERS_MIN, TRACERS_MAX)

## Largest number of particles expected at the same time: injection rate x residence limit (3 box crossings).
static func population_bound(c: Dictionary) -> int:
	return int(ceil(3.0 * float(c.tracers)))
