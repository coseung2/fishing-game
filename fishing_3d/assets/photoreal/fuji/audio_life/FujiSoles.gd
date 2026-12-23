extends "res://scripts/audio/SurfaceFootsteps.gd"
## Same Walker.travel(), grounding, ray, stride, release and M-key semantics; only
## Fuji's tagged terrain uses a different surface picker and recorded footfalls.
## The original player is restored as the map leaves the tree.
const PREFIX := "res://assets/photoreal/fuji/audio_life/"
const GROUND := &"fuji_ground"
var place
var _indices_by_ground := [0, 2]


func set_enabled(value: bool) -> void:
	super.set_enabled(value)
	if value and not _clips.has(&"leaves_1"):
		for material in ["leaves", "gravel"]:
			for take in range(1, 5):
				var id := StringName("%s_%d" % [material, take])
				_clips[id] = load(PREFIX + String(id) + ".wav")


func _underfoot(actor: CharacterBody3D) -> StringName:
	var material := super._underfoot(actor)
	# Wood only ever comes from a real tagged walkable collider. A ray that
	# missed, or struck an untagged prop, must never become a gravel sound.
	if material != GROUND or not is_instance_valid(place): return material
	var p := place.to_local(actor.global_position) as Vector3
	var leaves: bool = place.ground_color(p.x, p.z).a >= .5
	var surface := 1 if leaves else 0
	var take: int = _indices_by_ground[surface]
	_indices_by_ground[surface] = (take + 1) % 4
	return StringName("%s_%d" % ["leaves" if leaves else "gravel", take + 1])
