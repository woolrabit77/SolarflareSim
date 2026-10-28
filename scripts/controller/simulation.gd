extends RefCounted
const Config = preload("res://scripts/model/config.gd")
const ParticleEngine = preload("res://scripts/physics/particle_engine.gd")
const Fields = preload("res://scripts/physics/fields.gd")
const Solar = preload("res://scripts/physics/solar_source.gd")
var config: Dictionary
var initial_config: Dictionary
var live_events: Array = []
var field_revision: int = 0
var off: RefCounted
var on: RefCounted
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
	off = ParticleEngine.new(config, false)
	on = ParticleEngine.new(config, true)
	running = false
	busy = false
	accumulator = 0.0
	history.clear()
	frames.clear()
	recording = false
	record_origin.clear()
	step_index = 0
	analytical_segments = 0
	replay_index = -1
	last_history_time = -1.0
	if config.start_at_arrival and Solar.enabled(config):
		advance_transit(Solar.first_arrival(config,on.fields.domain().xmin))
	sample_history()
	return true

func step() -> bool:
	if replay_index >= 0:
		return false
	# Paired step is transactional: a safeguard in either branch rolls back both.
	var before: Dictionary = off.checkpoint()
	if not off.step():
		last_error = off.last_error
		running = false
		return false
	if not on.step():
		off.restore_checkpoint(before)
		last_error = on.last_error
		running = false
		return false
	step_index += 1
	after_advance(config.dt_s)
	return true

func after_advance(elapsed: float) -> void:
	if on.time_s - last_history_time >= maxf(0.5, config.dt_s) - 1e-10:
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
	return Solar.next_inflow(config, on.time_s, on.fields.domain().xmin)

func in_transit() -> bool:
	return replay_index < 0 and Solar.enabled(config) and off.active_particle_count() == 0 and on.active_particle_count() == 0 and next_source_event() > on.time_s + 1e-8

func advance_transit(target_time: float) -> bool:
	if not in_transit() or not is_finite(target_time) or target_time < on.time_s:
		return false
	var target := minf(target_time, next_source_event())
	var elapsed: float = target - on.time_s
	if elapsed <= 0.0:
		return false
	off.time_s = target
	on.time_s = target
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
		advance_transit(minf(on.time_s + delta * transit_speed,stop_time_s))
		return
	accumulator += delta * speed
	var start := Time.get_ticks_usec()
	var count := 0
	# Bound wall work; discard only playback debt, never numerical substeps.
	while accumulator >= config.dt_s and count < 64 and Time.get_ticks_usec() - start < 6000 and on.time_s<stop_time_s:
		if not step():
			break
		accumulator -= config.dt_s
		count += 1
	accumulator = minf(accumulator, speed * 0.5)

func reductions() -> Dictionary:
	return {"particle_pct": (1.0 - on.measured_number / off.measured_number) * 100.0 if off.measured_number > 0.0 else NAN, "energy_pct": (1.0 - on.measured_energy_j / off.measured_energy_j) * 100.0 if off.measured_energy_j > 0.0 else NAN}

func sample_history() -> void:
	history.append(current_row())
	last_history_time = on.time_s

func current_row() -> Dictionary:
	var row: Dictionary = on.telemetry()
	var baseline: Dictionary = off.telemetry()
	row["off_particle_flux_m2_s"] = baseline.particle_flux_m2_s
	row["off_energy_flux_w_m2"] = baseline.energy_flux_w_m2
	row["off_crossing_tracers"] = baseline.crossing_tracers
	for key in ["entry_ratio", "entry_shell_weight", "entry_shell_tracers", "entry_exposure_weight", "entry_exposure_tracers"]:
		row["off_" + key] = baseline[key]
	row.merge(reductions())
	row["measurement_start_s"] = on.measurement_epoch_s
	row["segment"] = live_events.size()
	return row

func snapshot() -> Dictionary:
	return {"off": off.snapshot(), "on": on.snapshot(), "step_index": step_index, "analytical_segments": analytical_segments, "config": config.duplicate(true), "fixed_domain": on.fields.domain().duplicate(), "live_events": live_events.duplicate(true)}

func restore(s: Dictionary, bump_revision: bool = true) -> void:
	if s.has("config"):
		config = Config.migrate(s.config)
		for engine in [off, on]:
			engine.config = config.duplicate(true)
			if engine == off: engine.config.erase("planet_effective_pressure_pa")
			engine.configure_field()
	if s.has("fixed_domain"):
		off.fields.fixed_domain = s.fixed_domain.duplicate()
		on.fields.fixed_domain = s.fixed_domain.duplicate()
	live_events = s.get("live_events", []).duplicate(true)
	if bump_revision: field_revision += 1
	off.restore(s.off)
	on.restore(s.on)
	step_index = int(s.step_index)
	analytical_segments = int(s.get("analytical_segments", 0))
	accumulator = 0.0

func apply_live_satellite(patch: Dictionary) -> String:
	if busy or replay_index >= 0:
		return "자동 실험 또는 기록 재생 중에는 위성을 변경할 수 없습니다."
	if live_events.size() >= 1024:
		return "실시간 변경 기록 한도입니다. 저장 후 새 실험을 시작하세요."
	var allowed := ["planet_field_enabled", "satellite_enabled", "sat_distance_m", "sat_y_m", "sat_radius_m", "sat_moment_am2", "sat_angle_deg", "sat_elevation_deg", "sat_ampere_turns", "geometry", "placement", "orbit_phase_deg", "custom_sources"]
	var candidate := config.duplicate(true)
	for key in patch:
		if not key in allowed:
			return "실시간 변경을 지원하지 않는 설정: " + key
		candidate[key] = patch[key]
	var error := Config.validate(candidate)
	if not error.is_empty():
		return error
	if candidate == config:
		return ""
	var domain: Dictionary = on.fields.domain()
	var pos: PackedFloat64Array = Fields.new(candidate).satellite_position(on.time_s)
	var margin: float = candidate.sat_radius_m
	if pos[0]-margin <= domain.xmin or pos[0]+margin >= domain.xmax or absf(pos[1])+margin >= domain.height:
		return "위성을 현재 계산 영역 안에 배치하세요. 더 넓은 이동은 일시정지 후 영역을 바꾸어 다시 시작하세요."
	config = candidate
	for engine in [off, on]:
		engine.config = config.duplicate(true)
		if engine == off: engine.config.erase("planet_effective_pressure_pa")
		engine.configure_field()
		engine.start_measurement(maxf(engine.time_s, Solar.first_arrival(config, domain.xmin)))
	live_events.append({"time_s": on.time_s, "step_index": step_index, "patch": patch.duplicate(true), "measurement_epoch_s": on.measurement_epoch_s})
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
	record_start_time = on.time_s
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
	history = history.filter(func(row): return row.time_s <= on.time_s and int(row.get("segment",0))<=live_events.size())
	last_history_time = on.time_s
	sample_history()
