extends "res://tools/CheckedTree.gd"
## CI: REEL_CONTROLS_OK
const Land := preload('res://tests/Land.gd')
const CUT_GUIDE:=[["Q 길게"],"줄 끊기"]
class ActiveGyeonji:
	extends RefCounted
	func active()->bool:return true
var fails:=0
func _initialize(): run.call_deferred()
func check(ok:bool,label:String):
	if not ok:
		fails+=1
		printerr('FAIL ',label)
func key(code:Key,down:=true):
	var e:=InputEventKey.new()
	e.keycode=code
	e.physical_keycode=code
	e.pressed=down
	Input.parse_input_event(e)
	Input.flush_buffered_events()
func button(code:MouseButton,down:bool):
	var e:=InputEventMouseButton.new()
	e.position=root.get_visible_rect().size*.5
	e.button_index=code
	e.pressed=down
	Input.parse_input_event(e)
	Input.flush_buffered_events()
func run():
	var folder:=DirAccess.create_temp('reel-check-XXXXXX')
	var lake=load('res://Lake.tscn').instantiate()
	lake._shop_profile_dir=folder.get_current_dir()
	lake.save_path=lake._shop_profile_dir.path_join('save.json')
	lake.aquarium_save_path=lake._shop_profile_dir.path_join('decor.json')
	root.add_child(lake)
	await process_frame
	lake.menu('play')
	lake.pointer.mode='drag'
	lake.set_physics_process(false)
	var f=lake.f
	f.bail_open=false
	f.phase='bite'
	f.index=5
	f.start=lake.p.eye.global_position
	f.target=f.start-lake.p.basis.z*15
	f._spot_place='sanbit_reservoir'
	f._tug_cast_m=15.0
	f.tug_length_cm=35.0
	f.tug_seed=123
	f.click(true,lake.p,lake.w)
	if OS.get_cmdline_user_args().has('--rust-fight'): check(f.native_fight(),'Rust path')
	f.click(false,lake.p,lake.w)
	for first in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
		var second:=MOUSE_BUTTON_LEFT if first==MOUSE_BUTTON_RIGHT else MOUSE_BUTTON_RIGHT
		button(first,true)
		button(second,true)
		f.tick(1./60,lake.p)
		check(f.held and f.pulling and f.tech.winding and f.tech.lift>0,'lift and wind')
		button(first,false)
		check(f.held==(second==MOUSE_BUTTON_LEFT) and f.pulling==(second==MOUSE_BUTTON_RIGHT),'independent release')
		button(second,false)
	button(MOUSE_BUTTON_LEFT,true)
	key(KEY_BRACKETRIGHT)
	key(KEY_BRACKETRIGHT,false)
	key(KEY_SHIFT)
	f.tick(1./60,lake.p)
	check(f.wind_percent==110 and is_equal_approx(f.wind_scale,1.98) and f.tech.winding,'Shift boosts saved speed')
	key(KEY_SHIFT,false)
	f.tick(1./60,lake.p)
	check(is_equal_approx(f.wind_scale,1.1),'release restores speed')
	button(MOUSE_BUTTON_LEFT,false)
	for i in 12: f.adjust_wind(-1)
	check(f.wind_percent==50,'lower bound')
	for i in 12: f.adjust_wind(1)
	check(f.wind_percent==150,'upper bound')
	key(KEY_BRACKETLEFT)
	key(KEY_BRACKETLEFT,false)
	check(f.wind_percent==140,'left bracket slows')
	# Sample the same actual feet the real bank transition would use.
	f._to_bank(lake.p)
	# Bank anchor is reachable, but the fish on the remaining line is not.
	# The old replay stopped at 0.35 m and kept reaching at empty water.
	f.phase='land'
	f.hooked_cm=58.0
	f.in_reach=true
	f.bank_away=Vector3.RIGHT
	var feet:Vector3=lake.p.global_position
	f.bank_at=feet+Vector3.RIGHT*1.60
	f.bank_at.y=0.0
	f.gap=0.30
	f.raised=0.0
	f.net_in=-1.0
	f.netted=-1.0
	f.reached=-1.0
	f.kicking=false
	check(not f._within_hand(true) and Land._step(f,true)==&'wind','wind past gap threshold until fish is within net reach')
	check(lake.lesson_cue()==[["icon:mouse_left"],"당겨 오기"],"actual net is out of reach despite small gap; lesson says pull")
	check(lake.chrome.guide.now_lines().has(CUT_GUIDE),"unsecured held bank fish may still cut")

	f.use_net()
	check(f.net_in<0.0,'a 1.90 m fish cannot be netted from this bank')
	f.gap=0.10
	check(f._within_hand(true) and Land._step(f,true)==&'net','stop winding and net only at actual close range')
	check(lake.lesson_cue()==[["Space"],"잠잠할 때 뜰채"],"reachable fish finally shows actual net")
	f.in_reach=false
	check(lake.lesson_cue()==[["W","A","S","D"],"물가로 다가가기"],"bank itself out of reach keeps walk guidance")
	f.in_reach=true
	f.gap=.40
	check(lake.lesson_cue()==[["icon:mouse_left"],"당겨 오기"],"existing large-gap winding cue unchanged")
	f.gap=.10
	var before_hand:int=lake.camp.hand
	lake.camp.hand=-1
	check(not lake.chrome.guide.now_lines().has(CUT_GUIDE),"no hand / parked rod cannot show Q cut")
	lake.camp.hand=before_hand
	var before_gy=lake.gv
	lake.gv=ActiveGyeonji.new()
	check(not lake.chrome.guide.now_lines().has(CUT_GUIDE),"active Gyeonji never gets Q cut guide")
	lake.gv=before_gy
	f.netted=0.0
	check(lake.lesson_cue().is_empty() and not lake.chrome.guide.now_lines().has(CUT_GUIDE),"already secured net fish shows neither cue nor cut")
	f.netted=-1.0
	# A different, light fish has rod reach rather than net reach.
	f.hooked_cm=20.0
	f.bank_at=feet+Vector3.RIGHT*2.05
	f.bank_at.y=0.0
	f.gap=.20
	check(not f.needs_net() and not f._within_hand(false) and lake.lesson_cue()==[["icon:mouse_left"],"당겨 오기"],"light fish just beyond actual rod reach gives wind cue")
	f.gap=.10
	check(f._within_hand(false) and lake.lesson_cue()==[["icon:mouse_right"],"누르고 있어 들어 올리기"],"reachable light fish finally shows lift")

	check(f._reachable_at(Vector3(0,2,0),Vector3(1.4,0,0),true),'pole reaches down from high quay')
	check(f._reachable_at(Vector3(0,2,0),Vector3(f.HIGH_REACH-.05,0,0),true) and not f._reachable_at(Vector3(0,2,0),Vector3(f.HIGH_REACH+.05,0,0),true),'from there it is drawn out so far and no farther')
	check(not f._reachable_at(Vector3(0,.6,0),Vector3(f.NET_REACH+.05,0,0),true),'a low bank keeps the short net')
	check(not f._reachable_at(Vector3(0,f.LONG_POLE_M,0),Vector3(0.9,0,0),true),'pole cannot reach from arbitrary height')
	if fails==0: print('REEL_CONTROLS_OK')
	quit(0 if fails==0 else 1)
