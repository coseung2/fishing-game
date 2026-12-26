@tool
extends Node3D
## Asset-only setup. No game class, no dependencies outside this directory.
@export var cloth_surface: ShaderMaterial
func _ready() -> void:
    # Hard visibility ranges use no overlapping band, so only one complete prop is selected.
    var cuts := PackedFloat32Array([0.0, 10.0, 28.0, 0.0])
    for level in range(3):
        var branch := get_node("LOD%d" % level)
        for entry in branch.find_children("*", "MeshInstance3D", true, false):
            var mesh := entry as MeshInstance3D
            mesh.material_override = cloth_surface
            mesh.visibility_range_begin = cuts[level]
            mesh.visibility_range_end = cuts[level+1]
            mesh.visibility_range_begin_margin = 0.0
            mesh.visibility_range_end_margin = 0.0
            mesh.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
