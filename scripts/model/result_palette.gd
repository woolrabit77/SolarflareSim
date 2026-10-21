extends RefCounted
## Physical bounds in SI; presentation units never change the underlying range.
var magnetic_unit: String="nT"
var ranges: Dictionary={"b":{"low":0.0,"high":1e-7,"log":false},"n_m3":{"low":0.0,"high":2e7,"log":false},"speed":{"low":0.0,"high":6e5,"log":false},"p_pa":{"low":0.0,"high":1e-9,"log":false},"j":{"low":0.0,"high":1e-6,"log":false}}
const LABELS={"b":"자기장 |B|","n_m3":"밀도","speed":"속도","p_pa":"압력","j":"전류 |J|"}

func factor(field: String) -> float:
	return {"nT":1e-9,"µT":1e-6,"mT":1e-3,"T":1.0}[magnetic_unit] if field=="b" else {"n_m3":1e6,"speed":1e3,"p_pa":1e-9,"j":1e-6}[field]

func unit(field: String) -> String:
	return magnetic_unit if field=="b" else {"n_m3":"cm⁻³","speed":"km/s","p_pa":"nPa","j":"µA/m²"}[field]

func set_range(field: String, low: float, high: float, logarithmic: bool) -> bool:
	if not is_finite(low) or not is_finite(high) or low<0 or high<=low or (logarithmic and low<=0):return false
	ranges[field]={"low":low,"high":high,"log":logarithmic};return true

static func fraction(value: float, low: float, high: float, logarithmic: bool) -> float:
	if logarithmic:return clampf((log(maxf(value,1e-30))-log(maxf(low,1e-30)))/maxf(log(maxf(high,1e-30))-log(maxf(low,1e-30)),1e-30),0.0,1.0)
	return clampf((value-low)/maxf(high-low,1e-30),0.0,1.0)

static func color(value: float, low: float, high: float, logarithmic: bool, alpha: float=0.9) -> Color:
	return Color.from_hsv(0.72*(1.0-fraction(value,low,high,logarithmic)),0.9,0.95,alpha)
