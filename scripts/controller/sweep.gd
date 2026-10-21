extends RefCounted
const Simulation = preload("res://scripts/controller/simulation.gd")
const IO = preload("res://scripts/controller/data_io.gd")
var base_config: Dictionary
var distances: Array
var moments: Array
var duration: float
var results: Array = []
var index: int = 0
var sim: RefCounted
var active: bool = false
var error: String = ""
var start_time_s: float = 0.0

func start(c: Dictionary, ds: Array, ms: Array, seconds: float) -> void:
	base_config = c.duplicate(true)
	distances = ds.duplicate()
	moments = ms.duplicate()
	duration = seconds
	results.clear()
	index = 0
	error = ""
	active = true
	begin_cell()

func begin_cell() -> void:
	if index >= distances.size() * moments.size():
		active = false
		return
	var c := base_config.duplicate(true)
	c.sat_distance_m = distances[index % distances.size()]
	c.sat_moment_am2 = moments[index / distances.size()]
	c.placement = "Fixed axis"
	c.geometry = "Dipole"
	c.shield_on = true
	sim = Simulation.new(c)
	if not sim.last_error.is_empty():
		error = sim.last_error
		active = false
		return
	if sim.in_transit():
		sim.advance_transit(sim.next_source_event())
	start_time_s = sim.on.time_s

func tick() -> void:
	if not active:
		return
	var start_us := Time.get_ticks_usec()
	while active and Time.get_ticks_usec() - start_us < 12000:
		if sim.in_transit():
			sim.advance_transit(minf(sim.next_source_event(), start_time_s + duration))
			if sim.on.time_s < start_time_s + duration:
				continue
		elif not sim.step():
			error = sim.last_error
			active = false
			return
		if sim.on.time_s >= start_time_s + duration:
			finish_cell()

func finish_cell() -> void:
	var reduction: Dictionary=sim.reductions()
	results.append({"distance_m":sim.config.sat_distance_m,"moment_am2":sim.config.sat_moment_am2,"surface_equatorial_b_t":sim.config.sat_moment_am2*1e-7/pow(sim.config.sat_radius_m,3.0),"particle_pct":reduction.particle_pct,"energy_pct":reduction.energy_pct,"off_crossings":sim.off.measured_tracers,"on_crossings":sim.on.measured_tracers,"time_s":sim.on.time_s,"measurement_start_s":start_time_s,"measurement_elapsed_s":sim.on.time_s-start_time_s,"seed":sim.config.seed})
	index+=1
	begin_cell()

func tick_background(runner: Node, delta: float) -> void:
	if not active: return
	if sim.on.time_s>=start_time_s+duration:
		sim.running=false
		finish_cell()
		return
	sim.stop_time_s=start_time_s+duration
	sim.speed=1e9
	sim.running=true
	runner.tick(sim,delta)
	if not sim.last_error.is_empty():
		error=sim.last_error
		active=false
		sim.running=false
		return
	if sim.on.time_s>=start_time_s+duration:
		sim.running=false
		finish_cell()

func export_results() -> Dictionary:
	var path := IO.directory().path_join("sweep-" + IO.stamp())
	var file := FileAccess.open(path + ".csv", FileAccess.WRITE)
	if file == null:
		return {"error": "Cannot write sweep CSV"}
	if not results.is_empty():
		var keys: Array = results[0].keys()
		file.store_csv_line(PackedStringArray(keys))
		for row in results:
			var values := PackedStringArray()
			for key in keys:
				var v: Variant = row[key]
				values.append(JSON.stringify(v, "", true, true) if not (v is float and not is_finite(v)) else "")
			file.store_csv_line(values)
	file.flush()
	var data := IO.metadata(base_config)
	data["sweep"] = {"distances_m": distances, "moments_am2": moments, "duration_s": duration, "duration_origin": "first local inlet arrival; excludes initial interplanetary flight", "results": results, "complete": index == distances.size() * moments.size(), "error": error, "forced_settings": {"placement": "Fixed axis", "geometry": "Dipole", "shield_on": true}}
	var msg := IO.write_json(path + ".json", data)
	return {"error": msg} if not msg.is_empty() else {"csv": path + ".csv", "json": path + ".json"}
