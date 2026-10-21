extends Node
## Independent 3D appearance renderer. It never advances the particle model.
const PLANET_SHADER = preload("res://assets/shaders/planet.gdshader")
const ATMOSPHERE_SHADER = preload("res://assets/shaders/atmosphere.gdshader")
const MAPS := {"Mercury": "8k_mercury", "Venus": "2k_venus_atmosphere", "Earth": "2k_earth_daymap", "Mars": "2k_mars", "Jupiter": "2k_jupiter", "Saturn": "2k_saturn", "Uranus": "2k_uranus", "Neptune": "2k_neptune"}
var viewport: SubViewport
var globe: MeshInstance3D
var atmosphere: MeshInstance3D
var rings: MeshInstance3D
var planet_name := ""
var texture: ViewportTexture

func _ready() -> void:
	viewport = SubViewport.new()
	viewport.size = Vector2i(768, 768)
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 4.8
	camera.position = Vector3(0, 0, 5)
	viewport.add_child(camera)
	camera.current = true
	globe = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 96
	sphere.rings = 64
	globe.mesh = sphere
	globe.rotation.y = 0.35
	viewport.add_child(globe)
	atmosphere = MeshInstance3D.new()
	atmosphere.mesh = sphere
	atmosphere.scale = Vector3.ONE * 1.055
	viewport.add_child(atmosphere)
	rings = MeshInstance3D.new()
	rings.mesh = make_rings()
	rings.rotation.x = deg_to_rad(28.0)
	rings.rotation.z = deg_to_rad(-18.0)
	var ring_material := StandardMaterial3D.new()
	ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_material.albedo_color = Color(0.51, 0.45, 0.32, 0.65)
	ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	rings.material_override = ring_material
	viewport.add_child(rings)
	texture = viewport.get_texture()

func make_rings() -> ImmediateMesh:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(128):
		var a := TAU * i / 128.0
		var b := TAU * (i + 1) / 128.0
		for p in [Vector3(cos(a) * 1.27, 0, sin(a) * 1.27), Vector3(cos(a) * 2.25, 0, sin(a) * 2.25), Vector3(cos(b) * 2.25, 0, sin(b) * 2.25), Vector3(cos(a) * 1.27, 0, sin(a) * 1.27), Vector3(cos(b) * 2.25, 0, sin(b) * 2.25), Vector3(cos(b) * 1.27, 0, sin(b) * 1.27)]:
			mesh.surface_set_color(Color(0.75 + 0.12 * sin(i * 2), 0.69, 0.52))
			mesh.surface_add_vertex(p)
	mesh.surface_end()
	return mesh

func set_planet(name: String) -> void:
	if name == planet_name:
		return
	planet_name = name
	var material := ShaderMaterial.new()
	material.shader = PLANET_SHADER
	var path: String = "res://assets/planets/" + MAPS[name] + ".jpg"
	material.set_shader_parameter("has_surface", ResourceLoader.exists(path))
	if ResourceLoader.exists(path):
		material.set_shader_parameter("surface_map", load(path))
	material.set_shader_parameter("earth", name == "Earth")
	if name == "Earth":
		material.set_shader_parameter("night_map", load("res://assets/planets/2k_earth_nightmap.jpg"))
		material.set_shader_parameter("cloud_map", load("res://assets/planets/2k_earth_clouds.jpg"))
	globe.material_override = material
	var air := ShaderMaterial.new()
	air.shader = ATMOSPHERE_SHADER
	var color := Color(0.12, 0.43, 1.0, 0.7)
	if name == "Mars":
		color = Color(0.9, 0.31, 0.12, 0.22)
	elif name == "Venus":
		color = Color(0.95, 0.68, 0.25, 0.35)
	air.set_shader_parameter("atmosphere_color", color)
	atmosphere.material_override = air
	atmosphere.visible = name != "Mercury"
	rings.visible = name == "Saturn"
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

