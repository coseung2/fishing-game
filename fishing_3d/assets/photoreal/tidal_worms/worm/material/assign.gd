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
## Pull rig: head buried in the wall, tail held by the hand. The shader rebuilds
## this body from the centerline sampled out of the mesh, stretches only along
## the body and thins it as tension rises.
func set_pull(exposed_r: float, taut: float, thin: float, rig: float, slack: float = 0.0) -> void:
 if specimen_material:
  specimen_material.set_shader_parameter("pull_exposed", exposed_r)
  specimen_material.set_shader_parameter("pull_taut", clampf(taut, 0.0, 1.0))
  specimen_material.set_shader_parameter("pull_thin", clampf(thin, 0.0, 0.9))
  specimen_material.set_shader_parameter("pull_slack", clampf(slack, 0.0, 0.03))
  specimen_material.set_shader_parameter("pull_rig", 1.0 if rig > 0.0 else 0.0)
## Centerline (65 head->tail points in model metres) and rest length sampled from the mesh.
func set_body_line(points: PackedVector3Array, length_m: float) -> void:
 if specimen_material:
  if points.size() == 65:
   specimen_material.set_shader_parameter("pull_centerline", points)
  specimen_material.set_shader_parameter("body_length_m", length_m)
