extends RefCounted
## "위성 ON/OFF 효과": how much the shield satellite changes one exposure channel, as one percentage.
## Inside one recording the samples are split by the satellite state of each row (a schedule or the S key
## toggles it); after every switch the first `settle_s` seconds are left out (at most half of that segment),
## because the particles need about one transit time to follow the new field. Without both states in the
## recording a pinned / loaded recording with the other state is the baseline.
## Every value is the mean of the per-sample (not smoothed, not cumulative) channel with its standard error.
const Recorder = preload("res://scripts/shield/recorder.gd")
const Format = preload("res://scripts/shield/format.gd")
## Used when no selected channel says anything about exposure.
const FALLBACK_KEYS := ["zone_density_ratio_b", "gate_flux_ratio", "inflow_ratio"]
const MIN_SAMPLES := 3

## Per-sample form of a channel: "_ma" (moving average) and cumulative channels are mixed across a switch,
## so the effect uses the interval / state channel they come from. "" when there is none.
static func sample_key(key: String) -> String:
	var base := key.trim_suffix("_ma")
	var item := Recorder.channel(base)
	if item.is_empty() or str(item.get("role", "")) == "uncertainty": return ""
	if str(item.kind) != "cumulative": return base
	var plain := base.replace("_cum", "")
	if plain != base and not Recorder.channel(plain).is_empty() and str(Recorder.channel(plain).kind) != "cumulative": return plain
	return ""

## Candidate channels for the effect: the selected exposure channels first (in order), then the fallbacks.
static func candidates(selected: Array) -> Array:
	var out: Array = []
	for key in selected:
		var item := Recorder.channel(str(key))
		if item.is_empty() or not bool(item.get("more_is_exposure", false)): continue
		var plain := sample_key(str(key))
		if not plain.is_empty() and not plain in out: out.append(plain)
	for key in FALLBACK_KEYS:
		if not key in out: out.append(key)
	return out

## 1 = satellite on, 0 = off, -1 = mixed (an ensemble mean during a switch) or unknown.
static func state_of(row: Dictionary) -> int:
	var v: Variant = row.get("shield_on")
	if v is bool: return 1 if v else 0
	if v is float or v is int:
		if float(v) >= 0.999: return 1
		if float(v) <= 0.001: return 0
	return -1

static func _empty_acc() -> Dictionary:
	return {"n": 0, "sum": 0.0, "sq": 0.0}

static func _finish(acc: Dictionary) -> Dictionary:
	var n: int = acc.n
	if n == 0: return {"n": 0, "mean": NAN, "se": NAN}
	var mean: float = acc.sum / n
	var variance: float = maxf(acc.sq / n - mean * mean, 0.0) * (float(n) / float(n - 1) if n > 1 else 1.0)
	return {"n": n, "mean": mean, "se": sqrt(variance / n) if n > 1 else NAN}

## {"off": {n, mean, se}, "on": {n, mean, se}, "skipped": n} of `key` over `rows`.
static func by_state(rows: Array, key: String, settle_s: float) -> Dictionary:
	var acc := [_empty_acc(), _empty_acc()]
	var skipped := 0
	# Segments of one state. With a single segment the warm-up already settled it; with several, every
	# segment (the first too: a schedule usually switches at 0 s) leaves out its settling time.
	var segments: Array = []
	var i := 0
	while i < rows.size():
		var state := state_of(rows[i])
		var j := i
		while j + 1 < rows.size() and state_of(rows[j + 1]) == state: j += 1
		segments.append([state, i, j])
		i = j + 1
	for seg in segments:
		var state: int = seg[0]
		if state < 0: continue
		var t0: float = float(rows[seg[1]].elapsed_s)
		var span: float = float(rows[seg[2]].elapsed_s) - t0
		var skip: float = minf(settle_s, 0.5 * span) if segments.size() > 1 else 0.0
		for k in range(seg[1], seg[2] + 1):
			var v: float = float(rows[k].get(key, NAN))
			if not is_finite(v): continue
			if float(rows[k].elapsed_s) - t0 < skip - 1e-9: skipped += 1; continue
			acc[state].n += 1; acc[state].sum += v; acc[state].sq += v * v
	return {"off": _finish(acc[0]), "on": _finish(acc[1]), "skipped": skipped}

## Relative change ON vs OFF in percent with its 1-sigma error; significant when it is more than twice the error.
static func change(off: Dictionary, on: Dictionary) -> Dictionary:
	if off.n < MIN_SAMPLES or on.n < MIN_SAMPLES: return {"ok": false, "why": "samples"}
	if not is_finite(off.mean) or off.mean <= 0.0: return {"ok": false, "why": "zero"}
	var ratio: float = on.mean / off.mean
	var rel := 0.0
	if is_finite(off.se): rel += pow(off.se / off.mean, 2)
	if is_finite(on.se) and on.mean != 0.0: rel += pow(on.se / on.mean, 2)
	var err: float = absf(ratio) * sqrt(rel) * 100.0 if on.mean != 0.0 else (on.se / off.mean * 100.0 if is_finite(on.se) else NAN)
	var percent: float = (ratio - 1.0) * 100.0
	return {"ok": true, "percent": percent, "err": err, "significant": is_finite(err) and absf(percent) > 2.0 * err}

## The effect of the current rows, else against the first baseline (loaded / pinned recording) that has the
## state the current one lacks. baselines: [{name, rows}]. Returns
## {ok, key, label, percent, err, significant, off, on, source: "recording"|"baseline", baseline, skipped, reason}.
static func evaluate(rows: Array, selected: Array, settle_s: float, baselines: Array = []) -> Dictionary:
	if rows.size() < 2: return {"ok": false, "reason": "empty"}
	var best := {}
	for key in candidates(selected):
		var split := by_state(rows, key, settle_s)
		var off: Dictionary = split.off
		var on: Dictionary = split.on
		var source := "recording"
		var baseline := ""
		if off.n == 0 or on.n == 0:
			for item in baselines:
				var other := by_state(item.rows, key, 0.0)
				if off.n == 0 and other.off.n > 0 and other.on.n == 0: off = other.off; source = "baseline"; baseline = str(item.name); break
				if on.n == 0 and other.on.n > 0 and other.off.n == 0: on = other.on; source = "baseline"; baseline = str(item.name); break
		if off.n == 0 or on.n == 0:
			if best.is_empty(): best = {"ok": false, "reason": "one_state", "state_on": on.n > 0}
			continue
		var result := change(off, on)
		var out := {"ok": result.ok, "key": key, "label": str(Recorder.channel(key).get("label", key)), "off": off, "on": on, "source": source, "baseline": baseline, "skipped": split.skipped}
		if result.ok:
			out.merge(result)
			return out
		out["reason"] = result.why
		if best.is_empty() or best.get("reason", "") == "one_state": best = out
	return best if not best.is_empty() else {"ok": false, "reason": "one_state"}

## One line for the result card.
static func headline(e: Dictionary) -> String:
	if not e.get("ok", false):
		match str(e.get("reason", "")):
			"empty": return "위성 ON/OFF 효과 · 기록을 시작하면 계산합니다"
			"one_state": return "위성 ON/OFF 효과 · 위성 %s 구간만 있어 비교할 수 없습니다" % ("ON" if e.get("state_on", false) else "OFF")
			"zero": return "위성 ON/OFF 효과 · %s의 OFF 값이 0이라 비율을 낼 수 없습니다" % e.get("label", "채널")
			"samples": return "위성 ON/OFF 효과 · 구간별 표본이 부족합니다 (OFF %d · ON %d개)" % [int(e.off.n), int(e.on.n)]
		return "위성 ON/OFF 효과 · 계산할 수 없습니다"
	var p: float = e.percent
	var amount := "%s %%" % Format.number(absf(p), 2)
	var err := " (±%s %%)" % Format.number(e.err, 2) if is_finite(e.err) else ""
	if not e.significant: return "위성 효과 · %s: 변화 %+.1f %%%s · 불확도 안의 차이" % [e.label, p, err]
	return "위성 효과 · %s %s %s%s" % [e.label, amount, "감소" if p < 0.0 else "증가", err]

## The line under the headline: the two means and where they come from.
static func detail(e: Dictionary) -> String:
	if not e.get("ok", false):
		match str(e.get("reason", "")):
			"one_state": return "'ON/OFF 비교 기록'을 누르면 같은 설정으로 위성 OFF와 ON 구간을 번갈아 기록합니다. 또는 이 기록을 기준으로 고정한 뒤 위성을 바꿔 다시 기록하세요."
			"zero": return "행성 자기장이 켜져 있으면 표면·유입 채널은 0입니다. 근접 영역 밀도 비나 측정면 통과 비율을 고르세요."
			"samples": return "기록 시간을 늘리거나 표본 간격을 줄이세요."
		return ""
	var where := "같은 기록의 OFF·ON 구간" if e.source == "recording" else "기준 기록 '%s'" % e.baseline
	var text := "OFF 평균 %s (표본 %d) → ON 평균 %s (표본 %d) · %s" % [Format.number(e.off.mean, 3), int(e.off.n), Format.number(e.on.mean, 3), int(e.on.n), where]
	if int(e.get("skipped", 0)) > 0: text += " · 전환 직후 표본 %d개 제외" % int(e.skipped)
	return text
