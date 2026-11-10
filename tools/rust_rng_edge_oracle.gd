extends SceneTree
const W=preload("res://tools/rust_oracle.gd")
func _initialize()->void:
	var samples:=[]
	for state in [0,1,-1,-9223372036854775807-1,9223372036854775807]:
		var rng:=RandomNumberGenerator.new()
		rng.state=state
		var n:=rng.randfn(37.25,1.125)
		var after_normal:=str(rng.state)
		var r:=rng.randf_range(-3.75,10.125)
		samples.append({"before":str(state),"normal":n,"after_normal":after_normal,"range":r,"after_range":str(rng.state)})
	var text:=JSON.stringify(W.wire(samples),"",true)+"\n"
	var path:="res://rust/fixtures/godot-rng-edges-v1.json"
	if FileAccess.file_exists(path):
		if FileAccess.get_file_as_string(path)!=text:quit(1);return
	else:
		var file:=FileAccess.open(path,FileAccess.WRITE);file.store_string(text)
	print("RNG EDGE ORACLE: zero exponent, epsilon normal path, signed state boundaries")
	quit(0)
