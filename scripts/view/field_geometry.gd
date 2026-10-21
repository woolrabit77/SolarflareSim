extends RefCounted
## Worker-only Float64 field-line generation. No SceneTree or GPU access.
const Fields = preload("res://scripts/physics/fields.gd")
const EM = preload("res://scripts/physics/em.gd")
const Solar = preload("res://scripts/physics/solar_source.gd")
var result: Dictionary = {}

static func state_key(c: Dictionary,epoch: float,layer: String,domain: Dictionary,revision: int) -> String:
	var dynamic: bool=c.placement=="GEO orbit" and c.satellite_enabled and c.shield_on and layer!="Planet"
	# Trace endpoints extend beyond the numerical particle box; include the
	# maximum 0.4 Rp integration overshoot before calling the field static.
	var inlet: float=domain.xmin-1.4*c.radius_m;var exit: float=domain.xmax+12.4*c.radius_m
	var quiet_in: float=Solar.quiet_arrival(c,inlet);var quiet_out: float=Solar.quiet_arrival(c,exit)
	var storm_in: float=Solar.storm_arrival(c,inlet) if Solar.enabled(c) else c.storm_start_s+(inlet-domain.xmin)/c.storm_speed_m_s
	var storm_out: float=(Solar.storm_arrival(c,exit) if Solar.enabled(c) else c.storm_start_s+(exit-domain.xmin)/c.storm_speed_m_s)+c.storm_duration_s
	if layer=="Combined" and ((epoch>=quiet_in and epoch<=quiet_out) or (c.storm_enabled and epoch>=storm_in and epoch<=storm_out)):dynamic=true
	return var_to_bytes([revision,layer,c.shield_on,int(epoch>=quiet_in)+int(epoch>=quiet_out),int(c.storm_enabled and epoch>=storm_in)+int(c.storm_enabled and epoch>=storm_out),epoch if dynamic else "static"]).hex_encode()

static func cache_key(c: Dictionary,epoch: float,layer: String,count: int,domain: Dictionary,revision: int) -> String:
	return state_key(c,epoch,layer,domain,revision)+":"+str(count)

func generate(c: Dictionary, epoch: float, layer: String, count: int, domain: Dictionary) -> void:
	var started := Time.get_ticks_usec()
	var f := Fields.new(c)
	f.fixed_domain = domain
	var radius: float = c.radius_m
	var seeds: Array[Vector2] = []
	if layer != "Satellite" and c.planet_field_enabled:
		for i in range(count):
			var ring: float = [1.08,2.5,5.5][i%3]
			seeds.append(Vector2.from_angle(TAU*float(i)/count)*ring)
	if layer != "Planet" and c.shield_on and c.satellite_enabled:
		var sat: PackedFloat64Array = f.satellite_position(epoch)
		var origin := Vector2(sat[0],sat[1])/radius
		for i in range(count):
			var ring: float = maxf(c.sat_radius_m/radius*1.12,0.05)*[1.0,3.0,8.0][i%3]
			seeds.append(origin+Vector2.from_angle(TAU*float(i)/count)*ring)
	var vertices := PackedVector3Array()
	var uv := PackedVector2Array()
	for seed_pos in seeds:
		for sign_dir in [-1.0,1.0]:
			var p: Vector2 = seed_pos
			var distance := 0.0
			for i in range(220):
				var b: PackedFloat64Array = f.magnetic(EM.vec(p.x*radius,p.y*radius),epoch,c.shield_on,layer)
				var v := Vector2(b[0],b[1])
				if v.length_squared()<1e-35:
					break
				var step_size: float = clampf(p.length()*0.035,0.025,0.4)
				var sat: PackedFloat64Array = f.satellite_position(epoch)
				if layer != "Planet" and c.shield_on and c.satellite_enabled:
					step_size=minf(step_size,maxf((p-Vector2(sat[0],sat[1])/radius).length()*0.08,0.002))
				var h: float = step_size*sign_dir
				var mid := p+v.normalized()*h*0.5
				var bm: PackedFloat64Array = f.magnetic(EM.vec(mid.x*radius,mid.y*radius),epoch,c.shield_on,layer)
				var direction := Vector2(bm[0],bm[1])
				if direction.length_squared()<1e-35:
					break
				var next := p+direction.normalized()*h
				vertices.append(Vector3(p.x,p.y,0))
				vertices.append(Vector3(next.x,next.y,0))
				var log_b := log(maxf(EM.length(bm),1e-30))
				uv.append(Vector2(distance,log_b))
				distance+=step_size*sign_dir
				uv.append(Vector2(distance,log_b))
				p=next
				if p.length()<1.0 or p.x<domain.xmin/radius-1.0 or p.x>domain.xmax/radius+12.0 or absf(p.y)>domain.height/radius*1.5:
					break
	result={"vertices":vertices,"uv":uv,"field_time":epoch,"elapsed_ms":float(Time.get_ticks_usec()-started)/1000.0}
