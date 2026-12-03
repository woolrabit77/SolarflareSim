extends RefCounted
## One table of channel descriptions (Korean, with units). The channel menu, chips, chart
## headers and the help dialog all read it, so every place explains a channel the same way.
const Recorder = preload("res://scripts/shield/recorder.gd")
const SURFACE_NOTE := "참고: 행성 자기장이 켜져 있으면(기본값) 시험 입자가 행성 표면에 닿지 않으므로 이 값은 설계상 0입니다. 행성 자기장을 끄거나 화성이나 금성을 고르면 값이 나옵니다."
const GROUP_TEXT := {"gate": "측정면(게이트)", "counter": "추적 입자 개수", "diagnostic": "계산 진단", "reference": "상류 기준값", "surface": "행성 표면 도달", "ratio": "비율", "zone": "행성 근처 영역 밀도"}
const KIND_TEXT := {
	"cumulative": "기록 시작부터의 누적값",
	"interval": "직전 표본 이후 구간의 값",
	"state": "표본 시각의 값",
}
const KIND_WORD := {"cumulative": "누적", "interval": "구간", "state": "순간값"}
const TEXT := {
	"particle_flux_m2_s": "측정면을 지난 입자 수를 측정면 넓이와 기록 경과 시간으로 나눈 평균 입자 플럭스입니다. 기록 시작부터 누적한 평균이라 변화가 천천히 나타납니다.",
	"energy_flux_w_m2": "측정면을 지난 입자의 운동에너지 합을 넓이와 기록 경과 시간으로 나눈 평균 에너지 플럭스입니다.",
	"interval_particle_flux_m2_s": "직전 표본 이후 구간 동안 측정면을 지난 입자 플럭스입니다. 위성을 켜고 끈 효과가 가장 빨리 나타나는 채널입니다.",
	"interval_energy_flux_w_m2": "직전 표본 이후 구간 동안의 에너지 플럭스입니다.",
	"number_crossed": "측정면을 지난 입자 수입니다. 추적 입자 하나가 실제 입자 여러 개를 대표하므로, 추적 입자마다 가중치를 곱해 실제 입자 수로 환산한 값입니다.",
	"d_number_crossed": "직전 표본 이후 구간에서 측정면을 지난 입자 수(실제 입자 수로 환산)입니다.",
	"energy_crossed_j": "측정면을 지난 입자의 운동에너지 합계(줄)입니다.",
	"d_energy_crossed_j": "직전 표본 이후 측정면을 지난 운동에너지의 증가분입니다.",
	"crossing_tracers": "측정면을 지난 추적 입자(계산 입자)의 개수입니다. 통계적 신뢰도의 기준이 됩니다.",
	"d_crossing_tracers": "직전 표본 이후 측정면을 지난 추적 입자 수입니다.",
	"impacts": "행성 표면에 충돌해 흡수된 추적 입자 수입니다.",
	"d_impacts": "직전 표본 이후 행성에 충돌한 추적 입자 수입니다.",
	"satellite_impacts": "위성 몸체에 충돌한 추적 입자 수입니다.",
	"d_satellite_impacts": "직전 표본 이후 위성에 충돌한 추적 입자 수입니다.",
	"active_tracers": "지금 계산 영역 안에서 움직이고 있는 추적 입자 수입니다. 태양풍이 도달하면서 늘어나다가 정상 상태가 되면 일정해집니다.",
	"injected_tracers": "상류 경계에서 새로 주입된 추적 입자 수입니다.",
	"d_injected_tracers": "직전 표본 이후 새로 주입된 추적 입자 수입니다.",
	"expired_tracers": "계산 영역을 벗어나 제거된 추적 입자 수입니다.",
	"d_expired_tracers": "직전 표본 이후 영역을 벗어난 추적 입자 수입니다.",
	"overflow_retired": "수치 계산의 한도(하위 단계 수 초과 등)를 넘어 계산에서 제외된 추적 입자 수입니다. 측정 통과 수의 5%를 넘으면 결과를 신뢰하기 어렵습니다.",
	"max_gyro_angle_rad": "한 계산 단계 동안 입자가 자기장 속에서 회전한 각도의 최댓값(rad)입니다. 작을수록 궤도 계산이 정확합니다.",
	"dynamic_pressure_pa": "태양풍의 동압 ρv²입니다(단위: 파스칼). 위성이 막아 내야 하는 압력의 기준이 됩니다.",
}

## "누적 · 기록 시작부터의 누적값" style plain words for a channel kind.
static func kind_text(kind: String) -> String:
	return "%s · %s" % [KIND_WORD.get(kind, kind), KIND_TEXT.get(kind, "")]

static func unit_text(key: String) -> String:
	var item := Recorder.channel(key)
	if item.is_empty(): return ""
	var unit: String = item.unit
	return "개수" if unit == "1" else unit.replace("m^-2", "m⁻²").replace("s^-1", "s⁻¹")

## What the channel measures, its unit and how it accumulates.
static func describe(key: String) -> String:
	var item := Recorder.channel(key)
	if item.is_empty(): return key
	return "%s [%s]\n%s\n(%s)" % [item.label, unit_text(key), description(key), KIND_TEXT.get(item.kind, "")]

## The recorder's own channel table carries one sentence per channel; the table above is the fallback.
static func description(key: String) -> String:
	var item := Recorder.channel(key)
	if item.is_empty(): return ""
	var text := str(item.get("desc", TEXT.get(key, "")))
	if shows_surface_note(key): text += "\n" + SURFACE_NOTE
	return text

## Channels that count particles reaching the planet surface.
static func shows_surface_note(key: String) -> bool:
	var base := key.trim_suffix("_ma")
	var item := Recorder.channel(key)
	return str(item.get("group", "")) == "surface" or base in ["impacts", "d_impacts"] or base.begins_with("inflow_ratio")

## Every channel has a description (used by the tests and the help dialog).
static func missing() -> Array:
	var gone: Array = []
	for item in Recorder.CHANNELS:
		if description(item.key).is_empty(): gone.append(item.key)
	return gone
