extends "res://tools/CheckedTree.gd"
## Not in the gate, and out of date: it expects free shrimp on B, from before
## bait was bought (Purse, 2026-12-23). PurseTrial covers the ordinary game.
## Real Lake/Angling routes in disposable profiles. Owner callbacks here
## are test evidence, not an authorization available to any exported build.
const Catalog = preload("res://scripts/shop/ShopCatalog.gd")
const Admission = preload("res://scripts/shop/ShopWalletAdmission.gd")
const Wallet = preload("res://scripts/shop/ShopWallet.gd")
const Journal = preload("res://scripts/save/CatchJournal.gd")

class ExpiringProof extends Node:
	func owner() -> bool:
		return true

var checks := 0
var failures := 0
var suffix := ""


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("LEGACY_BAIT_FAIL ",detail)


func key(code: Key, echo := false) -> void:
	for down in [true,false]:
		var e := InputEventKey.new()
		e.keycode=code
		e.physical_keycode=code
		e.pressed=down
		e.echo=echo and down
		root.push_input(e,true)


func mouse(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position=Vector2(400,300)
	event.global_position=event.position
	event.button_index=MOUSE_BUTTON_LEFT
	event.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed=down
	root.push_input(event,true)


func fingerprints(dir: String) -> Dictionary:
	var out := {}
	for name in ["catches.json",Wallet.FILE_A,Wallet.FILE_B,Admission.MARKER]:
		var path := dir.path_join(name)
		out[name]=FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""
	return out


func line_only(profile: String) -> bool:
	var admitted := Admission.new(profile,true).establish()
	if not admitted.get("can_write",false):
		return false
	var wallet: Wallet = admitted["wallet"]
	var journal := Journal.new(profile.path_join("catches.json"),5)
	for i in range(1,4):
		var id := "%032x" % i
		var record := {"id":1,"cm":44.0,"grams":722,"place":"bag","receipt_id":id}
		if journal.append(record)!=OK or wallet.grant_receipt(id,"bag")["credited"]!=8:
			return false
	return wallet.buy(Catalog.REINFORCED_LINE,"%032x"%90)["status"]==Wallet.OK_STATUS


func run_case(mode: String) -> void:
	var profile := "user://legacy-bait-"+suffix+"-"+mode
	check(DirAccess.make_dir_absolute(profile)==OK, "private directory "+mode)
	if mode=="line_only" or mode=="damaged":
		check(line_only(profile), "isolated line-only catch/receipt seed "+mode)
		if mode=="damaged":
			check(DirAccess.remove_absolute(profile.path_join(Wallet.FILE_A))==OK, "isolated deliberate damaged slot")
	var lake: Node = (load("res://Lake.tscn") as PackedScene).instantiate()
	lake.set("save_path",profile.path_join("catches.json"))
	lake.set("aquarium_save_path",profile.path_join("decorations.json"))
	match mode:
		"missing":
			check(not lake.configure_shop_profile(Callable(),profile),"invalid callback did not acquire ownership")
		"denied":
			check(lake.configure_shop_profile(func() -> bool: return false,profile),"register protected intent before negative proof")
		"expired":
			var proof := ExpiringProof.new()
			check(lake.configure_shop_profile(proof.owner,profile),"register live callback before target expires")
			proof.free()
		"line_only","damaged":
			check(lake.configure_shop_profile(func() -> bool: return true,profile),"fault or line fixture intent")
	root.add_child(lake)
	lake.set_physics_process(false)
	lake.set_process(false)
	await process_frame
	if mode=="line_only":
		lake._step_shop_recovery()
	check(lake._shop_ready()==(mode=="line_only"),"no inadvertent pending admission "+mode)
	var before := fingerprints(profile)
	key(KEY_ENTER)
	key(KEY_R)
	lake.p.force_update_transform()
	lake.p.eye.force_update_transform()
	var ordinary := mode=="ordinary"
	check(lake.get("_protected_tackle_requested")!=ordinary,"wrong immutable intent "+mode)
	if ordinary:
		check(not lake.configure_shop_profile(Callable(),profile) and not lake.get("_protected_tackle_requested"),
			"late profile call modified ordinary play")
	key(KEY_B)
	var expected := 1 if ordinary else 0
	check(lake.f.bait==expected and ("새우 미끼" in lake.message.text)==ordinary,"wrong idle B/active bait label "+mode)
	if ordinary:
		for i in 4: key(KEY_B)
		check(lake.f.bait==0 and "지렁이 미끼" in lake.message.text,"deliberate B must come round to the free worm")
		key(KEY_B)
	key(KEY_B,true)
	check(lake.f.bait==expected,"held B changed bait "+mode)
	# Even a stale raw bait value cannot bypass protected accepted-cast admission.
	if not ordinary:
		lake.f.bait=1
	key(KEY_V)
	mouse(true)
	check(lake.f.phase=="charge","actual game down didn't charge "+mode)
	key(KEY_B)
	check(lake.f.bait==1,"non-idle B changed bait "+mode)
	lake.f.tick(.45,lake.p)
	mouse(false)
	check(lake.f.phase=="flight", "accepted real dock cast "+mode)
	# The same draw the game makes: wait time, then the bait's species pool.
	seed(1)
	randf_range(2.6,5.5)
	var want_id: int = lake.f._species_pool("shrimp" if ordinary else "worm").pick_random()
	seed(1)
	lake.f.tick(lake.f.FLIGHT_S,lake.p)
	var strength := Catalog.REINFORCED_STRENGTH if mode=="line_only" else Catalog.STARTER_STRENGTH
	check(lake.f.phase=="wait" and lake.f.index==want_id and lake.f.get("_managed_cast") != ordinary,
		"legacy/managed path produced the wrong seeded species "+mode)
	var steering: Dictionary=lake.f.get("_cast_loadout")
	check(steering["line_strength"]==strength and steering["bait"]==Catalog.WORM,
		"wrong independently protected line/bait fallback "+mode)
	check(before==fingerprints(profile),"ordinary or line-only cast mutated a wallet, marker or journal "+mode)

	if ordinary:
		lake.f.cancel()
		lake.p.position=Vector3(3.5,.66,42.0)
		lake.p.rotation.y=-PI*.5
		lake.p.eye.rotation.x=-.10
		for _step in 20:
			await physics_frame
			lake.p.step(1.0/60.0,true)
		key(KEY_E)
		var ui: Node=lake.station_shop
		check(lake.screen=="shop" and ui.get("_summary").text=="무료 새우 미끼 (기본 낚싯줄)",
			"actual counter did not show the active ordinary shrimp")
		check(lake.ui.find_child("BuyShrimp",true,false).disabled and before==fingerprints(profile),
			"ordinary visit enabled purchases or changed profile files")
	print("LEGACY_BAIT_MODE ",mode," species ",lake.f.index," line ",strength)
	lake.queue_free()
	await process_frame


func _run() -> void:
	suffix=Crypto.new().generate_random_bytes(8).hex_encode()
	for mode in ["ordinary","missing","denied","expired","damaged","line_only"]:
		await run_case(mode)
	print("Legacy bait compatibility: ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
