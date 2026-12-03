extends RefCounted
## Result summary of a recording or an ensemble: per selected channel the value over the recorded span, the spread,
## the estimated relative uncertainty, the number of tracers behind it and a plain verdict.
## Pure functions (rows in, dictionaries out), shown in the table tab and written into the CSV / JSON exports.
##
## Value: the last value for cumulative channels, otherwise the mean over the span.
## Relative uncertainty: the channel's own relative-error companion where it exists (combined over the span as
## independent Poisson counts), else 1/sqrt(N) of the tracers behind it, else SD/sqrt(samples). For an ensemble it is
## the standard deviation across the runs / sqrt(runs) relative to the mean.
## Verdict: good (<= 10 %), ref (10-30 %), poor (> 30 % or unknown), na (counters and diagnostics) and none ("도달 없음"):
## a ratio / surface / gate / zone-density channel whose own count is zero while the upstream reference sample behind it
## (injected tracers during the recorded span, summed over the runs of an ensemble) has >= NONE_MIN_REF tracers. Zero is then a
## result, not a lack of data, and the row carries a 95 % upper limit ("upper_limit"), see _upper_limit.
const Format = preload("res://scripts/shield/format.gd")
const RECORDER_PATH := "res://scripts/shield/recorder.gd"
const GOOD_LIMIT := 0.10
## Smallest upstream reference sample for which "nothing arrived" counts as a measured result.
const NONE_MIN_REF := 30.0
const REF_LIMIT := 0.30
const VERDICT_TEXT := {"good": "신뢰 가능", "ref": "참고용", "poor": "표본 부족", "na": "해당 없음", "none": "도달 없음"}
const NO_SURFACE_ADVICE := "이 설정에서는 표면에 도달한 입자가 없습니다. 근접 영역 밀도 비를 사용하세요."

## The recorder is loaded when needed: the recorder itself uses this file for its exports.
static func _channel(key: String) -> Dictionary:
	return load(RECORDER_PATH).channel(key)

static func _uncertainty(key: String) -> String:
	return load(RECORDER_PATH).uncertainty_key(key)

## Where the number of tracers behind a channel comes from: {key, mode: "last"|"mean", exact: bool} ({} = unknown).
## exact: the channel counts exactly these tracers, so 1/sqrt(N) is its Poisson error.
static func count_source(key: String) -> Dictionary:
	var base := key.trim_suffix("_ma")
	var item := _channel(base)
	var group: String = str(item.get("group", ""))
	if base.begins_with("zone_density_ratio_"): return {"key": "zone_tracers_" + base.trim_prefix("zone_density_ratio_").left(1), "mode": "mean", "exact": true}
	if group == "reference": return {"key": "injected_tracers", "mode": "last", "exact": true}
	if group == "gate" or base.begins_with("gate_flux_ratio"): return {"key": "crossing_tracers", "mode": "last", "exact": true}
	if group == "surface" or base.begins_with("inflow_ratio"):
		var exact: bool = not ("_day_" in base or "_night_" in base or "_lat_" in base or "mean_energy" in base)
		return {"key": "impacts", "mode": "last", "exact": exact}
	return {}

static func is_statistical(key: String) -> bool:
	var base := key.trim_suffix("_ma")
	var group: String = str(_channel(base).get("group", ""))
	return not (group in ["counter", "diagnostic"] or base.begins_with("zone_tracers_"))

static func _finite(rows: Array, key: String) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for row in rows:
		var v: float = float(row.get(key, NAN))
		if is_finite(v): out.append(v)
	return out

static func _mean(values: PackedFloat64Array) -> float:
	if values.is_empty(): return NAN
	var total := 0.0
	for v in values: total += v
	return total / float(values.size())

static func _sd(values: PackedFloat64Array) -> float:
	if values.size() < 2: return NAN
	var m := _mean(values)
	var spread := 0.0
	for v in values: spread += (v - m) * (v - m)
	return sqrt(spread / float(values.size() - 1))

## The series a key is summarised from: a moving-average channel uses its raw channel when the rows have it.
static func _series_key(rows: Array, key: String) -> String:
	var base := key.trim_suffix("_ma")
	return base if base != key and not rows.is_empty() and rows[0].has(base) else key

static func _value(values: PackedFloat64Array, cumulative: bool) -> float:
	if values.is_empty(): return NAN
	return values[values.size() - 1] if cumulative else _mean(values)

## Summary of one channel of `rows` (a recording). opts: {span_s} recorded duration for the advice.
static func channel_summary(rows: Array, key: String, opts: Dictionary = {}) -> Dictionary:
	var item := _channel(key)
	var kind: String = str(item.get("kind", "state"))
	var cumulative: bool = kind == "cumulative"
	var series := _series_key(rows, key)
	var values := _finite(rows, series)
	var value: float = _value(values, cumulative)
	var out := {"key": key, "label": str(item.get("label", key)), "unit": str(item.get("unit", "")), "kind": kind, "cumulative": cumulative, "n": values.size(),
		"value": value, "sd": NAN if cumulative else _sd(values), "rel": NAN, "tracers": NAN, "zero": false, "ensemble": false}
	var source := count_source(key)
	if not source.is_empty():
		var counts := _finite(rows, str(source.key))
		out["tracers"] = _value(counts, source.mode == "last")
	var injected := _finite(rows, "injected_tracers")
	var ref_flux_series := _finite(rows, "upstream_flux_ref_cum_m2_s")
	out["n_ref"] = injected[injected.size() - 1] if not injected.is_empty() else NAN
	out["ref_flux"] = ref_flux_series[ref_flux_series.size() - 1] if not ref_flux_series.is_empty() else NAN
	out["upper_limit"] = NAN
	var rel := NAN
	var companion := _uncertainty(key)
	if not companion.is_empty() and not rows.is_empty() and rows[0].has(companion):
		if cumulative:
			var last := _finite(rows, companion)
			rel = last[last.size() - 1] if not last.is_empty() else NAN
		else:
			var numerator := 0.0
			var denominator := 0.0
			for row in rows:
				var v: float = float(row.get(series, NAN))
				var r: float = float(row.get(companion, NAN))
				if is_finite(v) and is_finite(r):
					numerator += (r * v) * (r * v)
					denominator += v
			rel = sqrt(numerator) / absf(denominator) if absf(denominator) > 0.0 else NAN
	if not is_finite(rel) and not source.is_empty() and source.exact and is_finite(out.tracers) and out.tracers >= 1.0:
		rel = 1.0 / sqrt(out.tracers)
	if not is_finite(rel) and not cumulative and values.size() >= 3 and is_finite(value) and absf(value) > 0.0:
		rel = out.sd / sqrt(float(values.size())) / absf(value)
	out["rel"] = rel
	var all_zero := not values.is_empty()
	for v in values:
		if v != 0.0: all_zero = false
	out["zero"] = all_zero
	return _judge(out, float(opts.get("span_s", NAN)), 0)

## Verdict, text and advice for a summary row. runs > 0: it is an ensemble (advice speaks of repeats).
static func _judge(row: Dictionary, span_s: float, runs: int) -> Dictionary:
	var key: String = row.key
	var text := ""
	var verdict := "poor"
	if not is_statistical(key):
		verdict = "na"
	elif row.n == 0 or not is_finite(row.value):
		text = "기록된 값이 없습니다. 기록 시간을 늘리세요."
	elif row.zero and zero_is_result(key) and is_finite(row.get("n_ref", NAN)) and row.n_ref >= NONE_MIN_REF:
		verdict = "none"
		row["upper_limit"] = _upper_limit(row)
		var reference := int(round(row.n_ref))
		text = "상류 기준 입자 %d개 중 도달 0개입니다(95%% 상한 %s). 위성 OFF 기록과 비교하세요." % [reference, limit_text(row.upper_limit)] if is_finite(row.upper_limit) else "상류 기준 입자 %d개 중 도달 0개. 위성 OFF 기록과 비교하세요." % reference
	elif row.zero:
		var base := key.trim_suffix("_ma")
		if str(_channel(base).get("group", "")) == "surface" or base.begins_with("inflow_ratio"): text = NO_SURFACE_ADVICE
		else: text = "측정된 입자가 없습니다. 기록 시간을 늘리거나 설정을 확인하세요."
	elif not is_finite(row.rel):
		text = "불확도를 추정할 수 없습니다. " + ("반복 실행을 늘리세요." if runs > 0 else "기록 시간을 늘리세요.")
	elif row.rel <= GOOD_LIMIT:
		verdict = "good"
	else:
		verdict = "ref" if row.rel <= REF_LIMIT else "poor"
		var factor: float = pow(row.rel / GOOD_LIMIT, 2.0)
		if runs > 0:
			text = "반복 실행을 약 %d회로 늘리세요." % int(ceil(float(runs) * factor)) if factor < 50.0 else "반복 실행을 크게 늘리거나 추적 입자 수를 늘리세요."
		elif factor < 50.0:
			text = "기록 시간을 약 %s배%s로 늘리세요." % [_one(factor), " (%s s)" % _one(span_s * factor) if is_finite(span_s) and span_s > 0.0 else ""]
		else: text = "기록 시간을 크게 늘리거나 추적 입자 수를 늘리세요."
	row["verdict"] = verdict
	row["verdict_text"] = VERDICT_TEXT[verdict]
	row["advice"] = text
	return row

## Channels for which a zero count is itself a result: ratios, surface precipitation, gate fluxes, zone densities.
static func zero_is_result(key: String) -> bool:
	var base := key.trim_suffix("_ma")
	var group: String = str(_channel(base).get("group", ""))
	return group in ["surface", "gate", "ratio"] or base.begins_with("zone_density_ratio_")

## 95 % upper limit of a channel that counted nothing, in its own unit. "Rule of three": zero events among N_ref
## upstream reference tracers bound the fraction that reaches the target by 3 / N_ref. A ratio or density ratio is
## that fraction, so its limit is 3 / N_ref; a particle flux (m^-2 s^-1) is that fraction of the upstream reference
## flux (cumulative mean over the span), so 3 / N_ref x reference flux. Other units (energies) have no limit (NaN).
static func _upper_limit(row: Dictionary) -> float:
	var n: float = row.get("n_ref", NAN)
	if not is_finite(n) or n < 1.0: return NAN
	var base := str(row.key).trim_suffix("_ma")
	var unit := str(row.get("unit", ""))
	if unit == "1" and (str(_channel(base).get("group", "")) == "ratio" or base.begins_with("zone_density_ratio_")): return 3.0 / n
	if unit == "m^-2 s^-1" and is_finite(row.get("ref_flux", NAN)): return 3.0 / n * float(row.ref_flux)
	return NAN

static func limit_text(value: float) -> String:
	return "< " + Format.number(value, 2)

## Text of the uncertainty column: the relative uncertainty, or "< X" (95 % upper limit) for 도달 없음.
static func uncertainty_text(row: Dictionary) -> String:
	if row.get("verdict", "") == "none" and is_finite(row.get("upper_limit", NAN)): return limit_text(row.upper_limit)
	return percent_text(row.rel)

static func _one(value: float) -> String:
	var text := "%.1f" % value
	return text.trim_suffix(".0")

## Summary of the channels `keys` of a recording's rows, in the order of `keys`.
static func summarize(rows: Array, keys: Array) -> Array:
	var out: Array = []
	var span: float = float(rows.back().get("elapsed_s", NAN)) - float(rows[0].get("elapsed_s", NAN)) if rows.size() > 1 else NAN
	for key in keys:
		if _channel(str(key)).is_empty(): continue
		out.append(channel_summary(rows, str(key), {"span_s": span}))
	return out

## Summary of an ensemble result (Ensemble.result): the value is the mean over the runs, the spread the standard
## deviation of the per-run values, the uncertainty that spread / sqrt(runs). Needs the per-run rows (keep_runs);
## without them the per-sample standard deviations of the ensemble are used.
static func summarize_ensemble(result: Dictionary, keys: Array) -> Array:
	var out: Array = []
	var mean_rows: Array = result.get("rows", [])
	var std_rows: Array = result.get("std_rows", [])
	var run_rows: Array = []
	for run in result.get("runs", []):
		if run is Dictionary and run.get("state", "") == "done" and run.get("rows") is Array and not run.rows.is_empty(): run_rows.append(run.rows)
	var n_runs: int = int(result.get("n_ok", run_rows.size()))
	var span: float = float(mean_rows.back().get("elapsed_s", NAN)) - float(mean_rows[0].get("elapsed_s", NAN)) if mean_rows.size() > 1 else NAN
	for key in keys:
		var name := str(key)
		if _channel(name).is_empty(): continue
		var row := channel_summary(mean_rows, name, {"span_s": span})
		row["ensemble"] = true
		row["runs"] = n_runs
		if row.zero and is_finite(row.n_ref): row["n_ref"] = row.n_ref * float(n_runs) # every run counted nothing: the reference samples add up
		var cumulative: bool = row.cumulative
		var per_run := PackedFloat64Array()
		for rows in run_rows:
			var v: float = _value(_finite(rows, _series_key(rows, name)), cumulative)
			if is_finite(v): per_run.append(v)
		var sd := NAN
		if per_run.size() >= 2:
			sd = _sd(per_run)
		elif not std_rows.is_empty():
			var spread := _finite(std_rows, _series_key(std_rows, name))
			if not spread.is_empty():
				if cumulative: sd = spread[spread.size() - 1]
				else:
					var squares := 0.0
					for v in spread: squares += v * v
					sd = sqrt(squares / float(spread.size()))
		row["sd"] = sd
		if n_runs >= 2 and is_finite(sd) and is_finite(row.value) and absf(row.value) > 0.0:
			row["rel"] = sd / sqrt(float(n_runs)) / absf(row.value)
		elif n_runs >= 2 and not row.zero:
			row["rel"] = NAN
		out.append(_judge(row, span, n_runs))
	return out

## "12 %" style text of a relative uncertainty ("—" if unknown).
static func percent_text(rel: float) -> String:
	if not is_finite(rel): return "—"
	var pct := rel * 100.0
	return "%.1f %%" % pct if pct < 10.0 else "%d %%" % int(round(pct))

## Counts as text: "1,234" (thousands separators are avoided in files, so plain digits).
static func count_text(n: float) -> String:
	return "—" if not is_finite(n) else str(int(round(n)))

## Plain-text lines of a summary (comment block of the exports).
static func lines(summary: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for row in summary:
		var parts: PackedStringArray = [row.key, _num(row.value), _num(row.sd), uncertainty_text(row), count_text(row.tracers), row.verdict_text]
		if not str(row.advice).is_empty(): parts.append(row.advice)
		out.append(" | ".join(parts))
	return out

static func _num(value: float) -> String:
	return "" if not is_finite(value) else Format.number(value, 6)

## JSON-ready rows (NaN becomes null through the exporter's clean_json).
static func to_json(summary: Array) -> Array:
	var out: Array = []
	for row in summary:
		var item := {"key": row.key, "value": row.value, "sd": row.sd, "relative_uncertainty": row.rel, "upper_limit": row.get("upper_limit", NAN), "reference_tracers": row.get("n_ref", NAN), "tracers": row.tracers, "samples": row.n, "verdict": row.verdict, "verdict_text": row.verdict_text, "advice": row.advice}
		if row.get("ensemble", false): item["runs"] = row.runs
		out.append(item)
	return out
