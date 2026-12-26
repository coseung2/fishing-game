@tool
extends Node3D
## Data channels are NOT albedo. ShaderMaterial overrides standard glTF tint on a per-specimen copy.
@export var cuticle_material: ShaderMaterial
var specimen_material: ShaderMaterial
func _ready() -> void:
 specimen_material = cuticle_material.duplicate() as ShaderMaterial
 _bind(self)
func _bind(n: Node) -> void:
 if n is MeshInstance3D:
  (n as MeshInstance3D).material_override = specimen_material
  (n as MeshInstance3D).extra_cull_margin = 0.007
 for ch in n.get_children():
  _bind(ch)
## Pass externally sampled physics/animation phase in radians. amplitude zero rests.
func set_wiggle(phase_radians: float, amplitude_m: float) -> void:
 if specimen_material:
  specimen_material.set_shader_parameter("phase_radians", phase_radians)
  specimen_material.set_shader_parameter("travel_amplitude_m", clampf(amplitude_m, 0., .006))
