extends "res://tools/CheckedTree.gd"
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
	# All of it bought: this is about using it (buying is PurseTrial).
	lake.f.purse.bait = {"shrimp": 99, "paste": 99, "maggot": 99, "corn": 99, "minnow": 20}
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
	key(KEY_P)
	check(store.rows[0]==worn and lake.screen=='play','no service off the page')
	key(KEY_U)
	var page=lake.tackle_bench
	check(lake.screen=='gear' and page.visible and not lake.hud.visible,'U opens the page')
	check(page._cells.size()==8 and page._tabs.size()==3,'a cell for each piece and a tab for each rod')
	check(page.figures(page.CELLS[2]).back()[1]=='교체 필요' and page.figures(page.CELLS[0])[2][1]=='40%' and page.figures(page.CELLS[1])[1][1]=='75%' and is_equal_approx(page._cells[1].least,.75),'each row gives its parts, its line the most worn')
	page.pick(2)
	key(KEY_P)
	check(store.rows[0][1]==1,'broken line cannot be repaired')
	if DisplayServer.get_name()!='headless' and not OS.get_cmdline_user_args().is_empty():
		for i in 12:await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join('wear.png'))==OK,'capture')
	key(KEY_Y)
	check(store.rows[0][1]==0 and store.broken(0)=='','replace selected only')
	page.pick(0)
	key(KEY_P)
	check(is_equal_approx(store.rows[0][0],.15),'repair rod')
	# The choices: bait, rig and alarm, and the lure that needs neither hook nor bait.
	page.pick(6)
	page.turn(1)
	check(lake.f.baits[lake.f.bait]=='shrimp' and page.spec(&'bait')=='새우','bait cell')
	for i in 4: page.turn(1)
	check(lake.f.minnow_equipped,'minnow comes last')
	page.turn(1)
	check(not lake.f.minnow_equipped and lake.f.baits[lake.f.bait]=='worm','and the worm comes round')
	page.pick(5)
	# The branched rig is the last choice now: the lure is one turn further.
	page.turn(-1)
	page.turn(-1)
	check(lake.f.rig=='lure' and page.spec(&'hook')=='루어 바늘','rig cell')
	page.pick(4)
	var was:int=lake.f.hook_size
	page.turn(1)
	check(lake.f.hook_size==was,'a lure keeps its own hook')
	page.pick(5)
	page.turn(1)
	page.pick(7)
	var alarm:String=lake.f.alarm
	page.turn(1)
	check(lake.f.alarm!=alarm,'alarm cell')
	page.turn(-1)
	check(lake.f.alarm==alarm,'and back')
	page.take(1)
	check(lake.camp.hand==1 and lake.screen=='gear','another rod is taken up on the page')
	check(store.rows[1][0]==0.0 and page._cells[0].least==1.0,'with its own parts')
	page.take(0)
	key(KEY_ESCAPE)
	check(lake.screen=='play' and not page.visible,'Esc goes back to the water')
	var again:=Store.new()
	again.load_for(path)
	check(again.rows==store.rows,'restore repaired gear')
	lake.f.click(true,lake.p,lake.w)
	check(lake.f.phase=='charge','cast restored')
	key(KEY_U)
	check(lake.screen=='play' and store.rows[0]==again.rows[0],'no page during a cast')
	lake.f.cancel()
	lake.f.phase='wait'
	key(KEY_U)
	page.pick(0)
	key(KEY_Y)
	check(lake.screen=='gear' and store.rows[0]==again.rows[0],'only to look at while the line is out')
	lake.f.phase='idle'
	page.pick(0)
	check(not store.renew(0).is_empty() and store.rows[0].count(0.0)==7,'renew all')
	lake.menu('play')
	var file:=FileAccess.open(store.path,FileAccess.WRITE)
	file.store_string('bad')
	file.close()
	var bad:=Store.new()
	bad.load_for(path)
	bad.record(0,worn)
	check(bad.protected and not bad.flush() and FileAccess.get_file_as_string(store.path)=='bad','corrupt save protected')
	bad.service(0,1,true)
	check(bad.broken(0).is_empty() and FileAccess.get_file_as_string(store.path)=='bad','and its tackle can still be renewed')
	if fails==0:print('TACKLE_WEAR_OK')
	quit(0 if fails==0 else 1)
