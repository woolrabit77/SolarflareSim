extends SceneTree
const Config = preload("res://scripts/model/config.gd")
const Fields = preload("res://scripts/physics/fields.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const Job = preload("res://scripts/shield/cell_job.gd")
const Simulation = preload("res://scripts/controller/simulation.gd")
const IO = preload("res://scripts/controller/data_io.gd")
const Scaling = preload("res://scripts/shield/scaling.gd")
var passed := 0
var failed := 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, label: String) -> void:
	if ok: passed += 1
	else: failed += 1; printerr("FAIL: " + label)
func run() -> void:
	var earth := Config.defaults(); earth.planet_field_enabled = false
	var off_theory := Scaling.summary(earth, earth.radius_m)
	check(is_finite(off_theory.planet_standoff_m) and not off_theory.inside_planet_magnetosphere and off_theory.regime.notes.all(func(note): return not note.contains("직접 노출되지 않습니다")), "hypothetical Earth field does not imply an active magnetosphere when the field is off")
	var mars := Config.planet(earth, "Mars")
	var venus := Config.planet(earth, "Venus")
	check(mars.radius_m == 3.3895e6 and mars.distance_au == 1.5237 and venus.radius_m == 6.0518e6 and venus.distance_au == 0.7233, "planet choices use existing radii and heliocentric distances")
	var custom := Config.planet(mars, "Custom"); custom.radius_m = 4e6; custom.distance_au = 0.9
	check(Config.validate(custom).is_empty() and custom.planet == "Custom", "custom planet preserves editable physical values")
	mars.source_mode = "Local boundary"
	var wind: Dictionary = Fields.new(mars).wind(0.0)
	check(absf(wind.density / (mars.density_1au_m3 / pow(mars.distance_au, 2.0)) - 1.0) < 1e-12, "planet distance uses the existing solar-wind scaling")
	var surface := Job.surface_flux([{"energy_j": 20.0, "samples": 2}, {"energy_j": 10.0, "samples": 1}], 10.0, 5.0)
	check(surface.samples == 3 and absf(surface.flux_w_m2 - 30.0 / (2.0 * PI * 10.0 * 5.0)) < 1e-12, "surface energy uses total weighted impact energy per arc-length and time")
	check(is_nan(Job.surface_flux([], 10.0, 0.0).flux_w_m2), "zero measurement time is undefined")
	earth.measurement_kind = "planet_disk"
	var c := Experiment.cell_config(earth, "Dipole", 12.0 * earth.radius_m, "Quiet", 0.0, earth.seed, 2.0, 80)
	check(Config.validate(c).is_empty() and c.measurement_x_r == -1.05 and c.measurement_halfheight_r == 1.0, "planet disk uses the exact requested position and half-height")
	var real := Job.run_cell(c, Experiment.timing_for(c, 40), null)
	check(not real.has("error") and real.off_crossings > 0 and real.off_surface_samples > 0, "real paired cell measures both disk and surface impacts")
	check(absf(real.eta_disk_particle_pct) < 1e-9 and absf(real.eta_surface_energy_pct) < 1e-9, "zero satellite moment gives identical paired disk and surface metrics")
	check(real.off_surface_latitudes.size() == 18 and real.on_surface_latitudes.size() == 18, "surface latitude energy distributions are retained in each cell")
	var recording := Simulation.new(c)
	recording.start_recording(); recording.step(); recording.recording = false
	var recording_path := ProjectSettings.globalize_path("res://.scratch/shield-experiments/disk-recording.json")
	check(IO.save_recording(recording_path, recording).is_empty() and not IO.load_recording(recording_path).has("error"), "disk measurement recordings can be saved and reopened")
	var first := {"geometry": "Dipole", "distance_m": 1.0, "level": "Quiet", "moment": 1.0, "eta_disk_particle_pct": 20.0, "eta_surface_energy_pct": 80.0, "off_crossings": 100, "on_crossings": 80, "off_surface_samples": 100, "on_surface_samples": 20}
	var second := first.duplicate(); second.moment = 10.0; second.eta_disk_particle_pct = 80.0; second.eta_surface_energy_pct = 20.0; second.on_crossings = 20; second.on_surface_samples = 80
	var disk_min: float = Experiment.minimum_moments(Experiment.aggregate([first, second], "eta_disk_particle_pct"), 50.0)[0].min_moment_ci
	var surface_min: float = Experiment.minimum_moments(Experiment.aggregate([first, second], "eta_surface_energy_pct"), 50.0)[0].min_moment_ci
	check(disk_min == 10.0 and surface_min == 1.0, "minimum moment uses the selected metric and its own event counts")
	var other := first.duplicate(); other["planet"] = "Mars"; other["planet_radius_m"] = mars.radius_m; other["distance_au"] = mars.distance_au
	check(Experiment.aggregate([first, other], "eta_disk_particle_pct").size() == 2, "results from different planets cannot share a statistical group")
	print("VERIFICATION: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)
