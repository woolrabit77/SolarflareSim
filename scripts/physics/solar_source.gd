extends RefCounted
## Kinematic radial terminal-speed transport from solar surface to a local plane.
## This supplies boundary timing, not a coronal/MHD or individual-particle solve.
const EM = preload("res://scripts/physics/em.gd")

static func enabled(c: Dictionary) -> bool:
	return c.get("source_mode", "Local boundary") == "Solar launch"

static func flight_distance(c: Dictionary, local_x_m: float = 0.0) -> float:
	return maxf(c.distance_au * EM.AU + local_x_m - EM.RSUN, 0.0)

static func quiet_arrival(c: Dictionary, local_x_m: float = 0.0) -> float:
	return flight_distance(c, local_x_m) / c.speed_m_s if enabled(c) else 0.0

static func storm_arrival(c: Dictionary, local_x_m: float = 0.0) -> float:
	var travel: float = flight_distance(c, local_x_m) / c.storm_speed_m_s if enabled(c) else 0.0
	return c.storm_start_s + travel

static func first_arrival(c: Dictionary, inlet_x_m: float) -> float:
	if not enabled(c):
		return 0.0
	var arrival := quiet_arrival(c, inlet_x_m)
	if c.storm_enabled:
		arrival = minf(arrival, storm_arrival(c, inlet_x_m))
	return arrival

static func next_inflow(c: Dictionary, now_s: float, inlet_x_m: float) -> float:
	if not enabled(c):
		return now_s
	var quiet := quiet_arrival(c, inlet_x_m)
	if now_s >= quiet:
		return now_s
	var next := quiet
	if c.storm_enabled:
		var storm := storm_arrival(c, inlet_x_m)
		if now_s >= storm and now_s < storm + c.storm_duration_s:
			return now_s
		if storm > now_s:
			next = minf(next, storm)
	return next

static func remaining(c: Dictionary, t: float, inlet_x_m: float) -> float:
	return maxf(first_arrival(c, inlet_x_m) - t, 0.0)
