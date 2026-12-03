extends RefCounted
## The retained OMNI subset is already rotated to the local coordinate system.
## Each selected sample is a separate steady-state condition, not a replay.
const IO = preload("res://scripts/controller/data_io.gd")
const EM = preload("res://scripts/physics/em.gd")
const PATH := "res://assets/research/omni-event.json"
const INTERVAL_S := 3 * 3600
static var _rows: Array = _read_rows()

static func _read_rows() -> Array:
	var data := IO.read_json(PATH)
	if data.has("error"): return []
	var rows: Array = []
	for row in data.get("rows", []):
		if row.get("valid", false) and row.get("imf_flag", 0) == 1 and row.get("sw_flag", 0) == 1 and row.get("n_m3", 0.0) > 0 and row.get("speed_m_s", 0.0) > 0 and row.get("b_t", []).size() == 3:
			rows.append(row)
	rows.sort_custom(func(a, b): return a.utc_s < b.utc_s)
	return rows

static func valid_rows() -> Array:
	return _rows

static func dynamic_pressure(row: Dictionary) -> float:
	return row.n_m3 * EM.MP * row.speed_m_s * row.speed_m_s

static func peak(rows: Array) -> Dictionary:
	var selected := {}
	for row in rows:
		if selected.is_empty() or dynamic_pressure(row) > dynamic_pressure(selected): selected = row
	return selected

static func representatives(rows: Array) -> Array:
	if rows.is_empty(): return []
	var selected: Array = []
	var t: int = ceili(float(rows.front().utc_s) / INTERVAL_S) * INTERVAL_S
	while t <= int(rows.back().utc_s):
		var nearest := {}
		var distance := INF
		for row in rows:
			var delta: float = absf(float(row.utc_s) - t)
			if delta < distance: nearest = row; distance = delta
		if not nearest.is_empty() and distance <= INTERVAL_S / 2.0 and not selected.any(func(row): return row.utc_s == nearest.utc_s): selected.append(nearest)
		t += INTERVAL_S
	var strongest := peak(rows)
	if not strongest.is_empty() and not selected.any(func(row): return row.utc_s == strongest.utc_s): selected.append(strongest)
	selected.sort_custom(func(a, b): return a.utc_s < b.utc_s)
	return selected

## Exact recorded timestamps only: selecting a time must not synthesize data.
static func select_times(rows: Array, times: Array) -> Dictionary:
	var selected: Array = []
	for timestamp in times:
		var matches := rows.filter(func(row): return int(row.utc_s) == int(timestamp))
		if matches.is_empty(): return {"error": "품질이 확인된 OMNI 시각이 아닙니다: " + str(timestamp)}
		if not selected.any(func(row): return row.utc_s == matches[0].utc_s): selected.append(matches[0])
	selected.sort_custom(func(a, b): return a.utc_s < b.utc_s)
	return {"rows": selected}

static func apply_row(config: Dictionary, row: Dictionary) -> Dictionary:
	if config.planet != "Earth" or absf(config.distance_au - 1.0) > 1e-9:
		return {"error": "OMNI 사건 입력은 지구·1 AU 조건에서만 사용할 수 있습니다."}
	if not row.get("valid", false) or row.get("imf_flag", 0) != 1 or row.get("sw_flag", 0) != 1:
		return {"error": "품질이 확인된 OMNI 시각만 사용할 수 있습니다."}
	var b := PackedFloat64Array(row.b_t)
	var magnitude := EM.length(b)
	var horizontal := sqrt(b[0] * b[0] + b[1] * b[1])
	var c := config.duplicate(true)
	c.density_1au_m3 = row.n_m3
	c.speed_m_s = row.speed_m_s
	c.temperature_1au_k = row.temperature_k
	c.imf_1au_t = magnitude
	c.imf_angle_deg = rad_to_deg(atan2(b[1], b[0])) if magnitude > 0 else 0.0
	c.imf_elevation_deg = rad_to_deg(atan2(b[2], horizontal)) if magnitude > 0 else 0.0
	c.storm_enabled = false
	return {"config": c, "utc_s": row.utc_s, "dynamic_pressure_pa": dynamic_pressure(row), "assumed_electron_temperature_k": c.electron_temperature_1au_k,
		"scope": "One observed upstream timestamp treated as an independent steady state; no time-dependent response or inferred electron temperature."}

static func shue_1998_rp(row: Dictionary) -> float:
	var pdyn_npa := dynamic_pressure(row) * 1e9
	if pdyn_npa <= 0: return NAN
	var bz_gsm_nt: float = row.b_t[1] * 1e9
	return (10.22 + 1.29 * tanh(0.184 * (bz_gsm_nt + 8.14))) * pow(pdyn_npa, -1.0 / 6.6)
