extends Node
## Imported only into a disposable CI project. The normal release never loads this.
## Skip expensive lake/reflection rendering on software WebGL, not input or physics.
var lake

func _ready() -> void:
	get_tree().root.disable_3d = true

func _process(_dt: float) -> void:
	if not is_instance_valid(lake):
		lake = get_tree().current_scene
	if lake == null:
		return
	# The lake simulation, HUD and catch flow remain active. Render the real tank
	# scene so reloading the catch can also be verified visually.
	var tank: bool = lake.screen == "tank"
	var root := get_tree().root
	if root.disable_3d == tank:
		root.disable_3d = not tank
	if not lake.w.reflection.disable_3d:
		lake.w.reflection.disable_3d = true
		lake.w.reflection.render_target_update_mode = SubViewport.UPDATE_DISABLED
