extends RefCounted
## Apply sample and numerical-quality gates before any physical comparison.
const MINIMUM_SHELL_SAMPLES := 50

static func assess(north: Dictionary, south: Dictionary) -> Dictionary:
	var result := {"status": "표본 부족", "minimum_samples_per_direction": MINIMUM_SHELL_SAMPLES,
		"literature_comparison": "미확인: 1.5 Rp 껍질과 같은 분모의 남북 IMF 관측 범위 없음",
		"north_samples": north.get("samples", 0), "south_samples": south.get("samples", 0),
		"north_ratio": north.get("ratio", NAN), "south_ratio": south.get("ratio", NAN)}
	if north.get("unreliable_seed_count", 0) > 0 or south.get("unreliable_seed_count", 0) > 0:
		result.status = "수치 신뢰 부족"
		return result
	if result.north_samples < MINIMUM_SHELL_SAMPLES or result.south_samples < MINIMUM_SHELL_SAMPLES:
		return result
	if not is_finite(float(result.north_ratio)) or not is_finite(float(result.south_ratio)):
		result.status = "분모 부족"
		return result
	for direction in ["north", "south"]:
		var value: Dictionary = north if direction == "north" else south
		var weight: float = value.get("shell_weight", 0.0)
		if weight <= 0.0:
			result.status = "분모 부족"
			return result
		var fraction: float = value.get("regions", {}).get("low_day", {}).get("weight", 0.0) / weight
		result[direction + "_low_day_fraction"] = fraction
		result[direction + "_low_day_pass"] = fraction <= 0.1
	result["south_greater_than_north"] = result.south_ratio > result.north_ratio
	result.status = "기준 통과" if result.south_greater_than_north and result.north_low_day_pass and result.south_low_day_pass else "기준 미달"
	return result
