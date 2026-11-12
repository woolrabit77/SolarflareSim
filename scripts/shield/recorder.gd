extends RefCounted
## Data logger for the single particle engine: after an optional warm-up it
## samples measurement channels every `interval_s` of simulated time and stops
## by itself after `duration_s`. Stepping is driven by the caller, either in
## small live slices (advance) or to the end on a worker thread (run_fast).
const IO = preload("res://scripts/controller/data_io.gd")
const Chart = preload("res://scripts/shield/chart.gd")
const GraphExport = preload("res://scripts/shield/graph_export.gd")
const Solar = preload("res://scripts/physics/solar_source.gd")
const SCHEMA := "solar-wind-recording"
const SCHEMA_VERSION := 1
const MAX_ROWS := 200000
const COLORS := [Color("65d2df"), Color("e9b978"), Color("f58f9b"), Color("8fabef"), Color("b3a0ef"), Color("98d98e")]

## kind: "state" = value at the sample time, "cumulative" = since recording start,
## "interval" = change since the previous sample.
const CHANNELS := [
	{"key": "particle_flux_m2_s", "label": "입자 플럭스 · 누적 평균", "unit": "m^-2 s^-1", "kind": "cumulative"},
	{"key": "energy_flux_w_m2", "label": "에너지 플럭스 · 누적 평균", "unit": "W m^-2", "kind": "cumulative"},
	{"key": "interval_particle_flux_m2_s", "label": "입자 플럭스 · 구간", "unit": "m^-2 s^-1", "kind": "interval"},
	{"key": "interval_energy_flux_w_m2", "label": "에너지 플럭스 · 구간", "unit": "W m^-2", "kind": "interval"},
	{"key": "number_crossed", "label": "측정 통과 입자 수 · 가중 누적", "unit": "1", "kind": "cumulative"},
	{"key": "d_number_crossed", "label": "측정 통과 입자 수 · 구간", "unit": "1", "kind": "interval"},
	{"key": "energy_crossed_j", "label": "측정 통과 에너지 · 누적", "unit": "J", "kind": "cumulative"},
	{"key": "d_energy_crossed_j", "label": "측정 통과 에너지 · 구간", "unit": "J", "kind": "interval"},
	{"key": "crossing_tracers", "label": "측정 통과 추적 입자 · 누적", "unit": "1", "kind": "cumulative"},
	{"key": "d_crossing_tracers", "label": "측정 통과 추적 입자 · 구간", "unit": "1", "kind": "interval"},
	{"key": "impacts", "label": "행성 충돌 · 누적", "unit": "1", "kind": "cumulative"},
	{"key": "d_impacts", "label": "행성 충돌 · 구간", "unit": "1", "kind": "interval"},
	{"key": "satellite_impacts", "label": "위성 충돌 · 누적", "unit": "1", "kind": "cumulative"},
	{"key": "d_satellite_impacts", "label": "위성 충돌 · 구간", "unit": "1", "kind": "interval"},
	{"key": "probe_number", "label": "압력 탐침 입자 수 · 가중 누적", "unit": "1", "kind": "cumulative"},
	{"key": "d_probe_number", "label": "압력 탐침 입자 수 · 구간", "unit": "1", "kind": "interval"},
	{"key": "probe_momentum", "label": "압력 탐침 운동량 · 누적", "unit": "kg m s^-1", "kind": "cumulative"},
	{"key": "d_probe_momentum", "label": "압력 탐침 운동량 · 구간", "unit": "kg m s^-1", "kind": "interval"},
	{"key": "probe_number_flux_m2_s", "label": "압력 탐침 입자 플럭스 · 누적 평균", "unit": "m^-2 s^-1", "kind": "cumulative"},
	{"key": "probe_momentum_flux_pa", "label": "압력 탐침 운동량 플럭스 · 누적 평균", "unit": "Pa", "kind": "cumulative"},
	{"key": "interval_probe_momentum_flux_pa", "label": "압력 탐침 운동량 플럭스 · 구간", "unit": "Pa", "kind": "interval"},
	{"key": "active_tracers", "label": "활성 추적 입자", "unit": "1", "kind": "state"},
	{"key": "injected_tracers", "label": "주입 추적 입자 · 누적", "unit": "1", "kind": "cumulative"},
	{"key": "d_injected_tracers", "label": "주입 추적 입자 · 구간", "unit": "1", "kind": "interval"},
	{"key": "expired_tracers", "label": "만료 추적 입자 · 누적", "unit": "1", "kind": "cumulative"},
	{"key": "d_expired_tracers", "label": "만료 추적 입자 · 구간", "unit": "1", "kind": "interval"},
	{"key": "overflow_retired", "label": "수치 한도 퇴역 · 누적", "unit": "1", "kind": "cumulative"},
	{"key": "max_gyro_angle_rad", "label": "최대 자이로 각", "unit": "rad", "kind": "state"},
	{"key": "dynamic_pressure_pa", "label": "태양풍 동압", "unit": "Pa", "kind": "state"},
]
## Default selection for the graph.
const DEFAULT_CHANNELS := ["interval_particle_flux_m2_s", "particle_flux_m2_s", "active_tracers"]
## Cumulative counter -> its per-interval channel.
const DIFFERENCES := {"number_crossed": "d_number_crossed", "energy_crossed_j": "d_energy_crossed_j", "crossing_tracers": "d_crossing_tracers", "impacts": "d_impacts", "satellite_impacts": "d_satellite_impacts", "probe_number": "d_probe_number", "probe_momentum": "d_probe_momentum", "injected_tracers": "d_injected_tracers", "expired_tracers": "d_expired_tracers"}
const TELEMETRY_KEYS := ["particle_flux_m2_s", "energy_flux_w_m2", "probe_number_flux_m2_s", "probe_momentum_flux_pa", "active_tracers", "max_gyro_angle_rad", "dynamic_pressure_pa", "overflow_retired"]

var state: String = "idle" # idle, warmup, recording, done, cancelled, error
var error: String = ""
var duration_s: float = 0.0
var interval_s: float = 0.0
var warmup_s: float = 0.0
var dt_s: float = 0.0
var sample_count: int = 0
var rows: Array = []
var events: Array = []
var config: Dictionary = {}
var backend: String = ""
var fast: bool = false
var start_time_s: float = 0.0
var wall_s: float = 0.0
var cancel_requested: bool = false
var batch_available: bool = true
var _mutex := Mutex.new()
var _k: int = 0
var _warm_end: float = 0.0
var _previous: Dictionary = {}
var _base: Dictionary = {}
var _previous_norm: float = 0.0
var _event_cursor: int = 0
var _wall_start_us: int = 0

static func channel(key: String) -> Dictionary:
	for item in CHANNELS:
		if item.key == key: return item
	return {}

static func label_of(key: String) -> String:
	var item := channel(key)
	return "%s · %s" % [item.label, item.unit] if not item.is_empty() else key

func active() -> bool:
	return state == "warmup" or state == "recording"

## Validate and arm a recording. Samples are taken at record start and then every
## interval_s; the last one is at floor(duration/interval)*interval.
func start(sim: RefCounted, duration: float, interval: float, warmup: float = 0.0, run_fast: bool = false) -> String:
	if sim == null or sim.engine == null: return "계산이 준비되지 않았습니다."
	if sim.replay_index >= 0 or sim.busy: return "기록 재생 또는 다른 계산 중에는 기록할 수 없습니다."
	var dt: float = sim.config.dt_s
	if not is_finite(duration) or not is_finite(interval) or not is_finite(warmup) or duration <= 0.0 or warmup < 0.0 or interval <= 0.0: return "기록 시간과 간격은 양수여야 합니다."
	var steps_per_sample: float = interval / dt
	if steps_per_sample < 1.0 - 1e-9 or absf(steps_per_sample - roundf(steps_per_sample)) > 1e-6: return "표본 간격은 계산 단계 dt(%s s)의 정수배여야 합니다." % str(dt)
	if duration < interval - 1e-9: return "기록 시간은 표본 간격 이상이어야 합니다."
	var count := int(floorf(duration / interval + 1e-9))
	if count + 1 > MAX_ROWS: return "표본이 너무 많습니다(최대 %d). 간격을 늘려 주세요." % MAX_ROWS
	_mutex.lock()
	rows = []
	events = []
	_mutex.unlock()
	error = ""
	cancel_requested = false
	batch_available = true
	dt_s = dt
	interval_s = interval
	duration_s = float(count) * interval
	sample_count = count + 1
	warmup_s = warmup
	fast = run_fast
	config = sim.config.duplicate(true)
	backend = sim.engine.accelerator.backend_label
	_k = 0
	_event_cursor = sim.live_events.size()
	_wall_start_us = Time.get_ticks_usec()
	wall_s = 0.0
	if warmup > 0.0:
		_warm_end = sim.engine.time_s + warmup
		state = "warmup"
	else:
		_begin(sim)
	return ""

func cancel() -> void:
	cancel_requested = true

func progress() -> float:
	if state == "done": return 1.0
	if state == "recording": return clampf(float(row_count() - 1) / float(maxi(sample_count - 1, 1)), 0.0, 1.0)
	return 0.0

func row_count() -> int:
	_mutex.lock()
	var n := rows.size()
	_mutex.unlock()
	return n

## Thread-safe copy of the rows from `from` on (a worker may be appending).
func rows_since(from: int = 0) -> Array:
	_mutex.lock()
	var part: Array = rows.slice(from)
	_mutex.unlock()
	return part

func events_copy() -> Array:
	_mutex.lock()
	var part: Array = events.duplicate(true)
	_mutex.unlock()
	return part

func _begin(sim: RefCounted) -> void:
	var engine: RefCounted = sim.engine
	engine.flush_batch_particles()
	# Cumulative channels count from here; before the first inflow the window starts at arrival.
	engine.start_measurement(maxf(engine.time_s, Solar.first_arrival(sim.config, engine.fields.domain().xmin)))
	start_time_s = engine.time_s
	_previous = _cumulative(engine)
	# These engine counters are not reset by start_measurement; count them from record start too.
	_base = {"injected_tracers": float(engine.injected_tracers), "expired_tracers": float(engine.expired_tracers), "overflow_retired": float(engine.overflow_retired)}
	_previous_norm = _normalization(engine)
	state = "recording"
	_append_row(sim)

static func _normalization(engine: RefCounted) -> float:
	if engine.config.get("measurement_kind", "gate") == "planet_exposure": return engine.measured_area_time
	return engine.measurement_area(engine.time_s) * maxf(engine.time_s - engine.measurement_epoch_s, 0.0)

static func _cumulative(engine: RefCounted) -> Dictionary:
	return {"number_crossed": engine.measured_number, "energy_crossed_j": engine.measured_energy_j, "crossing_tracers": engine.measured_tracers, "impacts": engine.impacts, "satellite_impacts": engine.satellite_impacts, "probe_number": engine.pressure_probe_number, "probe_momentum": engine.pressure_probe_momentum, "injected_tracers": engine.injected_tracers, "expired_tracers": engine.expired_tracers}

func _append_row(sim: RefCounted) -> void:
	var engine: RefCounted = sim.engine
	var t: Dictionary = engine.telemetry()
	var now := _cumulative(engine)
	var norm := _normalization(engine)
	var row := {"time_s": engine.time_s, "elapsed_s": engine.time_s - start_time_s, "shield_on": sim.config.shield_on}
	var d_norm: float = norm - _previous_norm
	var first: bool = _k == 0
	var probe_area_time: float = 2.0 * float(engine.config.get("pressure_probe_halfheight_m", 0.0)) * interval_s
	for item in CHANNELS:
		var key: String = item.key
		var value: float = NAN
		if key in TELEMETRY_KEYS:
			value = float(t[key])
		elif now.has(key):
			value = float(now[key])
		elif key == "interval_particle_flux_m2_s":
			value = float(now.number_crossed - _previous.number_crossed) / d_norm if d_norm > 0.0 and not first else NAN
		elif key == "interval_energy_flux_w_m2":
			value = float(now.energy_crossed_j - _previous.energy_crossed_j) / d_norm if d_norm > 0.0 and not first else NAN
		elif key == "interval_probe_momentum_flux_pa":
			value = float(now.probe_momentum - _previous.probe_momentum) / probe_area_time if probe_area_time > 0.0 and not first else NAN
		else:
			for base in DIFFERENCES:
				if DIFFERENCES[base] == key: value = 0.0 if first else float(now[base] - _previous[base])
		if _base.has(key): value -= _base[key]
		row[key] = value
	_previous = now
	_previous_norm = norm
	_mutex.lock()
	rows.append(row)
	_mutex.unlock()

func _sync_events(sim: RefCounted) -> void:
	while _event_cursor < sim.live_events.size():
		var source: Dictionary = sim.live_events[_event_cursor]
		_event_cursor += 1
		if state != "recording": continue
		var item := {"time_s": source.time_s, "elapsed_s": source.time_s - start_time_s, "step_index": source.step_index, "shield_on": source.get("shield_on", sim.config.shield_on), "kind": "parameter" if source.has("patch") else "shield"}
		_mutex.lock()
		events.append(item)
		_mutex.unlock()

func _finish(new_state: String, message: String = "") -> void:
	state = new_state
	error = message
	wall_s = float(Time.get_ticks_usec() - _wall_start_us) / 1e6

## Advance the simulation until the budget is spent, `limit_time_s` would be
## exceeded or the recording ends. `batch` enables the native multi-step path.
func advance(sim: RefCounted, budget_us: int = 40000, batch: bool = false, limit_time_s: float = INF) -> void:
	var started := Time.get_ticks_usec()
	var engine: RefCounted = sim.engine
	while active():
		if cancel_requested:
			_finish("cancelled")
			return
		if Time.get_ticks_usec() - started >= budget_us: return
		_sync_events(sim)
		var target: float = _warm_end if state == "warmup" else start_time_s + float(_k + 1) * interval_s
		if sim.in_transit():
			if engine.time_s >= limit_time_s - 1e-9: return
			if sim.advance_transit(minf(minf(target, limit_time_s), sim.next_source_event())):
				_after_advance(sim, target)
				continue
		if engine.time_s + dt_s > limit_time_s + 1e-9: return
		var need: int = maxi(int(ceil((target - engine.time_s) / dt_s - 1e-6)), 1)
		var batched := false
		if batch and batch_available and need >= 2 and not sim.config.get("storm_enabled", false):
			var result: Dictionary = sim.step_batch(mini(need, 64))
			if result.has("error"):
				_finish("error", str(result.error))
				return
			if result.get("fallback", false): batch_available = false
			else: batched = true
		if not batched and not sim.step():
			_finish("error", sim.last_error)
			return
		_after_advance(sim, target)

## Take the sample that is due at the current time, if any.
func _after_advance(sim: RefCounted, target: float) -> void:
	var engine: RefCounted = sim.engine
	if engine.time_s < target - dt_s * 1e-6: return
	if state == "warmup":
		_begin(sim)
		return
	_k += 1
	_sync_events(sim)
	_append_row(sim)
	if _k >= sample_count - 1:
		engine.flush_batch_particles()
		_finish("done")

## Worker-thread entry: native multi-step stepping until the end. No other thread
## may touch the simulation while this runs.
func run_fast(sim: RefCounted) -> void:
	sim.set_batch_mode(true)
	while active() and not cancel_requested:
		advance(sim, 100000, true)
	if cancel_requested and active(): _finish("cancelled")
	sim.engine.flush_batch_particles()
	sim.set_batch_mode(false)

## Run to completion on the calling thread (tests, scripts).
func run_blocking(sim: RefCounted, fast_path: bool = false) -> void:
	if fast_path:
		run_fast(sim)
		return
	while active() and not cancel_requested:
		advance(sim, 100000, false)
	if cancel_requested and active(): _finish("cancelled")

# ---------- graph ----------

static func series_for(key: String, row_list: Array, color: Color, max_points: int = 1500) -> Array:
	var points: Array = []
	var stride: int = maxi(ceili(float(row_list.size()) / float(max_points)), 1)
	for i in range(0, row_list.size(), stride):
		points.append({"x": row_list[i].elapsed_s, "y": row_list[i].get(key, NAN)})
	if stride > 1 and not row_list.is_empty() and (row_list.size() - 1) % stride != 0:
		points.append({"x": row_list.back().elapsed_s, "y": row_list.back().get(key, NAN)})
	return [{"name": label_of(key), "color": color, "points": points}]

static func event_markers(event_list: Array) -> Array:
	var marks: Array = []
	for item in event_list:
		var on: bool = item.get("shield_on", true)
		marks.append({"axis": 0, "value": item.elapsed_s, "label": "위성 ON" if on else "위성 OFF", "color": Color("6fdc9a") if on else Color("f08d86")})
	return marks

## One chart per selected channel (units differ), stacked in the UI and in the PNG.
static func make_chart(key: String, row_list: Array, event_list: Array, color: Color) -> Control:
	var chart: Control = Chart.new()
	chart.x_title = "기록 경과 시간 · s"
	chart.y_title = label_of(key)
	chart.set_data(series_for(key, row_list, color), event_markers(event_list))
	return chart

func charts_for(keys: Array) -> Array:
	var all_rows := rows_since(0)
	var all_events := events_copy()
	var charts: Array = []
	for i in range(keys.size()): charts.append(make_chart(keys[i], all_rows, all_events, COLORS[i % COLORS.size()]))
	return charts

# ---------- export ----------

static func header_cell(item: Dictionary) -> String:
	return "%s [%s]" % [item.key, item.unit]

static func _cell(value: Variant) -> String:
	if value is bool: return "1" if value else "0"
	if value is float: return str(value) if is_finite(value) else ""
	return str(value)

func metadata() -> Dictionary:
	var meta_channels: Array = [{"key": "time_s", "label": "태양 방출 기준 시각", "unit": "s", "kind": "state"}, {"key": "elapsed_s", "label": "기록 경과 시간", "unit": "s", "kind": "state"}, {"key": "shield_on", "label": "위성 ON(1)/OFF(0)", "unit": "1", "kind": "state"}]
	meta_channels.append_array(CHANNELS)
	return {"schema": SCHEMA, "version": SCHEMA_VERSION, "app_version": IO.VERSION, "godot": Engine.get_version_info().string,
		"model": "prescribed-field-2D3V-nonrelativistic", "state": state, "error": error, "seed": config.get("seed", 0), "backend": backend, "fast_mode": fast,
		"dt_s": dt_s, "duration_s": duration_s, "interval_s": interval_s, "warmup_s": warmup_s, "record_start_time_s": start_time_s, "wall_s": wall_s,
		"config": config, "channels": meta_channels, "events": events_copy(), "sample_count": row_count(),
		"note": "single-engine test-particle run; satellite switched by events; cumulative channels count from record start"}

func save_csv(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null: return "CSV를 쓸 수 없습니다: " + path
	var head := PackedStringArray(["time_s [s]", "elapsed_s [s]", "shield_on [1]"])
	for item in CHANNELS: head.append(header_cell(item))
	file.store_csv_line(head)
	for row in rows_since(0):
		var cells := PackedStringArray([_cell(row.time_s), _cell(row.elapsed_s), _cell(row.shield_on)])
		for item in CHANNELS: cells.append(_cell(row.get(item.key, NAN)))
		file.store_csv_line(cells)
	file.flush()
	return "" if file.get_error() == OK else "CSV 쓰기 실패: " + path

func save_json(path: String) -> String:
	var data := metadata()
	data["rows"] = rows_since(0)
	return IO.write_json(path, data)

func save_png(path: String, keys: Array = DEFAULT_CHANNELS) -> String:
	var charts := charts_for(keys)
	var result := GraphExport.save_png_stack(charts, path)
	for chart in charts: chart.free()
	return result

## Writes <prefix>-<stamp>.csv/.json/.png into the app export directory.
func export_all(keys: Array = DEFAULT_CHANNELS, prefix: String = "record") -> Dictionary:
	if row_count() == 0: return {"error": "내보낼 기록이 없습니다."}
	var base := IO.directory().path_join(prefix + "-" + IO.stamp())
	var failure := save_csv(base + ".csv")
	if failure.is_empty(): failure = save_json(base + ".json")
	if failure.is_empty(): failure = save_png(base + ".png", keys)
	return {"error": failure} if not failure.is_empty() else {"csv": base + ".csv", "json": base + ".json", "png": base + ".png"}

## Parses a CSV written by save_csv: {keys, units, rows: [ {key: value or NAN} ]}.
static func read_csv(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return {"error": "읽을 수 없습니다: " + path}
	var head := file.get_csv_line()
	var keys: Array = []
	var units: Array = []
	for cell in head:
		var at: int = cell.rfind(" [")
		keys.append(cell.substr(0, at) if at >= 0 else cell)
		units.append(cell.substr(at + 2, cell.length() - at - 3) if at >= 0 else "")
	var parsed: Array = []
	while not file.eof_reached():
		var cells := file.get_csv_line()
		if cells.size() != keys.size(): continue
		var row := {}
		for i in range(keys.size()): row[keys[i]] = cells[i].to_float() if not cells[i].is_empty() else NAN
		parsed.append(row)
	return {"keys": keys, "units": units, "rows": parsed}
