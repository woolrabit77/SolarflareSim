extends SceneTree
const Config=preload("res://scripts/model/config.gd")
const EngineModel=preload("res://scripts/physics/particle_engine.gd")
const EM=preload("res://scripts/physics/em.gd")
const IO=preload("res://scripts/controller/data_io.gd")
var failed: int=0
var checks: Array=[]
func _initialize() -> void:run.call_deferred()
func check(ok: bool,title: String) -> void:
	checks.append({"name":title,"passed":ok})
	if not ok:failed+=1;printerr("FAIL: "+title)
func tracer(id: int,born: float,x: float,y: float,speed: float) -> Dictionary:
	return {"id":id,"born_time_s":born,"p":EM.vec(x,y),"source_y_m":y,"v":EM.vec(speed,0),"initial_v":EM.vec(speed,0),"mass":EM.MP,"charge":EM.QE,"weight":1.0,"kind":"Protons","measured":false}
func run() -> void:
	var c: Dictionary=Config.defaults();c.source_mode="Local boundary";c.tracers=16
	c.planet_field_enabled=false;c.satellite_enabled=false;c.imf_1au_t=0;c.dt_s=0.5
	for backend in ["GDScript","Native CPU","CUDA GPU"]:
		c.compute_backend=backend
		var engine:=EngineModel.new(c,false);engine.time_s=1500.0
		engine.particles=[tracer(100,0,-5*c.radius_m,2*c.radius_m,0),tracer(101,1500,-5*c.radius_m,2*c.radius_m,0),tracer(102,1500,-1.01*c.radius_m,0,4e5)]
		check(engine.step() and engine.particles.size()==1 and engine.particles[0].id==101,"Old/absorbed tracers disappear and young tracer survives: "+backend)
		check(engine.impacts==1 and engine.get("expired_tracers")==1,"Expiry is separate from actual Earth impacts: "+backend)
		var saved: Dictionary=engine.snapshot();var restored:=EngineModel.new(c,false);restored.restore(saved)
		check(restored.particles[0].born_time_s==1500 and restored.get("expired_tracers")==1,"Recording preserves birth time and expiry count: "+backend)
	var sim:=preload("res://scripts/controller/simulation.gd").new()
	var view:=preload("res://scripts/view/continuous_view.gd").new();view.sim=sim
	sim.engine.particles=[tracer(100,0,-5*c.radius_m,2*c.radius_m,0)];view.update_trails()
	sim.engine.particles=[];view.update_trails()
	check(view.trails.is_empty(),"Retired particle loses its whole visible trail immediately, even at same saved time")
	view.free()
	IO.write_json("res://docs/validation/particle-retirement-results.json",{"passed":checks.size()-failed,"failed":failed,"checks":checks,"scope":"New particle lifetime/absorption display and snapshot behavior only; previous successful physics suites not repeated"})
	print("VERIFICATION: %d passed, %d failed" % [checks.size()-failed,failed]);quit(0 if failed==0 else 1)
