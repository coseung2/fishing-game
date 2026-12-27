extends SceneTree
## CI: REEL_CONTROLS_OK
const Land := preload('res://tests/Land.gd')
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
	# Bank anchor is reachable, but the fish on the remaining line is not.
	# The old replay stopped at 0.35 m and kept reaching at empty water.
	f.phase='land'
	f.hooked_cm=58.0
	f.in_reach=true
	f.bank_away=Vector3.RIGHT
	var feet:Vector3=lake.p.global_position
	f.bank_at=feet+Vector3.RIGHT*1.40
	f.bank_at.y=0.0
	f.gap=0.30
	f.raised=0.0
	f.net_in=-1.0
	f.netted=-1.0
	f.reached=-1.0
	f.kicking=false
	check(not f._within_hand(true) and Land._step(f,true)==&'wind','wind past gap threshold until fish is within net reach')
	f.use_net()
	check(f.net_in<0.0,'a 1.70 m fish cannot be netted from this bank')
	f.gap=0.10
	check(f._within_hand(true) and Land._step(f,true)==&'net','stop winding and net only at actual close range')
	check(f._reachable_at(Vector3(0,2,0),Vector3(1.4,0,0),true),'pole reaches down from high quay')
	check(not f._reachable_at(Vector3(0,2,0),Vector3(1.60,0,0),true),'longer pole adds no lateral reach')
	check(not f._reachable_at(Vector3(0,3,0),Vector3(0.9,0,0),true),'pole cannot reach from arbitrary height')
	if fails==0: print('REEL_CONTROLS_OK')
	quit(0 if fails==0 else 1)
