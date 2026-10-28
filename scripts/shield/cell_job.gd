extends RefCounted
## One isolated paired OFF/ON run. Executes on a worker thread only.
const Simulation = preload("res://scripts/controller/simulation.gd")
const ShadowPressure = preload("res://scripts/shield/shadow_pressure.gd")
const TrappedValidation = preload("res://scripts/shield/trapped_validation.gd")
var config: Dictionary
var timing: Dictionary
var meta: Dictionary
var flag: RefCounted
var result: Dictionary = {}

## Two meridian semicircles extruded by 1 m, matching ParticleEngine.latitude_rows.
static func surface_flux(latitude_rows: Array, radius_m: float, seconds: float) -> Dictionary:
	var energy := 0.0; var samples := 0
	for bin in latitude_rows:
		energy += float(bin.get("energy_j", 0.0)); samples += int(bin.get("samples", 0))
	var area_time := 2.0 * PI * radius_m * seconds
	return {"energy_j": energy, "samples": samples, "area_time_m2_s": area_time, "flux_w_m2": energy / area_time if area_time > 0.0 else NAN}

func run() -> void:
	if config.get("shadow_pressure_enabled", false):
		result = ShadowPressure.run(config, timing, flag, func(c, w, f): return run_reliable(c, w, f))
	else:
		result = run_reliable(config, timing, flag)
	result.merge(meta)

## Re-run the same paired seed/window at dt/2, at most twice. The low-level
## run_cell remains available for reproducing the original vacuum baseline.
static func run_reliable(c: Dictionary, window: Dictionary, cancel_flag: RefCounted, attempt: Callable = Callable()) -> Dictionary:
	var settings := c.duplicate(true)
	var history: Array = []; var total_wall := 0.0; var total_work := 0
	var row: Dictionary = {}
	for retry in range(3):
		if cancel_flag != null and cancel_flag.cancelled: return {"error": "cancelled", "attempts": history}
		row = attempt.call(settings, window, cancel_flag) if attempt.is_valid() else run_cell(settings, window, cancel_flag)
		if row.has("error"): return row
		var crossings: int = row.off_crossings + row.on_crossings
		var ratio: float = float(row.overflow_retired) / crossings if crossings > 0 else (INF if row.overflow_retired > 0 else 0.0)
		total_wall += row.get("wall_s", 0.0); total_work += row.get("particle_steps", 0)
		var record := {"dt_s": settings.dt_s, "retired": row.overflow_retired, "crossings": crossings, "retirement_ratio": ratio,
			"raw_retired": row.get("overflow_retired_raw", row.overflow_retired), "satellite_trapped": row.get("satellite_trapped", 0),
			"satellite_boundary_overflows": row.get("satellite_boundary_overflows", 0), "trapped_validation": row.get("trapped_validation", {})}
		if not row.get("trapped_validation_samples", []).is_empty(): record["trapped_validation_samples"] = row.trapped_validation_samples
		history.append(record)
		row.merge({"final_dt_s": settings.dt_s, "retirement_ratio": ratio, "retry_count": retry, "numerically_reliable": ratio <= 0.05, "numerical_status": "정상" if ratio <= 0.05 else "수치 신뢰 부족"}, true)
		if ratio <= 0.05: break
		settings.dt_s *= 0.5
	row["attempts"] = history; row["wall_s"] = total_wall; row["particle_steps"] = total_work
	return row

## Warm-up until the inflow reaches the gate, reset both branches' counters,
## then measure for a fixed physical window.
static func run_cell(c: Dictionary, timing: Dictionary, flag: RefCounted) -> Dictionary:
	var started := Time.get_ticks_usec()
	var batch_config := c.duplicate(true)
	# A failed cell is discarded, so its private native state need not be copied
	# for rollback. The regular engine path keeps its original transaction rule.
	batch_config["batch_discard_on_error"] = true
	var sim := Simulation.new(batch_config)
	if not sim.last_error.is_empty():
		return {"error": sim.last_error}
	var measure_start: float = sim.on.time_s + timing.warm_s
	var stop: float = measure_start + timing.measure_s
	var measuring := false
	var particle_steps := 0
	var use_multi: bool = c.get("batch_native_enabled", true) and not c.storm_enabled and c.compute_backend == "Native CPU"
	while sim.on.time_s < stop - 1e-9:
		if flag != null and flag.cancelled:
			return {"error": "cancelled"}
		if not measuring and sim.on.time_s >= measure_start - 1e-9:
			sim.off.start_measurement(sim.on.time_s)
			sim.on.start_measurement(sim.on.time_s)
			measuring = true
		if sim.in_transit():
			sim.advance_transit(minf(sim.next_source_event(), stop))
		else:
			if use_multi:
				var boundary: float = stop if measuring else minf(stop, measure_start)
				var epoch: float = sim.on.time_s; var steps := 0
				while steps < 64 and epoch < boundary - 1e-9: steps += 1; epoch += c.dt_s
				if steps > 0:
					var before: Dictionary = sim.off.checkpoint()
					var off_batch: Dictionary = sim.off.step_many(steps)
					if off_batch.has("error"): return {"error": off_batch.error}
					if off_batch.get("fallback", false): sim.off.flush_batch_particles(); sim.on.flush_batch_particles(); use_multi = false; continue
					var on_batch: Dictionary = sim.on.step_many(steps)
					if on_batch.has("error"): return {"error": on_batch.error}
					if on_batch.get("fallback", false): sim.off.restore_checkpoint(before); sim.off.flush_batch_particles(); sim.on.flush_batch_particles(); use_multi = false; continue
					particle_steps += int(off_batch.particle_steps) + int(on_batch.particle_steps)
					continue
			var population: int = sim.off.particles.size() + sim.on.particles.size()
			var injected: int = sim.off.injected_tracers + sim.on.injected_tracers
			var expired: int = sim.off.expired_tracers + sim.on.expired_tracers
			# Batch cells need only final counters. Skip per-step UI history and the
			# paired rollback checkpoint: a failing cell is discarded in its entirety.
			# Both branches still execute the identical ParticleEngine.step integrator.
			if not sim.off.step(): return {"error": sim.off.last_error}
			if not sim.on.step(): return {"error": sim.on.last_error}
			particle_steps += population + sim.off.injected_tracers + sim.on.injected_tracers - injected - (sim.off.expired_tracers + sim.on.expired_tracers - expired)
	sim.off.flush_batch_particles(); sim.on.flush_batch_particles()
	var off_n: float = sim.off.measured_number
	var on_n: float = sim.on.measured_number
	var off_row: Dictionary = sim.off.telemetry()
	var on_row: Dictionary = sim.on.telemetry()
	var use_flux: bool = c.get("shadow_pressure_enabled", false)
	var off_particle_flux: float = off_row.particle_flux_m2_s
	var on_particle_flux: float = on_row.particle_flux_m2_s
	var off_energy_flux: float = off_row.energy_flux_w_m2
	var on_energy_flux: float = on_row.energy_flux_w_m2
	var off_r0: float = sim.off.fields.confinement.radii_at(sim.off.time_s)[0] if sim.off.fields.confinement != null else NAN
	var on_r0: float = sim.on.fields.confinement.radii_at(sim.on.time_s)[0] if sim.on.fields.confinement != null else NAN
	var off_latitude: Array = sim.off.latitude_rows()
	var on_latitude: Array = sim.on.latitude_rows()
	var off_surface := surface_flux(off_latitude, c.radius_m, off_row.measurement_elapsed_s)
	var on_surface := surface_flux(on_latitude, c.radius_m, on_row.measurement_elapsed_s)
	var disk_eta: float = (1.0 - on_particle_flux / off_particle_flux) * 100.0 if c.get("measurement_kind", "gate") == "planet_disk" and off_particle_flux > 0.0 else NAN
	var surface_eta: float = (1.0 - on_surface.flux_w_m2 / off_surface.flux_w_m2) * 100.0 if off_surface.flux_w_m2 > 0.0 else NAN
	var validation := TrappedValidation.assess(sim.on.satellite_overflow_samples.size(), 0, 0)
	if c.get("validate_trapped_candidates", false) and sim.on.satellite_overflow_samples.size() >= TrappedValidation.MINIMUM_SAMPLES:
		validation = TrappedValidation.trace(c, sim.on.satellite_overflow_samples, flag)
	if flag != null and flag.cancelled: return {"error": "cancelled"}
	var raw_retired: int = sim.off.overflow_retired + sim.on.overflow_retired
	var trapped: int = sim.on.satellite_boundary_unmeasured_overflows if validation.accepted else 0
	var result := {"off_number": off_n, "on_number": on_n, "off_energy_j": sim.off.measured_energy_j, "on_energy_j": sim.on.measured_energy_j,
		"off_crossings": sim.off.measured_tracers, "on_crossings": sim.on.measured_tracers, "off_impacts": sim.off.impacts, "on_impacts": sim.on.impacts, "overflow_retired": raw_retired - trapped,
		"off_satellite_impacts": sim.off.satellite_impacts, "on_satellite_impacts": sim.on.satellite_impacts,
		"overflow_retired_raw": raw_retired, "satellite_boundary_overflows": sim.on.satellite_boundary_overflows, "satellite_trapped": trapped,
		"trapped_validation": validation, "trapped_validation_samples": sim.on.serialized_overflow_samples(),
		"eta_particle_pct": (1.0 - on_particle_flux / off_particle_flux) * 100.0 if use_flux and off_particle_flux > 0.0 else ((1.0 - on_n / off_n) * 100.0 if not use_flux and off_n > 0.0 else NAN),
		"eta_energy_pct": (1.0 - on_energy_flux / off_energy_flux) * 100.0 if use_flux and off_energy_flux > 0.0 else ((1.0 - sim.on.measured_energy_j / sim.off.measured_energy_j) * 100.0 if not use_flux and sim.off.measured_energy_j > 0.0 else NAN),
		"eta_disk_particle_pct": disk_eta, "eta_surface_energy_pct": surface_eta,
		"off_surface_energy_j": off_surface.energy_j, "on_surface_energy_j": on_surface.energy_j,
		"off_surface_energy_flux_w_m2": off_surface.flux_w_m2, "on_surface_energy_flux_w_m2": on_surface.flux_w_m2,
		"off_surface_samples": off_surface.samples, "on_surface_samples": on_surface.samples,
		"off_surface_latitudes": off_latitude, "on_surface_latitudes": on_latitude,
		"measure_s": timing.measure_s, "warm_s": timing.warm_s, "domain_halfheight_r": c.domain_halfheight_r,
		"particle_steps": particle_steps, "planet_field_enabled": c.planet_field_enabled,
		"field_model": c.get("field_model", "vacuum"), "measurement_kind": c.get("measurement_kind", "gate"), "reconnection_entry": c.get("reconnection_entry", "off"), "shadow_pressure_enabled": c.get("shadow_pressure_enabled", false),
		"off_number_sq": sim.off.measured_number_sq, "on_number_sq": sim.on.measured_number_sq,
		"off_entry": sim.off.entry_summary(), "on_entry": sim.on.entry_summary(),
		"off_particle_flux_m2_s": off_row.particle_flux_m2_s, "on_particle_flux_m2_s": on_row.particle_flux_m2_s,
		"off_energy_flux_w_m2": off_energy_flux, "on_energy_flux_w_m2": on_energy_flux,
		"off_probe_number_flux_m2_s": off_row.probe_number_flux_m2_s, "on_probe_number_flux_m2_s": on_row.probe_number_flux_m2_s,
		"off_probe_momentum_flux_pa": off_row.probe_momentum_flux_pa, "on_probe_momentum_flux_pa": on_row.probe_momentum_flux_pa,
		"off_probe_crossings": off_row.probe_crossings, "on_probe_crossings": on_row.probe_crossings,
		"off_standoff_m": off_r0, "on_standoff_m": on_r0,
		"measurement_area_m2": off_row.measurement_area_m2, "area_time_m2_s": sim.off.measured_area_time,
		"on_area_time_m2_s": sim.on.measured_area_time,
		"wall_s": float(Time.get_ticks_usec() - started) / 1e6, "backend": sim.on.accelerator.backend_label}
	if c.get("profile_multi", false): result["profile_kernel_s"] = float(sim.off.accelerator.multi_kernel_us + sim.on.accelerator.multi_kernel_us) / 1e6
	return result
