extends MeshInstance2D
## Retired obstacle-only guide. Retains density settings for saved UI compatibility.
## Scientific paths now come exclusively from the selected particle/MHD result.
var base_count: int=32
var line_count: int=0
var mesh_builds: int=0
var preview: bool=false

func _ready() -> void:
	visible=false

func update_paths(_view: Control,_delta: float) -> void:
	visible=false
	line_count=0
