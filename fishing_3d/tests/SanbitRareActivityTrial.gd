extends SceneTree
## CI: (?m)^SanbitRareActivity: \d+ checks, 0 failures$
## Actual Lake/catalog/schools/book, plus controlled production lure branch.
## No player save is used. Product gate only: same daily roster eligibility.
const PERIODS := ["dawn", "day", "dusk", "night"]
const STARTS := [320.0, 540.0, 1070.0, 1260.0]
const Rigs := preload("res://scripts/fishing/Rigs.gd")
const FAKE_WORLD := """extends RefCounted
var place_id := "nowhere"
var rises := []
func shore(_x: float, z: float) -> float:
	return -z
func height(_x: float, _z: float) -> float:
	return -2.0
func cast_blocked(_p: Vector3) -> bool:
	return false
func lie_at(_x: float, _z: float) -> float:
	return 1.0
func disturb(_x: float, _z: float, _amount: float) -> void:
	pass
"""
class FakeSpin extends RefCounted:
	var at := Vector3(0, 0, 10)
	var home := false
	var move := "steady"
	func step(_dt, _winding, _at, _world, _fast, _speed := 1.0, _free := false) -> float:
		return 1.0
	func knock() -> bool: return false
class FakePlayer extends Node3D:
	var wait_for_keys := true

var checks := 0
var failures := 0
var g

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("SANBIT_RARE_FAIL ", why)

func odds_for(row:int, period:String, day:int, bait:String, rig:String) -> float:
	var f=g.f
	f.schools.turn(day)
	f.bite_conditions={"time":period,"weather":"clear"}
	f.spot_conditions={}
	f._spot_place="sanbit_reservoir"
	return float(f._species_odds(bait,rig,true)[row])

func lure_hits(row:int, day:int, period:String) -> int:
	var actor=load("res://Angling.gd").new()
	actor.schools=g.f.schools
	actor.schools.turn(day)
	var weights:Array=[]
	for i in actor.catalog.size(): weights.append(1 if i==row else 0)
	actor.species_weights=weights
	actor._cast_bait="lure"
	actor._cast_rig="lure"
	actor._spot_place="sanbit_reservoir"
	actor.bite_conditions={"time":period,"weather":"clear"}
	var script:=GDScript.new()
	script.source_code=FAKE_WORLD
	check(script.reload()==OK,"controlled lure world compiles")
	var w=script.new()
	var player:=FakePlayer.new()
	root.add_child(player)
	var hits:=0
	for i in 512:
		actor.cancel()
		actor.phase="wait"
		actor.spin=FakeSpin.new()
		actor.held=true
		actor.bail_open=false
		seed(442700+i)
		if actor._work_lure(1.0/60.0,player,w):
			check(actor.index==row,"controlled successful lure uses chosen bass")
			hits+=1
	actor.free()
	player.free()
	return hits

func run() -> void:
	if DisplayServer.get_name()!="headless":
		quit(2); return
	var folder: String="user://sanbit-rare-trial-"+Crypto.new().generate_random_bytes(12).hex_encode()
	if DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_absolute(folder)!=OK:
		quit(2); return
	g=load("res://Lake.tscn").instantiate()
	g.save_path=folder.path_join("journal.json")
	g.aquarium_save_path=folder.path_join("decor.json")
	g._shop_profile_dir=folder
	g.w.enable_private_construction_rng()
	root.add_child(g)
	await process_frame
	g.set_audio(false)
	g.set_process(false)
	g.set_physics_process(false)
	var f=g.f
	var s=f.schools
	s.settle(g.w,f.catalog,f.species_weights,100)
	var rare:Array=s._rows.filter(func(row:int)->bool:return f.catalog[row].rarity=="rare")
	check(rare.size()==5,"five rare Sanbit catalog rows")
	var changed:=0
	var daily_success:=0
	for day in range(100,130):
		s.turn(day)
		for row:int in s._rows:
			var daily:bool=s.about(row)
			check(daily==s._out(row),"daily rotation unchanged")
			if row in rare and daily:daily_success+=1
			for period:String in PERIODS:
				var expected:bool=daily and (row not in rare or s._awake(row,period)>=.7)
				check(s.about(row,period)==expected,"about uses chosen threshold only")
				var legacy:bool=daily and (row not in rare or s._awake(row,period)>1.0)
				if legacy!=expected:
					changed+=1
					check(period in ["day","night"] and row in rare and daily,"only rare active-day day/night eligibility changed")
				if period in ["dawn","dusk"]: check(legacy==expected,"dawn/dusk unchanged")
	check(changed>0 and changed==daily_success*2,"each eligible rare day opens day and night")
	# Compare actual station roster, surface labels and tell() using live map.
	for day in [100,101,107,115]:
		s.turn(day)
		for period:String in PERIODS:
			var roster:Array=s.kept(period)
			check(roster.size()==s.stations.size(),"layout length")
			for i in roster.size():
				var pair:Array=roster[i]
				var q:Vector2=s.stations[i][0]
				if pair[0]>=0:
					check(s.about(pair[0],period),"keeper is eligible now")
					check(s.shows(i,period)==str(Rigs.FEEDS.get(str(f.catalog[pair[0]].species_id),"mid")),"surface cue comes from keeper")
				if pair[1]>=0:check(s.about(pair[1],period),"companion is eligible now")
				var shares:Dictionary=s.shares(q.x,q.y,period)
				var traits:Dictionary={}
				check(s.tell(traits,q.x,q.y,period),"actual station has weight")
				for id:int in shares:
					check(traits[str(f.catalog[id].species_id)].school.here==shares[id],"tell uses actual share")
				if pair[0]>=0:check(shares[pair[0]]==s.KEEPER,"keeper weight unchanged")
				if pair[1]>=0:check(shares[pair[1]]==s.COMPANION,"companion weight unchanged")
	var bass:int=f.catalog.find_custom(func(row:Dictionary)->bool:return row.species_id=="largemouth_bass")
	var active:=100
	s.turn(active)
	while not s.about(bass):
		active+=1
		s.turn(active)
	var absent:=100
	s.turn(absent)
	while s.about(bass):
		absent+=1; s.turn(absent)
	check(active!=absent,"separate active and absent days")
	for i in PERIODS.size():
		var hour:String=PERIODS[i]
		for pair:Array in [["lure","lure"],["worm","float"],["minnow","float"]]:
			var in_odds:=odds_for(bass,hour,active,pair[0],pair[1])
			var out_odds:=odds_for(bass,hour,absent,pair[0],pair[1])
			check(in_odds>0.0 and is_equal_approx(out_odds,in_odds*s.AWAY),"bait and lure preserve absent-day AWAY")
		g.clock.set_minute(STARTS[i])
		s.turn(active)
		var hint:String=g.fish_book._now_line(bass,f.catalog[bass].species_id)
		check(not hint.contains("오늘은 거의") and not hint.contains("거의 보이지") and not hint.contains("새벽과 저녁에만"),"book reflects active day at "+hour)
		s.turn(absent)
		check(g.fish_book._now_line(bass,f.catalog[bass].species_id)=="여기 살지만 오늘은 거의 보이지 않아요","book retains absent day")
	# Controlled actual _work_lure comparison: only bass available, real
	# rotation and production random gate, same 512 seeds per case.
	for hour in ["day","night"]:
		var active_hits:=lure_hits(bass,active,hour)
		var absent_hits:=lure_hits(bass,absent,hour)
		print("SANBIT_RARE_LURE ",hour," active=",active_hits," absent=",absent_hits)
		check(active_hits>0 and active_hits>absent_hits*3,"active day/night no old extra rejection")
	# Exercise actual surface cue path on both newly active periods.
	s.turn(active)
	g.menu("play")
	for minute in [540.0,1260.0]:
		g.clock.set_minute(minute)
		g._school_cue=0.0
		g._tend_schools(0.0)
		check(s.about(bass,g.clock.period()),"surface path same active period")
	# Other maps use exactly the original unrestricted path.
	for place in ["tidal_flat","open_sea"]:
		check(g.travel(place),"actual travel "+place)
		for period:String in PERIODS:
			for row:int in range(f.species_weights.size()):
				if float(f.species_weights[row])>0.0: check(s.about(row,period) and s.about(row),"other map does not acquire Sanbit closure")
	g.free()
	await process_frame
	print("SanbitRareActivity: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
