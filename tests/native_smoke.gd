extends SceneTree
const Config=preload("res://scripts/model/config.gd")
const Particle=preload("res://scripts/physics/particle_engine.gd")

func _initialize() -> void:
	print("NATIVE CLASS: ",ClassDB.class_exists("SolarWindKernel"))
	var c: Dictionary=Config.defaults()
	c.source_mode="Local boundary"
	c.tracers=16
	c.compute_backend="GDScript"
	var reference:=Particle.new(c,true)
	c.compute_backend="CUDA GPU"
	var gpu:=Particle.new(c,true)
	var expected: bool=reference.step()
	var actual: bool=gpu.step()
	print("GPU: ",gpu.accelerator.backend_label," OK: ",actual," ERROR: ",gpu.last_error)
	var position_error: float=0
	var velocity_error: float=0
	if actual and expected:
		for i in range(reference.particles.size()):
			for j in range(3):
				position_error=maxf(position_error,absf(reference.particles[i].p[j]-gpu.particles[i].p[j]))
				velocity_error=maxf(velocity_error,absf(reference.particles[i].v[j]-gpu.particles[i].v[j]))
	print("ERROR METERS: ",position_error," M/S: ",velocity_error)
	quit(0 if actual and expected and gpu.accelerator.backend_label.contains("CUDA GPU") else 1)
