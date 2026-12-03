extends RefCounted
## Analytical shield scaling, influence radii and physics-regime classification.
## Order-of-magnitude pressure-balance estimates in SI units. These are not
## particle results; they bound what a magnetic obstacle of a given size can do.
const EM = preload("res://scripts/physics/em.gd")
const Fields = preload("res://scripts/physics/fields.gd")
const C_LIGHT: float = 299792458.0
const EPS0: float = 8.8541878128e-12
const EARTH_MOMENT_AM2: float = 8.0e22
const GAMMA: float = 5.0 / 3.0
## Chapman–Ferraro boundary currents roughly double the source field at the nose.
const COMPRESSION: float = 2.0

static func upstream(c: Dictionary) -> Dictionary:
	var d: float = c.distance_au
	var n: float = c.density_1au_m3 / (d * d)
	var t_i: float = c.temperature_1au_k * pow(d, -0.7)
	var t_e: float = c.electron_temperature_1au_k * pow(d, -0.7)
	var b1 := EM.mul(EM.direction(c.imf_angle_deg, c.imf_elevation_deg), c.imf_1au_t)
	var b: float = EM.length(EM.vec(b1[0] / (d * d), b1[1] / d, b1[2] / d))
	var m_i: float = c.ion_mass_kg
	var p_dyn: float = n * m_i * c.speed_m_s * c.speed_m_s
	var p_th: float = n * EM.KB * (t_i + t_e * c.ion_charge_c / EM.QE)
	var p_b: float = EM.magnetic_pressure(b)
	return {"density_m3": n, "speed_m_s": c.speed_m_s, "ion_temperature_k": t_i, "electron_temperature_k": t_e,
		"imf_t": b, "dynamic_pressure_pa": p_dyn, "thermal_pressure_pa": p_th, "magnetic_pressure_pa": p_b,
		"total_pressure_pa": p_dyn + p_th + p_b, "sound_speed_m_s": sqrt(GAMMA * EM.KB * (t_i + t_e) / m_i),
		"thermal_speed_m_s": sqrt(EM.KB * t_i / m_i)}

## Source field needed at the nose: (f·B)²/(2µ0) = P.
static func balance_field(pressure_pa: float, compression: float = COMPRESSION) -> float:
	return sqrt(2.0 * EM.MU0 * maxf(pressure_pa, 0.0)) / compression

static func satellite_config(c: Dictionary, moment_scale: float) -> Dictionary:
	var s := c.duplicate(true)
	s.shield_on = true
	s.satellite_enabled = true
	s.planet_field_enabled = false
	s.sat_moment_am2 = c.sat_moment_am2 * moment_scale
	s.sat_ampere_turns = c.sat_ampere_turns * moment_scale
	var sources: Array = []
	for source in c.custom_sources:
		var copy: Dictionary = source.duplicate()
		copy.moment_am2 = source.moment_am2 * moment_scale
		sources.append(copy)
	s.custom_sources = sources
	return s

## |B| of the satellite alone at distance r sunward of its center.
static func sunward_field(c: Dictionary, r: float) -> float:
	var f := Fields.new(c)
	var center: PackedFloat64Array = f.satellite_position(0.0)
	return EM.length(f.satellite_field(EM.vec(center[0] - r, center[1]), 0.0))

## Distance sunward of the satellite where its field balances the wind. NAN: no bubble.
static func bubble_radius(c: Dictionary, pressure_pa: float, compression: float = COMPRESSION) -> float:
	if c.geometry == "Toroidal":
		return NAN
	var target := balance_field(pressure_pa, compression)
	var s := satellite_config(c, 1.0)
	var inner: float = maxf(s.sat_radius_m, 1.0)
	if target <= 0.0 or sunward_field(s, inner) < target:
		return NAN
	var outer: float = inner
	for i in range(80):
		outer *= 2.0
		if sunward_field(s, outer) < target:
			break
	if sunward_field(s, outer) >= target:
		return INF
	var lo: float = outer * 0.5
	var hi: float = outer
	for i in range(60):
		var mid := sqrt(lo * hi)
		if sunward_field(s, mid) >= target: lo = mid
		else: hi = mid
	return sqrt(lo * hi)

## Largest radius shown by the influence estimates; beyond this a source is treated as unbounded.
const MAX_INFLUENCE_R: float = 400.0

## Distance from a dipole of equatorial surface field b_surface_t and radius radius_m
## where its magnetic pressure equals pressure_pa: r = R (B^2 / (2 mu0 P))^(1/6).
static func dipole_influence(b_surface_t: float, radius_m: float, pressure_pa: float) -> float:
	if b_surface_t <= 0.0 or pressure_pa <= 0.0: return radius_m
	return maxf(radius_m, radius_m * pow(b_surface_t * b_surface_t / (2.0 * EM.MU0 * pressure_pa), 1.0 / 6.0))

## Influence radii (m) of the planet and the satellite where each field's magnetic pressure
## equals the wind dynamic pressure (no compression factor). A body without a field
## influences only its own size; the planet is always at least its radius.
static func influence(c: Dictionary) -> Dictionary:
	var pressure: float = upstream(c).dynamic_pressure_pa
	var cap: float = MAX_INFLUENCE_R * c.radius_m
	var planet: float = c.radius_m
	if c.planet_field_enabled and c.planet_b_t > 0.0:
		planet = minf(dipole_influence(c.planet_b_t, c.radius_m, pressure), cap)
	var satellite: float = c.sat_radius_m
	if c.get("satellite_enabled", true):
		var bubble := bubble_radius(c, pressure, 1.0)
		if bubble == INF: satellite = cap
		elif is_finite(bubble): satellite = minf(maxf(bubble, c.sat_radius_m), cap)
	return {"planet_m": planet, "satellite_m": satellite, "pressure_pa": pressure}

## Moment (same units as the configured source) that puts the balance point at radius r.
static func required_moment(c: Dictionary, radius_m: float, pressure_pa: float) -> float:
	if c.geometry == "Toroidal":
		return INF
	var reference := absf(reference_moment(c))
	if reference == 0.0 and c.geometry == "Custom":
		return INF
	var unit := satellite_config(c, 1.0 / reference) if reference > 0.0 else satellite_config(c, 1.0)
	if reference == 0.0: unit.sat_moment_am2 = 1.0
	var b := sunward_field(unit, maxf(radius_m, unit.sat_radius_m * 1.0001))
	return balance_field(pressure_pa) / b if b > 0.0 else INF

static func reference_moment(c: Dictionary) -> float:
	match c.geometry:
		"Toroidal": return c.sat_ampere_turns
		"Custom":
			var largest := 0.0
			for source in c.custom_sources: largest = maxf(largest, absf(source.moment_am2))
			return largest
	return c.sat_moment_am2

## A deflected-flow cavity refills from its edges at about the sound speed.
static func refill_slope(w: Dictionary) -> float:
	return w.sound_speed_m_s / maxf(w.speed_m_s, 1.0)

## Obstacle radius needed so that a protected half-width remains in shadow after distance d.
static func required_radius(w: Dictionary, protected_half_width_m: float, distance_m: float) -> float:
	return protected_half_width_m + distance_m * refill_slope(w)

static func shadow(c: Dictionary, w: Dictionary, bubble_m: float, distance_m: float) -> Dictionary:
	var slope := refill_slope(w)
	if not is_finite(bubble_m):
		return {"length_m": 0.0 if is_nan(bubble_m) else INF, "half_width_at_planet_m": 0.0, "slope": slope}
	return {"length_m": bubble_m / maxf(slope, 1e-12), "half_width_at_planet_m": maxf(bubble_m - distance_m * slope, 0.0), "slope": slope}

static func summary(c: Dictionary, protected_half_width_m: float) -> Dictionary:
	var w := upstream(c)
	var p: float = w.total_pressure_pa
	var distance: float = Fields.new(c).satellite_position(0.0)[0] * -1.0
	var bubble := bubble_radius(c, p)
	var need_r := required_radius(w, protected_half_width_m, distance)
	var need_m := required_moment(c, need_r, p)
	return {"wind": w, "balance_field_t": balance_field(p), "boundary_field_t": balance_field(p) * COMPRESSION,
		"distance_m": distance, "bubble_m": bubble, "shadow": shadow(c, w, bubble, distance),
		"required_radius_m": need_r, "required_moment": need_m, "earth_moment_ratio": need_m / EARTH_MOMENT_AM2 if c.geometry != "Toroidal" else INF,
		"influence": influence(c),
		"regime": regime(c, w, bubble, p, distance)}

## Required moment versus sunward distance for one wind condition (log-spaced).
static func requirement_curve(c: Dictionary, protected_half_width_m: float, d_min: float, d_max: float, count: int = 40) -> PackedVector2Array:
	var w := upstream(c)
	var points := PackedVector2Array()
	for i in range(count):
		var d := d_min * pow(d_max / d_min, float(i) / float(count - 1))
		var m := required_moment(c, required_radius(w, protected_half_width_m, d), w.total_pressure_pa)
		if is_finite(m) and m > 0.0:
			points.append(Vector2(d, m))
	return points

static func ion_inertial_length(w: Dictionary, c: Dictionary) -> float:
	var omega := sqrt(w.density_m3 * c.ion_charge_c * c.ion_charge_c / (EPS0 * c.ion_mass_kg))
	return C_LIGHT / maxf(omega, 1e-30)

static func gyroradius(c: Dictionary, speed: float, b: float) -> float:
	return c.ion_mass_kg * speed / (c.ion_charge_c * b) if b > 0.0 else INF

## Which tool can be trusted for a bubble of size L.
static func regime(c: Dictionary, w: Dictionary, bubble_m: float, pressure_pa: float, distance_m: float) -> Dictionary:
	var d_i := ion_inertial_length(w, c)
	var r_b := gyroradius(c, w.speed_m_s, balance_field(pressure_pa) * COMPRESSION)
	var r_up := gyroradius(c, w.speed_m_s, w.imf_t)
	var notes: Array = ["2차원 단면 계산이라 측면(새벽·저녁 쪽)으로 돌아가는 경로와 경도 방향 drift는 반영되지 않습니다."]
	var result := {"ion_inertial_m": d_i, "boundary_gyroradius_m": r_b, "upstream_gyroradius_m": r_up, "notes": notes}
	if c.geometry == "Toroidal":
		result.merge({"id": "none", "title": "외부장 없음", "detail": "이상적 토로이드는 코일 밖 자기장이 0이라 태양풍을 밀어낼 경계가 생기지 않습니다.", "particle": "적합", "theory": "적합"})
	elif not is_finite(bubble_m) and is_nan(bubble_m):
		result.merge({"id": "none", "title": "자기 거품 없음", "detail": "위성 표면의 자기압이 상류 총압보다 작아 압력 균형 경계를 찾지 못했습니다.", "particle": "적합", "theory": "적합"})
	elif bubble_m >= 10.0 * d_i and bubble_m >= 10.0 * r_b:
		result.merge({"id": "fluid", "title": "유체(MHD) 영역", "detail": "자기 거품이 이온 관성 길이와 회전 반경보다 훨씬 큽니다. 이 경우 자기권계면 전류와 압축이 지배적이라 시험 입자로는 경계를 재현하지 못하므로, 압력 균형 이론이 더 신뢰할 만합니다.", "particle": "낮음", "theory": "적합"})
	elif bubble_m < d_i and bubble_m < r_b:
		result.merge({"id": "kinetic", "title": "비자화 산란 영역", "detail": "자기 거품이 이온 관성 길이와 회전 반경보다 작습니다. 이온은 거의 휘지 않으며, 전자와 이온이 분리되며 생기는 전기장이 차폐를 좌우합니다. 시험 입자 계산에는 이 전기장이 없어 차폐를 실제보다 작게 평가할 수 있습니다.", "particle": "부분", "theory": "낮음"})
	else:
		result.merge({"id": "transition", "title": "운동론 전이 영역", "detail": "자기 거품의 크기가 이온 관성 길이와 회전 반경에 가깝습니다. 유체 이론도 단일 입자 계산도 맞지 않는 영역이라 hybrid/PIC 계산이 필요하며, 두 결과 모두 정량적인 값으로 쓰기 어렵습니다.", "particle": "낮음", "theory": "낮음"})
	return result
