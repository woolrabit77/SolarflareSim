extends Node2D
## Raster-only field coloring; physical particle integration remains Float64.
var segments:=PackedVector2Array()

func _ready() -> void:
	z_index=-1
	var shader_material:=ShaderMaterial.new()
	shader_material.shader=preload("res://assets/shaders/field_map.gdshader")
	shader_material.set_shader_parameter("trajectory_pass",true)
	shader_material.set_shader_parameter("pressure_enabled",false)
	material=shader_material

func _draw() -> void:
	if segments.size()>1:draw_multiline(segments,Color.WHITE,1.4,true)
