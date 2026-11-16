extends RefCounted
## Colour of the field-strength map and of its legend: one function so that they cannot drift apart.
## t = 0 (weakest field, 0.1 nT) is violet, t = 1 (strongest, 1 mT) is red, in between blue, green, yellow, orange.
## Saturation and brightness are moderated so that the particles (cyan to gold), the field lines and the labels
## stay readable on top of the map.
const HUE_WEAK := 0.78
const HUE_STRONG := 0.0
const SATURATION := 0.85
const VALUE_WEAK := 0.28
const VALUE_STRONG := 0.46

static func field_color(t: float) -> Color:
	var x := clampf(t, 0.0, 1.0)
	return Color.from_hsv(lerpf(HUE_WEAK, HUE_STRONG, x), SATURATION, lerpf(VALUE_WEAK, VALUE_STRONG, x))

## t on the log scale of the map: 0 at 0.1 nT, 1 at 1 mT (seven decades from 1e-10 T).
static func field_t(b_tesla: float) -> float:
	return clampf((log(maxf(b_tesla, 1e-12)) / log(10.0) + 10.0) / 7.0, 0.0, 1.0)
