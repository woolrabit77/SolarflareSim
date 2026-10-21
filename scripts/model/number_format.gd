extends RefCounted

static func number(value: float, digits: int = 5) -> String:
	if not is_finite(value):
		return "N/A"
	if value == 0.0:
		return "0"
	var exponent := int(floorf(log(absf(value)) / log(10.0)))
	if exponent >= digits or exponent < -2:
		return String.num(value / pow(10.0, exponent), maxi(0, digits - 1)) + "e" + str(exponent)
	return String.num(value, maxi(0, digits - exponent - 1))
