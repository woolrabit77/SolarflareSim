extends RefCounted
## GDScript's percent formatter has no %g; keep SI labels compact explicitly.
static func number(value: float, significant: int = 4) -> String:
	if not is_finite(value): return "N/A"
	if value == 0.0: return "0"
	var power := floori(log(absf(value)) / log(10.0))
	if power >= 5 or power <= -3:
		return "%s e%d" % [String.num(value / pow(10.0, power), significant - 1), power]
	return String.num(value, clampi(significant - 1 - power, 0, 6))
