extends RefCounted
## Normalizes a shield-lab configuration for the single-engine run: solar launch,
## native CPU, fixed dt, domain sized around the satellite and the gate.
const Config = preload("res://scripts/model/config.gd")
const Scaling = preload("res://scripts/shield/scaling.gd")
const Confined = preload("res://scripts/shield/confined_field.gd")
const DT_S: float = 0.5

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
	c.measurement_x_r = -1.05 if c.get("measurement_kind", "gate") == "planet_disk" else -1.1
	var gate_halfheight_r: float = 1.0 if c.get("measurement_kind", "gate") == "planet_disk" else c.measurement_halfheight_r
	c.measurement_halfheight_r = gate_halfheight_r
	var distance_m: float = c.sat_distance_m
	var r: float = c.radius_m
	c.domain_upstream_r = maxf(8.0, distance_m / r + 4.0)
	c.domain_downstream_r = 4.0
	var w := Scaling.upstream(c)
	var bubble: float = Scaling.bubble_radius(c, w.total_pressure_pa)
	var bubble_r: float = bubble / r if is_finite(bubble) else 0.0
	# A confined source must be downstream of its injection plane, including its nose.
	if c.field_model == "confined": c.domain_upstream_r = maxf(c.domain_upstream_r, distance_m / r + bubble_r + 4.0)
	var length_x: float = (c.domain_upstream_r + c.domain_downstream_r) * r
	var spread_r: float = length_x * w.thermal_speed_m_s / w.speed_m_s / r
	c.domain_halfheight_r = clampf(gate_halfheight_r + maxf(3.0 * spread_r, 2.0) + bubble_r, gate_halfheight_r + 2.0, 1000.0)
	if c.get("measurement_kind", "gate") == "planet_exposure":
		var mp: float = Confined.quiet_planet_radius(c)
		if is_finite(mp) and mp > 0:
			c.domain_upstream_r = maxf(c.domain_upstream_r, mp / r + 4.3)
			length_x = (c.domain_upstream_r + c.domain_downstream_r) * r
			spread_r = length_x * w.thermal_speed_m_s / w.speed_m_s / r
			c.domain_halfheight_r = minf(1000, mp * pow(2, Confined.ALPHA) / r + 0.3 + maxf(3.0 * spread_r, 2) + bubble_r)
	return c
