extends SceneTree
const Config=preload("res://scripts/model/config.gd")
const Particle=preload("res://scripts/physics/particle_engine.gd")
const IO=preload("res://scripts/controller/data_io.gd")
const EM=preload("res://scripts/physics/em.gd")
var cases: Array=[]
var failed: int=0
var maximum_position_error_m: float=0
var maximum_velocity_error_m_s: float=0

func _initialize() -> void: run.call_deferred()

func check(ok: bool,name: String) -> void:
	cases.append({"name":name,"passed":ok})
	if not ok:failed+=1;printerr("FAIL: "+name)

func compare(reference: RefCounted,actual: RefCounted) -> bool:
	if reference.particles.size()!=actual.particles.size() or reference.rng.state!=actual.rng.state or reference.impacts!=actual.impacts or reference.measured_tracers!=actual.measured_tracers: return false
	for i in range(reference.particles.size()):
		var a: Dictionary=reference.particles[i]
		var b: Dictionary=actual.particles[i]
		if a.id!=b.id or a.measured!=b.measured: return false
		for j in range(3):
			var dp: float=absf(a.p[j]-b.p[j])
			var dv: float=absf(a.v[j]-b.v[j])
			maximum_position_error_m=maxf(maximum_position_error_m,dp)
			maximum_velocity_error_m_s=maxf(maximum_velocity_error_m_s,dv)
			if dp>1e-5+absf(a.p[j])*1e-11 or dv>1e-6+absf(a.v[j])*1e-11: return false
	return absf(reference.measured_number-actual.measured_number)<=maxf(reference.measured_number*1e-12,1e-15) and absf(reference.measured_energy_j-actual.measured_energy_j)<=maxf(reference.measured_energy_j*1e-10,1e-15)

func run() -> void:
	check(ClassDB.class_exists("SolarWindKernel"),"Native GDExtension is registered")
	var fixtures: Array=[
		["dipole",{}],["no fields",{"planet_field_enabled":false,"satellite_enabled":false,"imf_1au_t":0.0}],
		["toroid",{"geometry":"Toroidal"}],["multipole",{"geometry":"Multipole"}],
		["custom",{"geometry":"Custom","custom_sources":[{"x_m":0.0,"y_m":1000.0,"radius_m":1e5,"moment_am2":1e16,"angle_deg":73.0,"elevation_deg":12.0}]}],
		["GEO",{"placement":"GEO orbit"}],["tilted",{"planet_elevation_deg":25.0,"sat_elevation_deg":40.0}],
		["CME front",{"storm_enabled":true,"storm_start_s":0.0,"storm_duration_s":0.04}],
		["electron",{"species":"Electrons","dt_s":1e-5}],
		["strong field failure",{"planet_b_t":0.01,"max_substeps":8,"dt_s":2.0}]
	]
	var backend_seen: String=""
	for fixture in fixtures:
		var c: Dictionary=Config.defaults()
		c.source_mode="Local boundary"
		c.tracers=32
		c.merge(fixture[1],true)
		c.compute_backend="GDScript"
		var reference:=Particle.new(c,true)
		c.compute_backend="Native CPU"
		var cpu:=Particle.new(c,true)
		c.compute_backend="CUDA GPU"
		var gpu:=Particle.new(c,true)
		if fixture[0]=="CME front":
			for engine in [reference,cpu,gpu]:engine.time_s=engine.fields.storm_arrival(0)
		var expected: bool=reference.step()
		var cpu_before: Dictionary=cpu.snapshot()
		var gpu_before: Dictionary=gpu.snapshot()
		var cpu_ok: bool=cpu.step()
		var gpu_ok: bool=gpu.step()
		# 2026-10-21: a rejected step rolls provenance back, so an engine whose only step failed
		# (the strong-field fixture) still reports its pre-step label. Only judge successful steps.
		if gpu_ok: backend_seen=gpu.accelerator.backend_label
		if gpu_ok and not backend_seen.contains("CUDA GPU"):
			check(false,"CUDA kernel initialized: "+backend_seen)
			break
		check(expected==cpu_ok and (compare(reference,cpu) if expected else cpu.snapshot()==cpu_before),"CPU Float64 parity and rollback: "+fixture[0])
		check(expected==gpu_ok and (compare(reference,gpu) if expected else gpu.snapshot()==gpu_before),"CUDA Float64 parity and rollback: "+fixture[0])
	var c: Dictionary=Config.defaults()
	c.source_mode="Local boundary"
	c.planet_field_enabled=false
	c.satellite_enabled=false
	c.imf_1au_t=0
	c.dt_s=2
	c.compute_backend="CUDA GPU"
	var impacts:=Particle.new(c,true)
	impacts.particles=[]
	for y in [-0.2,0.2]:
		impacts.particles.append({"id":int((y+0.2)*10),"p":EM.vec(-1.2*c.radius_m,y*c.radius_m),"v":EM.vec(1e6,0),"initial_v":EM.vec(1e6,0),"mass":EM.MP,"charge":EM.QE,"weight":100.0,"kind":"Protons","measured":false})
	check(impacts.step() and impacts.impacts==2 and impacts.latitude_samples[7]==1 and impacts.latitude_samples[10]==1,"Actual segment-circle surface hits populate signed latitude bins")
	check(is_equal_approx(impacts.latitude_number[7]+impacts.latitude_number[10],200.0),"Latitude accumulation uses macroparticle weights")
	var saved: Dictionary=impacts.snapshot()
	impacts.start_measurement(impacts.time_s)
	check(impacts.latitude_samples.count(0)==18,"New measurement window clears latitude bins")
	impacts.restore(saved)
	check(impacts.latitude_samples[7]==1 and impacts.latitude_samples[10]==1,"Recording restore preserves measured latitude bins")
	var timings: Dictionary={}
	if failed==0:
		for mode in ["GDScript","Native CPU","CUDA GPU"]:
			var bench: Dictionary=Config.defaults()
			bench.source_mode="Local boundary"
			bench.compute_backend=mode
			var engine:=Particle.new(bench,true)
			var started: int=Time.get_ticks_usec()
			for i in range(30):
				if not engine.step():check(false,"Benchmark step: "+engine.last_error);break
			timings[mode]=float(Time.get_ticks_usec()-started)/1000.0
	IO.write_json("res://docs/validation/native-acceleration-results.json",{"passed":cases.size()-failed,"failed":failed,"checks":cases,"gpu_backend":backend_seen,"maximum_position_error_m":maximum_position_error_m,"maximum_velocity_error_m_s":maximum_velocity_error_m_s,"timing_30_steps_160_tracers_ms":timings,"scope":"new native/CUDA Float64 kernel and actual latitude accumulation; no claim of MHD or observational equivalence"})
	print("VERIFICATION: %d passed, %d failed" % [cases.size()-failed,failed])
	quit(0 if failed==0 else 1)
