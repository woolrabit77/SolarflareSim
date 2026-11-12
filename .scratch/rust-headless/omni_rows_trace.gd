extends RefCounted
static func read_rows(input: Array) -> Array:
	var data := {"rows": input}
	if data.has("error"): return []
	var rows: Array = []
	for row in data.get("rows", []):
		if row.get("valid", false) and row.get("imf_flag", 0) == 1 and row.get("sw_flag", 0) == 1 and row.get("n_m3", 0.0) > 0 and row.get("speed_m_s", 0.0) > 0 and row.get("b_t", []).size() == 3:
			rows.append(row)
	rows.sort_custom(func(a, b): return a.utc_s < b.utc_s)
	return rows
