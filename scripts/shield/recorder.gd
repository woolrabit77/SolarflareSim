extends RefCounted
## Data logger for the single particle engine: after an optional warm-up it samples
## measurement channels every `interval_s` of simulated time and stops by itself after
## `duration_s`. Stepping is driven by the caller, either in small live slices
## (advance) or to the end on a worker thread (run_fast / run_blocking).
##
## API summary (the UI reads this; all of it is documented in docs/ by the docs owner):
##   start(sim, duration, interval, warmup, fast, options) -> "" or Korean error
##       options: {smooth_window: int, gate_fraction: float, zones_rp: [a, b, c], schedule: Array}
##   state (idle|warmup|recording|done|cancelled|error), error, status(), progress(), cancel(), abort(msg)
##   rows / row_count() / rows_since(from) / rows_decimated(max_points) / last_row() / events_copy() / schedule_copy()
##   export_csv/json(path, options) / export_png(path) -> {path, bytes} | {error};  save_csv/json/png(path) -> "" | error (compat)
##       options: {keys: selected channels (empty = every channel; relative-error companions are added), summary: channels of the result summary}
##   export_all(keys, prefix, loaded, options) -> {csv, json, png} | {error, written}
##   static: load_json(path) (recordings AND ensemble files), read_csv, channel(key), moving_average, add_smoothing,
##           recommend(config), series_for / band_series_for / compare_series / make_chart
## Row limit: MAX_ROWS samples per recording (start() refuses more). A row holds ~140 floats (measured ~10 KB), so a full
## recording is ~200 MB; use rows_decimated(n) / series_for(max_points) for charts.
const IO = preload("res://scripts/controller/data_io.gd")
const Chart = preload("res://scripts/shield/chart.gd")
const GraphExport = preload("res://scripts/shield/graph_export.gd")
const Solar = preload("res://scripts/physics/solar_source.gd")
const Config = preload("res://scripts/model/config.gd")
const EM = preload("res://scripts/physics/em.gd")
const Format = preload("res://scripts/shield/format.gd")
const Schedule = preload("res://scripts/shield/schedule.gd")
const SafeIO = preload("res://scripts/shield/safe_io.gd")
const ResultSummary = preload("res://scripts/shield/result_summary.gd")
const SCHEMA := "solar-wind-recording"
const ENSEMBLE_SCHEMA := "solar-wind-ensemble"
## Files carry "version": 1 (the major number; unchanged so older readers still open them) and
## "minor": SCHEMA_MINOR. minor 0 = original channel set; minor 1 = precipitation/ratio/zone/smoothed channels,
## "settings", "schedule", event "source". Readers must ignore unknown keys and accept any minor of version 1.
const SCHEMA_VERSION := 1
const SCHEMA_MINOR := 1
const MAX_ROWS := 20000
## Colours of loaded recordings in the comparison (the current recording is CURRENT_COLOR).
const COMPARE_COLORS := [Color("f0c05a"), Color("f58f9b"), Color("98d98e"), Color("b3a0ef"), Color("65d2df"), Color("e98b4e"), Color("8fabef")]
const CURRENT_COLOR := Color("e6eef8")
const MAX_LOADED := 7
const COLORS := [Color("65d2df"), Color("e9b978"), Color("f58f9b"), Color("8fabef"), Color("b3a0ef"), Color("98d98e")]

# ---------- defaults ----------
## Moving-average window in samples (trailing, includes the current sample). 12 samples = 60 s at 5 s.
const DEFAULT_SMOOTH_WINDOW := 12
const MAX_SMOOTH_WINDOW := 1000
## Radii (in planet radii) of the three near-planet zones A, B, C of the density channels.
const DEFAULT_ZONES_RP := [2.0, 4.0, 8.0]
## 0 = keep the configured gate; otherwise the gate half-height becomes fraction x the box half-height (1 = full height).
const DEFAULT_GATE_FRACTION := 0.0
const DEFAULT_OPTIONS := {"smooth_window": DEFAULT_SMOOTH_WINDOW, "gate_fraction": DEFAULT_GATE_FRACTION, "zones_rp": DEFAULT_ZONES_RP, "schedule": []}

## Channel definition fields: key, label (Korean), unit, kind ("state" = value at the sample time,
## "cumulative" = since recording start, "interval" = over the time since the previous sample),
## desc (one Korean sentence: what is measured and how), more_is_exposure (true: a larger value
## means more particles reaching the planet / its surroundings), group, role ("" | "uncertainty" | "smoothed"),
## default (true: shown in the default graph selection). Every per-interval channel and the three
## zone density ratios also exist as `<key>_ma` (role "smoothed").
static var CHANNELS: Array = _build_channels()
static var _INDEX: Dictionary = _build_index()
## Default selection for the graph: a dense, readable set for the default box.
const DEFAULT_CHANNELS := ["zone_density_ratio_b_ma", "zone_density_ratio_a_ma", "upstream_flux_ref_m2_s_ma"]
## Cumulative counter -> its per-interval channel.
const DIFFERENCES := {"number_crossed": "d_number_crossed", "energy_crossed_j": "d_energy_crossed_j", "crossing_tracers": "d_crossing_tracers", "impacts": "d_impacts", "satellite_impacts": "d_satellite_impacts", "injected_tracers": "d_injected_tracers", "expired_tracers": "d_expired_tracers"}
const TELEMETRY_KEYS := ["particle_flux_m2_s", "energy_flux_w_m2", "active_tracers", "max_gyro_angle_rad", "dynamic_pressure_pa", "overflow_retired"]
const LEGACY_KEYS := ["particle_flux_m2_s", "energy_flux_w_m2", "interval_particle_flux_m2_s", "interval_energy_flux_w_m2", "number_crossed", "d_number_crossed", "energy_crossed_j", "d_energy_crossed_j", "crossing_tracers", "d_crossing_tracers", "impacts", "d_impacts", "satellite_impacts", "d_satellite_impacts", "active_tracers", "injected_tracers", "d_injected_tracers", "expired_tracers", "d_expired_tracers", "overflow_retired", "max_gyro_angle_rad", "dynamic_pressure_pa"]
const ZONE_LETTERS := ["a", "b", "c"]
## Latitude bins of the engine (18 x 10 degrees, bin i = [-90 + 10 i, -80 + 10 i)) grouped into |latitude| bands.
const LAT_BANDS := {"low": [6, 7, 8, 9, 10, 11], "mid": [3, 4, 5, 12, 13, 14], "high": [0, 1, 2, 15, 16, 17]}

var state: String:
	get: return _read_state()
	set(value): _write_state(value)
var error: String:
	get: return _read_error()
	set(value): _write_error(value)
var duration_s: float = 0.0
var interval_s: float = 0.0
var warmup_s: float = 0.0
var dt_s: float = 0.0
var sample_count: int = 0
var rows: Array = []
var events: Array = []
var schedule: Array = []
var settings: Dictionary = {}
var config: Dictionary = {}
var backend: String = ""
var fast: bool = false
var start_time_s: float = 0.0
var wall_s: float = 0.0
var cancel_requested: bool = false
var batch_available: bool = true
var _mutex := Mutex.new()
var _state: String = "idle"
var _error: String = ""
var _k: int = 0
var _warm_end: float = 0.0
var _previous: Dictionary = {}
var _base: Dictionary = {}
var _previous_norm: float = 0.0
var _previous_eff: float = 0.0
var _prev_snap: Dictionary = {}
var _event_cursor: int = 0
var _sched_cursor: int = 0
var _wall_start_us: int = 0
var _smooth_window: int = DEFAULT_SMOOTH_WINDOW
var _zones_rp: Array = DEFAULT_ZONES_RP.duplicate()
var _ma_history: Dictionary = {}

# ---------- channel table ----------

static func _c(key: String, label: String, unit: String, kind: String, desc: String, more: bool, group: String, role: String = "") -> Dictionary:
	return {"key": key, "label": label, "unit": unit, "kind": kind, "desc": desc, "more_is_exposure": more, "group": group, "role": role, "default": key in DEFAULT_CHANNELS}

static func _build_channels() -> Array:
	var list: Array = [
		# -- legacy gate flux channels (minor 0) --
		_c("particle_flux_m2_s", "입자 플럭스 · 누적 평균", "m^-2 s^-1", "cumulative", "측정면을 지난 이온 수(추적 입자마다 가중치를 곱해 실제 입자 수로 환산한 값)를 측정면 면적과 기록 시작 후 경과 시간으로 나눈 누적 평균입니다.", true, "gate"),
		_c("energy_flux_w_m2", "에너지 플럭스 · 누적 평균", "W m^-2", "cumulative", "측정면을 지난 이온의 운동에너지 합을 측정면 면적과 기록 시작 후 경과 시간으로 나눈 누적 평균입니다.", true, "gate"),
		_c("interval_particle_flux_m2_s", "입자 플럭스 · 구간", "m^-2 s^-1", "interval", "직전 표본 이후 구간에서 측정면을 지난 이온 수를 측정면 면적과 구간 길이로 나눈 값입니다.", true, "gate"),
		_c("interval_energy_flux_w_m2", "에너지 플럭스 · 구간", "W m^-2", "interval", "직전 표본 이후 구간에서 측정면을 지난 이온의 운동에너지 합을 측정면 면적과 구간 길이로 나눈 값입니다.", true, "gate"),
		_c("number_crossed", "측정 통과 입자 수 · 가중 누적", "1", "cumulative", "기록 시작 후 측정면을 지난 이온 수를 누적한 값입니다. 추적 입자마다 가중치를 곱해 실제 입자 수로 환산합니다.", true, "gate"),
		_c("d_number_crossed", "측정 통과 입자 수 · 구간", "1", "interval", "직전 표본 이후 구간에서 측정면을 지난 이온 수(실제 입자 수로 환산)입니다.", true, "gate"),
		_c("energy_crossed_j", "측정 통과 에너지 · 누적", "J", "cumulative", "기록 시작 후 측정면을 지난 이온의 운동에너지를 가중치를 곱해 누적한 값입니다.", true, "gate"),
		_c("d_energy_crossed_j", "측정 통과 에너지 · 구간", "J", "interval", "직전 표본 이후 구간에서 측정면을 지난 이온의 운동에너지를 가중치를 곱해 합한 값입니다.", true, "gate"),
		_c("crossing_tracers", "측정 통과 추적 입자 · 누적", "1", "cumulative", "기록 시작 후 측정면을 지난 추적 입자의 개수(가중치 없음)를 누적한 값입니다. 통계 불확도를 계산하는 근거가 됩니다.", true, "counter"),
		_c("d_crossing_tracers", "측정 통과 추적 입자 · 구간", "1", "interval", "직전 표본 이후 구간에서 측정면을 지난 추적 입자의 개수(가중치 없음)입니다.", true, "counter"),
		_c("impacts", "행성 충돌 · 누적", "1", "cumulative", "기록 시작 후 행성 표면에 닿은 추적 입자의 개수(가중치 없음)를 누적한 값입니다.", true, "counter"),
		_c("d_impacts", "행성 충돌 · 구간", "1", "interval", "직전 표본 이후 구간에서 행성 표면에 닿은 추적 입자의 개수입니다.", true, "counter"),
		_c("satellite_impacts", "위성 충돌 · 누적", "1", "cumulative", "기록 시작 후 위성(흡수 모드)에 닿은 추적 입자의 개수를 누적한 값입니다.", false, "counter"),
		_c("d_satellite_impacts", "위성 충돌 · 구간", "1", "interval", "직전 표본 이후 구간에서 위성에 닿은 추적 입자의 개수입니다.", false, "counter"),
		_c("active_tracers", "활성 추적 입자", "1", "state", "표본 시각에 계산 영역 안에서 움직이고 있는 추적 입자의 개수입니다.", false, "counter"),
		_c("injected_tracers", "주입 추적 입자 · 누적", "1", "cumulative", "기록 시작 후 상류 경계로 주입된 추적 입자의 개수를 누적한 값입니다.", false, "counter"),
		_c("d_injected_tracers", "주입 추적 입자 · 구간", "1", "interval", "직전 표본 이후 구간에서 상류 경계로 주입된 추적 입자의 개수입니다.", false, "counter"),
		_c("expired_tracers", "만료 추적 입자 · 누적", "1", "cumulative", "계산 영역을 3번 가로지를 만큼의 시간이 지나 제거된 추적 입자의 개수를 누적한 값입니다.", false, "counter"),
		_c("d_expired_tracers", "만료 추적 입자 · 구간", "1", "interval", "직전 표본 이후 구간에서 같은 시간 한도에 도달해 제거된 추적 입자의 개수입니다.", false, "counter"),
		_c("overflow_retired", "수치 한도 제외 · 누적", "1", "cumulative", "자기장이 강하거나 입자가 빨라 수치 계산의 한도를 넘는 바람에 계산에서 제외된 추적 입자의 개수를 누적한 값입니다.", false, "diagnostic"),
		_c("max_gyro_angle_rad", "최대 자이로 각", "rad", "state", "한 하위 계산 단계에서 입자가 자기장 안에서 회전한 각도의 최댓값입니다. 수치 정확도의 지표이며 작을수록 정확합니다.", false, "diagnostic"),
		_c("dynamic_pressure_pa", "태양풍 동압", "Pa", "state", "표본 시각의 태양풍 동압 ρu²입니다.", false, "diagnostic"),
		# -- upstream reference (every injected tracer counts) --
		_c("upstream_flux_ref_m2_s", "상류 기준 플럭스 · 구간", "m^-2 s^-1", "interval", "직전 표본 이후 구간에서 상류 주입면으로 들어온 이온 수를 계산 영역의 전체 높이와 구간 길이로 나눈 값입니다. 주입된 모든 입자를 사용하는 기준 플럭스입니다.", false, "reference"),
		_c("upstream_flux_ref_cum_m2_s", "상류 기준 플럭스 · 누적 평균", "m^-2 s^-1", "cumulative", "기록 시작 후 주입된 이온 수를 영역 전체 높이와 경과 시간으로 나눈 누적 평균 기준 플럭스입니다.", false, "reference"),
		_c("upstream_flux_ref_relerr", "상류 기준 플럭스 · 상대 오차", "1", "interval", "직전 표본 이후 구간에서 주입된 추적 입자 수 N의 푸아송 상대 오차 1/√N입니다(N=0이면 빈칸).", false, "reference", "uncertainty"),
		# -- planet surface precipitation (every tracer that hits the planet counts) --
		_c("surface_flux_m2_s", "표면 도달 입자 플럭스 · 구간", "m^-2 s^-1", "interval", "직전 표본 이후 구간에서 행성 표면에 닿은 이온 수를 표면 둘레(2πR, 깊이 1 m)와 구간 길이로 나눈 값입니다.", true, "surface"),
		_c("surface_flux_cum_m2_s", "표면 도달 입자 플럭스 · 누적 평균", "m^-2 s^-1", "cumulative", "기록 시작 후 행성 표면에 닿은 이온 수를 표면 둘레와 경과 시간으로 나눈 누적 평균입니다.", true, "surface"),
		_c("surface_energy_flux_w_m2", "표면 도달 에너지 플럭스 · 구간", "W m^-2", "interval", "직전 표본 이후 구간에서 행성 표면에 닿은 이온의 충돌 운동에너지 합을 표면 둘레와 구간 길이로 나눈 값입니다.", true, "surface"),
		_c("surface_energy_flux_cum_w_m2", "표면 도달 에너지 플럭스 · 누적 평균", "W m^-2", "cumulative", "기록 시작 후 표면에 닿은 이온의 운동에너지 합을 표면 둘레와 경과 시간으로 나눈 누적 평균입니다.", true, "surface"),
		_c("surface_flux_day_m2_s", "표면 입자 플럭스 · 낮 쪽 · 구간", "m^-2 s^-1", "interval", "직전 표본 이후 구간에서 태양 쪽 반구(충돌 위치 x<0)의 표면에 닿은 이온 수를 반원 둘레(πR)와 구간 길이로 나눈 값입니다.", true, "surface"),
		_c("surface_flux_night_m2_s", "표면 입자 플럭스 · 밤 쪽 · 구간", "m^-2 s^-1", "interval", "직전 표본 이후 구간에서 태양 반대쪽 반구(충돌 위치 x≥0)의 표면에 닿은 이온 수를 반원 둘레(πR)와 구간 길이로 나눈 값입니다.", true, "surface"),
		_c("surface_energy_flux_day_w_m2", "표면 에너지 플럭스 · 낮 쪽 · 구간", "W m^-2", "interval", "직전 표본 이후 구간에서 태양 쪽 반구에 닿은 이온의 운동에너지 합을 반원 둘레와 구간 길이로 나눈 값입니다.", true, "surface"),
		_c("surface_energy_flux_night_w_m2", "표면 에너지 플럭스 · 밤 쪽 · 구간", "W m^-2", "interval", "직전 표본 이후 구간에서 태양 반대쪽 반구에 닿은 이온의 운동에너지 합을 반원 둘레와 구간 길이로 나눈 값입니다.", true, "surface"),
		_c("surface_flux_lat_low_m2_s", "표면 입자 플럭스 · 저위도(|위도|<30°) · 구간", "m^-2 s^-1", "interval", "직전 표본 이후 구간에서 |위도|<30°인 띠에 닿은 이온 수를 그 띠의 둘레와 구간 길이로 나눈 값입니다.", true, "surface"),
		_c("surface_flux_lat_mid_m2_s", "표면 입자 플럭스 · 중위도(30°~60°) · 구간", "m^-2 s^-1", "interval", "직전 표본 이후 구간에서 30°≤|위도|<60°인 띠에 닿은 이온 수를 그 띠의 둘레와 구간 길이로 나눈 값입니다.", true, "surface"),
		_c("surface_flux_lat_high_m2_s", "표면 입자 플럭스 · 고위도(|위도|≥60°) · 구간", "m^-2 s^-1", "interval", "직전 표본 이후 구간에서 |위도|≥60°인 띠에 닿은 이온 수를 그 띠의 둘레와 구간 길이로 나눈 값입니다.", true, "surface"),
		_c("surface_mean_energy_ev", "표면 충돌 평균 에너지 · 구간", "eV", "interval", "직전 표본 이후 구간에서 행성 표면에 닿은 이온의 평균 운동에너지(가중 평균)입니다. 충돌이 없으면 빈칸이며, 입자 수를 나타내는 값은 아닙니다.", false, "surface"),
		_c("surface_flux_relerr", "표면 입자 플럭스 · 상대 오차 · 구간", "1", "interval", "직전 표본 이후 구간에서 표면에 닿은 추적 입자 수 N의 푸아송 상대 오차 1/√N입니다(N=0이면 빈칸).", false, "surface", "uncertainty"),
		_c("surface_flux_cum_relerr", "표면 입자 플럭스 · 상대 오차 · 누적", "1", "cumulative", "기록 시작 후 표면에 닿은 추적 입자 수 N의 푸아송 상대 오차 1/√N입니다.", false, "surface", "uncertainty"),
		_c("surface_flux_day_relerr", "낮 쪽 표면 플럭스 · 상대 오차", "1", "interval", "직전 표본 이후 구간에서 태양 쪽 반구에 닿은 추적 입자 수 N의 푸아송 상대 오차 1/√N입니다.", false, "surface", "uncertainty"),
		_c("surface_flux_night_relerr", "밤 쪽 표면 플럭스 · 상대 오차", "1", "interval", "직전 표본 이후 구간에서 태양 반대쪽 반구에 닿은 추적 입자 수 N의 푸아송 상대 오차 1/√N입니다.", false, "surface", "uncertainty"),
		# -- normalised (no paired run needed) --
		_c("inflow_ratio", "유입 비율 · 구간", "1", "interval", "직전 표본 이후 구간에서 행성에 닿은 이온 수를, 같은 구간에 상류 기준 플럭스가 행성 단면(지름 2R)으로 실어 온 이온 수로 나눈 값입니다. 보호가 없으면 약 1이고, 완전히 막히면 0입니다.", true, "ratio"),
		_c("inflow_ratio_cum", "유입 비율 · 누적", "1", "cumulative", "기록 시작 후 행성에 닿은 이온 수를, 같은 기간에 상류 기준 플럭스가 행성 단면으로 실어 온 이온 수로 나눈 누적 유입 비율입니다.", true, "ratio"),
		_c("inflow_ratio_relerr", "유입 비율 · 상대 오차 · 구간", "1", "interval", "행성 충돌 수 N1과 주입 수 N2의 푸아송 오차를 합성한 √(1/N1+1/N2)입니다(N1=0이면 빈칸).", false, "ratio", "uncertainty"),
		_c("inflow_ratio_cum_relerr", "유입 비율 · 상대 오차 · 누적", "1", "cumulative", "기록 시작 후 누적 충돌 수 N1과 누적 주입 수 N2로 계산한 √(1/N1+1/N2)입니다.", false, "ratio", "uncertainty"),
		_c("gate_flux_ratio", "측정면 통과 비율 · 구간", "1", "interval", "직전 표본 이후 구간에서 측정면의 입자 플럭스를 같은 구간의 상류 기준 플럭스로 나눈 값입니다. 1이면 상류와 같은 밀도로 지나간다는 뜻입니다.", true, "ratio"),
		_c("gate_flux_ratio_cum", "측정면 통과 비율 · 누적", "1", "cumulative", "기록 시작 후 측정면의 누적 평균 플럭스를 상류 기준 누적 평균 플럭스로 나눈 값입니다.", true, "ratio"),
		_c("gate_flux_relerr", "측정면 플럭스 · 상대 오차 · 구간", "1", "interval", "직전 표본 이후 구간에서 측정면을 지난 추적 입자 수 N의 푸아송 상대 오차 1/√N입니다(N=0이면 빈칸).", false, "gate", "uncertainty"),
	]
	# -- near-planet zones: density from the particle population at the sample time --
	for i in range(3):
		var letter: String = ZONE_LETTERS[i].to_upper()
		list.append(_c("zone_density_ratio_" + ZONE_LETTERS[i], "근접 영역 %s · 밀도 비" % letter, "1", "state", "표본 시각에 행성 중심에서 영역 %s 반경(기본 %s Rp) 안에 있는 이온 수를 그 면적으로 나눈 밀도를, 상류 태양풍 밀도로 나눈 값입니다." % [letter, str(DEFAULT_ZONES_RP[i])], true, "zone"))
	for i in range(3):
		var letter: String = ZONE_LETTERS[i].to_upper()
		list.append(_c("zone_tracers_" + ZONE_LETTERS[i], "근접 영역 %s · 추적 입자 수" % letter, "1", "state", "표본 시각에 영역 %s 안에 있는 이온 추적 입자의 개수(가중치 없음)입니다." % letter, true, "zone"))
	for i in range(3):
		var letter: String = ZONE_LETTERS[i].to_upper()
		list.append(_c("zone_density_ratio_%s_relerr" % ZONE_LETTERS[i], "근접 영역 %s · 상대 오차" % letter, "1", "state", "영역 %s 안의 추적 입자 수 N의 푸아송 상대 오차 1/√N입니다(N=0이면 빈칸)." % letter, false, "zone", "uncertainty"))
	# -- moving averages of every per-interval channel and of the zone density ratios --
	var smoothed: Array = []
	for item in list:
		if (item.kind == "interval" or item.key.begins_with("zone_density_ratio_")) and item.role != "uncertainty":
			var copy: Dictionary = item.duplicate()
			copy.key = item.key + "_ma"
			copy.label = item.label + " · 이동평균"
			copy.desc = item.desc + " 이 채널은 최근 W개 표본(기록 설정의 '이동평균 창')을 평균한 값입니다."
			copy.role = "smoothed"
			copy.default = copy.key in DEFAULT_CHANNELS
			smoothed.append(copy)
	list.append_array(smoothed)
	return list

static func _build_index() -> Dictionary:
	var index := {}
	for item in CHANNELS: index[item.key] = item
	return index

static func channel(key: String) -> Dictionary:
	return _INDEX.get(key, {})

static func label_of(key: String) -> String:
	var item := channel(key)
	return "%s · %s" % [item.label, item.unit] if not item.is_empty() else key

## Keys of the channels of one group ("gate", "counter", "diagnostic", "reference", "surface", "ratio", "zone"), or all when empty.
static func channel_keys(group: String = "") -> Array:
	var out: Array = []
	for item in CHANNELS:
		if group.is_empty() or item.group == group: out.append(item.key)
	return out

## Moving-average key of a per-interval channel ("" if it has none).
static func smoothed_key(key: String) -> String:
	return key + "_ma" if _INDEX.has(key + "_ma") else ""

## Uncertainty (relative error) channel belonging to a channel ("" if none).
static func uncertainty_key(key: String) -> String:
	var base := key.trim_suffix("_ma")
	for candidate in [base + "_relerr", base.replace("_m2_s", "") + "_relerr", base.replace("_w_m2", "") + "_relerr"]:
		if _INDEX.has(candidate): return candidate
	var table := {"interval_particle_flux_m2_s": "gate_flux_relerr", "inflow_ratio": "inflow_ratio_relerr", "inflow_ratio_cum": "inflow_ratio_cum_relerr", "gate_flux_ratio": "gate_flux_relerr", "surface_flux_cum_m2_s": "surface_flux_cum_relerr", "surface_flux_m2_s": "surface_flux_relerr", "surface_energy_flux_w_m2": "surface_flux_relerr", "upstream_flux_ref_m2_s": "upstream_flux_ref_relerr"}
	for i in range(3): table["zone_density_ratio_" + ZONE_LETTERS[i]] = "zone_density_ratio_%s_relerr" % ZONE_LETTERS[i]
	return table.get(base, "")

func active() -> bool:
	var s := _read_state()
	return s == "warmup" or s == "recording"

func _read_state() -> String:
	_mutex.lock()
	var value := _state
	_mutex.unlock()
	return value

func _write_state(value: String) -> void:
	_mutex.lock()
	_state = value
	_mutex.unlock()

func _read_error() -> String:
	_mutex.lock()
	var value := _error
	_mutex.unlock()
	return value

func _write_error(value: String) -> void:
	_mutex.lock()
	_error = value
	_mutex.unlock()

## Settings that give a readable recording for `config` (a prepared lab configuration):
## {warmup_s, interval_s, smooth_window, upstream_tracers_per_s, ref_tracers_per_window}.
## Warm-up = 1.25 x the transit time of the wind from the injection plane to the planet (rounded up to 10 s);
## interval 5 s; the window averages enough samples for >= ~100 injected tracers (relative error <= 10 %).
static func recommend(c: Dictionary, interval: float = 5.0) -> Dictionary:
	var domain := Config.domain(c)
	var speed: float = maxf(float(c.speed_m_s), 1.0)
	var length: float = domain.xmax - domain.xmin
	var rate: float = float(c.tracers) * speed / maxf(length, 1.0)
	var window: int = clampi(ceili(100.0 / maxf(rate * interval, 1e-9)), 3, 60)
	return {"warmup_s": ceilf(1.25 * (-domain.xmin) / speed / 10.0) * 10.0, "interval_s": interval, "smooth_window": window, "upstream_tracers_per_s": rate, "ref_tracers_per_window": rate * interval * window}

# ---------- start / control ----------

## Validate and arm a recording. Samples are taken at record start and then every
## interval_s; the last one is at floor(duration/interval)*interval.
## options (all optional, unknown keys are an error):
##   smooth_window: int      moving-average window in samples (1 = off), default DEFAULT_SMOOTH_WINDOW
##   gate_fraction: float    0 = keep the configured gate; (0,1] sets the gate half-height to that fraction of the box half-height
##   zones_rp: Array[3]      radii (planet radii, > 1) of the near-planet zones A, B, C
##   schedule: Array         events, see schedule.gd (applied at step boundaries; identical in live and fast mode)
func start(sim: RefCounted, duration: float, interval: float, warmup: float = 0.0, run_fast: bool = false, options: Dictionary = {}) -> String:
	if sim == null or sim.engine == null: return "계산이 준비되지 않았습니다."
	if sim.replay_index >= 0 or sim.busy: return "기록 재생 또는 다른 계산 중에는 기록할 수 없습니다."
	var dt: float = sim.config.dt_s
	if not is_finite(duration) or not is_finite(interval) or not is_finite(warmup) or duration <= 0.0 or warmup < 0.0 or interval <= 0.0: return "기록 시간과 표본 간격은 0보다 커야 하고, 준비 구간은 0 이상이어야 합니다."
	var steps_per_sample: float = interval / dt
	if steps_per_sample < 1.0 - 1e-9 or absf(steps_per_sample - roundf(steps_per_sample)) > 1e-6: return "표본 간격은 계산 단계 dt(%s s)의 정수배여야 합니다." % str(dt)
	if duration < interval - 1e-9: return "기록 시간은 표본 간격 이상이어야 합니다."
	var count := int(floorf(duration / interval + 1e-9))
	if count + 1 > MAX_ROWS: return "표본이 너무 많습니다(최대 %d개). 표본 간격을 늘려 주세요." % MAX_ROWS
	for key in options:
		if not DEFAULT_OPTIONS.has(key): return "알 수 없는 기록 옵션입니다: " + str(key)
	var window: Variant = options.get("smooth_window", DEFAULT_SMOOTH_WINDOW)
	if not (window is int or window is float) or float(window) != floorf(float(window)) or int(window) < 1 or int(window) > MAX_SMOOTH_WINDOW: return "이동평균 창은 1~%d 사이의 정수여야 합니다." % MAX_SMOOTH_WINDOW
	var fraction: Variant = options.get("gate_fraction", DEFAULT_GATE_FRACTION)
	if not (fraction is int or fraction is float) or not is_finite(float(fraction)) or float(fraction) < 0.0 or float(fraction) > 1.0: return "측정면 높이 비율은 0~1 사이여야 합니다."
	var zones: Variant = options.get("zones_rp", DEFAULT_ZONES_RP)
	if not zones is Array or zones.size() != 3: return "근접 영역 반경은 숫자 3개로 지정해야 합니다."
	for z in zones:
		if not (z is int or z is float) or not is_finite(float(z)) or float(z) <= 1.0 or float(z) > 1000.0: return "근접 영역 반경은 1 Rp보다 크고 1000 Rp 이하여야 합니다."
	var planned: Dictionary = Schedule.normalize(options.get("schedule", []) as Array, dt, float(count) * interval)
	if planned.has("error"): return str(planned.error)
	# Everything is valid: from here on the recorder takes over.
	_mutex.lock()
	rows = []
	events = []
	schedule = planned.events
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
	_smooth_window = int(window)
	_zones_rp = []
	for z in zones: _zones_rp.append(float(z))
	_ma_history = {}
	_sched_cursor = 0
	if float(fraction) > 0.0: _apply_gate(sim, float(fraction))
	settings = {"smooth_window": _smooth_window, "gate_fraction": float(fraction), "zones_rp": _zones_rp.duplicate()}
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

## Sets the gate half-height to `fraction` x the box half-height and syncs the engine.
static func _apply_gate(sim: RefCounted, fraction: float) -> void:
	var height_r: float = sim.engine.fields.domain().height / sim.config.radius_m
	sim.config.measurement_halfheight_r = clampf(fraction * height_r, 0.01, height_r)
	sim._sync_engine_config()

func cancel() -> void:
	cancel_requested = true

## Ends an active recording in the error state (used when the worker died). Rows are kept.
func abort(message: String) -> void:
	if active(): _finish("error", message)

func progress() -> float:
	var s := _read_state()
	if s == "done": return 1.0
	if s == "recording": return clampf(float(row_count() - 1) / float(maxi(sample_count - 1, 1)), 0.0, 1.0)
	return 0.0

## One consistent, thread-safe view for the UI: {state, error, rows, sample_count, progress, wall_s, events}.
func status() -> Dictionary:
	_mutex.lock()
	var out := {"state": _state, "error": _error, "rows": rows.size(), "sample_count": sample_count, "wall_s": wall_s, "events": events.size()}
	_mutex.unlock()
	out["progress"] = 1.0 if out.state == "done" else (clampf(float(out.rows - 1) / float(maxi(out.sample_count - 1, 1)), 0.0, 1.0) if out.state == "recording" else 0.0)
	return out

func row_count() -> int:
	_mutex.lock()
	var n := rows.size()
	_mutex.unlock()
	return n

## Thread-safe copy of the rows from `from` on (a worker may be appending). Rows themselves are
## never modified after they were appended, so the dictionaries can be shared.
func rows_since(from: int = 0) -> Array:
	_mutex.lock()
	var part: Array = rows.slice(from)
	_mutex.unlock()
	return part

## At most `max_points` rows (always the first and the last), evenly strided, for charts of long recordings.
func rows_decimated(max_points: int = 1500) -> Array:
	var wanted := maxi(max_points, 2)
	_mutex.lock()
	var n := rows.size()
	var out: Array = []
	if n <= wanted:
		out = rows.slice(0)
	else:
		var stride := float(n - 1) / float(wanted - 1)
		for i in range(wanted): out.append(rows[mini(int(roundf(float(i) * stride)), n - 1)])
	_mutex.unlock()
	return out

func last_row() -> Dictionary:
	_mutex.lock()
	var row: Dictionary = rows.back() if not rows.is_empty() else {}
	_mutex.unlock()
	return row

func events_copy() -> Array:
	_mutex.lock()
	var part: Array = events.duplicate(true)
	_mutex.unlock()
	return part

## The schedule with its progress: items {elapsed_s (requested), actual_s, step, set, applied, changed[, applied_time_s]}.
func schedule_copy() -> Array:
	_mutex.lock()
	var part: Array = schedule.duplicate(true)
	_mutex.unlock()
	return part

# ---------- sampling ----------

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
	_previous_eff = maxf(engine.time_s - engine.measurement_epoch_s, 0.0)
	_prev_snap = _surface_snapshot(engine)
	state = "recording"
	_apply_due(sim) # events at t = 0 act before the first sample
	if state == "recording": _append_row(sim)

static func _normalization(engine: RefCounted) -> float:
	return engine.measurement_area(engine.time_s) * maxf(engine.time_s - engine.measurement_epoch_s, 0.0)

static func _cumulative(engine: RefCounted) -> Dictionary:
	return {"number_crossed": engine.measured_number, "energy_crossed_j": engine.measured_energy_j, "crossing_tracers": engine.measured_tracers, "impacts": engine.impacts, "satellite_impacts": engine.satellite_impacts, "injected_tracers": engine.injected_tracers, "expired_tracers": engine.expired_tracers}

static func _surface_snapshot(engine: RefCounted) -> Dictionary:
	return {"w_inj": engine.injected_weight, "n_inj": float(engine.injected_tracers), "surf": engine.surface_stats.duplicate(), "lat": engine.latitude_number.duplicate(), "gate_n": engine.measured_number, "gate_tr": float(engine.measured_tracers)}

static func _rel(n: float) -> float:
	return 1.0 / sqrt(n) if n >= 1.0 else NAN

static func _div(a: float, b: float) -> float:
	return a / b if b > 0.0 else NAN

func _append_row(sim: RefCounted) -> void:
	var engine: RefCounted = sim.engine
	var t: Dictionary = engine.telemetry()
	var now := _cumulative(engine)
	var norm := _normalization(engine)
	var row := {"time_s": engine.time_s, "elapsed_s": engine.time_s - start_time_s, "shield_on": sim.config.shield_on}
	var d_norm: float = norm - _previous_norm
	var first: bool = _k == 0
	for key in LEGACY_KEYS:
		var value: float = NAN
		if key in TELEMETRY_KEYS:
			value = float(t[key])
		elif now.has(key):
			value = float(now[key])
		elif key == "interval_particle_flux_m2_s":
			value = float(now.number_crossed - _previous.number_crossed) / d_norm if d_norm > 0.0 and not first else NAN
		elif key == "interval_energy_flux_w_m2":
			value = float(now.energy_crossed_j - _previous.energy_crossed_j) / d_norm if d_norm > 0.0 and not first else NAN
		else:
			for base in DIFFERENCES:
				if DIFFERENCES[base] == key: value = 0.0 if first else float(now[base] - _previous[base])
		if _base.has(key): value -= _base[key]
		row[key] = value
	var snap := _surface_snapshot(engine)
	var eff: float = maxf(engine.time_s - engine.measurement_epoch_s, 0.0)
	_new_channels(row, engine, t, snap, eff - _previous_eff, eff, first)
	_smooth_row(row)
	for item in CHANNELS:
		if not row.has(item.key): row[item.key] = NAN
	_previous = now
	_previous_norm = norm
	_previous_eff = eff
	_prev_snap = snap
	_mutex.lock()
	rows.append(row)
	_mutex.unlock()

## Precipitation, reference, ratio and zone channels (see the CHANNELS table for definitions).
func _new_channels(row: Dictionary, engine: RefCounted, t: Dictionary, snap: Dictionary, d_eff: float, eff: float, first: bool) -> void:
	var radius: float = engine.config.radius_m
	var half_height: float = engine.fields.domain().height
	var up_area: float = 2.0 * half_height
	var around: float = TAU * radius
	var half: float = PI * radius
	var live: bool = d_eff > 0.0 and not first
	var species_scale: float = 2.0 if engine.config.species == "Both" else 1.0
	var prev: Dictionary = _prev_snap
	var d_w_inj: float = snap.w_inj - prev.w_inj
	var d_n_inj: float = (snap.n_inj - prev.n_inj) / species_scale
	var n_inj_cum: float = snap.n_inj / species_scale
	row["upstream_flux_ref_m2_s"] = d_w_inj / (up_area * d_eff) if live else NAN
	row["upstream_flux_ref_cum_m2_s"] = snap.w_inj / (up_area * eff) if eff > 0.0 else NAN
	row["upstream_flux_ref_relerr"] = _rel(d_n_inj) if live else NAN
	var s: PackedFloat64Array = snap.surf
	var p: PackedFloat64Array = prev.surf
	var d_num_day: float = s[0] - p[0]
	var d_num_night: float = s[1] - p[1]
	var d_en_day: float = s[2] - p[2]
	var d_en_night: float = s[3] - p[3]
	var d_cnt_day: float = s[4] - p[4]
	var d_cnt_night: float = s[5] - p[5]
	var d_w: float = d_num_day + d_num_night
	var d_e: float = d_en_day + d_en_night
	var d_cnt: float = d_cnt_day + d_cnt_night
	var cum_w: float = s[0] + s[1]
	var cum_cnt: float = s[4] + s[5]
	row["surface_flux_m2_s"] = d_w / (around * d_eff) if live else NAN
	row["surface_flux_cum_m2_s"] = cum_w / (around * eff) if eff > 0.0 else NAN
	row["surface_energy_flux_w_m2"] = d_e / (around * d_eff) if live else NAN
	row["surface_energy_flux_cum_w_m2"] = (s[2] + s[3]) / (around * eff) if eff > 0.0 else NAN
	row["surface_flux_day_m2_s"] = d_num_day / (half * d_eff) if live else NAN
	row["surface_flux_night_m2_s"] = d_num_night / (half * d_eff) if live else NAN
	row["surface_energy_flux_day_w_m2"] = d_en_day / (half * d_eff) if live else NAN
	row["surface_energy_flux_night_w_m2"] = d_en_night / (half * d_eff) if live else NAN
	for band in LAT_BANDS:
		var weight := 0.0
		for bin_index in LAT_BANDS[band]: weight += snap.lat[bin_index] - prev.lat[bin_index]
		# Each 10-degree bin of one hemisphere covers a dayside and a nightside arc: 2 R dphi.
		var band_area: float = 2.0 * radius * deg_to_rad(10.0) * float(LAT_BANDS[band].size())
		row["surface_flux_lat_%s_m2_s" % band] = weight / (band_area * d_eff) if live else NAN
	row["surface_mean_energy_ev"] = d_e / d_w / EM.QE if d_w > 0.0 else NAN
	row["surface_flux_relerr"] = _rel(d_cnt) if live else NAN
	row["surface_flux_cum_relerr"] = _rel(cum_cnt)
	row["surface_flux_day_relerr"] = _rel(d_cnt_day) if live else NAN
	row["surface_flux_night_relerr"] = _rel(d_cnt_night) if live else NAN
	# Ratios against the upstream reference measured in the same window.
	row["inflow_ratio"] = (d_w * half_height) / (d_w_inj * radius) if live and d_w_inj > 0.0 else NAN
	row["inflow_ratio_cum"] = (cum_w * half_height) / (snap.w_inj * radius) if snap.w_inj > 0.0 else NAN
	row["inflow_ratio_relerr"] = sqrt(1.0 / d_cnt + 1.0 / d_n_inj) if live and d_cnt >= 1.0 and d_n_inj >= 1.0 else NAN
	row["inflow_ratio_cum_relerr"] = sqrt(1.0 / cum_cnt + 1.0 / n_inj_cum) if cum_cnt >= 1.0 and n_inj_cum >= 1.0 else NAN
	var gate_half: float = engine.config.measurement_halfheight_r * radius
	row["gate_flux_ratio"] = (snap.gate_n - prev.gate_n) * half_height / (d_w_inj * gate_half) if live and d_w_inj > 0.0 else NAN
	row["gate_flux_ratio_cum"] = snap.gate_n * half_height / (snap.w_inj * gate_half) if snap.w_inj > 0.0 else NAN
	row["gate_flux_relerr"] = _rel(snap.gate_tr - prev.gate_tr) if live else NAN
	# Zones: instantaneous weighted density of the ions inside r < zone radius, relative to the wind density.
	var radii := PackedFloat64Array()
	for z in _zones_rp: radii.append(float(z) * radius)
	var zone: PackedFloat64Array = engine.zone_stats(radii)
	var n0: float = float(t.density_m3)
	for i in range(3):
		var area: float = PI * (radii[i] * radii[i] - radius * radius)
		row["zone_density_ratio_" + ZONE_LETTERS[i]] = zone[2 * i] / area / n0 if n0 > 0.0 and area > 0.0 else NAN
		row["zone_tracers_" + ZONE_LETTERS[i]] = zone[2 * i + 1]
		row["zone_density_ratio_%s_relerr" % ZONE_LETTERS[i]] = _rel(zone[2 * i + 1])

## Trailing moving average (window = _smooth_window samples incl. the current one) of every per-interval channel.
func _smooth_row(row: Dictionary) -> void:
	for item in CHANNELS:
		if item.role != "smoothed": continue
		var base: String = item.key.trim_suffix("_ma")
		var history: Array = _ma_history.get(base, [])
		history.append(float(row[base]))
		if history.size() > _smooth_window: history.pop_front()
		_ma_history[base] = history
		var total := 0.0
		var valid := 0
		for v in history:
			if is_finite(v):
				total += v
				valid += 1
		row[item.key] = total / float(valid) if valid > 0 else NAN

## Trailing moving average of `values` (NaN/inf are skipped, the window grows from 1 to `window` at the start);
## NaN where the window has no finite value.
static func moving_average(values: Array, window: int) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.resize(values.size())
	var w := maxi(window, 1)
	for i in range(values.size()):
		var total := 0.0
		var valid := 0
		for j in range(maxi(i - w + 1, 0), i + 1):
			var v: float = float(values[j])
			if is_finite(v):
				total += v
				valid += 1
		out[i] = total / float(valid) if valid > 0 else NAN
	return out

## (Re)computes every `<interval channel>_ma` column of `row_list` in place with the given window
## (for loaded recordings and ensembles, or to change the window after the fact).
static func add_smoothing(row_list: Array, window: int) -> void:
	for item in CHANNELS:
		if item.role != "smoothed": continue
		var base: String = item.key.trim_suffix("_ma")
		var values: Array = []
		for row in row_list: values.append(float(row.get(base, NAN)))
		var averaged := moving_average(values, window)
		for i in range(row_list.size()): row_list[i][item.key] = averaged[i]

func _sync_events(sim: RefCounted) -> void:
	while _event_cursor < sim.live_events.size():
		var source: Dictionary = sim.live_events[_event_cursor]
		_event_cursor += 1
		if state != "recording": continue
		var item := {"time_s": source.time_s, "elapsed_s": source.time_s - start_time_s, "step_index": source.step_index, "shield_on": source.get("shield_on", sim.config.shield_on), "kind": "parameter" if source.has("patch") else "shield", "source": "manual"}
		_mutex.lock()
		events.append(item)
		_mutex.unlock()

## Applies every scheduled event that is due at the current step boundary (time >= start + step x dt).
func _apply_due(sim: RefCounted) -> void:
	while _read_state() == "recording" and _sched_cursor < schedule.size():
		var item: Dictionary = schedule[_sched_cursor]
		if sim.engine.time_s < start_time_s + float(item.step) * dt_s - dt_s * 1e-6: return
		_sync_events(sim) # manual toggles that happened before keep their order
		_sched_cursor += 1
		var changed := false
		for key in item.set:
			if key == "shield_on":
				var failure: String = sim.set_shield(bool(item.set[key]), true)
				if not failure.is_empty():
					_finish("error", failure)
					return
				if sim.live_events.size() > _event_cursor:
					var source: Dictionary = sim.live_events[_event_cursor]
					_event_cursor = sim.live_events.size()
					changed = true
					_mutex.lock()
					events.append({"time_s": source.time_s, "elapsed_s": source.time_s - start_time_s, "step_index": source.step_index, "shield_on": source.shield_on, "kind": "shield", "source": "schedule", "requested_s": item.elapsed_s})
					_mutex.unlock()
		_mutex.lock()
		item["applied"] = true
		item["changed"] = changed
		item["applied_time_s"] = sim.engine.time_s - start_time_s
		_mutex.unlock()

func _finish(new_state: String, message: String = "") -> void:
	_mutex.lock()
	_state = new_state
	_error = message
	wall_s = float(Time.get_ticks_usec() - _wall_start_us) / 1e6
	_mutex.unlock()

## Advance the simulation until the budget is spent, `limit_time_s` would be
## exceeded or the recording ends. `batch` enables the native multi-step path.
## A failed step or batch ends the recording in the "error" state (message in `error`); rows stay.
func advance(sim: RefCounted, budget_us: int = 40000, batch: bool = false, limit_time_s: float = INF) -> void:
	var started := Time.get_ticks_usec()
	var engine: RefCounted = sim.engine
	while active():
		if cancel_requested:
			_finish("cancelled")
			return
		if Time.get_ticks_usec() - started >= budget_us: return
		_sync_events(sim)
		_apply_due(sim)
		if not active(): return
		var target: float = _warm_end if state == "warmup" else start_time_s + float(_k + 1) * interval_s
		var stop: float = target
		if state == "recording" and _sched_cursor < schedule.size():
			stop = minf(stop, start_time_s + float(schedule[_sched_cursor].step) * dt_s)
		if sim.in_transit():
			if engine.time_s >= limit_time_s - 1e-9: return
			if sim.advance_transit(minf(minf(stop, limit_time_s), sim.next_source_event())):
				_after_advance(sim, target)
				continue
		if engine.time_s + dt_s > limit_time_s + 1e-9: return
		var need: int = maxi(int(ceil((stop - engine.time_s) / dt_s - 1e-6)), 1)
		var batched := false
		if batch and batch_available and need >= 2 and not sim.config.get("storm_enabled", false):
			var result: Dictionary = sim.step_batch(mini(need, 64))
			if result.has("error"):
				_finish("error", str(result.error))
				return
			if result.get("fallback", false): batch_available = false
			else: batched = true
		if not batched and not sim.step():
			_finish("error", sim.last_error if not sim.last_error.is_empty() else "계산 단계에서 오류가 발생했습니다.")
			return
		_after_advance(sim, target)

## Take the sample that is due at the current time, if any; then apply scheduled events that are due.
func _after_advance(sim: RefCounted, target: float) -> void:
	var engine: RefCounted = sim.engine
	if engine.time_s >= target - dt_s * 1e-6:
		if state == "warmup":
			_begin(sim)
			return
		_k += 1
		_sync_events(sim)
		_append_row(sim)
		if _k >= sample_count - 1:
			engine.flush_batch_particles()
			_finish("done")
			return
	_apply_due(sim)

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

## Like series_for for an ensemble: y = mean, lo/hi = mean -/+ std (the chart draws the band). `std_rows` is the
## ensemble's std_rows array (same length as `mean_rows`).
static func band_series_for(key: String, mean_rows: Array, std_rows: Array, color: Color, max_points: int = 1500) -> Array:
	var points: Array = []
	var stride: int = maxi(ceili(float(mean_rows.size()) / float(max_points)), 1)
	var indices: Array = range(0, mean_rows.size(), stride)
	if stride > 1 and not mean_rows.is_empty() and (mean_rows.size() - 1) % stride != 0: indices.append(mean_rows.size() - 1)
	for i in indices:
		var m: float = float(mean_rows[i].get(key, NAN))
		var sd: float = float(std_rows[i].get(key, NAN)) if i < std_rows.size() else NAN
		var point := {"x": mean_rows[i].elapsed_s, "y": m}
		if is_finite(m) and is_finite(sd):
			point["lo"] = m - sd
			point["hi"] = m + sd
		points.append(point)
	return [{"name": label_of(key), "color": color, "points": points}]

static func event_markers(event_list: Array) -> Array:
	var marks: Array = []
	for item in event_list:
		var on: bool = item.get("shield_on", true)
		marks.append({"axis": 0, "value": item.elapsed_s, "label": "위성 ON" if on else "위성 OFF", "color": Color("6fdc9a") if on else Color("f08d86")})
	return marks

## Series for the comparison: the current recording (if it has rows) plus every
## loaded recording {name, rows, events, color}. Without loaded recordings this is
## the plain single series in `base_color`. A loaded ensemble (it has std_rows) is drawn with its band.
static func compare_series(key: String, current_rows: Array, loaded: Array, base_color: Color, max_points: int = 1500) -> Array:
	if loaded.is_empty(): return series_for(key, current_rows, base_color, max_points)
	var all: Array = []
	if not current_rows.is_empty():
		var current: Array = series_for(key, current_rows, CURRENT_COLOR, max_points)
		current[0].name = "현재 기록"
		all.append(current[0])
	for item in loaded:
		var one: Array = band_series_for(key, item.rows, item.std_rows, item.color, max_points) if item.get("std_rows") is Array and not item.std_rows.is_empty() else series_for(key, item.rows, item.color, max_points)
		one[0].name = item.name
		all.append(one[0])
	return all

## Satellite on/off markers: the current recording in green/red, loaded ones in their own colour.
static func compare_markers(event_list: Array, loaded: Array) -> Array:
	var marks: Array = event_markers(event_list)
	for item in loaded:
		for event in item.events:
			var on: bool = event.get("shield_on", true)
			marks.append({"axis": 0, "value": event.elapsed_s, "label": "ON" if on else "OFF", "color": item.color})
	return marks

## One chart per selected channel (units differ), stacked in the UI and in the PNG.
static func make_chart(key: String, row_list: Array, event_list: Array, color: Color, loaded: Array = []) -> Control:
	var chart: Control = Chart.new()
	chart.x_title = "기록 경과 시간 · s"
	chart.y_title = label_of(key)
	chart.set_data(compare_series(key, row_list, loaded, color), compare_markers(event_list, loaded))
	return chart

func charts_for(keys: Array, loaded: Array = []) -> Array:
	var all_rows := rows_decimated(3000)
	var all_events := events_copy()
	var charts: Array = []
	for i in range(keys.size()): charts.append(make_chart(keys[i], all_rows, all_events, COLORS[i % COLORS.size()], loaded))
	return charts

# ---------- export ----------

## Columns every export starts with (they are not channels of the table).
const META_COLUMNS := [
	{"key": "time_s", "label": "태양 방출 기준 시각", "unit": "s", "kind": "state", "desc": "입자가 태양에서 방출되는 시점을 0으로 하여 잰 시뮬레이션 시각입니다."},
	{"key": "elapsed_s", "label": "기록 경과 시간", "unit": "s", "kind": "state", "desc": "기록을 시작한 뒤 지난 시간입니다."},
	{"key": "shield_on", "label": "위성 ON(1)/OFF(0)", "unit": "1", "kind": "state", "desc": "표본 시각에 방패 위성이 켜져 있으면 1, 꺼져 있으면 0입니다."},
]
const META_KEYS := ["time_s", "elapsed_s", "shield_on"]

static func header_cell(item: Dictionary) -> String:
	return "%s [%s]" % [item.key, item.unit]

## Non-finite numbers (NaN, +-inf) are an empty cell in CSV and null in JSON, everywhere.
static func _cell(value: Variant) -> String:
	if value is bool: return "1" if value else "0"
	if value is float: return str(value) if is_finite(value) else ""
	return str(value)

## Channels of an export of a selection: the selected channels plus their relative-error companions, in table order.
## An empty selection gives the default channels.
static func export_keys(selected: Array) -> Array:
	var wanted := {}
	for key in (selected if not selected.is_empty() else DEFAULT_CHANNELS):
		if not _INDEX.has(key): continue
		wanted[key] = true
		var companion := uncertainty_key(str(key))
		if not companion.is_empty(): wanted[companion] = true
	var out: Array = []
	for item in CHANNELS:
		if wanted.has(item.key): out.append(item.key)
	return out

## Channel keys of the exported columns: every channel for an empty `options.keys`, else export_keys of it.
static func export_columns(options: Dictionary = {}) -> Array:
	var keys: Array = options.get("keys", [])
	return export_keys(keys) if not keys.is_empty() else channel_keys()

## Channels the result summary of an export covers (options.summary, else the selected channels, else the defaults).
static func summary_keys(options: Dictionary = {}) -> Array:
	var keys: Array = options.get("summary", options.get("keys", []))
	var out: Array = []
	for key in (keys if not keys.is_empty() else DEFAULT_CHANNELS):
		if _INDEX.has(key) and _INDEX[key].role != "uncertainty" and not key in out: out.append(key)
	return out

## Rows reduced to the time columns and `keys`.
static func filter_rows(row_list: Array, keys: Array) -> Array:
	var out: Array = []
	for row in row_list:
		var slim := {}
		for key in META_KEYS: slim[key] = row.get(key, NAN)
		for key in keys: slim[key] = row.get(key, NAN)
		out.append(slim)
	return out

static func _one_line(text: String) -> String:
	return text.replace("\r", " ").replace("\n", " ").replace("\"", "'")

## The '#' lines that start a CSV: what the file is, one line per column (key, name, unit, kind, description) and the
## result summary. `std_columns`: every channel also has a `<key>_std` column (ensemble files).
## Loaders skip every line that starts with '#'.
static func csv_header_block(columns: Array, summary: Array, info: String, std_columns: bool = false, title: String = "기록") -> PackedStringArray:
	var out := PackedStringArray()
	out.append("# 태양풍 방패 위성 실험실 · %s 파일 (%s v%d.%d, 앱 %s)" % [title, SCHEMA, SCHEMA_VERSION, SCHEMA_MINOR, IO.VERSION])
	if not info.is_empty(): out.append("# " + _one_line(info))
	out.append("# '#'으로 시작하는 줄은 설명입니다. 데이터는 '%s'로 시작하는 머리글 줄 아래에 있습니다. 빈칸은 값이 없다는 뜻입니다." % META_KEYS[0])
	out.append("# [열 설명] 열 이름 | 이름 | 단위 | 종류 | 설명")
	var kind_text := {"cumulative": "누적", "interval": "구간", "state": "순간값"}
	for item in META_COLUMNS: out.append("# %s | %s | %s | %s | %s" % [item.key, item.label, item.unit, kind_text[item.kind], _one_line(item.desc)])
	for key in columns:
		var item: Dictionary = _INDEX.get(key, {})
		if item.is_empty(): continue
		out.append("# %s | %s | %s | %s | %s" % [item.key, _one_line(item.label), item.unit, kind_text.get(item.kind, item.kind), _one_line(item.desc)])
		if std_columns: out.append("# %s_std | %s · 반복 실행 간 표준편차 | %s | %s | 같은 설정에서 seed만 바꿔 반복 실행한 결과들 사이의 표본 표준편차입니다." % [item.key, _one_line(item.label), item.unit, kind_text.get(item.kind, item.kind)])
	if not summary.is_empty():
		out.append("# [결과 요약] 채널 | 값(누적은 마지막 값, 그 외는 기록 구간 평균) | 표준편차 | 상대 불확도(도달 없음은 95 % 상한 '< 값') | 근거 추적 입자 수 | 판정 | 제안")
		for line in ResultSummary.lines(summary): out.append("# " + _one_line(line))
	return out

func metadata(options: Dictionary = {}) -> Dictionary:
	var columns := export_columns(options)
	var meta_channels: Array = META_COLUMNS.duplicate(true)
	for key in columns: meta_channels.append(_INDEX[key])
	var snapshot := status()
	var summary := ResultSummary.summarize(rows_since(0), summary_keys(options))
	return {"schema": SCHEMA, "version": SCHEMA_VERSION, "minor": SCHEMA_MINOR, "app_version": IO.VERSION, "godot": Engine.get_version_info().string,
		"model": "prescribed-field-2D3V-nonrelativistic", "state": snapshot.state, "error": snapshot.error, "seed": config.get("seed", 0), "backend": backend, "fast_mode": fast,
		"dt_s": dt_s, "duration_s": duration_s, "interval_s": interval_s, "warmup_s": warmup_s, "record_start_time_s": start_time_s, "wall_s": snapshot.wall_s,
		"config": config, "settings": settings, "schedule": Schedule.to_json(schedule_copy()), "channels": meta_channels, "exported_channels": "all" if columns.size() == CHANNELS.size() else "selected",
		"summary": ResultSummary.to_json(summary), "events": events_copy(), "sample_count": snapshot.rows,
		"note": "single-engine test-particle run; satellite switched by manual or scheduled events; cumulative channels count from record start; precipitation = planet-surface impacts of the ion tracers"}

## One line about the recording for file headers.
func info_line() -> String:
	var first: Dictionary = rows_since(0)[0] if row_count() > 0 else {}
	return "기록 %s s · 표본 간격 %s s · 준비 구간 %s s · 표본 %d개 · 위성 %s" % [Format.number(duration_s, 4), Format.number(interval_s, 4), Format.number(warmup_s, 4), row_count(), "켜짐으로 시작" if bool(first.get("shield_on", true)) else "꺼짐으로 시작"]

func _csv_text(options: Dictionary = {}) -> String:
	var columns := export_columns(options)
	var all_rows := rows_since(0)
	var head := PackedStringArray(["time_s [s]", "elapsed_s [s]", "shield_on [1]"])
	for key in columns: head.append(header_cell(_INDEX[key]))
	var lines := csv_header_block(columns, ResultSummary.summarize(all_rows, summary_keys(options)), info_line())
	lines.append(",".join(head))
	for row in all_rows:
		var cells := PackedStringArray([_cell(row.time_s), _cell(row.elapsed_s), _cell(row.shield_on)])
		for key in columns: cells.append(_cell(row.get(key, NAN)))
		lines.append(",".join(cells))
	return "\n".join(lines) + "\n"

## Atomic exports: {path, bytes} or {error}. A failed export leaves no partial file and keeps the old file.
## options: see the class comment (keys, summary). Without options every channel is written.
func export_csv(path: String, options: Dictionary = {}) -> Dictionary:
	if row_count() == 0: return {"error": "내보낼 기록이 없습니다."}
	return SafeIO.write_text(path, _csv_text(options))

func export_json(path: String, options: Dictionary = {}) -> Dictionary:
	if row_count() == 0: return {"error": "내보낼 기록이 없습니다."}
	var data := metadata(options)
	var columns := export_columns(options)
	data["rows"] = rows_since(0) if columns.size() == CHANNELS.size() else filter_rows(rows_since(0), columns)
	return SafeIO.write_text(path, JSON.stringify(IO.clean_json(data), "", false, true))

func export_png(path: String, keys: Array = DEFAULT_CHANNELS, loaded: Array = []) -> Dictionary:
	# An empty recording still renders (empty charts, or only the loaded recordings), as before.
	return SafeIO.write_with(path, func(temp: String) -> String:
		var charts := charts_for(keys, loaded)
		var failure := GraphExport.save_png_stack(charts, temp)
		for chart in charts: chart.free()
		return failure)

## String-returning forms ("" = success), kept for the UI.
func save_csv(path: String, options: Dictionary = {}) -> String:
	return str(export_csv(path, options).get("error", ""))

func save_json(path: String, options: Dictionary = {}) -> String:
	return str(export_json(path, options).get("error", ""))

func save_png(path: String, keys: Array = DEFAULT_CHANNELS, loaded: Array = []) -> String:
	return str(export_png(path, keys, loaded).get("error", ""))

## Writes <prefix>-<stamp>.csv/.json/.png into the app export directory.
## CSV and JSON hold the current recording only (the channels of `options`); the PNG also shows `loaded` recordings.
## On failure: {error, written: [paths already complete]}.
func export_all(keys: Array = DEFAULT_CHANNELS, prefix: String = "record", loaded: Array = [], options: Dictionary = {}) -> Dictionary:
	if row_count() == 0: return {"error": "내보낼 기록이 없습니다.", "written": []}
	var base := IO.directory().path_join(prefix + "-" + IO.stamp())
	var written: Array = []
	for step in [["csv", export_csv(base + ".csv", options)], ["json", export_json(base + ".json", options)]]:
		if step[1].has("error"): return {"error": step[1].error, "written": written}
		written.append(step[1].path)
	var png := export_png(base + ".png", keys, loaded)
	if png.has("error"): return {"error": png.error, "written": written}
	return {"csv": base + ".csv", "json": base + ".json", "png": base + ".png"}

## Parses a CSV written by save_csv: {keys, units, rows: [ {key: value or NAN} ], comments: [the '#' lines without the mark]}.
## Lines that start with '#' (the description block) are skipped; files without them (older exports) read the same way.
static func read_csv(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return {"error": "파일을 읽을 수 없습니다: " + path}
	var comments: Array = []
	var position := file.get_position()
	while not file.eof_reached():
		var line := file.get_line()
		if not line.begins_with("#"):
			file.seek(position)
			break
		comments.append(line.trim_prefix("#").strip_edges())
		position = file.get_position()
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
	return {"keys": keys, "units": units, "rows": parsed, "comments": comments}

# ---------- loading exported recordings ----------

static func _number(value: Variant) -> float:
	return float(value) if (value is float or value is int) else NAN

static func _parse_rows(raw_rows: Array, keys: Array) -> Array:
	var parsed: Array = []
	for raw in raw_rows:
		if not raw is Dictionary:
			parsed.append(null)
			continue
		var row := {}
		for key in keys:
			var value: Variant = raw.get(key)
			row[key] = value if value is bool else _number(value)
		parsed.append(row)
	return parsed

## Reads and validates a JSON written by save_json (a recording) or by Ensemble.save_json (an ensemble). Returns
## {error} (Korean message) or {name, path, kind ("recording"|"ensemble"), state, duration_s, interval_s, dt_s, warmup_s,
## sample_count, config, settings, schedule, channels, rows, events, start_shield_on, minor}.
## For an ensemble `rows` are the per-sample MEANS (so it compares like a recording) and the result adds
## std_rows, sem_rows, min_rows, max_rows (same length, same keys), n_runs and seeds.
## null/NaN cells become NAN (gaps in the charts); rows without a finite elapsed_s are dropped. Any "minor" of version 1 loads.
static func load_json(path: String) -> Dictionary:
	var file_name := path.get_file()
	if not FileAccess.file_exists(path): return {"error": "%s: 파일을 열 수 없습니다." % file_name}
	# Not IO.read_json: a recording's own metadata has an "error" key.
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK or not parser.data is Dictionary: return {"error": "%s: JSON 형식이 올바르지 않습니다. (%s)" % [file_name, parser.get_error_message()]}
	var data: Dictionary = parser.data
	var schema := str(data.get("schema", ""))
	var is_ensemble: bool = schema == ENSEMBLE_SCHEMA
	if schema != SCHEMA and not is_ensemble: return {"error": "%s: 기록 파일이 아닙니다. (필요한 schema 값: %s)" % [file_name, SCHEMA]}
	var version: Variant = data.get("version")
	if not (version is float or version is int) or int(version) != SCHEMA_VERSION: return {"error": "%s: 지원하지 않는 기록 버전입니다(파일: %s, 지원: %d)." % [file_name, str(version), SCHEMA_VERSION]}
	var meta_channels: Variant = data.get("channels")
	if not meta_channels is Array or meta_channels.is_empty(): return {"error": "%s: 채널 목록(channels)이 없습니다." % file_name}
	var keys: Array = []
	for item in meta_channels:
		if not item is Dictionary or not item.get("key") is String: return {"error": "%s: 채널 목록의 형식이 올바르지 않습니다." % file_name}
		keys.append(item.key)
	if not "elapsed_s" in keys: return {"error": "%s: 채널 목록에 elapsed_s(기록 경과 시간)가 없습니다." % file_name}
	var known := 0
	for item in CHANNELS: if item.key in keys: known += 1
	if known == 0: return {"error": "%s: 알려진 측정 채널이 하나도 없습니다." % file_name}
	var raw_rows: Variant = data.get("rows")
	if not raw_rows is Array: return {"error": "%s: 표본(rows)이 없습니다." % file_name}
	var all_rows := _parse_rows(raw_rows, keys)
	var keep: Array = []
	var parsed: Array = []
	for i in range(all_rows.size()):
		if all_rows[i] != null and is_finite(all_rows[i].elapsed_s):
			keep.append(i)
			parsed.append(all_rows[i])
	if parsed.is_empty(): return {"error": "%s: 사용할 수 있는 표본이 없습니다." % file_name}
	var parsed_events: Array = []
	var raw_events: Variant = data.get("events", [])
	if raw_events is Array:
		for raw in raw_events:
			if not raw is Dictionary or not is_finite(_number(raw.get("elapsed_s"))): continue
			parsed_events.append({"elapsed_s": float(raw.elapsed_s), "shield_on": bool(raw.get("shield_on", true)), "kind": str(raw.get("kind", "shield")), "source": str(raw.get("source", "manual"))})
	var start_on: bool = parsed[0].get("shield_on", true) if parsed[0].get("shield_on") is bool else true
	if parsed[0].get("shield_on") is float: start_on = parsed[0].shield_on >= 0.5
	var config_value: Variant = data.get("config", {})
	var out := {"name": path.get_file().get_basename(), "path": path, "kind": "ensemble" if is_ensemble else "recording", "state": str(data.get("state", "")), "minor": int(_number(data.get("minor")) if is_finite(_number(data.get("minor"))) else 0),
		"duration_s": _number(data.get("duration_s")), "interval_s": _number(data.get("interval_s")), "dt_s": _number(data.get("dt_s")), "warmup_s": _number(data.get("warmup_s")),
		"sample_count": parsed.size(), "config": config_value if config_value is Dictionary else {}, "settings": data.get("settings", {}) if data.get("settings") is Dictionary else {},
		"schedule": Schedule.from_json(data.get("schedule")), "channels": keys, "rows": parsed, "events": parsed_events, "start_shield_on": start_on}
	if is_ensemble:
		for name in ["std_rows", "sem_rows", "min_rows", "max_rows"]:
			var stat_rows: Variant = data.get(name)
			var picked: Array = []
			if stat_rows is Array and stat_rows.size() == raw_rows.size():
				var stat_parsed := _parse_rows(stat_rows, keys)
				for i in keep: picked.append(stat_parsed[i] if stat_parsed[i] != null else {})
			out[name] = picked
		out["n_runs"] = int(_number(data.get("n_runs")) if is_finite(_number(data.get("n_runs"))) else 0)
		out["seeds"] = data.get("seeds", []) if data.get("seeds") is Array else []
	return out

## "위성 ON → OFF 1회 전환" style summary of a recording.
static func satellite_summary(rec: Dictionary) -> String:
	var n: int = rec.events.size()
	var start: String = "ON" if rec.start_shield_on else "OFF"
	if n == 0: return "위성 %s 상태 유지" % start
	var last: Dictionary = rec.events.back()
	return "위성 %s → %s · 전환 %d회" % [start, "ON" if last.shield_on else "OFF", n]

static func wind_level(c: Dictionary) -> String:
	for level in Config.WIND:
		var w: Array = Config.WIND[level]
		if c.get("density_1au_m3") == w[0] and c.get("speed_m_s") == w[1] and c.get("temperature_1au_k") == w[2] and c.get("imf_1au_t") == w[3]: return str(level)
	return ""

## Short label of the configuration values of `c` that differ from `current`.
static func config_diff(c: Dictionary, current: Dictionary) -> String:
	if c.is_empty(): return "설정 정보 없음"
	var parts: PackedStringArray = []
	var radius: float = float(c.get("radius_m", 1.0))
	var current_radius: float = float(current.get("radius_m", radius))
	if c.get("sat_moment_am2") != current.get("sat_moment_am2") and c.has("sat_moment_am2"): parts.append("m=%s A·m²" % Format.number(float(c.sat_moment_am2), 3))
	if c.has("sat_distance_m") and absf(float(c.sat_distance_m) / radius - float(current.get("sat_distance_m", 0.0)) / current_radius) > 1e-9: parts.append("거리 %s Rp" % Format.number(float(c.sat_distance_m) / radius, 3))
	var level := wind_level(c)
	var wind_differs := false
	for key in ["density_1au_m3", "speed_m_s", "temperature_1au_k", "imf_1au_t"]:
		if c.has(key) and c.get(key) != current.get(key): wind_differs = true
	if wind_differs: parts.append("태양풍 " + (level if not level.is_empty() else "사용자 %s km/s" % Format.number(float(c.get("speed_m_s", 0.0)) / 1000.0, 3)))
	for pair in [["geometry", "형상"], ["sat_radius_m", "위성 반지름 m"], ["sat_angle_deg", "축 방향 °"], ["planet", "행성"], ["seed", "seed"]]:
		if c.has(pair[0]) and c.get(pair[0]) != current.get(pair[0]): parts.append("%s %s" % [pair[1], str(c[pair[0]])])
	return ", ".join(parts) if not parts.is_empty() else "현재 설정과 동일"

static func describe(rec: Dictionary, current: Dictionary) -> String:
	return "%s s · 간격 %s s · 표본 %d · %s\n%s" % [Format.number(rec.duration_s, 4), Format.number(rec.interval_s, 4), rec.sample_count, satellite_summary(rec), config_diff(rec.config, current)]
