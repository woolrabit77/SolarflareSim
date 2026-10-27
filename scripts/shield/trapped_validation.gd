extends RefCounted
## A bounded diagnostic, not a proof of permanent physical confinement.
## No sample may be reclassified unless every sampled trajectory terminates.
const Particle = preload("res://scripts/physics/particle_engine.gd")
const MINIMUM_SAMPLES := 100
const MAX_REACH_FRACTION := 0.01

static func assess(total: int, completed: int, reached: int) -> Dictionary:
	var result := {"samples": total, "completed": completed, "reached": reached, "reach_fraction": float(reached) / total if total > 0 else NAN, "accepted": false, "status": "표본 부족"}
	if total < MINIMUM_SAMPLES: return result
	if completed != total: result.status = "추적 미완료"; return result
	if reached < 0 or reached > completed: result.status = "결과 오류"; return result
	result.accepted = result.reach_fraction <= MAX_REACH_FRACTION
	result.status = "검증 통과" if result.accepted else "측정면 도달률 초과"
	return result

## Each candidate starts at its actual overflow position and time. A trajectory
## terminates only on measurement, physical absorption, or domain exit. The
## simulation's numerical residence cutoff and wall limit are unresolved, not
## evidence of trapping. The wall limit prevents a diagnostic from hanging.
static func trace(c: Dictionary, samples: Array, flag: RefCounted, wall_limit_s: float = 60.0) -> Dictionary:
	if samples.size() < MINIMUM_SAMPLES: return assess(samples.size(), 0, 0)
	var settings := c.duplicate(true)
	settings.dt_s = c.dt_s / 8.0; settings.max_substeps = 65536
	settings.experiment_mode = true; settings.substep_overflow = "retire"
	settings["collect_trapped_candidates"] = false
	settings["batch_discard_on_error"] = false
	var engine := Particle.new(settings, true)
	engine.particles.clear()
	var domain: Dictionary = engine.fields.domain()
	var outcomes: Array = []; var completed := 0; var reached := 0
	var started := Time.get_ticks_usec()
	for sample in samples:
		var p: Dictionary = sample.particle.duplicate(true)
		p.p = PackedFloat64Array(p.p); p.v = PackedFloat64Array(p.v); p.initial_v = PackedFloat64Array(p.initial_v)
		var epoch: float = sample.time_s
		var outcome := "unresolved"
		if not engine.inside_satellite_boundary(p.p, epoch):
			outcome = "invalid origin"
		elif p.measured:
			outcome = "reached"
		else:
			var cutoff: float = p.get("born_time_s", epoch) + engine.residence_limit_s()
			while epoch < cutoff:
				if (flag != null and flag.cancelled) or float(Time.get_ticks_usec() - started) / 1e6 >= wall_limit_s: break
				engine.time_s = epoch
				var result: Dictionary
				if engine.accelerator.enabled(settings):
					var rows: Array = engine.accelerator.advance(settings, domain, [p], epoch)
					result = rows[0] if not rows.is_empty() else {"error": "empty native result"}
				else: result = engine.advance_particle(p, settings.dt_s)
				if result.has("error"): break
				p = result.particle
				if p.measured or result.get("count", 0) > 0: outcome = "reached"; break
				if result.get("satellite_hit", false): outcome = "satellite absorption"; break
				if result.get("hit", false): outcome = "planet absorption"; break
				if result.get("overflow", false): break
				if not result.alive: outcome = "domain exit"; break
				epoch += settings.dt_s
		if outcome in ["reached", "satellite absorption", "planet absorption", "domain exit"]: completed += 1
		if outcome == "reached": reached += 1
		outcomes.append({"id": p.id, "start_s": sample.time_s, "end_s": epoch, "outcome": outcome})
	var summary := assess(samples.size(), completed, reached)
	summary.merge({"dt_s": settings.dt_s, "max_substeps": settings.max_substeps, "wall_s": float(Time.get_ticks_usec() - started) / 1e6, "wall_limit_s": wall_limit_s, "outcomes": outcomes, "scope": "same-cell first 100 inside-boundary overflow states; incomplete or numerical residence cutoff never counts as trapped"})
	return summary
