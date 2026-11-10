extends SceneTree
## Export legacy behavior without changing the application's simulation classes.
const Config = preload("res://scripts/model/config.gd")
const Sim = preload("res://scripts/controller/simulation.gd")
const EM = preload("res://scripts/physics/em.gd")
const ABI = preload("res://scripts/physics/native_accelerator.gd")
const Job = preload("res://scripts/shield/cell_job.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const Store = preload("res://scripts/shield/checkpoint_store.gd")
const DEST = "res://rust/fixtures/godot-v1.json"
var failed := false

class Trace extends "res://scripts/physics/particle_engine.gd":
	var draws: Array = []
	var outcomes: Array = []
	func sample_particle(x: float, initial: bool, species: String) -> Dictionary:
		var before := str(rng.state)
		var p := super.sample_particle(x, initial, species)
		var accepted: bool = EM.length(p.p) >= config.radius_m if initial else p.weight > 0.0
		draws.append({"particle": p.duplicate(true), "accepted": accepted, "before": before, "after": str(rng.state)})
		return p
	func advance_particle(input: Dictionary, dt: float) -> Dictionary:
		var output := super.advance_particle(input, dt)
		outcomes.append({"input": input.duplicate(true), "output": output.duplicate(true)})
		return output

static func wire(value: Variant) -> Variant:
	match typeof(value):
		TYPE_STRING:
			return "s:" + value if value.begins_with("s:") or value.begins_with("f:") or value.begins_with("i:") else value
		TYPE_FLOAT: return "f:" + PackedFloat64Array([value]).to_byte_array().hex_encode()
		TYPE_INT: return "i:" + str(value)
		TYPE_DICTIONARY:
			var result := {}
			for key in value: result[key] = wire(value[key])
			return result
		TYPE_ARRAY, TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_INT32_ARRAY:
			var result := []
			for item in value: result.append(wire(item))
			return result
		_: return value

func check(ok: bool, msg: String) -> void:
	if not ok:
		failed = true
		printerr(msg)

func run_case(name: String, mode: String, both: bool, steps: int) -> Dictionary:
	var c := Config.defaults()
	c.compute_backend = "GDScript"
	c.source_mode = mode
	c.species = "Both" if both else "Protons"
	c.tracers = 16
	c.domain_halfheight_r = 3.0
	c.domain_upstream_r = 3.0
	c.domain_downstream_r = 2.0
	c.sat_distance_m = 2.0 * c.radius_m
	c.planet_field_enabled = false
	c.satellite_enabled = false
	c.imf_1au_t = 0.0
	c.dt_s = 5.0
	check(Config.validate(c).is_empty(), "invalid oracle config")
	var engine := Trace.new(c, true)
	if mode == "Solar launch": engine.time_s = engine.measurement_epoch_s
	var draws := engine.draws.duplicate(true)
	if name in ["impact", "error"]:
		var p: Dictionary = engine.particles[0].duplicate(true)
		p.p = EM.vec(-1.05 * c.radius_m, 0.0)
		p.v = EM.vec(1e6 if name == "impact" else 4e7, 0.0)
		p.initial_v = p.v.duplicate()
		engine.particles = [p]
	var frames := []
	var initial_state := engine.snapshot()
	for index in range(steps):
		engine.draws.clear()
		engine.outcomes.clear()
		var before := str(engine.rng.state)
		var ok := engine.step()
		var state := engine.snapshot()
		# Replay ordered fixed inputs (including accepted injections) through the real integrator.
		# It has no generator calls; the separate two-run check exercises the sampler.
		var context := Trace.new(dict_solar(c), true)
		context.config = c
		context.fields.config = c
		context.configure_field()
		# Use the exact recorded start time; subtraction at solar-arrival epochs may round.
		context.time_s = initial_state.time_s if index == 0 else frames.back().state.time_s
		var rng_before := context.rng.state
		for pair in engine.outcomes:
			check(wire(context.advance_particle(pair.input, c.dt_s)) == wire(pair.output), "fixed-input replay differs: " + name)
		check(context.rng.state == rng_before, "fixed-input replay drew random numbers")
		frames.append({"before": before, "draws": engine.draws.duplicate(true), "outcomes": engine.outcomes.duplicate(true), "ok": ok, "error": engine.last_error, "state": state})
		if not ok: break
	var packed := PackedFloat64Array()
	if not initial_state.particles.is_empty():
		packed.resize(41)
		var p: Dictionary = initial_state.particles[0].duplicate(true)
		for k in ["p", "v", "initial_v"]: p[k] = PackedFloat64Array(p[k])
		ABI.pack_batch_particle(packed, 0, p, initial_state.time_s)
	return {"name": name, "config": c, "initial_draws": draws, "initial": initial_state, "frames": frames, "constants": engine.accelerator.constants, "batch_particle": packed}

static func dict_solar(c: Dictionary) -> Dictionary:
	var init := c.duplicate(true)
	init.source_mode = "Solar launch"
	return init

func _initialize() -> void:
	var cases := []
	for entry in [["local", "Local boundary", true, 4], ["solar", "Solar launch", false, 4], ["impact", "Local boundary", false, 1], ["error", "Local boundary", false, 1]]:
		var result := run_case(entry[0], entry[1], entry[2], entry[3])
		check(wire(result) == wire(run_case(entry[0], entry[1], entry[2], entry[3])), "two seeded runs differ")
		cases.append(result)
	check(cases[2].frames[0].state.impacts > 0, "impact case missed")
	check(not cases[3].frames[0].ok and wire(cases[3].initial) == wire(cases[3].frames[0].state), "failed step was not rolled back")
	var rejected := 0
	var emissions := 0
	for scenario in cases:
		for draw in scenario.initial_draws:
			if not draw.accepted: rejected += 1
		for frame in scenario.frames:
			for draw in frame.draws:
				if draw.accepted: emissions += 1
				else: rejected += 1
	check(rejected > 0 and emissions > 0, "missing rejection or emission")
	var sim := Sim.new(cases[0].config)
	check(sim.step(), "paired step failed")
	check(sim.apply_live_satellite({"sat_y_m": 1.0}).is_empty(), "live patch failed")
	var spec := {"base": cases[0].config, "geometries": ["Dipole"], "levels": ["Quiet"], "distances_m": [4.0e7], "moments": [1.0e16], "gate_halfheight_r": 1.0, "tracers": 16, "seeds": 1, "target_crossings": 16}
	var experiment := Experiment.new()
	var cell: Dictionary = experiment.build_cells(spec)[0]
	var cfg: Dictionary = cell.config.duplicate(true)
	cfg.compute_backend = "GDScript"
	var row := Job.run_reliable(cfg, {"warm_s": 0.0, "measure_s": cfg.dt_s}, null)
	check(not row.has("error"), "reference cell failed")
	row.erase("wall_s") # Wall-clock profiling is not part of a deterministic oracle.
	row.merge(cell.meta)
	var checkpoint := {"spec": spec, "results": [row], "total": 1, "sequence": 1, "status": "completed", "source_sha256": Store.fingerprints()}
	var data := {"schema": "solar-wind-oracle/1", "godot": Engine.get_version_info().hash, "cases": cases, "paired": sim.snapshot(), "experiment": checkpoint}
	experiment.free()
	var content := JSON.stringify(wire(data), "", true) + "\n"
	var file := FileAccess.open(DEST, FileAccess.READ)
	if "--freeze" in OS.get_cmdline_user_args() and not failed:
		if file != null:
			check(file.get_as_text() == content, "existing oracle differs; preserve it and investigate the first change")
		else:
			file = FileAccess.open(DEST, FileAccess.WRITE)
			if file: file.store_string(content)
			else: check(false, "could not write oracle")
	else: check(file != null and file.get_as_text() == content, "committed oracle differs")
	print("Oracle: %d cases, %d rejected candidates, %d accepted injections, fixed input replay %s" % [cases.size(), rejected, emissions, "FAILED" if failed else "OK"])
	quit(1 if failed else 0)
