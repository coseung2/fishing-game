extends Node3D
## Neo-tropical low-water margins. No simulated catch, cast, save, cue, or RNG here.
const D:="res://assets/photoreal/amazon_blackwater/life/"
const SHORE:=D+"channel.ogg"
const RAFT:=D+"raft_lap.ogg"
const FAR:=D+"forest_far.ogg"
const WEST:=D+"forest_west.ogg"
const EAST:=D+"forest_east.ogg"
const Birds:=preload("res://assets/photoreal/amazon_blackwater/life/NegroBirds.gd")
const Feather:=preload("res://assets/photoreal/amazon_blackwater/life/RiverFeather.gdshader")
const Soles:=preload("res://assets/photoreal/amazon_blackwater/life/NegroSoles.gd")
const Stock:=preload("res://scripts/audio/SurfaceFootsteps.gd")
const Specimen:=preload("res://Specimen.gd")
const Catalog:=preload("res://scripts/data/SanbitCatchProfile.gd")
var world
var tern:MultiMeshInstance3D
var macaw:MultiMeshInstance3D
var flash:MultiMeshInstance3D
var forests:Array[AudioStreamPlayer3D]=[]
var bass:Specimen
var bass_phase:=1.13
var alarm:=0.0
var _clock:=0.0
var period:="day"
var weather:="clear"
var _actor:WeakRef
var _old:WeakRef
var _soles:Soles

static func beds()->Dictionary:
	return {"shore":-15.0,"shore_stream":SHORE,"birds":-31.0,"birds_stream":FAR,"wind":-29.0}

static func forest_dbs(time_slot:String,sky:String)->Vector2:
	var d:float={"day":0.,"dawn":1.,"dusk":-5.,"night":-70.}.get(time_slot,0.)
	d+=float({"clear":0.,"overcast":-2.,"fog":-5.,"rain":-14.}.get(sky,0.))
	return Vector2(-9.5+d,-13.0+d)

static func heard_here(time_slot:String,sky:String)->PackedStringArray:
	var sounds:=PackedStringArray(["잔잔한 강물","통나무 부두 아래 잔물결"])
	if forest_dbs(time_slot,sky).x> -29.:sounds.append("이가포 숲의 새와 풀벌레")
	if sky=="rain":sounds.append("빗소리")
	return sounds

func install(place,firefly:MultiMeshInstance3D)->void:
	name="AmazonLife";world=place;world.add_child(self)
	# All original flock, drift and emitter calls precede this hook unchanged.
	# They keep the old RNG/flight-state sequence, even for a hidden individual.
	macaw=place._flocks[0].node
	remesh(place._flocks[0],Birds.make_macaw(),.478,4.65)
	macaw.multimesh.visible_instance_count=2
	tern=place._flocks[1].node
	remesh(place._flocks[1],Birds.make_tern(),.252,6.40)
	tern.multimesh.visible_instance_count=2
	place._flocks[1].radius=19.0
	tern.position=Vector3(6,4.1,-5)
	tern.custom_aabb=AABB(Vector3(-42,-8,-42),Vector3(84,20,84))
	# The unidentified high circling cards are not species evidence in this scene.
	# WeatherLook shows every flock again by day, so it is empty, not only hidden.
	place._flocks[2].node.visible=false
	place._flocks[2].node.multimesh.visible_instance_count=0
	flash=firefly
	flash.visible=false # no verified local seasonal light display. Not a daytime glitter effect.
	flash.multimesh.visible_instance_count=0
	for obj in place._emitters:
		var speaker:=obj as AudioStreamPlayer3D
		if speaker.stream.resource_path=="res://maps/audio/jungle.ogg":
			var path:=WEST if speaker.position.x<0 else EAST
			replace_loop(speaker,path)
			forests.append(speaker);speaker.unit_size=15.;speaker.max_distance=83.
		elif speaker.stream.resource_path=="res://maps/audio/lapping.ogg":
			replace_loop(speaker,RAFT)
			speaker.unit_size=3.5;speaker.max_distance=23.;speaker.volume_db=-13.5
	# Keep original moored-boat motor and its emitter; no underway wake is substituted.
	if is_instance_valid(world._land):
		for body in world._land.get_children():
			if body is StaticBody3D:body.set_meta(&"footstep_surface",Soles.GROUND)
	hear(period,weather)
	if world.scanned: install_fish()

static func remesh(flight:Dictionary,mesh:ArrayMesh,span:float,beat:float)->void:
	var n:MultiMeshInstance3D=flight.node
	var mat:=ShaderMaterial.new();mat.shader=Feather
	mat.set_shader_parameter("half_span",span);mat.set_shader_parameter("beat",beat);mat.set_shader_parameter("live_flock",true)
	n.multimesh.mesh=mesh;n.material_override=mat;flight.size=1.0

static func replace_loop(s:AudioStreamPlayer3D,path:String)->void:
	var playing:=s.playing;var at:=s.get_playback_position() if playing else 0.
	s.stream=load(path)
	if playing:s.play(fposmod(at,s.stream.get_length()))

func hear(time_slot:String,sky:String)->void:
	period=time_slot;weather=sky
	if not is_inside_tree():return
	var cam:=get_viewport().get_camera_3d()
	if (_actor==null or _actor.get_ref()==null) and cam!=null: lend_soles(cam.get_parent())
	if is_instance_valid(tern): tern.visible=time_slot!="night" and sky!="rain"
	if is_instance_valid(macaw): macaw.visible=time_slot!="night" and sky!="rain"

func power(on:bool)->void:
	# MapBase owns start/stop and RNG of the four existing positional sources.
	if not on and is_instance_valid(_soles):_soles.hush()

func lend_soles(actor:Node)->void:
	if not actor is CharacterBody3D or not ("footsteps" in actor):return
	if _actor!=null and _actor.get_ref()!=null:return
	var foot=actor.get("footsteps")
	if not foot is Stock or foot is Soles:return
	_soles=Soles.new();_soles.place=world;add_child(_soles)
	_soles.set_enabled(foot.enabled);foot.set_enabled(false)
	_actor=weakref(actor);_old=weakref(foot);actor.set("footsteps",_soles)

func _exit_tree()->void:
	var actor=_actor.get_ref() if _actor!=null else null
	var old=_old.get_ref() if _old!=null else null
	if is_instance_valid(actor) and is_instance_valid(old) and actor.get("footsteps")==_soles:
		actor.set("footsteps",old);old.set_enabled(_soles.enabled)
	_actor=null;_old=null

static func bass_point(t:float)->Vector3:
	return Vector3(-12.1+3.1*cos(t)+.46*cos(t*2.+.5),-1.05-.082*sin(t+.36),10.6+1.55*sin(t))

func install_fish()->void:
	if is_instance_valid(bass):return
	# One existing, catchable Cichla temensis model, not a new roster entry, toy
	# shoal, fake fish-ring or attraction. Read the unchanged catalog by stable stem.
	var ix:=-1
	for i in Catalog.species_count():
		if Catalog.model_for(i)=="peacock_bass":ix=i;break
	if ix<0:return
	# Bail out instead of swimming an obstructed or newly raised route.
	for sample in 96:
		var p:=bass_point(float(sample)*TAU/96.)
		for d:Vector2 in [Vector2.ZERO,Vector2(.26,.2),Vector2(.26,-.2),Vector2(-.26,.2),Vector2(-.26,-.2)]:
			var q:=p+Vector3(d.x,0,d.y)
			if world.shore(q.x,q.z)>-.9 or world.drawn_height(q.x,q.z)>q.y-.26 or world.cast_blocked(q):return
	bass=Specimen.new();bass.name="SpeckledPeacockBass";add_child(bass)
	bass.setup(ix,39.,74119)
	if bass._player==null or not bass._player.has_animation(&"Swim"):
		bass.free()
		bass=null
		return
	bass.scale=Vector3.ONE*.39
	bass.position=bass_point(bass_phase)
	bass.motion(3.2,.3)
	bass.in_open_air() # reduces the aquarium shader’s base emission by 95%; damp highlights in tannin.
	for n:MeshInstance3D in bass.find_children("*","MeshInstance3D",true,false):
		var mat:=n.material_override as ShaderMaterial
		if mat!=null:
			mat.set_shader_parameter("tint",Vector3(.38,.32,.23))
			mat.set_shader_parameter("gloss",.19)
	bass.visible=false
	if not world.splashed.is_connected(startle):world.splashed.connect(startle)

func startle(p:Vector3,force:=1.0)->void:
	if is_instance_valid(bass) and Vector2(bass.position.x-p.x,bass.position.z-p.z).length()<2.8 and force>.2:alarm=1.

func _process(dt:float)->void:
	if not is_instance_valid(world):return
	dt=minf(dt,.1);_clock+=dt
	var gain:=forest_dbs(period,weather)
	for idx in forests.size():
		var sp:=forests[idx];var want:=gain.x if sp.position.x<0 else gain.y
		sp.volume_db=move_toward(sp.volume_db,maxf(-80.,want),dt*18.)
	if not is_instance_valid(bass):return
	var camera:=get_viewport().get_camera_3d()
	var nearby:=camera!=null and camera.global_position.distance_to(bass.global_position)<(17. if bass.visible else 13.5)
	var show:=nearby and period!="night"
	if bass.visible!=show:bass.visible=show
	bass.set_process(show)
	if bass._player!=null: bass._player.active=show
	bass_phase=fposmod(bass_phase+dt*(.095+.031*sin(_clock*.15)+.28*alarm),TAU)
	var p:=bass_point(bass_phase)
	var ahead:=bass_point(bass_phase+.014)-p
	bass.rotation.y=atan2(-ahead.z,ahead.x)
	bass.position=p-Vector3.UP*(alarm*.11)
	if show:bass.motion(2.8+alarm*5.,.34+.42*alarm)
	alarm=move_toward(alarm,0.,dt*.47)
