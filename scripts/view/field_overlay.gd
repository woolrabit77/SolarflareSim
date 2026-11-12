extends Node2D
const EM = preload("res://scripts/physics/em.gd")
const Solar = preload("res://scripts/physics/solar_source.gd")
const Geometry = preload("res://scripts/view/field_geometry.gd")
var map: ColorRect
var lines: MeshInstance2D
var map_material: ShaderMaterial
var line_material: ShaderMaterial
var task: int = -1
var job: RefCounted
var requested_key := ""
var completed_key := ""
var generation_ms: float = 0.0
var generation_count: int = 0
var generation_time: float = -1.0
var pending: bool = false
var uniform_revision: int = -1
var uniform_layer := ""
var uniform_branch: bool = true
var generation_state_key: String=""
var coherent_updates: bool=false

func _ready() -> void:
	map=ColorRect.new()
	map.mouse_filter=Control.MOUSE_FILTER_IGNORE
	map.z_index=-5
	map_material=ShaderMaterial.new()
	map_material.shader=preload("res://assets/shaders/field_map.gdshader")
	map.material=map_material
	add_child(map)
	lines=MeshInstance2D.new()
	lines.z_index=-2
	line_material=ShaderMaterial.new()
	line_material.shader=preload("res://assets/shaders/field_lines.gdshader")
	lines.material=line_material
	add_child(lines)

func _exit_tree() -> void:
	if task>=0:
		WorkerThreadPool.wait_for_task_completion(task)

func clear() -> void:
	completed_key=""
	generation_state_key=""
	uniform_revision=-1
	if lines != null:
		lines.mesh=null

func install(result: Dictionary,key: String,state: String) -> void:
	var arrays: Array=[];arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=result.vertices;arrays[Mesh.ARRAY_TEX_UV]=result.uv
	var mesh:=ArrayMesh.new()
	if not result.vertices.is_empty():mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES,arrays)
	lines.mesh=mesh;generation_ms=result.elapsed_ms;generation_time=result.field_time
	generation_count+=1;completed_key=key;generation_state_key=state

func accept_integrated_result(view: Control,payload: Dictionary) -> void:
	if payload.is_empty() or payload.revision!=view.sim.field_revision or payload.layer!=view.field_layer:return
	if payload.result.field_time!=view.display_time():return
	install(payload.result,payload.key,payload.state_key)

func update(view: Control) -> void:
	var sim: RefCounted=view.sim
	var c: Dictionary=sim.config
	var t: float=view.display_time()
	var origin: Vector2=view.screen(Vector2.ZERO)
	map.size=view.size
	var wanted_lines: bool=view.layers["Field lines"]
	map.visible=view.layers["Field map"] or view.pressure_shape
	for material in [line_material,map_material]:
		material.set_shader_parameter("origin",origin)
		material.set_shader_parameter("pixels_per_r",view.zoom)
		material.set_shader_parameter("angle",view.rotation_view)
		material.set_shader_parameter("field_min_t",view.field_min_t)
		material.set_shader_parameter("field_max_t",view.field_max_t)
		material.set_shader_parameter("logarithmic",view.field_logarithmic)
	line_material.set_shader_parameter("phase",view.visual_phase)
	map_material.set_shader_parameter("canvas_size",view.size)
	map_material.set_shader_parameter("map_enabled",view.layers["Field map"])
	map_material.set_shader_parameter("pressure_enabled",view.pressure_shape)
	var estimates: Dictionary=sim.engine.fields.estimates(t)
	map_material.set_shader_parameter("pressure_present",is_finite(estimates.magnetopause_m))
	map_material.set_shader_parameter("boundary_r",estimates.magnetopause_m/c.radius_m if is_finite(estimates.magnetopause_m) else 0.0)
	var sat: PackedFloat64Array=sim.engine.fields.satellite_position(t)
	map_material.set_shader_parameter("satellite_position",Vector2(sat[0],sat[1])/c.radius_m)
	var quiet_front: float=(t*c.speed_m_s+EM.RSUN-c.distance_au*EM.AU)/c.radius_m
	var storm_front: float=(t-c.storm_start_s)*c.storm_speed_m_s/c.radius_m
	storm_front+=(EM.RSUN-c.distance_au*EM.AU)/c.radius_m if c.source_mode=="Solar launch" else sim.engine.fields.domain().xmin/c.radius_m
	map_material.set_shader_parameter("quiet_front_r",quiet_front)
	map_material.set_shader_parameter("storm_front_r",storm_front)
	map_material.set_shader_parameter("storm_back_r",storm_front-c.storm_speed_m_s*c.storm_duration_s/c.radius_m)
	if uniform_revision!=sim.field_revision or uniform_layer!=view.field_layer or uniform_branch!=c.shield_on:
		configure_map(c,sim.engine.fields.domain(),view.field_layer)
		uniform_revision=sim.field_revision
		uniform_layer=view.field_layer
		uniform_branch=c.shield_on
	# Reuse the exact map formula/uniforms for GPU coloring of stored histories.
	# This is rendering only and never advances a particle or traces a new path.
	for entry in map_material.shader.get_shader_uniform_list():
		if entry.name in ["trajectory_pass","pressure_enabled"]:continue
		view.trajectory_overlay.material.set_shader_parameter(entry.name,map_material.get_shader_parameter(entry.name))
	if not wanted_lines:
		lines.visible=false;pending=false
		if task>=0 and WorkerThreadPool.is_task_completed(task):
			WorkerThreadPool.wait_for_task_completion(task);task=-1;job=null
		return
	var state: String=Geometry.state_key(c,t,view.field_layer,sim.engine.fields.domain(),sim.field_revision)
	var key: String=Geometry.cache_key(c,t,view.field_layer,view.line_density,sim.engine.fields.domain(),sim.field_revision)
	if task>=0 and WorkerThreadPool.is_task_completed(task):
		WorkerThreadPool.wait_for_task_completion(task)
		task=-1
		if requested_key==key:
			install(job.result,requested_key,state)
		job=null
	# A density edit can retain the previous density at the SAME physical epoch
	# until its replacement arrives. Different fields/epochs remain hidden.
	lines.visible=wanted_lines and generation_state_key==state and lines.mesh!=null
	pending=wanted_lines and completed_key!=key
	if wanted_lines and not coherent_updates and task<0 and key!=completed_key:
		job=Geometry.new()
		requested_key=key
		task=WorkerThreadPool.add_task(job.generate.bind(c.duplicate(true),t,view.field_layer,view.line_density,sim.engine.fields.domain().duplicate()),false,"Magnetic field geometry")

func configure_map(c: Dictionary, domain: Dictionary, layer: String) -> void:
	var factor: float=EM.MU0/(4.0*PI*pow(c.radius_m,3.0))
	var planet_m: PackedFloat64Array=EM.mul(EM.direction(c.planet_angle_deg,c.planet_elevation_deg),c.planet_b_t)
	map_material.set_shader_parameter("planet_moment_b",Vector3(planet_m[0],planet_m[1],planet_m[2]))
	var axis: PackedFloat64Array=EM.direction(c.sat_angle_deg,c.sat_elevation_deg)
	var moment: PackedFloat64Array=EM.mul(axis,c.sat_moment_am2*factor)
	map_material.set_shader_parameter("satellite_moment_b",Vector3(moment[0],moment[1],moment[2]))
	map_material.set_shader_parameter("satellite_axis",Vector3(axis[0],axis[1],axis[2]))
	map_material.set_shader_parameter("satellite_radius_r",c.sat_radius_m/c.radius_m)
	map_material.set_shader_parameter("toroid_factor",EM.MU0*c.sat_ampere_turns/(TAU*c.radius_m))
	map_material.set_shader_parameter("planet_enabled",c.planet_field_enabled and layer!="Satellite")
	map_material.set_shader_parameter("satellite_enabled",c.satellite_enabled and c.shield_on and layer!="Planet")
	map_material.set_shader_parameter("geometry",["Dipole","Toroidal","Multipole","Custom"].find(c.geometry))
	map_material.set_shader_parameter("inlet_r",domain.xmin/c.radius_m)
	map_material.set_shader_parameter("solar_mode",c.source_mode=="Solar launch")
	map_material.set_shader_parameter("storm_enabled",c.storm_enabled)
	var quiet: PackedFloat64Array=EM.mul(EM.direction(c.imf_angle_deg,c.imf_elevation_deg),c.imf_1au_t)
	var storm: PackedFloat64Array=EM.mul(EM.direction(c.storm_imf_angle_deg,c.imf_elevation_deg),c.imf_1au_t*c.storm_b_factor)
	for pair in [["quiet_b",quiet],["storm_b",storm]]:
		var b: PackedFloat64Array=pair[1]
		map_material.set_shader_parameter(pair[0],Vector3(b[0]/pow(c.distance_au,2),b[1]/c.distance_au,b[2]/c.distance_au) if layer=="Combined" else Vector3.ZERO)
	var positions := PackedVector4Array()
	var moments := PackedVector3Array()
	for i in range(32):
		if i<c.custom_sources.size():
			var source: Dictionary=c.custom_sources[i]
			positions.append(Vector4(source.x_m/c.radius_m,source.y_m/c.radius_m,source.radius_m/c.radius_m,0))
			var m: PackedFloat64Array=EM.mul(EM.direction(source.angle_deg,source.elevation_deg),source.moment_am2*factor)
			moments.append(Vector3(m[0],m[1],m[2]))
		else:
			positions.append(Vector4(0,0,1,0))
			moments.append(Vector3.ZERO)
	map_material.set_shader_parameter("custom_count",c.custom_sources.size())
	map_material.set_shader_parameter("custom_positions",positions)
	map_material.set_shader_parameter("custom_moments",moments)
