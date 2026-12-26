extends SceneTree
const LAKE = preload("res://Lake.tscn")
var lake
## -- --scanned forces the same photo assets without claiming a rendered frame.
func key(k:Key,down:bool,actual:=true):
	var e:=InputEventKey.new()
	e.keycode=k
	e.physical_keycode=k
	e.pressed=down
	if actual:
		Input.parse_input_event(e)
		Input.flush_buffered_events()
	else: root.push_input(e,true)
func mouse(down:bool):
	var e:=InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=down
	e.position=Vector2(root.size)*.5
	e.global_position=e.position
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(e,true)
func press(k:Key):
	key(k,true,false); key(k,false,false)
func _initialize(): call_deferred("run")
func run():
	var dir:=DirAccess.create_temp("amazon-input-route",false)
	lake=LAKE.instantiate()
	lake.save_path=dir.get_current_dir().path_join("records.json")
	lake.aquarium_save_path=dir.get_current_dir().path_join("tanks.json")
	lake._shop_profile_dir=dir.get_current_dir()
	root.add_child(lake)
	var w=preload("res://maps/MapCatalog.gd").create("amazon_blackwater")
	var scanned:=OS.get_cmdline_user_args().has("--scanned")
	w.scanned=scanned
	lake._ahead_id="amazon_blackwater"
	lake._ahead=w
	if not lake.travel("amazon_blackwater") or lake.w!=w or w.scanned!=scanned: quit(2);return
	press(KEY_ENTER)
	for i in 45: await physics_frame
	print('ROUTE spawn ',lake.screen,' ',lake.p.position)
	var entered:=false
	var grounded_on_veranda:=false
	var stalled_at_original_tread:=false
	for c in [[KEY_A,23,false],[KEY_S,135,false],[KEY_S,66,false],[KEY_S,65,false],[KEY_A,7,false],[KEY_S,155,true],[KEY_S,20,false],[KEY_W,200,false],[KEY_D,12,false]]:
		key(c[0],true)
		if c[2]: key(KEY_SPACE,true)
		for i in range(c[1]):await physics_frame
		key(c[0],false)
		if c[2]:key(KEY_SPACE,false)
		for i in 35 if c[2] else 8:await physics_frame
		print('ROUTE ',c[0],' ',c[1],' jump=',c[2],' ',lake.p.position,' grounded ',lake.p.is_on_floor())
		if c[0]==KEY_S and c[1]==65:
			stalled_at_original_tread=absf(lake.p.position.z-23.55025)<.025
		if c[0]==KEY_S and c[1]==20:
			grounded_on_veranda=lake.p.is_on_floor() and lake.p.position.distance_to(Vector3(.412553,2.69083,32.36825))<.035
		entered=entered or (lake.p.position.y>2.5 and lake.p.position.z>30.5)
	press(KEY_R)
	for i in 45: await physics_frame
	if not lake.f.bail_open: press(KEY_V)
	seed(377603)
	mouse(true)
	for i in 26: await physics_frame
	mouse(false)
	var phase_lift=lake.f.phase
	for i in 250:
		await physics_frame
		if lake.f.phase!='flight': break
	print('ROUTE cast ',phase_lift,' -> ', lake.f.phase,' reset ',lake.p.position,' water ',lake.f.bob,' blocked ',lake.w.cast_blocked(lake.f.bob))
	var good=phase_lift=='flight' and lake.f.phase=='wait' and not lake.w.cast_blocked(lake.f.bob) and entered and grounded_on_veranda
	good=good and lake.p.position.distance_to(Vector3(.6,.34,12.6))<.02 and lake.f.bob.distance_to(Vector3(.046789,0.,3.390884))<.04
	print('AMAZON_INPUT_ROUTE ', 'PASS' if good else 'FAIL', ' scanned=',scanned,' original third tread stalled=',stalled_at_original_tread)
	lake.set_audio(false)
	lake.queue_free()
	await process_frame
	await process_frame
	quit(0 if good else 1)
