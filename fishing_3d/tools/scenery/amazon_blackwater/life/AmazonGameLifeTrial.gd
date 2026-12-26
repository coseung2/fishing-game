extends SceneTree
## From an *isolated* copy: actual Lake.tscn travel, M, WASD, and return.
const Scene := preload("res://Lake.tscn")
const Habitat := preload("res://maps/photoreal/AmazonLife.gd")
const Soles := preload("res://assets/photoreal/amazon_blackwater/life/NegroSoles.gd")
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
		failed+=1; printerr("AMAZON_GAME_LIFE_FAIL ",msg)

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
		if label.begins_with("sand_"): tidemark.append(game.p.position)

func walk(code:Key,n:int) -> void:
	key(code,true)
	await ticks(n)
	key(code,false)
	await ticks(5)

func run()->void:
	var home:=OS.get_environment("HOME")
	if DisplayServer.get_name()!="headless" or OS.get_environment("XDG_DATA_HOME")!=home.path_join("data") or ProjectSettings.globalize_path("res://project.godot")!=home.path_join("fishing_3d/project.godot"):
		printerr("Only a disposable HOME, HOME/data, HOME/fishing_3d is permitted");quit(2);return
	var temp:=DirAccess.create_temp("negro-life",false)
	game=Scene.instantiate();game.save_path=temp.get_current_dir().path_join("journal.json")
	game.aquarium_save_path=temp.get_current_dir().path_join("decor.json");game._shop_profile_dir=temp.get_current_dir();root.add_child(game)
	var original=game.p.footsteps
	check(not game.audible,"default M mute")
	if not game.travel("amazon_blackwater") or not game.w.has_node("AmazonLife"):
		printerr("No Amazon hook");game.free();quit(1);return
	var w=game.w;var life=w.get_node("AmazonLife")
	var bases:=PackedStringArray()
	for s in w._emitters:bases.append(s.stream.resource_path.get_file())
	check(bases==PackedStringArray(["engine.ogg","raft_lap.ogg","forest_west.ogg","forest_east.ogg"]),"original 4 emitters, with real, distinct sound beds")
	check(game.shore_audio.stream.resource_path==Habitat.SHORE and game.audio.stream.resource_path==Habitat.FAR,"real global water and wide forest")
	key(KEY_ENTER,true,false);key(KEY_ENTER,false,false);await ticks(36)
	check(game.screen=="play" and game.p.footsteps is Soles and not game.p.footsteps.enabled,"actual Walker equipped, initially silent")
	for s in w._emitters:check(not s.playing,"muted arrival "+s.stream.resource_path)
	game.clock.set_minute(882);game.weather.current="clear";await ticks(2)
	check(life.tern.visible and life.macaw.visible and not life.flash.visible,"14:42 gate: two pairs, no fireflies")
	key(KEY_M,true,false);key(KEY_M,false,false);await ticks(6)
	check(game.audible and game.p.footsteps.enabled and game.shore_audio.playing,"M starts normal mixer and footsteps")
	for s in w._emitters:check(s.playing,"M starts "+s.stream.resource_path)
	game.weather.current="rain";await ticks(3);check(not life.tern.visible and not life.macaw.visible,"rain no active sunlit flights")
	game.weather.current="clear";game.clock.set_minute(1320);await ticks(2);check(not life.tern.visible and not life.macaw.visible and not life.flash.visible,"night not all-day forest animation")
	game.clock.set_minute(882);await ticks(2)
	var spawn:Vector3=game.p.position
	var still:=footfalls.duplicate()
	await ticks(65)
	check(footfalls==still and game.p.position.distance_to(spawn)<.02,"standing on deck while audible: no false steps")
	game.p.look(Vector2(game.p.rotation.y/.0024,0))
	await walk(KEY_S,273)
	var nose:Vector3=game.p.position
	var no_step:=footfalls.duplicate()
	await walk(KEY_S,65)
	check(game.p.position.distance_to(nose)<.035 and no_step==footfalls,"holding S against old ramp lip: no wall-push steps")
	# The old segmented access ramp has raised noses. Use an actual jump,
	# not a teleported landing or a forced on_floor; no physics is modified.
	key(KEY_S,true)
	for hop in 3:
		key(KEY_SPACE,true);await ticks(4);key(KEY_SPACE,false);await ticks(44)
	key(KEY_S,false);await ticks(6)
	var top:Vector3=game.p.position
	await walk(KEY_D,179)
	var bank:Vector3=game.p.position
	await walk(KEY_W,85)
	await walk(KEY_D,85)
	var last:Vector3=game.p.position
	var nr:=0;var ns:=0
	for f:String in footfalls:
		if f.begins_with("raft_"):nr+=int(footfalls[f])
		if f.begins_with("sand_"):ns+=int(footfalls[f])
	check(top.z>21 and nr>6,"real S up original dock + inclined walkway")
	check(ns>=2 and not tidemark.is_empty() and bank.x>3.6,"real D/W on the light sandbar, after leaving deck")
	for p:Vector3 in tidemark:check(w.ground_color(p.x,p.z).a<.5,"seen sand contact on actual bank")
	key(KEY_ESCAPE,true,false);key(KEY_ESCAPE,false,false);await ticks(30)
	var where:Vector3=game.p.position;var counts:=footfalls.duplicate();await walk(KEY_D,50)
	check(game.screen=="pause" and game.p.position.distance_to(where)<.02 and counts==footfalls,"pause+held D: no motion or contacts")
	key(KEY_ESCAPE,true,false);key(KEY_ESCAPE,false,false);await ticks(2)
	key(KEY_M,true,false);key(KEY_M,false,false);await ticks(2)
	check(not game.audible and not game.p.footsteps.playing and not game.shore_audio.playing,"M immediately silences shoes and ambience")
	for s in w._emitters:check(not s.playing,"M stops "+s.stream.resource_path)
	check(game.travel("sanbit_reservoir") and game.p.footsteps==original and not original.enabled,"muted return restores original shoes")
	check(game.f.phase=="idle" and game.records.is_empty(),"no catch, fake bite or journal entry")
	if game.travel("amazon_blackwater"):
		await ticks(3);key(KEY_M,true,false);key(KEY_M,false,false);await ticks(2)
		var shoes:WeakRef=weakref(game.p.footsteps);var habitat:WeakRef=weakref(game.w.get_node("AmazonLife"))
		check(game.p.footsteps is Soles and game.audible and game.p.footsteps.enabled,"real second visit with M")
		check(game.travel("sanbit_reservoir") and game.p.footsteps==original and original.enabled and shoes.get_ref()==null and habitat.get_ref()==null,"audible return releases habitat+shoes and preserves M")
		key(KEY_M,true,false);key(KEY_M,false,false);await ticks(2)
	else:check(false,"second trip")
	print("AMAZON_GAME_LIFE ",passed," passed ",failed," failed; real-key route ",spawn," -> ",top," -> ",bank," -> ",last,"; contacts ",footfalls)
	game.free();await create_timer(.4).timeout;quit(0 if failed==0 else 1)
