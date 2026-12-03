extends RefCounted
const Config = preload("res://scripts/model/config.gd")
const ParticleEngine = preload("res://scripts/physics/particle_engine.gd")
const Fields = preload("res://scripts/physics/fields.gd")
const Solar = preload("res://scripts/physics/solar_source.gd")
var config: Dictionary
var initial_config: Dictionary
var live_events: Array = []
var field_revision: int = 0
## The one particle engine. The satellite is switched with set_shield().
var engine: RefCounted
var batch_mode: bool = false
var running: bool = false
var speed: float = 20.0
var transit_speed: float = 43200.0
var analytical_segments: int = 0
var accumulator: float = 0.0
var history: Array = []
var recording: bool = false
var frames: Array = []
var record_origin: Dictionary = {}
var record_start_time: float = 0.0
var record_initial_step: int = 0
var record_phase: float = 0.0
var recording_bytes: int = 0
var record_frame_offset: int = 0
var record_generation: int = 0
var stop_time_s: float = INF
var step_index: int = 0
var replay_index: int = -1
var last_error: String = ""
var last_history_time: float = -1.0
## history is thinned (every second entry dropped, sampling interval doubled) beyond this size,
## so very long runs stay bounded.
const MAX_HISTORY: int = 20000
var history_interval_s: float = 0.5
var busy: bool = false

func _init(c: Dictionary = {}) -> void:
	reset(Config.defaults() if c.is_empty() else c)

func reset(c: Dictionary) -> bool:
	c = Config.migrate(c)
	last_error = Config.validate(c)
	if not last_error.is_empty():
		return false
	config = c.duplicate(true)
	record_generation += 1
	initial_config = config.duplicate(true)
	live_events.clear()
	field_revision += 1
	engine = ParticleEngine.new(config, config.shield_on)
	batch_mode = false
	running = false
	busy = false
	accumulator = 0.0
	history.clear()
	history_interval_s = 0.5
	frames.clear()
	recording = false
	record_origin.clear()
	step_index = 0
	analytical_segments = 0
	replay_index = -1
	last_history_time = -1.0
	if config.start_at_arrival and Solar.enabled(config):
		advance_transit(Solar.first_arrival(config,engine.fields.domain().xmin))
	sample_history()
	return true

func step() -> bool:
	if replay_index >= 0:
		return false
	# Single-engine rollback: a failing step leaves the state as it was.
	var before: Dictionary = engine.checkpoint()
	if not engine.step():
		engine.restore_checkpoint(before)
		last_error = engine.last_error
		running = false
		return false
	step_index += 1
	after_advance(config.dt_s)
	return true

## Native multi-step path (2..64 macro steps per call). Needs
## set_batch_mode(true), compute_backend != GDScript/CUDA and substep_overflow
## == "retire"; otherwise the result is {"fallback": true} and nothing changed.
## An error leaves the state untouched (step_many restores RNG and ids).
func step_batch(steps: int) -> Dictionary:
	if replay_index >= 0:
		return {"error": "replay"}
	var result: Dictionary = engine.step_many(steps)
	if result.has("error"):
		last_error = result.error
		running = false
		return result
	if result.get("fallback", false):
		return result
	step_index += steps
	after_advance(config.dt_s * steps)
	return result

## Batch mode lets the engine mutate particles in place after a failure, so it is
## only for runs that discard a failed state (the fast recorder).
func set_batch_mode(enabled: bool) -> void:
	if enabled == batch_mode: return
	engine.flush_batch_particles()
	batch_mode = enabled
	if enabled: engine.config["batch_discard_on_error"] = true
	else: engine.config.erase("batch_discard_on_error")

func after_advance(elapsed: float) -> void:
	if engine.time_s - last_history_time >= maxf(history_interval_s, config.dt_s) - 1e-10:
		sample_history()
	if recording:
		record_phase += elapsed
		if record_phase >= 1.0 / 15.0 - 1e-10:
			record_phase = fmod(record_phase, 1.0 / 15.0)
			var state := snapshot()
			var state_bytes := var_to_bytes(state).size()
			if recording_bytes + state_bytes <= 134217728:
				frames.append({"step": step_index, "state": state, "telemetry": current_row()})
				recording_bytes += state_bytes
			if frames.size()+record_frame_offset >= 900 or recording_bytes + state_bytes > 134217728:
				recording = false
				last_error = "Recording reached its 900-frame or 128 MiB state budget. Save JSON before starting a new recording."

func next_source_event() -> float:
	return Solar.next_inflow(config, engine.time_s, engine.fields.domain().xmin)

func in_transit() -> bool:
	return replay_index < 0 and Solar.enabled(config) and engine.active_particle_count() == 0 and next_source_event() > engine.time_s + 1e-8

func advance_transit(target_time: float) -> bool:
	if not in_transit() or not is_finite(target_time) or target_time < engine.time_s:
		return false
	var target := minf(target_time, next_source_event())
	var elapsed: float = target - engine.time_s
	if elapsed <= 0.0:
		return false
	engine.time_s = target
	analytical_segments += 1
	accumulator = 0.0
	after_advance(elapsed)
	return true

func tick(delta: float) -> void:
	if not running or busy:
		return
	if replay_index >= 0:
		accumulator += delta
		while accumulator >= 1.0 / 15.0 and replay_index < frames.size() - 1:
			accumulator -= 1.0 / 15.0
			var debt := accumulator
			seek(replay_index + 1)
			accumulator = debt
		if replay_index >= frames.size() - 1:
			running = false
		return
	if in_transit():
		advance_transit(minf(engine.time_s + delta * transit_speed,stop_time_s))
		return
	accumulator += delta * speed
	var start := Time.get_ticks_usec()
	var count := 0
	# Bound wall work; discard only playback debt, never numerical substeps.
	while accumulator >= config.dt_s and count < 64 and Time.get_ticks_usec() - start < 6000 and engine.time_s<stop_time_s:
		if not step():
			break
		accumulator -= config.dt_s
		count += 1
	accumulator = minf(accumulator, speed * 0.5)

func sample_history() -> void:
	history.append(current_row())
	last_history_time = engine.time_s
	if history.size() > MAX_HISTORY:
		var thinned: Array = []
		for i in range(0, history.size(), 2): thinned.append(history[i])
		history = thinned
		history_interval_s *= 2.0

func current_row() -> Dictionary:
	var row: Dictionary = engine.telemetry()
	row["shield_on"] = config.shield_on
	row["measurement_start_s"] = engine.measurement_epoch_s
	row["segment"] = live_events.size()
	return row

func snapshot() -> Dictionary:
	return {"engine": engine.snapshot(), "step_index": step_index, "analytical_segments": analytical_segments, "config": config.duplicate(true), "fixed_domain": engine.fields.domain().duplicate(), "live_events": live_events.duplicate(true)}

func _sync_engine_config() -> void:
	engine.config = config.duplicate(true)
	if not config.shield_on: engine.config.erase("planet_effective_pressure_pa")
	if batch_mode: engine.config["batch_discard_on_error"] = true
	engine.shield = config.shield_on
	engine.configure_field()

func restore(s: Dictionary, bump_revision: bool = true) -> void:
	if s.has("config"):
		config = Config.migrate(s.config)
		_sync_engine_config()
	if s.has("fixed_domain"):
		engine.fields.fixed_domain = s.fixed_domain.duplicate()
	live_events = s.get("live_events", []).duplicate(true)
	if bump_revision: field_revision += 1
	# Pre-single-engine snapshots stored both branches; keep the selected one.
	engine.restore(s.engine if s.has("engine") else (s.on if config.shield_on else s.off))
	step_index = int(s.step_index)
	analytical_segments = int(s.get("analytical_segments", 0))
	accumulator = 0.0

## Switch the satellite on or off without touching time, particles or counters.
## The measurement window is kept so cumulative channels stay continuous; the
## switch is stored in live_events as {time_s, step_index, shield_on}.
func set_shield(enabled: bool, internal: bool = false) -> String:
	# `internal`: the recorder applies scheduled events while its own worker owns the run (busy).
	if (busy and not internal) or replay_index >= 0:
		return "자동 계산 또는 기록 재생 중에는 위성을 켜고 끌 수 없습니다."
	if live_events.size() >= 1024:
		return "실시간 변경 횟수가 기록 한도에 도달했습니다. 저장한 뒤 새 실험을 시작하세요."
	if enabled == config.shield_on:
		return ""
	# Native multi-step state is packed; unpack it so the new field applies to a plain particle list.
	engine.flush_batch_particles()
	config.shield_on = enabled
	_sync_engine_config()
	live_events.append({"time_s": engine.time_s, "step_index": step_index, "shield_on": enabled})
	field_revision += 1
	sample_history()
	return ""

func apply_live_satellite(patch: Dictionary) -> String:
	if busy or replay_index >= 0:
		return "자동 계산 또는 기록 재생 중에는 위성을 변경할 수 없습니다."
	if live_events.size() >= 1024:
		return "실시간 변경 횟수가 기록 한도에 도달했습니다. 저장한 뒤 새 실험을 시작하세요."
	var allowed := ["planet_field_enabled", "satellite_enabled", "sat_distance_m", "sat_y_m", "sat_radius_m", "sat_moment_am2", "sat_angle_deg", "sat_elevation_deg", "sat_ampere_turns", "geometry", "placement", "orbit_phase_deg", "custom_sources"]
	var candidate := config.duplicate(true)
	for key in patch:
		if not key in allowed:
			return "실행 중에는 바꿀 수 없는 설정입니다: " + key
		candidate[key] = patch[key]
	var error := Config.validate(candidate)
	if not error.is_empty():
		return error
	if candidate == config:
		return ""
	var domain: Dictionary = engine.fields.domain()
	var pos: PackedFloat64Array = Fields.new(candidate).satellite_position(engine.time_s)
	var margin: float = candidate.sat_radius_m
	if pos[0]-margin <= domain.xmin or pos[0]+margin >= domain.xmax or absf(pos[1])+margin >= domain.height:
		return "위성을 현재 계산 영역 안에 두세요. 더 멀리 옮기려면 일시정지한 뒤 영역을 바꿔 다시 시작하세요."
	engine.flush_batch_particles()
	config = candidate
	_sync_engine_config()
	engine.start_measurement(maxf(engine.time_s, Solar.first_arrival(config, domain.xmin)))
	live_events.append({"time_s": engine.time_s, "step_index": step_index, "shield_on": config.shield_on, "patch": patch.duplicate(true), "measurement_epoch_s": engine.measurement_epoch_s})
	field_revision += 1
	sample_history()
	if recording:
		record_phase += 1.0/15.0
		after_advance(0.0)
	return ""

func start_recording() -> void:
	if replay_index >= 0:
		return
	record_generation += 1
	frames.clear()
	record_origin = snapshot()
	record_start_time = engine.time_s
	record_initial_step = step_index
	record_phase = 0.0
	frames.append({"step": step_index, "state": snapshot(), "telemetry": current_row()})
	recording_bytes = var_to_bytes(record_origin).size() * 2
	recording = true

func seek(index: int) -> void:
	if frames.is_empty():
		return
	recording = false
	replay_index = clampi(index, 0, frames.size() - 1)
	restore(frames[replay_index].state)

func resume_from_replay() -> void:
	replay_index = -1
	# Earlier cumulative samples cannot describe a newly resumed branch.
	history = history.filter(func(row): return row.time_s <= engine.time_s and int(row.get("segment",0))<=live_events.size())
	last_history_time = engine.time_s
	sample_history()
