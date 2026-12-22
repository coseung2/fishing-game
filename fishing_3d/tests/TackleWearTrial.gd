extends SceneTree
## CI: TACKLE_WEAR_OK
const Store=preload('res://scripts/fishing/TackleWear.gd')
var fails:=0
func check(ok:bool,label:String):
	if not ok:
		fails+=1
		printerr('WEAR_FAIL ',label)
func _initialize(): run.call_deferred()
func key(code:Key):
	var e:=InputEventKey.new()
	e.keycode=code
	e.physical_keycode=code
	e.pressed=true
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	e=e.duplicate()
	e.pressed=false
	Input.parse_input_event(e)
	Input.flush_buffered_events()
func run():
	var folder:=DirAccess.create_temp('wear-test-XXXXXX')
	var path:=folder.get_current_dir().path_join('save.json')
	var store:=Store.new()
	store.load_for(path)
	var worn:=PackedFloat64Array([.6,1.,.4,.3,.25,.2,.1])
	store.record(0,worn)
	check(store.flush(),'initial save')
	var lake=load('res://Lake.tscn').instantiate()
	lake.save_path=path
	lake.aquarium_save_path=folder.get_current_dir().path_join('decor.json')
	lake._shop_profile_dir=folder.get_current_dir()
	root.add_child(lake)
	await process_frame
	lake.menu('play')
	lake.pointer.mode='drag'
	lake.set_physics_process(false)
	store=lake.f.equipment
	check(store.rows[0]==worn and store.rows[1][1]==0,'load and independent slots')
	lake.f.rust_enabled=true
	lake.f.bail_open=true
	lake.f.click(true,lake.p,lake.w)
	check(lake.f.phase=='idle','broken line blocks cast')
	key(KEY_U)
	key(KEY_P)
	check(store.rows[0][1]==1 and store.selected==1,'broken line cannot be repaired')
	if DisplayServer.get_name()!='headless' and not OS.get_cmdline_user_args().is_empty():
		for i in 12:await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join('wear.png'))==OK,'capture')
	key(KEY_Y)
	check(store.rows[0][1]==0 and store.broken(0)=='','replace selected only')
	store.until_ms=0
	key(KEY_U)
	key(KEY_P)
	check(is_equal_approx(store.rows[0][0],.15),'repair rod')
	var again:=Store.new()
	again.load_for(path)
	check(again.rows==store.rows,'restore repaired gear')
	lake.f.click(true,lake.p,lake.w)
	check(lake.f.phase=='charge','cast restored')
	key(KEY_Y)
	check(store.rows[0]==again.rows[0],'no service during cast')
	lake.f.cancel()
	var file:=FileAccess.open(store.path,FileAccess.WRITE)
	file.store_string('bad')
	file.close()
	var bad:=Store.new()
	bad.load_for(path)
	bad.record(0,worn)
	check(bad.protected and not bad.flush() and FileAccess.get_file_as_string(store.path)=='bad','corrupt save protected')
	if fails==0:print('TACKLE_WEAR_OK')
	quit(0 if fails==0 else 1)
