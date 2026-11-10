extends SceneTree
func _initialize() -> void:
	var generator := RandomNumberGenerator.new()
	generator.seed = 20261015
	var initial_state := str(generator.state)
	var draws: Array = []
	for i in range(8):
		var before := str(generator.state)
		var values := PackedFloat64Array([generator.randfn(0.0, 1.0), generator.randf_range(-1.0, 1.0)])
		draws.append({"before": before, "after": str(generator.state), "values": Array(values), "f64_bytes_hex": values.to_byte_array().hex_encode()})
	print("AUDIT_RNG: " + JSON.stringify({"version": Engine.get_version_info(), "seed": "20261015", "initial_state": initial_state, "draw_order": "randfn(0,1), randf_range(-1,1), repeated eight times", "draws": draws}))
	quit(0)
