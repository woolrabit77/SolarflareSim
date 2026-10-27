extends Node
## Owns the simulation. Only the worker accesses it while a task is outstanding.
const Simulation = preload("res://scripts/controller/simulation.gd")
const Config = preload("res://scripts/model/config.gd")
const EM = preload("res://scripts/physics/em.gd")
const IO = preload("res://scripts/controller/data_io.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
signal published
signal failed(message: String)
var sim: RefCounted
var frame: Dictionary = {}
var playing: bool = false
var speed: float = 100.0
var task_id: int = -1
var last_job_ms: float = 0.0
var origin_s: float = 0.0
var _job_ms: float = 0.0
var _advanced_s: float = 0.0
var _debt_s: float = 0.0
var _dt_s: float = 0.5

func configure(c: Dictionary) -> String:
	finish_task()
	var error := Config.validate(c)
	if not error.is_empty(): return error
	sim = Simulation.new(c)
	_dt_s = c.dt_s
	_debt_s = 0.0
	origin_s = sim.on.time_s
	_publish()
	return sim.last_error

func _process(delta: float) -> void:
	if playing: _debt_s = minf(_debt_s + speed * delta, maxf(speed * 0.5, _dt_s))
	if task_id >= 0:
		if not WorkerThreadPool.is_task_completed(task_id): return
		finish_task()
	if playing and sim != null and (_debt_s >= _dt_s or sim.in_transit()):
		var target: float = sim.on.time_s + _debt_s
		task_id = WorkerThreadPool.add_task(_advance.bind(target, false), false, "Shield live physics")

func _advance(target: float, single: bool) -> void:
	var started := Time.get_ticks_usec()
	var origin: float = sim.on.time_s
	while sim.on.time_s < target and Time.get_ticks_usec() - started < 40000:
		if sim.in_transit():
			sim.advance_transit(minf(target, sim.next_source_event()))
		else:
			if not single and sim.on.time_s + sim.config.dt_s > target + 1e-9: break
			if not sim.step(): break
		if single: break
	_job_ms = float(Time.get_ticks_usec() - started) / 1000.0
	_advanced_s = sim.on.time_s - origin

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

func set_playing(value: bool) -> void:
	playing = value
	if not value:
		finish_task()
		_debt_s = 0.0

func step_once() -> void:
	set_playing(false)
	if sim == null: return
	task_id = WorkerThreadPool.add_task(_advance.bind(sim.on.time_s + sim.config.dt_s, true), false, "Shield single step")

func apply_satellite(patch: Dictionary) -> String:
	finish_task()
	if sim == null: return "계산이 준비되지 않았습니다."
	# Widen the open numerical box when moving the source outwards; retain every particle.
	var candidate: Dictionary = sim.config.duplicate(true)
	candidate.merge(patch, true)
	var error := Config.validate(candidate)
	if not error.is_empty(): return error
	var original_domain: Dictionary = sim.on.fields.domain().duplicate()
	var domain: Dictionary = original_domain.duplicate()
	var distance: float = Config.satellite_distance(candidate)
	domain.xmin = minf(domain.xmin, -distance - 4.0 * candidate.radius_m)
	domain.height = maxf(domain.height, absf(candidate.sat_y_m) + candidate.sat_radius_m + candidate.radius_m)
	for engine in [sim.off, sim.on]: engine.fields.fixed_domain = domain.duplicate()
	error = sim.apply_live_satellite(patch)
	if not error.is_empty():
		for engine in [sim.off, sim.on]: engine.fields.fixed_domain = original_domain.duplicate()
	_publish()
	return error

func export_run() -> Dictionary:
	finish_task()
	var result := IO.export_run(sim, "shield-live")
	if result.has("error"): return result
	var data := IO.read_json(result.json)
	var row: Dictionary = sim.current_row()
	data["shield_measurement"] = {"measurement_kind": sim.config.get("measurement_kind", "gate"), "field_model": sim.config.get("field_model", "vacuum"), "raw_particle_counting_ci_95_pct": Experiment.counting_interval(row.particle_pct, row.off_crossing_tracers, row.crossing_tracers), "raw_energy_counting_ci_95_pct": Experiment.counting_interval(row.energy_pct, row.off_crossing_tracers, row.crossing_tracers), "interval_limit": "counting approximation; weighted-energy uncertainty is not separately modeled; display endpoints clipped to 0..100, raw values retained here"}
	var error := IO.write_json(result.json, data)
	return {"error": error} if not error.is_empty() else result

func _particles(engine: RefCounted) -> Array:
	var points: Array = []
	for p in engine.particles:
		points.append({"id": p.id, "p": Vector2(p.p[0], p.p[1]) / sim.config.radius_m, "speed": EM.length(p.v)})
	return points

func _publish() -> void:
	if sim == null: return
	frame = {"on": _particles(sim.on), "off": _particles(sim.off), "row": sim.current_row().duplicate(true),
		"off_entry": sim.off.entry_summary(), "on_entry": sim.on.entry_summary(),
		"impacts": sim.on.impact_points.duplicate(true), "time_s": sim.on.time_s, "elapsed_s": sim.on.time_s - origin_s,
		"overflow_retired": sim.off.overflow_retired + sim.on.overflow_retired, "backend": sim.on.accelerator.backend_label,
		"error": sim.last_error, "config": sim.config.duplicate(true)}
	published.emit()

func _exit_tree() -> void:
	playing = false
	finish_task()
