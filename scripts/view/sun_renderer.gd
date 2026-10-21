extends Node
const SUN_SHADER = preload("res://assets/shaders/sun.gdshader")
var viewport: SubViewport
var texture: ViewportTexture
var material: ShaderMaterial
var last_time: float = -1.0

func _ready() -> void:
	viewport = SubViewport.new()
	viewport.size = Vector2i(384, 384)
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	var disk := ColorRect.new()
	disk.size = Vector2(384, 384)
	material = ShaderMaterial.new()
	material.shader = SUN_SHADER
	disk.material = material
	viewport.add_child(disk)
	texture = viewport.get_texture()

func set_time(time_s: float) -> void:
	if time_s == last_time:
		return
	last_time = time_s
	material.set_shader_parameter("visual_phase", fmod(time_s / 10000.0, 4096.0))
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
