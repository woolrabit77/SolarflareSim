extends "res://scripts/physics/particle_engine.gd"
## Keep the original initialization and step/source loop, isolate particle motion.
var draws:Array=[]
func verify_accepted()->bool:
	var ids:={}
	for p in particles:ids[p.id]=true
	for draw in draws:
		if draw.accepted!=ids.has(draw.particle.id):
			printerr("Candidate acceptance disagrees with actual population: ",draw.particle.id)
			return false
	return true
func sample_particle(x:float, initial:bool, species:String)->Dictionary:
	var before:=str(rng.state)
	var p:=super.sample_particle(x,initial,species)
	var accepted:bool=EM.length(p.p)>=config.radius_m if initial else p.weight>0.0
	draws.append({"particle":p.duplicate(true),"accepted":accepted,"before":before,"after":str(rng.state)})
	return p
func advance_particle(input:Dictionary,dt:float)->Dictionary:
	return {"particle":input.duplicate(true),"alive":true,"hit":false,"satellite_hit":false,"elapsed":dt,
		"number":0.0,"energy":0.0,"count":0,"deflection":0.0,"gyro":0.0,
		"entry_event":{},"exposure_event":false,"probe_number":0.0,"probe_momentum":0.0,"probe_count":0}
