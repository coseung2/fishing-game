extends "res://scripts/audio/SurfaceFootsteps.gd"
## Keep the Walker's one real ray and distance/ground/rollback/M semantics.
## Only an actual deck collider or soft bank soil uses this place's recordings.
const DIR := "res://assets/photoreal/cypress/life/"
const GROUND := &"caddo_ground"
var place
var next_take := [0,2]

func set_enabled(on: bool) -> void:
	super.set_enabled(on)
	if on and not _clips.has(&"plank_1"):
		for kind in ["plank","mud"]:
			for n in range(1,5):
				var key := StringName("%s_%d"%[kind,n])
				_clips[key] = load(DIR+String(key)+".wav")

func _underfoot(actor: CharacterBody3D) -> StringName:
	var tag := super._underfoot(actor)
	var wet := false
	if tag == GROUND and is_instance_valid(place):
		var p: Vector3 = place.to_local(actor.global_position)
		# Real painted shoreline, not the synthetic 'land' shore() rectangle under the deck.
		# Up on dry ground, use the stock soft-soil brush instead of squelching everywhere.
		var v:=Vector2(p.x-place.CENTER.x,p.z-place.CENTER.z)
		var bank:float=v.length()-place.radius_at(v.angle())
		if bank > 2.9: return &"soil"
		wet=true
	elif tag != &"wood": return tag
	var index:=1 if wet else 0
	var n:int=next_take[index]
	next_take[index]=(n+1)%4
	return StringName("%s_%d"%["mud" if wet else "plank",n+1])
