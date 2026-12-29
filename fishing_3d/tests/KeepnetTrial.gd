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
	var premium:=p.sell_all(cat,{"carp":3.0},20800)
	check(premium.count==1 and premium.points==120 and p.points==433 and p.keepnet.is_empty(),"sell all premium × freshness")
	check(p.keepnet_stamps.size()==1,"stamp receipt persisted with sale")
	p=Purse.new(path)
	check(p.keepnet.is_empty() and p.points==433 and p.keepnet_stamps.size()==1,"sale committed before external stamp retry")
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
	print("KEEP_NET_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures==0 else 1)
