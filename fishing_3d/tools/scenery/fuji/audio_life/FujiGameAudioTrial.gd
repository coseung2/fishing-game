extends SceneTree
## Integration test: stock Lake.tscn → travel to Fuji → walk from spawn to the
## wooded bank → mute → travel back. Use a disposable imported checkout; never
## use the player's actual save or key/audio devices.
const LakeScene := preload("res://Lake.tscn")
const Profile := preload("res://assets/photoreal/fuji/audio_life/FujiShoreLife.gd")
const Soles := preload("res://assets/photoreal/fuji/audio_life/FujiSoles.gd")
var lake
var fault := ""
var count := 0

func _initialize()->void: call_deferred("_run")
func verify(ok:bool,why:String)->void:
	count+=1
	if not ok and fault.is_empty():
		fault=why
		printerr("FUJI_GAME_AUDIO_FAIL: ",why)

func key(which:Key,down:bool,actual:bool)->void:
	var event:=InputEventKey.new()
	event.keycode=which; event.physical_keycode=which; event.pressed=down
	if actual:
		Input.parse_input_event(event)
		Input.flush_buffered_events()
	else: root.push_input(event,true)

func _run()->void:
	var home:=OS.get_environment("HOME")
	if (DisplayServer.get_name()!="headless" or OS.get_environment("XDG_DATA_HOME")!=home.path_join("data")
			or ProjectSettings.globalize_path("res://project.godot") != home.path_join("fishing_3d/project.godot")):
		printerr("Use the exported temporary HOME/data and HOME/fishing_3d paths, not a real save.")
		quit(2)
		return
	var tmp:=DirAccess.create_temp("fuji-audio-trial",false)
	if tmp==null: quit(2); return
	var dir:=tmp.get_current_dir()
	lake=LakeScene.instantiate()
	lake.save_path=dir.path_join("journal.json"); lake.aquarium_save_path=dir.path_join("decor.json")
	lake._shop_profile_dir=dir
	root.add_child(lake)
	var stock=lake.p.footsteps
	verify(not lake.audible,"fresh profile silent")
	if not lake.travel("fuji_lake") or not lake.w.has_node("FujiShoreLife"):
		printerr("Missing FujiShoreLife on actual travelled-to map")
		lake.free(); quit(1); return
	var w=lake.w
	verify(w.ambience().shore_stream==Profile.SHORE and lake.shore_audio.stream.resource_path==Profile.SHORE, "real shore stream selected")
	verify(is_equal_approx(w.rise_every,11.0) and is_equal_approx(w.jump_share,.22) and not w.rise_spots.is_empty(),"gameplay rise model unchanged")
	for i in 2: verify(Profile.route_for(w,i).size()==40,"actual built terrain has a safe complete loop %d"%i)
	key(KEY_ENTER,true,false); key(KEY_ENTER,false,false)
	for i in 38: await physics_frame
	verify(lake.screen=="play" and lake.p.footsteps is Soles,"Fuji binds only a played Walker")
	verify(not lake.p.footsteps.enabled and not lake.p.footsteps.playing,"still muted on arrival")
	lake.set_audio(true)
	var heard:={}
	var before:Vector3=lake.p.position
	var last_voice: int=0
	key(KEY_S,true,true)
	for i in 270:
		await physics_frame
		var foot=lake.p.footsteps
		if not foot.playing: continue
		var voice=foot.get_stream_playback()
		if voice==null or voice.get_instance_id()==last_voice: continue
		last_voice=voice.get_instance_id()
		var clip: String = foot.stream.resource_path.get_file()
		heard[clip]=int(heard.get(clip,0))+1
	key(KEY_S,false,true)
	for i in 10: await physics_frame
	var gravel:=0; var leaves:=0
	for clip:String in heard:
		if clip.begins_with("gravel_"): gravel+=int(heard[clip])
		if clip.begins_with("leaves_"): leaves+=int(heard[clip])
	verify(gravel>=2 and leaves>=1, "actual S from spawn crosses gravel and leaf litter: %s"%str(heard))
	var coast:=lake.p.position as Vector3
	lake.set_audio(false)
	verify(not lake.p.footsteps.playing and not lake.shore_audio.playing,"M gate stops soles and water")
	verify(lake.travel("sanbit_reservoir") and lake.p.footsteps==stock and not stock.enabled,"stock soles + mute restored on actual travel")
	verify(lake.f.phase=="idle" and lake.records.is_empty(),"no cast or save entry")
	print("FUJI_GAME_AUDIO: ",count," checks; ",before," -> ",coast,"; recorded heel strikes ",heard)
	lake.free()
	await create_timer(.42).timeout
	if fault.is_empty(): print("FUJI_GAME_AUDIO_OK")
	quit(0 if fault.is_empty() else 1)
