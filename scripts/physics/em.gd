extends RefCounted
## Double precision scalar math. All public arguments use SI units.
const MU0: float = 1.25663706212e-6
const KB: float = 1.380649e-23
const MP: float = 1.67262192369e-27
const ME: float = 9.1093837139e-31
const QE: float = 1.602176634e-19
const AU: float = 1.495978707e11
const RSUN: float = 6.957e8 # IAU nominal solar radius, meters.
const G: float = 6.67430e-11

static func vec(x: float = 0.0, y: float = 0.0, z: float = 0.0) -> PackedFloat64Array:
	return PackedFloat64Array([x, y, z])

static func add(a: PackedFloat64Array, b: PackedFloat64Array) -> PackedFloat64Array:
	return vec(a[0] + b[0], a[1] + b[1], a[2] + b[2])

static func mul(a: PackedFloat64Array, s: float) -> PackedFloat64Array:
	return vec(a[0] * s, a[1] * s, a[2] * s)

static func dot(a: PackedFloat64Array, b: PackedFloat64Array) -> float:
	return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]

static func length(a: PackedFloat64Array) -> float:
	return sqrt(dot(a, a))

static func cross(a: PackedFloat64Array, b: PackedFloat64Array) -> PackedFloat64Array:
	return vec(a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])

static func direction(angle_deg: float, elevation_deg: float = 0.0) -> PackedFloat64Array:
	var a := deg_to_rad(angle_deg)
	var e := deg_to_rad(elevation_deg)
	return vec(cos(a) * cos(e), sin(a) * cos(e), sin(e))

static func dipole(r: PackedFloat64Array, moment: PackedFloat64Array, radius: float) -> PackedFloat64Array:
	var d := length(r)
	# Uniformly magnetized sphere interior avoids a singular point dipole.
	if d < radius:
		return mul(moment, MU0 / (2.0 * PI * pow(radius, 3.0)))
	var n := mul(r, 1.0 / maxf(d, 1e-30))
	return mul(add(mul(n, 3.0 * dot(moment, n)), mul(moment, -1.0)), MU0 / (4.0 * PI * pow(d, 3.0)))

static func toroid(r: PackedFloat64Array, axis: PackedFloat64Array, major: float, minor: float, ampere_turns: float) -> PackedFloat64Array:
	var axial := dot(r, axis)
	var radial := add(r, mul(axis, -axial))
	var rho := length(radial)
	if rho < 1e-20 or pow(rho - major, 2.0) + axial * axial > minor * minor:
		return vec()
	return mul(cross(axis, radial), MU0 * ampere_turns / (2.0 * PI * rho * rho))

static func dynamic_pressure(n: float, speed: float) -> float:
	return n * MP * speed * speed

static func magnetic_pressure(b: float) -> float:
	return b * b / (2.0 * MU0)

static func boris_velocity(v: PackedFloat64Array, e: PackedFloat64Array, b: PackedFloat64Array, qm: float, dt: float) -> PackedFloat64Array:
	var half_e := mul(e, qm * dt * 0.5)
	var vm := add(v, half_e)
	var t := mul(b, qm * dt * 0.5)
	var s := mul(t, 2.0 / (1.0 + dot(t, t)))
	var vp := add(vm, cross(vm, t))
	return add(add(vm, cross(vp, s)), half_e)
