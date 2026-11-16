extends RefCounted
## Event schedule of a recording: parameter changes applied at exact step boundaries.
##
## Input item (either form is accepted, they are normalised to the second):
##   {"elapsed_s": 300.0, "shield_on": true}
##   {"elapsed_s": 300.0, "set": {"shield_on": true}}
## elapsed_s counts from the first sample of the recording (the warm-up is not included).
## A normalised item is {elapsed_s (requested), actual_s (snapped to dt), step (actual_s/dt), set, applied: false, changed: false}.
## The recorder fills applied/changed/applied_time_s while it runs. To add a new switchable
## parameter later, extend ALLOWED and Recorder._apply_event(); the data shape does not change.
const ALLOWED := {"shield_on": TYPE_BOOL}
const MAX_EVENTS: int = 500

## Validates and normalises `raw` for a recording of `duration_s` with step `dt_s`.
## Returns {events: Array} (sorted by actual time, stable) or {error: Korean message}.
## Times are snapped to the nearest step boundary (ties go to the later step); events must
## lie in [0, duration_s) after snapping because an event at the last sample could not act.
static func normalize(raw: Array, dt_s: float, duration_s: float) -> Dictionary:
	if raw.size() > MAX_EVENTS: return {"error": "스케줄 이벤트는 최대 %d개입니다." % MAX_EVENTS}
	var items: Array = []
	for i in range(raw.size()):
		var item: Variant = raw[i]
		if not item is Dictionary: return {"error": "스케줄 %d번째 항목이 올바르지 않습니다." % (i + 1)}
		var at: Variant = item.get("elapsed_s")
		if not (at is float or at is int) or not is_finite(float(at)): return {"error": "스케줄 %d번째 항목의 elapsed_s가 숫자가 아닙니다." % (i + 1)}
		if float(at) < 0.0: return {"error": "스케줄 %d번째 항목의 시각이 0보다 작습니다." % (i + 1)}
		var changes: Dictionary = {}
		if item.get("set") is Dictionary: changes = (item.set as Dictionary).duplicate()
		elif item.has("set"): return {"error": "스케줄 %d번째 항목의 set이 딕셔너리가 아닙니다." % (i + 1)}
		if item.has("shield_on"): changes["shield_on"] = item.shield_on
		if changes.is_empty(): return {"error": "스케줄 %d번째 항목에 바꿀 설정이 없습니다." % (i + 1)}
		for key in changes:
			if not ALLOWED.has(key): return {"error": "스케줄에서 지원하지 않는 설정입니다: %s (지원: %s)" % [str(key), ", ".join(ALLOWED.keys())]}
			if typeof(changes[key]) != ALLOWED[key]: return {"error": "스케줄 설정 %s의 값 형식이 올바르지 않습니다." % str(key)}
		var step: int = int(floorf(float(at) / dt_s + 0.5))
		var actual: float = float(step) * dt_s
		if actual >= duration_s - 1e-9: return {"error": "스케줄 %d번째 항목(%s s)이 기록 시간(%s s) 안에 없습니다." % [i + 1, str(at), str(duration_s)]}
		items.append({"elapsed_s": float(at), "actual_s": actual, "step": step, "set": changes, "applied": false, "changed": false, "_order": i})
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.step < b.step or (a.step == b.step and a._order < b._order))
	for item in items: item.erase("_order")
	return {"events": items}

## Common protocol: satellite OFF for `off_s`, then ON for `on_s`, repeated `repeats` times
## (OFF -> ON -> OFF -> ON ...). With start_off = false the cycle is ON first. The first state
## is set by an event at t = 0, so the first sample already shows it. Total length: repeats * (off_s + on_s).
static func off_on(off_s: float, on_s: float, repeats: int = 1, start_off: bool = true) -> Array:
	var events: Array = []
	var t := 0.0
	var first_on: bool = not start_off
	for _i in range(maxi(repeats, 1)):
		events.append({"elapsed_s": t, "set": {"shield_on": first_on}})
		t += on_s if first_on else off_s
		events.append({"elapsed_s": t, "set": {"shield_on": not first_on}})
		t += off_s if first_on else on_s
	return events

## Total duration of off_on(): repeats * (off_s + on_s).
static func off_on_duration(off_s: float, on_s: float, repeats: int = 1) -> float:
	return float(maxi(repeats, 1)) * (off_s + on_s)

## JSON-safe copy (what is stored in recordings).
static func to_json(events: Array) -> Array:
	var out: Array = []
	for item in events:
		out.append({"elapsed_s": item.elapsed_s, "actual_s": item.get("actual_s", item.elapsed_s), "step": item.get("step", 0), "set": (item.set as Dictionary).duplicate(), "applied": item.get("applied", false), "changed": item.get("changed", false)})
	return out

## Reads a stored schedule back; malformed items are skipped. Returns normalised items (not validated against a duration).
static func from_json(raw: Variant) -> Array:
	var out: Array = []
	if not raw is Array: return out
	for item in raw:
		if not item is Dictionary or not item.get("set") is Dictionary: continue
		var at: Variant = item.get("elapsed_s")
		if not (at is float or at is int) or not is_finite(float(at)): continue
		var actual: Variant = item.get("actual_s", at)
		out.append({"elapsed_s": float(at), "actual_s": float(actual) if (actual is float or actual is int) else float(at), "step": int(item.get("step", 0)), "set": (item.set as Dictionary).duplicate(), "applied": bool(item.get("applied", false)), "changed": bool(item.get("changed", false))})
	return out
