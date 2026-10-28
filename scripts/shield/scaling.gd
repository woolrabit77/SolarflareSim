extends RefCounted
## Analytical shield scaling and physics-regime classification.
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
static func balance_field(pressure_pa: float) -> float:
	return sqrt(2.0 * EM.MU0 * maxf(pressure_pa, 0.0)) / COMPRESSION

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
	# This solve asks for the uncompressed source alone. Avoid constructing a
	# second confined-boundary solve at every bisection sample.
	var raw := c.duplicate(false); raw.field_model = "vacuum"
	var f := Fields.new(raw)
	var center: PackedFloat64Array = f.satellite_position(0.0)
	return EM.length(f.satellite_field(EM.vec(center[0] - r, center[1]), 0.0))

## Distance sunward of the satellite where its field balances the wind. NAN: no bubble.
static func bubble_radius(c: Dictionary, pressure_pa: float) -> float:
	if c.geometry == "Toroidal":
		return NAN
	var target := balance_field(pressure_pa)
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

## Planet magnetopause nose with the same compression-corrected balance.
static func planet_standoff(c: Dictionary, pressure_pa: float) -> float:
	if not c.planet_field_enabled or c.planet_b_t <= 0.0:
		return NAN
	var f := Fields.new(c)
	var target := balance_field(pressure_pa)
	var r: float = c.radius_m
	if EM.length(f.planet_field(EM.vec(-r, 0.0))) < target:
		return NAN
	var lo := r
	var hi := r * 2.0
	while EM.length(f.planet_field(EM.vec(-hi, 0.0))) >= target and hi < r * 1e4: hi *= 2.0
	for i in range(60):
		var mid := sqrt(lo * hi)
		if EM.length(f.planet_field(EM.vec(-mid, 0.0))) >= target: lo = mid
		else: hi = mid
	return sqrt(lo * hi)

## Farris–Russell gasdynamic nose offset, gamma=5/3; curvature radius ~= Rmp.
static func bow_shock(c: Dictionary, w: Dictionary, magnetopause_m: float) -> float:
	var fast2: float = (w.imf_t * w.imf_t / EM.MU0 + GAMMA * w.thermal_pressure_pa) / (w.density_m3 * c.ion_mass_kg)
	var mach2: float = w.speed_m_s * w.speed_m_s / maxf(fast2, 1e-30)
	if not is_finite(magnetopause_m) or mach2 <= 1.05 * 1.05: return NAN
	return magnetopause_m * (1.0 + 0.81 * ((GAMMA - 1) * mach2 + 2.0) / ((GAMMA + 1) * (mach2 - 1.0)))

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
	# The theoretical intrinsic magnetosphere remains visible in satellite-only runs.
	var planet_c := c.duplicate(true)
	planet_c.planet_field_enabled = true
	var planet_mp := planet_standoff(planet_c, p)
	return {"wind": w, "balance_field_t": balance_field(p), "boundary_field_t": balance_field(p) * COMPRESSION,
		"distance_m": distance, "bubble_m": bubble, "shadow": shadow(c, w, bubble, distance),
		"required_radius_m": need_r, "required_moment": need_m, "earth_moment_ratio": need_m / EARTH_MOMENT_AM2 if c.geometry != "Toroidal" else INF,
		"planet_standoff_m": planet_mp, "bow_shock_m": bow_shock(c, w, planet_mp), "inside_planet_magnetosphere": c.planet_field_enabled and is_finite(planet_mp) and distance < planet_mp,
		"regime": regime(c, w, bubble, p, distance, planet_mp if c.planet_field_enabled else NAN)}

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
static func regime(c: Dictionary, w: Dictionary, bubble_m: float, pressure_pa: float, distance_m: float, planet_mp_m: float) -> Dictionary:
	var d_i := ion_inertial_length(w, c)
	var r_b := gyroradius(c, w.speed_m_s, balance_field(pressure_pa) * COMPRESSION)
	var r_up := gyroradius(c, w.speed_m_s, w.imf_t)
	var notes: Array = ["2D 단면 계산: 측면(새벽·저녁) 우회와 경도 방향 drift가 빠집니다."]
	if is_finite(planet_mp_m) and distance_m < planet_mp_m:
		notes.push_front("위성이 행성 자기권계면(%.1f Rp) 안쪽입니다. 실제로는 태양풍에 직접 노출되지 않습니다." % (planet_mp_m / c.radius_m))
	var result := {"ion_inertial_m": d_i, "boundary_gyroradius_m": r_b, "upstream_gyroradius_m": r_up, "notes": notes}
	if c.geometry == "Toroidal":
		result.merge({"id": "none", "title": "외부장 없음", "detail": "이상적 토로이드는 코일 밖 자기장이 0이라 태양풍을 밀어낼 경계가 생기지 않습니다.", "particle": "적합", "theory": "적합"})
	elif not is_finite(bubble_m) and is_nan(bubble_m):
		result.merge({"id": "none", "title": "자기 거품 없음", "detail": "위성 표면의 자기압이 상류 총압보다 작아 압력 균형 경계를 찾지 못했습니다.", "particle": "적합", "theory": "적합"})
	elif bubble_m >= 10.0 * d_i and bubble_m >= 10.0 * r_b:
		result.merge({"id": "fluid", "title": "유체(MHD) 영역", "detail": "거품이 이온 관성 길이·회전 반경보다 훨씬 큽니다. 자기권계면 전류와 압축이 지배적이므로 시험 입자는 경계를 만들지 못합니다. 압력 균형 이론이 더 신뢰할 만합니다.", "particle": "낮음", "theory": "적합"})
	elif bubble_m < d_i and bubble_m < r_b:
		result.merge({"id": "kinetic", "title": "비자화 산란 영역", "detail": "거품이 이온 관성 길이·회전 반경보다 작습니다. 이온은 거의 휘지 않고, 전자–이온 분리로 생기는 전기장이 차폐를 좌우합니다. 시험 입자는 이 전기장이 없어 차폐를 과소평가할 수 있습니다.", "particle": "부분", "theory": "낮음"})
	else:
		result.merge({"id": "transition", "title": "운동론 전이 영역", "detail": "거품 크기가 이온 관성 길이·회전 반경과 비슷합니다. 유체도 단일 입자도 아닌 영역으로 hybrid/PIC 계산이 필요합니다. 두 결과 모두 정량값으로 쓰기 어렵습니다.", "particle": "낮음", "theory": "낮음"})
	return result
