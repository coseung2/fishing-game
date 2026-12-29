extends "res://tools/CheckedTree.gd"

## Separate pinned-engine processes -- seed and reopen -- use only this
## disposable test profile. An application-lifetime owner is injected here,
## not available to the unmodified standalone game.
const Wallet = preload("res://scripts/shop/ShopWallet.gd")
const Admission=preload("res://scripts/shop/ShopWalletAdmission.gd")
const Catalog = preload("res://scripts/shop/ShopCatalog.gd")
const Journal = preload("res://scripts/save/CatchJournal.gd")
const PROFILE := "user://shop-ledger-trial"
const CATCH := PROFILE+"/catches.json"
const DECOR := PROFILE+"/decorations.json"
const LEGACY := '[{"id":1,"cm":44.1,"grams":671,"place":"bag"},{"id":0,"cm":6.5}]'

class FalseAfterWrite extends "res://scripts/save/CatchJournal.gd":
	func _promote(tmp: String) -> Error:
		var result := super._promote(tmp)
		return ERR_FILE_CANT_WRITE if result==OK else result

var lake
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _assert(ok: bool, detail: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("SHOP_LAKE_LEDGER_FAIL ",detail)

func _tap(key: Key) -> void:
	for pressed in [true,false]:
		var e := InputEventKey.new()
		e.keycode=key
		e.physical_keycode=key
		e.pressed=pressed
		root.push_input(e,true)

func _make_lake(owner: bool, profile: String=PROFILE) -> void:
	lake=load("res://Lake.tscn").instantiate()
	lake.save_path=profile+"/catches.json"
	lake.aquarium_save_path=profile+"/decorations.json"
	if owner:
		_assert(lake.configure_shop_profile(func() -> bool: return true,profile),"explicit test owner accepted exactly once before ready")
	root.add_child(lake)
	lake.set_process(false)
	lake.set_physics_process(false)
	await process_frame

func _file(path: String, text: String) -> void:
	var f := FileAccess.open(path,FileAccess.WRITE)
	_assert(f!=null,"fixture file "+path)
	if f!=null:
		f.store_string(text)
		f.close()

func _state() -> Dictionary:
	return lake._shop_wallet.snapshot() if lake._shop_wallet!=null else {}

func _present(i: int, length: float) -> void:
	lake.landed(i,length)
	lake.present()

func _inject_false_error() -> void:
	lake.journal=FalseAfterWrite.new(CATCH,lake.f.catalog.size())
	lake.records=lake.journal.records

func _seed() -> void:
	_assert(not DirAccess.dir_exists_absolute(PROFILE),"fresh isolated profile only")
	_assert(DirAccess.make_dir_absolute(PROFILE)==OK,"create isolated test profile")
	_file(CATCH,LEGACY)
	await _make_lake(true)
	_assert(FileAccess.get_file_as_string(CATCH)==LEGACY and lake.records.size()==2 and lake.tank.get_child_count()==4,"read untouched legacy and default tank")
	_assert(_state().get("status")!=Wallet.READY and not FileAccess.file_exists(PROFILE+"/"+Wallet.FILE_A),"startup does not establish a wallet from legacy")
	_present(1,46.2)
	_assert(lake.card._shop_rewards==Vector2i(8,5),"eligible catch card exposes prospective rewards")
	_assert(DirAccess.make_dir_absolute(CATCH+".tmp")==OK,"fixture block staging file")
	_tap(KEY_3)
	var attempt: String=lake._pending_receipt
	_assert(attempt.length()==32 and lake.card.previous_save_uncertain and lake.records.size()==2,"attempt assigned once but didn't publish records")
	_assert(_state().get("balance")==0 and FileAccess.get_file_as_string(CATCH)==LEGACY,"failed append pays nothing, even after explicit activation")
	_assert(DirAccess.remove_absolute(CATCH+".tmp")==OK,"remove fixture staging block")
	_tap(KEY_1)
	_assert(_state().get("balance")==8 and lake.records.back().receipt_id==attempt and lake.records.back().place=="bag","verified retry same ID pays bag once")
	_assert(lake.tank.get_child_count()==4 and "+8점" in lake.message.text,"earned label and unchanged resident count")

	_inject_false_error()
	_present(4,48.2)
	_tap(KEY_3)
	_assert(lake.screen=="result" and lake.records.size()==3 and _state().get("balance")==8,"fake failure after a real rename has no premature publication")
	_tap(KEY_2)
	_assert(lake.records.size()==4 and lake.records.back().place=="tank" and _state().get("balance")==13 and lake.tank.get_child_count()==5,"prior exact tank choice wins over new release, exactly once")

	_inject_false_error()
	_present(3,35.1)
	_tap(KEY_1)
	_tap(KEY_X)
	_tap(KEY_Y)
	_assert(lake.records.size()==5 and lake.records.back().place=="bag" and _state().get("balance")==21,"confirmed escape does not deny an already saved exact bag")

	_present(0,8.2)
	_tap(KEY_2)
	_assert(lake.records.size()==6 and not lake.records.back().has("receipt_id") and _state().get("balance")==21,"real recorded release has no receipt or grant")
	_present(0,9.4)
	_assert(DirAccess.make_dir_absolute(CATCH+".tmp")==OK,"fixture block known-unsaved choices")
	_tap(KEY_3)
	_tap(KEY_X)
	_tap(KEY_Y)
	_assert(lake.screen=="release" and lake.records.size()==6 and _state().get("balance")==21,"explicit no-record release with proven absent receipt remains usable")
	_assert(DirAccess.remove_absolute(CATCH+".tmp")==OK,"remove isolated fixture block")

	_present(2,41.5)
	_tap(KEY_1)
	_assert(lake.records.size()==7 and _state().get("balance")==29,"four exact committed reward receipts, no retro-credit")
	_assert(lake._shop_wallet.buy(Catalog.SHRIMP_PACK,Journal.new_receipt_id()).status==Wallet.OK_STATUS,"three shrimp for five")
	_assert(lake._shop_wallet.buy(Catalog.REINFORCED_LINE,Journal.new_receipt_id()).status==Wallet.OK_STATUS,"one lasting line for 24")
	_assert(lake._shop_wallet.select_loadout(Catalog.SHRIMP,Catalog.REINFORCED_LINE)==Wallet.OK_STATUS,"deliberate equip")
	_tap(KEY_V)
	lake.p.position=Vector3(7.4,.65,42)
	lake.p.rotation.y=PI*.5
	lake.p.force_update_transform()
	lake.p.eye.force_update_transform()
	lake.f.click(true,lake.p,lake.w)
	lake.f.tick(.72,lake.p)
	lake.f.click(false,lake.p,lake.w)
	_assert(lake.f.phase=="idle" and _state().get("shrimp")==3,"illegal land/counter cast does not consume")
	lake.p.position=Vector3(0,.65,35.9)
	lake.p.rotation.y=0
	lake.p.force_update_transform()
	lake.p.eye.force_update_transform()
	lake.f.click(true,lake.p,lake.w)
	_assert(lake.f.phase=="charge" and _state().get("shrimp")==3,"charging doesn't consume")
	lake.f.tick(.72,lake.p)
	lake.f.click(false,lake.p,lake.w)
	_assert(lake.f.phase=="flight" and _state().get("shrimp")==2,"one real accepted dock launch debits exactly one")
	_assert(lake.f.get("_cast_loadout")==Catalog.loadout(Catalog.SHRIMP,Catalog.REINFORCED_LINE),"entire cast gets exact authorized bait and 108-strength line")
	lake.f.cancel()
	_assert(_state().get("balance")==0 and _state().get("earned")==29 and _state().get("spent")==29,"inventory conserved")
	# Reproduce the exact app/process gap after committing catch bytes and
	# before any wallet write. No GUI or hardware capture is claimed here.
	var pending_delivery := {"id":4,"cm":51.2,"grams":1430,"place":"tank","receipt_id":Journal.new_receipt_id()}
	_assert(lake.journal.append(pending_delivery)==OK and _state().get("earned")==29,"process ends with one committed undispatched receipt")
	_file(PROFILE+"/expected-pending.id",pending_delivery.receipt_id)
	_file(PROFILE+"/expected-catch.sha256",FileAccess.get_sha256(CATCH))

func _reopen() -> void:
	var hash := FileAccess.get_file_as_string(PROFILE+"/expected-catch.sha256")
	_assert(hash.length()==64 and FileAccess.get_sha256(CATCH)==hash,"different process opens exact sealed journal")
	await _make_lake(true)
	var initial := _state()
	_assert(initial.get("balance")==0 and initial.get("earned")==29 and initial.get("shrimp")==2,"actual previous process wallet reopened exactly")
	_assert(lake._shop_recovery_due and not lake._shop_ready(),"cold deferred lookup hasn't spent or scanned on initial scene admission")
	lake._step_shop_recovery()
	var expected_id:=FileAccess.get_file_as_string(PROFILE+"/expected-pending.id")
	_assert(lake._shop_recovery.size()==1 and lake._shop_recovery[0].receipt_id==expected_id and _state()==initial,"one-gate planner returned only one exact undispatched ID")
	lake._step_shop_recovery()
	var recovered := _state()
	_assert(recovered.get("balance")==5 and recovered.get("earned")==34 and recovered.get("shrimp")==2,"one verified pending tank receipt delivered")
	lake._schedule_shop_recovery()
	lake._step_shop_recovery()
	_assert(lake._shop_recovery.is_empty() and _state()==recovered,"replayed boot does not re-credit or rewrite")
	_assert(FileAccess.get_sha256(CATCH)==hash and lake.records.size()==8 and lake.tank.get_child_count()==6,"reopen preserves exact old journal bytes and resident tally")
	var ids: Array=[]
	for rec in lake.records:
		if rec.has("receipt_id"): ids.append(rec.receipt_id)
	_assert(ids.size()==5 and ids.duplicate().reduce(func(v,d): return v if d in v else v+[d],[]).size()==5,"five stable unique IDs, two uncredited legacy and release")
	lake.queue_free()
	await process_frame
	await _make_lake(false)
	_assert(not lake._shop_can_write and not lake._shop_can_activate and lake._shop_wallet==null,"ordinary build can't mint ownership even on existing paid profile")
	_assert(lake._resolve_accepted_cast().loadout==Catalog.free_loadout(),"ordinary supported casts remain free")
	_assert(FileAccess.get_sha256(CATCH)==hash and (Wallet.new(PROFILE)).snapshot()==recovered,"unowned visit never mutates wallet or history")
	lake.queue_free()
	await process_frame
	var missing := PROFILE+"/missing-wallet"
	_assert(DirAccess.make_dir_absolute(missing)==OK,"isolated recovery profile")
	var missing_owner := Admission.new(missing,true)
	_assert(missing_owner.establish().can_write,"canonical activation marker bound to the isolated profile")
	_assert(DirAccess.remove_absolute(missing+"/"+Wallet.FILE_A)==OK and DirAccess.remove_absolute(missing+"/"+Wallet.FILE_B)==OK,"simulate loss of both established generations")
	_assert(missing_owner.inspect().status==Admission.WALLET_MISSING,"the profile-bound marker survived exactly")
	_file(missing+"/catches.json",FileAccess.get_file_as_string(CATCH))
	await _make_lake(true,missing)
	_assert(not lake._shop_can_write and not lake._shop_can_activate,"established missing-wallet profile cannot reset")
	_present(1,46.0)
	_assert(lake.card._shop_rewards==Vector2i.ZERO,"missing wallet does not promise rewards")
	_tap(KEY_1)
	_assert(lake.records.size()==9 and not lake.records.back().has("receipt_id") and not FileAccess.file_exists(missing+"/"+Wallet.FILE_A),"legacy-compatible save works while established missing wallet stays locked")
	lake.queue_free()
	await process_frame
	lake=load("res://Lake.tscn").instantiate()
	lake.save_path=missing+"/catches.json"
	lake.aquarium_save_path=missing+"/decorations.json"
	_assert(lake.configure_shop_profile(func() -> bool: return true,PROFILE),"fixture attempts capability for another directory")
	root.add_child(lake)
	await process_frame
	_assert(not lake._shop_can_write and lake._shop_wallet==null and (Wallet.new(PROFILE)).snapshot()==recovered,"one catch journal cannot fund a different profile's wallet")
	lake.queue_free()
	await process_frame
	var lost := PROFILE+"/removed-journal"
	_assert(DirAccess.make_dir_absolute(lost)==OK,"isolated lost journal profile")
	_assert(Admission.new(lost,true).establish().can_write,"canonical owner marker for the separate removed-journal fixture")
	for name in [Wallet.FILE_A,Wallet.FILE_B,"catches.json"]:
		_file(lost+"/"+name,FileAccess.get_file_as_string(PROFILE+"/"+name))
	await _make_lake(true,lost)
	lake._step_shop_recovery()
	_present(2,49.0)
	_assert(DirAccess.make_dir_absolute(lost+"/catches.json.tmp")==OK,"isolated known staged failure")
	_tap(KEY_3)
	_assert(lake._pending_receipt.length()==32 and lake.records.size()==8,"eligible staging refusal with observed existing prefix")
	_assert(DirAccess.remove_absolute(lost+"/catches.json.tmp")==OK and DirAccess.remove_absolute(lost+"/catches.json")==OK,"fixture loses primary externally")
	_tap(KEY_1)
	_assert(lake.screen=="result" and lake.records.size()==8 and not FileAccess.file_exists(lost+"/catches.json") and _state()==recovered,"absent receipt is not permission to reset previously observed history")
	_tap(KEY_X)
	_tap(KEY_Y)
	_assert(lake.screen=="release" and "확인하지 못했어요" in lake.message.text and _state()==recovered,"explicit recovery escape makes an honest prior uncertainty claim")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args==PackedStringArray(["seed"]):
		await _seed()
	elif args==PackedStringArray(["reopen"]):
		await _reopen()
	else:
		_assert(false,"run in isolated test profile as seed then reopen")
	print("SHOP_LAKE_LEDGER_TRIAL ",args," ",checks," checks, ",failures," failures")
	if is_instance_valid(lake): lake.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
