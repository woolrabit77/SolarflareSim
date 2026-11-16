extends Node
## Owns the single-engine simulation and the data recorder. Only the worker
## touches the simulation while a task is outstanding.
const Simulation = preload("res://scripts/controller/simulation.gd")
const Config = preload("res://scripts/model/config.gd")
const Recorder = preload("res://scripts/shield/recorder.gd")
const Ensemble = preload("res://scripts/shield/ensemble.gd")
signal published
signal failed(message: String)
signal recording_changed
## Emitted (on the main thread) when an ensemble has finished, was cancelled or failed.
signal ensemble_changed
var sim: RefCounted
var recorder: RefCounted = Recorder.new()
var ensemble: RefCounted
var frame: Dictionary = {}
var playing: bool = false
var speed: float = 100.0
var task_id: int = -1
var fast_task_id: int = -1
var last_job_ms: float = 0.0
var origin_s: float = 0.0
var _job_ms: float = 0.0
var _advanced_s: float = 0.0
var _debt_s: float = 0.0
var _dt_s: float = 0.5
var _live_batch: bool = true
var _was_active: bool = false

func configure(c: Dictionary) -> String:
	stop_recording()
	cancel_ensemble()
	finish_task()
	var error := Config.validate(c)
	if not error.is_empty(): return error
	sim = Simulation.new(c)
	recorder = Recorder.new()
	_dt_s = c.dt_s
	_debt_s = 0.0
	origin_s = sim.engine.time_s
	_publish()
	recording_changed.emit()
	return sim.last_error

func _process(delta: float) -> void:
	if ensemble != null and ensemble.state == "running" and ensemble.poll(): ensemble_changed.emit()
	if fast_task_id >= 0:
		if WorkerThreadPool.is_task_completed(fast_task_id): _finish_fast()
		return
	if playing: _debt_s = minf(_debt_s + speed * delta, maxf(speed * 0.5, _dt_s))
	if task_id >= 0:
		if not WorkerThreadPool.is_task_completed(task_id): return
		finish_task()
	if playing and sim != null and (_debt_s >= _dt_s or sim.in_transit()):
		var target: float = sim.engine.time_s + _debt_s
		task_id = WorkerThreadPool.add_task(_advance.bind(target, false), false, "Shield live physics")

func _advance(target: float, single: bool) -> void:
	var started := Time.get_ticks_usec()
	var origin: float = sim.engine.time_s
	if recorder.active():
		# The recorder owns stepping so samples land exactly on the interval grid.
		sim.set_batch_mode(true)
		recorder.advance(sim, 40000, true, target)
		sim.engine.flush_batch_particles()
	else:
		while sim.engine.time_s < target and Time.get_ticks_usec() - started < 40000:
			if sim.in_transit():
				sim.advance_transit(minf(target, sim.next_source_event()))
			else:
				if not single and sim.engine.time_s + sim.config.dt_s > target + 1e-9: break
				# Several steps per native call: the kernel threads them and skips the per-step
				# GDScript round trip. A failed batch is not rolled back; the run stops with its error.
				var need: int = 1 if single else int(floor((target - sim.engine.time_s) / sim.config.dt_s + 1e-9))
				var batched := false
				if _live_batch and need >= 2 and not sim.config.get("storm_enabled", false):
					sim.set_batch_mode(true)
					var result: Dictionary = sim.step_batch(mini(need, 16))
					if result.has("error"): break
					if result.get("fallback", false): _live_batch = false
					else: batched = true
				if not batched and not sim.step(): break
			if single: break
		sim.engine.flush_batch_particles()
	_job_ms = float(Time.get_ticks_usec() - started) / 1000.0
	_advanced_s = sim.engine.time_s - origin

func finish_task() -> void:
	if task_id < 0: return
	WorkerThreadPool.wait_for_task_completion(task_id)
	task_id = -1
	last_job_ms = _job_ms
	_debt_s = maxf(_debt_s - _advanced_s, 0.0)
	_publish()
	if not sim.last_error.is_empty():
		playing = false
		failed.emit(sim.last_error)
	if _was_active and not recorder.active():
		_was_active = false
		playing = false
		if recorder.state == "error": failed.emit(recorder.error)
		recording_changed.emit()

func set_playing(value: bool) -> void:
	playing = value
	if not value:
		finish_task()
		_debt_s = 0.0

func step_once() -> void:
	set_playing(false)
	if sim == null or fast_task_id >= 0: return
	task_id = WorkerThreadPool.add_task(_advance.bind(sim.engine.time_s + sim.config.dt_s, true), false, "Shield single step")

## Switch the satellite without resetting time, particles or counters.
func set_shield(enabled: bool) -> String:
	if fast_task_id >= 0: return "고속 기록 중에는 위성을 바꿀 수 없습니다."
	finish_task()
	if sim == null: return "계산이 준비되지 않았습니다."
	var error: String = sim.set_shield(enabled)
	_publish()
	return error

func apply_satellite(patch: Dictionary) -> String:
	if fast_task_id >= 0 or recorder.active(): return "기록 중에는 설정을 바꿀 수 없습니다. 기록을 멈춘 뒤 바꾸세요."
	finish_task()
	if sim == null: return "계산이 준비되지 않았습니다."
	# Widen the open numerical box when moving the source outwards; retain every particle.
	var candidate: Dictionary = sim.config.duplicate(true)
	candidate.merge(patch, true)
	var error := Config.validate(candidate)
	if not error.is_empty(): return error
	var original_domain: Dictionary = sim.engine.fields.domain().duplicate()
	var domain: Dictionary = original_domain.duplicate()
	var distance: float = Config.satellite_distance(candidate)
	domain.xmin = minf(domain.xmin, -distance - 4.0 * candidate.radius_m)
	domain.height = maxf(domain.height, absf(candidate.sat_y_m) + candidate.sat_radius_m + candidate.radius_m)
	sim.engine.fields.fixed_domain = domain.duplicate()
	error = sim.apply_live_satellite(patch)
	if not error.is_empty(): sim.engine.fields.fixed_domain = original_domain.duplicate()
	_publish()
	return error

# ---------- recording ----------

## Starts a recording. Live: the normal play loop drives it and the view updates.
## Fast: no rendering, native multi-step stepping on a worker thread.
## options: Recorder.start options (smooth_window, gate_fraction, zones_rp, schedule).
func start_recording(duration_s: float, interval_s: float, warmup_s: float, fast: bool, options: Dictionary = {}) -> String:
	if sim == null: return "계산이 준비되지 않았습니다."
	if fast_task_id >= 0 or recorder.active(): return "이미 기록 중입니다."
	if ensemble != null and ensemble.state == "running": return "반복 실행 중에는 기록할 수 없습니다."
	set_playing(false)
	var error: String = recorder.start(sim, duration_s, interval_s, warmup_s, fast, options)
	if not error.is_empty(): return error
	_was_active = true
	if fast:
		sim.busy = true
		fast_task_id = WorkerThreadPool.add_task(recorder.run_fast.bind(sim), false, "Shield fast recording")
	else:
		playing = true
		_debt_s = 0.0
	recording_changed.emit()
	return ""

func stop_recording() -> void:
	if not recorder.active() and fast_task_id < 0: return
	recorder.cancel()
	if fast_task_id >= 0:
		_finish_fast()
		return
	playing = false
	finish_task()
	if recorder.active(): recorder.advance(sim, 0)
	_was_active = false
	recording_changed.emit()

func _finish_fast() -> void:
	if fast_task_id < 0: return
	WorkerThreadPool.wait_for_task_completion(fast_task_id)
	fast_task_id = -1
	sim.busy = false
	_was_active = false
	# A worker that died on a script error leaves the recorder "active": end it as an error, rows kept.
	if recorder.active(): recorder.abort("고속 기록 작업이 비정상적으로 끝났습니다.")
	_publish()
	if recorder.state == "error": failed.emit(recorder.error)
	recording_changed.emit()

func recording_busy() -> bool:
	return recorder.active() or fast_task_id >= 0

# ---------- ensemble (repeated runs) ----------

## Repeats the current configuration for `runs` seeds in the background (own simulations; the
## displayed one is untouched). Poll `ensemble.progress()`; `ensemble_changed` fires when done.
## options: Recorder options plus seed_step, concurrency, keep_runs (see Ensemble).
func start_ensemble(runs: int, duration_s: float, interval_s: float, warmup_s: float = 0.0, options: Dictionary = {}) -> String:
	if sim == null: return "계산이 준비되지 않았습니다."
	if recording_busy(): return "기록 중에는 반복 실행을 시작할 수 없습니다."
	if ensemble != null and ensemble.state == "running": return "이미 반복 실행 중입니다."
	ensemble = Ensemble.new()
	var error: String = ensemble.start(sim.config.duplicate(true), runs, duration_s, interval_s, warmup_s, options)
	if not error.is_empty(): ensemble = null
	return error

func cancel_ensemble() -> void:
	if ensemble != null and ensemble.state == "running":
		ensemble.cancel()
		ensemble.wait()
		ensemble_changed.emit()

func export_recording(keys: Array = Recorder.DEFAULT_CHANNELS, loaded: Array = []) -> Dictionary:
	finish_task()
	if fast_task_id >= 0: return {"error": "고속 기록이 끝난 뒤 내보내세요."}
	return recorder.export_all(keys, "record", loaded)

# ---------- publish ----------

## Publishes only what the view needs: packed positions (in Rp), speeds and ids.
func _publish() -> void:
	if sim == null: return
	var engine: RefCounted = sim.engine
	engine.flush_batch_particles()
	var count: int = engine.particles.size()
	var points := PackedVector2Array(); points.resize(count)
	var speeds := PackedFloat32Array(); speeds.resize(count)
	var ids := PackedInt32Array(); ids.resize(count)
	var radius: float = sim.config.radius_m
	for i in range(count):
		var p: Dictionary = engine.particles[i]
		var position: PackedFloat64Array = p.p
		var v: PackedFloat64Array = p.v
		points[i] = Vector2(position[0] / radius, position[1] / radius)
		speeds[i] = sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2])
		ids[i] = p.id
	frame = {"points": points, "speeds": speeds, "ids": ids, "row": sim.current_row(),
		"impacts": engine.impact_points, "time_s": engine.time_s, "elapsed_s": engine.time_s - origin_s,
		"overflow_retired": engine.overflow_retired, "backend": engine.accelerator.backend_label,
		"shield_on": sim.config.shield_on, "error": sim.last_error}
	published.emit()

func _exit_tree() -> void:
	playing = false
	recorder.cancel()
	if ensemble != null: ensemble.shutdown()
	finish_task()
	if fast_task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(fast_task_id)
		fast_task_id = -1
