extends RefCounted
var dataset: RefCounted
var error: String=""
func load_path(path: String) -> void:
	dataset=preload("res://scripts/model/research_dataset.gd").new()
	error=dataset.load_path(path)
