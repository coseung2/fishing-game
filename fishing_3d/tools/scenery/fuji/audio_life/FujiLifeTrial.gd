extends SceneTree
## Standalone playback/collision/lifecycle check (Godot --headless --audio-driver Dummy).
## Uses the actual shared sole player and scene physics; the fixture is **not** RTX evidence.
const Profile := preload("res://assets/photoreal/fuji/audio_life/FujiShoreLife.gd")
const Soles := preload("res://assets/photoreal/fuji/audio_life/FujiSoles.gd")
const Common := preload("res://scripts/audio/SurfaceFootsteps.gd")
var good := 0
var bad := 0

class Fixture extends Node3D:
	signal splashed(at: Vector3, force: float)
	var scanned := false
	var audible := false
	var _land := MeshInstance3D.new()
	var raise_test_bank := false
	func ground_color(x:float,_z:float)->Color: return Color(1,1,1,1 if x>0 else 0)
	func shore(_x:float,_z:float)->float: return -3
	func drawn_height(_x:float,_z:float)->float: return .5 if raise_test_bank else -1.5
	func height(x:float,z:float)->float: return drawn_height(x,z)
	func cast_blocked(_point:Vector3)->bool: return false
	func unseen(mm:MultiMesh)->void:
		var buffer:=PackedFloat32Array()
		buffer.resize(mm.instance_count*(12+(4 if mm.use_colors else 0)+(4 if mm.use_custom_data else 0)))
		mm.buffer=buffer

class WalkerFixture extends CharacterBody3D:
	var footsteps := Common.new()

func _initialize()->void: call_deferred("exercise")
func check(ok:bool,why:String)->void:
	if ok: good+=1
	else:
		bad+=1
		printerr("FUJI_LIFE_FAIL: ", why)

func floor_at(parent:Node3D, pos:Vector3, size:Vector3, kind:StringName=&"")->StaticBody3D:
	var body:=StaticBody3D.new()
	parent.add_child(body)
	body.position=pos
	var collider:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=size
	collider.shape=box
	body.add_child(collider)
	if kind!=&"": body.set_meta(&"footstep_surface",kind)
	return body

func exercise()->void:
	var place:=Fixture.new()
	root.add_child(place)
	place.add_child(place._land)
	var real_land:=floor_at(place._land,Vector3(0,-.5,0),Vector3(18,1,5))
	floor_at(place,Vector3(12,-.5,0),Vector3(3,1,5),&"wood")
	floor_at(place,Vector3(16,-.5,0),Vector3(2,1,5))
	# Run actual LakeLife's meshes and swimming, not just the unscanned branch.
	place.scanned=true
	var life:=Profile.new()
	life.setup(place)
	check(real_land.get_meta(&"footstep_surface") == Soles.GROUND, "only terrain marked")
	for i in 2:
		check(Profile.route_for(place,i).size()==40,"closed swim path")
	place.raise_test_bank=true
	check(Profile.route_for(place,0).is_empty(),"future dry geometry rejects course")
	place.raise_test_bank=false
	check(life._shoals.size()==2,"two instanced schools")
	if life._shoals.size()==2:
		for i in 2:
			var school:Dictionary=life._shoals[i]
			check(school.nodes.size()==2 and school.nodes[0].multimesh.instance_count==[9,13][i],"true near/far fry")
			for n in school.nodes: check(n.position.is_equal_approx(school.at) and n.layers==2,"first frame submerged / mirror excluded")
			place.splashed.emit(school.at+Vector3.RIGHT,.8)
			check(school.fear>0,"cast splash startles only scenery school")
	var walker:=WalkerFixture.new()
	root.add_child(walker)
	walker.add_child(walker.footsteps)
	var camera:=Camera3D.new()
	walker.add_child(camera)
	camera.current=true
	var stock:=walker.footsteps
	walker.position=Vector3(-3,.015,0)
	var cs:=CollisionShape3D.new()
	var cap:=CapsuleShape3D.new()
	cap.height=1.7; cap.radius=.28
	cs.position.y=.85; cs.shape=cap; walker.add_child(cs)
	life.hear("day","clear")
	check(walker.footsteps is Soles and not walker.footsteps.enabled, "bound to real player, muted")
	var fuji=walker.footsteps
	stock.hush()
	for h in ["dawn","day","dusk","night"]:
		for w in ["clear","rain","fog","overcast"]:
			for i in 2:
				var gap:=Profile.call_gap(i,h,w)
				check((gap==0)==(h=="night" or w=="rain"),"bird night/rain gate")
	place.audible=true; fuji.set_enabled(true); life.power(true)
	fuji.hush()
	await physics_frame; await physics_frame
	for x in [-3.0,3.0,12.0,16.0,22.0]:
		walker.position=Vector3(x,.01,0)
		await physics_frame; await physics_frame
		var s=fuji._underfoot(walker)
		if x == -3: check(String(s).begins_with("gravel"), "painted shingle, real ray")
		elif x == 3: check(String(s).begins_with("leaves"), "leaf litter, real ray")
		elif x == 12: check(s==&"wood", "only tagged deck uses wood")
		else: check(s==&"", "untagged prop/air never make footsteps")
	walker.position=Vector3(-3,.01,0)
	var emitted := {}
	for i in 135:
		await physics_frame
		var before:=walker.position
		var was:=walker.is_on_floor()
		walker.velocity=Vector3(0,-2,1.7 if i<62 else -1.7)
		walker.move_and_slide()
		fuji.travel(walker,before,Vector3.FORWARD if i>=62 else Vector3.BACK,was,1.0/60.0)
		if fuji.playing: emitted[fuji.stream.resource_path]=true
	check(emitted.size()>=3, "actual grounded walk emits several distinct recorded contacts")
	fuji.travel(walker,walker.position,Vector3.FORWARD,true,1.0/60.0)
	check(not fuji.playing,"no displaced step when blocked/standing")
	life._silence=[0.0,0.0]
	life._seen=Vector3.ZERO
	life._birds(.01)
	check(life._voices[0].playing and life._voices[1].playing,"nearby calls start when audible")
	life.hear("night","clear")
	life._birds(.01)
	check(not life._voices[0].playing and not life._voices[1].playing,"night stops both wild calls")
	life.hear("day","clear")
	life._silence=[0.0,0.0]; life._birds(.01)
	place.audible=false; fuji.set_enabled(false); life.power(false)
	check(not life._voices[0].playing and not fuji.playing,"mute closes calls and footfalls")
	root.remove_child(place)
	check(walker.footsteps==stock and not stock.enabled,"leave restores original live mute state")
	place.free()
	walker.free()
	# The mixer releases an interrupted play on its own thread. Let Dummy
	# consume the final stop before destroying AudioServer.
	await create_timer(.35).timeout
	print("FUJI_LIFE: ",good," passed, ",bad," failed")
	quit(1 if bad else 0)
