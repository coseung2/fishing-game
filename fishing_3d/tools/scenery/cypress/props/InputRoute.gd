extends SceneTree
## Functional travel through the actual Lake scene, with a test-only world in
## its existing ahead slot. This exercises only the candidate's three methods;
## no parent-map source file, save game, input map or project setting is changed.
class PropsOnly extends 'res://maps/CypressBayou.gd':
	var kit:=preload('res://maps/photoreal/CypressProps.gd').new()
	func pier(): kit.pier(self)
	func boathouse(): kit.boathouse(self)
	func bait_shop(): kit.bait_shop(self)

const GOLD := [Vector3(1.804561,.890826,5.984775),Vector3(1.796784,.890819,5.992552),
	Vector3(.686864,.890935,-.107278),Vector3(5.264121,.276937,-.940042)]
const LAKE = preload("res://Lake.tscn")
var lake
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
	var dir:=DirAccess.create_temp("cypress-props-input-route",false)
	lake=LAKE.instantiate()
	lake.save_path=dir.get_current_dir().path_join("records.json")
	lake.aquarium_save_path=dir.get_current_dir().path_join("tanks.json")
	lake._shop_profile_dir=dir.get_current_dir()
	root.add_child(lake)
	var demo:=PropsOnly.new()
	demo.name='Place_cypress_bayou'
	demo.place_id='cypress_bayou'
	demo.enable_private_construction_rng()
	demo.motion_rng.seed=hash('res://maps/CypressBayou.gd')
	lake._ahead_id=demo.place_id
	lake._ahead=demo
	if not lake.travel('cypress_bayou'): quit(2);return
	press(KEY_ENTER)
	for i in 45: await physics_frame
	print('ROUTE spawn ',lake.screen,' ',lake.p.position)
	var good:bool=lake.p.position.distance_to(Vector3(.4,.89,-1.6))<.01 and lake.w==demo and lake.w.has_node('Caddo_Mooring')
	var i_step:=0
	for c in [[KEY_S,270],[KEY_A,90],[KEY_W,120],[KEY_D,90]]:
		key(c[0],true)
		for i in range(c[1]): await physics_frame
		key(c[0],false)
		for i in 8: await physics_frame
		print('ROUTE ',c[0],' ',c[1],' ',lake.p.position,' grounded ',lake.p.is_on_floor())
		good=good and lake.p.position.distance_to(GOLD[i_step])<.012 and lake.p.is_on_floor()==(i_step!=3)
		i_step+=1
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
	good=good and phase_lift=='flight' and lake.f.phase=='wait' and not lake.w.cast_blocked(lake.f.bob)
	good=good and lake.p.position.distance_to(Vector3(.4,.89,-1.6))<.01 and lake.f.bob.distance_to(Vector3(-1.251677,0,-10.67666))<.025
	print('Cypress baseline physical input route: ', 'PASS' if good else 'FAIL')
	lake.set_audio(false)
	lake.free()
	await process_frame
	quit(0 if good else 1)
