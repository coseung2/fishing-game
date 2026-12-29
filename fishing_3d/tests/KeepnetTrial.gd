extends SceneTree
## CI: (?m)^KEEP_NET_TRIAL: [1-9]\d* checks, 0 failures$
const Purse := preload("res://scripts/shop/Purse.gd")
const FishMarket := preload("res://scripts/shop/FishMarket.gd")
const Clock := preload("res://scripts/fishing/GameClock.gd")
const Stamps := preload("res://scripts/shop/MarketStamps.gd")

var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("KEEP_NET_FAIL: ", label)

func fish(id: int, cm: float, n: int, place := "bag") -> Dictionary:
	return {"id":id,"cm":cm,"grams":100,"appearance_seed":n,"place":place}

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var folder := DirAccess.create_temp("keepnet-XXXXXX")
	var path := folder.get_current_dir().path_join("purse.json")
	var cat := [{"species_id":"carp","nominal_cm":20.,"value":100},
		{"species_id":"tiny","nominal_cm":10.,"value":15},
		{"species_id":"rare","nominal_cm":20.,"value":100,"conservation":{"notice":"보호종"}},
		{"species_id":"empty","nominal_cm":20.,"value":100,"conservation":{}},
		{"species_id":"null","nominal_cm":20.,"value":100,"conservation":null}]
	var rows := {"journal":[fish(0,20.,1)],"extended":[]}
	var p := Purse.new(path)
	p.begin(rows)
	check(p.earn(123), "old balance and old paid mark")
	var v1:=Purse._read(path)
	check(v1.version==1 and not v1.has("keepnet"),"old format remains readable")
	p=Purse.new(path)
	p.begin(rows)
	check(p.settle(rows,cat).points==0 and p.keepnet.is_empty() and p.points==123,"old paid fish never enters keepnet")
	rows.journal.append_array([fish(0,20.,2),fish(0,20.,3,"tank"),fish(1,10.,4),fish(2,20.,5,"release"),fish(3,20.,6,"release"),fish(4,20.,7,"release")])
	rows.extended.append(fish(0,20.,2)) # identical mark across collections; distinct keys
	var receipt:=p.settle(rows,cat)
	check(receipt.saved and receipt.points==150 and receipt.live==1 and p.points==273 and p.left("minnow")==1,"only protected release pays and live bait excluded")
	check(p.keepnet.size()==2 and p.keepnet[0].key!=p.keepnet[1].key,"two collections and identical fish remain distinct")
	check(p.settle(rows,cat).points==0 and p.keepnet.size()==2,"catch settlement idempotent")
	var reversed_catalog:=cat.duplicate()
	reversed_catalog.reverse()
	check(p.sale_rows(reversed_catalog).size()==2 and p.sale_rows(reversed_catalog)[0].id==4 and p.sale_rows(reversed_catalog)[0].value==100,"stable species survives catalogue reordering")
	var original:=p._data()
	check(Purse.new(path)._data()==original,"keepnet and wallet round trip")
	check(Purse._read(path).version==2,"old version-1 reader fails closed, not optional-key stripping")
	var c:=Clock.new(1430.)
	var before:=p.keepnet_clock
	p.advance_keepnet(c.advance(0.0))
	c.set_minute(100.)
	c.start_outing(Clock.DUSK)
	check(p.keepnet_clock==before,"selected start hour/reverse clock does not age")
	p.advance_keepnet(120.)
	check(is_equal_approx(p.fresh_of(p.keepnet[0]),1.0) and p.sale_value(p.keepnet[0],cat)==100,"2h 100%")
	p.advance_keepnet(300.)
	check(is_equal_approx(p.fresh_of(p.keepnet[0]),.7) and p.sale_value(p.keepnet[0],cat)==70,"7h 70%")
	p.advance_keepnet(300.)
	check(is_equal_approx(p.fresh_of(p.keepnet[0]),.4) and p.sale_value(p.keepnet[0],cat)==40,"12h 40%")
	p.advance_keepnet(1800.)
	p.advance_keepnet(-500.)
	check(is_equal_approx(p.fresh_of(p.keepnet[0]),.4),"floor 40%, negative time ignored")
	check(p.flush(true),"age flush")
	p=Purse.new(path)
	check(is_equal_approx(p.fresh_of(p.keepnet[0]),.4),"offline reload preserves age")
	var key:String=p.keepnet[0].key
	var old_sha:=FileAccess.get_sha256(path)
	check(DirAccess.make_dir_absolute(path+".tmp")==OK,"blocked temp write fixture")
	var failed:=p.sell([key],cat)
	check(failed.count==0 and failed.why!="" and p.points==273 and p.keepnet.size()==2 and FileAccess.get_sha256(path)==old_sha,"interrupted sale leaves both money and inventory")
	DirAccess.remove_absolute(path+".tmp")
	var stale:=Purse.new(path)
	var done:=p.sell([key,key],cat)
	check(done.count==1 and done.points==40 and p.points==313 and p.keepnet.size()==1,"sell one, duplicate key once")
	check(p.sell([key],cat).count==0 and p.points==313,"repeat sold key never pays")
	check(stale.sell([key],cat).count==0 and stale.keepnet.size()==2 and Purse.new(path).points==313,"stale separate instance refused")
	check(p.settle(rows,cat).points==0 and p.keepnet.size()==1,"history cannot reintroduce sold fish")
	var premium:=p.sell_all(cat,{"carp":{"times":3.0,"most":1,"min_cm":0}},20800)
	check(premium.count==1 and premium.points==40 and p.points==353 and p.keepnet.is_empty(),"stale fish sells at base even on premium day")
	check(p.keepnet_stamps.is_empty() and p.premium_count(20800,"carp")==0,"stale base sale no stamp or premium count")
	p=Purse.new(path)
	check(p.keepnet.is_empty() and p.points==353 and p.keepnet_stamps.is_empty() and p.premium_count(20800,"carp")==0,"stale sale persists money/removal without premium")
	check(p.sell_all(cat).count==0 and p.settle(rows,cat).points==0 and p.keepnet.is_empty(),"restart doesn't re-credit")
	check(rows.journal.size()==7 and rows.extended.size()==1,"journal data unchanged")
	var full := Purse.new()
	var empty := {"journal":[]}
	full.begin(empty)
	full.bait["minnow"]=Purse.BUCKET
	empty.journal.append(fish(1,10.,99))
	check(full.settle(empty,cat).saved and full.keepnet.size()==1 and full.left("minnow")==Purse.BUCKET,"small fish NOT transferred to full bait bucket can sell")
	var clock := Clock.new(1439.)
	var elapsed:=clock.advance(10.0)
	full.advance_keepnet(elapsed)
	check(clock.minute<1439. and is_equal_approx(full.keepnet_clock,elapsed),"midnight uses elapsed minutes only")
	var cap_path:=folder.get_current_dir().path_join("cap.json")
	var cap:=Purse.new(cap_path)
	var cap_rows:={"extended":[]}
	cap.begin(cap_rows)
	cap.ready_for_catch()
	cap_rows.extended.append_array([fish(0,25.,100),fish(0,24.,101),fish(0,23.,102),fish(0,19.,103)])
	check(cap.settle(cap_rows,cat).saved and cap.keepnet.size()==4,"four saleable fish")
	var offer:={"carp":{"times":3.0,"most":2,"min_cm":20.0}}
	var quotes:=cap.sale_rows(cat,offer,20800)
	var keys:=cap.keepnet.map(func(rec: Dictionary):return rec.key)
	check(quotes[0].premium and quotes[1].premium and quotes[2].premium and not quotes[3].premium,"single-fish quote has size gate")
	var plan:=cap.sale_plan(keys,cat,offer,20800)
	check(plan.filter(func(rec: Dictionary):return rec.premium).size()==2 and cap.sale_total(cat,offer,20800)==cap.sale_value(cap.keepnet[0],cat,3.)+cap.sale_value(cap.keepnet[1],cat,3.)+cap.sale_value(cap.keepnet[2],cat)+cap.sale_value(cap.keepnet[3],cat),"sell all exact largest-first cap and remaining base")
	var digest:=FileAccess.get_sha256(cap_path)
	cap.advance_keepnet(14.99)
	check(cap.flush() and FileAccess.get_sha256(cap_path)==digest,"14.99 game minutes no age-only write")
	cap.advance_keepnet(.02)
	check(cap.flush() and FileAccess.get_sha256(cap_path)!=digest,"15 game minutes age checkpoint")
	cap.advance_keepnet(.25)
	check(cap.flush(true) and is_equal_approx(Purse.new(cap_path).keepnet_clock,cap.keepnet_clock),"orderly close exact fractional elapsed")
	check(DirAccess.make_dir_absolute(cap_path+".tmp")==OK,"premium interrupted write")
	check(cap.sell_all(cat,offer,20800).count==0 and cap.premium_count(20800,"carp")==0 and cap.keepnet.size()==4,"premium quota and fish atomic on failure")
	DirAccess.remove_absolute(cap_path+".tmp")
	var bought:=cap.sell_all(cat,offer,20800)
	check(bought.count==4 and cap.premium_count(20800,"carp")==2 and cap.keepnet_stamps.size()==2,"quota debit, money, receipts and inventory commit")
	cap=Purse.new(cap_path)
	cap_rows.extended.append(fish(0,30.,104))
	cap.settle(cap_rows,cat)
	check(cap.sale_rows(cat,offer,20801)[0].premium and not cap.sale_rows(cat,offer,20800)[0].premium,"new date receives its quota; rewound date does not")
	check(cap.sell_all(cat,offer,20800).count==1 and cap.premium_count(20800,"carp")==2,"rewind sells above cap at base instead of blocking")
	var pending_path:=folder.get_current_dir().path_join("pending.json")
	var pending:=Purse.new(pending_path)
	var pending_rows:={"journal":[]}
	pending.begin(pending_rows);pending.ready_for_catch()
	pending_rows.journal.append(fish(0,20.,1))
	DirAccess.make_dir_absolute(pending_path+".tmp")
	check(not pending.settle(pending_rows,cat).saved and pending.keepnet.is_empty(),"first keepnet registration blocked")
	pending.advance_keepnet(180.)
	check(not pending.settle(pending_rows,cat).saved and is_equal_approx(pending.keepnet_clock,180.),"failed retries never rewind in-process elapsed")
	DirAccess.remove_absolute(pending_path+".tmp")
	check(pending.settle(pending_rows,cat).saved and is_equal_approx(pending.fresh_of(pending.keepnet[0]),.94),"retry preserves first registration time")
	# Actual stamp write succeeds but receipt removal cannot write wallet.
	var stamp_path:=folder.get_current_dir().path_join("stamp-wallet.json")
	var stamp_book_path:=folder.get_current_dir().path_join("stamp-book.json")
	var stamped_purse:=Purse.new(stamp_path)
	var stamped_rows:={"journal":[]}
	var stamped_catalog:=[{"species_id":"mid_latitude_carp","nominal_cm":20.,"value":100}]
	stamped_purse.begin(stamped_rows)
	stamped_rows.journal.append(fish(0,25.,1))
	stamped_purse.settle(stamped_rows,stamped_catalog)
	var sold:=stamped_purse.sell_all(stamped_catalog,{"mid_latitude_carp":{"times":3.0,"most":3,"min_cm":0}},20800)
	var stamp_book:=Stamps.new(stamp_book_path)
	check(sold.count==1 and stamped_purse.keepnet_stamps.size()==1,"premium receipt and money committed")
	DirAccess.make_dir_absolute(stamp_path+".tmp")
	check(not stamped_purse.reconcile_sale_stamps(stamp_book) and stamp_book.stamped.size()==1 and stamped_purse.keepnet_stamps.size()==1,"stamp successful; pending cleanup blocked")
	var book_sha:=FileAccess.get_sha256(stamp_book_path)
	var purse_sha:=FileAccess.get_sha256(stamp_path)
	DirAccess.remove_absolute(stamp_path+".tmp")
	stamped_purse=Purse.new(stamp_path)
	stamp_book=Stamps.new(stamp_book_path)
	check(stamped_purse.reconcile_sale_stamps(stamp_book) and stamp_book.stamped.size()==1 and stamped_purse.keepnet_stamps.is_empty() and stamped_purse.points==sold.points and stamped_purse.premium_count(20800,"mid_latitude_carp")==1 and FileAccess.get_sha256(stamp_book_path)==book_sha and FileAccess.get_sha256(stamp_path)!=purse_sha,"restart clears pending once without stamp rewrite or extra credit/quota")
	var future:=stamped_purse._data()
	future.premium_sold["20800"]["mid_latitude_carp"]=100
	var fpath:=folder.get_current_dir().path_join("future.json")
	var file:=FileAccess.open(fpath,FileAccess.WRITE)
	file.store_string(JSON.stringify(future));file.close()
	check(not Purse.new(fpath).locked,"future daily premium count 100 accepted")
	var wait_purse:=Purse.new()
	var wait_rows:={"journal":[]}
	wait_purse.begin(wait_rows)
	wait_rows.journal.append(fish(0,25.,1))
	wait_purse.settle(wait_rows,cat)
	wait_purse.advance_keepnet(320.)
	wait_rows.journal.append(fish(0,22.,2))
	wait_purse.settle(wait_rows,cat)
	var today_offer:={"carp":{"times":3.0,"most":1,"min_cm":20.0}}
	var choices:=wait_purse.sale_rows(cat,today_offer,20800)
	check(is_equal_approx(choices[0].freshness,.8) and choices[0].premium and choices[1].premium,"80% exact boundary eligible")
	var wait_plan:=wait_purse.sale_plan(wait_purse.keepnet.map(func(rec:Dictionary):return rec.key),cat,today_offer,20800)
	check(wait_plan[0].cm==22.0 and wait_plan[0].premium and not wait_plan[1].premium,"shorter but fresher fish wins the valuable premium slot")
	var best_total:=wait_purse.sale_total(cat,today_offer,20800)
	check(best_total==330+100,"aggregate receives the higher proceeds")
	wait_purse.advance_keepnet(.01)
	choices=wait_purse.sale_rows(cat,today_offer,20800)
	check(choices[0].freshness<.8 and not choices[0].premium and choices[0].value==100,"just below 80% loses premium and sells at base freshness")
	check(wait_purse.sell_all(cat,today_offer,20800).points==best_total and wait_purse.premium_count(20800,"carp")==1,"real sale agrees with recomputed total and quota")
	print("KEEP_NET_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures==0 else 1)
