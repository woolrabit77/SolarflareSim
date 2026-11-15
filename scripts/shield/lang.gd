extends RefCounted
## Korean display names and the bundled UI font for the shield lab.
const TEXT := {
	"Dipole": "쌍극자", "Toroidal": "토로이드", "Multipole": "다중극자",
	"Quiet": "조용함", "Moderate": "보통", "Severe": "강함", "Extreme": "극심함", "Custom": "사용자 설정",
	"Mercury": "수성", "Venus": "금성", "Earth": "지구", "Mars": "화성", "Jupiter": "목성", "Saturn": "토성", "Uranus": "천왕성", "Neptune": "해왕성",
}

static func text(value: String) -> String:
	return TEXT.get(value, value)

static func font() -> FontVariation:
	var result := FontVariation.new()
	result.base_font = load("res://assets/fonts/NotoSansKR.ttf")
	result.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 500.0}
	result.variation_embolden = 0.45
	return result
