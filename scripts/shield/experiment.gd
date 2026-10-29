extends Node
## Batch shield experiment: geometry × distance × wind level × moment × seed.
## Each cell is an isolated paired OFF/ON particle run on a worker thread.
const Config = preload("res://scripts/model/config.gd")
const Scaling = preload("res://scripts/shield/scaling.gd")
const IO = preload("res://scripts/controller/data_io.gd")
const CellJob = preload("res://scripts/shield/cell_job.gd")
const EM = preload("res://scripts/physics/em.gd")
const Confined = preload("res://scripts/shield/confined_field.gd")
const Omni = preload("res://scripts/shield/omni_storm.gd")
const Checkpoint = preload("res://scripts/shield/checkpoint_store.gd")
const LEVELS := ["Quiet", "Moderate", "Severe", "Extreme", "Storm2015"]
const DT_S: float = 0.5
const DEFAULT_SEEDS: int = 5
const DEFAULT_CROSSINGS: int = 400
const DEFAULT_TRACERS: int = 300
## Two-sided 95% Student t critical values for df = 1..30.
const T95 := [12.706, 4.303, 3.182, 2.776, 2.571, 2.447, 2.365, 2.306, 2.262, 2.228, 2.201, 2.179, 2.160, 2.145, 2.131, 2.120, 2.110, 2.101, 2.093, 2.086, 2.080, 2.074, 2.069, 2.064, 2.060, 2.056, 2.052, 2.048, 2.045, 2.042]

class Flag extends RefCounted:
	var cancelled: bool = false

signal progressed
signal finished

var spec: Dictionary = {}
var queue: Array = []
var running: Array = []
var results: Array = []
var total: int = 0
var active: bool = false
var flag := Flag.new()
var started_ms: int = 0
var last_error: String = ""
var workers: int = clampi(OS.get_processor_count() - 2, 1, 8)
var measured_us_per_step: float = calibrated_cost()
var checkpoint_base: String = ""
var checkpoint_path: String = ""
var checkpoint_sequence: int = 0
var checkpoint_every: int = 5
var checkpoint_hashes: Dictionary = {}
var checkpoint_error: String = ""
var elapsed_before_s: float = 0.0
var finished_elapsed_s: float = -1.0
var heartbeat_ms: int = 0

static func cell_config(base: Dictionary, geometry: String, distance_m: float, level: String, moment: float, seed: int, gate_halfheight_r: float, tracers: int, as_experiment: bool = true) -> Dictionary:
	var c := base.duplicate(true)
	if level == "Storm2015":
		var selected := Omni.select_times(Omni.valid_rows(), [base.omni_selected_utc_s]) if base.has("omni_selected_utc_s") else {"rows": [Omni.peak(Omni.valid_rows())]}
		var event := {"error": selected.error} if selected.has("error") else Omni.apply_row(c, selected.rows[0])
		if event.has("error"): c["omni_error"] = event.error
		else: c = event.config; c["omni_utc_s"] = event.utc_s
	elif level in LEVELS:
		c = Config.wind_preset(c, level)
	c.source_mode = "Solar launch"
	c.start_at_arrival = true
	c.compute_backend = "Native CPU"
	c.species = "Protons"
	c.storm_enabled = false
	c.shield_on = true
	c.satellite_enabled = true
	c.placement = "Fixed axis"
	c.geometry = geometry
	c.sat_distance_m = distance_m
	c.sat_y_m = 0.0
	if geometry == "Toroidal":
		# Same-moment current loop of the source radius; the ideal toroid leaks no field.
		c.sat_ampere_turns = moment / (PI * c.sat_radius_m * c.sat_radius_m)
	elif geometry == "Custom":
		var scale: float = moment / maxf(Scaling.reference_moment(c), 1e-300)
		for source in c.custom_sources: source.moment_am2 *= scale
	else:
		c.sat_moment_am2 = moment
	c.seed = seed
	c.tracers = tracers
	c.dt_s = DT_S
	c.experiment_mode = as_experiment
	c.max_substeps = 65536 if as_experiment else 8192
	if as_experiment:
		c.satellite_absorbing = true
		c["collect_trapped_candidates"] = true
		c["validate_trapped_candidates"] = true
	c.substep_overflow = "retire"
	c.measurement_x_r = -1.05 if c.get("measurement_kind", "gate") == "planet_disk" else -1.1
	c.measurement_halfheight_r = 1.0 if c.get("measurement_kind", "gate") == "planet_disk" else gate_halfheight_r
	var r: float = c.radius_m
	c.domain_upstream_r = maxf(8.0, distance_m / r + 4.0)
	c.domain_downstream_r = 4.0
	var w := Scaling.upstream(c)
	var bubble: float = Scaling.bubble_radius(c, w.total_pressure_pa)
	var bubble_r: float = bubble / r if is_finite(bubble) else 0.0
	# A confined source must be downstream of its injection plane, including its nose.
	# Preserve the historical vacuum box for the unchanged-path regression.
	if c.field_model == "confined": c.domain_upstream_r = maxf(c.domain_upstream_r, distance_m / r + bubble_r + 4.0)
	var length_x: float = (c.domain_upstream_r + c.domain_downstream_r) * r
	var spread_r: float = length_x * w.thermal_speed_m_s / w.speed_m_s / r
	c.domain_halfheight_r = clampf(gate_halfheight_r + maxf(3.0 * spread_r, 2.0) + bubble_r, gate_halfheight_r + 2.0, 1000.0)
	if c.get("measurement_kind", "gate") == "planet_exposure":
		var mp: float = Confined.quiet_planet_radius(c)
		if is_finite(mp) and mp > 0:
			c.domain_upstream_r = maxf(c.domain_upstream_r, mp / r + 4.3)
			length_x = (c.domain_upstream_r + c.domain_downstream_r) * r
			spread_r = length_x * w.thermal_speed_m_s / w.speed_m_s / r
			c.domain_halfheight_r = minf(1000, mp * pow(2, Confined.ALPHA) / r + 0.3 + maxf(3.0 * spread_r, 2) + bubble_r)
	return c

## Warm-up until the inflow crosses the gate, then a measurement window sized
## for the requested number of baseline crossings.
static func timing_for(c: Dictionary, target_crossings: int) -> Dictionary:
	var dom := Config.domain(c)
	var u: float = c.speed_m_s
	var length_x: float = dom.xmax - dom.xmin
	var warm: float = 1.2 * (c.measurement_x_r * c.radius_m - dom.xmin) / u
	var rate: float = float(c.tracers) * u / length_x * c.measurement_halfheight_r * c.radius_m / dom.height
	if c.get("measurement_kind", "gate") == "planet_exposure":
		var r0: float = Confined.quiet_planet_radius(c)
		var width: float = 2.0 * (r0 * pow(2.0, Confined.ALPHA) + 0.3 * c.radius_m) if r0 > 0.0 and is_finite(r0) else NAN
		if c.storm_enabled:
			var model := Confined.new(c)
			width = model.exposure(1e12).projected_width_m
		rate = float(c.tracers) * u / length_x * width / (2.0 * dom.height)
	# A large box must not silently cap the requested statistical sample.
	var measure: float = maxf(float(target_crossings) / maxf(rate, 1e-12), 0.5 * length_x / u)
	return {"warm_s": warm, "measure_s": measure, "expected_off_crossings": rate * measure, "steps": ceili((warm + measure) / c.dt_s), "particle_steps": 2.0 * float(c.tracers) * ceilf((warm + measure) / c.dt_s)}

func build_cells(s: Dictionary) -> Array:
	var cells: Array = []
	var moments: Array = []
	for moment in s.moments:
		if not moment in moments: moments.append(moment)
	for geometry in s.geometries:
		for distance in s.distances_m:
			for level in s.levels:
				for moment in moments:
					if excluded(s, geometry, distance, level): continue
					var conditions: Array = s.get("conditions", []).duplicate(true)
					if conditions.is_empty():
						for model in (["vacuum", "confined"] if s.get("both_models", false) else [s.base.get("field_model", "vacuum")]):
							conditions.append({"field_model": model, "measurement_kind": s.base.get("measurement_kind", "gate"), "planet_field_enabled": s.base.planet_field_enabled})
					var event_times: Array = s.get("event_times", []) if level == "Storm2015" else []
					if event_times.is_empty(): event_times = [null]
					for condition in conditions:
						for event_time in event_times:
							var base: Dictionary = s.base.duplicate(true); base.merge(condition, true)
							if event_time != null: base["omni_selected_utc_s"] = event_time
							var template := cell_config(base, geometry, distance, level, moment, int(s.base.seed), s.gate_halfheight_r, s.get("tracers", DEFAULT_TRACERS))
							var error: String = template.get("omni_error", Config.validate(template))
							var event_row := Omni.select_times(Omni.valid_rows(), [template.get("omni_utc_s", 0)])
							var shue: float = Omni.shue_1998_rp(event_row.rows[0]) if level == "Storm2015" and not event_row.has("error") else NAN
							var timing := timing_for(template, s.get("target_crossings", DEFAULT_CROSSINGS))
							for k in range(int(s.get("seeds", DEFAULT_SEEDS))):
								var seed: int = (int(s.base.seed) + 7919 * k) % 2147483648
								var c := template.duplicate(true); c.seed = seed
								cells.append({"config": c, "timing": timing.duplicate(), "error": error,
									"meta": {"geometry": geometry, "distance_m": distance, "level": level, "moment": moment, "seed": seed, "seed_index": k, "expected_seeds": s.get("seeds", DEFAULT_SEEDS), "planet": c.planet, "planet_radius_m": c.radius_m, "distance_au": c.distance_au, "field_model": c.field_model, "measurement_kind": c.measurement_kind, "reconnection_entry": c.get("reconnection_entry", "off"), "shadow_pressure_enabled": c.get("shadow_pressure_enabled", false), "omni_utc_s": c.get("omni_utc_s", 0.0) if level == "Storm2015" else 0.0, "shue_rp": shue, "planet_field_enabled": c.planet_field_enabled, "preview": is_preview(s), "sample_label": sample_label(s)}})
	for i in range(cells.size()): cells[i].meta["cell_index"] = i
	return cells

static func excluded(s: Dictionary, geometry: String, distance: float, level: String) -> bool:
	for omit in s.get("exclude", []):
		if omit.get("geometry", geometry) == geometry and omit.get("distance_m", distance) == distance and omit.get("level", level) == level: return true
	return false

static func is_preview(s: Dictionary) -> bool:
	var reduced_reference: bool = s.get("reference_budget_reduced_seeds", false) and int(s.get("seeds", DEFAULT_SEEDS)) == 4
	return s.get("preview", false) or (s.get("seeds", DEFAULT_SEEDS) < DEFAULT_SEEDS and not reduced_reference) or s.get("target_crossings", DEFAULT_CROSSINGS) < DEFAULT_CROSSINGS or s.get("tracers", DEFAULT_TRACERS) < DEFAULT_TRACERS

static func sample_label(s: Dictionary) -> String:
	if is_preview(s): return "미리보기 · 정량 사용 불가"
	if s.get("reference_budget_reduced_seeds", false) and int(s.get("seeds", DEFAULT_SEEDS)) == 4: return "기준 실행 시간 제약 · seed 4개"
	return "정량 설정"

static func calibrated_cost() -> float:
	var data := IO.read_json("res://assets/research/shield-performance-calibration.json")
	if data.has("error") or data.get("processor", "") != OS.get_processor_name() or data.get("godot", "") != Engine.get_version_info().string: return 30.0
	var native_path := OS.get_executable_path().get_base_dir().path_join("solar_wind.dll") if OS.has_feature("template") else "res://native/bin/solar_wind.dll"
	if not FileAccess.file_exists(native_path) or data.get("native_sha256", "") != FileAccess.get_sha256(native_path): return 30.0
	var cost: float = data.get("microseconds_per_actual_particle_step", 30.0)
	return cost if is_finite(cost) and cost > 0.0 else 30.0

func estimate(s: Dictionary, microseconds_per_particle_step: float = -1.0) -> Dictionary:
	if microseconds_per_particle_step <= 0.0: microseconds_per_particle_step = calibrated_cost()
	var cells := build_cells(s)
	var work := 0.0
	var invalid := 0
	for cell in cells:
		if not cell.error.is_empty(): invalid += 1
		work += cell.timing.particle_steps * (3.0 if cell.config.get("shadow_pressure_enabled", false) else 1.0)
	var serial: float = work * microseconds_per_particle_step / 1e6
	# Native kernel calls are guarded by a process-wide lock; worker count does
	# not multiply kernel throughput. Retry costs are additional and uncertain.
	return {"cells": cells.size(), "invalid": invalid, "serial_s": serial, "wall_s": serial, "microseconds_per_particle_step": microseconds_per_particle_step, "assumption": "one measured standard cell on matching machine/build, otherwise 30 us; serialized native calls; up to 3 shadow iterations; numerical retries and trapped-particle validation not included", "first_error": cells.filter(func(cell): return not cell.error.is_empty()).map(func(cell): return cell.error).front() if invalid > 0 else ""}

func start(s: Dictionary) -> String:
	if active: return "이미 실험이 진행 중입니다."
	spec = s.duplicate(true)
	var cells := build_cells(spec)
	for cell in cells:
		if not cell.error.is_empty():
			return "조건 오류 (%s, %.0f Rp, %s): %s" % [cell.meta.geometry, cell.meta.distance_m / spec.base.radius_m, cell.meta.level, cell.error]
	if cells.is_empty(): return "조건을 하나 이상 선택하세요."
	queue = cells
	running.clear()
	results.clear()
	total = cells.size()
	flag = Flag.new()
	last_error = ""
	started_ms = Time.get_ticks_msec()
	elapsed_before_s = 0.0
	finished_elapsed_s = -1.0
	measured_us_per_step = calibrated_cost()
	checkpoint_base = spec.get("checkpoint_base", "")
	if checkpoint_base.is_empty(): checkpoint_base = Checkpoint.new_base()
	checkpoint_sequence = 0; checkpoint_every = maxi(1, int(spec.get("checkpoint_every", 5)))
	checkpoint_hashes = Checkpoint.fingerprints(); checkpoint_error = ""; checkpoint_path = ""
	heartbeat_ms = started_ms
	if not _save_checkpoint("running"): return checkpoint_error
	_log_checkpoint("start: %d cells" % total)
	if not checkpoint_error.is_empty(): return checkpoint_error
	active = true
	return ""

func resume(path: String = "") -> String:
	if active: return "이미 실험이 진행 중입니다."
	var source := Checkpoint.latest() if path.is_empty() else path
	if source.is_empty(): return "이어서 계산할 체크포인트가 없습니다."
	var hashes := Checkpoint.fingerprints()
	var saved := Checkpoint.read(source, hashes)
	if saved.has("error"): return saved.error
	var cells := build_cells(saved.spec)
	if cells.size() != saved.total: return "체크포인트와 현재 실험 칸 수가 다릅니다."
	var complete := {}
	for row in saved.results:
		if not row is Dictionary or not row.has("cell_index"): return "완료 칸의 인덱스가 없습니다."
		var index := int(row.cell_index)
		if index < 0 or index >= cells.size() or complete.has(index): return "완료 칸 인덱스가 중복되거나 범위를 벗어났습니다."
		if int(row.seed) != int(cells[index].meta.seed) or group_id(row) != group_id(cells[index].meta): return "완료 칸 조건이 저장된 계획과 다릅니다."
		complete[index] = true
	spec = saved.spec.duplicate(true); results = saved.results.duplicate(true)
	queue = cells.filter(func(cell): return not complete.has(int(cell.meta.cell_index)))
	running.clear(); total = cells.size(); flag = Flag.new(); last_error = ""
	started_ms = Time.get_ticks_msec(); elapsed_before_s = saved.elapsed_s; heartbeat_ms = started_ms; finished_elapsed_s = -1.0
	measured_us_per_step = calibrated_cost()
	checkpoint_base = saved.checkpoint_base; checkpoint_sequence = saved.sequence + 1; checkpoint_path = source
	checkpoint_every = maxi(1, int(spec.get("checkpoint_every", 5))); checkpoint_hashes = hashes; checkpoint_error = ""
	if queue.is_empty(): finished_elapsed_s = saved.elapsed_s
	if not _save_checkpoint("running" if not queue.is_empty() else "complete"): return checkpoint_error
	_log_checkpoint("resume: %d/%d cells" % [results.size(), total])
	if not checkpoint_error.is_empty(): return checkpoint_error
	active = not queue.is_empty()
	progressed.emit()
	if not active: call_deferred("_emit_finished")
	return ""

func _emit_finished() -> void:
	finished.emit()

func _save_checkpoint(status: String) -> bool:
	var saved := Checkpoint.write(checkpoint_base, checkpoint_sequence, spec, results, total, elapsed_s(), status, checkpoint_hashes)
	if saved.has("error"):
		checkpoint_error = saved.error; last_error = saved.error
		return false
	checkpoint_path = saved.path; checkpoint_sequence = saved.sequence + 1
	return true

func _log_checkpoint(message: String) -> void:
	var error := Checkpoint.log_line(checkpoint_base, message)
	if not error.is_empty(): checkpoint_error = error; last_error = error

func cancel() -> void:
	flag.cancelled = true

func _process(_delta: float) -> void:
	if not active: return
	for item in running.duplicate():
		if WorkerThreadPool.is_task_completed(item.task):
			WorkerThreadPool.wait_for_task_completion(item.task)
			running.erase(item)
			var row: Dictionary = item.job.result
			if row.get("error", "") == "cancelled": continue
			results.append(row)
			if row.get("particle_steps", 0.0) > 0.0:
				var sample: float = row.wall_s * 1e6 / row.particle_steps
				measured_us_per_step = sample if results.size() == 1 else lerpf(measured_us_per_step, sample, 0.3)
			if row.has("error") and last_error.is_empty(): last_error = row.error
			if results.size() % checkpoint_every == 0 and not _save_checkpoint("running"): flag.cancelled = true
			progressed.emit()
	if Time.get_ticks_msec() - heartbeat_ms >= 60000:
		heartbeat_ms = Time.get_ticks_msec()
		_log_checkpoint("heartbeat: %d/%d cells; %d queued; %d running" % [results.size(), total, queue.size(), running.size()])
		if not checkpoint_error.is_empty(): flag.cancelled = true
		if not _save_checkpoint("running"): flag.cancelled = true
	while not flag.cancelled and running.size() < workers and not queue.is_empty():
		var cell: Dictionary = queue.pop_front()
		var job := CellJob.new()
		job.config = cell.config; job.timing = cell.timing; job.meta = cell.meta; job.flag = flag
		running.append({"job": job, "task": WorkerThreadPool.add_task(job.run, false, "Shield experiment cell")})
	if running.is_empty() and (queue.is_empty() or flag.cancelled):
		finished_elapsed_s = elapsed_s()
		active = false
		queue.clear()
		var status := "cancelled" if flag.cancelled else "complete"
		if not _save_checkpoint(status): status = "checkpoint error"
		_log_checkpoint("%s: %d/%d cells" % [status, results.size(), total])
		finished.emit()

func _exit_tree() -> void:
	flag.cancelled = true
	for item in running: WorkerThreadPool.wait_for_task_completion(item.task)

func elapsed_s() -> float:
	return finished_elapsed_s if finished_elapsed_s >= 0.0 else elapsed_before_s + float(Time.get_ticks_msec() - started_ms) / 1000.0

func eta_remaining_s() -> float:
	var work := 0.0
	for cell in queue: work += cell.timing.particle_steps * (3.0 if cell.config.get("shadow_pressure_enabled", false) else 1.0)
	for item in running: work += item.job.timing.particle_steps * (3.0 if item.job.config.get("shadow_pressure_enabled", false) else 1.0)
	return work * measured_us_per_step / 1e6

static func t95(df: int) -> float:
	return T95[clampi(df, 1, T95.size()) - 1] if df > 0 else NAN

static func counting_interval(eta: float, off: int, on: int) -> Dictionary:
	if not is_finite(eta) or off <= 0: return {"low_pct": NAN, "high_pct": NAN}
	var ratio: float = 1 - eta / 100
	var half: float = 196 * sqrt(maxf(on, 1) / (float(off) * off) + ratio * ratio / off)
	return {"low_pct": eta - half, "high_pct": eta + half}

static func group_id(row: Dictionary, with_moment: bool = true) -> String:
	var id := "%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s" % [row.geometry, str(row.distance_m), row.level, row.get("field_model", "vacuum"), row.get("measurement_kind", "gate"), row.get("reconnection_entry", "off"), str(row.get("shadow_pressure_enabled", false)), str(row.get("planet_field_enabled", false)), str(row.get("comparison", false)), str(row.get("omni_utc_s", 0)), row.get("planet", "Earth"), str(row.get("planet_radius_m", 6371000.0)), str(row.get("distance_au", 1.0))]
	return id + "|" + str(row.moment) if with_moment else id

## Mean, 95% CI over seeds; one seed falls back to counting statistics.
static func aggregate(rows: Array, key: String = "eta_particle_pct") -> Array:
	var groups := {}
	for row in rows:
		var id := group_id(row)
		if not groups.has(id): groups[id] = {"geometry": row.geometry, "distance_m": row.distance_m, "level": row.level, "moment": row.moment, "planet": row.get("planet", "Earth"), "planet_radius_m": row.get("planet_radius_m", 6371000.0), "distance_au": row.get("distance_au", 1.0), "field_model": row.get("field_model", "vacuum"), "measurement_kind": row.get("measurement_kind", "gate"), "reconnection_entry": row.get("reconnection_entry", "off"), "shadow_pressure_enabled": row.get("shadow_pressure_enabled", false), "omni_utc_s": row.get("omni_utc_s", 0), "planet_field_enabled": row.get("planet_field_enabled", false), "comparison": row.get("comparison", false), "values": [], "off_crossings": 0, "on_crossings": 0, "excluded_numerical_cells": 0, "error_cells": 0, "expected_seeds": row.get("expected_seeds", 1), "sample_label": row.get("sample_label", ""), "preview": false}
		if row.has("error"): groups[id].error_cells += 1; continue
		var quality: bool = row.get("numerically_reliable", true) and row.get("shadow_converged", true)
		if not quality: groups[id].excluded_numerical_cells += 1
		groups[id].preview = groups[id].preview or row.get("preview", false)
		var value: float = row.get(key, NAN)
		if quality:
			if is_finite(value): groups[id].values.append(value)
			groups[id].off_crossings += int(row.get("off_surface_samples", 0) if key == "eta_surface_energy_pct" else row.off_crossings)
			groups[id].on_crossings += int(row.get("on_surface_samples", 0) if key == "eta_surface_energy_pct" else row.on_crossings)
	var out: Array = []
	for id in groups:
		var g: Dictionary = groups[id]
		g["metric_key"] = key
		var n: int = g.values.size()
		var mean := NAN
		var half := NAN
		var count_half := NAN
		if n > 0:
			mean = 0.0
			for v in g.values: mean += v
			mean /= n
		if n >= 2:
			var ss := 0.0
			for v in g.values: ss += (v - mean) * (v - mean)
			half = t95(n - 1) * sqrt(ss / (n - 1)) / sqrt(n)
		if n >= 1 and g.off_crossings > 0:
			var ratio: float = 1.0 - mean / 100.0
			# A zero ON count still has counting uncertainty; never publish [100,100].
			count_half = 196.0 * sqrt(maxf(g.on_crossings, 1) / (float(g.off_crossings) * g.off_crossings) + ratio * ratio / g.off_crossings)
			if n == 1: half = count_half
		g.erase("values")
		g.merge({"seeds": n, "mean_pct": mean, "ci_low_pct": mean - half, "ci_high_pct": mean + half, "counting_ci_low_pct": mean - count_half, "counting_ci_high_pct": mean + count_half, "display_ci_low_pct": mean - half, "display_ci_high_pct": mean + half, "eligible_minimum": not g.preview and g.excluded_numerical_cells == 0 and g.error_cells == 0 and n >= g.expected_seeds, "ci_method": "Student t over seeds" if n >= 2 else "counting (Poisson) approximation"})
		out.append(g)
	out.sort_custom(func(a, b):
		if a.geometry != b.geometry: return a.geometry < b.geometry
		if a.distance_m != b.distance_m: return a.distance_m < b.distance_m
		if a.level != b.level: return LEVELS.find(a.level) < LEVELS.find(b.level)
		if a.field_model != b.field_model: return a.field_model < b.field_model
		if a.measurement_kind != b.measurement_kind: return a.measurement_kind < b.measurement_kind
		return a.moment < b.moment)
	return out

## Smallest tested moment whose CI lower bound reaches the target, plus a
## log-interpolated crossing of the mean.
static func minimum_moments(agg: Array, target_pct: float) -> Array:
	var groups := {}
	for row in agg:
		var id := group_id(row, false)
		if not groups.has(id): groups[id] = []
		groups[id].append(row)
	var out: Array = []
	for id in groups:
		var rows: Array = groups[id]
		rows.sort_custom(func(a, b): return a.moment < b.moment)
		var conservative := NAN
		var interpolated := NAN
		var valid_points := 0
		var excluded_points := 0
		var mean_reached := false
		for i in range(rows.size()):
			if not rows[i].get("eligible_minimum", true): excluded_points += 1; continue
			if is_finite(rows[i].mean_pct): valid_points += 1
			if is_finite(rows[i].mean_pct) and rows[i].mean_pct >= target_pct: mean_reached = true
			if is_nan(conservative) and is_finite(rows[i].ci_low_pct) and rows[i].ci_low_pct >= target_pct:
				conservative = rows[i].moment
			if is_nan(interpolated) and is_finite(rows[i].mean_pct) and rows[i].mean_pct >= target_pct:
				if i == 0: interpolated = rows[i].moment
				elif rows[i - 1].get("eligible_minimum", true) and is_finite(rows[i - 1].mean_pct):
					var a: Dictionary = rows[i - 1]
					var f: float = clampf((target_pct - a.mean_pct) / maxf(rows[i].mean_pct - a.mean_pct, 1e-12), 0.0, 1.0)
					interpolated = exp(lerpf(log(a.moment), log(rows[i].moment), f))
		var status := "도달" if is_finite(conservative) else ("평균만 도달 · 불확실" if is_finite(interpolated) else "시험 범위에서 미도달")
		if mean_reached and not is_finite(conservative) and not is_finite(interpolated): status = "평균만 도달 · 보간 불가"
		if valid_points == 0: status = "기준 통과 없음 · N/A"
		if excluded_points > 0: status += " · %d점 제외(수치/표본/미리보기)" % excluded_points
		out.append({"geometry": rows[0].geometry, "distance_m": rows[0].distance_m, "level": rows[0].level, "target_pct": target_pct,
			"planet": rows[0].get("planet", "Earth"), "planet_radius_m": rows[0].get("planet_radius_m", 6371000.0), "distance_au": rows[0].get("distance_au", 1.0), "field_model": rows[0].get("field_model", "vacuum"), "measurement_kind": rows[0].get("measurement_kind", "gate"), "reconnection_entry": rows[0].get("reconnection_entry", "off"), "shadow_pressure_enabled": rows[0].get("shadow_pressure_enabled", false), "omni_utc_s": rows[0].get("omni_utc_s", 0), "planet_field_enabled": rows[0].get("planet_field_enabled", false), "comparison": rows[0].get("comparison", false), "excluded_points": excluded_points, "min_moment_ci": conservative, "min_moment_mean": interpolated, "max_tested": rows.back().moment, "status": status})
	return out

func export_results(target_pct: float) -> Dictionary:
	var base: String = spec.get("export_base", IO.directory().path_join("shield-experiment-" + IO.stamp()))
	var metric: String = spec.get("metric_key", "eta_particle_pct")
	var agg := aggregate(results, metric)
	var disk_agg := aggregate(results, "eta_disk_particle_pct")
	var surface_agg := aggregate(results, "eta_surface_energy_pct")
	var mins := minimum_moments(agg, target_pct)
	for row in mins:
		row["metric_key"] = metric
		var theory_base: Dictionary = spec.base.duplicate(true)
		if row.get("omni_utc_s", 0) > 0: theory_base["omni_selected_utc_s"] = row.omni_utc_s
		var c := cell_config(theory_base, row.geometry, row.distance_m, row.level, 1e16, spec.base.seed, spec.gate_halfheight_r, spec.tracers)
		row["theory_required_moment"] = Scaling.summary(c, c.measurement_halfheight_r * c.radius_m).required_moment
		row["overflow_warning"] = false
		for cell in results:
			if not cell.has("error") and group_id(cell, false) == group_id(row, false):
				row.overflow_warning = row.overflow_warning or cell.get("overflow_retired", 0) > 0.05 * (cell.off_crossings + cell.on_crossings)
	var tables := {"-cells.csv": results, "-summary.csv": agg, "-minimum.csv": mins, "-disk-summary.csv": disk_agg, "-surface-summary.csv": surface_agg}
	for suffix in tables:
		var rows: Array = tables[suffix]
		var file := FileAccess.open(base + suffix, FileAccess.WRITE)
		if file == null: return {"error": "CSV를 쓸 수 없습니다: " + base + suffix}
		var keys: Array = []
		for row in rows:
			for key in row:
				if not key in keys: keys.append(key)
		file.store_csv_line(PackedStringArray(keys))
		for row in rows:
			var values := PackedStringArray()
			for key in keys:
				var v: Variant = row.get(key, "")
				values.append("" if v is float and not is_finite(v) else JSON.stringify(IO.clean_json(v), "", true, true) if v is Dictionary or v is Array else str(v))
			file.store_csv_line(values)
		file.flush()
		if file.get_error() != OK: return {"error": "CSV 쓰기 실패: " + base + suffix}
	var data := IO.metadata(spec.base)
	data["shield_experiment"] = {"spec": spec, "cells": results, "summary": agg, "disk_summary": disk_agg, "surface_summary": surface_agg, "selected_metric": metric, "minimum_moments": mins, "elapsed_s": elapsed_s(),
		"method": {"measurement": "paired OFF/ON selected measurement_kind after warm-up; gate: first +x plane crossing / area-time; planet_exposure: first inward dayside Shue radial-offset crossing / integrated curve-length-time; common random numbers per seed", "ci": "95% Student t over seeds; single seed uses counting approximation; separate raw counting_ci columns retained",
			"wind_levels": "steady presets (Config.WIND), no CME slab", "dt_s": DT_S, "domain": "auto: sunward extent = distance + 4 Rp, half-height covers gate, 3σ thermal spread and bubble"},
			"limits": ["2D3V prescribed field; no self-consistent currents", "eta is the selected local first-crossing observable", "see regime classification for applicability"], "preview": is_preview(spec), "sample_label": sample_label(spec)}
	var msg := IO.write_json(base + ".json", data)
	return {"error": msg} if not msg.is_empty() else {"base": base}
