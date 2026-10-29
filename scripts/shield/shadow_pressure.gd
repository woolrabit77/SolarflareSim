extends RefCounted
## Quasi-static pressure feedback for paired, steady test-particle cells.
## This is not a self-consistent plasma response.
const EM = preload("res://scripts/physics/em.gd")
const Config = preload("res://scripts/model/config.gd")
const Confined = preload("res://scripts/shield/confined_field.gd")
const Scaling = preload("res://scripts/shield/scaling.gd")
const MAX_ITERATIONS := 3
const RELATIVE_TOLERANCE := 0.02

static func effective_pressure(c: Dictionary, row: Dictionary) -> Dictionary:
	var off_p: float = row.get("off_probe_momentum_flux_pa", NAN)
	var on_p: float = row.get("on_probe_momentum_flux_pa", NAN)
	var off_n: float = row.get("off_probe_number_flux_m2_s", NAN)
	var on_n: float = row.get("on_probe_number_flux_m2_s", NAN)
	if not is_finite(off_p) or not is_finite(on_p) or not is_finite(off_n) or not is_finite(on_n) or off_p <= 0.0 or off_n <= 0.0 or on_p < 0.0 or on_n < 0.0:
		return {"error": "압력 탐침의 OFF 표본이 없거나 플럭스가 유효하지 않습니다."}
	var upstream := Scaling.upstream(c)
	var momentum_ratio := on_p / off_p
	var number_ratio := on_n / off_n
	var pressure: float = momentum_ratio * upstream.dynamic_pressure_pa + number_ratio * upstream.thermal_pressure_pa + upstream.magnetic_pressure_pa
	if not is_finite(pressure) or pressure <= 0.0: return {"error": "유효 압력을 계산할 수 없습니다."}
	return {"effective_pressure_pa": pressure, "momentum_ratio": momentum_ratio, "number_ratio": number_ratio, "upstream_dynamic_pa": upstream.dynamic_pressure_pa, "upstream_thermal_pa": upstream.thermal_pressure_pa, "upstream_magnetic_pa": upstream.magnetic_pressure_pa}

static func standoff(c: Dictionary, pressure_pa: float) -> float:
	var moment: float = c.planet_b_t * pow(c.radius_m, 3.0) * 4.0 * PI / EM.MU0
	var sources := [{"offset": EM.vec(), "moment": EM.mul(EM.direction(c.planet_angle_deg, c.planet_elevation_deg), moment), "radius": c.radius_m}]
	return Confined.balance_radius(sources, c.radius_m, pressure_pa)

## Entry efficiency is the shell weight divided by that branch's exposure
## weight. Keep the raw shell-weight change separately: feedback changes the
## exposed population, so the two reductions are generally different.
static func entry_metrics(off_entry: Dictionary, on_entry: Dictionary) -> Dictionary:
	var off_exposure: float = off_entry.get("exposure_weight", 0.0)
	var on_exposure: float = on_entry.get("exposure_weight", 0.0)
	var off_shell: float = off_entry.get("shell_weight", 0.0)
	var on_shell: float = on_entry.get("shell_weight", 0.0)
	var off_ratio := off_shell / off_exposure if off_exposure > 0.0 else NAN
	var on_ratio := on_shell / on_exposure if on_exposure > 0.0 else NAN
	var region_metrics := {}
	for name in ["polar_day", "polar_night", "mid_day", "mid_night", "low_day", "low_night"]:
		var off_weight: float = off_entry.get("regions", {}).get(name, {}).get("weight", 0.0)
		var on_weight: float = on_entry.get("regions", {}).get(name, {}).get("weight", 0.0)
		var off_part := off_weight / off_exposure if off_exposure > 0.0 else NAN
		var on_part := on_weight / on_exposure if on_exposure > 0.0 else NAN
		region_metrics[name] = {"off_weight": off_weight, "on_weight": on_weight, "off_ratio": off_part, "on_ratio": on_part,
			"eta_pct": (1.0 - on_part / off_part) * 100.0 if is_finite(off_part) and off_part > 0.0 and is_finite(on_part) else NAN,
			"eta_weight_pct": (1.0 - on_weight / off_weight) * 100.0 if off_weight > 0.0 else NAN}
	return {"off_entry_ratio": off_ratio, "on_entry_ratio": on_ratio,
		"eta_entry_pct": (1.0 - on_ratio / off_ratio) * 100.0 if is_finite(off_ratio) and off_ratio > 0.0 and is_finite(on_ratio) else NAN,
		"eta_entry_weight_pct": (1.0 - on_shell / off_shell) * 100.0 if off_shell > 0.0 else NAN,
		"entry_region_reductions": region_metrics}

## The line must lie outside the planetary boundary and must not intersect
## the satellite boundary. A line wholly inside the satellite tail is reported
## separately: it does not cross that boundary, but remains a model limitation.
static func probe(c: Dictionary, planet_r0: float) -> Dictionary:
	var model := Confined.new(c)
	var sat := model.satellite_position(0.0)
	if Confined.contains(sat, planet_r0): return {"error": "위성이 행성 자기권계면 안쪽에 있어 이 칸을 제외합니다.", "overlap": true}
	var x: float = -(planet_r0 + 2.0 * c.radius_m)
	var half := 0.5 * planet_r0
	var domain := Config.domain(c)
	if x <= domain.xmin or x >= domain.xmax or half > domain.height: return {"error": "압력 탐침이 계산 영역 밖입니다."}
	var exposure_halfwidth: float = planet_r0 * pow(2.0, Confined.ALPHA) + 0.3 * c.radius_m
	if exposure_halfwidth > domain.height: return {"error": "변경된 자기권 노출면이 계산 영역을 벗어납니다."}
	var satellite_r0: float = model.satellite_r0[0]
	var previous_inside := false
	var first := true
	var near_boundary := false
	var spacing := 2.0 * half / 256.0
	for i in range(257):
		var y := -half + i * spacing
		var point := EM.vec(x, y)
		if Confined.contains(point, planet_r0): return {"error": "압력 탐침이 행성 경계 안쪽과 겹칩니다."}
		if satellite_r0 <= 0.0 or not is_finite(satellite_r0): continue
		var local := EM.add(point, EM.mul(sat, -1.0))
		var radial := sqrt(local[0] * local[0] + local[1] * local[1])
		var gap := radial - Confined.boundary_radius(local, satellite_r0)
		var inside := gap <= 0.0
		if absf(gap) < 2.0 * spacing: near_boundary = true
		if not first and inside != previous_inside: return {"error": "압력 탐침이 위성 자기권 경계와 교차합니다."}
		first = false
		previous_inside = inside
	if near_boundary: return {"error": "압력 탐침이 위성 경계에 너무 가까워 교차 여부를 구분할 수 없습니다."}
	return {"x_m": x, "halfheight_m": half, "satellite_tail_inside": not first and previous_inside}

static func run(c: Dictionary, timing: Dictionary, flag: RefCounted, attempt: Callable) -> Dictionary:
	var settings := c.duplicate(true)
	settings.erase("planet_effective_pressure_pa")
	var upstream_model := Confined.new(settings)
	var off_r0: float = upstream_model.planet_r0[0]
	if off_r0 <= 0.0 or not is_finite(off_r0): return {"error": "행성 자기권 경계를 계산할 수 없습니다."}
	var history: Array = []
	var final_row := {}
	var total_wall := 0.0; var total_work := 0
	var converged := false
	var all_reliable := true
	for i in range(MAX_ITERATIONS):
		if flag != null and flag.cancelled: return {"error": "cancelled", "shadow_iterations": history}
		var current_r0 := standoff(settings, settings.get("planet_effective_pressure_pa", Scaling.upstream(settings).total_pressure_pa))
		var geometry := probe(settings, current_r0)
		if geometry.has("error"):
			geometry.merge({"shadow_iterations": history, "wall_s": total_wall, "particle_steps": total_work}, true)
			return geometry
		settings.pressure_probe_enabled = true
		settings.pressure_probe_x_m = geometry.x_m
		settings.pressure_probe_halfheight_m = geometry.halfheight_m
		var row: Dictionary = attempt.call(settings, timing, flag)
		if row.has("error"):
			row.merge({"shadow_iterations": history, "wall_s": total_wall, "particle_steps": total_work}, true)
			return row
		all_reliable = all_reliable and row.get("numerically_reliable", false)
		total_wall += row.get("wall_s", 0.0); total_work += row.get("particle_steps", 0)
		var pressure := effective_pressure(settings, row)
		if pressure.has("error"):
			pressure.merge({"shadow_iterations": history, "wall_s": total_wall, "particle_steps": total_work}, true)
			return pressure
		var proposed := standoff(settings, pressure.effective_pressure_pa)
		if not is_finite(proposed) or proposed <= 0.0: return {"error": "유효 압력에서 행성 경계를 계산할 수 없습니다.", "shadow_iterations": history}
		var change := absf(proposed - current_r0) / current_r0
		history.append({"index": i + 1, "r0_m": current_r0, "proposed_r0_m": proposed, "relative_change": change, "probe": geometry, "pressure": pressure, "off_probe_crossings": row.get("off_probe_crossings", 0), "on_probe_crossings": row.get("on_probe_crossings", 0), "numerically_reliable": row.get("numerically_reliable", false), "overflow_retired": row.get("overflow_retired", 0), "retry_count": row.get("retry_count", 0)})
		final_row = row
		if i >= 1 and change < RELATIVE_TOLERANCE: converged = true; break
		settings["planet_effective_pressure_pa"] = pressure.effective_pressure_pa
	final_row["shadow_iterations"] = history
	final_row["shadow_converged"] = converged
	final_row["shadow_status"] = "수렴" if converged else "3회 반복 후 미수렴"
	final_row["numerically_reliable"] = all_reliable
	if not all_reliable: final_row["numerical_status"] = "수치 신뢰 부족 · 반복 단계 포함"
	final_row["off_standoff_m"] = off_r0
	final_row["standoff_change_m"] = final_row.on_standoff_m - off_r0
	final_row["off_geo_exposed"] = off_r0 < 6.6 * c.radius_m
	final_row["on_geo_exposed"] = final_row.on_standoff_m < 6.6 * c.radius_m
	final_row.merge(entry_metrics(final_row.off_entry, final_row.on_entry), true)
	final_row["wall_s"] = total_wall; final_row["particle_steps"] = total_work
	return final_row
