extends RefCounted
## Repeated runs: the same configuration, recorder settings and schedule for N seeds
## (seed, seed + seed_step, ...), each a fast recording on the WorkerThreadPool, aggregated into
## per-sample mean / std / sem / min / max for every channel.
##
## Usage (headless):  var e := Ensemble.new(); var err := e.start(config, 8, 600.0, 5.0, 400.0, {...}); e.wait()
## Usage (UI):        e.start(...); then call e.poll() every frame (true when finished; also emits `finished`);
##                    e.progress(), e.run_progress(), e.cancel(). The simulation of the UI is never touched:
##                    every run builds its own Simulation from `config`.
## Determinism: a run depends only on (config, seed, recorder settings, schedule); the result is identical for
## any concurrency and any scheduling order. Statistics are taken over the runs that finished in state "done".
##
## result (after state == "done"):
##   {state, n_runs, n_ok, seeds, failed: [{index, seed, error}], partial: bool, concurrency, wall_s, backend,
##    dt_s, duration_s, interval_s, warmup_s, sample_count, config, settings, schedule, channels: [keys],
##    rows (means), std_rows (sample std, ddof 1, NaN if < 2 finite values), sem_rows (std / sqrt(n)),
##    min_rows, max_rows, events, runs: [{index, seed, state, error, wall_s, rows?, events?}]}
##   Every *_rows array has sample_count rows {time_s, elapsed_s, shield_on, <channel key>: value}; NaN cells are
##   skipped per sample (NaN in the output when no run has a finite value). `rows` of runs are kept unless keep_runs = false.
const Config = preload("res://scripts/model/config.gd")
const Simulation = preload("res://scripts/controller/simulation.gd")
const Recorder = preload("res://scripts/shield/recorder.gd")
const Schedule = preload("res://scripts/shield/schedule.gd")
const SafeIO = preload("res://scripts/shield/safe_io.gd")
const ResultSummary = preload("res://scripts/shield/result_summary.gd")
const IO = preload("res://scripts/controller/data_io.gd")
const MAX_RUNS := 256
## Concurrency chosen for concurrency = 0 (measured: 4 concurrent runs are as fast as 8; 1 is 25 % slower): min(CPUs, 4),
## because the native kernel serves one caller with its own thread pool at a time and the others
## run serially, so more runs than cores only add contention.
const MAX_AUTO_CONCURRENCY := 4
const OPTION_KEYS := ["smooth_window", "gate_fraction", "zones_rp", "schedule", "seed_step", "concurrency", "keep_runs"]
signal finished(state: String)
var state: String = "idle" # idle, running, done, cancelled, error
var error: String = ""
var result: Dictionary = {}
var concurrency: int = 0
var wall_s: float = 0.0
var _config: Dictionary = {}
var _runs_total: int = 0
var _args: Array = []
var _options: Dictionary = {}
var _recorder_options: Dictionary = {}
var _keep_runs: bool = true
var _group_id: int = -1
var _cancel: bool = false
var _mutex := Mutex.new()
var _recorders: Array = []
var _outcomes: Array = []
var _started_us: int = 0

## Validates everything and starts the runs in the background. Returns "" or a Korean error message.
## options: the recorder options (smooth_window, gate_fraction, zones_rp, schedule) plus
##   seed_step: int = 1, concurrency: int = 0 (auto), keep_runs: bool = true.
func start(config: Dictionary, runs: int, duration_s: float, interval_s: float, warmup_s: float = 0.0, options: Dictionary = {}) -> String:
	if state == "running": return "이미 반복 실행 중입니다."
	if runs < 1 or runs > MAX_RUNS: return "반복 횟수는 1~%d 사이여야 합니다." % MAX_RUNS
	for key in options:
		if not key in OPTION_KEYS: return "알 수 없는 반복 실행 옵션입니다: " + str(key)
	var invalid := Config.validate(config)
	if not invalid.is_empty(): return invalid
	var seed_step: int = int(options.get("seed_step", 1))
	if seed_step < 1 or int(config.seed) + (runs - 1) * seed_step > 2147483647: return "seed가 허용 범위를 벗어납니다."
	_recorder_options = {}
	for key in ["smooth_window", "gate_fraction", "zones_rp", "schedule"]:
		if options.has(key): _recorder_options[key] = options[key]
	# Dry run of the validation on a throw-away simulation, so errors come back immediately.
	var probe := Simulation.new(config)
	if not probe.last_error.is_empty(): return probe.last_error
	var failure: String = Recorder.new().start(probe, duration_s, interval_s, warmup_s, true, _recorder_options)
	if not failure.is_empty(): return failure
	_config = config.duplicate(true)
	_runs_total = runs
	_args = [duration_s, interval_s, warmup_s]
	_options = options.duplicate(true)
	_options["seed_step"] = seed_step
	_keep_runs = bool(options.get("keep_runs", true))
	var wanted: int = int(options.get("concurrency", 0))
	concurrency = clampi(wanted if wanted > 0 else mini(OS.get_processor_count(), MAX_AUTO_CONCURRENCY), 1, runs)
	_cancel = false
	error = ""
	result = {}
	_outcomes = []
	_recorders = []
	for _i in range(runs):
		_outcomes.append({})
		_recorders.append(null)
	_started_us = Time.get_ticks_usec()
	state = "running"
	_group_id = WorkerThreadPool.add_group_task(_run_one, runs, concurrency, false, "Ensemble runs")
	return ""

## Convenience for scripts: start() and wait(). Returns "" or the error message (cancel or all runs failed included).
func run_blocking(config: Dictionary, runs: int, duration_s: float, interval_s: float, warmup_s: float = 0.0, options: Dictionary = {}) -> String:
	var failure := start(config, runs, duration_s, interval_s, warmup_s, options)
	if not failure.is_empty(): return failure
	wait()
	return error

func _run_one(index: int) -> void:
	if _cancel:
		_store(index, {"state": "cancelled", "error": ""})
		return
	var c: Dictionary = _config.duplicate(true)
	c.seed = int(_config.seed) + index * int(_options.seed_step)
	var sim := Simulation.new(c)
	if not sim.last_error.is_empty():
		_store(index, {"seed": c.seed, "state": "error", "error": sim.last_error})
		return
	var recorder := Recorder.new()
	var failure: String = recorder.start(sim, _args[0], _args[1], _args[2], true, _recorder_options)
	if not failure.is_empty():
		_store(index, {"seed": c.seed, "state": "error", "error": failure})
		return
	_mutex.lock()
	_recorders[index] = recorder
	_mutex.unlock()
	if _cancel: recorder.cancel()
	recorder.run_fast(sim)
	_store(index, {"seed": c.seed, "state": recorder.state, "error": recorder.error, "rows": recorder.rows, "events": recorder.events_copy(), "schedule": recorder.schedule_copy(), "settings": recorder.settings, "config": recorder.config, "backend": recorder.backend, "wall_s": recorder.wall_s, "dt_s": recorder.dt_s, "duration_s": recorder.duration_s, "interval_s": recorder.interval_s, "warmup_s": recorder.warmup_s, "sample_count": recorder.sample_count})

func _store(index: int, outcome: Dictionary) -> void:
	_mutex.lock()
	_outcomes[index] = outcome
	_mutex.unlock()

func cancel() -> void:
	_cancel = true
	_mutex.lock()
	for recorder in _recorders:
		if recorder != null: recorder.cancel()
	_mutex.unlock()

## Finished runs plus the partial progress of the running ones, 0..1.
func progress() -> float:
	if state == "done": return 1.0
	if _runs_total == 0: return 0.0
	var total := 0.0
	_mutex.lock()
	for i in range(_runs_total):
		if not _outcomes[i].is_empty(): total += 1.0
		elif _recorders[i] != null: total += _recorders[i].progress()
	_mutex.unlock()
	return total / float(_runs_total)

## Per-run progress 0..1 (finished runs 1).
func run_progress() -> Array:
	var out: Array = []
	_mutex.lock()
	for i in range(_runs_total):
		if not _outcomes[i].is_empty(): out.append(1.0)
		elif _recorders[i] != null: out.append(_recorders[i].progress())
		else: out.append(0.0)
	_mutex.unlock()
	return out

## For frame loops: true once the runs are finished and `result` is ready (emits `finished` once).
func poll() -> bool:
	if state != "running": return true
	if not WorkerThreadPool.is_group_task_completed(_group_id): return false
	_finalize()
	return true

## Blocks until the runs are finished and aggregated.
func wait() -> void:
	_finalize()

func _finalize() -> void:
	if state != "running": return
	WorkerThreadPool.wait_for_group_task_completion(_group_id)
	wall_s = float(Time.get_ticks_usec() - _started_us) / 1e6
	var ok: Array = []
	var failed: Array = []
	var summaries: Array = []
	var seeds: Array = []
	for i in range(_runs_total):
		var o: Dictionary = _outcomes[i]
		var seed_value: int = int(o.get("seed", int(_config.seed) + i * int(_options.seed_step)))
		seeds.append(seed_value)
		var finished_ok: bool = o.get("state", "") == "done" and o.get("rows", []).size() == int(o.get("sample_count", -1))
		if finished_ok: ok.append(o)
		elif o.get("state", "") != "cancelled": failed.append({"index": i, "seed": seed_value, "error": str(o.get("error", "")) if not str(o.get("error", "")).is_empty() else "기록이 끝나지 않았습니다(%s)." % str(o.get("state", "?"))})
		var summary := {"index": i, "seed": seed_value, "state": o.get("state", "cancelled"), "error": o.get("error", ""), "wall_s": o.get("wall_s", 0.0)}
		if _keep_runs and o.has("rows"):
			summary["rows"] = o.rows
			summary["events"] = o.events
		summaries.append(summary)
	_recorders = []
	if _cancel:
		state = "cancelled"
		error = ""
		result = {}
	elif ok.is_empty():
		state = "error"
		error = "모든 실행이 실패했습니다: " + (str(failed[0].error) if not failed.is_empty() else "?")
		result = {"state": "error", "error": error, "failed": failed, "seeds": seeds, "n_runs": _runs_total, "n_ok": 0}
	else:
		state = "done"
		error = ""
		result = _aggregate(ok, failed, summaries, seeds)
	finished.emit(state)

func _aggregate(ok: Array, failed: Array, summaries: Array, seeds: Array) -> Dictionary:
	var first: Dictionary = ok[0]
	var count: int = first.rows.size()
	var keys: Array = []
	for item in Recorder.CHANNELS: keys.append(item.key)
	var mean_rows: Array = []
	var std_rows: Array = []
	var sem_rows: Array = []
	var min_rows: Array = []
	var max_rows: Array = []
	for i in range(count):
		var head := {"time_s": first.rows[i].time_s, "elapsed_s": first.rows[i].elapsed_s, "shield_on": first.rows[i].shield_on}
		var mean_row := head.duplicate()
		var std_row := head.duplicate()
		var sem_row := head.duplicate()
		var min_row := head.duplicate()
		var max_row := head.duplicate()
		for key in keys:
			var total := 0.0
			var low := INF
			var high := -INF
			var valid := 0
			for o in ok:
				var v: float = float(o.rows[i].get(key, NAN))
				if is_finite(v):
					total += v
					valid += 1
					low = minf(low, v)
					high = maxf(high, v)
			var mean: float = total / float(valid) if valid > 0 else NAN
			var spread := 0.0
			if valid > 1:
				# Two-pass for accuracy.
				for o in ok:
					var v2: float = float(o.rows[i].get(key, NAN))
					if is_finite(v2): spread += (v2 - mean) * (v2 - mean)
			var sd: float = sqrt(spread / float(valid - 1)) if valid > 1 else NAN
			mean_row[key] = mean
			std_row[key] = sd
			sem_row[key] = sd / sqrt(float(valid)) if valid > 1 else NAN
			min_row[key] = low if valid > 0 else NAN
			max_row[key] = high if valid > 0 else NAN
		mean_rows.append(mean_row)
		std_rows.append(std_row)
		sem_rows.append(sem_row)
		min_rows.append(min_row)
		max_rows.append(max_row)
	var base_config: Dictionary = (first.config as Dictionary).duplicate(true)
	base_config.seed = int(_config.seed)
	return {"state": "done", "n_runs": _runs_total, "n_ok": ok.size(), "seeds": seeds, "failed": failed, "partial": not failed.is_empty(), "concurrency": concurrency, "wall_s": wall_s, "backend": first.backend,
		"dt_s": first.dt_s, "duration_s": first.duration_s, "interval_s": first.interval_s, "warmup_s": first.warmup_s, "sample_count": count, "config": base_config, "settings": first.settings, "schedule": first.schedule,
		"channels": keys, "rows": mean_rows, "std_rows": std_rows, "sem_rows": sem_rows, "min_rows": min_rows, "max_rows": max_rows, "events": first.events, "runs": summaries}

# ---------- export ----------

## Ensemble file ("schema": "solar-wind-ensemble", "version": 1, "minor": 1). Layout = a recording file whose
## rows are the means, plus std_rows, sem_rows, min_rows, max_rows, n_runs, n_ok, seeds, failed, concurrency and (when
## include_runs) runs: [{index, seed, state, error, wall_s, rows}]. Recorder.load_json reads it back (rows = means).
## Returns {path, bytes} or {error}; the write is atomic.
## options: {keys: selected channels (empty = every channel; relative-error companions are added), summary: channels of the result summary}.
## Only those channels are written (rows, std_rows, ... and the runs); the file also carries "summary".
func save_json(path: String, include_runs: bool = true, options: Dictionary = {}) -> Dictionary:
	if result.is_empty() or state != "done": return {"error": "내보낼 반복 실행 결과가 없습니다."}
	var columns := Recorder.export_columns(options)
	var every: bool = columns.size() == Recorder.CHANNELS.size()
	var meta_channels: Array = Recorder.META_COLUMNS.duplicate(true)
	for key in columns: meta_channels.append(Recorder.channel(key))
	var data := {"schema": Recorder.ENSEMBLE_SCHEMA, "version": Recorder.SCHEMA_VERSION, "minor": Recorder.SCHEMA_MINOR, "app_version": IO.VERSION, "godot": Engine.get_version_info().string,
		"model": "prescribed-field-2D3V-nonrelativistic", "state": "done", "n_runs": result.n_runs, "n_ok": result.n_ok, "seeds": result.seeds, "failed": result.failed, "concurrency": result.concurrency, "wall_s": result.wall_s, "backend": result.backend,
		"dt_s": result.dt_s, "duration_s": result.duration_s, "interval_s": result.interval_s, "warmup_s": result.warmup_s, "sample_count": result.sample_count,
		"config": result.config, "settings": result.settings, "schedule": Schedule.to_json(result.schedule), "channels": meta_channels, "exported_channels": "all" if every else "selected", "summary": ResultSummary.to_json(summarize(options)), "events": result.events,
		"rows": _cut(result.rows, columns, every), "std_rows": _cut(result.std_rows, columns, every), "sem_rows": _cut(result.sem_rows, columns, every), "min_rows": _cut(result.min_rows, columns, every), "max_rows": _cut(result.max_rows, columns, every),
		"note": "ensemble of single-engine runs with seeds seed, seed+step, ...; rows = mean over runs, std_rows = sample standard deviation (ddof 1), sem_rows = std/sqrt(n)"}
	if include_runs:
		var run_list: Array = []
		for run in result.runs:
			var item: Dictionary = {"index": run.index, "seed": run.seed, "state": run.state, "error": run.error, "wall_s": run.wall_s}
			if run.has("rows"): item["rows"] = _cut(run.rows, columns, every)
			run_list.append(item)
		data["runs"] = run_list
	return SafeIO.write_text(path, JSON.stringify(IO.clean_json(data), "", false, true))

## The rows reduced to the exported channels (all of them when `every`).
static func _cut(row_list: Array, columns: Array, every: bool) -> Array:
	return row_list if every else Recorder.filter_rows(row_list, columns)

## Result summary of the channels of `options` (see Recorder.summary_keys).
func summarize(options: Dictionary = {}) -> Array:
	if result.is_empty(): return []
	return ResultSummary.summarize_ensemble(result, Recorder.summary_keys(options))

## CSV with, per channel, the mean column `key [unit]` and the standard deviation column `key_std [unit]`, after the
## '#' description lines (columns, result summary). options as for save_json: only the selected channels unless empty.
## Empty cell = no finite value. Returns {path, bytes} or {error}; atomic.
func save_csv(path: String, options: Dictionary = {}) -> Dictionary:
	if result.is_empty() or state != "done": return {"error": "내보낼 반복 실행 결과가 없습니다."}
	var columns := Recorder.export_columns(options)
	var head := PackedStringArray(["time_s [s]", "elapsed_s [s]", "shield_on [1]"])
	for key in columns:
		var item: Dictionary = Recorder.channel(key)
		head.append(Recorder.header_cell(item))
		head.append("%s_std [%s]" % [key, item.unit])
	var info := "반복 실행 %d회(성공 %d) · 기록 %s s · 표본 간격 %s s · 준비 구간 %s s · 표본 %d개" % [int(result.n_runs), int(result.n_ok), str(result.duration_s), str(result.interval_s), str(result.warmup_s), int(result.sample_count)]
	var lines := Recorder.csv_header_block(columns, summarize(options), info, true, "반복 실행")
	lines.append(",".join(head))
	for i in range(result.rows.size()):
		var mean_row: Dictionary = result.rows[i]
		var std_row: Dictionary = result.std_rows[i]
		var cells := PackedStringArray([Recorder._cell(mean_row.time_s), Recorder._cell(mean_row.elapsed_s), Recorder._cell(mean_row.shield_on)])
		for key in columns:
			cells.append(Recorder._cell(mean_row.get(key, NAN)))
			cells.append(Recorder._cell(std_row.get(key, NAN)))
		lines.append(",".join(cells))
	return SafeIO.write_text(path, "\n".join(lines) + "\n")

## Reads an ensemble file (or a recording) like a recording: rows = means, std_rows = standard deviation band.
static func load_json(path: String) -> Dictionary:
	return Recorder.load_json(path)

## Cancels and joins the workers (call before the owner is freed).
func shutdown() -> void:
	cancel()
	if state == "running": wait()
