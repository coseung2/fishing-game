extends "res://tools/CheckedTree.gd"
## CI: (?m)^KEEP_NET_LAKE_CAPACITY: [1-9]\d* checks, 0 failures$
const Purse:=preload("res://scripts/shop/Purse.gd")
const Rigs:=preload("res://scripts/fishing/Rigs.gd")
var g
var checks:=0
var failures:=0

func _initialize(): run.call_deferred()
func check(ok:bool,label:String):
	checks+=1
	if not ok: failures+=1;printerr("KEEP_NET_LAKE_FAIL ",label)

func fish(i:int,cm:float,n:int)->Dictionary:
	return {"id":i,"cm":cm,"grams":500,"appearance_seed":n,"place":"bag"}

func land(i:int,lengths:Array):
	g.menu("play")
	var f=g.f
	f.cancel()
	f.index=i
	f._cast_rig=Rigs.STRING.rig
	f._cast_bait="worm"
	f.hooked_cm=lengths[0]
	f.appearance_seed=12000+checks
	f.strung.assign(lengths.slice(1).map(func(cm:float)->Dictionary:return {"cm":cm,"seed":int(cm*100)}))
	f.phase="land"
	f.reached=0.0
	f._landed_at_bank()
	g.landing._process(2.1)
	check(g.screen=="result" and not g.pending.is_empty(),"actual result card")

func tap(i:Key):
	var e:=InputEventKey.new()
	e.physical_keycode=i;e.pressed=true
	g.card.handle(e)

func run():
	root.size=Vector2i(1280,720)
	root.content_scale_size=Vector2i(1280,720)
	var folder:=DirAccess.create_temp("keepnet-cap-lake-XXXXXX")
	g=load("res://Lake.tscn").instantiate()
	g.save_path=folder.get_current_dir().path_join("journal.json")
	g.aquarium_save_path=folder.get_current_dir().path_join("tank.json")
	root.add_child(g)
	g.set_physics_process(false)
	await process_frame
	var p=g.f.purse
	var carp:int=g.f.catalog.find_custom(func(row):return row.species_id=="mid_latitude_carp")
	var smelt:int=g.f.catalog.find_custom(func(row):return row.species_id=="bingeo")
	check(p!=null and min(carp,smelt)>=0,"ordinary game and real species")
	var seeded:={"cap-fixture":[]}
	p.begin(seeded)
	for n in 99: seeded["cap-fixture"].append(fish(carp,20.+n*.1,1000+n))
	check(p.settle(seeded,g.f.catalog).saved and p.keepnet.size()==99,"99 fixture catches")
	land(carp,[28.0])
	check(g.card.offers(0),"99 permits bag choice")
	tap(KEY_1)
	check(p.keepnet.size()==100 and g.records.size()==1,"actual keep to 100")
	land(carp,[29.0])
	check(not g.card.offers(0) and g.card.offers(1) and g.card.offers(2) and g.card.offers(3),"only keep disabled")
	var before:int=g.records.size()
	tap(KEY_1)
	g.decide("bag")
	check(g.screen=="result" and g.records.size()==before and p.keepnet.size()==100,"key and direct action cannot append at full")
	tap(KEY_3)
	check(g.records.size()==before+1 and g.records.back().place=="tank" and p.keepnet.size()==100,"aquarium remains available")
	land(smelt,[10.0])
	check(g.card.offers(0),"full keepnet permits available bait")
	tap(KEY_1)
	check(p.left("minnow")==1 and p.keepnet.size()==100,"actual bait bucket exception")
	p.bait["minnow"]=Purse.BUCKET
	var one:String=p.keepnet[0].key
	check(p.sell([one],g.f.catalog).count==1 and p.keepnet.size()==99,"sell creates last slot")
	land(smelt,[12.4,10.0,8.6])
	var ext_before:int=g.ext_records.size()
	check(g.card.offers(0) and int(g._bag_preview().count)==1,"only first of three admitted with full bait bucket")
	tap(KEY_1)
	check(g.screen=="result" and p.keepnet.size()==100 and g.ext_records.size()==ext_before+1 and g.strung.size()==1 and not g.card.offers(0),"only one stored, remaining card stays")
	tap(KEY_2)
	check(g.ext_records.size()==ext_before+3 and p.keepnet.size()==100,"other two resolved as release, no duplicate")
	g.landing._process(1.2)
	# At full capacity, a later small fish still fits the available bucket.
	p.bait["minnow"]=Purse.BUCKET-1
	land(smelt,[15.0,10.0,14.0])
	ext_before=g.ext_records.size()
	var selected_seed:int=g.strung[0].appearance_seed
	var skipped_seed:int=g.pending.appearance_seed
	var first_model=g.landing.specimen
	var last_model=g.landing.more[1]
	check(g.card.offers(0) and g._bag_preview().indices==[1],"selective bait admission")
	var temp_path:String=g.collection._path+".tmp"
	check(DirAccess.make_dir_absolute(temp_path)==OK,"make append failure")
	tap(KEY_1)
	check(g.ext_records.size()==ext_before and int(g.pending.appearance_seed)==skipped_seed and g.strung.size()==2 and p.left("minnow")==Purse.BUCKET-1,"failed admission leaves all fish and bait intact")
	DirAccess.remove_absolute(temp_path)
	tap(KEY_1)
	check(g.ext_records.size()==ext_before+1 and int(g.ext_records.back().appearance_seed)==selected_seed and p.left("minnow")==Purse.BUCKET and p.keepnet.size()==100,"only the small fish written and bucket filled")
	check(g.pending.appearance_seed==skipped_seed and g.strung.size()==1 and g.landing.specimen==first_model and g.landing.more[0]==last_model,"skipped fish and their models remain")
	tap(KEY_2)
	check(g.ext_records.size()==ext_before+3 and p.keepnet.size()==100,"remaining fish recorded once on release")
	g.landing._process(1.2)
	g.menu("bag")
	await process_frame
	await process_frame
	var bag=g.bag_page
	check(root.get_visible_rect().size==Vector2(1280,720),"1280x720 logical viewport "+str(root.get_visible_rect().size))
	check(bag.note.text=="100 / 100" and bag.pages()==4 and bag._grid.columns==5 and bag._grid.get_child_count()==25,"5 x 5 and four pages")
	var area:Rect2=root.get_visible_rect()
	var overlap:=false
	for i in 25:
		var item:Control=bag._grid.get_child(i)
		if not area.encloses(item.get_global_rect()):overlap=true
		for j in range(i):
			if item.get_global_rect().intersects(bag._grid.get_child(j).get_global_rect()):overlap=true
		for label:Label in item.find_children("*","Label",true,false):
			if not item.get_global_rect().encloses(label.get_global_rect()):overlap=true
	check(not overlap and area.encloses(bag._sheet.get_global_rect()),"all 25 cards and details fit without overlap")
	for i in 3: bag.turn(1)
	check(bag.page==3 and bag._grid.get_child_count()==25,"fourth page full")
	g.menu("play")
	var started:=Time.get_ticks_usec()
	g.station_shop.set_purse(p,g.f.hook_size,g.f.catalog,g.fish_portraits)
	var configured:=Time.get_ticks_usec()
	g.menu("shop")
	var opened:=Time.get_ticks_usec()
	g.station_shop.show_tab(&"sell")
	var build_ms:float=(Time.get_ticks_usec()-started)/1000.
	await process_frame
	await process_frame
	var sales=g.station_shop._sales
	var first:Control=sales._rows.get_child(0).get_node("SellOne")
	check(sales._rows.get_child_count()==100 and sales._scroll.get_v_scroll_bar().visible,"100-row scroll fixture")
	check(first.get_global_rect().end.x<=sales._scroll.get_v_scroll_bar().get_global_rect().position.x,"scrollbar separated from sell button")
	var rendered:int=sales._rows.get_children().filter(func(row):return row.get_node_or_null("SellOne")!=null).size()
	check(rendered>0 and rendered<25,"limited visible row controls on initial open")
	print("KEEP_NET_SALE_100 build_ms=",build_ms," setup_ms=",(configured-started)/1000.," menu_ms=",(opened-configured)/1000.," visible_rows=",rendered," row_width=",sales._rows.size.x," viewport=",root.get_visible_rect().size," visible_headless=",true)
	sales._scroll.scroll_vertical=int(sales._scroll.get_v_scroll_bar().max_value)
	await process_frame
	await process_frame
	check(sales._rows.get_child(99).get_node_or_null("SellOne")!=null,"last sale row materializes after scroll")
	print("KEEP_NET_LAKE_CAPACITY: %d checks, %d failures"%[checks,failures])
	g.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
