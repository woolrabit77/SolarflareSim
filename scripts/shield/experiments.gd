extends RefCounted
## Measurement purposes ("측정 목적"): named channel sets for typical questions, each with the question it answers
## and a short tip on how to run it. The recording settings and the channel picker offer them; "사용자 지정" is
## what the selection is called when it no longer matches a set. Also the non-blocking hints shown before a recording.
const Recorder = preload("res://scripts/shield/recorder.gd")
const CUSTOM := "custom"
const CUSTOM_TITLE := "사용자 지정"
const SETS := [
	{"id": "surface", "title": "행성 표면 도달량", "question": "태양풍 입자가 행성 표면에 얼마나 도달하는가?",
		"keys": ["surface_flux_m2_s_ma", "surface_flux_cum_m2_s", "inflow_ratio_cum"],
		"tip": "행성 자기장이 켜져 있으면 표면에 닿는 입자가 없어 값이 0이 될 수 있습니다. 이때는 '행성 주변 입자 분포'를 선택하세요. 기록 시간이 길수록 결과가 정확해집니다."},
	{"id": "shield", "title": "위성 차폐 효과 (위성 ON/OFF 비교)", "question": "방패 위성이 행성으로 향하는 입자를 얼마나 줄이는가?",
		"keys": ["zone_density_ratio_b_ma", "zone_density_ratio_a_ma", "gate_flux_ratio_cum"],
		"tip": "그래프 탭 위의 'ON/OFF 비교 기록'을 누르면 한 기록 안에서 위성 OFF와 ON 구간을 번갈아 재고, 카드에 효과(%)가 바로 나옵니다. 따로 기록했다면 '기준으로 고정'으로 두 기록을 비교하세요. 행성 자기장을 끈 조건이면 '유입 비율'도 함께 보세요."},
	{"id": "zones", "title": "행성 주변 입자 분포", "question": "행성 가까이(영역 A·B·C)에 입자가 얼마나 모이는가?",
		"keys": ["zone_density_ratio_a_ma", "zone_density_ratio_b_ma", "zone_density_ratio_c_ma"],
		"tip": "표면에 입자가 닿지 않는 설정에서도 쓸 수 있습니다. 값이 1이면 태양풍과 밀도가 같다는 뜻이고, 1보다 작으면 그 영역에 입자가 태양풍보다 드물다는 뜻입니다."},
	{"id": "sides", "title": "낮/밤 · 위도별 분포", "question": "입자가 낮 쪽과 밤 쪽, 저·중·고위도 중 어디에 많이 닿는가?",
		"keys": ["surface_flux_day_m2_s_ma", "surface_flux_night_m2_s_ma", "surface_flux_lat_low_m2_s_ma", "surface_flux_lat_mid_m2_s_ma", "surface_flux_lat_high_m2_s_ma"],
		"tip": "표면에 닿는 입자가 있어야 의미 있는 값이 나옵니다. 영역을 나눌수록 영역마다 입자 수가 줄어 오차가 커지므로 기록 시간을 더 길게 잡으세요."},
	{"id": "energy", "title": "입자 에너지", "question": "도달하는 입자의 에너지는 얼마인가?",
		"keys": ["surface_mean_energy_ev_ma", "surface_energy_flux_w_m2_ma", "interval_energy_flux_w_m2_ma"],
		"tip": "표면 값은 입자가 표면에 닿을 때만 나옵니다. 측정면(게이트) 에너지 플럭스는 표면에 닿는지와 관계없이 기록됩니다."},
	{"id": "wind", "title": "태양풍 변화에 대한 반응 (스케줄)", "question": "태양풍이나 위성 상태가 바뀔 때 값이 어떻게 변하는가?",
		"keys": ["upstream_flux_ref_m2_s_ma", "dynamic_pressure_pa", "inflow_ratio_ma"],
		"tip": "스케줄에서 위성을 켜고 끄는 시점을 정하고, 이동평균 창을 짧게(3~6표본) 설정하면 변화가 더 빨리 드러납니다."},
	{"id": "check", "title": "수치 점검", "question": "계산이 안정적으로 진행되고 있는가?",
		"keys": ["active_tracers", "max_gyro_angle_rad", "overflow_retired"],
		"tip": "수치 한도로 제외된 입자가 있으면 결과를 믿기 어렵습니다. 자이로 각은 작을수록 계산이 정확합니다."},
]

static func all() -> Array:
	return SETS

static func ids() -> Array:
	var out: Array = []
	for item in SETS: out.append(item.id)
	return out

static func find(id: String) -> Dictionary:
	for item in SETS:
		if item.id == id: return item
	return {}

static func keys_of(id: String) -> Array:
	return find(id).get("keys", []).duplicate()

## Id of the set whose channels are exactly `keys` (order does not matter), or CUSTOM.
static func matching(keys: Array) -> String:
	for item in SETS:
		if item.keys.size() == keys.size() and item.keys.all(func(key): return key in keys): return item.id
	return CUSTOM

static func title_of(id: String) -> String:
	return str(find(id).get("title", CUSTOM_TITLE))

## Keys that are not in the recorder's channel table (the tests expect none).
static func unknown_keys() -> Array:
	var bad: Array = []
	for item in SETS:
		for key in item.keys:
			if Recorder.channel(key).is_empty(): bad.append(key)
	return bad

## Channels that need particles to hit the planet surface.
static func needs_surface(key: String) -> bool:
	var base := key.trim_suffix("_ma")
	return str(Recorder.channel(key).get("group", "")) == "surface" or base.begins_with("inflow_ratio") or base in ["impacts", "d_impacts"]

## Non-blocking hints before / while recording (Korean sentences, at most three).
## ctx: {selected: Array, warmup_s, recommended_warmup_s, sim_time_s (already simulated), planet_field_on: bool, impacts: int (-1 unknown)}
static func record_hints(ctx: Dictionary) -> Array:
	var out: Array = []
	var warm: float = float(ctx.get("warmup_s", 0.0))
	var wanted: float = float(ctx.get("recommended_warmup_s", 0.0))
	var elapsed: float = float(ctx.get("sim_time_s", 0.0))
	if wanted > 0.0 and warm + elapsed < wanted - 1e-6:
		if warm <= 0.0: out.append("준비 구간이 0입니다. 태양풍이 행성에 닿기 전의 값이 기록에 섞입니다. '권장값 적용'을 누르세요(권장 %s s)." % _num(wanted))
		else: out.append("준비 구간(%s s)이 권장값(%s s)보다 짧습니다. 초반 값이 부정확할 수 있습니다." % [_num(warm), _num(wanted)])
	var surface := false
	for key in ctx.get("selected", []):
		if needs_surface(str(key)): surface = true
	if surface and bool(ctx.get("planet_field_on", false)):
		var impacts: int = int(ctx.get("impacts", -1))
		if impacts == 0 and elapsed >= wanted and elapsed > 0.0:
			out.append("지금까지 행성 표면에 닿은 입자가 없습니다. 표면 채널은 0이 되므로 '행성 주변 입자 분포'(근접 영역 밀도 비)를 쓰세요.")
		elif impacts <= 0:
			out.append("행성 자기장이 켜져 있으면 표면 채널의 값이 0일 수 있습니다. 결과 요약에서 확인하세요.")
	return out

static func _num(value: float) -> String:
	var text := "%.2f" % value
	return text.rstrip("0").rstrip(".") if "." in text else text
