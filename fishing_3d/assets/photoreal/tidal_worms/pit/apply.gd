@tool
extends Node3D
## Original entry points and Imported/.../Carrier retained. Per-instance water toggle.
@export var finish: ShaderMaterial
@export var water_finish: ShaderMaterial
const SWITCH_M := 3.25

func _ready() -> void:
 for n: Node in find_children("*", "MeshInstance3D", true, false):
  var m := n as MeshInstance3D
  var q := String(get_path_to(m))
  if q.begins_with("MuddyPool/"):
   m.material_override = water_finish
   m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
   m.visible = water_finish != null
   continue
  m.material_override = finish
  m.visible = finish != null
  m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
  # Godot visibility ranges apply per GeometryInstance, not the imported Node3D wrapper.
  if q.begins_with("Lod1/"):
   m.visibility_range_begin = SWITCH_M
  else:
   m.visibility_range_end = SWITCH_M
  m.visibility_range_begin_margin = 0.0
  m.visibility_range_end_margin = 0.0

func set_pool_visible(on: bool) -> void:
 var p := get_node_or_null("MuddyPool") as Node3D
 if p != null:
  p.visible = on
