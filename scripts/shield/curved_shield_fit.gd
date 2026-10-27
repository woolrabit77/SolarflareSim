extends RefCounted
## Linear image-dipole least-squares projector on the z=0 Shue meridian.
## The fixed normalized geometry and projector are generated offline; no
## numerical library is needed by the application.
const EM = preload("res://scripts/physics/em.gd")
const IMAGE_COUNT := 17
const SAMPLE_COUNT := 128
const NOSE_IMAGE := 8
const TABLE_PATH := "res://assets/research/shield-curved-projector.json"
static var _table: Dictionary = _load_table()

static func _load_table() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(TABLE_PATH))
	if not parsed is Dictionary or parsed.get("image_positions", []).size() != IMAGE_COUNT or parsed.get("projector", []).size() != 2 * IMAGE_COUNT:
		push_error("Curved shield projector is missing or invalid")
		return {}
	return parsed

static func table() -> Dictionary:
	return _table

static func coefficients(sources: Array, r0: float) -> PackedFloat64Array:
	var result := PackedFloat64Array()
	result.resize(IMAGE_COUNT * 3)
	if sources.is_empty() or r0 <= 0 or not is_finite(r0): return result
	var data := table()
	if data.is_empty(): return result
	var centered := true
	var moment := EM.vec()
	for source in sources:
		centered = centered and EM.length(source.offset) < 1e-14 * r0 and source.radius <= r0
		moment = EM.add(moment, source.moment)
	if centered:
		for i in range(IMAGE_COUNT):
			result[3 * i] = data.coefficients_x[i][0] * moment[0] + data.coefficients_y[i][0] * moment[1]
			result[3 * i + 1] = data.coefficients_x[i][1] * moment[0] + data.coefficients_y[i][1] * moment[1]
	else:
		var rhs := PackedFloat64Array()
		rhs.resize(SAMPLE_COUNT)
		for j in range(SAMPLE_COUNT):
			var point := EM.vec(data.sample_positions[j][0], data.sample_positions[j][1])
			var field := EM.vec()
			for source in sources:
				var relative := EM.add(point, EM.mul(source.offset, -1.0 / r0))
				field = EM.add(field, EM.dipole(relative, source.moment, source.radius / r0))
			rhs[j] = -(field[0] * data.sample_normals[j][0] + field[1] * data.sample_normals[j][1]) * (4.0 * PI / EM.MU0)
		for i in range(IMAGE_COUNT):
			for component in range(2):
				var value := 0.0
				for j in range(SAMPLE_COUNT): value += data.projector[2 * i + component][j] * rhs[j]
				result[3 * i + component] = value
	# Bz has no normal component in this 2D slice and cannot be determined by
	# the normal-field fit. Retain a single planar z image at the nose.
	result[3 * NOSE_IMAGE + 2] = moment[2]
	return result

static func field(p: PackedFloat64Array, center: PackedFloat64Array, r0: float, moments: PackedFloat64Array) -> PackedFloat64Array:
	if r0 <= 0 or not is_finite(r0): return EM.vec()
	var data := table()
	var result := EM.vec()
	for i in range(IMAGE_COUNT):
		var offset := EM.vec(center[0] + r0 * data.image_positions[i][0], center[1] + r0 * data.image_positions[i][1], center[2])
		var moment := EM.vec(moments[3 * i], moments[3 * i + 1], moments[3 * i + 2])
		result = EM.add(result, EM.dipole(EM.add(p, EM.mul(offset, -1.0)), moment, 1.0))
	return result
