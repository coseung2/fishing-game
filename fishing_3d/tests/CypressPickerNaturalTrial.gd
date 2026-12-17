extends SceneTree
## CI: (?m)^MAP81_CYPRESS_GATE: natural picker, save, return and RNG gates passed$
## Detached exact #81 QA only. Runs only in the existing fresh CI HOME or a
## specifically opted-in fresh local fixture. Makes one synthetic journal append.
const LAKE := preload("res://Lake.tscn")
const JOURNAL := preload("res://scripts/save/CatchJournal.gd")
const SIZE := preload("res://scripts/data/SizeClass.gd")
const STOCK := "sanbit_reservoir"
const BAYOU := "cypress_bayou"
const CAST_SEED := 309
const RNG_OUT := 911762
const RNG_BACK := 521873
const ORIGINAL := '[{"id":4,"cm":31.2,"grams":473,"place":"tank"}]\n'
const WEIGHTS := [0,2,3,0,0,0,0,0,4]
# Original catalogue worm affinity: 1 and 8 get a second ticket per share.
const BAYOU_WORM := [1,1,1,1,2,2,2,8,8,8,8,8,8,8,8]
var game
var owned_profile := ""
var journal_path := ""
var legacy_row: Dictionary={}
var journal_identity := 0
var home_world := 0
var bayou_world := 0
var boot_rng: PackedInt64Array
var out_rng: Dictionary={}
var back_rng: Dictionary={}
var casts := 0
var line_frames := 0
var loops := 0
var held_left := false
var fault := ""
var committed: Dictionary={}
var committed_sha := ""
var observed_depth := 0.0

func _initialize() -> void:
	_run.call_deferred()

func _need(ok: bool, why: String) -> bool:
	if not ok and fault.is_empty():
		fault=why
		if is_instance_valid(game):
			printerr("MAP81_FAIL: ",why,"; observed map=",game.map_id," screen=",game.screen,
				" phase=",game.f.phase," position=",game.p.position," id=",game.f.index," timer=",game.f.timer,
				" depth=",game.f.cast_depth_m," casts=",casts," line_frames=",line_frames)
		else:
			printerr("MAP81_FAIL: ",why)
	return fault.is_empty()

func _key(code: Key, down: bool, polled := false) -> void:
	var e := InputEventKey.new()
	e.keycode=code
	e.physical_keycode=code
	e.pressed=down
	if polled:
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		_need(Input.is_physical_key_pressed(code)==down,"Walker physical input was not delivered")
	else:
		root.push_input(e,true)

func _tap(code: Key) -> void:
	_key(code,true)
	_key(code,false)

func _left(down: bool, at := Vector2(-1.0,-1.0)) -> void:
	var e := InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_LEFT
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
	e.pressed=down
	e.position=at if at.x>=0.0 else Vector2(root.get_visible_rect().size)*0.5
	e.global_position=e.position
	held_left=down
	root.push_input(e,true)

func _frames(count: int) -> void:
	for _i in count:
		await physics_frame

func _phase(screen: String, phase: String, limit: int, observe := false) -> bool:
	for _i in limit:
		await physics_frame
		if game.screen==screen and game.f.phase==phase:
			return _need(true,"")
		if observe and game.screen=="play":
			if not _need(game.f.phase=="fight","live fight ended without a natural lift"):
				return false
			if not _line():
				return false
	return _need(false,"timeout "+screen+"/"+phase)

func _line() -> bool:
	var ray: MeshInstance3D=game.gear.line
	var fish: Node3D=game.landing.specimen
	if not _need(is_instance_valid(fish) and fish.visible and ray.visible and ray.mesh is CylinderMesh,
		"no live specimen or visible line"):
		return false
	var tube: CylinderMesh=ray.mesh
	var tip: Vector3=game.gear.tip.global_position
	var jaw: Vector3=fish.to_global(Vector3(0.47,0.0,0.0))
	var axis := ray.global_basis.y*tube.height*0.5
	var at := fish.global_position
	line_frames+=1
	return _need((ray.global_position+axis).distance_to(tip)<0.0001
		and (ray.global_position-axis).distance_to(jaw)<0.0001
		and absf(game.f.span_m-tip.distance_to(jaw))<0.0001
		and game.w.height(at.x,at.z)<at.y-0.04,"actual hooked endpoints or fish-center bed clearance")

func _stock_cast() -> bool:
	_tap(KEY_R)
	await _frames(39)
	var before: Vector3=game.p.position
	_key(KEY_W,true,true)
	await _frames(238)
	_key(KEY_W,false,true)
	await _frames(18)
	if not _need(absf(before.z-36.0)<0.01 and game.p.is_on_floor()
		and absf(game.p.position.z-23.7033)<0.06 and absf(game.p.position.x)<0.02,
		"original grounded stock walk to the dock is not unchanged"):
		return false
	if not (await _cast(4,3.329294)):
		return false
	_tap(KEY_Q)
	await _frames(2)
	return _need(game.f.phase=="idle" and not game.pointer.down and game.pending.is_empty(),"stock cast cancel left state armed")

func _cast(expected: int, wait_length: float) -> bool:
	seed(CAST_SEED) # Replay seed only. Actual input/state machine selects fish.
	_left(true)
	await _frames(18)
	if not _need(game.f.phase=="charge" and is_equal_approx(game.f.timer,0.30),
		"left mouse did not hold a real 18-tick charge"):
		return false
	_left(false)
	var splash: Vector3=game.f.target
	if not _need(game.f.phase=="flight" and game.f.cast_depth_m>0.12
		and not game.w.cast_blocked(splash),"line did not actually launch to open water"):
		return false
	casts+=1
	if not (await _phase("play","wait",45)):
		return false
	return _need(game.f.index==expected and absf(game.f.timer+wait_length)<0.001
		and Vector2(game.f.bob.x,game.f.bob.z).distance_to(Vector2(splash.x,splash.z))<0.001,
		"natural roll/wait or actual touchdown did not match the chosen place")

func _rng4() -> PackedInt64Array:
	return PackedInt64Array([randi(),randi(),randi(),randi()])

func _picker_button(forward: bool) -> bool:
	var button: Button=game.picker.next if forward else game.picker.back
	if not _need(game.picker.is_visible_in_tree() and button.is_visible_in_tree() and not button.disabled,
		"real picker button is not available"):
		return false
	var rect := button.get_global_rect()
	var point := rect.get_center()
	if not _need(rect.size.x>=32.0 and rect.size.y>=32.0 and game.picker.get_global_rect().has_point(point)
		and root.get_visible_rect().has_point(point),"picker hit rectangle is off its real Control"):
		return false
	var mouse := InputEventMouseMotion.new()
	mouse.position=point
	mouse.global_position=point
	root.push_input(mouse,true)
	_left(true,point)
	_left(false,point)
	return _need(game.screen=="pause" and game.picker.visible and not game.pointer.down,
		"picker click started or consumed a fishing gesture")

func _travel_input(destination: String, forward: bool, last_hop: String, first_hop: String, probe: int) -> Dictionary:
	_tap(KEY_ESCAPE)
	await _frames(5)
	if not _need(game.screen=="pause" and not game.audible and game.picker.visible,"ordinary Esc did not show the picker"):
		return {}
	var old_place: String=game.map_id
	var old_world: int=game.w.get_instance_id()
	seed(probe)
	var unchanged := _rng4()
	seed(probe)
	if not _picker_button(forward):
		return {}
	if not _need(game.picker.chosen()==first_hop and game.map_id==old_place
		and game.w.get_instance_id()==old_world,"actual picker click didn't select the first target before committing"):
		return {}
	var arrow: Key=KEY_RIGHT if forward else KEY_LEFT
	_tap(arrow)
	if not _need(game.picker.chosen()=="solgae_bend" and game.map_id==old_place
		and game.w.get_instance_id()==old_world,"ordinary arrow did not preview Solgae without an intermediate build"):
		return {}
	_tap(arrow)
	if not _need(game.picker.chosen()==last_hop,"second real arrow did not advance the visible picker"):
		return {}
	_tap(arrow)
	if not _need(game.picker.chosen()==destination and game.map_id==old_place
		and game.w.get_instance_id()==old_world,"final picker selection unexpectedly built an intermediate world"):
		return {}
	var expected_title := "사이프러스 호수" if destination==BAYOU else "산빛 저수지"
	if not _need(game.picker.place_name.text.begins_with(expected_title),"picker did not render the selected label state"):
		return {}
	_tap(KEY_ENTER)
	# The actual keyboard handler commits the pending choice synchronously,
	# so this witness is before physics, ambience or a fishing input can draw.
	var observed := _rng4()
	if not _need(game.map_id==destination and game.w.place_id==destination and game.w.get_instance_id()!=old_world
		and game.screen=="play" and game.f.phase=="idle" and not game.picker.visible and not game.pointer.down
		and game.gear.world==game.w and game.pending.is_empty(),"real Enter did not commit the selected world/gear cleanly"):
		return {}
	loops+=1
	return {"expected":unchanged,"observed":observed,"preserved":observed==unchanged}

func _cypress_catch() -> bool:
	if not _need(game.w.get_script().resource_path=="res://maps/CypressBayou.gd"
		and game.f.species_weights==WEIGHTS and game.w.water!=null
		and game.audio.stream.resource_path=="res://maps/audio/bayou.ogg"
		and game.shore_audio.stream.resource_path=="res://maps/audio/lapping.ogg"
		and game.journal.get_instance_id()==journal_identity and game.records.size()==1
		and FileAccess.get_file_as_string(journal_path)==ORIGINAL,
		"wrong world, local source media, or surprise save on arrival"):
		return false
	await _frames(40)
	var spawn: Vector3=game.p.position
	if not _need(game.p.is_on_floor() and absf(spawn.x-0.4)<0.02 and absf(spawn.z+1.6)<0.02,
		"Cypress actor did not settle on the actual starting dock"):
		return false
	_key(KEY_W,true,true)
	await _frames(19)
	_key(KEY_W,false,true)
	await _frames(18)
	var at: Vector3=game.p.position
	if not _need(game.p.is_on_floor() and spawn.z-at.z>0.63 and at.z> -2.90 and at.z< -2.21
		and absf(at.x)<0.63 and at.y>0.85 and at.y<0.95,
		"no real grounded approach to the usable end of the Cypress deck"):
		return false
	seed(CAST_SEED)
	var delay := randf_range(2.6,5.5)
	var spawn_pool: Array=BAYOU_WORM.duplicate()
	var expected: int=int(spawn_pool.pick_random())
	if not (await _cast(expected,delay)):
		return false
	observed_depth=game.f.cast_depth_m
	if not _need(expected in [1,2,8] and observed_depth>0.12,"unforced Cypress species not in its declared pool"):
		return false
	if not (await _phase("play","bite",345)):
		return false
	await _frames(6)
	_left(true)
	await _frames(3)
	var length: float=game.f.hooked_cm
	if not _need(game.f.phase=="fight" and game.f.held and game.f.tech.winding
		and length>=SIZE.length_for(expected,0.0)-0.01 and length<=SIZE.length_for(expected,1.0)+0.01,
		"actual hook/line failed or did not create a production-size fish"):
		return false
	if not (await _phase("lift","idle",2400,true)):
		return false
	_left(false)
	if not _need(game.f.state.result=="caught" and game.pending.get("id")==expected and line_frames>=50,
		"Cypress natural fish was not actually reeled into the lift"):
		return false
	if not (await _phase("result","idle",210)):
		return false
	committed=game.pending.duplicate(true)
	if not _need(game.card.visible and not game.picker.visible and not committed.is_empty()
		and absf(float(committed.cm)-snappedf(length,0.1))<0.001 and int(committed.grams)>0
		and int(committed.get("appearance_seed",0))>0,"actual result lost the naturally sized/recovered fish"):
		return false
	_tap(KEY_LEFT)
	_tap(KEY_ESCAPE)
	if not _need(game.screen=="result" and game.map_id==BAYOU and not game.picker.visible
		and game._travel_to.is_empty() and game.pending==committed
		and FileAccess.get_file_as_string(journal_path)==ORIGINAL,"ordinary travel control leaked into an undecided result"):
		return false
	committed["place"]="tank"
	_tap(KEY_3)
	await _frames(3)
	if not _need(game.screen=="play" and not game.picker.visible and game.pending.is_empty()
		and game.map_id==BAYOU and game.journal.get_instance_id()==journal_identity
		and game.records.size()==2 and game.tank.get_child_count()==5,"one real decision did not store one real fish"):
		return false
	return _check_committed()

func _check_committed() -> bool:
	var rows: Variant=JSON.parse_string(FileAccess.get_file_as_string(journal_path))
	if not _need(rows is Array and rows.size()==2 and rows[0]==legacy_row and rows[1] is Dictionary,
		"legacy prefix changed or the new fish is not the sole appended row"):
		return false
	var row: Dictionary=rows[1]
	var names: Array=row.keys()
	names.sort()
	if not _need(names==["appearance_seed","cm","grams","id","place"]
		and int(row.id)==int(committed.id) and int(row.grams)==int(committed.grams)
		and is_equal_approx(float(row.cm),float(committed.cm))
		and int(row.appearance_seed)==int(committed.appearance_seed) and row.place=="tank"
		and FileAccess.get_file_as_string(journal_path+".bak")==ORIGINAL
		and not FileAccess.file_exists(journal_path+".tmp"),
		"incorrect stored/labeled row, extra map field, or altered actual legacy backup"):
		return false
	var fresh := JOURNAL.new(journal_path,9)
	var saved_sha := FileAccess.get_sha256(journal_path)
	if not _need(fresh.records==rows and saved_sha.length()==64
		and (committed_sha.is_empty() or saved_sha==committed_sha),
		"independent reader disagrees with exact saved rows or travel rewrote journal"):
		return false
	committed_sha=saved_sha
	return true

func _course() -> bool:
	print("MAP81_PHASE stock")
	if not _need(game.map_id==STOCK and game.screen=="intro" and game.picker.visible
		and game.picker.chosen()==STOCK and game.w.get_script().resource_path=="res://Reservoir.gd"
		and game.f.species_weights.is_empty() and game.f.catalog.size()==9
		and game.journal!=null and game.records.size()==1 and game.records[0]==legacy_row
		and game._shop_wallet==null and not game._points_requested,"wrong initial stock/world/profile contract"):
		return false
	boot_rng=_rng4()
	journal_identity=game.journal.get_instance_id()
	home_world=game.w.get_instance_id()
	_tap(KEY_ENTER)
	if not (await _stock_cast()):
		return false
	print("MAP81_PHASE cypress")
	out_rng=await _travel_input(BAYOU,true,"estuary_breakwater","mist_valley",RNG_OUT)
	if out_rng.is_empty():
		return false
	bayou_world=game.w.get_instance_id()
	if not (await _cypress_catch()):
		return false
	print("MAP81_PHASE return")
	back_rng=await _travel_input(STOCK,false,"mist_valley","estuary_breakwater",RNG_BACK)
	if back_rng.is_empty():
		return false
	if not _need(game.w.get_script().resource_path=="res://Reservoir.gd" and game.f.species_weights.is_empty()
		and game.w.get_instance_id()!=home_world and game.w.get_instance_id()!=bayou_world
		and game.p.position.distance_to(Vector3(0.31,0.62,27.0))<0.001
		and absf(game.p.rotation.y-0.43)<0.001
		and game.audio.stream.resource_path=="res://birds.mp3" and game.journal.get_instance_id()==journal_identity
		and game.records.size()==2 and game.tank.get_child_count()==5,
		"stock return did not restore original spawn/weights/audio with the same legacy collection"):
		return false
	if not (await _stock_cast()):
		return false
	return _check_committed()

func _app_data_stamps(base: String) -> Dictionary:
	# Fresh isolated profile only. Engine log bytes can change, but their
	# directory entries and all top-level app records must stay unchanged.
	if not DirAccess.dir_exists_absolute(base):
		return {"exists":false}
	var folder := DirAccess.open(base)
	if folder==null:
		return {}
	folder.include_hidden=true
	var entries: Dictionary={}
	for name: String in folder.get_files():
		var p := base.path_join(name)
		if folder.is_link(p) or FileAccess.get_size(p)>16777216:
			return {}
		var digest := FileAccess.get_sha256(p)
		if digest.length()!=64:
			return {}
		entries[name]=digest
	return {"exists":true,"files":entries,"dirs":folder.get_directories()}

func _run() -> void:
	var home := OS.get_environment("HOME")
	var xdg := OS.get_environment("XDG_DATA_HOME")
	var app := OS.get_user_data_dir()
	var args := OS.get_cmdline_user_args()
	var manual := home.get_file().begins_with("fishing-map81-") and args==PackedStringArray(["--fresh-cypress-qa"])
	var ci := home.get_file().begins_with("fishing-gate-") and args.is_empty()
	if (DisplayServer.get_name()!="headless" or not OS.has_feature("linux")
		or Engine.get_version_info().hex!=0x040601 or not str(Engine.get_version_info().hash).begins_with("14d19694e")
		or Engine.physics_ticks_per_second!=60 or not home.is_absolute_path() or xdg!=home.path_join("data")
		or not app.begins_with(xdg+"/") or not (manual or ci)
		or ProjectSettings.globalize_path("res://project.godot")!=home.path_join("fishing_3d/project.godot")):
		printerr("MAP81_FAIL: exact Linux 4.6.1 and fresh gate CI or opted-in disposable HOME required")
		quit(2)
		return
	var app_before := _app_data_stamps(app)
	if app_before.is_empty():
		quit(2)
		return
	var name := "owned-cypress-"+Crypto.new().generate_random_bytes(12).hex_encode()
	owned_profile=home.path_join(name)
	if DirAccess.make_dir_absolute(owned_profile)!=OK:
		quit(2)
		return
	journal_path=owned_profile.path_join("journal.json")
	var initial := FileAccess.open(journal_path,FileAccess.WRITE)
	if initial==null:
		quit(2)
		return
	initial.store_string(ORIGINAL)
	initial.close()
	var original_rows: Array=JSON.parse_string(ORIGINAL)
	legacy_row=original_rows[0]
	game=LAKE.instantiate()
	game.save_path=journal_path
	game.aquarium_save_path=owned_profile.path_join("decor.json")
	# Scratch destination only; do not authorize an owner/paid loadout.
	game._shop_profile_dir=owned_profile
	root.add_child(game)
	var passed: bool=await _course()
	_key(KEY_W,false,true)
	if held_left:
		_tap(KEY_Q)
		_left(false)
	game.free()
	game=null
	passed=_need(_app_data_stamps(app)==app_before,"canonical app data changed") and passed
	passed=_need(casts==3 and loops==2
		and DirAccess.get_files_at(owned_profile)==PackedStringArray(["journal.json","journal.json.bak"])
		and DirAccess.get_directories_at(owned_profile).is_empty(),"expected only staged primary/backup in new fixture") and passed
	if not passed:
		quit(1)
		return
	print("MAP81_CYPRESS_ROUTE: three casts, natural fish ",committed.id," ",committed.cm,
		"cm ",committed.grams,"g; one isolated journal append and picker round trip; launch depth ",observed_depth,
		"m; verified line frames ",line_frames)
	print("MAP81_SHARED_RNG out_expected=",out_rng.expected," out_actual=",out_rng.observed,
		" return_expected=",back_rng.expected," return_actual=",back_rng.observed,
		" stock_boot=",boot_rng," matches_stock_boot=",back_rng.observed==boot_rng)
	if not out_rng.preserved or not back_rng.preserved:
		printerr("MAP81_RNG_HOLD: a real muted map switch changed the shared fishing RNG")
		quit(3)
		return
	print("MAP81_CYPRESS_GATE: natural picker, save, return and RNG gates passed")
	quit(0)
