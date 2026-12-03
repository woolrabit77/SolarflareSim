extends RefCounted
## Korean display names, error explanations and the bundled UI font for the shield lab.
const TEXT := {
	"Dipole": "쌍극자", "Toroidal": "토로이드", "Multipole": "다중극자",
	"Quiet": "조용함", "Moderate": "보통", "Severe": "강함", "Extreme": "극심함", "Custom": "사용자 설정",
	"Mercury": "수성", "Venus": "금성", "Earth": "지구", "Mars": "화성", "Jupiter": "목성", "Saturn": "토성", "Uranus": "천왕성", "Neptune": "해왕성",
}
## Names of the configuration keys that appear in validation messages.
const PARAMS := {
	"radius_m": "행성 반지름", "mass_kg": "행성 질량", "distance_au": "태양 거리", "density_1au_m3": "밀도", "speed_m_s": "속도",
	"temperature_1au_k": "이온 온도", "electron_temperature_1au_k": "전자 온도", "imf_1au_t": "IMF 세기", "imf_angle_deg": "IMF 방향",
	"imf_elevation_deg": "IMF 면외각", "sat_distance_m": "위성 거리", "sat_moment_am2": "자기 모멘트", "sat_angle_deg": "축 방향",
	"sat_radius_m": "위성 반지름", "measurement_halfheight_r": "측정면 반폭", "seed": "난수 seed", "tracers": "추적 입자 수",
	"box_halfheight_override_r": "주입 영역 반높이", "box_upstream_override_r": "상류 길이", "box_downstream_override_r": "하류 길이",
	"box_tracers_override": "추적 입자 수", "domain_halfheight_r": "주입 영역 반높이", "domain_upstream_r": "상류 길이", "domain_downstream_r": "하류 길이",
	"planet_b_t": "행성 자기장", "dt_s": "계산 간격",
}
## Engine and validation messages (English prefixes) -> Korean sentences. A trailing ": key" is translated by PARAMS.
const ERRORS := [
	["Out of supported range", "지원 범위를 벗어난 값입니다"],
	["Non-finite or non-numeric setting", "올바른 숫자가 아닙니다"],
	["Missing setting", "설정 항목이 없습니다"],
	["Integer required", "정수를 입력해야 합니다"],
	["Invalid custom source", "사용자 정의 자기장 원천의 값이 올바르지 않습니다"],
	["Satellite must lie outside the planetary surface", "위성은 행성 표면 바깥에 있어야 합니다."],
	["Measurement height must fit inside the injection domain", "측정면은 주입 영역 안에 들어와야 합니다. 측정면 반폭이나 주입 영역 반높이를 확인하세요."],
	["Measurement plane must lie inside the domain", "측정면은 주입 영역 안에 있어야 합니다. 측정면 위치를 확인하세요."],
	["The local injection plane must lie between the solar surface and the planet", "주입면은 태양 표면과 행성 사이에 있어야 합니다. 태양 거리나 상류 길이를 확인하세요."],
	["Unknown planet/species/geometry", "행성, 입자 종류 또는 위성 형상을 알 수 없습니다."],
	["Unknown placement", "위성 위치를 알 수 없습니다."],
	["L1 preset is defined only for Sun-Earth", "L1 위치 바로가기는 지구에서만 사용할 수 있습니다."],
	["GEO preset is Earth-only", "정지궤도 위치 바로가기는 지구에서만 사용할 수 있습니다."],
	["Satellite dimensions overlap the planet in GEO", "정지궤도에서는 위성이 행성과 겹칩니다. 위성 반지름을 줄이세요."],
	["Wind angle must be within", "태양풍 각도는 ±75° 안이어야 합니다."],
	["Population budget exceeded", "입자 수가 한도를 넘었습니다. 추적 입자 수나 주입 영역을 줄인 뒤 초기화하세요. 계산은 직전 단계로 되돌려졌습니다."],
	["Substep budget exceeded", "한 계산 단계를 잘게 나눈 횟수가 한도를 넘었습니다. 자기장이 매우 강하거나 계산 간격이 너무 깁니다."],
	["Numerical step underflow", "계산 단계가 지나치게 짧아졌습니다. 위성 모멘트나 위치를 확인하세요."],
	["Nonrelativistic validity limit", "입자 속도가 비상대론 계산의 적용 한도를 넘었거나 계산값이 발산했습니다."],
	["CUDA batch failed", "GPU 계산이 실패했습니다."],
	["Recording reached its", "기록이 저장할 수 있는 상태 수의 한도에 도달했습니다. JSON으로 내보낸 뒤 새로 기록하세요."],
	["Cannot write", "파일을 쓸 수 없습니다. 폴더가 없거나 쓰기 권한이 없을 수 있습니다"],
	["Write failed", "파일 쓰기에 실패했습니다. 디스크 공간과 권한을 확인하세요"],
	["Cannot read", "파일을 읽을 수 없습니다. 경로를 확인하세요"],
	["Invalid JSON object", "올바른 JSON 형식이 아닙니다"],
	["Unsupported configuration schema", "지원하지 않는 설정 파일 형식입니다."],
	["Unknown compute backend", "알 수 없는 계산 방식입니다."],
]

static func text(value: String) -> String:
	return TEXT.get(value, value)

static func param(key: String) -> String:
	return PARAMS.get(key, key)

## Korean explanation of an engine / validation / file message; unknown text is kept after a Korean lead-in.
static func explain(message: String) -> String:
	if message.is_empty(): return message
	for pair in ERRORS:
		if message.begins_with(pair[0]):
			if pair[1].ends_with("."): return pair[1]
			var rest := message.substr(pair[0].length()).lstrip(": ").strip_edges()
			if rest.is_empty(): return pair[1]
			return "%s: %s" % [pair[1], param(rest)]
	# Already Korean (the start of the text is Hangul): keep it as it is.
	for i in range(mini(message.length(), 6)):
		if message.unicode_at(i) >= 0xAC00 and message.unicode_at(i) <= 0xD7A3: return message
	return "처리 중 오류가 발생했습니다 (원문: %s)" % message

static func font() -> FontVariation:
	var result := FontVariation.new()
	result.base_font = load("res://assets/fonts/NotoSansKR.ttf")
	result.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 500.0}
	result.variation_embolden = 0.45
	return result
