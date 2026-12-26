extends "res://scripts/audio/SurfaceFootsteps.gd"
## The one real Walker ray identifies the supporting body. The native cadence,
## slope, menu, airborne, collision and M logic stay with Walker/SurfaceFootsteps.
const DIR := "res://assets/photoreal/amazon_blackwater/life/"
const GROUND := &"rio_negro_terrain"
var place
var take := [0,2]

func set_enabled(on:bool) -> void:
	super.set_enabled(on)
	if on and not _clips.has(&"raft_1"):
		for kind in ["raft","sand"]:
			for n in range(1,5):
				var key:=StringName("%s_%d"%[kind,n])
				_clips[key]=load(DIR+String(key)+".wav")

func _underfoot(actor:CharacterBody3D) -> StringName:
	var hit:=super._underfoot(actor)
	var which:=0
	if hit==GROUND and is_instance_valid(place):
		var p:Vector3=place.to_local(actor.global_position)
		if place.ground_color(p.x,p.z).a>=.5: return &"soil"
		which=1
	elif hit!=&"wood": return hit
	var i:int=take[which]
	take[which]=(i+1)%4
	return StringName("%s_%d"%["raft" if which==0 else "sand",i+1])
