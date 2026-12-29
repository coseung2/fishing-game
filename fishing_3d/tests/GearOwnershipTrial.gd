extends "res://tools/CheckedTree.gd"
## CI: (?m)^GEAR_OWNERSHIP: [1-9]\d* checks, 0 failures$
const Purse:=preload("res://scripts/shop/Purse.gd")
const Grades:=preload("res://scripts/fishing/GearStages.gd")
const Native:=preload("res://scripts/fishing/RustTug.gd")
var checks:=0
var failures:=0
func check(ok:bool,what:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("GEAR_OWNERSHIP_FAIL ",what)
func _initialize(): run.call_deferred()
func click(button:Button):
	var pos:=button.get_global_rect().get_center()
	for down:bool in [true,false]:
		var e:=InputEventMouseButton.new()
		e.button_index=MOUSE_BUTTON_LEFT
		e.position=pos;e.global_position=pos;e.pressed=down
		root.push_input(e,true)
func write(at:String,d:Dictionary):
	var file:=FileAccess.open(at,FileAccess.WRITE)
	file.store_string(JSON.stringify(d));file.close()

func run():
	var temp:=DirAccess.create_temp("gear-ownership-XXXXXX")
	var home:=temp.get_current_dir()
	var legacy:=home.path_join("legacy.json")
	var old:=Purse.new(legacy)
	old.earn(900)
	old.buy_hook(12)
	old.buy_bag("paste")
	var old_data:=old._data()
	check(old_data.version==1 and not old_data.has("gear"),"real v1 fixture")
	var p:=Purse.new(legacy)
	check(p.enable_gear(12) and p.gear_equipped==Vector3i(4,3,2),"legacy equipped hook mapping")
	check(p.has_gear(&"line",4) and not p.has_gear(&"line",2) and not p.has_gear(&"line",3) and p.has_gear(&"rod",3) and not p.has_gear(&"rod",2) and p.has_gear(&"reel",2),"only exact legacy stages granted")
	var migrated:=p._data()
	check(migrated.version==3 and migrated.gear.migration==1 and migrated.points==old_data.points and migrated.bait==old_data.bait and migrated.hooks==old_data.hooks and migrated.settled==old_data.settled,"same purse, no money or data lost")
	check(Purse.new(legacy)._data()==migrated and p.enable_gear(5) and p._data()==migrated,"persistent marker and no second migration")
	check(p.set_gear(Vector3i.ONE) and not p.set_gear(Vector3i(2,1,1)),"only owned grades can equip")
	var before:=p.points
	check(p.buy_gear(&"line",2)=="" and p.points==before-60 and p.gear_equipped==Vector3i(2,1,1),"purchase and equip one transaction")
	check(p.buy_gear(&"line",2)!="" and p.buy_gear(&"line",6)!="" and p.buy_gear(&"other",2)!="" and p.points==before-60,"duplicates, range and kind rejected")
	var snap:=p._data()
	check(DirAccess.make_dir_absolute(legacy+".tmp")==OK,"inject save failure")
	check(p.buy_gear(&"rod",2)==Purse.UNSAVED and p._data()==snap and Purse.new(legacy)._data()==snap,"failed buy leaves money, ownership, equipment and disk unchanged")
	DirAccess.remove_absolute(legacy+".tmp")
	check(p.buy_gear(&"rod",2)=="" and p.gear_equipped==Vector3i(2,2,1),"retry commits once")
	var stale:=Purse.new(legacy)
	check(p.set_gear(Vector3i(4,3,2)) and not stale.set_gear(Vector3i.ONE) and Purse.new(legacy).gear_equipped==Vector3i(4,3,2),"stale writer cannot override")
	var modern:=home.path_join("modern.json")
	p=Purse.new(modern)
	check(p.enable_gear() and p._data().version==3 and p.gear_equipped==Vector3i.ONE and not FileAccess.file_exists(modern),"new marker even without grants, no startup write")
	check(p.earn(1000) and Purse._read(modern).version==3 and p.buy_hook(12)=="" and not p.has_gear(&"line",4) and not p.has_gear(&"rod",3) and not p.has_gear(&"reel",2),"new hook never grants stages")
	check(Purse.new(modern).enable_gear(12) and Purse.new(modern).gear_equipped==Vector3i.ONE,"reload still never grants stages")
	check(Purse.HOOK_PRICES=={3:60,7:120,9:180,12:220,16:400} and Purse.GEAR_PRICES[&"line"]==[0,60,90,130,400] and Purse.GEAR_PRICES[&"rod"]==[0,120,300,500] and Purse.GEAR_PRICES[&"reel"]==[0,180,700],"all approved exact won prices")
	var v2path:=home.path_join("v2.json")
	var v2:=Purse.new(v2path)
	var rows:={"journal":[]}
	v2.begin(rows);v2.earn(800);v2.buy_hook(7);v2.buy_hook(9)
	rows.journal.append({"id":0,"cm":20.0,"grams":300,"appearance_seed":10,"place":"bag"})
	var cat:=[{"species_id":"fixture","nominal_cm":20.,"value":30}]
	v2.settle(rows,cat)
	v2.advance_keepnet(320.0);v2.flush(true)
	var v2_data:=v2._data()
	check(v2_data.version==2 and v2.keepnet.size()==1,"real v2 fixture")
	check(v2.enable_gear(9) and v2.gear_equipped==Vector3i(3,2,2) and v2.has_gear(&"line",2) and not v2.has_gear(&"line",4),"all distinct legacy grants")
	var after:=v2._data()
	after.erase("gear");after.version=2
	check(after==v2_data,"entire preexisting v2 payload unchanged")
	var invalid:=v2._data()
	invalid.gear.equipped.line=4
	write(home.path_join("invalid.json"),invalid)
	var sealed:=Purse.new(home.path_join("invalid.json"))
	check(sealed.locked and sealed.buy_gear(&"line",2)=="지갑 파일을 읽지 못해 살 수 없어요","invalid equipped grade fails closed with the lock notice")
	invalid=v2._data();invalid.gear.migration="1"
	write(home.path_join("invalid-marker.json"),invalid)
	check(Purse.new(home.path_join("invalid-marker.json")).locked,"invalid migration marker fails closed")
	var broken_backup:=home.path_join("broken-backup.json")
	write(broken_backup+".bak",{"version":3})
	var broken_hash:=FileAccess.get_sha256(broken_backup+".bak")
	var broken:=Purse.new(broken_backup)
	check(broken.locked and not broken.enable_gear() and not broken.earn(1) and not FileAccess.file_exists(broken_backup) and FileAccess.get_sha256(broken_backup+".bak")==broken_hash,"bad recovery backup is not treated as a fresh wallet")
	var failed:=home.path_join("failed.json")
	var legacy2:=Purse.new(failed)
	legacy2.earn(500);legacy2.buy_hook(9)
	var old_sha:=FileAccess.get_sha256(failed)
	DirAccess.make_dir_absolute(failed+".tmp")
	check(not legacy2.enable_gear(9) and not legacy2.gear_enabled and FileAccess.get_sha256(failed)==old_sha,"migration failure no phantom grant")
	check(legacy2.buy_hook(12)==Purse.UNSAVED and not legacy2.has_hook(12),"no new hook purchase before failed migration can commit")
	DirAccess.remove_absolute(failed+".tmp")
	check(legacy2.enable_gear(9) and Purse.new(failed).gear_equipped==Vector3i(3,2,2),"migration retry once")
	# A failed migration can be followed by another purchase writing v1 first;
	# the retry then migrates once with nothing granted twice.
	var later:=home.path_join("later.json")
	var wait:=Purse.new(later)
	wait.earn(500);wait.buy_hook(9)
	DirAccess.make_dir_absolute(later+".tmp")
	check(not wait.enable_gear(9) and not wait.gear_enabled,"later migration blocked")
	DirAccess.remove_absolute(later+".tmp")
	check(wait.buy_bag("paste")=="" and wait.left("paste")==Purse.BAG and wait._data().version==1,"another purchase commits before migration")
	check(wait.enable_gear(9) and wait.gear_enabled and wait.points==500-180-15 and Purse.new(later).gear_equipped==Vector3i(3,2,2),"migration retry after another write commits once")
	var once:=wait._data()
	check(wait.enable_gear(9) and wait._data()==once and wait._gear_owned[0].size()==2 and 3 in wait._gear_owned[0],"no second grant after retried migration")
	# A weaker grade than the one worn is owned only; the shop says it was bought.
	var lower_path:=home.path_join("lower.json")
	var lower:=Purse.new(lower_path)
	check(lower.enable_gear() and lower.earn(500),"lower grade fixture")
	check(lower.buy_gear(&"line",4)=="" and lower.buy_gear(&"line",2)=="" and lower.gear_equipped==Vector3i(4,1,1) and lower.has_gear(&"line",2) and lower.points==500-130-60,"weaker grade is bought and owned, not equipped")
	check(Purse.new(lower_path).gear_equipped==Vector3i(4,1,1),"weaker purchase persists without swapping the worn grade")
	var lower_shelf=load("res://ui/ShopShelf.gd").new()
	root.add_child(lower_shelf)
	lower_shelf.open(lower,5,Native.rated_available())
	await process_frame
	if Native.rated_available():
		lower_shelf.buy("gear:line:3")
		check(lower.has_gear(&"line",3) and lower.gear_equipped==Vector3i(4,1,1) and lower_shelf._said.text=="5호 원줄을 샀어요","weaker shop purchase only owns and says so")
		lower_shelf.buy("gear:reel:2")
		check(lower.gear_equipped==Vector3i(4,1,2) and lower_shelf._said.text=="중형 스피닝 릴을 사고 장착했어요","stronger shop purchase still equips")
	lower_shelf.queue_free()
	await process_frame
	check(lower.set_gear(Vector3i(2,1,1)) and Purse.new(lower_path).gear_equipped==Vector3i(2,1,1),"owned weaker grade can still be worn by hand")
	# Actual Lake, shelf, bench, accepted casts and parked rod snapshot.
	var g=load("res://Lake.tscn").instantiate()
	g.save_path=home.path_join("lake.json")
	g.aquarium_save_path=home.path_join("tank.json")
	root.size=Vector2i(1280,720);root.content_scale_size=Vector2i(1280,720)
	root.add_child(g);g.set_physics_process(false)
	await process_frame
	var f=g.f
	p=f.purse
	check(p.gear_enabled and p.gear_equipped==Vector3i.ONE and not FileAccess.file_exists(p.path),"actual Lake initializes fresh v3 in memory without a write")
	p.earn(1000)
	f.rust_enabled=Native.rated_available()
	g.station_shop.set_purse(p,f.hook_size,f.catalog,g.fish_portraits,f.rust_enabled)
	g.menu("shop");g.station_shop.show_tab(&"goods")
	await process_frame;await process_frame
	var shelf=g.station_shop.shelf
	check(shelf._gear_available==Native.rated_available() and shelf._rows["gear:line:2"].buy.disabled==not Native.rated_available(),"ABI availability fences purchase")
	if Native.rated_available():
		check(shelf._next_gear()=="gear:line:2" and shelf._gear_list.get_child(0)==shelf._rows["gear:line:2"].pane and shelf._rows["gear:line:2"].recommend.visible,"one next suggested at first row")
		click(shelf._rows["gear:line:2"].buy)
		await process_frame
		check(p.has_gear(&"line",2) and f.effective_gear_stages()==Vector3i(2,1,1) and shelf._next_gear()=="gear:rod:2","actual shelf purchase equips for next cast")
		click(shelf._rows["gear:rod:2"].buy)
		await process_frame
		check(f.effective_gear_stages()==Vector3i(2,2,1),"shared second grade")
		await process_frame
		check(shelf._next_gear()==7 and shelf._gear_list.get_child(0)==shelf._rows["gear:line:2"].pane and shelf._rows[7].recommend.visible and not shelf._rows["gear:line:2"].recommend.visible,"recommendation moves in place without reordering rows after a purchase")
		g.station_shop.show_tab(&"today")
		g.station_shop.show_tab(&"goods")
		await process_frame;await process_frame
		check(shelf._gear_list.get_child(0)==shelf._rows[7].pane and shelf._rows[7].recommend.visible and shelf._gear_scroll.scroll_vertical==0 and shelf._gear_scroll.get_global_rect().encloses(shelf._rows[7].pane.get_global_rect()),"returning to the goods tab puts the recommended hook at top and in view")
		var owned_seen:=false
		var grouped:=true
		var marks:=0
		for row in shelf._gear_list.get_children():
			var id:Variant=shelf._gear_order[shelf._gear_order.find_custom(func(k):return shelf._rows[k].pane==row)]
			if shelf._rows[id].recommend.visible: marks+=1
			if shelf._owned(id): owned_seen=true
			elif owned_seen: grouped=false
		check(grouped and marks==1,"all unowned first, exactly one recommendation")
		check(shelf._rows["gear:rod:2"].hint.text!=shelf._rows["gear:rod:3"].hint.text and shelf._rows["gear:line:2"].hint.text.contains("kg급") and shelf._rows["gear:reel:2"].hint.text.contains("kg급"),"distinct nominal fish weight hints without kgf")
		check(shelf._rows[3].hint.text=="입이 작은 물고기에 어울려요" and shelf._rows[7].hint.text==shelf._rows["gear:line:2"].hint.text and shelf._rows[9].hint.text==shelf._rows["gear:line:3"].hint.text and shelf._rows[12].hint.text==shelf._rows["gear:line:4"].hint.text,"hook hints share the same stage weights")
		var hint:Label=shelf._rows[7].hint
		check(hint.get_theme_font("font").get_string_size(hint.text,HORIZONTAL_ALIGNMENT_LEFT,-1,hint.get_theme_font_size("font_size")).x<=hint.size.x,"recommended hook hint fits the actual scroll row")
	else:
		shelf._rows["gear:line:2"].buy.pressed.emit()
		check(not p.has_gear(&"line",2),"older driver cannot purchase")
		p.buy_gear(&"line",2);p.buy_gear(&"rod",2)
	g.menu("play")
	if Native.rated_available():
		g.menu("gear")
		var bench=g.tackle_bench
		bench.pick(2)
		check(bench.options().size()==5 and bench.options()[0].selectable and not bench.options()[2].selectable,"actual line picker shows owned and locked grades")
		check(bench.choose_index(0) and f.effective_gear_stages().x==1 and bench.choose_index(1) and f.effective_gear_stages().x==2,"actual picker changes persisted equipment")
		g.menu("play")
	f.cancel()
	var wear_before:Array=f.equipment.rows.duplicate(true)
	check(f.set_gear_stages(2,2,1),"owned equip through Angling")
	if not f.bail_open: f.toggle_bail()
	f.click(true,g.p,g.w);f.tick(.7,g.p);f.click(false,g.p,g.w)
	check(f.phase=="flight" and f._cast_gear_stages==Vector3i(2,2,1) and f._cast_rated_drag>=0,"physical accepted cast freezes grade and clicks")
	check(not f.set_gear_stages(1,1,1),"cannot change active cast")
	var snap_cast:Dictionary=g.camp._kept()
	check(snap_cast._cast_gear_stages==Vector3i(2,2,1),"Camp stores accepted grade")
	# Change shared selection from storage while another rod holds the snapshot.
	# Finish the real flight and lay rod 1 on its stand; hold rod 2.
	for i in 100:
		if f.phase!="flight": break
		f.tick(1.0/60.0,g.p,g.gear.tip.global_position,g.w)
	check(f.phase=="wait","cast enters actual wait")
	f.timer=-60.0
	g.camp.press(1)
	check(g.camp.hand==1 and g.camp.laid(0) and g.camp.casts[0].kept._cast_gear_stages==Vector3i(2,2,1),"real Camp parks rod one with snapshot")
	check(f.set_gear_stages(1,1,1) and f.effective_gear_stages()==Vector3i.ONE,"independent shared equip on rod two")
	g.camp.press(0)
	check(g.camp.hand==0 and f.phase=="wait" and f._cast_gear_stages==Vector3i(2,2,1) and f._cast_rated_drag==snap_cast._cast_rated_drag,"actual retake restores frozen cast and clicks")
	f.cancel()
	check(snap_cast._cast_gear_stages==Vector3i(2,2,1) and snap_cast._cast_rated_drag>=0 and f.equipment.rows==wear_before,"saved cast and per-rod wear unchanged")
	check(Purse.new(p.path).gear_equipped==Vector3i.ONE,"actual gear choice survives reopen")
	g.queue_free();await process_frame
	print("GEAR_OWNERSHIP: %d checks, %d failures"%[checks,failures])
	quit(0 if failures==0 else 1)
