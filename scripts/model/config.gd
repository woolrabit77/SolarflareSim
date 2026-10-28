extends RefCounted
const EM = preload("res://scripts/physics/em.gd")
const PLANETS := {
	"Mercury": [2.4397e6, 3.3010e23, 0.3871, 0.20e-6, 90.0, "Weak centered dipole; offset/exosphere omitted"],
	"Venus": [6.0518e6, 4.8673e24, 0.7233, 0.0, 90.0, "No global intrinsic dipole; induced ionosphere omitted"],
	"Earth": [6.371e6, 5.9722e24, 1.0, 30.0e-6, 79.0, "Centered dipole; atmosphere and currents omitted"],
	"Mars": [3.3895e6, 6.4171e23, 1.5237, 0.0, 90.0, "No global dipole; crustal fields/ionosphere omitted"],
	"Jupiter": [6.9911e7, 1.89813e27, 5.2044, 417.0e-6, 80.4, "Centered dipole; magnetodisc and moons omitted"],
	"Saturn": [5.8232e7, 5.6832e26, 9.5826, 21.0e-6, 90.0, "Centered aligned dipole; rings/plasma omitted"],
	"Uranus": [2.5362e7, 8.6811e25, 19.2184, 23.0e-6, 31.4, "Tilt projected into plane; offset/multipoles omitted"],
	"Neptune": [2.4622e7, 1.02409e26, 30.1104, 14.0e-6, 43.0, "Tilt projected into plane; offset/multipoles omitted"]
}
const WIND := {
	"Quiet": [3e6, 3.0e5, 7e4, 3e-9],
	"Moderate": [5e6, 4e5, 1e5, 5e-9],
	"Severe": [20e6, 8e5, 5e5, 20e-9],
	"Extreme": [60e6, 1.8e6, 1e6, 60e-9]
}

static func defaults() -> Dictionary:
	var c := {
		"source_mode": "Solar launch",
		"start_at_arrival": true,
		"compute_backend": "Auto",
		"field_model": "vacuum", "measurement_kind": "gate", "reconnection_entry": "off",
		"shadow_pressure_enabled": false, "pressure_probe_enabled": false, "pressure_probe_x_m": 0.0, "pressure_probe_halfheight_m": 0.0,
		"planet_field_enabled": true, "satellite_enabled": true, "satellite_absorbing": false, "experiment_mode": false,
		"planet": "Earth", "radius_m": 6.371e6, "mass_kg": 5.9722e24, "distance_au": 1.0,
		"planet_b_t": 30e-6, "planet_angle_deg": 79.0, "planet_elevation_deg": 0.0,
		"density_1au_m3": 5e6, "speed_m_s": 4e5, "temperature_1au_k": 1e5,
		"electron_temperature_1au_k": 1.5e5, "wind_angle_deg": 0.0,
		"imf_1au_t": 5e-9, "imf_angle_deg": 45.0, "imf_elevation_deg": 0.0,
		"species": "Protons", "ion_mass_kg": EM.MP, "ion_charge_c": EM.QE,
		"shield_on": true, "geometry": "Dipole", "sat_distance_m": 6.0 * 6.371e6,
		"sat_y_m": 0.0, "sat_radius_m": 1e5, "sat_moment_am2": 1e16,
		"sat_angle_deg": 90.0, "sat_elevation_deg": 0.0, "sat_ampere_turns": 1e8,
		"placement": "Fixed axis", "orbit_phase_deg": 180.0, "custom_sources": [],
		"dt_s": 0.05, "gyro_limit_rad": 0.3, "max_substeps": 2048,
		"tracers": 160, "seed": 20261015, "domain_upstream_r": 18.0,
		"domain_downstream_r": 10.0, "domain_halfheight_r": 12.0,
		"measurement_x_r": -1.1, "measurement_halfheight_r": 2.0,
		"storm_enabled": false, "storm_start_s": 20.0, "storm_duration_s": 80.0,
		"storm_speed_m_s": 9e5, "storm_density_factor": 4.0, "storm_b_factor": 3.0,
		"storm_temperature_factor": 3.0, "storm_imf_angle_deg": 135.0
	}
	return c

static func migrate(c: Dictionary) -> Dictionary:
	var out := c.duplicate(true)
	if not out.has("field_model"): out.field_model = "vacuum"
	if not out.has("measurement_kind"): out.measurement_kind = "gate"
	if not out.has("reconnection_entry"): out.reconnection_entry = "off"
	for key in ["shadow_pressure_enabled", "pressure_probe_enabled", "pressure_probe_x_m", "pressure_probe_halfheight_m", "satellite_absorbing", "experiment_mode"]:
		if not out.has(key): out[key] = defaults()[key]
	# Old saved runs preserve their original locally initialized interpretation.
	if not out.has("source_mode"):
		out.source_mode = "Local boundary"
	for key in ["planet_field_enabled", "satellite_enabled"]:
		if not out.has(key):
			out[key] = true
	if not out.has("start_at_arrival"): out.start_at_arrival=false
	if not out.has("compute_backend"): out.compute_backend="GDScript"
	return out

static func planet(c: Dictionary, name: String) -> Dictionary:
	var n := c.duplicate(true)
	if name == "Custom":
		n.planet = name
		return n
	var p: Array = PLANETS[name]
	n.merge({"planet": name, "radius_m": p[0], "mass_kg": p[1], "distance_au": p[2], "planet_b_t": p[3], "planet_angle_deg": p[4], "sat_distance_m": 6.0 * p[0]}, true)
	return n

static func wind_preset(c: Dictionary, name: String) -> Dictionary:
	var n := c.duplicate(true)
	var w: Array = WIND[name]
	n.merge({"density_1au_m3": w[0], "speed_m_s": w[1], "temperature_1au_k": w[2], "imf_1au_t": w[3]}, true)
	return n

static func satellite_distance(c: Dictionary) -> float:
	if c.placement == "L1 region":
		return 1.5e9
	if c.placement == "GEO orbit":
		return 42164000.0
	return c.sat_distance_m

static func domain(c: Dictionary) -> Dictionary:
	return {"xmin": minf(-c.domain_upstream_r * c.radius_m, -satellite_distance(c) - 3.0 * c.radius_m), "xmax": c.domain_downstream_r * c.radius_m, "height": c.domain_halfheight_r * c.radius_m}

static func validate(c: Dictionary) -> String:
	if c.get("field_model", "vacuum") not in ["vacuum", "confined"]: return "알 수 없는 자기장 모델"
	if c.get("measurement_kind", "gate") not in ["gate", "planet_disk", "planet_exposure"]: return "알 수 없는 측정량"
	if c.get("reconnection_entry", "off") not in ["off", "literature"]: return "알 수 없는 재결합 유입 설정"
	if c.get("reconnection_entry", "off") == "literature" and (not c.planet_field_enabled or c.get("field_model", "vacuum") != "confined"): return "재결합 유입 근사는 행성 장 ON·가둔 모델에서 사용하세요."
	if c.get("shadow_pressure_enabled", false) and (not c.planet_field_enabled or c.get("field_model", "vacuum") != "confined" or c.get("measurement_kind", "gate") != "planet_exposure"): return "그림자 압력 반복은 행성 장 ON·가둔 자기권 노출 측정에서 사용하세요."
	if c.get("shadow_pressure_enabled", false) and c.storm_enabled: return "그림자 압력 반복은 정상 상태별로 실행하세요. 시간 변화 폭풍과 함께 쓸 수 없습니다."
	if c.get("measurement_kind", "gate") == "planet_exposure" and (not c.planet_field_enabled or c.get("field_model", "vacuum") != "confined"): return "자기권 노출은 지구 장 ON·가둔 모델에서 사용하세요."
	if c.get("measurement_kind", "gate") == "planet_exposure" and c.planet_b_t <= 0.0: return "자기권 노출을 측정하려면 행성 고유 자기장이 필요합니다."
	if c.get("compute_backend", "GDScript") not in ["Auto","CUDA GPU","Native CPU","GDScript"]: return "Unknown compute backend"
	var base := defaults()
	for key in base:
		if not c.has(key):
			return "Missing setting: " + key
		if base[key] is float or base[key] is int:
			if not (c[key] is float or c[key] is int) or not is_finite(float(c[key])):
				return "Non-finite or non-numeric setting: " + key
	var ranges := {
		"seed": [0, 2147483647], "sat_y_m": [-1e11, 1e11],
		"radius_m": [1e3, 1e9], "mass_kg": [1e15, 1e30], "distance_au": [0.1, 100.0],
		"planet_b_t": [0.0, 0.1], "density_1au_m3": [1.0, 1e12], "speed_m_s": [1e3, 5e6],
		"temperature_1au_k": [1.0, 1e8], "electron_temperature_1au_k": [1.0, 1e7],
		"imf_1au_t": [0.0, 1e-4], "ion_mass_kg": [EM.MP * 0.1, EM.MP * 100.0],
		"ion_charge_c": [EM.QE * 0.1, EM.QE * 30.0], "sat_distance_m": [1e3, 1e11],
		"sat_radius_m": [1.0, 1e9], "sat_moment_am2": [0.0, 1e30], "sat_ampere_turns": [-1e15, 1e15],
		"dt_s": [1e-8, 10.0], "gyro_limit_rad": [0.01, 0.5], "max_substeps": [8, 65536 if c.get("experiment_mode", false) else 8192],
		"tracers": [16, 2000], "domain_upstream_r": [3.0, 1000.0], "domain_downstream_r": [2.0, 1000.0],
		"domain_halfheight_r": [3.0, 1000.0], "measurement_x_r": [-999.0, 999.0],
		"measurement_halfheight_r": [0.01, 1000.0], "storm_start_s": [0.0, 1e9],
		"storm_duration_s": [0.01, 1e9], "storm_speed_m_s": [1e3, 5e6],
		"storm_density_factor": [0.01, 100.0], "storm_b_factor": [0.0, 100.0], "storm_temperature_factor": [0.01, 100.0]
	}
	for key in ranges:
		if c[key] < ranges[key][0] or c[key] > ranges[key][1]:
			return "Out of supported range: " + key
	for key in ["tracers", "max_substeps", "seed"]:
		if float(c[key]) != floorf(float(c[key])):
			return "Integer required: " + key
	if (not PLANETS.has(c.planet) and c.planet != "Custom") or not c.species in ["Protons", "Electrons", "Both"] or not c.geometry in ["Dipole", "Toroidal", "Multipole", "Custom"]:
		return "Unknown planet/species/geometry"
	if not c.placement in ["Fixed axis", "L1 region", "GEO orbit"]:
		return "Unknown placement"
	if not c.source_mode in ["Solar launch", "Local boundary"]:
		return "Unknown solar-wind source mode"
	if absf(c.wind_angle_deg) > 75.0:
		return "Wind angle must be within +/-75 degrees for the upstream x source"
	if not c.shield_on is bool or not c.storm_enabled is bool or not c.planet_field_enabled is bool or not c.satellite_enabled is bool or not c.satellite_absorbing is bool or not c.experiment_mode is bool or not c.start_at_arrival is bool:
		return "Boolean settings must be true/false"
	if satellite_distance(c) <= c.radius_m + c.sat_radius_m:
		return "Satellite must lie outside the planetary surface"
	if c.placement == "L1 region" and c.planet != "Earth":
		return "L1 preset is defined only for Sun-Earth; use Fixed axis for other planets"
	if c.placement == "GEO orbit" and c.planet != "Earth":
		return "GEO preset is Earth-only"
	if c.placement == "GEO orbit" and c.sat_radius_m >= 42164000.0 - c.radius_m:
		return "Satellite dimensions overlap the planet in GEO"
	if c.measurement_halfheight_r > c.domain_halfheight_r:
		return "Measurement height must fit inside the injection domain"
	var actual_domain := domain(c)
	if not c.shadow_pressure_enabled is bool or not c.pressure_probe_enabled is bool: return "Invalid shadow or pressure-probe switch"
	if c.pressure_probe_enabled and (c.pressure_probe_x_m <= actual_domain.xmin or c.pressure_probe_x_m >= actual_domain.xmax or c.pressure_probe_halfheight_m <= 0.0 or c.pressure_probe_halfheight_m > actual_domain.height): return "압력 탐침은 계산 영역 안에 있어야 합니다."
	if c.has("planet_effective_pressure_pa") and (not (c.planet_effective_pressure_pa is float or c.planet_effective_pressure_pa is int) or not is_finite(float(c.planet_effective_pressure_pa)) or c.planet_effective_pressure_pa <= 0.0): return "유효 압력은 양의 유한 값이어야 합니다."
	if c.source_mode == "Solar launch" and c.distance_au * EM.AU + actual_domain.xmin <= EM.RSUN:
		return "The local injection plane must lie between the solar surface and the planet"
	if c.measurement_x_r * c.radius_m <= actual_domain.xmin or c.measurement_x_r >= c.domain_downstream_r:
		return "Measurement plane must lie inside the domain"
	if not c.custom_sources is Array or c.custom_sources.size() > 32:
		return "Custom sources must be an array of at most 32 entries"
	for s in c.custom_sources:
		if not s is Dictionary:
			return "Each custom source must be an object"
		for key in ["x_m", "y_m", "radius_m", "moment_am2", "angle_deg", "elevation_deg"]:
			if not s.has(key) or not (s[key] is float or s[key] is int) or not is_finite(float(s[key])):
				return "Invalid custom source: " + key
		if s.radius_m < 1.0 or s.radius_m > 1e9 or absf(s.moment_am2) > 1e30 or absf(s.x_m) > 1e11 or absf(s.y_m) > 1e11:
			return "Custom source outside supported range"
	return ""
