extends "res://tools/CheckedTree.gd"
## CI: (?m)^REEL_SETTLE: real Jeju release and Sanbit foot anchor, \d+ checks, 0 failures$
## Actual Lake inputs and unchanged map collision/height. The bank fixture
## installs a fish at a genuine open-water side of the pier, then supplies
## the real Walker to the bank solver even when Angling has a different host.
const LAKE := preload("res://Lake.tscn")
const DT := 1.0/60.0
const CENTER := Vector2(640,360)
const TOUCH := InputEvent.DEVICE_ID_EMULATION
class OtherHost:
	extends Node
	var p: Node3D
var lake
var f
var checks:=0
var failures:=0

func _initialize()->void: run.call_deferred()

func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("REEL_SETTLE_FAIL ",label," phase=",f.phase if is_instance_valid(f) else "freed"," timer=",f.timer if is_instance_valid(f) else 0.0," bob=",f.bob if is_instance_valid(f) else Vector3.ZERO)
	return ok

func key(code:Key)->void:
	for down:bool in [true,false]:
		var e:=InputEventKey.new()
		e.physical_keycode=code
		e.keycode=code
		e.pressed=down
		root.push_input(e,true)

func mouse(down:bool,device:=0,pos:=CENTER)->void:
	var e:=InputEventMouseButton.new()
	e.device=device
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=down
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
	e.position=pos
	e.global_position=pos
	root.push_input(e,true)

func ticks(n:int)->void:
	for i in n: await physics_frame

func wet(at:Vector3)->bool:
	return lake.w.height(at.x,at.z)<=-.12 and not lake.w.cast_blocked(at)

func wait_phase(phase:String,limit:int)->bool:
	for i in limit:
		if f.phase==phase: return true
		await physics_frame
	return f.phase==phase

func clock_snapshot()->Dictionary:
	return {"timer":f.timer,"coming":f.coming,"story":f.story,"index":f.index,
		"spent":f._spent,"cast_bait":f._cast_bait,"cast_rig":f._cast_rig,
		"gathered":f.gathered,"chum_read":f.chum_read.duplicate(true),
		"count":f.purse.left("chum"),"points":f.purse.points,"casts":f.casts_made}

func cast(degrees:float,charge_ticks:int)->bool:
	lake._reset_hand()
	f.cancel()
	lake._stand(lake.w.spawn())
	lake.p.rotation.y=deg_to_rad(degrees)
	lake.pointer.mode="locked"
	await ticks(15)
	if not check(lake.p.is_on_floor() and lake.w.shore(lake.p.position.x,lake.p.position.z)<=6.0,"legal supported Jeju stance"): return false
	if not f.bail_open: key(KEY_V)
	f.bait=f.baits.find("chum") # Actual paid krill/chum selection in the isolated purse.
	var before:int=f.purse.left("chum")
	seed(97)
	mouse(true)
	await ticks(charge_ticks)
	mouse(false)
	if not check(f.phase=="flight" and wet(f.target),"actual LMB legal cast"): return false
	if not check(await wait_phase("wait",220),"actual splash"): return false
	if not check(f.purse.left("chum")==before-1 and f._spent=="chum","one actual paid chum debit"): return false
	mouse(true)
	await ticks(2)
	if not check(f.phase=="wait" and not f.held and not f.bail_open,"first left contact only closes bail"): return false
	mouse(false)
	return true

func begin_wind()->Dictionary:
	f.timer=minf(f.timer,-120.0) # No fish due before this crank is over.
	f.loose_line=0.0 # The line is tight already: HookedTrial winds up the slack.
	var before:=clock_snapshot()
	mouse(true)
	check(f.phase=="retrieve" and f.held and f.clung==null and f._can_settle,"fresh held manual retrieve from wait")
	check(f._saved_story==before.story and f._saved_wait==before.timer and f._saved_coming==before.coming,"retrieve snapshots actual visit")
	return before

func dry_point(late:=false)->bool:
	for i in 3000:
		if f.phase!="retrieve": break
		if not wet(f.bob) and (not late or f.brought_in()>.92): return true
		await physics_frame
	return false

func assert_settled(before:Dictionary,label:String)->void:
	check(f.phase=="wait" and not f.held and not f._manual_wind and not f._can_settle,label+" wait without held input")
	check(wet(f.bob) and wet(f.target) and Vector2(f.target.x,f.target.z).is_equal_approx(Vector2(f.bob.x,f.bob.z)),label+" first legal point is target")
	check(is_equal_approx(f.cast_depth_m,-lake.w.height(f.target.x,f.target.z)) and is_equal_approx(f._tug_cast_m,Vector2(f.target.x-f.start.x,f.target.z-f.start.z).length()),label+" depth and cast distance")
	# The fish's clock runs on while the bait comes in: never back, never anew.
	check(f.timer-f.coming>=before.timer-before.coming-.001 and f.timer-f.coming<0.0 and f.story==before.story and f.index==before.index,label+" the same fish, no farther off")
	check(f._spent==before.spent and f._cast_bait==before.cast_bait and f._cast_rig==before.cast_rig and f.purse.left("chum")==before.count and f.purse.points==before.points and f.casts_made==before.casts,label+" same bait, no debit, no new cast")
	check(f.gathered==before.gathered and f.chum_read==before.chum_read,label+" no new feed/read")

func wet_release()->void:
	if not await cast(0,49): return
	var before:=begin_wind()
	await ticks(8)
	if not check(wet(f.bob),"ordinary held reel still over water"): return
	mouse(false)
	assert_settled(before,"ordinary wet release")

func rock_release()->void:
	if not await cast(40,49): return
	key(KEY_BRACKETRIGHT)
	key(KEY_BRACKETRIGHT)
	var before:=begin_wind()
	if not check(await dry_point(),"actual offshore blocked rock crossed while winding"): return
	var release_at:Vector3=f.bob
	var release_timer:float=f.timer
	var rate:float=f.wind_scale
	var duration:float=f.in_s
	var origin:Vector3=f.in_from
	var release_depth:float=lake.w.height(release_at.x,release_at.z)
	var release_blocked:bool=lake.w.cast_blocked(release_at)
	mouse(false)
	check(f.phase=="retrieve" and not f.held and f.timer==release_timer,"dry release starts no new input or timer jump")
	var previous:Vector3=release_at
	var previous_timer:float=release_timer
	var progressed:=0
	var exact:=true
	var skipped:=false
	for i in 400:
		await physics_frame
		if f.phase!="retrieve": break
		if wet(f.bob): skipped=true
		if f.timer>previous_timer:
			progressed+=1
			exact=exact and absf(f.timer-previous_timer-DT*rate)<.0001 and f.in_from==origin and f.in_s==duration and not f.held
		previous=f.bob
		previous_timer=f.timer
	check(progressed>0 and exact,"release continues same linear timer, same rate and same origin/duration")
	check(not skipped and not wet(previous),"never skips an earlier legal water tick")
	print("ROCK_RELEASE ",JSON.stringify({"from":str(release_at),"depth":release_depth,"blocked":release_blocked,"last_dry":str(previous),"end":str(f.bob),"rate":rate,"start_timer":release_timer,"dry_ticks":progressed,"phase":f.phase,"clock":f.timer,"saved_clock":before.timer,"bait_before":before.count,"bait_after":f.purse.left("chum"),"casts":f.casts_made}))
	assert_settled(before,"rock release")
	# No follow-up crank occurs on the next frame after settling, but the
	# original fish clock advances as an ordinary wait.
	if f.phase=="wait":
		await ticks(3)
		check(f.phase=="wait" and not f.held and f.timer>=before.timer and f.timer<before.timer+.1 and f.casts_made==before.casts,"ordinary wait continues next ticks without re-cast")

func arrive_at_rod()->void:
	# This heading's last several metres are real dry basalt. First replay
	# the entire held crank to prove no later legal point exists; unlike
	# the other heading it cannot return to wet water before the rod.
	key(KEY_BRACKETLEFT)
	key(KEY_BRACKETLEFT)
	if not await cast(40,49): return
	begin_wind()
	if not check(await dry_point(true),"held control reaches true dry terminal segment"): return
	var held_start:Vector3=f.bob
	var held_timer:float=f.timer
	var remaining:float=f.in_s-f.timer
	var later_wet:=false
	var leap:=0.0
	for i in 600:
		if f.phase!="retrieve": break
		var stood:Vector3=f.bob
		await physics_frame
		if f.phase=="retrieve":
			leap=maxf(leap,Vector2(f.bob.x-stood.x,f.bob.z-stood.z).length())
			if wet(f.bob): later_wet=true
	check(leap<.25,"the rocks never throw the rig aside: %.2f m in a tick at most" % leap)
	if not check(f.phase=="idle" and not later_wet,"held reference has no legal water before normal rod arrival"): return
	var held_end:Vector3=f.bob
	var held_tip_distance:float=held_end.distance_to(lake.gear.tip.global_position)
	mouse(false)
	if not await cast(40,49): return
	var before:=begin_wind()
	if not check(await dry_point(true),"fresh real matched dry terminal segment"): return
	var at:Vector3=f.bob
	var since:float=f.timer
	var duration:float=f.in_s
	check(at.distance_to(held_start)<.10 and absf((duration-since)-remaining)<.05 and is_equal_approx(f.wind_scale,1.0),"matched same held tail geometry, remaining duration and speed")
	mouse(false)
	var skipped:=false
	for i in 240:
		if f.phase!="retrieve": break
		await physics_frame
		if f.phase=="retrieve" and wet(f.bob): skipped=true
	check(f.phase=="idle" and not skipped,"dry bank with no water completes normally at rod")
	var tip_distance:float=f.bob.distance_to(lake.gear.tip.global_position)
	check(f.phase=="idle" and f.bob.distance_to(held_end)<.10 and absf(tip_distance-held_tip_distance)<.10,"release and held reference same rod-arrival point")
	print("ROD_RELEASE ",JSON.stringify({"from":str(at),"end":str(f.bob),"held_from":str(held_start),"held_end":str(held_end),"start_timer":since,"held_timer":held_timer,"remaining":duration-since,"held_remaining":remaining,"held_later_wet":later_wet,"tip_distance":tip_distance,"held_tip_distance":held_tip_distance,"phase":f.phase}))
	check(not f.held and f.purse.left("chum")==before.count and f.purse.points==before.points and f.casts_made==before.casts and f._spent=="","rod arrival performs usual no-refund chum completion")

func interrupt_controls()->void:
	if not await cast(40,49): return
	var before:=begin_wind()
	if not check(await dry_point(),"actual blocked release point for controls"): return
	await ticks(20)
	if not check(f.phase=="retrieve" and not wet(f.bob),"well inside actual blocked patch before interruptions"): return
	# A real focus-out reaches Lake.menu -> release_actions. Resuming play
	# cannot resume an abandoned autonomous crank.
	mouse(false)
	await ticks(5)
	lake.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(lake.screen=="pause" and not f.held,"focus loss enters pause")
	lake.menu("play")
	lake.pointer.mode="locked"
	await ticks(3)
	var timer:float=f.timer
	var bob:Vector3=f.bob
	await ticks(8)
	check(f.phase=="retrieve" and f.timer==timer and f.bob==bob and not f.held,"focus/menu reset leaves paused dry retrieve")
	# An unlocked pointer moving while down is a look, not a deliberate
	# release; old dry pause semantics stay intact.
	mouse(true,TOUCH)
	var motion:=InputEventMouseMotion.new()
	motion.device=TOUCH
	motion.button_mask=MOUSE_BUTTON_MASK_LEFT
	motion.position=CENTER+Vector2(16,0)
	motion.relative=Vector2(16,0)
	root.push_input(motion,true)
	mouse(false,TOUCH,motion.position)
	timer=f.timer
	bob=f.bob
	await ticks(8)
	check(f.phase=="retrieve" and not f.held and f.timer==timer and f.bob==bob,"artificial look-drag release does not auto-wind")
	# Fresh held press then dry release; opening bail cancels continuation.
	mouse(true)
	await ticks(2)
	mouse(false)
	key(KEY_V)
	timer=f.timer
	bob=f.bob
	await ticks(8)
	check(f.bail_open and f.phase=="retrieve" and f.timer==timer and f.bob==bob,"open bail interrupts continuation")
	mouse(true)
	await ticks(5)
	check(not f.bail_open and not f.held and f.timer==timer,"first contact only latches, no autonomous rearm")
	mouse(false)
	await ticks(4)
	check(f.timer==timer and f.bob==bob,"latch release alone cannot rearm")
	mouse(true)
	await ticks(4)
	check(f.timer>timer and f.held,"fresh press genuinely resumes manual wind")
	mouse(false)
	key(KEY_Q)
	check(f.phase=="retrieve" and not f._manual_wind,"Q takes over with normal gather-all")
	check(await wait_phase("idle",420) and f.casts_made==before.casts and f.purse.left("chum")==before.count,"Q finishes same cast without new bait debit")

## Take the actual Lake's held retrieve through its collision/crest path,
## at a frozen real rod tip and 60Hz. Find rock -> open water -> rock on its
## way, rewind only the actual sampled retrieve state, release and
## let one long production tick cross exactly that interval.
func long_step_release()->void:
	# This heading crosses rock under the water, open water and the bank.
	if not await cast(40,49): return
	var before:=begin_wind()
	if not check(await dry_point(),"real rock retrieve for long step"): return
	lake.set_physics_process(false)
	var tip:Vector3=lake.gear.tip.global_position
	var rate:float=f.wind_scale
	var samples:Array[Dictionary]=[]
	for i in 1200:
		if f.phase!="retrieve" or f.timer+DT*rate>=f.in_s: break
		samples.append({"timer":f.timer,"bob":f.bob,"round":f._round.duplicate(),"led":f._led.duplicate(),"wet":wet(f.bob)})
		f.tick(DT,lake.p,tip,lake.w)
	var first:=-1
	var legal:=-1
	var last:=-1
	# Rock, open water after it, and rock again: at least four dry steps before.
	for j in range(5,samples.size()):
		if legal<0:
			if samples[j].wet and samples.slice(j-5,j).all(func(one:Dictionary)->bool: return not one.wet):
				first=j-5
				legal=j
		elif not samples[j].wet:
			last=j
			break
	if not check(first>=0 and legal>first and last>legal,"actual held path has blocked endpoints and intermediate legal water"):
		lake.set_physics_process(true)
		return
	var from:Dictionary=samples[first]
	var end:Dictionary=samples[last]
	var found:Dictionary=samples[legal]
	f.timer=from.timer
	f.bob=from.bob
	f._round=from.round.duplicate()
	f._led=from.led.duplicate()
	f.wind_scale=rate
	var elapsed:=DT*float(last-first)
	mouse(false)
	check(f.phase=="retrieve" and not f.held and not wet(f.bob),"actual dry hand release before long tick")
	# Save this actual released state for the two further A/B replays. This
	# includes the fields settlement changes if a faulty step settles early.
	var pending:={}
	for field:String in ["phase","timer","bob","wind_scale","_round","_led","held","_manual_wind","_can_settle","_settle_wind_scale","target","cast_depth_m","_tug_cast_m","coming","story","_settling"]:
		pending[field]=f.get(field)
	pending["_round"]=f._round.duplicate()
	pending["_led"]=f._led.duplicate()
	var dry_steps:=legal-first-1
	var dry_end:Dictionary=samples[legal-1]
	f.tick(DT*dry_steps,lake.p,tip,lake.w)
	check(f.phase=="retrieve" and not f.held and f.bob.distance_to(dry_end.bob)<.0001 and absf(f.timer-dry_end.timer)<.0000001 and f._round==dry_end.round,"exact dry N×60Hz tick matches N normal held collision steps without an extra call")
	print("LONG_BLOCKED_CONTROL ",JSON.stringify({"steps":dry_steps,"elapsed":DT*dry_steps,"expected":str(dry_end.bob),"actual":str(f.bob),"phase":f.phase,"timer":f.timer,"expected_timer":dry_end.timer}))
	for field:String in pending:
		f.set(field,pending[field].duplicate() if field in ["_round","_led"] else pending[field])
	f.tick(elapsed,lake.p,tip,lake.w)
	check(f.phase=="wait" and f.bob.distance_to(found.bob)<.0001,"long tick stops at first actually traversed legal sample, not endpoint")
	print("LONG_STEP_RELEASE ",JSON.stringify({"elapsed":elapsed,"steps":last-first,"first_legal_step":legal-first,"start":str(from.bob),"first_legal":str(found.bob),"held_end":str(end.bob),"start_wet":from.wet,"first_legal_wet":found.wet,"held_end_wet":end.wet,"actual":str(f.bob),"phase":f.phase,"timer":f.timer,"saved":before.timer,"rate":rate}))
	assert_settled(before,"long step release")
	for field:String in pending:
		f.set(field,pending[field].duplicate() if field in ["_round","_led"] else pending[field])
	# Very large finite wall delta is bounded by the real remaining retrieve
	# and cannot pass the first legal sample or advance the restored wait.
	f.tick(1000000.0,lake.p,tip,lake.w)
	check(f.phase=="wait" and f.bob.distance_to(found.bob)<.0001 and f.timer-f.coming>=before.timer-before.coming-.001,"huge finite dt stops at same first legal sample with the same fish due")
	print("LONG_HUGE_CONTROL ",JSON.stringify({"dt":1000000.0,"expected":str(found.bob),"actual":str(f.bob),"phase":f.phase,"timer":f.timer,"saved":before.timer}))
	f.cancel()
	check(f._settle_wind_scale==0.0,"cancel clears continuation")
	lake.set_physics_process(true)

func bank_fixture()->void:
	lake._reset_hand()
	f.cancel()
	if not check(lake.travel("sanbit_reservoir"),"real Sanbit bank map"): return
	lake.menu("play")
	await ticks(30)
	var feet:Vector3=lake.p.global_position
	var far:float=f._water_along(feet,lake.p.eye.global_position.y,Vector3.RIGHT,lake.w,lake.p,f.NET_REACH+.001)
	if not check(lake.p.is_on_floor() and far>0.0 and far<=f.NET_REACH,"actual open-water side within net reach"): return
	# Set only a bank-arrival specimen fixture, not a synthetic successful catch.
	f.index=5
	f.hooked_cm=58.0
	f.start=lake.p.eye.global_position
	f.hook=feet+Vector3.RIGHT*far
	f.hook.y=0.0
	f.target=f.hook
	f.bob=f.hook
	f._bank_m=0.0
	f._spot_place="sanbit_reservoir"
	f.state={"fish":f.catalog[f.index],"distance":10.0,"tension":24.0,"stamina":100.0,"result":""}
	f._to_bank(lake.p,lake.w)
	if not check(f.phase=="land" and f.in_reach and f._within_hand(true),"normal bank solver and net agree at real feet"): return
	lake.set_physics_process(false)
	var other:=OtherHost.new()
	var wrong:=Node3D.new()
	other.add_child(wrong)
	other.p=wrong
	root.add_child(other)
	wrong.global_position=feet+Vector3(30,7,0)
	f.reparent(other)
	f._at_bank(DT,lake.p,lake.w)
	check(f.in_reach and f._within_hand(true),"offset host p cannot replace actual Walker feet")
	f._moored_from=Vector3.INF # The existing lead-search sentinel, not feet.
	other.p=null
	check(f._within_hand(true) and f._within_hand(false),"detached parent and moor sentinel still use exact last bank feet")
	f.use_net()
	var net_started:bool=f.net_in==0.0
	check(net_started,"net actually starts at verified in-reach water")
	f.net_in=-1.0
	# Negative control: the solver's own reach checks still reject distance,
	# vertical reach and net-vs-rod reach. No new tolerance.
	check(not f._reachable_at(feet,feet+Vector3(f.NET_REACH+.05,0,0),true) and not f._reachable_at(Vector3(0,3,0),Vector3(f.HIGH_REACH+.05,0,0),true) and not f._reachable_at(Vector3(0,f.LONG_POLE_M,0),Vector3(.9,0,0),true),"planar and vertical net guards")
	print("BANK_FEET ",JSON.stringify({"actual":str(feet),"wrong_host":str(wrong.global_position),"bank":str(f.bank_at),"gap":f.gap,"net_started":net_started,"moored_sentinel":str(f._moored_from)}))
	f.reparent(lake)
	other.free()
	f.cancel()
	check(not f._within_hand(true),"cancel invalidates reach anchor")
	lake.set_physics_process(true)

# Metadata only; never open or write a real player save. Engine log/cache
# directories are deliberately excluded: Godot itself owns those.
func user_save_identity()->Dictionary:
	var out:={}
	var dir:=DirAccess.open("user://")
	if dir!=null:
		for name:String in dir.get_files():
			out[name]=FileAccess.get_modified_time("user://"+name)
	return out

func normalized(path:String)->String:
	var value:=ProjectSettings.globalize_path(path).replace("\\","/").simplify_path().trim_suffix("/")
	return value.to_lower() if OS.has_feature("windows") else value

func run()->void:
	if DisplayServer.get_name()!="headless" or Engine.get_version_info().hex!=0x040800 or Engine.physics_ticks_per_second!=60:
		printerr("REEL_SETTLE_FAIL Godot 4.8 headless 60Hz required")
		quit(2)
		return
	root.size=Vector2i(1280,720)
	var folder:=DirAccess.create_temp("reel-settle-"+Crypto.new().generate_random_bytes(8).hex_encode())
	if folder==null or not folder.get_files().is_empty() or not folder.get_directories().is_empty():
		quit(2)
		return
	var fixture:=normalized(folder.get_current_dir())
	var real_user:=normalized("user://")
	if fixture==real_user or fixture.begins_with(real_user+"/"):
		printerr("REEL_SETTLE_FAIL temporary profile must be outside real user save directory")
		quit(2)
		return
	var user_before:=user_save_identity()
	lake=LAKE.instantiate()
	lake.save_path=folder.get_current_dir().path_join("save.json")
	lake.aquarium_save_path=folder.get_current_dir().path_join("decor.json")
	lake._shop_profile_dir=folder.get_current_dir()
	var configured:Array=[lake.save_path,lake.aquarium_save_path,lake.Graphics.path_for(lake.save_path),lake.Preferences.path_for(lake.save_path),lake.CatchLog.path_for(lake.save_path),lake.BycatchBook.path_for(lake.save_path),lake.YoyoLog.path_for(lake.save_path),lake.HomeWater.path_for(lake.save_path),lake.Purse.path_for(lake.save_path),lake.FishMarket.path_for(lake.save_path),lake.MarketStamps.path_for(lake.save_path),lake.AquariumResidentOrder.path_for(lake.save_path),lake.AquariumTanks.path_for(lake.save_path),lake.ExtendedCollectionStore.path_for(lake.save_path),lake.save_path+".tackle-v1.json"]
	for path:String in configured:
		if not normalized(path).begins_with(fixture+"/"):
			printerr("REEL_SETTLE_FAIL persistent path escaped temporary profile")
			lake.free()
			quit(2)
			return
	if normalized(lake._shop_profile_dir)!=fixture:
		lake.free()
		quit(2)
		return
	root.add_child(lake)
	await process_frame
	lake.set_audio(false)
	f=lake.f
	check(normalized(lake.journal._path)==normalized(lake.save_path) and normalized(lake.graphics.path).begins_with(fixture+"/") and normalized(f.purse.path).begins_with(fixture+"/") and normalized(f.equipment.path).begins_with(fixture+"/"),"actual save identity and loaded persistent stores are isolated")
	if not check(lake.travel("jeju_rocks"),"real Jeju map"):
		quit(2)
		return
	lake.menu("play")
	await ticks(30)
	check(f.purse.earn(1000) and f.purse.buy_bag("chum")=="","isolated genuine paid bait purchase")
	await wet_release()
	await rock_release()
	await arrive_at_rod()
	await interrupt_controls()
	await long_step_release()
	await bank_fixture()
	lake.free()
	check(user_save_identity()==user_before,"real user save file identity and metadata unchanged")
	print("REEL_SETTLE: real Jeju release and Sanbit foot anchor, %d checks, %d failures"%[checks,failures])
	quit(0 if failures==0 else 1)
