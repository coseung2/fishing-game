extends "res://maps/LakeLife.gd"
## Caddo summer at the pier. Keep the stock map's stochastic game rise/landing
## signal; all animals below are decorative and have two independent local RNGs.
const DIR_HERE := "res://assets/photoreal/cypress/life/"
const SHORE := DIR_HERE+"open_water.ogg"
const PILE := DIR_HERE+"piles.ogg"
const KATYDIDS := preload("res://assets/photoreal/cypress/life/katydids.ogg")
const FROGS := [preload("res://assets/photoreal/cypress/life/bullfrog_1.ogg"),preload("res://assets/photoreal/cypress/life/bullfrog_2.ogg")]
const EGRET := preload("res://assets/photoreal/cypress/life/egret_pass.ogg")
const EYE_MESH := preload("res://assets/photoreal/cypress/life/EgretMesh.gd")
const PLUMAGE := preload("res://assets/photoreal/cypress/life/EgretFlight.gdshader")
const Soles := preload("res://assets/photoreal/cypress/life/CypressSoles.gd")
const StockSoles := preload("res://scripts/audio/SurfaceFootsteps.gd")
const HOMES := [Vector2(-8.2,.2),Vector2(5.1,-7.8)]
var call_rng := RandomNumberGenerator.new()
var time_to_call := [9.0,38.0]
var calling_egret := -1
var flights := []
var eg: MultiMeshInstance3D
var flashes := []
var insects: AudioStreamPlayer3D
var _actor: WeakRef
var _stock: WeakRef
var _soles: Soles

static func soundscape() -> Dictionary:
	# Global shore is the barely moving lake, unlike the distinct piling
	# close pass. Reeds carry the existing map-specific breeze, not spring peepers.
	return {"birds":-26.0,"birds_stream":"res://maps/audio/reeds.ogg","wind":-29.0,
		"shore":-13.0,"shore_stream":SHORE}

func install(place, flock_node:MultiMeshInstance3D, patches:Array) -> void:
	name="CypressLife"
	world=place
	world.add_child(self)
	rng.seed=5329701 # only visual decoration
	call_rng.seed=5329703 # never world._build_rng, motion_rng, game or bite RNG
	eg=flock_node
	# Keep the exact flock positions, orbit RNG and bird count; replace its
	# stock gull card wings in place with a folded-neck, closed-volume egret.
	var plume:=ShaderMaterial.new()
	plume.shader=PLUMAGE
	eg.multimesh.mesh=EYE_MESH.make()
	eg.material_override=plume
	for entry in world._flocks:
		if entry.node==eg:
			entry.size=1.0
			flights=entry.birds
	flashes=patches
	for k in patches.size():
		var node:MultiMeshInstance3D=patches[k]
		var alpha:=1.81 if k==0 else 1.23
		var centre:=edge_at(world,alpha,.6)
		node.position=centre
		var mm:=node.multimesh
		# The usual map motion RNG has already advanced for the original
		# 60/40 particles. Relocate just the handful that can actually appear.
		for i in (9 if k==0 else 6):
			var a:=alpha+rng.randf_range(-.095,.095)
			var p:=edge_at(world,a,rng.randf_range(-.40,1.45))
			p.y=maxf(0.0,world.drawn_height(p.x,p.z))+rng.randf_range(.34,.94)
			mm.set_instance_transform(i,Transform3D(Basis(),p-centre))
		mm.visible_instance_count=0
		node.visible=false
		node.custom_aabb=AABB(Vector3(-11,-1.5,-9),Vector3(22,7,18))
		node.visibility_range_end=57
		node.material_override=node.material_override.duplicate()
		node.material_override.set_shader_parameter("size",.023)
		node.material_override.set_shader_parameter("wander",.27)
		node.material_override.set_shader_parameter("rise",.19)
		node.material_override.set_shader_parameter("strength",.78)
	if is_instance_valid(world._land):
		for body in world._land.get_children():
			if body is StaticBody3D: body.set_meta(&"footstep_surface",Soles.GROUND)
	insects=_speaker(12,70)
	insects.stream=KATYDIDS
	insects.position=edge_at(world,1.30,.9)+Vector3.UP*1.4
	insects.volume_db=-44.0
	for i in 2: _voices.append(_speaker(11.0 if i==0 else 18.0,72 if i==0 else 106))
	if not world.scanned: return
	# The site supports sunfish in late spring/summer. These unlabelled small
	# shoals are not catch targets; the map still owns its original 10/.28 rises.
	var close:=_fish("fry","l0","bluegill",Vector3(.44,.47,.34),.10,.20)
	var far:=_fish("fry","l1","bluegill",Vector3(.44,.47,.34),.10,.20)
	for i in HOMES.size():
		var path:=route_for(world,i)
		if path.is_empty(): continue
		_shoal([close,far],path,7 if i==0 else 5,.079,.24,.18)
		for node in _shoals.back().nodes:
			node.position=_shoals.back().at
			node.set_instance_shader_parameter("centre",node.position)
	world.splashed.connect(startle)

func _speaker(unit:float,reach:float) -> AudioStreamPlayer3D:
	var s:=AudioStreamPlayer3D.new()
	s.unit_size=unit; s.max_distance=reach
	s.attenuation_filter_cutoff_hz=5600; s.attenuation_filter_db=-14
	add_child(s)
	return s

static func edge_at(place, angle:float, offset:float) -> Vector3:
	var r:float=place.radius_at(angle)+offset
	return place.CENTER+Vector3(cos(angle)*r,0,sin(angle)*r)

static func route_for(place,bank:int) -> PackedVector3Array:
	var out:=PackedVector3Array()
	if bank<0 or bank>=HOMES.size(): return out
	for i in 36:
		var a:=float(i)*TAU/36
		var p:Vector2=HOMES[bank]+Vector2(1.16*cos(a)+.18*cos(2*a),.64*sin(a))
		var depth:=.25+.03*sin(a+.2)+bank*.04
		# Local B direction is off the moored boat and both routes sit beside
		# the dock, never under the boards. Clearance includes shoal spread.
		for d:Vector2 in [Vector2.ZERO,Vector2(.87,.87),Vector2(.87,-.87),Vector2(-.87,.87),Vector2(-.87,-.87)]:
			var q:=p+d
			if place.shore(q.x,q.y)>=-.8 or place.drawn_height(q.x,q.y)>-depth-.19 or place.cast_blocked(Vector3(q.x,0,q.y)):
				return PackedVector3Array()
		out.append(Vector3(p.x,-depth,p.y))
	return out

static func insect_db(hour:String,sky:String) -> float:
	var db:float={"day":-80.,"dawn":-30.,"dusk":-17.,"night":-12.}.get(hour,-80.)
	if db<=-79.: return -80.
	return db + (-13.0 if sky=="rain" else (-3.0 if sky=="fog" else 0.0))

static func call_gap(index:int,hour:String,sky:String) -> float:
	if index==0:
		var gap_s:float={"dawn":74.0,"dusk":42.0,"night":23.0}.get(hour,0.0)
		return gap_s*(1.35 if sky=="rain" else 1.0)
	if hour=="night" or sky=="rain": return 0
	return float({"dawn":94.0,"day":190.0,"dusk":112.0}.get(hour,0.0))*(1.3 if sky=="fog" else 1.0)

static func fireflies_at(minute:float,sky:String) -> float:
	# Caddo summer's 18:00 reference has sun ~28° above the horizon, not
	# twilight. Fade a small reed-bank congregation in only after ~20:20 CDT.
	if sky=="rain" or minute<1218.0 or minute>1400.: return 0.
	return smoothstep(1218.,1240.,minute)*(1.-smoothstep(1320.,1400.,minute))*(.55 if sky=="fog" else 1.0)

static func heard_here(hour:String,sky:String) -> PackedStringArray:
	var out:=PackedStringArray(["잔잔한 호숫물","잔교 아래 잔물결"])
	if insect_db(hour,sky)>-40.: out.append("갈대 너머 여치")
	if call_gap(0,hour,sky)>0.: out.append("물가 황소개구리")
	if call_gap(1,hour,sky)>0.: out.append("멀리 나는 대백로")
	return out

func hear(hour:String,sky:String) -> void:
	super.hear(hour,sky)
	if not is_inside_tree(): return
	var cam:=get_viewport().get_camera_3d()
	if (_actor==null or _actor.get_ref()==null) and cam!=null: lend_soles(cam.get_parent())
	var minute:float={"dawn":340.,"day":840.,"dusk":1080.,"night":1260.}.get(hour,840.)
	var game:=world.get_parent() as Node
	if game!=null and "clock" in game and game.get("clock")!=null:
		minute=float(game.get("clock").minute)
	var light:=fireflies_at(minute,sky)
	for i in flashes.size():
		var node:MultiMeshInstance3D=flashes[i]
		var count:=roundi((9.0 if i==0 else 6.0)*light)
		if node.multimesh.visible_instance_count!=count: node.multimesh.visible_instance_count=count
		if node.visible!=(count>0): node.visible=count>0
	if is_instance_valid(eg): eg.visible=(hour!="night")
	for i in _voices.size():
		if call_gap(i,period,weather)<=0 and _voices[i].playing: _voices[i].stop()

func lend_soles(actor:Node) -> void:
	if not actor is CharacterBody3D or not ("footsteps" in actor): return
	if _actor!=null and _actor.get_ref()!=null: return
	var old=actor.get("footsteps")
	if not old is StockSoles or old is Soles: return
	_soles=Soles.new(); _soles.place=world
	add_child(_soles)
	_soles.set_enabled(old.enabled)
	old.set_enabled(false); _actor=weakref(actor); _stock=weakref(old)
	actor.set("footsteps",_soles)

func _exit_tree() -> void:
	var actor=_actor.get_ref() if _actor!=null else null
	var old=_stock.get_ref() if _stock!=null else null
	if is_instance_valid(actor) and is_instance_valid(old) and actor.get("footsteps")==_soles:
		actor.set("footsteps",old); old.set_enabled(_soles.enabled)
	_actor=null; _stock=null

func power(on:bool) -> void:
	if not on:
		if is_instance_valid(insects): insects.stop()
		for s in _voices: s.stop()
		if is_instance_valid(_soles): _soles.hush()

func _soundscape(dt:float) -> void:
	if not world.audible: return
	if calling_egret>=0 and _voices[1].playing:
		_voices[1].position=eg.transform*(flights[calling_egret].last as Vector3)
	var volume:=insect_db(period,weather)
	if volume > -79.0:
		if not insects.playing:
			insects.volume_db=volume-13.0
			insects.play(call_rng.randf_range(0.0,insects.stream.get_length()*.90))
		insects.volume_db=move_toward(insects.volume_db,volume,dt*8.)
	elif insects.playing:
		insects.volume_db=move_toward(insects.volume_db,-67.,dt*16.)
		if insects.volume_db< -60.: insects.stop()
	for i in 2:
		var gap_s:=call_gap(i,period,weather)
		if gap_s<=0: continue
		time_to_call[i]=minf(float(time_to_call[i]),gap_s*1.5)-dt
		if time_to_call[i]>0: continue
		time_to_call[i]=call_rng.randf_range(.72,1.50)*gap_s
		var s:AudioStreamPlayer3D=_voices[i]
		if i==0:
			s.position=edge_at(world,call_rng.randf_range(1.22,1.39) if call_rng.randf()<.6 else call_rng.randf_range(1.81,2.10),-.4)+Vector3.UP*.12
			s.stream=FROGS[call_rng.randi()%FROGS.size()]
			s.volume_db=-8.0+call_rng.randf_range(-2.0,.4)
		else:
			# The call travels with a visible bird, not an unrelated random speaker.
			if flights.is_empty(): continue
			var ix:=call_rng.randi()%flights.size()
			calling_egret=ix
			s.position=eg.transform*(flights[ix].last as Vector3)
			s.stream=EGRET; s.volume_db=-13.0
		if s.position.distance_squared_to(_seen)>s.max_distance*s.max_distance: continue
		s.pitch_scale=call_rng.randf_range(.986,1.016); s.play()

func _process(dt:float) -> void:
	dt=minf(dt,.1)
	_clock+=dt
	var cam:=get_viewport().get_camera_3d()
	if cam==null: return
	var eye:=cam.global_position
	if _seen==Vector3.ZERO or eye.distance_to(_seen)>6.0: _seen=eye
	_speed=lerpf(_speed,Vector2(eye.x-_seen.x,eye.z-_seen.z).length()/maxf(dt,.001),minf(1.,6.*dt))
	_seen=eye
	_still=_still+dt if _speed<.25 else 0.
	_soundscape(dt)
	if not _shoals.is_empty(): _swim(dt)
