extends SceneTree
## Synthetic straight trajectories test the public engine's accounting, not
## the physical realism of the resulting magnetosphere.
const Config = preload("res://scripts/model/config.gd")
const ParticleEngine = preload("res://scripts/physics/particle_engine.gd")
const EM = preload("res://scripts/physics/em.gd")
const Simulation = preload("res://scripts/controller/simulation.gd")
const IO = preload("res://scripts/controller/data_io.gd")
var passed := 0
var failed := 0

func _initialize() -> void: run.call_deferred()

func check(value: bool, name: String) -> void:
	if value:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: " + name)

func fixture(backend: String) -> RefCounted:
	var c := Config.defaults()
	c.source_mode = "Local boundary"
	c.field_model = "confined"
	c.measurement_kind = "planet_exposure"
	c.compute_backend = backend
	c.satellite_enabled = false
	c.tracers = 0 # Only the two controlled test particles are present.
	c.dt_s = 10.0
	c.max_substeps = 8192
	var engine := ParticleEngine.new(c, false)
	var r0: float = engine.fields.confinement.planet_r0[0]
	var velocity := EM.vec(12e6, 0, 0)
	for test in [[0.0, 2.0], [2.0, 3.0]]:
		engine.particles.append({"id": engine.particles.size(), "born_time_s": 0.0, "p": EM.vec(-r0 - 0.6 * c.radius_m, test[0] * c.radius_m), "v": velocity.duplicate(), "initial_v": velocity.duplicate(), "mass": EM.MP, "charge": 0.0, "weight": test[1], "kind": "Protons", "measured": false})
	return engine

func run() -> void:
	var scripted := fixture("GDScript")
	var native := fixture("Native CPU")
	check(scripted.step(), "scripted controlled trajectories finish")
	check(native.step(), "native controlled trajectories finish")
	var a: Dictionary = scripted.entry_summary()
	var b: Dictionary = native.entry_summary()
	check(a.exposure_tracers == 2 and is_equal_approx(a.exposure_weight, 5.0), "first exposure crossings retain particle weights")
	check(a.shell_tracers == 1 and is_equal_approx(a.shell_weight, 2.0) and is_equal_approx(a.ratio, 0.4), "entry ratio is shell weight divided by exposure weight")
	check(a.regions.low_day.count == 1 and a.regions.low_day.weight == 2.0, "magnetic latitude and day sector classify the shell crossing")
	check(a.events[0].boundary_theta_deg != null and a.events[0].boundary_bn_ratio != null and a.events[0].boundary_vz_fraction == 0.0, "first boundary position and normal field are attached to each entry")
	check(b.exposure_tracers == a.exposure_tracers and b.shell_tracers == a.shell_tracers and is_equal_approx(b.ratio, a.ratio) and absf(b.events[0].boundary_bn_ratio - a.events[0].boundary_bn_ratio) < 1e-9, "native and GDScript entry measurements agree")
	var gpu := fixture("CUDA GPU")
	var gpu_ok: bool = gpu.step()
	if gpu_ok:
		var g: Dictionary = gpu.entry_summary()
		check(gpu.accelerator.backend_label.contains("CUDA GPU") and g.exposure_tracers == a.exposure_tracers and g.shell_tracers == a.shell_tracers and is_equal_approx(g.ratio, a.ratio) and absf(g.events[0].boundary_bn_ratio - a.events[0].boundary_bn_ratio) < 1e-9, "CUDA and GDScript entry measurements agree")
	else:
		print("CUDA measurement parity unverified: ", gpu.last_error)
	var state: Dictionary = scripted.snapshot()
	scripted.start_measurement(scripted.time_s)
	check(scripted.entry_summary().shell_tracers == 0, "new measurement window clears entry counters")
	scripted.restore(state)
	check(scripted.entry_summary() == a, "snapshot restores entry events and weighted totals")
	var sim := Simulation.new()
	sim.config = scripted.config.duplicate(true)
	sim.initial_config = sim.config.duplicate(true)
	sim.off = scripted
	sim.on = native
	sim.history = []
	var exported: Dictionary = IO.export_run(sim, "shield-entry-test")
	var saved: Dictionary = IO.read_json(exported.json) if not exported.has("error") else {}
	var event_csv := FileAccess.open(exported.get("entry_csv", ""), FileAccess.READ)
	if event_csv != null:
		var header := event_csv.get_csv_line()
		var first := event_csv.get_csv_line()
		check(header.has("boundary_theta_deg") and first[0] == "OFF", "entry CSV contains the boundary crossing for each branch")
	else:
		check(false, "entry CSV is created")
	check(saved.get("magnetosphere_entry", {}).get("off", {}).get("shell_tracers", 0) == 1, "JSON export preserves the entry summary")
	print("VERIFICATION: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)
