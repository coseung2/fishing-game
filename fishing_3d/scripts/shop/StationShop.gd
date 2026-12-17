extends Node
## Presentation and deliberate shop actions only. The game adapter owns reach,
## active-profile authorization, wallet activation, and all fishing behavior.
signal open_requested
signal exit_requested
signal loadout_changed(snapshot: Dictionary)

const Catalog := preload("res://scripts/shop/ShopCatalog.gd")
# Display-only legacy selection, never a wallet SKU or loadout.
const LEGACY_MINNOW := "minnow"
const Wallet := preload("res://scripts/shop/ShopWallet.gd")
const FONT := preload("res://Gowun.ttf")
const CREAM := Color("fff0d5")
const MUTED := Color("b8c6be")
const GOLD := Color("e8ba77")
const ALERT := Color("ffcd98")
const RETRY_GUARD_MS := 300
const PROMPT_DRAG_RADIUS_SQ := 64.0 # Eight logical viewport pixels.
const PAID_DOM_KEYS := {"Enter": KEY_ENTER, "NumpadEnter": KEY_KP_ENTER, "Space": KEY_SPACE}
const POINTS_PHASES := ["off", "initializing", "activation_required", "ready", "pending", "blocked"]
const POINTS_BUY := "buy_line"
const POINTS_EQUIP := "equip_line"

# Points is a separate, explicitly bound presentation path. The world
# adapter pushes only the trusted controller's last acknowledged projection.
var _points_bound := false
var _points_buy: Callable
var _points_equip: Callable
var _points_phase := "off"
var _points_available := false
var _points_unknown := false
var _points_wallet: Dictionary = {}
var _points_draft := ""
var _points_line := ""
var _points_draft_generation := -1
var _points_inflight := ""
var _points_inflight_line := ""
var _points_inflight_generation := -1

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
var _prompt_web_canvas: JavaScriptObject
var _prompt_web_cancel: JavaScriptObject
# Each entry persists to its own release. The bool records whether the
# press began on the paid button, even after the purchase gesture is canceled.
var _paid_contacts: Dictionary[Vector3i, bool] = {}
var _paid_channel := Vector3i.ZERO
var _paid_order := ""
var _paid_start := Vector2.ZERO
var _paid_rect := Rect2()
var _paid_web_canvas: JavaScriptObject
var _paid_web_cancel: JavaScriptObject
# Track actual keyboard edges even before Buy hands focus to Confirm.
# Godot Web echo information is not enough to distinguish those repeats.
var _paid_keys_down: Dictionary[Vector2i, bool] = {}
var _paid_key_channel := Vector2i.ZERO
var _paid_key_order := ""
var _paid_web_key_canvas: JavaScriptObject
var _paid_web_keydown: JavaScriptObject
var _paid_dom_fresh_keys: Dictionary[int, String] = {}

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
var _buttons: Array[Button] = []


func _ready() -> void:
	get_window().focus_exited.connect(clear_input)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		clear_input()


func _exit_tree() -> void:
	_stop_prompt_touch_cancel()
	_reset_paid_input()
	_stop_paid_web_keydown()
	if is_instance_valid(_root):
		_root.queue_free()


func setup(canvas: CanvasLayer, wallet: Wallet) -> void:
	if is_instance_valid(_root):
		return
	_wallet = null if _points_bound else wallet
	_touch_layout = DisplayServer.is_touchscreen_available()
	_build(canvas)
	get_viewport().size_changed.connect(_layout)
	_layout()
	_refresh()


## Bind at most once, while closed. Neither port may be used from an
## unbound/export-default storefront or from a stock Control signal.
func configure_points_port(buy: Callable, equip: Callable) -> bool:
	if _points_bound or _opened or not buy.is_valid() or not equip.is_valid():
		return false
	_points_bound = true
	_points_buy = buy
	_points_equip = equip
	_wallet = null
	_permitted = false
	_dismiss_confirmation()
	_refresh()
	return true


func set_points_view(view: Dictionary, confirmation: Dictionary = {}) -> void:
	if not _points_bound:
		return
	var phase: Variant = view.get("phase")
	var wallet := _points_projection(view.get("wallet"))
	var allowed: Variant = view.get("can_transact")
	var unknown: Variant = view.get("outcome_unknown")
	var expected_line: String = wallet.get("equipped_line", Catalog.STARTER_LINE) if phase == "ready" else Catalog.STARTER_LINE
	var valid: bool = phase is String and phase in POINTS_PHASES and allowed is bool and unknown is bool \
		and view.get("shrimp_available") is bool and not view["shrimp_available"] \
		and view.get("wallet") is Dictionary and (view["wallet"].is_empty() or not wallet.is_empty()) \
		and view.get("cast_loadout") == Catalog.loadout(Catalog.WORM, expected_line) \
		and (not allowed or (phase == "ready" and not unknown and not wallet.is_empty())) \
		and (phase != "ready" or allowed)
	if valid and not wallet.is_empty() and not _points_wallet.is_empty():
		valid = wallet.generation > _points_wallet.generation or wallet == _points_wallet
	if valid and not wallet.is_empty():
		_points_wallet = wallet
	_points_phase = phase if valid else "blocked"
	_points_available = valid and allowed and _points_buy.is_valid() and _points_equip.is_valid()
	_points_unknown = (valid and unknown) or (_points_phase == "blocked" and not _points_inflight.is_empty())
	if not _points_draft.is_empty() and (
			not _points_action_ready(_points_draft, _points_line) or _points_wallet.generation != _points_draft_generation):
		_dismiss_confirmation()
	_accept_points_confirmation(confirmation)
	_refresh()


func _points_projection(raw: Variant) -> Dictionary:
	if not raw is Dictionary or raw.get("status") != "ready":
		return {}
	for field in ["generation", "balance", "earned", "spent"]:
		if not raw.get(field) is int or raw[field] < 0:
			return {}
	var owns: Variant = raw.get("owns_reinforced")
	var line: Variant = raw.get("equipped_line")
	if not owns is bool or not line is String or not Catalog.valid_line(line) \
			or not raw.get("shrimp") is int or raw["shrimp"] != 0 or raw.get("desired_bait") != Catalog.WORM \
			or raw["earned"] - raw["spent"] != raw["balance"] or (not owns and line != Catalog.STARTER_LINE):
		return {}
	# Own scalar copies only, never the supplied Dictionary or a Wallet.
	return {"generation": raw["generation"], "balance": raw["balance"],
		"owns_reinforced": owns, "equipped_line": line}


func _accept_points_confirmation(event: Dictionary) -> void:
	if _points_inflight.is_empty() or _points_phase != "ready" or not _points_available or _points_unknown \
			or _points_wallet.is_empty() or event.get("kind") != _points_inflight \
			or not event.get("generation") is int or event["generation"] != _points_wallet.generation \
			or event["generation"] <= _points_inflight_generation or not event.get("id") is String \
			or event["id"].length() != 32:
		return
	for c: String in event["id"]:
		if c not in "0123456789abcdef":
			return
	var purchased := _points_inflight == POINTS_BUY
	if purchased:
		if not _points_wallet.owns_reinforced or _points_wallet.equipped_line != Catalog.REINFORCED_LINE:
			return
	elif event.get("line") != _points_inflight_line or _points_wallet.equipped_line != _points_inflight_line:
		return
	_clear_points_inflight()
	if _opened:
		_notice = "저장이 확인됐어요. 강화 낚싯줄을 구입하고 장착했어요." if purchased \
			else "저장이 확인됐어요. 낚싯줄을 바꿨어요."
		_notice_is_error = false


func _clear_points_inflight() -> void:
	_points_inflight = ""
	_points_inflight_line = ""
	_points_inflight_generation = -1


func set_wallet(wallet: Wallet) -> void:
	if _points_bound or _wallet == wallet:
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
	var next := bait if Catalog.valid_bait(bait) or bait == LEGACY_MINNOW else ""
	if next == _legacy_bait_display:
		return
	_legacy_bait_display = next
	_refresh()


func set_writes_allowed(allowed: bool) -> void:
	if _points_bound or allowed == _permitted:
		return
	_permitted = allowed
	if not allowed:
		_dismiss_confirmation()
	_refresh()


## The caller establishes distance, facing, screen, and an idle fishing rod.
## Becoming offered never opens the shop or mutates wallet/storage.
func set_offered(offered: bool) -> void:
	if _offered and not offered:
		for channel in _prompt_pointers:
			_prompt_pointers[channel] = Vector2.INF
		_stop_prompt_touch_cancel()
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
		_back.grab_focus()


func clear_input() -> void:
	_reset_paid_input()
	if OS.has_feature("web"):
		# The lost canvas might never see KeyUp. The modal's DOM witness
		# distinguishes a truly fresh press from a key still repeating.
		_paid_keys_down.clear()
	_prompt_pointers.clear()
	_stop_prompt_touch_cancel()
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
	var web_touch := edge and channel.x == 1 and channel.y != InputEvent.DEVICE_ID_EMULATION \
		and OS.has_feature("web")
	if edge and event.is_pressed():
		if _prompt_pointers.has(channel):
			_prompt_pointers[channel] = Vector2.INF
		elif _prompt_at(at):
			var can_tap := not web_touch or _watch_prompt_touch_cancel()
			_prompt_pointers[channel] = at if can_tap else Vector2.INF
	if not _prompt_pointers.has(channel):
		return false
	var start: Vector2 = _prompt_pointers[channel]
	var still_tap := not event.is_canceled() and start.is_finite() \
		and start.distance_squared_to(at) <= PROMPT_DRAG_RADIUS_SQ
	get_viewport().set_input_as_handled()
	if edge and not event.is_pressed():
		_prompt_pointers.erase(channel)
		if web_touch:
			_stop_prompt_touch_cancel_if_idle()
		# Godot also dispatches an emulated pointer for the same contact. Own
		# its events, but only the physical mouse or original touch can open.
		if still_tap and event.device != InputEvent.DEVICE_ID_EMULATION and _prompt_at(at):
			_request_open()
	elif not still_tap:
		_prompt_pointers[channel] = Vector2.INF
	return true


# Godot 4.6.1 Web sends touchcancel as an ordinary up. Observe the exact
# canvas in capture phase before Godot's listener, without changing dispatch.
func _watch_prompt_touch_cancel() -> bool:
	if _prompt_web_cancel != null:
		return true
	var document := JavaScriptBridge.get_interface("document")
	if document == null:
		return false
	_prompt_web_canvas = document.getElementById("canvas")
	if _prompt_web_canvas == null or String(_prompt_web_canvas.tagName) != "CANVAS":
		_prompt_web_canvas = null
		return false
	_prompt_web_cancel = JavaScriptBridge.create_callback(_cancel_prompt_web_touches)
	var passive_capture: JavaScriptObject = JavaScriptBridge.create_object("Object")
	if _prompt_web_cancel == null or passive_capture == null:
		_stop_prompt_touch_cancel()
		return false
	passive_capture.capture = true
	passive_capture.passive = true
	_prompt_web_canvas.addEventListener("touchcancel", _prompt_web_cancel, passive_capture)
	return true


func _cancel_prompt_web_touches(args: Array) -> void:
	if args.is_empty() or not bool(args[0].isTrusted):
		return
	var changed: JavaScriptObject = args[0].changedTouches
	if changed == null:
		return
	for i in range(int(changed.length)):
		var index := int(changed.item(i).identifier)
		for channel in _prompt_pointers:
			if channel.x == 1 and channel.y != InputEvent.DEVICE_ID_EMULATION and channel.z == index:
				_prompt_pointers[channel] = Vector2.INF


func _stop_prompt_touch_cancel_if_idle() -> void:
	for channel in _prompt_pointers:
		if channel.x == 1 and channel.y != InputEvent.DEVICE_ID_EMULATION:
			return
	_stop_prompt_touch_cancel()


func _stop_prompt_touch_cancel() -> void:
	if _prompt_web_canvas != null and _prompt_web_cancel != null:
		_prompt_web_canvas.removeEventListener("touchcancel", _prompt_web_cancel, true)
	_prompt_web_canvas = null
	_prompt_web_cancel = null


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
					and _paid_keys_down.is_empty() and not _action_id.is_empty() \
					and (not OS.has_feature("web") or _watch_paid_cancel()):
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
		if not _paid_has_physical_contact():
			_stop_paid_cancel()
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
	_paid_dom_fresh_keys.clear()
	_paid_contacts.clear()
	_stop_paid_cancel()


# Godot 4.6.1 Web makes touchcancel indistinguishable from the normal up.
# Observe both DOM cancellation paths before engine dispatch. Sticky
# invalidation keeps the raw and emulated releases owned, without stopping DOM input.
func _find_paid_web_canvas() -> JavaScriptObject:
	var document := JavaScriptBridge.get_interface("document")
	if document == null:
		return null
	var found: JavaScriptObject = document.getElementById("canvas")
	return found if found != null and String(found.tagName) == "CANVAS" else null


func _watch_paid_cancel() -> bool:
	if _paid_web_cancel != null:
		return true
	_paid_web_canvas = _find_paid_web_canvas()
	if _paid_web_canvas == null:
		return false
	_paid_web_cancel = JavaScriptBridge.create_callback(_cancel_paid_web_press)
	var passive_capture: JavaScriptObject = JavaScriptBridge.create_object("Object")
	if _paid_web_cancel == null or passive_capture == null:
		_stop_paid_cancel()
		return false
	passive_capture.capture = true
	passive_capture.passive = true
	_paid_web_canvas.addEventListener("pointercancel", _paid_web_cancel, passive_capture)
	_paid_web_canvas.addEventListener("touchcancel", _paid_web_cancel, passive_capture)
	return true


func _cancel_paid_web_press(_args: Array) -> void:
	_paid_order = ""


func _stop_paid_cancel() -> void:
	if _paid_web_canvas != null and _paid_web_cancel != null:
		_paid_web_canvas.removeEventListener("pointercancel", _paid_web_cancel, true)
		_paid_web_canvas.removeEventListener("touchcancel", _paid_web_cancel, true)
	_paid_web_canvas = null
	_paid_web_cancel = null


# Capture only trusted *new* DOM keydown on the exact canvas while the modal
# is visible. No browser handler authorizes a purchase or changes event flow.
func _start_paid_web_keydown() -> void:
	if not OS.has_feature("web") or _paid_web_keydown != null:
		return
	_paid_web_key_canvas = _find_paid_web_canvas()
	if _paid_web_key_canvas == null:
		return
	_paid_web_keydown = JavaScriptBridge.create_callback(_observe_paid_web_keydown)
	var passive_capture: JavaScriptObject = JavaScriptBridge.create_object("Object")
	if _paid_web_keydown == null or passive_capture == null:
		_stop_paid_web_keydown()
		return
	passive_capture.capture = true
	passive_capture.passive = true
	_paid_web_key_canvas.addEventListener("keydown", _paid_web_keydown, passive_capture)


func _observe_paid_web_keydown(args: Array) -> void:
	if args.is_empty() or _action_id.is_empty() or not _confirm.has_focus():
		return
	var edge := args[0] as JavaScriptObject
	if edge == null or not bool(edge.isTrusted) or bool(edge.repeat):
		return
	var key := int(PAID_DOM_KEYS.get(String(edge.code), KEY_NONE))
	if key != KEY_NONE:
		# Web buffers key events until the frame input pass. A repeat that
		# reaches the canvas before that pass must not clear the first down.
		_paid_dom_fresh_keys[key] = _action_id


func _stop_paid_web_keydown() -> void:
	if _paid_web_key_canvas != null and _paid_web_keydown != null:
		_paid_web_key_canvas.removeEventListener("keydown", _paid_web_keydown, true)
	_paid_web_key_canvas = null
	_paid_web_keydown = null
	_paid_dom_fresh_keys.clear()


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
		if modal and OS.has_feature("web"):
			# A later real DOM down proves release even if only the previous
			# (blurred) up was lost. Repeat never earns this one-use witness.
			if not event.is_echo():
				fresh_edge = _paid_dom_fresh_keys.get(key, "") == _action_id and not _action_id.is_empty()
				_paid_dom_fresh_keys.erase(key)
			else:
				fresh_edge = false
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
	_paid_dom_fresh_keys.erase(key)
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
	if _points_bound:
		if sku == Catalog.REINFORCED_LINE:
			_arm_points(POINTS_BUY, Catalog.REINFORCED_LINE)
		return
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
	_start_paid_web_keydown()
	_refresh()


func _confirm_from_button() -> void:
	# Leave accessibility/other native activation available, but the owning
	# keyboard and pointer paths never depend on the stock pressed signal.
	if not _points_bound and not _paid_has_physical_contact() and _paid_keys_down.is_empty():
		_confirm_purchase()


func _confirm_purchase() -> void:
	if not _opened or _closing or _busy or _sku.is_empty() or _action_id.is_empty():
		return
	if _points_bound:
		_submit_points()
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


func _arm_points(kind: String, line: String) -> void:
	if not _opened or _closing or not _sku.is_empty() or not _points_action_ready(kind, line):
		return
	var draft_id := _new_id()
	if draft_id.is_empty():
		_tell("확인 화면을 열지 못했어요. 잠시 후 다시 선택해 주세요.", true)
		return
	_points_draft = kind
	_points_line = line
	_points_draft_generation = _points_wallet.generation
	_sku = Catalog.REINFORCED_LINE  # Only a local modal marker; never sent to the port.
	_action_id = draft_id
	_notice = ""
	var purchase := kind == POINTS_BUY
	_confirm.text = "구입 확정" if purchase else "장착 확정"
	if purchase:
		var cost := Catalog.price(Catalog.REINFORCED_LINE)
		_confirm_details.text = "강화 낚싯줄 구입\n%d점 사용 / 예상 잔액 %d점" % [cost, _points_wallet.balance - cost]
	else:
		_confirm_details.text = "%s 장착" % _points_line_label(line)
	_confirm_note.text = "실제 결제는 없어요. 저장이 확인된 뒤에 적용돼요."
	_confirm_layer.show()
	_start_paid_web_keydown()
	_refresh()
	_confirm.grab_focus()


func _points_action_ready(kind: String, line: String) -> bool:
	if not _points_available or _points_phase != "ready" or _points_unknown \
			or not _points_buy.is_valid() or not _points_equip.is_valid() \
			or not _points_inflight.is_empty() or _points_wallet.is_empty():
		return false
	if kind == POINTS_BUY:
		return line == Catalog.REINFORCED_LINE and not _points_wallet.owns_reinforced \
			and _points_wallet.balance >= Catalog.price(Catalog.REINFORCED_LINE)
	return kind == POINTS_EQUIP and Catalog.valid_line(line) and _points_wallet.owns_reinforced \
		and _points_wallet.equipped_line != line


func _submit_points() -> void:
	var kind := _points_draft
	var line := _points_line
	if not _points_action_ready(kind, line) or _points_draft_generation != _points_wallet.generation:
		_dismiss_confirmation()
		_refresh()
		return
	# Claim before calling out, retire the exact hardened input, and remove
	# the draft. Acceptance isn't a charge or equip acknowledgement.
	_points_inflight = kind
	_points_inflight_line = line
	_points_inflight_generation = _points_draft_generation
	_dismiss_confirmation()
	_refresh()
	var accepted: Variant = _points_buy.call() if kind == POINTS_BUY else _points_equip.call(line)
	if not (accepted is bool and accepted) and _points_inflight == kind:
		_clear_points_inflight()
		if _opened and _points_phase == "ready":
			_notice = "요청을 시작하지 못했어요. 현재 포인트와 장비를 확인해 주세요."
			_notice_is_error = true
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
	if _points_bound:
		return
	var info := _read_wallet()
	_equip(bait, str(info.get("equipped_line", Catalog.STARTER_LINE)))


func _equip_line(line: String) -> void:
	if _points_bound:
		_arm_points(POINTS_EQUIP, line)
		return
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
	_stop_paid_web_keydown()
	_sku = ""
	_action_id = ""
	_retry_at = 0
	_points_draft = ""
	_points_line = ""
	_points_draft_generation = -1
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
	if not is_instance_valid(_balance):
		return
	if _points_bound:
		_refresh_points_presentation()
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
	_details["worm"].text = "무료 · 무제한"
	_details["shrimp"].text = "보유 %d/%d개 · 한 팩 %d개" % [shrimp,Catalog.SHRIMP_STOCK_LIMIT,Catalog.SHRIMP_PER_PACK] if ready else "보유 수량을 확인할 수 없어요."
	_details["starter"].text = "무료 · 줄 강도 %d" % Catalog.STARTER_STRENGTH
	_details["line"].text = "보유 중 · 줄 강도 %d" % Catalog.REINFORCED_STRENGTH if line_owned else "줄 강도 %d → %d" % [Catalog.STARTER_STRENGTH,Catalog.REINFORCED_STRENGTH]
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
		var free_minnow := _legacy_bait_display == LEGACY_MINNOW
		var bait_name := "작은 물고기 미끼" if free_minnow else ("지렁이 미끼" if free_worm else "새우 미끼")
		var inactive := "미사용" if free_minnow else "B로 변경"
		_summary.text = "무료 %s · 기본 낚싯줄" % bait_name
		_details["shrimp"].text = "기존 무료 미끼 · N으로 직전 미끼 복귀" if free_minnow else "기존 무료 미끼 · 낚시터에서 B로 전환"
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


func _points_line_label(line: String) -> String:
	return "강화 낚싯줄" if line == Catalog.REINFORCED_LINE else "기본 낚싯줄"


func _refresh_points_presentation() -> void:
	var has_history := not _points_wallet.is_empty()
	var live := _points_available and _points_phase == "ready" and not _points_unknown \
		and _points_inflight.is_empty() and has_history
	var shopping := live and _sku.is_empty()
	var owns: bool = live and _points_wallet.owns_reinforced
	var line: String = _points_wallet.equipped_line if live else Catalog.STARTER_LINE
	var last_balance: int = _points_wallet.get("balance", 0)
	_subheading.text = "낚싯줄 상점 / 실제 결제 없음"
	_item_cards["shrimp"].hide()
	_button_state(_shrimp_buy, "", false)
	_button_state(_shrimp_equip, "", false)
	_button_state(_worm_equip, "사용 중", false)
	_details["worm"].text = "무료 · 무제한"
	_details["starter"].text = "무료 · 줄 강도 %d" % Catalog.STARTER_STRENGTH
	_details["line"].text = "보유 중 · 줄 강도 %d" % Catalog.REINFORCED_STRENGTH if owns \
		else "줄 강도 %d → %d" % [Catalog.STARTER_STRENGTH, Catalog.REINFORCED_STRENGTH]
	_line_buy.visible = not owns
	_line_equip.visible = owns
	_button_state(_starter_equip, "사용 중" if line == Catalog.STARTER_LINE else "장착",
		shopping and _points_action_ready(POINTS_EQUIP, Catalog.STARTER_LINE))
	_button_state(_line_buy, "%d점에 구입" % Catalog.price(Catalog.REINFORCED_LINE),
		shopping and _points_action_ready(POINTS_BUY, Catalog.REINFORCED_LINE))
	_button_state(_line_equip, "사용 중" if line == Catalog.REINFORCED_LINE else "장착",
		shopping and _points_action_ready(POINTS_EQUIP, Catalog.REINFORCED_LINE))
	_balance.text = ("%d점" % last_balance if live else "마지막 확인 %d점" % last_balance) if has_history else "미확인"
	_summary.text = "현재 장비: %s" % _points_line_label(line)
	var text := ""
	if _points_unknown:
		text = "결과를 알 수 없어요. 다시 구입하지 말고 저장 가능한 창을 다시 열어 확인해 주세요." \
			if _points_inflight == POINTS_BUY else "저장 결과를 알 수 없어요. 저장 가능한 창을 다시 열어 확인해 주세요."
	elif _points_phase == "pending" or not _points_inflight.is_empty():
		text = "확인 중이에요. 상점을 나가도 지금 확인을 취소하지 않아요. 기본 낚싯줄로 계속 낚시할 수 있어요."
	elif _points_phase == "initializing":
		text = "저장한 포인트를 확인 중이에요. 기본 낚싯줄로 낚시할 수 있어요."
	elif _points_phase in ["off", "activation_required"]:
		text = "포인트가 비활성 상태예요. 시작 화면에서 선택할 수 있고 이전 기록은 포인트로 바뀌지 않아요."
	elif not live:
		text = "이 창에서는 포인트를 사용할 수 없어요. 기본 낚싯줄을 써요."
	else:
		text = _notice if not _notice.is_empty() else "기록을 남긴 새 물고기부터 포인트를 모을 수 있어요."
	_status.text = text
	_status.add_theme_color_override(&"font_color", ALERT if not live or _notice_is_error else MUTED)
	_back.disabled = not _sku.is_empty()
	_confirm.disabled = not _points_action_ready(_points_draft, _points_line)
	_cancel.disabled = false


func _button_state(button: Button, label: String, enabled: bool) -> void:
	button.text = label
	button.disabled = not enabled


func _theme(fill: Color, stroke: Color, radius: int) -> StyleBoxFlat:
	var skin := StyleBoxFlat.new()
	skin.bg_color = fill
	skin.border_color = stroke
	skin.set_border_width_all(1)
	skin.set_corner_radius_all(radius)
	return skin


func _button(name_: StringName, label: String, primary := false) -> Button:
	var control := Button.new()
	control.name = name_
	control.text = label
	control.custom_minimum_size = Vector2(128,51)
	control.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	control.add_theme_font_override(&"font",FONT)
	control.add_theme_font_size_override(&"font_size",21)
	control.add_theme_color_override(&"font_color",CREAM)
	control.add_theme_color_override(&"font_disabled_color",Color("a4afa4"))
	control.add_theme_stylebox_override(&"normal",_theme(Color("4a3728") if primary else Color("243934"),Color("b08860") if primary else Color("617e71"),7))
	control.add_theme_stylebox_override(&"hover",_theme(Color("4f614c"),GOLD,7))
	control.add_theme_stylebox_override(&"pressed",_theme(Color("2b433b"),GOLD,7))
	control.add_theme_stylebox_override(&"disabled",_theme(Color("24302d"),Color("414d48"),7))
	var focus := _theme(Color.TRANSPARENT,Color("ffd595"),7)
	focus.set_border_width_all(2)
	focus.draw_center = false
	control.add_theme_stylebox_override(&"focus",focus)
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
	panel.add_theme_stylebox_override(&"panel",_theme(Color("202f2a"),Color("495f53"),10))
	_cards.add_child(panel)
	_item_cards[id] = panel
	var inset := _inset(panel,12)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation",10)
	inset.add_child(row)
	var description := VBoxContainer.new()
	description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	description.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(description)
	var card_title := _label(title,25,CREAM)
	_card_titles.append(card_title)
	description.add_child(card_title)
	var detail := _label("",19,MUTED)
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

	_prompt = _button(&"StationCounterPrompt","관리소 낚시용품 (E)",true)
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
	_panel.add_theme_stylebox_override(&"panel",_theme(Color("182721"),Color("876748"),15))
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
	_back = _button(&"StationReturn","돌아가기")
	_back.pressed.connect(_request_exit)
	_back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_back)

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

	_confirm_layer = ColorRect.new()
	_confirm_layer.color = Color("0d1712da")
	_confirm_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.add_child(_confirm_layer)
	_confirm_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_confirm_layer.hide()
	_confirm_panel = PanelContainer.new()
	_confirm_panel.add_theme_stylebox_override(&"panel",_theme(Color("27352a"),Color("b3895d"),14))
	_confirm_layer.add_child(_confirm_panel)
	_confirm_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var confirm_content := VBoxContainer.new()
	confirm_content.add_theme_constant_override(&"separation",12)
	_inset(_confirm_panel,18).add_child(confirm_content)
	_confirm_details = _label("",23,CREAM)
	confirm_content.add_child(_confirm_details)
	_confirm_note = _label("",18,GOLD)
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
	_confirm.focus_exited.connect(func() -> void:
		_paid_key_order = ""
		_paid_dom_fresh_keys.clear())
	_confirm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choices.add_child(_confirm)


func _layout() -> void:
	if not is_instance_valid(_panel):
		return
	var space := get_viewport().get_visible_rect().size
	var physical := get_window().size
	var scale_hint := clampf(minf(float(physical.x)/maxf(1.0,space.x),float(physical.y)/maxf(1.0,space.y)),.22,1.0)
	var font_boost := clampf(.62/scale_hint,1.0,2.25) if _touch_layout else 1.0
	# Raw short clients need a smaller fixed ledger/header so the scrollable
	# catalogue retains room without driving the panel outside the viewport.
	var compact := space.y < 460.0
	for side in [&"margin_top",&"margin_right",&"margin_bottom",&"margin_left"]:
		_main_inset.add_theme_constant_override(side,10 if compact else 18)
	_body.add_theme_constant_override(&"separation",6 if compact else 10)
	_heading.add_theme_font_size_override(&"font_size",roundi((25 if compact else 34)*font_boost))
	_subheading.add_theme_font_size_override(&"font_size",roundi((14 if compact else 17)*font_boost))
	_wallet_caption.add_theme_font_size_override(&"font_size",roundi((16 if compact else 20)*font_boost))
	_balance.add_theme_font_size_override(&"font_size",roundi((22 if compact else 28)*font_boost))
	_summary.add_theme_font_size_override(&"font_size",roundi((14 if compact else 17)*font_boost))
	_status.add_theme_font_size_override(&"font_size",roundi((15 if compact else 19)*font_boost))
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
	if not _touch_layout:
		_back.custom_minimum_size.y = 42.0 if compact else 51.0
	else:
		_prompt.offset_bottom = -65.0
		_prompt.offset_top = -65.0 - target_height
	var max_width := clampf(572.0/scale_hint,842.0,1270.0) if _touch_layout else 842.0
	var max_height := clampf(340.0/scale_hint,590.0,1200.0) if _touch_layout else 590.0
	var panel_width := minf(max_width, maxf(262.0, space.x - 26.0))
	var panel_height := minf(max_height, maxf(264.0, space.y - 24.0))
	_panel.offset_left = -panel_width*.5
	_panel.offset_right = panel_width*.5
	_panel.offset_top = -panel_height*.5
	_panel.offset_bottom = panel_height*.5
	_cards.columns = 2 if panel_width>=700.0 and (not _touch_layout or panel_width*scale_hint>=490.0) else 1
	var dialog_max_width := clampf(360.0/scale_hint,466.0,1240.0) if _touch_layout else 466.0
	var dialog_max_height := clampf(206.0/scale_hint,282.0,745.0) if _touch_layout else 282.0
	var dialog_width := minf(dialog_max_width, maxf(280.0, space.x - 18.0))
	var dialog_height := minf(dialog_max_height, maxf(246.0, space.y - 20.0))
	_confirm_panel.offset_left = -dialog_width*.5
	_confirm_panel.offset_right = dialog_width*.5
	_confirm_panel.offset_top = -dialog_height*.5
	_confirm_panel.offset_bottom = dialog_height*.5
