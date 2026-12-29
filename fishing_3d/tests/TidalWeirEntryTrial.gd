extends "res://tools/CheckedTree.gd"
## CI: (?m)^TIDAL_WEIR_ENTRY: [1-9]\d* checks, 0 failures$
const W=preload("res://maps/TidalWeir.gd")
const M=preload("res://maps/MapCatalog.gd")
const Clock=preload("res://scripts/fishing/GameClock.gd")
var checks:=0
var failures:=0

class SoundWorld extends Node:
	var pcm:Variant
	var fallback:=false
	func keep(_part:String,make:Callable)->Variant:
		return make.call() if fallback else pcm

func _initialize()->void: _run.call_deferred()

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		print("FAIL ",label)

func clips(w:Node)->Array:
	return [w._splash_clips[0],w._splash_clips[1],w._thud_clip,w._roll_clip,w._leak_clip]

func check_audio(w:Node,old:Array)->void:
	var got:=clips(w)
	for i in got.size():
		check(got[i].data==old[i].data,"exact PCM "+str(i))
		check(got[i].format==old[i].format and got[i].mix_rate==old[i].mix_rate and got[i].stereo==old[i].stereo,"original audio format "+str(i))
		check(got[i].loop_mode==(AudioStreamWAV.LOOP_FORWARD if i==4 else old[i].loop_mode),"original loop mode "+str(i))
	check(w._leak_clip.loop_begin==0 and w._leak_clip.loop_end==int(2.6*W.RATE)-1,"original leak loop bounds")
	check(w._splash_players.size()==2 and w._thud_player.stream==got[2] and w._roll_player.stream==got[3] and w._leak_player.stream==got[4],"original player ownership")

func shown(w:Node)->bool:
	if w._shown_stones.size()!=w._stones.size():return false
	for i in w._stones.size():
		if w._shown_stones[i]!=w._resolve_stone(i):return false
	return true

func _run()->void:
	var old:Array=[W._clip_splash(17),W._clip_splash(53),W._clip_thud(31),W._clip_roll(43),W._clip_leak(61,2.6)]
	var pcm:Array=W._sound_bytes()
	check(W._valid_sound_bytes(pcm),"valid fixed PCM layout")
	check(not W._valid_sound_bytes([pcm[0]]) and not W._valid_sound_bytes([pcm[0],pcm[1],pcm[2],pcm[3],[]]),"malformed part rejected")
	var previous:Node
	for mode in 3:
		var world:=SoundWorld.new()
		world.pcm=pcm if mode==0 else [PackedByteArray()]
		world.fallback=mode==1
		var weir:=W.new()
		weir._world=world
		weir._build_sounds()
		check_audio(weir,old)
		if previous!=null:
			check(clips(previous)[4]!=clips(weir)[4] and previous._leak_player!=weir._leak_player,"fresh stream/player per world")
			previous._world.free()
			previous.free()
		previous=weir
	previous._world.free()
	previous.free()

	var map:Node=M.create("tidal_flat")
	map.make()
	var w:Node=map.get_node("TidalWeir")
	check(w._stones.size()==1099,"official wall count")
	check(w._wall_body.get_child_count()==18,"collision ring unchanged")
	check(w._shell_hosts.size()==54 and w._shell_nodes.size()==27,"shell colony counts")
	check(shown(w),"first preview wall poses")
	check(w._stone_views.size()==1099 and w._stone_views.all(func(v):return v.size()==4),"all standing views")
	check_audio(w,old)
	var folder:=DirAccess.create_temp("weir-entry-XXXXXX")
	check(folder!=null,"isolated temporary journal")
	if folder==null:map.free();quit(1);return
	var path:=folder.get_current_dir().path_join("journal.json")
	var clock:=Clock.new(500.0)
	w.bind(path,clock,20)
	check(shown(w),"new blank save bind")
	var slot:int=w._slot_spills.keys()[0]
	w._state.down.fill(0)
	w._apply_stones()
	w._state.down[slot]=1
	w._apply_stones()
	check(shown(w) and w._spill_shade_nodes[slot].visible,"fallen saved-slot poses and shadow")
	check(w._save_state(),"real save")
	w.bind(path,clock,20)
	check(int(w._state.down[slot])==1 and shown(w),"restored fallen wall")
	var saved:Dictionary=w._shown_stones.duplicate()
	w.set_tide_rise(.15)
	check(w._shown_stones==saved,"tide moves only parent nodes")
	w._state.down[slot]=0
	w._start_repair(slot)
	w._update_repair(.16)
	var moved:=false
	for item:Dictionary in w._repair_anim[slot].items:
		if w._shown_stones[item.stone]!=saved[item.stone]:moved=true
	check(moved,"repair submits moving transforms")
	w._update_repair(.60)
	check(not w._repair_anim.has(slot) and shown(w) and not w._spill_shade_nodes[slot].visible,"repair ends at standing transforms")
	w.preview_minute(500.0)
	check(shown(w),"preview reset after persistent state")
	map.free()
	print("TIDAL_WEIR_ENTRY: ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)
