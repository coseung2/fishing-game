extends SceneTree
## Exact production Lake.tscn with native InputEvents. Run separate processes for write and reopen.
## This test never sets a fish id, fight state, size, clock/tick, or persistence on the live candidate.
const Catalog=preload("res://maps/MapCatalog.gd")
const Journal=preload("res://scripts/save/CatchJournal.gd")
const Collection=preload("res://scripts/save/ExtendedCollectionStore.gd")
const PROJECT_DIR="user://fuji-id10-qa"
const SAVE=PROJECT_DIR+"/catch.json"
const WITNESS=PROJECT_DIR+"/last-fuji-witness.json"
const TARGET=10
const FUJI="fuji_lake"
const BASE_FUJI=[0,2,0,0,3,2,0,0,2]
const NEW_FUJI=[0,2,0,0,3,2,0,0,2,0,1]
const REST={
	"sanbit_reservoir":[],
	"mist_valley":[2,0,0,0,3,1,4,0,0],
	"solgae_bend":[0,3,2,0,0,4,0,0,0],
	"estuary_breakwater":[0,0,0,4,2,0,0,0,0],
	"cypress_bayou":[0,2,3,0,0,0,0,0,4],
	"amazon_blackwater":[0,0,1,0,0,0,0,0,0],
}
var checks:int=0
var fails:int=0

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool,message:String) -> void:
	checks+=1
	if not ok:
		fails+=1
		printerr("FUJI_FAIL: ",message)

func key(k:Key) -> void:
	for down in [true,false]:
		var e:=InputEventKey.new()
		e.keycode=k
		e.physical_keycode=k
		e.pressed=down
		Input.parse_input_event(e)
		Input.flush_buffered_events()

func left(down:bool) -> void:
	var e:=InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_LEFT
	e.position=root.get_visible_rect().size*Vector2(.47,.48)
	e.global_position=e.position
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
	e.pressed=down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func frames(n:int) -> void:
	for i in n: await physics_frame

func next_phase(game, phase:String, n:int) -> bool:
	for i in n:
		if game.screen!="play": return false
		if game.f.phase==phase: return true
		await physics_frame
	return game.screen=="play" and game.f.phase==phase

func select_fuji(game) -> void:
	# Right through the live title's place picker and Enter to commit its preview.
	for n in Catalog.index_of(FUJI): key(KEY_RIGHT)
	check(game._travel_to==FUJI and game.screen=="intro", "title picker selected Fuji before loading")
	key(KEY_ENTER)
	await frames(55)
	check(game.map_id==FUJI and game.w.place_id==FUJI and game.screen=="play", "title Enter loads existing Fuji scene and play")
	check(game.p.is_on_floor() and game.w.shore(game.p.position.x,game.p.position.z)<=6.0, "natural Fuji spawn on shoreline floor (pos=%s, shore=%.3f, floor=%s)"%[str(game.p.position),game.w.shore(game.p.position.x,game.p.position.z),str(game.p.is_on_floor())])
	check(game.pointer.mode in ["drag","locked"], "normal pointer route, no test mode")

func roster(game, mode:String) -> void:
	var active: Array=game.f.catalog
	check(active.size()==34 and active[TARGET].species_id=="bingeo" and active[TARGET].model=="bingeo","34 IDs and original row 10")
	check(Catalog.PLACES.size()==7, "seven existing places only")
	for place in REST:
		check(Catalog.find(place).species==REST[place], "unchanged weights: "+place)
	var is_baseline:=mode=="baseline"
	var is_points:=mode.begins_with("points")
	check(Catalog.find(FUJI).species==(BASE_FUJI if is_baseline else NEW_FUJI), "expected immutable Fuji catalog "+mode)
	var effective: Array=game.f.species_weights
	check(effective==(BASE_FUJI if is_baseline or is_points else NEW_FUJI), "actual pool weight override respects Points intent")
	var existing:= [1,4,5,8]
	for bait in ["worm","shrimp","minnow"]:
		var pool:Array=game.f._species_pool(bait)
		var marks:=0
		for i in pool:
			if int(i)==TARGET:
				marks+=1
			else:
				check(i in existing,"no other new/off-map fish for "+bait)
		check(marks==(0 if is_baseline or is_points else (1 if bait=="minnow" else 2)), "expected row 10 bait ticket count "+bait)
		for id in existing:
			var want:int=int(BASE_FUJI[id])*(2 if bait in active[id].baits else 1)
			check(pool.count(id)==want,"unchanged actual legacy tickets %s Id=%d"%[bait,id])
	var listed:bool=game.picker._species_line(FUJI).contains("빙어")
	if mode=="points-weight-only":
		check(listed, "reproduced known Points picker false positive despite zero tickets")
	elif mode=="points-fixed":
		check(not listed, "sidecar points preview does not advertise ineligible row")
	else:
		check(listed==(not is_baseline), "ordinary destination preview reflects eligible row")
	var home_lists_smelt:bool=game.picker._species_line("sanbit_reservoir").contains("빙어")
	check(home_lists_smelt==(mode!="points-fixed"), "all-fish reservoir preview shares the same mode policy")
	print("FUJI_POOL mode=%s weights=%s picker_smelt=%s"%[mode,str(effective),str(listed)])

func cast_to_bite(game, seed_value:int) -> bool:
	# Play's usual bail, left press-and-release from the map spawn, close after splash.
	if game.f.bail_open: key(KEY_V)
	key(KEY_V)
	check(game.f.bail_open,"V opens spinning bail")
	seed(seed_value) # Only a harness seed. The scene's production pool and RNG choose the fish.
	left(true)
	check(await next_phase(game,"charge",15),"ordinary left press charges")
	await frames(42)
	check(game.f.power>.42 and game.f.power<.66, "charged through normal elapsed ticks")
	left(false)
	if not await next_phase(game,"flight",15):
		check(false,"ordinary release starts flight without forced cast geometry")
		return false
	check(game.f.cast_depth_m>.12 and not game.w.cast_blocked(game.f.target), "production bobber targets real open water")
	if not await next_phase(game,"wait",80):
		check(false,"flight reaches splash/wait"); return false
	key(KEY_V)
	check(not game.f.bail_open,"V closes bail after splash")
	if not await next_phase(game,"bite",432):
		check(false,"real bite occurs on native clock"); return false
	print("FUJI_BITE seed=%d id=%d target=%s depth=%.3f"%[seed_value,game.f.index,str(game.f.target),game.f.cast_depth_m])
	return true

func land_smelt(game) -> bool:
	# The first tap hooks in drag, just as an ordinary mouse would; a second
	# held left press winds. No scene state or the randomized length is assigned.
	left(true)
	left(false)
	if not await next_phase(game,"fight",20):
		check(false,"normal bite tap sets the hook"); return false
	left(true)
	for i in 4200:
		if game.screen=="result": break
		if game.screen=="play" and game.f.phase=="idle":
			check(false,"normal fight ended without landing: "+str(game.f.state))
			return false
		await physics_frame
	left(false)
	check(game.screen=="result" and game.card.visible, "actual landed result screen")
	return game.screen=="result" and game.card.visible

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	var home:=OS.get_environment("FUJI_QA_HOME").trim_suffix("/")
	var user_path:=ProjectSettings.globalize_path("user://").simplify_path()
	if args.size()!=1 or args[0] not in ["baseline","write","reopen","points-weight-only","points-fixed"] or home.is_empty() or not user_path.begins_with(home+"/"):
		printerr("Unsafe run: point Godot at an isolated FUJI_QA_HOME and a named mode.")
		quit(2)
		return
	var mode:=args[0]
	var root_dir:=DirAccess.make_dir_recursive_absolute(PROJECT_DIR)
	if root_dir!=OK:
		quit(3)
		return
	var v2:=Collection.path_for(SAVE)
	var scene:=load("res://Lake.tscn") as PackedScene
	if scene==null:
		quit(4)
		return
	var game=scene.instantiate()
	game.save_path=SAVE
	game.aquarium_save_path=PROJECT_DIR+"/decor.json"
	game._shop_profile_dir=PROJECT_DIR
	game._points_requested=mode.begins_with("points")
	if mode=="write":
		if FileAccess.file_exists(SAVE) or FileAccess.file_exists(v2) or FileAccess.file_exists(WITNESS):
			printerr("Use a fresh disposable write profile.")
			game.free()
			quit(5)
			return
		var legacy:=Journal.new(SAVE,9)
		check(legacy.append({"id":1,"cm":42.0,"grams":660,"place":"bag"})==OK,"seed disposable prior v1 fixture")
		var stock:=Collection.new(v2,Collection.keys_for(game.f.catalog))
		var previous:=stock.row_for({"id":9,"cm":6.2,"grams":13,"appearance_seed":5211},"bag")
		check(stock.append(previous)==OK,"seed disposable prior v2 fixture")
	var v1_before:=FileAccess.get_sha256(SAVE) if FileAccess.file_exists(SAVE) else ""
	var v2_before:=FileAccess.get_sha256(v2) if FileAccess.file_exists(v2) else ""
	root.add_child(game) # Production _ready; never bypass a game screen to assign a result.
	await process_frame
	check(game.screen=="intro","production entrypoint starts on title")
	if mode=="reopen":
		var witness:Variant=JSON.parse_string(FileAccess.get_file_as_string(WITNESS))
		var rows:Array=game.catch_view()
		check(witness is Dictionary and rows.size()==3 and game.ext_records.size()==2, "independent process restores old v1 + old v2 + ordinary Fuji")
		if witness is Dictionary and rows.size()==3:
			var rec:Dictionary=rows[2]
			check(rec.id==TARGET and int(rec.appearance_seed)==int(witness.look) and is_equal_approx(float(rec.cm),float(witness.cm)) and int(rec.grams)==int(witness.grams) and rec.place=="tank", "same real fish length, mass, place, appearance seed across process restart")
			check(FileAccess.get_sha256(SAVE)==witness.v1_hash and FileAccess.get_sha256(v2)==witness.v2_hash,"opening does not rewrite either journal")
			check(game.tank.get_child_count()==4, "exactly one resident restored from ordinary fish record")
			print("FUJI_REOPEN record=%s, native process restarted"%JSON.stringify(rec))
		key(KEY_ENTER)
		await frames(2)
		key(KEY_T)
		await frames(2)
		check(game.screen=="tank" and game.tank.get_child_count()==4, "ordinary aquarium command shows restored fish")
	else:
		await select_fuji(game)
		roster(game,mode)
		if mode=="baseline":
			if await cast_to_bite(game,923040):
				check(game.f.index in [1,4,5,8],"real baseline cast yielded only existing Fuji species")
				key(KEY_Q)
			check(not FileAccess.file_exists(SAVE) and not FileAccess.file_exists(v2),"baseline preview/actual cast writes no save")
		elif mode=="write":
			var found:=false
			for i in 18:
				if not await cast_to_bite(game,923040+i): break
				if game.f.index==TARGET:
					found=true
					break
				key(KEY_Q)
				check(game.f.phase=="idle","ordinary Q retrieves non-target cast with no keep")
			check(found,"actual ordinary Fuji draw selects existing ID10")
			if found and await land_smelt(game):
				var pending:Dictionary=game.pending.duplicate()
				check(pending.id==TARGET and is_finite(pending.cm) and pending.cm>0 and pending.grams>0 and pending.appearance_seed>0, "real result has original ID, valid measured size and seeded appearance")
				check(FileAccess.get_sha256(SAVE)==v1_before and FileAccess.get_sha256(v2)==v2_before, "cast/reel/result do not change previous saves")
				check(not game._can_offer_catch_reward(),"extended ordinary result offers no Points receipt/reward")
				key(KEY_3)
				await frames(2)
				check(game.screen=="play" and game.pending.is_empty() and game.ext_records.size()==2, "real 3 aquarium disposition creates one v2 record")
				check(FileAccess.get_sha256(SAVE)==v1_before and FileAccess.get_sha256(v2)!=v2_before and FileAccess.get_sha256(v2+".bak")==v2_before and not FileAccess.file_exists(v2+".tmp"), "v1 and v2 prior bytes preserved through v2 append")
				check(game.tank.get_child_count()==4 and game.catch_view().size()==3, "only real target stocked alongside visible prior record history")
				check(not game._can_offer_catch_reward() and game.records.size()==1, "no receipt or Points for extended ordinary catch")
				if game.ext_records.size()==2:
					var row:Dictionary=game.ext_records[-1]
					check(row.id==TARGET and row.place=="tank" and row.appearance_seed==pending.appearance_seed and row.cm==pending.cm and row.grams==pending.grams, "actual stored record is the fish just hooked")
					var file:=FileAccess.open(WITNESS,FileAccess.WRITE)
					if file==null: check(false,"QA witness could not be written")
					else:
						file.store_string(JSON.stringify({"cm":row.cm,"grams":row.grams,"look":row.appearance_seed,"v1_hash":v1_before,"v2_hash":FileAccess.get_sha256(v2)}))
						file.close()
					print("FUJI_CAUGHT entry=%s"%JSON.stringify(row))
		else:
			check(game._points_requested and not game._game_records_allowed() and game.journal==null, "native intent-only Points guard opens no record or production wallet")
			check(not FileAccess.file_exists(SAVE) and not FileAccess.file_exists(v2), "Points isolation leaves both journal paths absent")
	game.queue_free()
	await process_frame
	await process_frame
	print("Fuji ordinary QA %s: %d checks, %d failures"%[mode,checks,fails])
	quit(0 if fails==0 else 1)
