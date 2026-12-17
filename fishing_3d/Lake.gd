extends Node3D
var w
var p
var f
var gear
var wind
var shore_audio
var splash
var audible=false
var ring_time=10.0
var ring_at=Vector3.ZERO
var audio
var hud
var ui
const FishingPointer=preload('res://scripts/input/FishingPointer.gd')
var pointer=FishingPointer.new()
var pointer_help: Label
var pointer_relock: Button
var _pointer_help_until := 0
var _pointer_touch := false
var _relock_touch_index := -1
var _relock_emulated_down := false
var _tap_to_strike=false
var _right_down:=false
var screen='intro'
var title
var hint
var status
var dot
var message
var shade
var expire=0.0
var landing
var card
var pending={}
const CatchJournal=preload('res://scripts/save/CatchJournal.gd')
const SizeClass=preload('res://scripts/data/SizeClass.gd')
const SanbitCatchProfile=preload('res://scripts/data/SanbitCatchProfile.gd')
var journal
var save_path=SAVE
var _native_profile_save_path := ""
# Read-only gameplay view of the active CatchJournal's committed records.
var records=[]
var _retry_from_disk=false
var _web_save_hint_shown=false
var tank
var tank_cam
const AquariumPresentation=preload("res://assets/AquariumPresentation.gd")
const AquariumNavigator=preload("res://scripts/aquarium/AquariumNavigator.gd")
const AquariumDecor=preload("res://scripts/aquarium/AquariumDecor.gd")
var aquarium_nav
var aquarium_decor
var aquarium_save_path: String = AquariumDecor.DEFAULT_PATH
var _aquarium_walk_guard := false
var _aquarium_web_window
var _aquarium_web_document
var _aquarium_web_blur_callback
var _aquarium_web_visibility_callback
const StationShop=preload("res://scripts/shop/StationShop.gd")
const ShopWallet=preload("res://scripts/shop/ShopWallet.gd")
const ShopCatalog=preload("res://scripts/shop/ShopCatalog.gd")
const ShopWalletAdmission=preload("res://scripts/shop/ShopWalletAdmission.gd")
var station_shop
var _shop_owner: Callable
var _shop_profile_dir := "user://"
var _shop_admission: ShopWalletAdmission
var _shop_wallet: ShopWallet
var _shop_can_activate := false
var _shop_can_write := false
var _shop_recovery: Array = []
var _shop_recovery_index := 0
var _shop_recovery_due := false
var _shop_recovery_blocked := false
var _shop_next_replay_msec := 0
var _pending_receipt := ""
var _previous_receipt_submission := {}
var prev_screen=''
const SAVE='user://reservoir_demo_v1.json'
func _uses_native_save_lock() -> bool:
	return OS.get_name() == "Windows" and OS.has_feature("template")

func _init() -> void:
	# The editor and existing Web/Linux paths keep their eager setup semantics.
	# A refused Windows launch never allocates an unattached game node.
	if not _uses_native_save_lock():
		_create_game_nodes()

func _create_game_nodes() -> void:
	w = preload('res://Reservoir.gd').new()
	p = preload('res://Walker.gd').new()
	f = preload('res://Angling.gd').new()
	gear = preload('res://Tackle.gd').new()
	wind = AudioStreamPlayer.new()
	shore_audio = AudioStreamPlayer.new()
	splash = AudioStreamPlayer3D.new()
	audio = AudioStreamPlayer.new()
	hud = preload("res://Hud.gd").new()
	ui = CanvasLayer.new()
	pointer_relock = Button.new()
	shade = ColorRect.new()
	landing = preload('res://Landing.gd').new()
	card = preload('res://CatchCard.gd').new()
	tank = Node3D.new()
	tank_cam = Camera3D.new()
	aquarium_nav = AquariumNavigator.new()
	aquarium_decor = AquariumDecor.new()
	station_shop = StationShop.new()

func label(size,x,y,wide,high):
	var l=Label.new()
	ui.add_child(l)
	l.anchor_left=x
	l.anchor_top=y
	l.size=Vector2(wide,high)
	l.add_theme_font_override('font',preload('res://Gowun.ttf'))
	l.add_theme_font_size_override('font_size',size)
	l.add_theme_color_override('font_color',Color('fff4dd'))
	l.add_theme_color_override('font_shadow_color',Color('151827cb'))
	l.add_theme_constant_override('shadow_offset_y',2)
	l.add_theme_constant_override('shadow_outline_size',4)
	l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return l
func _admit_native_save_profile() -> bool:
	# Only the exported Windows application needs this native gate. Web's
	# storage/session guard and the editor's isolated trials are separate.
	if not _uses_native_save_lock():
		return true
	var status: Variant = null
	if OS.has_feature("x86_64") and ClassDB.class_exists(&"SanbitSaveProfileLock"):
		var gate: Variant = ClassDB.instantiate(&"SanbitSaveProfileLock")
		if gate is Object and gate.has_method(&"acquire"):
			status = gate.call(&"acquire", save_path)
	# Reject an absent, wrong-ABI or unexpected reply rather than coercing null to OK.
	if typeof(status) == TYPE_INT and status == 0:
		_native_profile_save_path = save_path
		printerr("SANBIT_NATIVE_SAVE_ADMISSION=ACQUIRED")
		return true
	var busy: bool = typeof(status) == TYPE_INT and status == 1
	printerr("SANBIT_NATIVE_SAVE_ADMISSION=" + ("BUSY" if busy else "UNAVAILABLE"))
	set_process(false)
	set_physics_process(false)
	set_process_input(false)
	var explanation := "같은 저장 공간에서 게임이 이미 실행 중이에요. 기존 창을 닫고 다시 시작해 주세요." if busy else "저장 공간을 안전하게 열 수 없어요. 이 창을 닫고 게임 파일과 저장 폴더 권한을 확인해 주세요."
	OS.alert(explanation, "산빛 저수지")
	get_tree().quit(17 if busy else 18)
	return false

func _journal_path() -> String:
	return _native_profile_save_path if not _native_profile_save_path.is_empty() else save_path

func _ready():
	if not _admit_native_save_profile():
		return
	if w == null:
		_create_game_nodes()
	add_child(w)
	add_child(p)
	p.position=Vector3(.31,.62,27)
	p.rotation.y=.43
	add_child(f)
	add_child(gear)
	gear.setup(w,p.eye)
	add_child(landing)
	landing.setup(self)
	f.landed.connect(landed)
	f.notice.connect(notify)
	audio.stream=preload('res://birds.mp3')
	audio.stream.loop=true
	audio.volume_db=-17
	wind.stream=preload('res://nature/wind.mp3')
	shore_audio.stream=preload('res://nature/shore.mp3')
	splash.stream=preload('res://nature/cast.mp3')
	splash.unit_size=9
	splash.volume_db=-6
	for layer in [wind,shore_audio]:
		layer.stream.loop=true
		layer.volume_db=-20
		add_child(layer)
	add_child(splash)
	add_child(audio)
	add_child(ui)
	ui.add_child(shade)
	ui.add_child(hud)
	hud.game=self
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color=Color('09161b30')
	shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	title=label(66,.066,.49,900,100)
	hint=label(21,.07,.66,1070,100)
	status=label(20,.045,.055,1170,45)
	pointer_help=label(18,.045,.12,1170,36)
	_setup_pointer_relock()
	pointer.setup()
	dot=label(27,.5,.5,35,40)
	dot.position-=Vector2(5,21)
	dot.text='·'
	message=label(25,.5,.84,1040,64)
	message.position.x-=520
	message.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	message.modulate=Color('ffd38c')
	card.game=self
	ui.add_child(card)
	if not _native_profile_save_path.is_empty():
		printerr("SANBIT_NATIVE_JOURNAL_OPEN=BEGIN")
	journal=CatchJournal.new(_journal_path(),f.catalog.size())
	records=journal.records
	add_child(tank)
	tank.position=Vector3(0,220,0)
	tank.add_child(tank_cam)
	tank_cam.position.z=3.6
	tank_cam.fov=48
	var bg=BoxMesh.new()
	bg.size=Vector3(20,12,.12)
	var backdrop=w.draw_mesh(tank,bg,Vector3(0,0,-2),w.material('154559'))
	AquariumPresentation.install(backdrop,p.eye)
	var glow=OmniLight3D.new()
	glow.position=Vector3(0,1,1)
	glow.light_color=Color('88edff')
	glow.light_energy=4
	tank.add_child(glow)
	# Keep the three direct stage children and all resident indices stable.
	add_child(aquarium_nav)
	aquarium_nav.setup(tank_cam,ui)
	aquarium_nav.exit_requested.connect(_leave_aquarium)
	backdrop.add_child(aquarium_decor)
	aquarium_decor.configure(tank_cam,aquarium_save_path,Callable(AquariumPresentation,"_sand_y"),ui)
	aquarium_decor.editing_changed.connect(aquarium_nav.set_editing)
	_sync_tank_from_journal()
	add_child(station_shop)
	station_shop.setup(ui,null)
	station_shop.open_requested.connect(_open_shop)
	station_shop.exit_requested.connect(_leave_shop)
	var proof: Variant = _shop_owner.call() if _shop_owner.is_valid() else false
	var owner_proven: bool = proof is bool and proof and _same_shop_save_profile()
	# Availability of user:// is not exclusive Web/native profile ownership.
	if OS.has_feature('web') and not OS.is_userfs_persistent(): owner_proven=false
	_shop_admission=ShopWalletAdmission.new(_shop_profile_dir,owner_proven)
	_apply_shop_admission(_shop_admission.inspect())
	if _shop_can_write: _schedule_shop_recovery()
	f.set_cast_resolver(_resolve_accepted_cast)
	menu('intro')
	if not journal.notice.is_empty(): status.text=journal.notice
	if OS.has_feature('web') and not OS.is_userfs_persistent():
		status.text+='     /     브라우저를 닫으면 기록이 사라질 수 있어요.'
func _sync_tank_from_journal():
	# The camera, backdrop and light are always the first three nodes.
	for i in range(tank.get_child_count()-1,2,-1): tank.get_child(i).free()
	var residents=records.filter(func(r): return r.get('place','tank')=='tank')
	for i in range(maxi(0,residents.size()-10),residents.size()): stock(residents[i])
func stock(rec):
	if tank.get_child_count()>=13: tank.get_child(3).free()
	var o=gear.fish(tank,int(rec.id),float(rec.cm))
	o.scale=Vector3.ONE*clampf(float(rec.cm)/50,.51,1.26)
func landed(i,cm):
	var coefficient := SanbitCatchProfile.grams_per_cm3_for(i)
	if coefficient<=0.0 or not (cm is float or cm is int) or not is_finite(cm) or cm<=0.0:
		return
	var grams=maxi(1,roundi(pow(cm,3)*coefficient*randf_range(.93,1.07)))
	pending={'id':i,'cm':snappedf(cm,.1),'grams':grams}
	menu('lift')
	landing.lift()
func present():
	var best=0.0
	for rec in records:
		if int(rec.id)==pending.id: best=maxf(best,rec.cm)
	menu('result')
	card.open(pending.cm>best)
	if _can_offer_catch_reward():
		card.show_shop_rewards(ShopCatalog.receipt_value('bag'),ShopCatalog.receipt_value('tank'))
	if not _web_save_hint_shown and OS.has_feature('web') and not OS.is_userfs_persistent():
		_web_save_hint_shown=true
		card.note='이 창을 닫으면 낚시 기록이 사라질 수 있어요.'
func decide(place):
	if screen!='result' or pending.is_empty() or card.confirming_unrecorded or place not in ['bag','tank','release']: return
	var target=journal
	if _retry_from_disk or not _previous_receipt_submission.is_empty():
		target=CatchJournal.new(_journal_path(),f.catalog.size())
		if not _previous_receipt_submission.is_empty():
			var prior: int = target.probe_receipt(_previous_receipt_submission)
			var history_matches: bool = target.continues_history(records)
			if prior==OK and history_matches:
				_complete_catch(target,_previous_receipt_submission,true)
				return
			if prior!=ERR_DOES_NOT_EXIST:
				card.save_failed('이전 저장 결과를 확인하지 못했어요. 새 기록을 쓰지 않았어요.')
				return
			if not history_matches:
				if not _retry_from_disk and records.is_empty() and target.records.is_empty():
					# A definitively absent first receipt can retry on the original
					# journal. A missing existing prefix must never start afresh.
					target=journal
				else:
					card.save_failed('이전 기록을 확인할 수 없어요. 기록 파일은 그대로 둘게요.')
					return
			_previous_receipt_submission={}
			card.previous_save_uncertain=false
		if _retry_from_disk and not target.continues_history(records):
			card.save_failed('이전 기록을 확인할 수 없어요. 기록 파일은 그대로 둘게요.')
			return
	var rec=pending.duplicate()
	rec.place=place
	if place in ['bag','tank']:
		if _pending_receipt.is_empty() and _prepare_catch_reward(target):
			_pending_receipt=CatchJournal.new_receipt_id()
		if not _pending_receipt.is_empty():
			rec.receipt_id=_pending_receipt
			_previous_receipt_submission=rec.duplicate()
	var error=target.append(rec)
	if error!=OK:
		var failure='저장하지 못했어요. 공간과 권한을 확인한 뒤 다시 선택해 주세요.'
		if error==ERR_BUSY:
			_retry_from_disk=true
			failure='기록이 바뀌었어요. 다시 선택하면 최신 기록을 읽어 저장해요.'
		elif error==ERR_FILE_CANT_READ:
			_retry_from_disk=true
			failure='기록을 읽지 못했어요. 저장 권한을 확인한 뒤 다시 선택해 주세요.'
		card.previous_save_uncertain=not _previous_receipt_submission.is_empty()
		card.save_failed(failure)
		return
	_complete_catch(target,rec,target.last_append_replayed)

func _complete_catch(target, rec: Dictionary, replayed: bool) -> void:
	if target!=journal:
		# Never adopt a retry snapshot or its tank until the new catch commits.
		journal=target
		records=journal.records
		_sync_tank_from_journal()
	elif rec.place=='tank' and not replayed:
		stock(rec)
	var notice: String = ({'tank':'수족관 입수','bag':'보관 완료','release':'방생 완료'})[rec.place]
	if rec.has('receipt_id'):
		var credit := _credit_committed_catch(rec)
		if credit>0: notice+=' · 포인트 +%d점' % credit
		elif credit<0: notice+=' · 포인트 저장은 아직 확인하지 못했어요.'
	_finish_catch(rec.place,notice)

func release_unrecorded():
	if screen!='result' or pending.is_empty(): return
	if not card.can_release_unrecorded or not card.confirming_unrecorded: return
	var text := '기록 없이 방생했어요.'
	if not _previous_receipt_submission.is_empty():
		var seen=CatchJournal.new(save_path,f.catalog.size())
		var result: int=seen.probe_receipt(_previous_receipt_submission)
		if result==OK and seen.continues_history(records):
			_complete_catch(seen,_previous_receipt_submission,true)
			return
		if result!=ERR_DOES_NOT_EXIST or (not records.is_empty() and not seen.continues_history(records)):
			text='새 기록 없이 방생했어요. 이전 선택의 저장 여부는 확인하지 못했어요.'
	_finish_catch('release',text)
func _finish_catch(place, notice):
	_retry_from_disk=false
	_pending_receipt=""
	_previous_receipt_submission={}
	pending={}
	card.hide()
	if place=='release':
		menu('release')
		landing.release_fish()
	else:
		landing.clear_fish()
		menu('play')
	notify(notice)
func notify(text):
	message.text=text
	expire=3.4
func menu(next, capture_click=false):
	var was_visit: bool = screen in ['tank','shop']
	var is_visit: bool = next in ['tank','shop']
	screen=next
	if was_visit and not is_visit:
		_aquarium_walk_guard=_aquarium_movement_held()
	elif is_visit and not was_visit:
		# A stationary menu entry must not carry the lake walk's momentum.
		p.velocity.x=0.0
		p.velocity.z=0.0
	if next=='pause': set_audio(false)
	var play=screen=='play'
	_reset_hand()
	if play:
		_begin_play_pointer(capture_click)
	else:
		pointer.stop()
		_refresh_pointer_ui()
	tank_cam.current=next=='tank'
	if next!='tank': p.eye.current=true
	aquarium_nav.set_opened(next=='tank')
	aquarium_decor.set_active(next=='tank')
	if next!='play': station_shop.set_offered(false)
	station_shop.set_opened(next=='shop')
	if was_visit!=is_visit:
		_set_aquarium_web_focus_hooks(is_visit)
	gear.rod.visible=play
	dot.visible=play
	shade.visible=not play and not is_visit
	title.visible=not play
	hint.visible=not play
	message.hide()
	hud.visible=play
	status.visible=not play
	status.text='물빛 산책     /     산빛 저수지'
	title.anchor_top=.49
	title.offset_top=0
	hint.anchor_top=.66
	hint.offset_top=0
	match screen:
		'lift','release','result','shop':
			title.hide()
			hint.hide()
			shade.hide()
			status.hide()
		'intro','pause':
			title.text='산빛 저수지' if next=='intro' else '잠시 쉬어 가기'
			hint.text='클릭 또는 Enter로 시작     WASD 걷기     좌우 방향키 시점     Shift 달리기     Space 점프\n움직이지 않고 왼쪽 버튼을 눌렀다 떼면 던지기\n입질: 마우스 고정 중엔 눌러 감기 / 끌기·터치에선 톡 눌러 떼고 다시 눌러 감기     우클릭: 챔질 · 힘겨루기 중 당기기\nB 지렁이/새우     N 작은 물고기 미끼     I 가방     J 도감     T 수족관     F 조명     M 새소리 켜기     Esc 일시 정지'
		'tank':
			title.text='나의 수족관'
			title.anchor_top=.085
			hint.anchor_top=.84
			hint.text='최근 입수한 물고기 %d마리   ·   Esc로 돌아가기' % (tank.get_child_count()-3)
		'bag','book':
			title.anchor_top=.14
			hint.anchor_top=.32
			title.text='어류 도감' if next=='book' else '보관함    %d마리' % records.filter(func(r): return r.get('place','tank')=='bag').size()
			hint.text=''
			var discovered:=0
			var trophies:=0
			for i in f.catalog.size():
				var count=0
				var longest=0.0
				for rec in records:
					if int(rec.id)==i and (next=='book' or rec.get('place','tank')=='bag'):
						count+=1
						longest=maxf(longest,rec.cm)
						if SizeClass.of(i,rec.cm)==SizeClass.TROPHY: trophies+=1
				if next=='book':
					if count>0: discovered+=1
					hint.text+=('%02d     '%(i+1))+(f.catalog[i].name+'    ·    '+str(f.catalog[i].depth_min)+' ~ '+str(f.catalog[i].depth_max)+' m    /    최고 %.1f cm  %s'%[longest,SizeClass.NAMES[SizeClass.of(i,longest)]] if count else '미발견')+'\n'
				else: hint.text+='%s     %d마리     최대 %.1f cm\n'%[f.catalog[i].name,count,longest]
			if next=='book':
				status.text='산빛 저수지     /     %d종 중 %d종 발견     /     트로피 %d마리' % [f.catalog.size(),discovered,trophies]
			hint.text+='\n클릭해서 돌아가기'
func _reset_hand():
	pointer.reset_gesture()
	_relock_touch_index=-1
	_relock_emulated_down=false
	_tap_to_strike=false
	_right_down=false
	p.zoom=false
	p.stop_actions()
	f.release_actions()
	if f.phase=='charge': f.cancel()

func _setup_pointer_relock() -> void:
	ui.add_child(pointer_relock)
	pointer_relock.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	pointer_relock.offset_left=-216
	pointer_relock.offset_right=-36
	pointer_relock.offset_top=46
	pointer_relock.offset_bottom=90
	pointer_relock.text='마우스 고정 (L)'
	pointer_relock.tooltip_text='마우스 시점 고정 시도. 키보드 L도 사용할 수 있어요.'
	pointer_relock.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	pointer_relock.action_mode=BaseButton.ACTION_MODE_BUTTON_PRESS
	pointer_relock.add_theme_font_override('font',preload('res://Gowun.ttf'))
	pointer_relock.add_theme_font_size_override('font_size',18)
	var normal := StyleBoxFlat.new()
	normal.bg_color=Color('07181de3')
	normal.border_color=Color('bed2c96e')
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(9)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color=Color('23574f')
	var focus_style := normal.duplicate() as StyleBoxFlat
	focus_style.draw_center=false
	focus_style.border_color=Color('ffdc94')
	focus_style.set_border_width_all(2)
	pointer_relock.add_theme_stylebox_override('normal',normal)
	pointer_relock.add_theme_stylebox_override('hover',hover)
	pointer_relock.add_theme_stylebox_override('pressed',hover)
	pointer_relock.add_theme_stylebox_override('focus',focus_style)
	pointer_relock.pressed.connect(_try_pointer_relock)
	pointer_relock.hide()

func _can_pointer_relock() -> bool:
	return OS.has_feature('web') and screen=='play' and pointer.mode=='drag' and not pointer.down and f.phase=='idle'

func _try_pointer_relock() -> void:
	if _can_pointer_relock():
		pointer_relock.release_focus()
		_begin_play_pointer(true)

func _begin_play_pointer(capture_click: bool) -> void:
	pointer.begin(capture_click)
	_show_pointer_help(capture_click and pointer.mode=='drag')

func _show_pointer_help(capture_unavailable: bool = false) -> void:
	_pointer_help_until=Time.get_ticks_msec()+4500
	if pointer.mode=='pending':
		pointer_help.text='마우스를 고정하는 중…'
	elif capture_unavailable:
		pointer_help.text='고정되지 않았어요. 끌어서 시점을 바꾸거나 L로 다시 시도하세요.'
	else:
		pointer_help.text='끌어서 시점 이동 / 움직이지 않고 눌렀다 떼면 던지기'
	_refresh_pointer_ui()

func _refresh_pointer_ui() -> void:
	pointer_help.visible=screen=='play' and (pointer.mode=='pending' or (
		pointer.mode=='drag' and f.phase=='idle' and Time.get_ticks_msec()<_pointer_help_until))
	pointer_relock.visible=_can_pointer_relock() and not _pointer_touch

func bite_pointer_hint() -> String:
	if _tap_to_strike and pointer.down and not pointer.dragging:
		return '지금 떼서 챔질'
	if pointer.mode!='locked' or _pointer_touch:
		return '톡 눌러 떼고 다시 눌러 감기'
	return '지금 눌러 감기'

func _route_pointer_relock(e: InputEvent) -> bool:
	var offered := pointer_relock.visible and _can_pointer_relock()
	var area := pointer_relock.get_global_rect()
	if e is InputEventScreenTouch:
		if e.index==_relock_touch_index or (e.pressed and offered and area.has_point(e.position)):
			_relock_touch_index=e.index if e.pressed else -1
			_pointer_touch=true
			_refresh_pointer_ui()
			get_viewport().set_input_as_handled()
			return true
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		var over_button := offered and area.has_point(e.position)
		if e.device==InputEvent.DEVICE_ID_EMULATION and (over_button or _relock_touch_index>=0 or _relock_emulated_down):
			# The emulated half may arrive before or after the touch event.
			_relock_emulated_down=e.pressed
			_pointer_touch=true
			_refresh_pointer_ui()
			get_viewport().set_input_as_handled()
			return true
		# Real mouse goes to the button on the same browser event stack.
		# The button never arms a fishing click, even if it hides before mouse-up.
		return over_button
	return false

func _poll_pointer():
	var before=pointer.mode
	if not pointer.poll():
		menu('pause')
		status.text='마우스 연결이 풀렸어요. 클릭해서 다시 고정하거나 Enter로 돌아가세요.'
		return false
	if before!=pointer.mode:
		_show_pointer_help(before=='pending' and pointer.mode=='drag')
	return true

func _turn_view(delta: Vector2):
	if delta.is_finite() and delta!=Vector2.ZERO: p.look(delta.limit_length(300.0))

func _leave_aquarium() -> void:
	if screen!='tank':
		return
	# Aquarium controls may never enter the fishing pointer/cast lifecycle.
	# The following, separate pause-screen click or Enter resumes the lake.
	menu('pause')
	status.text='수족관에서 나왔어요. 클릭 또는 Enter로 낚시를 이어가세요.'

## Only a trusted application/profile launcher can supply this capability
## before the scene starts. Stock exports intentionally have no owner.
func configure_shop_profile(owner_check: Callable, profile_dir: String = "user://") -> bool:
	if is_inside_tree() or not owner_check.is_valid() or _shop_owner.is_valid():
		return false
	_shop_owner=owner_check
	_shop_profile_dir=profile_dir
	return true

func _same_shop_save_profile() -> bool:
	# One profile's verified catch IDs must not be earned in a different
	# wallet. The launcher capability is for the same canonical directory.
	var journal_dir := ProjectSettings.globalize_path(save_path).replace("\\","/").get_base_dir().simplify_path().trim_suffix("/")
	var wallet_dir := ProjectSettings.globalize_path(_shop_profile_dir).replace("\\","/").simplify_path().trim_suffix("/")
	return not journal_dir.is_empty() and journal_dir==wallet_dir

func _apply_shop_admission(info: Dictionary) -> void:
	_shop_wallet=info.get('wallet')
	_shop_can_activate=info.get('can_activate',false)
	_shop_can_write=info.get('can_write',false)
	station_shop.set_wallet(_shop_wallet)
	var access_reason := ""
	if info.status==ShopWalletAdmission.UNOWNED:
		access_reason="unowned"
	elif not _shop_can_write and not _shop_can_activate:
		access_reason="blocked"
	station_shop.set_access_reason(access_reason)
	station_shop.set_writes_allowed(_shop_ready())

func _shop_ready() -> bool:
	return _shop_can_write and not _shop_recovery_due and not _shop_recovery_blocked and _shop_recovery.is_empty() and _shop_wallet.snapshot().status==ShopWallet.READY

func _shop_ready_or_new() -> bool:
	return _shop_ready() or (not _shop_can_write and _shop_can_activate)

func _can_offer_catch_reward() -> bool:
	if not _shop_ready_or_new(): return false
	var out: Dictionary=journal.read_reward_outbox()
	return out.error==OK and (_shop_can_write or out.receipts.is_empty())

func _prepare_catch_reward(source) -> bool:
	if not _shop_ready_or_new(): return false
	var out: Dictionary=source.read_reward_outbox()
	if out.error!=OK: return false
	if not _shop_can_write and _shop_can_activate and out.receipts.is_empty():
		# Selecting a reward-bearing disposition is the explicit first action.
		# Never initialize just for opening the scene or looking at the store.
		_apply_shop_admission(_shop_admission.establish())
	return _shop_ready()

func _schedule_shop_recovery() -> void:
	# The loading/title frame can paint first. Never scan or grant from a
	# fishing frame; the next safe visit/pause can finish fault recovery.
	_shop_recovery_due=true
	_shop_recovery_blocked=false
	_shop_next_replay_msec=Time.get_ticks_msec()+160
	station_shop.set_access_reason("")
	station_shop.set_writes_allowed(false)

func _block_shop_recovery() -> void:
	_shop_recovery=[]
	_shop_recovery_index=0
	_shop_recovery_due=false
	_shop_recovery_blocked=true
	station_shop.set_writes_allowed(false)
	station_shop.set_access_reason("blocked")

func _step_shop_recovery() -> void:
	if _shop_recovery_due:
		_shop_recovery_due=false
		var out: Dictionary=journal.read_reward_outbox()
		if out.error!=OK:
			_block_shop_recovery()
			return
		var plan: Dictionary=_shop_wallet.plan_receipt_replay(out.receipts)
		if plan.status!=ShopWallet.OK_STATUS:
			_block_shop_recovery()
			return
		_shop_recovery=plan.unseen
		_shop_recovery_index=0
		station_shop.set_writes_allowed(_shop_ready())
		return
	if _shop_recovery.is_empty(): return
	var row: Dictionary=_shop_recovery[_shop_recovery_index]
	var outcome: Dictionary=_shop_wallet.grant_receipt(row.receipt_id,row.disposition)
	if outcome.status not in [ShopWallet.OK_STATUS,ShopWallet.DUPLICATE]:
		_block_shop_recovery()
		return
	_shop_recovery_index+=1
	if _shop_recovery_index>=_shop_recovery.size():
		_shop_recovery=[]
		_shop_recovery_index=0
		station_shop.set_writes_allowed(_shop_ready())

func _credit_committed_catch(rec: Dictionary) -> int:
	if not _shop_ready(): return -1
	var out: Dictionary=journal.read_reward_outbox()
	if out.error!=OK:
		_block_shop_recovery()
		return -1
	for row in out.receipts:
		if row.receipt_id==rec.receipt_id and row.disposition==rec.place:
			var result: Dictionary=_shop_wallet.grant_receipt(row.receipt_id,row.disposition)
			if result.status==ShopWallet.OK_STATUS: return int(result.credited)
			if result.status==ShopWallet.DUPLICATE: return 0
			break
	_block_shop_recovery()
	return -1

func _resolve_accepted_cast() -> Dictionary:
	# Ordinary play keeps the free B/N bait choice. A launcher-owned shop
	# profile never falls back to it, even before its wallet is ready.
	var fallback := {'may_cast':true,'loadout':ShopCatalog.free_loadout(),'free_bait':not _shop_owner.is_valid()}
	if not _shop_ready():
		return fallback
	var token := _shop_wallet.issue_cast_token()
	return fallback if token.is_empty() else _shop_wallet.authorize_accepted_cast(token)

func _show_current_tackle() -> void:
	var loadout := ShopCatalog.free_loadout()
	if _shop_ready():
		loadout=_shop_wallet.snapshot().effective_loadout
	var bait: String = '새우 미끼' if loadout.bait==ShopCatalog.SHRIMP else '지렁이 미끼'
	var line: String = '강화 낚싯줄' if loadout.line==ShopCatalog.REINFORCED_LINE else '기본 낚싯줄'
	var hint_text := '관리소에서 장비 변경' if _shop_ready_or_new() else '이 창에서는 무료 장비를 써요'
	notify('%s · %s / %s' % [bait,line,hint_text])

func _can_open_shop() -> bool:
	if screen!='play' or f.phase!='idle' or f.held or pointer.down or _aquarium_walk_guard:
		return false
	var at: Vector3 = p.global_position
	if at.x<6.30 or at.x>8.25 or at.z<41.0 or at.z>43.0 or at.y<.58 or at.y>.86 or not p.is_on_floor():
		return false
	# The reachable west face of the real counter is at x=8.85; require
	# facing it from the lodge floor, not from the outside/wall/roof.
	var to_counter: Vector3 = Vector3(8.85,2.12,at.z) - p.eye.global_position
	return (-p.eye.global_basis.z).dot(to_counter.normalized()) >= .65

func _open_shop() -> void:
	# Both the prompt Control and E go through the live world gate.
	if _can_open_shop():
		if not _shop_recovery_due and _shop_recovery.is_empty():
			var was_blocked := _shop_recovery_blocked or (_shop_can_write and not _shop_ready())
			_apply_shop_admission(_shop_admission.inspect())
			if was_blocked and _shop_can_write: _schedule_shop_recovery()
		menu('shop')

func _leave_shop() -> void:
	if screen!='shop':
		return
	menu('pause')
	status.text='상점에서 나왔어요. 클릭 또는 Enter로 낚시를 이어가세요.'

func _aquarium_movement_held() -> bool:
	for key in [KEY_W,KEY_A,KEY_S,KEY_D,KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN,KEY_SPACE,KEY_C]:
		if Input.is_physical_key_pressed(key) or Input.is_key_pressed(key):
			return true
	return false

func _clear_aquarium_focus() -> void:
	if screen=='shop':
		station_shop.clear_input()
		return
	if screen!='tank':
		return
	# A GUI button armed before a window-only blur cannot confirm from a
	# stale release. The owned world gestures are independently retired below.
	var armed := get_viewport().gui_get_focus_owner() as BaseButton
	if armed!=null and ui.is_ancestor_of(armed):
		var disabled := armed.disabled
		armed.disabled=true
		armed.release_focus()
		armed.disabled=disabled
	aquarium_nav.clear_input()
	aquarium_decor.clear_input()

func _aquarium_web_blur(_args: Array) -> void:
	_clear_aquarium_focus()

func _aquarium_web_visibility(_args: Array) -> void:
	if _aquarium_web_document!=null and bool(_aquarium_web_document.hidden):
		_clear_aquarium_focus()

func _set_aquarium_web_focus_hooks(active: bool) -> void:
	if not OS.has_feature('web'):
		return
	if active:
		if _aquarium_web_window!=null:
			return
		# Window-only blur in Godot Web clears Input's tables without KeyUp.
		# This observer exists only while aquarium/shop gestures can be armed.
		_aquarium_web_window=JavaScriptBridge.get_interface('window')
		_aquarium_web_document=JavaScriptBridge.get_interface('document')
		if _aquarium_web_window!=null:
			_aquarium_web_blur_callback=JavaScriptBridge.create_callback(_aquarium_web_blur)
			_aquarium_web_window.addEventListener('blur',_aquarium_web_blur_callback)
		if _aquarium_web_document!=null:
			_aquarium_web_visibility_callback=JavaScriptBridge.create_callback(_aquarium_web_visibility)
			_aquarium_web_document.addEventListener('visibilitychange',_aquarium_web_visibility_callback)
	else:
		if _aquarium_web_window!=null:
			_aquarium_web_window.removeEventListener('blur',_aquarium_web_blur_callback)
		if _aquarium_web_document!=null:
			_aquarium_web_document.removeEventListener('visibilitychange',_aquarium_web_visibility_callback)
		_aquarium_web_window=null
		_aquarium_web_document=null
		_aquarium_web_blur_callback=null
		_aquarium_web_visibility_callback=null

func _route_aquarium_input(e: InputEvent) -> void:
	# An already-owned gesture gets its move/up even across another control.
	if aquarium_nav.owns_pointer(e):
		aquarium_nav.handle_input(e)
	elif aquarium_decor.owns_pointer(e):
		aquarium_decor.route_input(e)
	elif aquarium_nav.wants_gui(e) or aquarium_decor.wants_gui(e):
		return # Godot's real Controls receive their own gesture, not the world.
	elif not aquarium_decor.route_input(e) and not aquarium_nav.handle_input(e):
		return
	get_viewport().set_input_as_handled()

func _input(e):
	if screen=='tank':
		_route_aquarium_input(e)
		return
	if screen=='play' and (not e is InputEventMouseMotion or (pointer.mode=='drag' and pointer.down)):
		if not _poll_pointer(): return
	if screen=='shop':
		if station_shop.handle_input(e):
			get_viewport().set_input_as_handled()
		return # Unhandled events go to real shop Controls, never to fishing.
	if screen=='play':
		station_shop.set_offered(_can_open_shop())
		if station_shop.wants_prompt_gui(e):
			return
		if station_shop.handle_input(e):
			get_viewport().set_input_as_handled()
			return
		if _route_pointer_relock(e):
			return
	if e is InputEventScreenTouch and e.pressed:
		_pointer_touch=true
	elif e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
		_pointer_touch=e.device==InputEvent.DEVICE_ID_EMULATION
	elif e is InputEventMouseMotion and e.device!=InputEvent.DEVICE_ID_EMULATION and _relock_touch_index<0 and not _relock_emulated_down:
		_pointer_touch=false
	if screen in ['lift','release','result']:
		if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode==KEY_M: set_audio(not audible)
		if screen=='result': card.handle(e)
		return
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode==KEY_ESCAPE:
			menu('pause')
			return
		if screen!='play':
			if e.keycode in [KEY_ENTER,KEY_KP_ENTER]: menu('play')
			return
		if e.keycode==KEY_TAB and not e.shift_pressed and pointer_relock.visible and not pointer_relock.has_focus():
			pointer_relock.grab_focus()
			get_viewport().set_input_as_handled()
			return
		match e.physical_keycode:
			KEY_L: _try_pointer_relock()
			KEY_M:
				set_audio(not audible)
			KEY_F: p.lamp.visible=not p.lamp.visible
			KEY_H:
				if f.phase=='idle':
					f.beginner=not f.beginner
					notify('자동 장력 보조' if f.beginner else '수동 장력 조절')
			KEY_B,KEY_N:
				if f.phase=='idle' and (_shop_ready() or _shop_owner.is_valid()):
					_show_current_tackle()
				elif f.phase=='idle':
					if e.physical_keycode==KEY_N:
						if e.ctrl_pressed or e.alt_pressed or e.meta_pressed: return
						f.minnow_equipped=not f.minnow_equipped
					elif f.minnow_equipped:
						f.minnow_equipped=false
					else:
						f.bait=1-f.bait
					if f.minnow_equipped:
						notify('작은 물고기 미끼: 새우보다 농어와 송어/연어 비중이 높아요')
					elif f.bait==1:
						notify('새우 미끼: 지렁이보다 메기와 가물치가 나올 비중이 높아요')
					else:
						notify('지렁이 미끼: 새우보다 쉬리와 송사리가 나올 비중이 높아요')
			KEY_Q:
				_reset_hand()
				f.cancel('채비 회수')
			KEY_I: menu('bag')
			KEY_J: menu('book')
			KEY_T: menu('tank')
			KEY_R:
				_reset_hand()
				f.cancel()
				p.position=Vector3(0,.65,36)
				p.rotation.y=0
				p.eye.rotation.x=-.11
			KEY_G: w.sun.shadow_enabled=not w.sun.shadow_enabled
	if e is InputEventMouseButton:
		if screen!='play':
			if e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
				menu('play',e.device!=InputEvent.DEVICE_ID_EMULATION)
			return # The entry down/up isn't a fishing gesture.
		# Include queued captured motion when releasing the cast between frames.
		_turn_view(pointer.web_motion(get_viewport().get_visible_rect().size))
		if e.is_canceled():
			_reset_hand()
			return
		# A quick world drag can finish before the button hides. Zoom never hides it.
		# Return focus now so the next Space jumps without also activating re-lock.
		if e.pressed and e.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT] and pointer_relock.has_focus():
			pointer_relock.release_focus()
		if e.button_index==MOUSE_BUTTON_LEFT:
			if e.pressed:
				if pointer.press(e.device,e.position):
					# An unlocked look drag must not set the hook on its down event.
					_tap_to_strike=pointer.uses_drag and f.phase=='bite'
					if not _tap_to_strike: f.click(true,p,w)
			else:
				var released=pointer.release(e.device,e.position)
				match released:
					FishingPointer.Release.FISH:
						if _tap_to_strike and f.phase=='bite': f.click(true,p,w)
						f.click(false,p,w)
					FishingPointer.Release.DRAG:
						f.held=false
						if f.phase=='charge': f.cancel()
				if released!=FishingPointer.Release.IGNORE: _tap_to_strike=false
		if e.button_index==MOUSE_BUTTON_RIGHT and e.pressed!=_right_down:
			# Right button: strike a bite, then hold to lift the rod in a fight.
			_right_down=e.pressed
			p.zoom=e.pressed and f.phase=='idle'
			f.pull(e.pressed,p,w)
	if e is InputEventMouseMotion and screen=='play':
		var delta=pointer.motion(e.device,e.position,e.relative)
		if pointer.dragging:
			f.held=false
			if f.phase=='charge': f.cancel()
		_turn_view(delta)

func _notification(what):
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		if screen=='play': menu('pause')
		elif screen in ['tank','shop']:
			_clear_aquarium_focus()
		if audible: set_audio(false)

func _exit_tree():
	_set_aquarium_web_focus_hooks(false)
	pointer.stop()

func _physics_process(dt):
	if screen!='play' or not _poll_pointer(): return
	if _aquarium_walk_guard and not _aquarium_movement_held():
		_aquarium_walk_guard=false
	if not _aquarium_walk_guard:
		# Once the line is out, step within reach of where the cast was made.
		p.step(dt,f.phase=='idle',f.stance if f.phase in ['wait','bite','fight'] else null)
	var last=f.phase
	f.tick(dt,p,gear.tip.global_position)
	if screen!='play': return
	ring_time+=dt
	if (last=='flight' and f.phase=='wait') or (last=='wait' and f.phase=='bite') or (last=='fight' and f.phase=='idle'):
		ring_at=f.bob
		ring_time=0.0
		if audible:
			splash.position=ring_at
			splash.volume_db=-15 if last=='wait' else -6
			splash.pitch_scale=randf_range(1.05,1.3)
			splash.play()
	w.water.material_override.set_shader_parameter('ring',Vector3(ring_at.x,ring_at.z,ring_time))
	if audible:
		var land=smoothstep(-1.0,8.0,w.shore(p.position.x,p.position.z))
		var room=10 if abs(p.position.x-8)<3.5 and abs(p.position.z-42)<3 else 0
		shore_audio.volume_db=lerpf(shore_audio.volume_db,-10-16*land-room,dt*2)
		wind.volume_db=lerpf(wind.volume_db,-19+7*land-room,dt*2)
		audio.volume_db=lerpf(audio.volume_db,-19+6*land-room,dt*2)
	gear.update_gear(f)
	landing.follow()
	expire-=dt
func _process(_dt):
	if screen in ['intro','shop','pause'] and (_shop_recovery_due or not _shop_recovery.is_empty()) and Time.get_ticks_msec()>=_shop_next_replay_msec:
		_shop_next_replay_msec=Time.get_ticks_msec()+120
		_step_shop_recovery()
	if screen=='play':
		_refresh_pointer_ui()
		_turn_view(pointer.web_motion(get_viewport().get_visible_rect().size))
		station_shop.set_offered(_can_open_shop())
	else:
		ring_time+=_dt
		w.water.material_override.set_shader_parameter('ring',Vector3(ring_at.x,ring_at.z,ring_time))
	w.reflect_lake(p.eye)
	if screen=='tank':
		for i in range(3,tank.get_child_count()):
			var obj=tank.get_child(i)
			var a=Time.get_ticks_msec()*.00055+i*1.68
			obj.position=Vector3(1.84*sin(a),.79*sin(a*.48+i),.44*cos(a))
			obj.rotation.y=atan2(.44*sin(a),1.84*cos(a))

func set_audio(enabled):
	audible=enabled
	for layer in [audio,wind,shore_audio]:
		if enabled: layer.play(randf_range(1.0,12.0))
		else: layer.stop()
	if not audible: splash.stop()
