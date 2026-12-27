@tool
extends Node3D
## Metres, +Y up. +Z = closure/front. Angle opens back around the -X axis.
@export_range(0.0, 108.0, 0.1) var lid_angle_degrees: float = 0.0:
	set(value):
		lid_angle_degrees = clampf(value, 0.0, 108.0)
		if is_node_ready(): _pose()
@export_enum("Near", "Far", "Camera") var lod_mode: int = 0:
	set(value):
		lod_mode = value
		if is_node_ready(): _apply_lod()
var _far := false
func _ready() -> void:
	_pose()
	_apply_lod()
func set_open_fraction(fraction: float) -> void:
	lid_angle_degrees = clampf(fraction, 0.0, 1.0) * 108.0
func _pose() -> void:
	for path in ["Near", "Far"]:
		var pivot := get_node(path).find_child("LidHinge", true, false) as Node3D
		if pivot: pivot.rotation.x = -deg_to_rad(lid_angle_degrees)
func _apply_lod() -> void:
	if lod_mode != 2: _far = (lod_mode == 1)
	$Near.visible = not _far
	$Far.visible = _far
	set_process(lod_mode == 2 and not Engine.is_editor_hint())
func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if not cam: return
	var distance := cam.global_position.distance_to(global_position)
	if (not _far and distance > 2.2) or (_far and distance < 1.8):
		_far = not _far
		_apply_lod()

