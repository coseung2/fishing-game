extends "res://tools/CheckedTree.gd"
## CI: (?m)^AQUARIUM_FEATURE_TRIAL [1-9]\d* checks / 0 failures$
## Synthetic Godot events reach the actual game input and real fishing rules.
## No existing save data is opened. A separate browser QA uses trusted input.

const DT := 1.0/60.0
const Store := preload("res://scripts/save/ExtendedCollectionStore.gd")
const Land := preload("res://tests/Land.gd")
const GOLDEN_COUNT := 9
const SPECIES := [0,1,2,3,4,5,6,7,8,1]
var lake
var failures := 0
var checked := 0
var catch_path := ""
var decor_path := ""
var other_path := ""
var invalid_path := ""
var _only_trial_paths := false
var _expected_checks := -1

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, reason: String) -> bool:
	checked += 1
	if not ok:
		failures += 1
		push_error(reason)
	return ok

func key(code: Key, pressed := true) -> void:
	var e := InputEventKey.new()
	e.physical_keycode=code
	e.keycode=code
	e.pressed=pressed
	lake._input(e)

func mouse_at(pressed: bool, point := Vector2(640,360), which := MOUSE_BUTTON_LEFT,
		device := 0) -> void:
	var e := InputEventMouseButton.new()
	e.button_index=which
	e.pressed=pressed
	e.position=point
	e.global_position=point
	e.device=device
	lake._input(e)

func drag(point: Vector2, delta: Vector2, held := MOUSE_BUTTON_MASK_LEFT) -> void:
	var e := InputEventMouseMotion.new()
	e.position=point
	e.global_position=point
	e.relative=delta
	e.button_mask=held
	lake._input(e)

func touch(pressed: bool, point: Vector2) -> void:
	var e := InputEventScreenTouch.new()
	e.index=1
	e.position=point
	e.pressed=pressed
	lake._input(e)

func touch_drag(point: Vector2, delta: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index=1
	e.position=point
	e.relative=delta
	lake._input(e)

func tick() -> void:
	lake._physics_process(DT)
	lake.landing._process(DT)

func fresh(path: String) -> void:
	lake=(load("res://Lake.tscn") as PackedScene).instantiate()
	lake.save_path=catch_path
	lake.aquarium_save_path=path
	root.add_child(lake)
	lake.set_physics_process(false)
	lake.set_process(false)
	lake.landing.set_process(false)
	lake.f.schools.stations.clear() # Every kind anywhere: SchoolsTrial has the rest.
	check(lake.screen=="intro" and root.get_camera_3d()==lake.p.eye,"Ordinary intro/camera changed")

func aim() -> void:
	lake.f.cancel()
	lake.landing.clear_fish()
	lake.p.position=Vector3(.31,.58,27)
	lake.p.velocity=Vector3.ZERO
	lake.p.rotation.y=.43
	lake.p.eye.rotation.x=-.11
	lake.p.eye.fov=68

func to_bite(rng_seed: int) -> int:
	aim()
	lake.f.hook_size=5
	key(KEY_V)
	key(KEY_V,false)
	seed(rng_seed)
	mouse_at(true)
	if not check(lake.f.phase=="charge","Ordinary mouse no longer charges"): return -1
	for i in 51: tick() # 16 m
	mouse_at(false)
	if not check(lake.f.phase=="flight","Ordinary mouse no longer casts"): return -1
	for i in 1500:
		tick()
		if lake.f.phase=="wait" and lake.f.bail_open:
			key(KEY_V)
			key(KEY_V,false)
		if lake.f.phase=="wait" and lake.f.timer < -0.1: Land.bite_soon(lake.f)
		if lake.f.phase=="bite": return lake.f.index
	check(false,"Actual cast never reached a bite")
	return -1

func take_catch(rng_seed: int, expected: int) -> Dictionary:
	if not check(to_bite(rng_seed)==expected,"Expected actual species"): return {}
	lake.f.hook_size=12 # Set after the draw: this is about the tank, not a frayed leader.
	Land.strike_ready(lake.f)
	mouse_at(true)
	if lake.f.phase=="bite":
		mouse_at(false)
		mouse_at(true)
	if not check(lake.f.phase=="fight","Actual hook failed"): return {}
	# Use the visible tension signal instead of forcing every fish through a run.
	var easing := 0
	for i in 2700:
		if easing > 0:
			easing -= 1
			if easing == 0: mouse_at(true)
		elif lake.f.state.tension > 84.0:
			mouse_at(false)
			easing = 30
		tick()
		if lake.screen!="play" or lake.f.phase!="fight": break
	if lake.f.phase=="land": Land.finish(lake.f, lake.p, lake.w)
	if not check(lake.screen=="lift","No landed actual fish"): return {}
	var fish=lake.landing.specimen
	for i in 155:
		tick()
		if lake.screen=="result": break
	if not check(lake.screen=="result" and is_instance_valid(fish) and lake.landing.specimen==fish,"Same hooked fish must reach result"): return {}
	var caught: Dictionary=lake.pending.duplicate()
	check(caught.id==expected and caught.cm>0.0 and caught.grams>0,"Invalid real catch")
	key(KEY_3)
	if not check(lake.screen=="play" and lake.f.phase=="idle","Actual 3-to-tank didn't return"): return {}
	caught.place="tank"
	# Row 9+ is saved to the separate v2 history, the original nine to v1.
	var history: Array = lake.ext_records if Store.is_extended(int(caught.id)) else lake.records
	check(history.back()==caught,"Actual journal row changed")
	return caught

func same_catches(left: Array, right: Array) -> bool:
	if left.size()!=right.size(): return false
	for i in left.size():
		var a: Dictionary=left[i]
		var b: Dictionary=right[i]
		# JSON persistence normalizes binary representation and integral types.
		if int(a.id)!=int(b.id) or not is_equal_approx(float(a.cm),float(b.cm)) \
			or int(a.grams)!=int(b.grams) or a.place!=b.place:
			return false
	return true

func residents(rows: Array) -> void:
	var tank: Node3D=lake.tank
	check(tank.get_child(0)==lake.tank_cam and tank.get_child(1) is MeshInstance3D
		and tank.get_child(2) is OmniLight3D,"Camera/plate/light direct child contract")
	check(lake.aquarium_decor.get_parent()==tank.get_child(1),"Decor entered the resident array")
	check(not lake.p.eye.get_cull_mask_value(19) and lake.tank_cam.get_cull_mask_value(19)
		and lake.w.mirror.cull_mask==1,"Aquarium-only stage/decor layer")
	var last:=rows.slice(maxi(0,rows.size()-10))
	if not check(tank.get_child_count()==last.size()+3,"Last ten stock cap changed"): return
	for i in last.size():
		var fish= tank.get_child(i+3)
		var skin: Texture2D=fish.coating.get_shader_parameter("skin_tex")
		var species: Dictionary=lake.f.catalog[int(last[i].id)]
		var young: bool=float(last[i].cm)<species.nominal_cm*.8-.05
		var model: String=species.get("young_model",species.model) if young else species.model
		check(skin.resource_path=="res://catch/models/%s_body.webp"%model,"Stock identity changed")
		check(is_equal_approx(fish.scale.x,clampf(float(last[i].cm)/50.,.51,1.26)),"Stock scale changed")

func browse_and_edit() -> Array:
	key(KEY_T)
	check(lake.screen=="tank" and root.get_camera_3d()==lake.tank_cam and lake.pointer.mode=="idle","T did not acquire only the aquarium camera")
	check(lake.aquarium.mode==&"row" and lake.tank_cam.position.z>6.0,"T did not open on the row of tanks")
	# Enter looks closer; the examining camera then starts from the old showcase.
	key(KEY_ENTER)
	lake.aquarium.settle()
	var home: Transform3D=lake.tank_cam.transform
	check(home==Transform3D(Basis.IDENTITY,Vector3(0,0,3.6)) and is_equal_approx(lake.tank_cam.fov,48.),"Original showcase in the close view")
	key(KEY_W)
	lake.aquarium_nav._process(.15)
	check(lake.tank_cam.position.z<3.59,"W did not move the tank camera")
	lake._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	var after_focus: Transform3D=lake.tank_cam.transform
	lake.aquarium_nav._process(.20)
	check(after_focus.is_equal_approx(lake.tank_cam.transform),"Blur left a held camera motion")
	key(KEY_W,false)
	key(KEY_R)
	check(home.is_equal_approx(lake.tank_cam.transform),"R did not restore the showcase")

	var exit_button: Button=lake.ui.find_child("AquariumReturn",true,false)
	var start:=Vector2(642,411)
	var finish:Vector2=exit_button.get_global_rect().get_center()
	mouse_at(true,start)
	drag(finish,finish-start)
	mouse_at(false,finish)
	check(lake.screen=="tank" and not home.is_equal_approx(lake.tank_cam.transform),"World drag across Return became an exit")
	check(lake.f.phase=="idle" and not lake.pointer.down,"Tank drag armed a cast")

	key(KEY_R)
	touch(true,start)
	touch_drag(start+Vector2(-86,40),Vector2(-86,40))
	touch(false,start+Vector2(-86,40))
	mouse_at(true,start,MOUSE_BUTTON_LEFT,InputEvent.DEVICE_ID_EMULATION)
	mouse_at(false,start,MOUSE_BUTTON_LEFT,InputEvent.DEVICE_ID_EMULATION)
	check(lake.screen=="tank" and not home.is_equal_approx(lake.tank_cam.transform),"Touch failed to move camera or leaked from its mode")
	check(lake.f.phase=="idle" and lake.aquarium_decor.snapshot().is_empty(),"Touch / emulated pair changed the lake or decorations")

	key(KEY_R)
	key(KEY_E)
	lake.aquarium.settle()
	check(lake.aquarium_decor.is_editing(),"E did not open editing")
	var pre_click:Transform3D=lake.tank_cam.transform
	mouse_at(true,Vector2(650,656))
	drag(Vector2(768,648),Vector2(118,-8))
	mouse_at(false,Vector2(768,648))
	check(pre_click.is_equal_approx(lake.tank_cam.transform) and lake.aquarium_decor.snapshot().is_empty(),"Editor LMB rotated camera or saved on hover")
	key(KEY_ESCAPE)
	check(lake.screen=="tank" and not lake.aquarium_decor.is_editing(),"Escape must close editing first")
	key(KEY_E)
	key(KEY_3)
	key(KEY_LEFT)
	key(KEY_LEFT)
	key(KEY_UP)
	key(KEY_R)
	key(KEY_ENTER)
	var wood: Array=lake.aquarium_decor.snapshot()
	if not check(wood.size()==1 and wood[0].kind=="wood" and wood[0].x==-2 and wood[0].z==-1
		and wood[0].turn==1,"Keyboard placement / rotation didn't commit exact grid position"): return []

	# Pick with keyboard, move and turn. The actor ID must remain unchanged.
	key(KEY_G)
	key(KEY_ENTER)
	key(KEY_RIGHT)
	key(KEY_R)
	key(KEY_ENTER)
	var moved: Array=lake.aquarium_decor.snapshot()
	check(moved.size()==1 and moved[0].id==wood[0].id and moved[0].x==-1 and moved[0].turn==2,"Move did not retain ID and commit turn")
	key(KEY_2)
	key(KEY_RIGHT)
	key(KEY_ENTER)
	key(KEY_1)
	key(KEY_RIGHT)
	key(KEY_RIGHT)
	key(KEY_ENTER)
	var all_kinds: Array=lake.aquarium_decor.snapshot()
	check(all_kinds.size()==3 and all_kinds.map(func(row):return row.kind)==["wood","stone","plant"],"Catalog kinds did not all place")
	key(KEY_X)
	key(KEY_ENTER)
	key(KEY_ENTER)
	check(lake.aquarium_decor.snapshot().size()==2,"Selected plant was not removed")
	key(KEY_1)
	key(KEY_ENTER)
	var final: Array=lake.aquarium_decor.snapshot()
	check(final.size()==3 and final[2].kind=="plant" and final[2].id==4,"Re-added plant reused an old identity")
	check(FileAccess.file_exists(decor_path),"No real separate decorator journal")
	key(KEY_ESCAPE)
	check(lake.screen=="tank","Single Escape skipped the edit close")
	key(KEY_ESCAPE)
	check(lake.screen=="tank" and lake.aquarium.mode==&"row","Escape from the close view did not return to the tanks")
	key(KEY_ESCAPE)
	check(lake.screen=="play" and root.get_camera_3d()==lake.p.eye and lake.f.phase=="idle" and not lake.pointer.down,"Aquarium exit goes back to the water without casting")
	key(KEY_ENTER)
	check(lake.screen=="play" and lake.f.phase=="idle" and not lake.pointer.down,"Separate deliberate Enter didn't resume cleanly")
	return final

func species_plan(catalog_size: int) -> Array:
	if catalog_size == GOLDEN_COUNT:
		return SPECIES
	var plan: Array = []
	for id in range(catalog_size):
		plan.append(id)
	return plan

func new_species_caught(id: int, seeds: Dictionary, rows: Array, plan: Array) -> bool:
	var species: Variant = lake.f.catalog[id] if id >= 0 and id < lake.f.catalog.size() else null
	if not (species is Dictionary):
		return false
	var name: Variant = species.get("name")
	var nominal: Variant = species.get("nominal_cm")
	var density: Variant = species.get("grams_per_cm3")
	var baits: Variant = species.get("baits")
	var baits_ok: bool = baits is Array and not baits.is_empty()
	if baits_ok:
		var unique := {}
		for bait in baits:
			if not (bait is String) or not (String(bait) in ["worm","shrimp","minnow","lure"]) or unique.has(bait):
				baits_ok = false
				break
			unique[bait] = true
	var caught := false
	for row: Dictionary in rows:
		if int(row.get("id", -1)) == id:
			caught = true
			break
	var sid_ok: bool = typeof(species.get("species_id")) == TYPE_STRING and String(species.species_id) != ""
	if sid_ok:
		var matches := 0
		for j in range(lake.f.catalog.size()):
			var other: Variant = lake.f.catalog[j]
			if other is Dictionary and typeof(other.get("species_id")) == TYPE_STRING \
				and String(other.species_id) == String(species.species_id):
				matches += 1
		if matches != 1:
			sid_ok = false
	return seeds.has(id) and plan.has(id) and caught and baits_ok and sid_ok \
		and typeof(name) == TYPE_STRING and String(name) != "" \
		and nominal is float and is_finite(nominal) and nominal > 0.0 and nominal == floorf(nominal) \
		and density is float and is_finite(density) and density > 0.0

func run() -> void:
	root.size=Vector2i(1280,720)
	var nonce: String="%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	catch_path="user://aquarium-feature-catches-%s.json"%nonce
	decor_path="user://aquarium-feature-layout-%s.json"%nonce
	other_path="user://aquarium-feature-profile-b-%s.json"%nonce
	invalid_path="user://aquarium-feature-invalid-%s.json"%nonce
	for path in [catch_path,decor_path,other_path,invalid_path,Store.path_for(catch_path)]:
		for suffix in ["",".tmp",".bak",".recovery",".corrupt"]:
			if not check(not FileAccess.file_exists(path+suffix),"Refusing to read an existing save"): finish();return
	_only_trial_paths=true
	fresh(decor_path)
	key(KEY_ENTER)
	# The reservoir lists its own rows first; rows past them belong to other
	# places and never bite here, so only the reservoir's rows are cast for.
	var place: Array = lake.f.species_weights
	var catalog_size: int = lake.f.catalog.size() if place.is_empty() else mini(place.size(), lake.f.catalog.size())
	var extra: int = maxi(0, catalog_size - GOLDEN_COUNT)
	var plan: Array = species_plan(catalog_size)
	var rows: Array=[]
	var seeds: Dictionary={}
	var probe_calls := 0
	var seed_limit: int = maxi(240, 80 * catalog_size)
	for n in range(1,seed_limit):
		probe_calls+=1
		var id:=to_bite(n)
		if id>=0 and not seeds.has(id): seeds[id]=n
		if seeds.size()==catalog_size: break
	if not check(seeds.size()==catalog_size,"Real cast seeds didn't cover all existing IDs"): finish();return
	var first:=take_catch(seeds[4],4)
	if first.is_empty(): finish();return
	rows.append(first)
	for id: int in plan:
		var caught:=take_catch(seeds[id],id)
		if caught.is_empty(): finish();return
		rows.append(caught)
	for id in range(GOLDEN_COUNT, catalog_size):
		check(new_species_caught(id,seeds,rows,plan),"New species %d is catalogued and actually caught" % id)
	var catch_sha:=FileAccess.get_sha256(catch_path)
	var extended_sha:=FileAccess.get_sha256(Store.path_for(catch_path))
	residents(rows)
	var decorated:=browse_and_edit()
	var decor_sha:=FileAccess.get_sha256(decor_path)
	check(FileAccess.get_sha256(catch_path)==catch_sha,"Decor editing touched the original catch journal bytes")
	lake.free()
	fresh(decor_path)
	key(KEY_ENTER)
	key(KEY_T)
	residents(rows)
	check(lake.aquarium_decor.snapshot()==decorated and FileAccess.get_sha256(decor_path)==decor_sha,
		"An exact new aquarium lost persistent positions/turns/IDs")
	check(same_catches(lake.catch_view(),rows) and FileAccess.get_sha256(catch_path)==catch_sha
		and FileAccess.get_sha256(Store.path_for(catch_path))==extended_sha,"Old journal changed on restart")
	lake.free()
	fresh(other_path)
	key(KEY_ENTER)
	key(KEY_T)
	check(lake.aquarium_decor.snapshot().is_empty() and not FileAccess.file_exists(other_path),
		"Another profile saw placements or was written on opener")
	residents(rows)
	lake.free()

	var invalid:=FileAccess.open(invalid_path,FileAccess.WRITE)
	invalid.store_string('{"version":1,"next_id":2,"items":[{"id":1,"kind":"wood","x":99,"z":0,"turn":0}]}')
	invalid.close()
	var invalid_sha:=FileAccess.get_sha256(invalid_path)
	fresh(invalid_path)
	key(KEY_ENTER)
	key(KEY_T)
	key(KEY_E)
	key(KEY_ENTER)
	check(lake.aquarium_decor.snapshot().is_empty() and not lake.aquarium_decor.status_text().is_empty()
		and FileAccess.get_sha256(invalid_path)==invalid_sha,"Corrupt profile was consumed or overwritten")
	check(same_catches(lake.catch_view(),rows) and FileAccess.get_sha256(catch_path)==catch_sha
		and FileAccess.get_sha256(Store.path_for(catch_path))==extended_sha,"Corrupt decor affected prior catches")
	var last_size: int = mini(10, rows.size())
	_expected_checks = 71 + 6 * last_size + 9 * rows.size() + 2 * probe_calls + extra
	print("AQUARIUM_FEATURE_STATE ",JSON.stringify({"actual_catches":rows.size(),"retained_residents":last_size,
		"last_catch":rows.back(),"exact_layout":decorated,"catch_sha256":catch_sha,"layout_sha256":decor_sha,
		"invalid_preserved_sha256":invalid_sha,"synthetic_godot_events":true}))
	finish()

func finish() -> void:
	if is_instance_valid(lake):
		lake.free()
	if _only_trial_paths:
		for path in [catch_path,decor_path,other_path,invalid_path,Store.path_for(catch_path)]:
			for suffix in ["",".tmp",".bak",".recovery",".corrupt"]:
				if FileAccess.file_exists(path+suffix):
					DirAccess.remove_absolute(path+suffix)
	if _expected_checks >= 0 and checked != _expected_checks:
		failures += 1
		push_error("AQUARIUM_FEATURE_TRIAL check contract: %d != %d" % [checked, _expected_checks])
	print("AQUARIUM_FEATURE_TRIAL ",checked," checks / ",failures," failures")
	quit(0 if failures==0 else 1)
