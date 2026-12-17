extends SceneTree
## CI: (?m)^Station shop: [1-9]\d* checks, 0 failures$
## Presentation-leaf tests with real Catalog/Wallet, disposable user:// only.
const Shop := preload("res://scripts/shop/StationShop.gd")
const Catalog := preload("res://scripts/shop/ShopCatalog.gd")
const Wallet := preload("res://scripts/shop/ShopWallet.gd")

class FaultWallet extends Wallet:
	var fault := 0
	func _promote(staged: String, dest: String) -> Error:
		if fault == 1:
			return ERR_CANT_CREATE
		if fault == 2:
			var out := FileAccess.open(dest,FileAccess.WRITE)
			if out != null:
				out.store_string("broken private QA generation")
				out.close()
			return ERR_CANT_CREATE
		return super._promote(staged,dest)

var total := 0
var failed := 0
var opened := 0
var exited := 0
var changed := 0
var web_buys := 0
var web_equips: Array[String] = []
var dir := ""
var stage := SubViewport.new()
var canvas := CanvasLayer.new()
var shop: Node
var wallet: Wallet


func _initialize() -> void:
	run.call_deferred()


func check(value: bool, label: String) -> void:
	total+=1
	if not value:
		failed+=1
		push_error(label)


func hit(name_: String) -> Button:
	return canvas.find_child(name_,true,false) as Button


func text(name_: String) -> String:
	return (canvas.find_child(name_,true,false) as Label).text


func key(code: Key, echo := false, meta := false, down := true) -> InputEventKey:
	var e:=InputEventKey.new()
	e.keycode=code
	e.physical_keycode=code
	e.pressed=down
	e.echo=echo
	e.meta_pressed=meta
	return e


func press(at: Vector2, down: bool, device := 0, canceled := false) -> InputEventMouseButton:
	var e:=InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=down
	e.position=at
	e.device=device
	e.canceled=canceled
	return e


func motion(at: Vector2, device := 0) -> InputEventMouseMotion:
	var e:=InputEventMouseMotion.new()
	e.position=at
	e.device=device
	return e


func touch(at: Vector2, index: int, down: bool, canceled := false) -> InputEventScreenTouch:
	var e:=InputEventScreenTouch.new()
	e.position=at
	e.index=index
	e.pressed=down
	e.canceled=canceled
	return e


func drag(at: Vector2, index: int) -> InputEventScreenDrag:
	var e:=InputEventScreenDrag.new()
	e.position=at
	e.index=index
	return e


func check_prompt_gestures(at: Vector2) -> void:
	var far:=at+Vector2(96,-52)
	var simulated:=InputEvent.DEVICE_ID_EMULATION
	check(shop.wants_prompt_gui(press(at,true)) and shop.wants_prompt_gui(motion(far))
		and shop.wants_prompt_gui(motion(at)) and shop.wants_prompt_gui(press(at,false))
		and opened==0, "Returned mouse drag opened the prompt or leaked an owned step")
	check(not shop.wants_prompt_gui(motion(at)) and not shop.wants_prompt_gui(press(at,false)),
		"Released mouse drag retained pointer ownership")
	check(not shop.wants_prompt_gui(press(Vector2.ZERO,true)) and not shop.wants_prompt_gui(motion(at))
		and not shop.wants_prompt_gui(press(at,false)) and opened==0, "World press became a tap by crossing the prompt")
	check(shop.wants_prompt_gui(press(at,true)) and not shop.wants_prompt_gui(press(at,false,1))
		and shop.wants_prompt_gui(press(at,false,0,true)) and opened==0, "Mouse cancellation or wrong-device release activated")
	check(shop.wants_prompt_gui(press(at,true)) and shop.wants_prompt_gui(press(at+Vector2(9,0),false))
		and opened==0, "Large release-only displacement opened the prompt")
	check(shop.wants_prompt_gui(press(at,true)), "Could not capture mouse before offer loss")
	shop.set_offered(false)
	check(shop.wants_prompt_gui(motion(far)), "Offer loss leaked a pointer still down")
	shop.set_offered(true)
	check(shop.wants_prompt_gui(press(at,false)) and opened==0, "Reappearing offer revived a canceled tap")
	check(shop.wants_prompt_gui(press(at,true)), "Could not capture mouse before blur")
	shop.clear_input()
	check(not shop.wants_prompt_gui(press(at,false)) and opened==0, "Canceled focus-loss release opened the prompt")
	check(shop.wants_prompt_gui(press(at,true,simulated)) and shop.wants_prompt_gui(touch(at,7,true))
		and not shop.wants_prompt_gui(drag(far,8)) and shop.wants_prompt_gui(motion(far,simulated))
		and shop.wants_prompt_gui(drag(far,7)) and shop.wants_prompt_gui(motion(at,simulated))
		and shop.wants_prompt_gui(drag(at,7)) and shop.wants_prompt_gui(press(at,false,simulated))
		and shop.wants_prompt_gui(touch(at,7,false)) and opened==0,
		"Touch and its emulated peer leaked, wrong contact claimed, or returning drag opened")
	check(shop.wants_prompt_gui(touch(at,7,true)) and shop.wants_prompt_gui(touch(at,7,false,true))
		and opened==0, "Canceled raw touch opened the prompt")
	check(shop.wants_prompt_gui(press(at,true,simulated)) and shop.wants_prompt_gui(touch(at,3,true))
		and shop.wants_prompt_gui(press(at,false,simulated)) and opened==0
		and shop.wants_prompt_gui(touch(at,3,false)) and opened==1,
		"Paired stationary touch was lost or its emulated release opened early")
	shop.set_opened(false)
	check(shop.wants_prompt_gui(press(at,true)) and shop.wants_prompt_gui(motion(at+Vector2(4,0)))
		and opened==1 and shop.wants_prompt_gui(press(at+Vector2(8,0),false)) and opened==2,
		"Stationary physical mouse tolerance lost or double-triggered")
	shop.set_opened(false)
	check(shop.wants_prompt_gui(touch(at,9,true)) and shop.wants_prompt_gui(touch(at,9,false))
		and opened==3, "Native touchscreen without mouse emulation could not tap")
	shop.set_opened(false)
	opened=0 # Preserve the existing independent E/purchase lifecycle expectations.


func check_paid_gestures(path: String, at: Vector2, order: String) -> void:
	var before := bytes_hash(path)
	var far := at + Vector2(100,-100)
	var emulated := InputEvent.DEVICE_ID_EMULATION
	check(not shop.handle_input(press(at,false)), "Release with no paid down was owned")
	check(not shop.handle_input(press(Vector2.ZERO,true)) and not shop.handle_input(press(at,false)),
		"Another target's down and release were treated as a paid tap")
	check(shop.handle_input(press(at,true)) and shop.handle_input(motion(far))
		and shop.handle_input(motion(at)) and shop.handle_input(press(at,false)),
		"Canceled paid drag lost ownership before release")
	check(shop.handle_input(press(at,true)) and not shop.handle_input(press(at,false,1))
		and shop.handle_input(press(at,false,0,true)), "Wrong device stole paid release or canceled state leaked")
	check(shop.handle_input(press(at,true)) and shop.handle_input(press(at,true))
		and shop.handle_input(press(at,false)), "Duplicate paid contact escaped ownership")
	var doubled := press(at,true)
	doubled.double_click = true
	check(shop.handle_input(doubled) and shop.handle_input(press(at,false)),
		"Double-click inheritance escaped paid ownership")
	check(shop.handle_input(press(at,true)) and shop.handle_input(key(KEY_ENTER))
		and shop.handle_input(press(at,false)), "Keyboard and pointer mixed paid gestures")
	shop.handle_input(key(KEY_ENTER,false,false,false))
	check(shop.handle_input(press(at,true)) and not shop.handle_input(touch(far,8,true))
		and not shop.handle_input(touch(far,8,false)) and shop.handle_input(press(at,false)),
		"Second contact leaked or reactivated initial paid gesture")
	check(shop.handle_input(press(at,true,emulated)) and shop.handle_input(touch(at,7,true))
		and shop.handle_input(press(at,false,emulated)) and shop.handle_input(touch(at,7,false,true)),
		"Canceled touch and its emulated peer did not drain their paid captures")
	check(shop.handle_input(press(at,true)), "Paid focus-loss test did not arm")
	shop.clear_input()
	check(not shop.handle_input(press(at,false)), "Cleared focus left a stale paid capture")
	check(bytes_hash(path)==before and wallet.snapshot()["balance"]==45 and changed==0
		and shop.get("_action_id")==order, "Invalid/canceled input mutated wallet, receipt or prepared order")
	check(shop.handle_input(press(at,true,emulated)) and shop.handle_input(touch(at,9,true))
		and shop.handle_input(press(at,false,emulated)) and bytes_hash(path)==before
		and shop.handle_input(touch(at,9,false)), "Emulated peer charged first, or deliberate paid tap was lost")
	check(not shop.handle_input(touch(at,9,false)) and changed==1, "Duplicate paid release charged again")


func web_buy() -> bool:
	web_buys += 1
	return true


func web_equip(line: String) -> bool:
	web_equips.append(line)
	return true


func web_view(phase: String, generation := -1, owned := false, line := Catalog.STARTER_LINE,
		unknown := false) -> Dictionary:
	var wallet_readback := {} if generation < 0 else {"status":"ready", "generation":generation,
		"balance":5 if owned else 29,"earned":29,"spent":24 if owned else 0,"shrimp":0,
		"owns_reinforced":owned, "desired_bait":Catalog.WORM, "equipped_line":line,
		"effective_loadout":Catalog.loadout(Catalog.WORM,line)}
	return {"phase":phase,"can_activate":phase=="activation_required","can_transact":phase=="ready",
		"wallet":wallet_readback,"cast_loadout":Catalog.loadout(Catalog.WORM,line) if phase=="ready" else Catalog.free_loadout(),
		"shrimp_available":false,"outcome_unknown":unknown}


func check_web_points(path: String) -> void:
	var guarded_paths := bytes_hash(path)
	var native_changes := changed
	check(not shop.configure_points_port(Callable(),web_equip),"invalid ports enabled Points")
	check(shop.configure_points_port(web_buy,web_equip),"deliberate trusted Points binding was denied")
	check(not shop.configure_points_port(web_buy,web_equip),"an existing Points controller was replaced")
	shop.set_wallet(wallet)
	shop.set_writes_allowed(true)
	shop.set_opened(true)
	check(shop.get("_wallet")==null and hit("BuyReinforced").disabled,"Points kept a raw wallet or bypassed admission")
	shop.set_points_view(web_view("activation_required"))
	check("비활성" in text("StationNotice") and "이전 기록" in text("StationNotice"),
		"Unactivated panel suggested points would appear from its menu or from prior catches")
	var malformed := web_view("ready",6)
	malformed["shrimp_available"]=true
	shop.set_points_view(malformed)
	check(hit("BuyReinforced").disabled and not hit("BuyShrimp").is_visible_in_tree(),
		"Unexpected paid stock enabled the line-only panel")
	var current := web_view("ready",6)
	shop.set_points_view(current)
	current["wallet"]["balance"]=300
	check(text("StationBalance")=="29점" and not hit("BuyReinforced").disabled,
		"Shared caller dictionary could change verified display")
	hit("BuyShrimp").pressed.emit()
	check(web_buys==0 and shop.get("_sku")=="","A hidden shrimp signal armed an order")
	hit("BuyReinforced").pressed.emit()
	await process_frame
	await process_frame
	var at:=hit("ConfirmShopPurchase").get_global_rect().get_center()
	hit("ConfirmShopPurchase").pressed.emit()
	check(web_buys==0 and shop.get("_sku")!="","Stock pressed signal bypassed trusted confirmation")
	check(shop.handle_input(press(at,true)) and shop.handle_input(motion(at+Vector2(100,-60)))
		and shop.handle_input(motion(at)) and shop.handle_input(press(at,false)) and web_buys==0,
		"Returning drag charged at the protected web boundary")
	check(shop.handle_input(press(at,true)) and shop.handle_input(press(at,false)) and web_buys==1,
		"Complete physical confirmation failed to submit one no-argument purchase")
	check("확인 중" in text("StationNotice") and "마지막 확인" in text("StationBalance")
		and hit("BuyReinforced").disabled and not hit("StationReturn").disabled
		and "기본 낚싯줄" in shop.get("_summary").text,"Pending panel claimed current points or trapped the player")
	shop.set_points_view(web_view("pending",6))
	hit("BuyReinforced").pressed.emit()
	hit("ConfirmShopPurchase").pressed.emit()
	shop.clear_input()
	check(web_buys==1 and shop.get("_sku")=="","Focus or a duplicate signal resubmitted a live operation")
	var leave_count := exited
	shop.handle_input(key(KEY_ESCAPE))
	check(exited==leave_count+1 and not shop.get("_opened"),"Pending Escape missed the ordinary neutral return")
	var good := web_view("ready",7,true,Catalog.REINFORCED_LINE)
	shop.set_points_view(good,{"kind":"buy_line","id":"bad","generation":7})
	shop.set_opened(true)
	check("기본 낚싯줄" in shop.get("_summary").text and web_buys==1,"Mismatched acknowledgement applied or resubmitted a purchase")
	hit("StationReturn").pressed.emit()
	shop.set_points_view(good,{"kind":"buy_line","id":"1".repeat(32),"generation":7})
	check(not shop.get("_opened") and shop.get("_notice")=="","Late callback reopened or stole focus from the lake")
	shop.set_opened(true)
	check(text("StationBalance")=="5점" and "강화 낚싯줄" in shop.get("_summary").text,
		"Durable confirmed line was not displayed on a new explicit visit")
	hit("EquipStarter").pressed.emit()
	check(web_equips.is_empty() and shop.get("_sku")!="","Equipment changed without explicit same-control review")
	await process_frame
	await process_frame
	check(shop.handle_input(key(KEY_ENTER)) and shop.handle_input(key(KEY_ENTER,false,false,false))
		and web_equips==[Catalog.STARTER_LINE],"Fresh explicit keypad control did not issue exactly one starter request")
	shop.set_points_view(web_view("blocked",7,true,Catalog.REINFORCED_LINE,true),
		{"kind":"equip_line","id":"2".repeat(32),"generation":7,"line":Catalog.STARTER_LINE})
	check("결과를 알 수 없어요" in text("StationNotice") and "기본 낚싯줄" in shop.get("_summary").text
		and "마지막 확인" in text("StationBalance") and hit("BuyReinforced").disabled,
		"Ambiguous state exposed live line, promised debit/refund or enabled another order")
	shop.handle_input(key(KEY_ESCAPE))
	check(not shop.get("_opened") and web_buys==1 and web_equips.size()==1,"Unknown order trapped the shop or retried")
	check(bytes_hash(path)==guarded_paths and changed==native_changes,"Points panel reached native wallet or loadout signal")


func seed_shop(path: String, profile: Wallet) -> bool:
	var abs:=ProjectSettings.globalize_path(path)
	check(DirAccess.dir_exists_absolute(abs),"QA seed directory missing")
	if profile.initialize_empty()!=Wallet.OK_STATUS: return false
	for i in range(1,6):
		if profile.grant_receipt("%032x" % i,"bag")["status"]!=Wallet.OK_STATUS: return false
	return profile.grant_receipt("%032x" % 6,"tank")["credited"]==5


func subdir(label: String) -> String:
	var path:=dir.path_join(label)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
	return path


func bytes_hash(path: String) -> String:
	return FileAccess.get_sha256(path.path_join(Wallet.FILE_A))+FileAccess.get_sha256(path.path_join(Wallet.FILE_B))


func in_view(node: Control) -> bool:
	var measured:=node.get_global_rect()
	return measured.position.x>=-1 and measured.position.y>=-1 \
		and measured.end.x<=float(stage.size.x)+1 and measured.end.y<=float(stage.size.y)+1


func run() -> void:
	dir="user://station-ui-isolated-"+Crypto.new().generate_random_bytes(9).hex_encode()
	var path:=subdir("normal")
	root.add_child(stage)
	stage.size=Vector2i(1280,720)
	stage.add_child(canvas)
	shop=Shop.new()
	stage.add_child(shop)
	wallet=Wallet.new(path)
	shop.setup(canvas,wallet)
	shop.open_requested.connect(func() -> void: opened+=1;shop.set_opened(true))
	shop.exit_requested.connect(func() -> void: exited+=1;shop.set_opened(false))
	shop.loadout_changed.connect(func(_snapshot: Dictionary) -> void: changed+=1)
	await process_frame
	check(not shop.handle_input(key(KEY_E)) and opened==0,"Closed shop stole the main E key")
	shop.set_offered(true)
	await process_frame
	var prompt:=hit("StationCounterPrompt")
	check(prompt.is_visible_in_tree(),"Counter reach prompt is not visible")
	check(not shop.handle_input(key(KEY_E,false,true)) and opened==0,"Meta+E shortcut was consumed")
	check(shop.wants_prompt_gui(press(prompt.get_global_rect().get_center(),true)) and shop.wants_prompt_gui(press(Vector2.ZERO,false)),"Counter UI lost ownership of a release outside the prompt")
	check_prompt_gestures(prompt.get_global_rect().get_center())
	check(shop.handle_input(key(KEY_E,true)) and opened==0,"Autorepeat opened the shop")
	check(shop.handle_input(key(KEY_E)) and opened==1,"Deliberate E did not request open")
	check(not prompt.is_visible_in_tree(),"Counter prompt leaked through shop UI")
	check(text("StationNotice").contains("아직"),"No wallet activation notice")
	shop.set_access_reason("unowned")
	check(text("StationNotice")=="이 실행 환경에서는 상점 저장이 지원되지 않아요. 기본 장비로는 계속 낚시할 수 있어요.",
		"Unowned export implied ordinary activation")
	shop.set_legacy_bait_display(Catalog.SHRIMP)
	check(shop.get("_summary").text=="무료 새우 미끼 · 기본 낚싯줄" and hit("EquipShrimp").text=="사용 중"
		and hit("EquipWorm").text=="B로 변경" and hit("BuyShrimp").disabled and hit("BuyShrimp").text=="구입 불가",
		"Legacy shrimp display implied the wrong bait or a paid stock/purchase")
	check(shop.get("_details")["shrimp"].text.contains("기존 무료 미끼"), "Legacy display had no clear B guidance")
	shop.set_legacy_bait_display(Shop.LEGACY_MINNOW)
	check(shop.get("_summary").text=="무료 작은 물고기 미끼 · 기본 낚싯줄"
		and hit("EquipWorm").text=="미사용" and hit("EquipWorm").disabled
		and hit("EquipShrimp").text=="미사용" and hit("EquipShrimp").disabled,
		"Legacy minnow display marked a different bait active")
	check(shop.get("_details")["shrimp"].text=="낚시터에서 B 또는 N으로 이전 미끼 복귀"
		and hit("BuyShrimp").disabled and hit("BuyReinforced").disabled,
		"Legacy minnow gave false key guidance or enabled purchases")
	shop.set_legacy_bait_display(Catalog.WORM)
	check(shop.get("_summary").text=="무료 지렁이 미끼 · 기본 낚싯줄" and hit("EquipWorm").text=="사용 중",
		"Legacy worm display disagreed with its equipped state")
	shop.set_access_reason("blocked")
	check(text("StationNotice").contains("기록을 지우지 말고") and not text("StationNotice").contains("지원되지"),
		"Owned blocked storage was conflated with unavailable profile ownership")
	check(not shop.get("_summary").text.begins_with("무료"), "Protected/blocked profile displayed ordinary legacy bait")
	shop.set_legacy_bait_display("")
	check(hit("BuyShrimp").disabled and hit("BuyReinforced").disabled, "Changing copy changed purchase authority")
	shop.set_access_reason("")
	shop.set_writes_allowed(true)
	check(hit("BuyShrimp").disabled and hit("BuyReinforced").disabled,"Unknown wallet allowed paid actions")
	check(not FileAccess.file_exists(path.path_join(Wallet.FILE_A)) and not FileAccess.file_exists(path.path_join(Wallet.FILE_B)),"Opening the shop initialized a wallet")
	shop.handle_input(key(KEY_ESCAPE))
	check(exited==1,"Escape didn't request neutral exit")
	check(seed_shop(path,wallet) and wallet.snapshot()["balance"]==45,"Real quote seed was not explicit")
	shop.set_writes_allowed(false)
	shop.set_opened(true)
	check(hit("BuyShrimp").disabled and text("StationNotice").contains("이 창"),"Missing authority allowed purchasing")
	shop.set_writes_allowed(true)
	check(not hit("BuyShrimp").disabled and not hit("BuyReinforced").disabled,"Ready affordances unavailable")
	check(text("StationBalance")=="45점","Wrong fictional balance label")
	check(hit("EquipWorm").disabled and hit("EquipWorm").text=="장착 중","Free worm not default")
	check(hit("EquipStarter").disabled and hit("EquipStarter").text=="장착 중","Free line not default")
	check(hit("EquipShrimp").disabled,"Nonexistent bait was equip-able")

	seed(1841)
	var exact_randi:=randi()
	seed(1841)
	var before:=bytes_hash(path)
	check(not shop.handle_input(key(KEY_ENTER)), "Non-confirmation control lost native key routing")
	hit("BuyShrimp").pressed.emit()
	var id: String=shop.get("_action_id")
	check(id.length()==32 and randi()==exact_randi,"Order did not use independent 128-bit entropy")
	check(bytes_hash(path)==before and wallet.snapshot()["balance"]==45,"Opening confirmation spent points")
	check(hit("StationReturn").disabled,"Background Return could steal modal keyboard focus")
	check(shop.handle_input(key(KEY_ENTER,true)), "Held UI Accept was not consumed before the Control")
	check(shop.handle_input(key(KEY_ENTER)) and shop.handle_input(key(KEY_ENTER,false,false,false))
		and bytes_hash(path)==before, "Held key across focus handoff completed the paid action")
	shop.clear_input()
	check(shop.get("_action_id")==id and bytes_hash(path)==before,"Blur changed a prepared action")
	await process_frame
	await process_frame
	check_paid_gestures(path,hit("ConfirmShopPurchase").get_global_rect().get_center(),id)
	var snap:=wallet.snapshot()
	check(snap["balance"]==40 and snap["shrimp"]==3 and changed==1,"One confirmation should charge exactly once")
	check(wallet.get("_data")["purchases"].get(id,"")==Catalog.SHRIMP_PACK,"Committed ID not in durable ledger")
	check(Wallet.new(path).snapshot()["balance"]==40 and Wallet.new(path).snapshot()["shrimp"]==3,"Purchase did not reopen from disk")
	check(text("StationBalance")=="40점" and not hit("EquipShrimp").disabled,"UI did not reflect committed inventory")
	check(shop.get("_action_id")=="" and hit("StationReturn").disabled==false,"Committed modal couldn't dismiss cleanly")
	hit("EquipShrimp").pressed.emit()
	check(wallet.snapshot()["effective_loadout"]["bait"]==Catalog.SHRIMP and wallet.snapshot()["balance"]==40,"Gear choice spent credits")
	hit("BuyReinforced").pressed.emit()
	var line_id:String=shop.get("_action_id")
	check(line_id.length()==32 and line_id!=id,"Separate deliberate action reused the id")
	hit("ConfirmShopPurchase").pressed.emit()
	check(wallet.snapshot()["balance"]==16 and wallet.snapshot()["equipped_line"]==Catalog.REINFORCED_LINE and wallet.snapshot()["effective_loadout"]["line_strength"]==108,"Reinforced line wasn't equipped as in the Wallet rule")
	check(not hit("BuyReinforced").visible and hit("EquipReinforced").text=="장착 중","Owned line incorrectly presents another buy")
	for i in 3:
		var accepted:=wallet.authorize_accepted_cast(wallet.issue_cast_token())
		check(accepted["shrimp_debited"]==1,"Actual fixture cast didn't consume one paid unit")
	shop.set_opened(false)
	shop.set_opened(true)
	check(wallet.snapshot()["shrimp"]==0 and wallet.snapshot()["effective_loadout"]["bait"]==Catalog.WORM,"Effective free fallback not rendered")
	hit("EquipStarter").pressed.emit()
	check(wallet.snapshot()["desired_bait"]==Catalog.SHRIMP and wallet.snapshot()["effective_loadout"]["line_strength"]==102,"Changing line silently discarded bait preference")
	before=bytes_hash(path)
	hit("BuyShrimp").pressed.emit()
	shop.handle_input(key(KEY_ESCAPE))
	check(bytes_hash(path)==before and shop.get("_action_id")=="" and exited==1,"Cancelling confirmation mutated or closed shop")

	for dims in [Vector2i(1280,720), Vector2i(800,600), Vector2i(844,390), Vector2i(640,360), Vector2i(390,720)]:
		stage.size=dims
		await process_frame
		await process_frame
		check(in_view(shop.get("_panel")), "Shop escaped viewport "+str(dims))
		hit("BuyShrimp").pressed.emit()
		await process_frame
		check(in_view(shop.get("_confirm_panel")), "Purchase dialog escaped viewport "+str(dims))
		check(in_view(hit("ConfirmShopPurchase")), "Confirm choice escaped viewport "+str(dims))
		hit("CancelShopPurchase").pressed.emit()

	var fault_path:=subdir("faults")
	var broken:=FaultWallet.new(fault_path)
	check(seed_shop(fault_path,broken),"Real fault fixture seed failed")
	shop.set_wallet(broken)
	hit("BuyShrimp").pressed.emit()
	var retry:String=shop.get("_action_id")
	broken.fault=1
	before=bytes_hash(fault_path)
	hit("ConfirmShopPurchase").pressed.emit()
	hit("ConfirmShopPurchase").pressed.emit()
	check(shop.get("_action_id")==retry and bytes_hash(fault_path)==before and broken.snapshot()["balance"]==45,
		"Write refusal did not preserve the same order without charge")
	check(hit("ConfirmShopPurchase").text.contains("같은 주문"),"Retry is not explicitly described")
	broken.fault=0
	while Time.get_ticks_msec()<int(shop.get("_retry_at")):
		await process_frame
	hit("ConfirmShopPurchase").pressed.emit()
	check(broken.snapshot()["balance"]==40 and broken.get("_data")["purchases"].get(retry,"")==Catalog.SHRIMP_PACK,
		"Explicit retry used a different id or charged twice")
	hit("BuyShrimp").pressed.emit()
	broken.fault=2
	hit("ConfirmShopPurchase").pressed.emit()
	check(hit("BuyShrimp").disabled and shop.get("_action_id")=="" and text("StationNotice").contains("다시 구입하지 말고"),
		"Unknown commit presented a retry or promised a refund")
	hit("StationReturn").pressed.emit()
	hit("StationReturn").pressed.emit()
	check(exited==2,"Two Return activations escaped the closing guard")
	await check_web_points(path)
	print("Station shop: %d checks, %d failures" % [total,failed])
	quit(0 if failed==0 else 1)
