extends Node
## Presentation and deliberate shop actions only. The game adapter owns reach,
## active-profile authorization, wallet activation, and all fishing behavior.
signal open_requested
signal exit_requested
signal loadout_changed(snapshot: Dictionary)
## A page's button asks for another screen: book, log, tank or travel.
signal go_requested(target: StringName)

const Catalog := preload("res://scripts/shop/ShopCatalog.gd")
# Display-only legacy selection, never a wallet SKU or loadout.
const LEGACY_MINNOW := "minnow"
const Baits := preload("res://scripts/fishing/Baits.gd")
const Wallet := preload("res://scripts/shop/ShopWallet.gd")
const FONT := preload("res://Gowun.ttf")
const Kit := preload("res://ui/Kit.gd")
const CREAM := Kit.CREAM
const MUTED := Kit.CREAM_SOFT
const GOLD := Kit.GOLD
const ALERT := Kit.INK_WARM
const RETRY_GUARD_MS := 300
const PROMPT_DRAG_RADIUS_SQ := 64.0 # Eight logical viewport pixels.
## The lodge's page: its tabs, in order. The goods are this script's own; the
## rest are rows the game hands over (desk_source). Without a source (the
## shop's own trials) there is only the shop, as before.
const TABS := [[&"today", "오늘의 저수지"], [&"goods", "낚시용품"], [&"sell", "어망 판매"], [&"requests", "의뢰"], [&"records", "나의 기록"]]
const LINKS := [[&"book", "어류 도감"], [&"log", "조과 일지"], [&"tank", "수족관"], [&"travel", "낚시터 이동"]]
## Callable(tab) -> Array of {title, text, done}.
var desk_source := Callable()
var _tab := &"goods"
var _painted_tab := &""
var _displayed_rows: Array = []
var _tabs: HBoxContainer
var _tab_buttons: Dictionary = {}
var _desk: ScrollContainer
var _desk_rows: VBoxContainer
var _links: HBoxContainer
var _goods: Array[Control] = []
## The shelf of the ordinary game, which stands in for the ledger's goods.
const Shelf := preload("res://ui/ShopShelf.gd")
var shelf: Shelf
const KeepnetSalePanel := preload("res://ui/KeepnetSalePanel.gd")
var _sales: KeepnetSalePanel
var _sale_catalog: Array=[]
var _wallet: Wallet
var _permitted := false
var _access_reason := ""
var _legacy_bait_display := ""
var _offered := false
var _touch_layout := false
var _opened := false
var _closing := false
var _busy := false
var _sku := ""
var _action_id := ""
var _retry_at := 0
var _notice := ""
var _notice_is_error := false
# Key: mouse/touch channel, device, contact index. INF is a canceled capture:
# it still owns its stream, but returning to the button cannot revive the tap.
var _prompt_pointers: Dictionary[Vector3i, Vector2] = {}
# Each entry persists to its own release. The bool records whether the
# press began on the paid button, even after the purchase gesture is canceled.
var _paid_contacts: Dictionary[Vector3i, bool] = {}
var _paid_channel := Vector3i.ZERO
var _paid_order := ""
var _paid_start := Vector2.ZERO
var _paid_rect := Rect2()
# Track actual keyboard edges even before Buy hands focus to Confirm.
var _paid_keys_down: Dictionary[Vector2i, bool] = {}
var _paid_key_channel := Vector2i.ZERO
var _paid_key_order := ""

var _root: Control
var _prompt: Button
var _backdrop: ColorRect
var _panel: PanelContainer
var _main_inset: MarginContainer
var _body: VBoxContainer
var _heading: Label
var _subheading: Label
var _wallet_caption: Label
var _cards: GridContainer
var _balance: Label
var _summary: Label
var _status: Label
var _confirm_layer: ColorRect
var _confirm_panel: PanelContainer
var _confirm_details: Label
var _confirm_note: Label
var _confirm: Button
var _cancel: Button
var _back: Button
var _worm_equip: Button
var _shrimp_buy: Button
var _shrimp_equip: Button
var _starter_equip: Button
var _line_buy: Button
var _line_equip: Button
var _details: Dictionary = {}
var _item_cards: Dictionary[String, Control] = {}
var _card_titles: Array[Label] = []
var _card_pictures: Array[TextureRect] = []
var _buttons: Array[Button] = []


func _ready() -> void:
	get_window().focus_exited.connect(clear_input)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		clear_input()


func _exit_tree() -> void:
	_reset_paid_input()
	if is_instance_valid(_root):
		_root.queue_free()


func setup(canvas: CanvasLayer, wallet: Wallet) -> void:
	if is_instance_valid(_root):
		return
	_wallet = wallet
	_touch_layout = DisplayServer.is_touchscreen_available()
	_build(canvas)
	get_viewport().size_changed.connect(_layout)
	_layout()
	_refresh()


func set_wallet(wallet: Wallet) -> void:
	if _wallet == wallet:
		return
	_dismiss_confirmation()
	_wallet = wallet
	_notice = ""
	_refresh()


## Presentation only: both an unowned export and an owned damaged profile
## may have a null wallet. The trusted adapter supplies the specific reason.
func set_access_reason(reason: String) -> void:
	_access_reason = reason if reason in ["unowned", "blocked"] else ""
	_refresh()


## Read-only display of the ordinary game's B/N selection. Never
## feeds the wallet, purchase quantities, or protected tackle.
func set_legacy_bait_display(bait: String) -> void:
	var next := bait if Baits.HINTS.has(bait) else ""
	if next == _legacy_bait_display:
		return
	_legacy_bait_display = next
	_refresh()


func set_writes_allowed(allowed: bool) -> void:
	if allowed == _permitted:
		return
	_permitted = allowed
	if not allowed:
		_dismiss_confirmation()
	_refresh()


## The ordinary game's goods, bought with its own purse (Purse).
func set_purse(purse: RefCounted, hook := 0, catalog: Array=[], portraits:Node=null, gear_available:=false) -> void:
	if purse == null or not is_instance_valid(_root): return
	if shelf == null:
		shelf = Shelf.new()
		_body.add_child(shelf)
		for part in _goods: part.hide()
		_goods = [shelf]
	shelf.open(purse, hook, gear_available)
	_sale_catalog=catalog
	if _sales==null:
		_sales=KeepnetSalePanel.new()
		_body.add_child(_sales)
		_sales.hide()
	_sales.configure(_station_sale_rows,func():return shelf.purse.sale_total(_sale_catalog),
		func(key:String):return shelf.purse.sell([key],_sale_catalog),
		func():return shelf.purse.sell_all(_sale_catalog),true,portraits,func():return shelf.purse.points)

func _station_sale_rows() -> Array:
	var rows:=shelf.purse.sale_rows(_sale_catalog)
	for rec in rows: rec.name=str(_sale_catalog[int(rec.id)].name)
	return rows


## The caller establishes distance, facing, screen, and an idle fishing rod.
## Becoming offered never opens the shop or mutates wallet/storage.
func set_offered(offered: bool) -> void:
	if _offered and not offered:
		for channel in _prompt_pointers:
			_prompt_pointers[channel] = Vector2.INF
	_offered = offered
	if is_instance_valid(_prompt):
		_prompt.visible = _offered and not _opened


func set_opened(opened: bool) -> void:
	if not is_instance_valid(_root) or _opened == opened:
		return
	clear_input()
	_opened = opened
	_closing = false
	_dismiss_confirmation()
	_notice = ""
	_backdrop.visible = _opened
	_prompt.visible = _offered and not _opened
	_refresh()
	if _opened:
		show_tab(TABS[0][0] if desk_source.is_valid() else &"goods")
		_back.grab_focus()


## Turns the page. A purchase waiting for its answer holds the page open.
func show_tab(tab: StringName) -> void:
	if not _sku.is_empty() or _busy:
		return
	if tab==&"sell" and _sales==null: return
	_tab = tab
	_tabs.visible = desk_source.is_valid()
	_tab_buttons[&"sell"].visible=_sales!=null
	var goods := tab == &"goods"
	for part in _goods:
		part.visible = goods
	_desk.visible = not goods and tab!=&"sell"
	if _sales!=null:
		_sales.visible=tab==&"sell"
		if _sales.visible: _sales.refresh()
	_links.visible = tab == &"records"
	_subheading.text = "낚시용품 / 실제 결제 없음" if goods else "저수지지기의 책상"
	if shelf != null:
		if goods: _subheading.text = "어망의 물고기를 팔아 돈을 벌어요. 미끼는 산빛, 밑밥은 제주에서 줄고, 바늘은 장비(U)에서 달아요"
		elif tab==&"sell": _subheading.text="어망의 물고기를 신선도에 맞는 값으로 사요"
		elif tab == &"requests": _subheading.text = "조건에 맞게 낚으면 저절로 끝나요"
		_subheading.add_theme_color_override(&"font_color", MUTED)
	if tab != _painted_tab:
		for id in _tab_buttons:
			if _painted_tab != &"" and id != _painted_tab and id != tab: continue
			var button: Button = _tab_buttons[id]
			Kit.dress(button, "leather" if id == tab else "wood")
			button.add_theme_color_override(&"font_color", CREAM if id == tab else MUTED)
		_painted_tab = tab
	if goods or tab==&"sell" or not desk_source.is_valid():
		return
	# Read current weather, requests and records on every visit. Only reuse
	# the rendered rows if their full display data still matches.
	var current: Array = desk_source.call(tab)
	if current != _displayed_rows:
		for row in _desk_rows.get_children():
			_desk_rows.remove_child(row)
			row.queue_free()
		for row in current:
			_desk_rows.add_child(_desk_row(row))
		_displayed_rows = current.duplicate(true)
	_desk.scroll_vertical = 0


func _desk_row(row: Dictionary) -> Control:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	var done: bool = row.get("done", false)
	panel.add_theme_stylebox_override(&"panel", Kit.roomy("slip", Vector2(8, 0), Color(1.12, 1.12, 1.12) if done else Color.WHITE))
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 14)
	_inset(panel, 10).add_child(line)
	var title := _label(str(row.get("title", "")), 20, Kit.INK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_stretch_ratio = .9
	line.add_child(title)
	var text := _label(_whole(str(row.get("text", ""))), 18, Kit.GOLD if done else Kit.INK_SOFT)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_child(text)
	# What it pays stands in a column of its own.
	if row.has("pay"):
		var pay := _label(str(row.pay), 20, Kit.INK, false)
		pay.custom_minimum_size.x = 92
		pay.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		line.add_child(pay)
	return panel


## Lines may break between words only, not inside a Korean one.
static func _whole(words: String) -> String:
	var kept := PackedStringArray()
	for word in words.split(" "): kept.append("\u2060".join(word.split("")))
	return " ".join(kept)


func _turn_tab(step: int) -> void:
	var at := 0
	for i in TABS.size():
		if TABS[i][0] == _tab: at = i
	var to:=posmod(at+step,TABS.size())
	if TABS[to][0]==&"sell" and _sales==null: to=posmod(to+step,TABS.size())
	show_tab(TABS[to][0])


func clear_input() -> void:
	_reset_paid_input()
	_prompt_pointers.clear()
	# Disarm Control presses, including an interrupted purchase confirmation.
	# Keep its action ID; the player can choose to confirm again after refocus.
	for button in _buttons:
		if not is_instance_valid(button):
			continue
		var was_disabled := button.disabled
		button.release_focus()
		button.disabled = true
		button.disabled = was_disabled


## Route once, before the normal fishing input. The button itself handles
## keyboard/assistive activation; owned pointer gestures never reach other GUI
## controls or fishing. Match the edge to the same device and touch index.
func wants_prompt_gui(event: InputEvent) -> bool:
	if not is_instance_valid(_prompt) or _opened:
		return false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		return _prompt_pointer(event, Vector3i(0, event.device, 0), event.position, true)
	if event is InputEventMouseMotion:
		return _prompt_pointer(event, Vector3i(0, event.device, 0), event.position, false)
	if event is InputEventScreenTouch:
		return _prompt_pointer(event, Vector3i(1, event.device, event.index), event.position, true)
	if event is InputEventScreenDrag:
		return _prompt_pointer(event, Vector3i(1, event.device, event.index), event.position, false)
	return false


func _prompt_at(at: Vector2) -> bool:
	return _offered and _prompt.is_visible_in_tree() and _prompt.get_global_rect().has_point(at)


func _prompt_pointer(event: InputEvent, channel: Vector3i, at: Vector2, edge: bool) -> bool:
	if edge and event.is_pressed():
		if _prompt_pointers.has(channel):
			_prompt_pointers[channel] = Vector2.INF
		elif _prompt_at(at):
			_prompt_pointers[channel] = at
	if not _prompt_pointers.has(channel):
		return false
	var start: Vector2 = _prompt_pointers[channel]
	var still_tap := not event.is_canceled() and start.is_finite() \
		and start.distance_squared_to(at) <= PROMPT_DRAG_RADIUS_SQ
	get_viewport().set_input_as_handled()
	if edge and not event.is_pressed():
		_prompt_pointers.erase(channel)
		# Godot also dispatches an emulated pointer for the same contact. Own
		# its events, but only the physical mouse or original touch can open.
		if still_tap and event.device != InputEvent.DEVICE_ID_EMULATION and _prompt_at(at):
			_request_open()
	elif not still_tap:
		_prompt_pointers[channel] = Vector2.INF
	return true


# Only the final paid button needs these stronger rules. Cancel and other
# Controls keep their ordinary native mouse, touch and keyboard behavior.
func _route_paid_pointer(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
		var main: bool = event.button_index == MOUSE_BUTTON_LEFT
		return _paid_pointer(event, Vector3i(0, event.device, event.button_index), event.position,
			true, main, event.double_click)
	if event is InputEventMouseMotion:
		return _paid_pointer(event, Vector3i(0, event.device, MOUSE_BUTTON_LEFT), event.position, false)
	if event is InputEventScreenTouch:
		return _paid_pointer(event, Vector3i(1, event.device, event.index), event.position,
			true, true, event.double_tap)
	if event is InputEventScreenDrag:
		return _paid_pointer(event, Vector3i(1, event.device, event.index), event.position, false)
	return false


func _paid_pointer(event: InputEvent, channel: Vector3i, at: Vector2, edge: bool,
		main := true, repeated := false) -> bool:
	var physical := event.device != InputEvent.DEVICE_ID_EMULATION
	if edge and event.is_pressed():
		if _paid_contacts.has(channel):
			# A second down cannot renew or complete an existing press.
			if physical:
				_paid_order = ""
			return _paid_contacts[channel]
		var owns := main and _confirm.is_visible_in_tree() and _confirm.get_global_rect().has_point(at)
		var another_contact := _paid_has_physical_contact()
		_paid_contacts[channel] = owns
		if physical:
			_paid_order = ""
			_paid_key_order = ""
			if owns and not _confirm.disabled and not another_contact and not repeated \
					and _paid_keys_down.is_empty() and not _action_id.is_empty():
				_paid_channel = channel
				_paid_order = _action_id
				_paid_start = at
				_paid_rect = _confirm.get_global_rect()
		return owns
	if not _paid_contacts.has(channel):
		return false
	var owned: bool = _paid_contacts[channel]
	var matching := not _paid_order.is_empty() and _paid_channel == channel
	if matching and (event.is_canceled() or not _paid_rect.has_point(at) \
			or not (_paid_start.distance_squared_to(at) <= PROMPT_DRAG_RADIUS_SQ)):
		_paid_order = ""
	if edge and not event.is_pressed():
		var complete := matching and not _paid_order.is_empty() and _paid_order == _action_id \
			and _confirm.is_visible_in_tree() and not _confirm.disabled and _confirm.get_global_rect() == _paid_rect
		_paid_contacts.erase(channel)
		if matching:
			_paid_order = ""
		if complete:
			_confirm_purchase()
	return owned


func _paid_has_physical_contact() -> bool:
	for channel in _paid_contacts:
		if channel.y != InputEvent.DEVICE_ID_EMULATION:
			return true
	return false


func _reset_paid_input() -> void:
	_paid_order = ""
	_paid_key_order = ""
	_paid_contacts.clear()


func _route_paid_accept(event: InputEventKey, key: int) -> bool:
	var channel := Vector2i(event.device, key)
	var was_down := _paid_keys_down.has(channel)
	var modal := _opened and not _sku.is_empty()
	var focused := modal and _confirm.is_visible_in_tree() and _confirm.has_focus()
	var mixed := modal and _paid_has_physical_contact()
	var unmodified := event.is_action("ui_accept", true) and not event.meta_pressed \
		and not event.ctrl_pressed and not event.alt_pressed
	if event.is_pressed():
		if not _opened and not _offered:
			return false
		var fresh_edge := not event.is_echo() and not was_down
		_paid_keys_down[channel] = true
		if not was_down:
			_paid_key_order = ""
		if mixed and unmodified:
			_paid_order = ""
		if focused and unmodified and fresh_edge and not mixed \
				and _paid_keys_down.size() == 1 and not _confirm.disabled:
			_paid_key_order = _action_id
			_paid_key_channel = channel
		return unmodified and (focused or mixed)
	_paid_keys_down.erase(channel)
	if _paid_key_channel == channel:
		var complete := was_down and focused and unmodified and not event.is_canceled() and not mixed \
			and not _confirm.disabled and not _paid_key_order.is_empty() and _paid_key_order == _action_id
		_paid_key_order = ""
		if complete:
			_confirm_purchase()
	return unmodified and (focused or mixed)


## Handle only named events; normal modifiers, Tab, and other GUI input still work.
## The caller must return before fishing input while screen == "shop".
func handle_input(event: InputEvent) -> bool:
	if _opened and not _sku.is_empty() and _route_paid_pointer(event):
		return true
	if not event is InputEventKey:
		return false
	var key := int(event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode)
	if key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] and _route_paid_accept(event, key):
		return true
	if event.meta_pressed or event.ctrl_pressed or event.alt_pressed:
		return false
	if not _opened:
		if not _offered or key != KEY_E:
			return false
		if event.pressed and not event.echo:
			_request_open()
		return true
	if event.keycode == KEY_ESCAPE:
		if event.pressed and not event.echo:
			if not _sku.is_empty():
				_cancel_confirmation()
			else:
				_request_exit()
		return true
	if desk_source.is_valid() and _sku.is_empty() and event.keycode in [KEY_PAGEUP, KEY_PAGEDOWN, KEY_Q, KEY_E]:
		if event.pressed and not event.echo:
			_turn_tab(1 if event.keycode in [KEY_PAGEDOWN, KEY_E] else -1)
		return true
	# ui_accept normally goes to the focused Control, never repeated keydown.
	if event.echo and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		return true
	return false


func _request_open() -> void:
	if _offered and not _opened:
		open_requested.emit()


func _request_exit() -> void:
	if not _opened or _closing or _busy:
		return
	_closing = true
	_dismiss_confirmation()
	clear_input()
	exit_requested.emit()


func _read_wallet() -> Dictionary:
	if is_instance_valid(_wallet):
		return _wallet.snapshot()
	return {"status": Wallet.UNINITIALIZED, "effective_loadout": Catalog.free_loadout()}


func _can_write(info: Dictionary) -> bool:
	return _permitted and info.get("status", "") == Wallet.READY and is_instance_valid(_wallet)


func _new_id() -> String:
	var bytes := Crypto.new().generate_random_bytes(16)
	return bytes.hex_encode() if bytes.size() == 16 else ""


func _arm(sku: String) -> void:
	if not _opened or _closing or _busy or not _sku.is_empty():
		return
	var info := _read_wallet()
	if not _can_write(info):
		_tell(_unavailable(info), true)
		return
	if not _can_buy(sku, info):
		return
	var token := _new_id()
	if token.is_empty():
		_tell("주문 번호를 만들지 못했어요. 잠시 후 다시 구입해 주세요.", true)
		return
	_sku = sku
	_action_id = token
	_retry_at = 0
	_confirm.text = "구입 확정"
	_confirm_note.text = "게임 포인트만 사용해요. 실제 결제는 없어요."
	_show_confirmation(info)
	_confirm.grab_focus()


func _can_buy(sku: String, info: Dictionary) -> bool:
	var cost := Catalog.price(sku)
	if cost < 0 or int(info["balance"]) < cost:
		return false
	if sku == Catalog.SHRIMP_PACK:
		return int(info["shrimp"]) <= Catalog.SHRIMP_STOCK_LIMIT - Catalog.SHRIMP_PER_PACK
	return sku == Catalog.REINFORCED_LINE and not bool(info["owns_reinforced"])


func _show_confirmation(info: Dictionary) -> void:
	var cost := Catalog.price(_sku)
	var header := "새우 미끼 %d개" % Catalog.SHRIMP_PER_PACK if _sku == Catalog.SHRIMP_PACK else "강화 낚싯줄"
	var after := "구입하면 새우 미끼를 선택할 수 있어요." if _sku == Catalog.SHRIMP_PACK else "구입하면 강화 낚싯줄을 바로 장착해요."
	_confirm_details.text = "%s 구입\n%d점 사용 / 남는 포인트 %d점\n%s" % [
		header, cost, int(info["balance"]) - cost, after]
	_confirm_layer.show()
	_refresh()


func _confirm_from_button() -> void:
	# Leave accessibility/other native activation available, but the owning
	# keyboard and pointer paths never depend on the stock pressed signal.
	if not _paid_has_physical_contact() and _paid_keys_down.is_empty():
		_confirm_purchase()


func _confirm_purchase() -> void:
	if not _opened or _closing or _busy or _sku.is_empty() or _action_id.is_empty():
		return
	if Time.get_ticks_msec() < _retry_at:
		return
	var info := _read_wallet()
	if not _can_write(info):
		_dismiss_confirmation()
		_tell(_unavailable(info), true)
		return
	var selected := _sku
	_paid_order = "" # No pending input may be reused after a wallet attempt.
	_paid_key_order = ""
	_busy = true
	var result := _wallet.buy(selected, _action_id)
	_busy = false
	var status: String = result.get("status", Wallet.INVALID)
	match status:
		Wallet.OK_STATUS, Wallet.DUPLICATE:
			_dismiss_confirmation()
			if status == Wallet.DUPLICATE:
				_tell("같은 주문은 이미 처리됐어요. 보유 수량을 확인해 주세요.")
			elif selected == Catalog.SHRIMP_PACK:
				_tell("새우 미끼 %d개를 받았어요." % Catalog.SHRIMP_PER_PACK)
			else:
				_tell("강화 낚싯줄을 구입하고 장착했어요.")
			loadout_changed.emit(_read_wallet())
		Wallet.UNSAVED:
			# Only a definitive non-commit may be retried in this dialog.
			# A fresh confirmation signal reuses the *same* action ID.
			_retry_at = Time.get_ticks_msec() + RETRY_GUARD_MS
			_confirm.text = "같은 주문 다시 저장"
			_confirm_note.text = "아직 차감되지 않았어요. 저장 공간을 확인하고 다시 눌러 주세요."
		_:
			_dismiss_confirmation()
			_tell(_action_notice(status), true)
	_refresh()


func _equip(bait: String, line: String, require_bait_stock := true) -> void:
	if not _opened or _closing or _busy or not _sku.is_empty():
		return
	var info := _read_wallet()
	if not _can_write(info):
		_tell(_unavailable(info), true)
		return
	if require_bait_stock and bait == Catalog.SHRIMP and int(info["shrimp"]) < 1:
		_tell("새우 미끼가 없어요. 기본 지렁이는 계속 쓸 수 있어요.", true)
		return
	_busy = true
	var result := _wallet.select_loadout(bait, line)
	_busy = false
	if result == Wallet.OK_STATUS or result == Wallet.DUPLICATE:
		_tell("장비를 선택했어요.")
		loadout_changed.emit(_read_wallet())
	else:
		_tell(_action_notice(result), true)


func _equip_bait(bait: String) -> void:
	var info := _read_wallet()
	_equip(bait, str(info.get("equipped_line", Catalog.STARTER_LINE)))


func _equip_line(line: String) -> void:
	var info := _read_wallet()
	# Preserve a desired shrimp preference when the player is switching line
	# while current shrimp is empty: the game's effective fallback stays worm.
	var bait := str(info.get("desired_bait", Catalog.WORM))
	_equip(bait,line,false)


func _cancel_confirmation() -> void:
	if _busy or _sku.is_empty():
		return
	_dismiss_confirmation()
	_refresh()
	_back.grab_focus()


func _dismiss_confirmation() -> void:
	_reset_paid_input()
	_sku = ""
	_action_id = ""
	_retry_at = 0
	if is_instance_valid(_confirm_layer):
		_confirm_layer.hide()


func _tell(text: String, is_error := false) -> void:
	_notice = text
	_notice_is_error = is_error
	_refresh()


func _unavailable(info: Dictionary) -> String:
	if not _permitted and _access_reason=="unowned":
		return "이 실행 환경에서는 상점 저장이 지원되지 않아요. 기본 장비로는 계속 낚시할 수 있어요."
	if not _permitted and _access_reason=="blocked":
		return "상점 기록을 확인할 수 없어요. 기록을 지우지 말고 저장 가능한 창에서 다시 열어 주세요."
	match str(info.get("status", Wallet.UNINITIALIZED)):
		Wallet.UNINITIALIZED:
			return "상점 기록을 아직 시작하지 않았어요. 지렁이와 기본 낚싯줄은 계속 쓸 수 있어요."
		Wallet.DEGRADED, Wallet.STALE, Wallet.INVALID:
			return "상점 기록을 확인할 수 없어요. 기록을 지우지 말고 저장 가능한 창에서 다시 열어 주세요."
	return "이 창에서는 상점 기록을 저장할 수 없어요. 구매하려면 저장 가능한 창에서 다시 열어 주세요."


func _action_notice(status: String) -> String:
	match status:
		Wallet.UNCERTAIN:
			return "저장 결과를 확인할 수 없어요. 다시 구입하지 말고 상점을 닫은 뒤 보유 내역을 확인해 주세요."
		Wallet.STALE, Wallet.DEGRADED:
			return "상점 기록이 달라졌어요. 상점을 닫고 기록을 다시 열어 주세요."
		Wallet.UNSAVED:
			return "장비 선택을 저장하지 못했어요. 저장 공간을 확인해 주세요."
		Wallet.LIMIT:
			return "상점 기록이 꽉 찼어요. 기본 장비로 낚시를 계속할 수 있어요."
		"insufficient_credits":
			return "포인트가 부족해요. 물고기를 보관하거나 수족관에 넣어 보세요."
		"already_owned":
			return "이미 보유한 낚싯줄이에요. 장비 목록에서 장착할 수 있어요."
		"bait_capacity":
			return "새우 미끼가 가득 찼어요. 낚시에 사용한 다음 다시 구입해 주세요."
		"item_not_owned":
			return "아직 보유하지 않은 낚싯줄이에요."
	return "상점에서 처리하지 못했어요. 보유 내역을 확인하고 다시 선택해 주세요."


func _refresh() -> void:
	if not _opened or not is_instance_valid(_balance):
		return
	var info := _read_wallet()
	var ready: bool = info.get("status", "") == Wallet.READY
	var writable := _can_write(info)
	var shopping := writable and not _busy and _sku.is_empty()
	var effective: Dictionary = info.get("effective_loadout", Catalog.free_loadout()) if writable else Catalog.free_loadout()
	var legacy := not writable and _access_reason == "unowned" and not _legacy_bait_display.is_empty()
	var shrimp := int(info["shrimp"]) if ready else -1
	var credits := int(info["balance"]) if ready else 0
	var line_owned := ready and bool(info.get("owns_reinforced", false))
	var worm_on: bool = effective["bait"] == Catalog.WORM
	var starter_on: bool = effective["line"] == Catalog.STARTER_LINE
	_balance.text = "%d점" % credits if ready else "확인할 수 없음"
	_summary.text = "모은 포인트 %d점 / 사용 %d점" % [int(info["earned"]), int(info["spent"])] if ready else "물고기를 보관하거나 수족관에 넣으면 게임 포인트를 모을 수 있어요."
	_details["worm"].text = "무료, 제한 없음"
	_details["shrimp"].text = "보유 %d/%d개 (한 팩 %d개)" % [shrimp,Catalog.SHRIMP_STOCK_LIMIT,Catalog.SHRIMP_PER_PACK] if ready else "보유 수량을 확인할 수 없어요."
	_details["starter"].text = "무료 (줄 강도 %d)" % Catalog.STARTER_STRENGTH
	_details["line"].text = "보유 중 (줄 강도 %d)" % Catalog.REINFORCED_STRENGTH if line_owned else "줄 강도 %d → %d" % [Catalog.STARTER_STRENGTH,Catalog.REINFORCED_STRENGTH]
	_button_state(_worm_equip,"장착 중" if worm_on else "장착",shopping and not worm_on)
	_button_state(_starter_equip,"장착 중" if starter_on else "장착",shopping and not starter_on)
	_button_state(_shrimp_equip,"장착" if worm_on else "장착 중",shopping and worm_on and shrimp>0)
	_button_state(_shrimp_buy,"%d점에 구입" % Catalog.price(Catalog.SHRIMP_PACK),shopping and _can_buy(Catalog.SHRIMP_PACK,info))
	_line_buy.visible = not line_owned
	_line_equip.visible = line_owned
	_button_state(_line_buy,"%d점에 구입" % Catalog.price(Catalog.REINFORCED_LINE),shopping and _can_buy(Catalog.REINFORCED_LINE,info))
	_button_state(_line_equip,"장착" if starter_on else "장착 중",shopping and line_owned and starter_on)
	if legacy:
		var free_worm := _legacy_bait_display == Catalog.WORM
		# Neither of the two on these shelves.
		var free_minnow := not Catalog.valid_bait(_legacy_bait_display)
		var bait_name: String = Baits.WORDS[_legacy_bait_display] + " 미끼"
		var inactive := "미사용" if free_minnow else "B로 변경"
		_summary.text = "무료 %s (기본 낚싯줄)" % bait_name
		_details["shrimp"].text = "낚시터에서 B를 눌러 지렁이나 새우로 바꿔요" if free_minnow else "기존 무료 미끼 (낚시터에서 B로 전환)"
		_button_state(_worm_equip,"사용 중" if free_worm else inactive,false)
		_button_state(_shrimp_equip,inactive if free_worm or free_minnow else "사용 중",false)
		_button_state(_shrimp_buy,"구입 불가",false)

	var text := _notice
	if text.is_empty():
		text = _unavailable(info) if not writable else (
			"가방 보관 +%d점 / 수족관 입수 +%d점 / 방생 보상 없음" % [
				Catalog.receipt_value("bag"),Catalog.receipt_value("tank")])
	_status.text = text
	_status.add_theme_color_override(&"font_color", ALERT if _notice_is_error or not writable else MUTED)
	_back.disabled = _busy or not _sku.is_empty()
	_confirm.disabled = _busy or not writable
	_cancel.disabled = _busy


func _button_state(button: Button, label: String, enabled: bool) -> void:
	button.text = label
	button.disabled = not enabled


func _button(name_: StringName, label: String, primary := false) -> Button:
	var control := Button.new()
	control.name = name_
	control.text = label
	control.custom_minimum_size = Vector2(128,51)
	control.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	control.add_theme_font_override(&"font",FONT)
	control.add_theme_font_size_override(&"font_size",21)
	Kit.dress(control, "leather" if primary else "wood")
	_buttons.append(control)
	return control


func _label(words: String, size: int, ink: Color, wrap := true) -> Label:
	var l := Label.new()
	l.text = words
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override(&"font",FONT)
	l.add_theme_font_size_override(&"font_size",size)
	l.add_theme_color_override(&"font_color",ink)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _inset(panel: PanelContainer, pixels: int) -> MarginContainer:
	var m := MarginContainer.new()
	for side in [&"margin_top",&"margin_right",&"margin_bottom",&"margin_left"]:
		m.add_theme_constant_override(side,pixels)
	panel.add_child(m)
	return m


func _card(id: String, title: String, primary: Button, secondary: Button = null) -> void:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override(&"panel",Kit.roomy("paper",Vector2(6,2)))
	_cards.add_child(panel)
	_item_cards[id] = panel
	var inset := _inset(panel,12)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation",10)
	inset.add_child(row)
	var picture := TextureRect.new()
	picture.texture = Kit.icon({"worm": "worm", "shrimp": "shrimp", "starter": "line", "line": "line_strong"}.get(id, "float"))
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = Vector2(58,58)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_pictures.append(picture)
	row.add_child(picture)
	var description := VBoxContainer.new()
	description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	description.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(description)
	var card_title := _label(title,25,Kit.INK)
	_card_titles.append(card_title)
	description.add_child(card_title)
	var detail := _label("",19,Kit.INK_SOFT)
	description.add_child(detail)
	_details[id] = detail
	var actions := VBoxContainer.new()
	actions.add_theme_constant_override(&"separation",5)
	row.add_child(actions)
	actions.add_child(primary)
	if secondary != null:
		actions.add_child(secondary)


func _build(canvas: CanvasLayer) -> void:
	_root = Control.new()
	_root.name = &"StationShopUI"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_prompt = _button(&"StationCounterPrompt","관리소 들어가기 (E)",true)
	_prompt.button_mask = 0 # Pointer input is owned by wants_prompt_gui().
	_prompt.visible = false
	_prompt.pressed.connect(_request_open)
	_root.add_child(_prompt)
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt.offset_left = -144
	_prompt.offset_right = 144
	_prompt.offset_top = -124
	_prompt.offset_bottom = -65

	_backdrop = ColorRect.new()
	_backdrop.name = &"StationShopPanel"
	_backdrop.color = Color("0a1513cc")
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_backdrop)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.hide()

	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override(&"panel",Kit.skin("board"))
	_backdrop.add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var base := VBoxContainer.new()
	_body = base
	_main_inset = _inset(_panel,18)
	_main_inset.add_child(base)

	var head := HBoxContainer.new()
	head.add_theme_constant_override(&"separation",12)
	base.add_child(head)
	var heading := VBoxContainer.new()
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(heading)
	_heading = _label("산빛 관리소",34,CREAM)
	_subheading = _label("낚시용품 / 실제 결제 없음",17,GOLD)
	heading.add_child(_heading)
	heading.add_child(_subheading)
	_back = _button(&"StationReturn","닫기  Esc")
	_back.pressed.connect(_request_exit)
	_back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_back)

	_tabs = HBoxContainer.new()
	_tabs.name = &"StationTabs"
	_tabs.add_theme_constant_override(&"separation",7)
	_tabs.visible = false
	base.add_child(_tabs)
	for tab in TABS:
		var turn := _button(StringName("Tab_"+tab[0]),tab[1])
		turn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		turn.pressed.connect(show_tab.bind(tab[0]))
		_tabs.add_child(turn)
		_tab_buttons[tab[0]] = turn
	_desk = ScrollContainer.new()
	_desk.name = &"StationDesk"
	_desk.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_desk.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_desk.visible = false
	base.add_child(_desk)
	_desk_rows = VBoxContainer.new()
	_desk_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_desk_rows.add_theme_constant_override(&"separation",7)
	_desk.add_child(_desk_rows)
	_links = HBoxContainer.new()
	_links.add_theme_constant_override(&"separation",7)
	_links.visible = false
	base.add_child(_links)
	for link in LINKS:
		var go := _button(StringName("Go_"+link[0]),link[1],true)
		go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		go.pressed.connect(func() -> void: go_requested.emit(link[0]))
		_links.add_child(go)

	var credits := VBoxContainer.new()
	credits.add_theme_constant_override(&"separation",2)
	base.add_child(credits)
	var wallet_row := HBoxContainer.new()
	_wallet_caption = _label("게임 포인트  ",20,MUTED,false)
	wallet_row.add_child(_wallet_caption)
	_balance = _label("",28,GOLD,false)
	_balance.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_balance.name = &"StationBalance"
	wallet_row.add_child(_balance)
	credits.add_child(wallet_row)
	_summary = _label("",17,MUTED)
	credits.add_child(_summary)

	var scroll := ScrollContainer.new()
	scroll.name = &"StationProducts"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	base.add_child(scroll)
	_cards = GridContainer.new()
	_cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards.add_theme_constant_override(&"h_separation",9)
	_cards.add_theme_constant_override(&"v_separation",9)
	scroll.add_child(_cards)
	_worm_equip = _button(&"EquipWorm","장착")
	_worm_equip.pressed.connect(func() -> void: _equip_bait(Catalog.WORM))
	_card("worm","지렁이 미끼",_worm_equip)
	_shrimp_buy = _button(&"BuyShrimp","구입",true)
	_shrimp_buy.pressed.connect(func() -> void: _arm(Catalog.SHRIMP_PACK))
	_shrimp_equip = _button(&"EquipShrimp","장착")
	_shrimp_equip.pressed.connect(func() -> void: _equip_bait(Catalog.SHRIMP))
	_card("shrimp","새우 미끼",_shrimp_buy,_shrimp_equip)
	_starter_equip = _button(&"EquipStarter","장착")
	_starter_equip.pressed.connect(func() -> void: _equip_line(Catalog.STARTER_LINE))
	_card("starter","기본 낚싯줄",_starter_equip)
	_line_buy = _button(&"BuyReinforced","구입",true)
	_line_buy.pressed.connect(func() -> void: _arm(Catalog.REINFORCED_LINE))
	_line_equip = _button(&"EquipReinforced","장착")
	_line_equip.pressed.connect(func() -> void: _equip_line(Catalog.REINFORCED_LINE))
	_card("line","강화 낚싯줄",_line_buy,_line_equip)
	_status = _label("",19,MUTED)
	_status.name = &"StationNotice"
	base.add_child(_status)
	_goods = [credits,scroll,_status]

	_confirm_layer = ColorRect.new()
	_confirm_layer.color = Color("0d1712da")
	_confirm_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.add_child(_confirm_layer)
	_confirm_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_confirm_layer.hide()
	_confirm_panel = PanelContainer.new()
	_confirm_panel.add_theme_stylebox_override(&"panel",Kit.roomy("paper",Vector2(14,10)))
	_confirm_layer.add_child(_confirm_panel)
	_confirm_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var confirm_content := VBoxContainer.new()
	confirm_content.add_theme_constant_override(&"separation",12)
	_inset(_confirm_panel,18).add_child(confirm_content)
	_confirm_details = _label("",23,Kit.INK)
	confirm_content.add_child(_confirm_details)
	_confirm_note = _label("",18,Kit.INK_WARM)
	confirm_content.add_child(_confirm_note)
	var choices := HBoxContainer.new()
	choices.add_theme_constant_override(&"separation",10)
	confirm_content.add_child(choices)
	_cancel = _button(&"CancelShopPurchase","취소")
	_cancel.pressed.connect(_cancel_confirmation)
	_cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choices.add_child(_cancel)
	_confirm = _button(&"ConfirmShopPurchase","구입 확정",true)
	_confirm.button_mask = 0 # The shop routes deliberate pointer taps above.
	_confirm.pressed.connect(_confirm_from_button)
	_confirm.focus_exited.connect(func() -> void: _paid_key_order = "")
	_confirm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choices.add_child(_confirm)


func _layout() -> void:
	if not is_instance_valid(_panel):
		return
	var space := get_viewport().get_visible_rect().size
	var physical := get_window().size
	var scale_hint := clampf(minf(float(physical.x)/maxf(1.0,space.x),float(physical.y)/maxf(1.0,space.y)),.22,1.0)
	var font_boost := clampf(.62/scale_hint,1.0,2.25) if _touch_layout else 1.0
	var max_width := clampf(572.0/scale_hint,842.0,1270.0) if _touch_layout else 980.0
	var max_height := clampf(340.0/scale_hint,590.0,1200.0) if _touch_layout else 660.0
	var panel_width := minf(max_width, maxf(262.0, space.x - 26.0))
	var panel_height := minf(max_height, maxf(264.0, space.y - 24.0))
	# Raw short clients need a smaller fixed ledger/header so the scrollable
	# catalogue retains room without driving the panel outside the viewport.
	var compact := space.y < 460.0
	var narrow := panel_width < 520.0
	var small := compact or narrow
	for side in [&"margin_top",&"margin_right",&"margin_bottom",&"margin_left"]:
		_main_inset.add_theme_constant_override(side,10 if small else 18)
	_body.add_theme_constant_override(&"separation",6 if small else 10)
	_heading.add_theme_font_size_override(&"font_size",roundi((25 if small else 34)*font_boost))
	_subheading.add_theme_font_size_override(&"font_size",roundi((14 if small else 17)*font_boost))
	_wallet_caption.add_theme_font_size_override(&"font_size",roundi((16 if small else 20)*font_boost))
	_balance.add_theme_font_size_override(&"font_size",roundi((22 if small else 28)*font_boost))
	_summary.add_theme_font_size_override(&"font_size",roundi((14 if small else 17)*font_boost))
	_status.add_theme_font_size_override(&"font_size",roundi((15 if small else 19)*font_boost))
	_confirm_details.add_theme_font_size_override(&"font_size",roundi(23*font_boost))
	_confirm_note.add_theme_font_size_override(&"font_size",roundi(18*font_boost))
	for card in _card_titles:
		card.add_theme_font_size_override(&"font_size",roundi(25*font_boost))
	for detail in _details.values():
		detail.add_theme_font_size_override(&"font_size",roundi(19*font_boost))
	var target_height := clampf(45.0/scale_hint,51.0,165.0) if _touch_layout else 51.0
	var target_width := clampf(92.0/scale_hint,128.0,300.0) if _touch_layout else 128.0
	for button in _buttons:
		button.custom_minimum_size = Vector2(target_width,target_height)
		button.add_theme_font_size_override(&"font_size",roundi(21*font_boost))
	if narrow:
		_back.custom_minimum_size.x = 100.0
		_back.add_theme_font_size_override(&"font_size",17)
	if not _touch_layout:
		_back.custom_minimum_size.y = 42.0 if compact else 51.0
	else:
		_prompt.offset_bottom = -65.0
		_prompt.offset_top = -65.0 - target_height
	_panel.offset_left = -panel_width*.5
	_panel.offset_right = panel_width*.5
	_panel.offset_top = -panel_height*.5
	_panel.offset_bottom = panel_height*.5
	_cards.columns = 2 if panel_width>=700.0 and (not _touch_layout or panel_width*scale_hint>=490.0) else 1
	# The board's room leaves a narrow window little width: drop the card
	# pictures and let the wallet caption wrap so the panel stays on screen.
	for picture in _card_pictures:
		picture.visible = not narrow
	_wallet_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if narrow else TextServer.AUTOWRAP_OFF
	_balance.clip_text = narrow
	var dialog_max_width := clampf(360.0/scale_hint,466.0,1240.0) if _touch_layout else 466.0
	var dialog_max_height := clampf(206.0/scale_hint,282.0,745.0) if _touch_layout else 282.0
	var dialog_width := minf(dialog_max_width, maxf(280.0, space.x - 18.0))
	var dialog_height := minf(dialog_max_height, maxf(246.0, space.y - 20.0))
	_confirm_panel.offset_left = -dialog_width*.5
	_confirm_panel.offset_right = dialog_width*.5
	_confirm_panel.offset_top = -dialog_height*.5
	_confirm_panel.offset_bottom = dialog_height*.5
