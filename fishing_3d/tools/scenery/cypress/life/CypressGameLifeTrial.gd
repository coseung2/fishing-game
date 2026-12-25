extends SceneTree
## From an *isolated* copy: actual Lake.tscn travel, M, WASD, and return.
const Scene := preload("res://Lake.tscn")
const Habitat := preload("res://maps/photoreal/CypressLife.gd")
const Soles := preload("res://assets/photoreal/cypress/life/CypressSoles.gd")
var game
var failed:=0
var passed:=0
var footfalls:={}
var previous_voice:=0
var tidemark:=PackedVector3Array()

func _initialize() -> void: call_deferred("run")
func check(value:bool,msg:String) -> void:
	if value: passed+=1
	else:
		failed+=1; printerr("CYPRESS_GAME_LIFE_FAIL ",msg)

func key(code:Key,on:bool,physical:=true) -> void:
	var e:=InputEventKey.new()
	e.keycode=code; e.physical_keycode=code; e.pressed=on
	if physical: Input.parse_input_event(e); Input.flush_buffered_events()
	else: root.push_input(e,true)

func ticks(n:int) -> void:
	for i in n:
		await physics_frame
		var foot=game.p.footsteps
		if foot==null or not foot.playing: continue
		var playback=foot.get_stream_playback()
		if playback==null or playback.get_instance_id()==previous_voice: continue
		previous_voice=playback.get_instance_id()
		var file:String=foot.stream.resource_path.get_file()
		var label:String=file if not file.is_empty() else foot.stream.resource_name
		footfalls[label]=int(footfalls.get(label,0))+1
		if label.begins_with("mud_"): tidemark.append(game.p.position)

func walk(code:Key,n:int) -> void:
	key(code,true)
	await ticks(n)
	key(code,false)
	await ticks(5)

func run() -> void:
	var home:=OS.get_environment("HOME")
	if (DisplayServer.get_name()!="headless" or OS.get_environment("XDG_DATA_HOME")!=home.path_join("data")
			or ProjectSettings.globalize_path("res://project.godot")!=home.path_join("fishing_3d/project.godot")):
		printerr("Use a disposable HOME, HOME/data and HOME/fishing_3d as the project root."); quit(2); return
	var temp:=DirAccess.create_temp("caddo-audio",false)
	game=Scene.instantiate()
	game.save_path=temp.get_current_dir().path_join("journal.json")
	game.aquarium_save_path=temp.get_current_dir().path_join("decor.json")
	game._shop_profile_dir=temp.get_current_dir()
	root.add_child(game)
	var original=game.p.footsteps
	check(not game.audible,"new saved profile muted")
	if not game.travel("cypress_bayou") or not game.w.has_node("CypressLife"):
		printerr("Cypress hooks absent on the travelled map");game.free();quit(1);return
	var w=game.w
	var life=w.get_node("CypressLife")
	check(game.shore_audio.stream.resource_path==Habitat.SHORE and w._emitters.size()==1 and w._emitters[0].stream.resource_path==Habitat.PILE,"separate open water and piling recordings, with one positional loop")
	check(w.rise_every==10.0 and w.jump_share==.28 and w.rise_spots.size()>100,"stock gameplay rise profile")
	for i in 2: check(Habitat.route_for(w,i).size()==36,"safe course %d over real channel"%i)
	check(w._flocks.size()==1 and w._flocks[0].birds.size()==3 and life.eg.multimesh.mesh.get_faces().size()>1100,"three existing flight paths, closed bespoke waders")
	key(KEY_ENTER,true,false);key(KEY_ENTER,false,false)
	await ticks(36)
	check(game.screen=="play" and game.p.footsteps is Soles and not game.p.footsteps.enabled,"actual Walker borrows silent shoes")
	check(not life.insects.playing and not w._emitters[0].playing,"no map-local sound on arrival")
	game.clock.set_minute(1080);game.weather.current="clear"
	key(KEY_M,true,false);key(KEY_M,false,false)
	await ticks(6)
	check(game.audible and game.p.footsteps.enabled and life.insects.playing and w._emitters[0].playing,"M starts map/marsh/deck sounds")
	check(not life.flashes[0].visible and life.eg.visible,"18:00 hot evening: egrets, no bright fireflies")
	var world_motion_before:int=w.motion_rng.state
	life.time_to_call=[0.,0.];life._soundscape(.01)
	check(life._voices[0].playing and life._voices[0].stream in Habitat.FROGS and life._voices[1].playing and life._voices[1].stream==Habitat.EGRET,"physical bullfrog emitter and spatial egret call")
	check(w.motion_rng.state==world_motion_before,"animals do not draw from the world's motion RNG")
	game.clock.set_minute(1255);await ticks(1)
	check(life.flashes[0].multimesh.visible_instance_count==9 and life.flashes[1].multimesh.visible_instance_count==6 and not life.eg.visible and not life._voices[1].playing,"20:55 small bank groups, silent egrets")
	game.weather.current="rain"; await ticks(1)
	check(not life.flashes[0].visible and Habitat.call_gap(0,"night","rain")>0,"rain stops firefly display but not all frogs")
	game.clock.set_minute(1080);game.weather.current="clear"
	var spawn:Vector3=game.p.position
	game.p.look(Vector2(game.p.rotation.y/.0024,0))
	# Dock is ~37 m long; stay between its original colliders then walk down
	# the muddy west bank. No teleport or fake on-floor injection.
	await walk(KEY_S,768)
	var landfall:Vector3=game.p.position
	await walk(KEY_A,173)
	await walk(KEY_W,117)
	var mud_end:Vector3=game.p.position
	var wood_count:=0; var mud_count:=0
	for l:String in footfalls:
		if l.begins_with("plank_"): wood_count+=int(footfalls[l])
		if l.begins_with("mud_"): mud_count+=int(footfalls[l])
	check(landfall.z>35 and wood_count>8,"actual S traverses original long deck: %s"%landfall)
	check(mud_count>0 and not tidemark.is_empty(),"actual A/W into wet bank yields recorded mud: %s -> %s; %s"%[landfall,mud_end,footfalls])
	key(KEY_ESCAPE,true,false);key(KEY_ESCAPE,false,false);await ticks(36)
	var paused: Vector3=game.p.position
	var silent_counts:=footfalls.duplicate()
	await walk(KEY_A,48)
	check(game.screen=="pause" and game.p.position.distance_to(paused)<.02 and footfalls==silent_counts,
		"holding A in the pause menu cannot produce travel or steps")
	key(KEY_ESCAPE,true,false);key(KEY_ESCAPE,false,false);await ticks(2)
	key(KEY_M,true,false);key(KEY_M,false,false);await ticks(2)
	check(not game.audible and not game.p.footsteps.playing and not game.shore_audio.playing and not life.insects.playing and not life._voices[0].playing and not life._voices[1].playing and not w._emitters[0].playing,"actual M stops global and positional clips immediately")
	check(game.travel("sanbit_reservoir") and game.p.footsteps==original and not original.enabled,"real travel resets sole owner, preserving mute")
	check(game.f.phase=="idle" and game.records.is_empty(),"no fishing state/save change")
	if game.travel("cypress_bayou"):
		await ticks(3)
		key(KEY_M,true,false);key(KEY_M,false,false);await ticks(2)
		var borrowed: WeakRef=weakref(game.p.footsteps)
		var local_life: WeakRef=weakref(game.w.get_node("CypressLife"))
		check(game.p.footsteps is Soles and game.p.footsteps.enabled and game.audible,"re-entry borrows a fresh sole owner that can be unmuted")
		check(game.travel("sanbit_reservoir") and game.p.footsteps==original and original.enabled
			and game.audible and borrowed.get_ref()==null and local_life.get_ref()==null,
			"audible travel frees local clips/emitters, restores the previous audible sole")
		key(KEY_M,true,false);key(KEY_M,false,false);await ticks(2)
	else: check(false,"actual second entry to Cypress")
	print("CYPRESS_GAME_LIFE: ",passed," passed, ",failed," failed. Walk ",spawn," -> ",landfall," -> ",mud_end,"; contacts ",footfalls)
	game.free(); await create_timer(.4).timeout; quit(0 if failed==0 else 1)
