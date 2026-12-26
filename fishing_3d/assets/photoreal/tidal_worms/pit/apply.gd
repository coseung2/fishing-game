@tool
extends Node3D
## Self-contained: no map or shared shader scripts. Moving this folder as a unit is supported.
@export var finish: ShaderMaterial
func _ready() -> void:
 for n in find_children("*", "MeshInstance3D", true, false):
  var m := n as MeshInstance3D
  if is_instance_valid(m) and finish != null:
   m.material_override = finish
   m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

  else:
   # A plain GLB cap is not a hole. Fail closed instead of drawing a fake dark circle.
   if is_instance_valid(m):m.visible=false
