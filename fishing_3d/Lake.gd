extends Node3D
const SanbitReservoir=preload('res://Reservoir.gd')
var w=SanbitReservoir.new()
const MapCatalog=preload('res://maps/MapCatalog.gd')
const MapPicker=preload('res://maps/MapPicker.gd')
## The place being fished. It is not saved: every visit starts at the reservoir.
var map_id:=MapCatalog.DEFAULT
var picker=MapPicker.new()
var _ambience:={}
var _travel_audio_rng := RandomNumberGenerator.new()
var _travel_to:=''
var _travel_at:=0
## The picker was opened from the sign by the dock, not by Esc.
var _from_sign:=false
var sign_prompt
var p=preload('res://Walker.gd').new()
var f=preload('res://Angling.gd').new()
var gear=preload('res://Tackle.gd').new()
var wind=AudioStreamPlayer.new()
var shore_audio=AudioStreamPlayer.new()
var splash=AudioStreamPlayer3D.new()
## The result card's bell: CatchChime.FIRST, CatchChime.RECORD or nothing.
var chime=AudioStreamPlayer.new()
var catch_news:=StringName()
## Bells made once per kind, so a result card never builds one while it opens.
var _chime_clips:={}
var audible=false
var ring_time=10.0
var ring_at=Vector3.ZERO
var audio=AudioStreamPlayer.new()
var hud=preload("res://Hud.gd").new()
## Title bar, start button, place cards' frame, play corner buttons, bait chip.
var chrome=preload('res://ui/Chrome.gd').new()
var ui=CanvasLayer.new()
const FishingPointer=preload('res://scripts/input/FishingPointer.gd')
var pointer=FishingPointer.new()
var pointer_help: Label
## The first fishing lesson's line, shown on the play screen until a first fish.
var lesson: Label
## True once a fish has been landed in this visit, before any record is kept.
var _landed_once:=false
var pointer_relock := Button.new()
var bail_control := Button.new()
var _bail_contacts: Dictionary[Vector3i,bool] = {}
var _closed_tap:=false
var _bail_compact:=false
var page_prev := Button.new()
var page_next := Button.new()
var page_info: Label
var _library_page := 0
var _page_touch_index := -1
var _page_emulated_down := false
const LIBRARY_PAGE_SIZE := 9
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
var shade=ColorRect.new()
var expire=0.0
var landing=preload('res://Landing.gd').new()
var card=preload('res://CatchCard.gd').new()
var pending={}
const CatchJournal=preload('res://scripts/save/CatchJournal.gd')
const CatchLog=preload('res://scripts/records/CatchLog.gd')
const CatchLogPanel=preload('res://scripts/records/CatchLogPanel.gd')
const BookHints=preload('res://scripts/records/BookHints.gd')
const FirstLesson=preload('res://scripts/fishing/FirstLesson.gd')
const LOG_UNAVAILABLE := '이 창에서는 조과 일지를 열 수 없어요.'
## The catch log pages: the list, the requests, then one page per fish.
const LOG_FIXED_PAGES := 2
var log_panel=CatchLogPanel.new()
var _log_page := 0
## Angling's lines that come while a catch is on screen; they follow the
## card's own closing line instead of being covered by it.
var _later_notices: Array[String] = []
const GameClock=preload('res://scripts/fishing/GameClock.gd')
const Weathers=preload('res://scripts/fishing/Weathers.gd')
const Tides=preload('res://scripts/fishing/Tides.gd')
const CatchChime=preload('res://scripts/audio/CatchChime.gd')
const Soundscape=preload('res://scripts/audio/Soundscape.gd')
const TackleSounds=preload('res://scripts/audio/TackleSounds.gd')
## The rod's swish and the line's snap, and apart from them the reel's ratchet
## and the drag, so a click never cuts off a strike.
var tackle_audio=AudioStreamPlayer.new()
var spool_audio=AudioStreamPlayer.new()
var spool=TackleSounds.new()
## The last rod or line sound: TackleSounds.STRIKE, SNAP, REEL, DRAG or nothing.
var tackle_news:=StringName()
var _tackle_clips:={}
## The outing's hour and the weather where the angler stands. They shape the
## bites (f.bite_conditions) and run only while the play screen is up.
var clock=GameClock.new()
var weather=Weathers.new()
const PERIOD_NEWS := {
	'dawn':'새벽이에요. 포식어와 붕어·잉어가 깨어나요',
	'day':'해가 떴어요. 입질이 평소대로 돌아와요',
	'dusk':'저녁이에요. 입질이 살아나는 시간이에요',
	'night':'밤이 됐어요. 메기와 장어가 움직여요',
}
const ExtendedCollectionStore=preload('res://scripts/save/ExtendedCollectionStore.gd')
const WebSaveProfile=preload('res://scripts/save/WebSaveProfile.gd')
const WEB_NO_RECORD='이 창에서는 새 낚시 기록을 저장할 수 없어요. X를 눌러 기록 없이 방생할 수 있어요.'
var _web_profile: WebSaveProfile
const SizeClass=preload('res://scripts/data/SizeClass.gd')
const SanbitCatchProfile=preload('res://scripts/data/SanbitCatchProfile.gd')
var journal
var save_path=SAVE
# Read-only gameplay view of the active CatchJournal's committed records.
var records=[]
## Species past the original nine are saved apart from the v1 journal, so an
## older nine-species build cannot drop them. Null when records are off.
var collection=null
var ext_records=[]
var _retry_from_disk=false
var _web_save_hint_shown=false
var tank=Node3D.new()
var tank_cam=Camera3D.new()
const AquariumPresentation=preload("res://assets/AquariumPresentation.gd")
const AquariumNavigator=preload("res://scripts/aquarium/AquariumNavigator.gd")
const AquariumDecor=preload("res://scripts/aquarium/AquariumDecor.gd")
const AquariumResidentOrder=preload("res://scripts/aquarium/AquariumResidentOrder.gd")
var _aquarium_order: AquariumResidentOrder
var aquarium_nav=AquariumNavigator.new()
var aquarium_decor=AquariumDecor.new()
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
const WebShopProtectedPort=preload("res://scripts/shop/WebShopProtectedPort.gd")
var station_shop=StationShop.new()
var _points_requested := OS.has_feature("web") and OS.has_feature(WebShopProtectedPort.POINTS_FEATURE)
var _points_port: WebShopProtectedPort
var _points_ui_bound := false
var _points_opt_in := false
var _points_init_failed := false
var _points_activation_requested := false
var _points_active := false
var _points_grant_due := false
var _points_grant_in_flight := false
var _points_record_in_flight := false
var _points_next_pump := 0
var _points_next_grant := 0
var _points_result_ready_msec := 0
var _points_unproved_release := false
var _points_result_id := 0
var _points_durability_closed := false
var _points_staged_record := {}
const POINTS_CATCH_WAIT := '브라우저가 기록을 확인 중이에요. 같은 물고기를 다시 저장하지 않아요.'
const POINTS_CATCH_UNKNOWN := '이전 저장 결과를 확인하지 못했어요. 새로운 기록은 쓰지 않아요.'
const POINTS_NO_NEW_RECORD := '이 창에서는 새 기록을 쓰지 않아요. 나중에 다시 열어 저장 결과를 확인할 수 있어요.'
var _points_last_view := {}
var _points_intro: PanelContainer
var _points_intro_note: Label
var _points_enter: Button
var _points_basic: Button
var _points_ready_keys_up := false
# Intent is independent of admission: an unavailable protected profile
# must not gain an ordinary-session bait by falling back.
const PROTECTED_WEB_PROFILE_FEATURE := "sanbit_guarded_profile_v1"
var _protected_tackle_requested := OS.has_feature("web") and OS.has_feature(PROTECTED_WEB_PROFILE_FEATURE)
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
func _ready():
	_web_profile=WebSaveProfile.new()
	if _web_profile.mode==WebSaveProfile.Mode.BLOCKED:
		_stop_unconfirmed_web_boot()
		return
	_web_profile.observe_suspension(_on_web_profile_suspended)
	if _points_requested:
		_points_port=WebShopProtectedPort.new()
		if not _points_port.bind_profile(_web_profile,save_path):
			_points_port=null
	add_child(w)
	add_child(p)
	_arrive()
	add_child(f)
	add_child(gear)
	gear.setup(w,p.eye)
	add_child(landing)
	landing.setup(self)
	f.landed.connect(landed)
	f.notice.connect(_angling_notice)
	f.struck.connect(_on_struck)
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
	_apply_beds()
	add_child(splash)
	tackle_audio.volume_db=-8
	add_child(tackle_audio)
	spool_audio.volume_db=-14
	add_child(spool_audio)
	add_child(audio)
	chime.volume_db=-9
	add_child(chime)
	add_child(ui)
	ui.add_child(shade)
	ui.add_child(hud)
	ui.add_child(chrome)
	hud.game=self
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color=Color('09161b30')
	shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	title=label(66,.066,.49,900,100)
	hint=label(21,.07,.66,1070,100)
	status=label(20,.045,.055,1170,45)
	pointer_help=label(18,.045,.12,1170,36)
	lesson=label(20,.5,.17,1040,40)
	lesson.position.x-=520
	lesson.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	lesson.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	var lesson_box:=StyleBoxFlat.new()
	lesson_box.bg_color=Color('07181dcc')
	lesson_box.set_corner_radius_all(22)
	lesson_box.border_color=Color('d6891766')
	lesson_box.set_border_width_all(1)
	lesson_box.content_margin_left=18
	lesson_box.content_margin_right=18
	lesson.add_theme_stylebox_override('normal',lesson_box)
	lesson.accessibility_name='처음 낚시 안내'
	lesson.accessibility_live=DisplayServer.LIVE_POLITE
	lesson.hide()
	_setup_pointer_relock()
	_setup_bail()
	pointer.setup()
	dot=label(27,.5,.5,35,40)
	dot.position-=Vector2(5,21)
	dot.text='·'
	message=label(25,.5,.84,1040,64)
	message.position.x-=520
	message.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	message.modulate=Color('ffd38c')
	sign_prompt=label(23,.5,.76,640,40)
	sign_prompt.position.x-=320
	sign_prompt.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	sign_prompt.text='E  다른 낚시터로 가기'
	sign_prompt.hide()
	_setup_page_controls()
	card.game=self
	ui.add_child(card)
	_setup_log_panel()
	if _game_records_allowed():
		journal=CatchJournal.new(save_path,_v1_species())
		records=journal.records
		_load_collection()
		if not _points_requested:
			# Named after this save, so each save keeps its own log. The
			# protected points shell owns every write there, so it keeps none.
			f.catch_log=CatchLog.new(CatchLog.path_for(save_path))
			_aquarium_order=AquariumResidentOrder.new(AquariumResidentOrder.path_for(save_path),
				_aquarium_order_revision(),records,ext_records)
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
	if _game_records_allowed():
		aquarium_decor.configure(tank_cam,aquarium_save_path,Callable(AquariumPresentation,"_sand_y"),ui)
	aquarium_decor.editing_changed.connect(aquarium_nav.set_editing)
	_sync_tank_from_journal()
	add_child(station_shop)
	station_shop.setup(ui,null)
	station_shop.open_requested.connect(_open_shop)
	station_shop.exit_requested.connect(_leave_shop)
	var proof: Variant = _shop_owner.call() if not _points_requested and _shop_owner.is_valid() else false
	var owner_proven: bool = proof is bool and proof and _same_shop_save_profile()
	if OS.has_feature('web'): owner_proven=false
	_shop_admission=ShopWalletAdmission.new(_shop_profile_dir,owner_proven)
	_apply_shop_admission(_shop_admission.inspect())
	if _shop_can_write: _schedule_shop_recovery()
	if _points_port!=null:
		_points_ui_bound=station_shop.configure_points_port(_points_buy_line,_points_equip_line)
		if _points_ui_bound:
			_build_points_intro()
		else:
			_points_port.retire()
			_points_port=null
	if _protected_tackle_requested or _points_requested:
		f.set_cast_resolver(_resolve_accepted_cast)
	ui.add_child(picker)
	picker.setup(self)
	chrome.setup(self)
	menu('intro')
	if journal!=null and not journal.notice.is_empty(): status.text=journal.notice
	elif collection!=null and not collection.notice.is_empty(): status.text=collection.notice
	if OS.has_feature('web') and not OS.is_userfs_persistent():
		status.text+='     /     브라우저를 닫으면 기록이 사라질 수 있어요.'
func _stop_unconfirmed_web_boot() -> void:
	set_process(false)
	set_physics_process(false)
	set_process_input(false)
	# No canonical journal, decorations, wallet, or child-game startup.
	for pending_node: Node in [w,p,f,gear,wind,shore_audio,splash,audio,hud,chrome,pointer_relock,shade,landing,card,tank_cam,tank,aquarium_nav,aquarium_decor,station_shop,picker]:
		pending_node.free()
	add_child(ui)
	var blocked: Label = label(24,.06,.65,900,64)
	blocked.text='저장 세션을 확인할 수 없어 게임을 시작하지 않았어요. 페이지를 다시 열어 주세요.'

func _on_web_profile_suspended(_args: Array) -> void:
	# The shell keeps the browser lock; new game mutations are disarmed.
	if _points_port!=null:
		if _points_opt_in or _points_active:
			_points_forbid_further_saves()
		else:
			_points_port.retire()
		_points_refresh()
	if is_instance_valid(aquarium_decor): aquarium_decor.set_active(false)
	if is_instance_valid(station_shop): station_shop.set_writes_allowed(false)
	f.catch_log=null
	if screen=='result' and not _points_durability_closed: card.save_failed(WEB_NO_RECORD)

func _game_records_allowed() -> bool:
	if _points_requested:
		return (not _points_durability_closed and _points_port!=null
			and save_path==WebShopProtectedPort.CANONICAL_CATCH and _points_port.permits_bound_records())
	return _web_profile.permits_game_records()

func _aquarium_order_revision() -> Array:
	return [journal.display_snapshot_digest(),collection.display_snapshot_digest()]

func _aquarium_view() -> Dictionary:
	if _aquarium_order!=null and not _points_requested:
		return _aquarium_order.project(records,ext_records)
	var fish=catch_view().filter(func(r): return r.get('place','tank')=='tank')
	return {"fish":fish.slice(maxi(0,fish.size()-AquariumResidentOrder.LIMIT)),"uncertain":false}

func _aquarium_catch_committed(source: String, in_tank: bool, adopted: bool) -> void:
	if _aquarium_order!=null and not _points_requested and _game_records_allowed():
		_aquarium_order.committed(_aquarium_order_revision(),source if in_tank else "",adopted)

func _sync_tank_from_journal():
	# The camera, backdrop and light are always the first three nodes.
	for i in range(tank.get_child_count()-1,2,-1): tank.get_child(i).free()
	for rec in _aquarium_view().fish: stock(rec)
func stock(rec):
	if tank.get_child_count()>=3+AquariumResidentOrder.LIMIT: tank.get_child(3).free()
	var o=gear.fish(tank,int(rec.id),float(rec.cm),int(rec.get('appearance_seed',0)))
	o.scale=Vector3.ONE*clampf(float(rec.cm)/50,.51,1.26)
func landed(i,cm):
	if SanbitCatchProfile.grams_per_cm3_for(i)<=0.0 or not (cm is float or cm is int) or not is_finite(cm) or cm<=0.0:
		return
	var grams := preload("res://scripts/data/Individual.gd").weight_grams(i,cm,f.appearance_seed)
	if grams<=0: return
	_landed_once=true
	pending={'id':i,'cm':snappedf(cm,.1),'grams':grams}
	if f.appearance_seed>0: pending.appearance_seed=f.appearance_seed
	menu('lift')
	landing.lift()
func present():
	var best=0.0
	var seen=false
	for rec in catch_view():
		if int(rec.id)==pending.id:
			seen=true
			best=maxf(best,rec.cm)
	menu('result')
	card.open(pending.cm>best,not seen)
	_ring_catch_news(CatchChime.FIRST if not seen else (CatchChime.RECORD if pending.cm>best else StringName()))
	if _points_requested:
		_points_result_id+=1
		_points_result_ready_msec=Time.get_ticks_msec()+180
	if not _game_records_allowed():
		card.save_failed(POINTS_NO_NEW_RECORD if _points_durability_closed else WEB_NO_RECORD)
		return
	if _can_offer_catch_reward():
		card.show_shop_rewards(ShopCatalog.receipt_value('bag'),ShopCatalog.receipt_value('tank'))
		if _points_requested: card.note='포인트는 브라우저가 저장을 확인한 뒤 들어와요.'
	if not _web_save_hint_shown and OS.has_feature('web') and not OS.is_userfs_persistent():
		_web_save_hint_shown=true
		card.note='이 창을 닫으면 낚시 기록이 사라질 수 있어요.'
## Rings the result card's bell for a new species or a new personal best.
## The clip is set even when sound is off, so the choice can be checked.
## The bell for a kind of news, made the first time it is asked for.
func chime_clip(kind: StringName) -> AudioStreamWAV:
	if not _chime_clips.has(kind):
		_chime_clips[kind]=CatchChime.clip(kind)
	return _chime_clips[kind]

func _ring_catch_news(kind: StringName) -> void:
	catch_news=kind
	chime.stop()
	chime.stream=chime_clip(kind)
	if audible and chime.stream!=null: chime.play()
func decide(place):
	if screen!='result' or pending.is_empty() or card.confirming_unrecorded or place not in ['bag','tank','release']: return
	if _points_requested and _points_active and _points_result_unconfirmed():
		if not _game_records_allowed():
			_points_forbid_further_saves()
			card.hold_points_record(POINTS_CATCH_UNKNOWN)
			return
		if _points_projection().phase!='ready' or not _points_staged_record.is_empty():
			card.hold_points_record(POINTS_CATCH_WAIT)
			return
	if not _game_records_allowed():
		card.save_failed(POINTS_NO_NEW_RECORD if _points_durability_closed else WEB_NO_RECORD)
		return
	if ExtendedCollectionStore.is_extended(int(pending.id)):
		_decide_extended(place)
		return
	var track_points := false
	if _points_requested and _points_active:
		var point_phase: String = _points_projection().phase
		if point_phase=='blocked':
			_points_forbid_further_saves()
			return
		if point_phase!='ready' or _points_grant_due or _points_grant_in_flight:
			card.save_failed('앞선 낚시 기록과 포인트를 확인하고 있어요. 잠시 기다리거나 기록 없이 방생할 수 있어요.')
			return
		track_points=true
	var target=journal
	if _retry_from_disk or not _previous_receipt_submission.is_empty():
		target=CatchJournal.new(save_path,_v1_species())
		if not _previous_receipt_submission.is_empty():
			var prior: int = target.probe_receipt(_previous_receipt_submission)
			var history_matches: bool = target.continues_history(records)
			if prior==OK and history_matches:
				# This legacy recovery isn't a completed browser checkpoint.
				if track_points:
					_points_forbid_further_saves()
				else:
					_complete_catch(target,_previous_receipt_submission,true)
				return
			if prior!=ERR_DOES_NOT_EXIST:
				if track_points:
					_points_forbid_further_saves()
				else:
					card.save_failed('이전 저장 결과를 확인하지 못했어요. 새 기록을 쓰지 않았어요.')
				return
			if not history_matches:
				if not _retry_from_disk and records.is_empty() and target.records.is_empty():
					# A definitively absent first receipt can retry on the original
					# journal. A missing existing prefix must never start afresh.
					target=journal
				else:
					if track_points:
						_points_forbid_further_saves()
					else:
						card.save_failed('이전 기록을 확인할 수 없어요. 기록 파일은 그대로 둘게요.')
					return
			_previous_receipt_submission={}
			card.previous_save_uncertain=false
		if _retry_from_disk and not target.continues_history(records):
			if track_points:
				_points_forbid_further_saves()
			else:
				card.save_failed('이전 기록을 확인할 수 없어요. 기록 파일은 그대로 둘게요.')
			return
	if track_points:
		# Do not use Lake's Journal object: its records array is the live bag,
		# book and aquarium projection. Append only to a detached same-history
		# reader, even when the previous wrapper referred to the active object.
		if target==journal:
			target=CatchJournal.new(save_path,_v1_species())
		var same_visible_history: bool=target.records.size()==records.size() and target.continues_history(records)
		if not same_visible_history and target.records.is_empty() and records.is_empty():
			# A fresh profile has no primary yet. Journal must positively prove
			# there is no previous primary or pending backup/temp. The controller
			# independently requires its exact previously witnessed null hash.
			var empty: Dictionary=target.read_reward_outbox()
			same_visible_history=empty.error==OK and not empty.primary_exists and empty.receipts.is_empty()
		if not same_visible_history:
			_points_forbid_further_saves()
			return
	var rec=pending.duplicate()
	rec.place=place
	var existing_tag := _pending_receipt
	if place in ['bag','tank']:
		if _pending_receipt.is_empty() and _prepare_catch_reward(target):
			_pending_receipt=CatchJournal.new_receipt_id()
		if not _pending_receipt.is_empty():
			rec.receipt_id=_pending_receipt
	# A retired Points lease must not be used even for an already allocated ID.
	if _points_requested and not _game_records_allowed():
		_points_forbid_further_saves()
		return
	var record_permit := ""
	if track_points:
		record_permit=_points_port.begin_catch_record(rec)
		if record_permit.is_empty():
			_pending_receipt=existing_tag  # No new append was issued here.
			if not _game_records_allowed() or _points_projection().phase=='blocked':
				_points_forbid_further_saves()
			else:
				card.save_failed('포인트에 연결할 기록을 확인하지 못했어요. 새 기록은 쓰지 않았어요.')
			return
	if rec.has('receipt_id'):
		_previous_receipt_submission=rec.duplicate()
	var error=target.append(rec)
	if track_points:
		var replayed: bool=target.last_append_replayed
		if error!=OK and rec.has('receipt_id') and _game_records_allowed():
			# A local exact probe may classify the attempted append, never
			# confirm persistence or publish a row to the player.
			var seen := CatchJournal.new(save_path,_v1_species())
			if seen.probe_receipt(rec)==OK and seen.continues_history(records):
				target=seen
				error=OK
				replayed=true
		if error==OK:
			_points_staged_record={"permit":record_permit,"result":_points_result_id,
				"target":target,"row":rec.duplicate(true),"replayed":replayed}
			if not _game_records_allowed() or not _points_port.finish_catch_record(record_permit,true):
				_points_forbid_further_saves()
			else:
				_points_record_in_flight=true
				card.hold_points_record(POINTS_CATCH_WAIT)
			return
		# No UI or wallet commit on a false/ambiguous local result. The pure
		# controller can return to ready only after a new exact unchanged read.
		_points_unproved_release=not rec.has('receipt_id')
		if _game_records_allowed():
			_points_port.finish_catch_record(record_permit,false)
		if not _game_records_allowed() or _points_projection().phase=='blocked':
			_points_forbid_further_saves()
		else:
			card.hold_points_record(POINTS_CATCH_WAIT)
		return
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

func _complete_catch(target, rec: Dictionary, replayed: bool, witnessed_points: bool = false) -> void:
	var adopted: bool=target!=journal
	if adopted:
		# Never adopt a retry snapshot or its tank until the new catch commits.
		journal=target
		records=journal.records
	_aquarium_catch_committed(AquariumResidentOrder.LEGACY,rec.place=='tank' and not replayed,adopted)
	if adopted: _sync_tank_from_journal()
	elif rec.place=='tank' and not replayed:
		stock(rec)
	_log_kept_catch()
	var notice: String = ({'tank':'수족관 입수','bag':'보관 완료','release':'방생 완료'})[rec.place]
	if rec.has('receipt_id'):
		if _points_requested:
			if witnessed_points:
				notice+=' · 포인트 적립 확인 중'
			else:
				notice+=' · 포인트 저장은 아직 확인하지 못했어요.'
		else:
			var credit := _credit_committed_catch(rec)
			if credit>0: notice+=' · 포인트 +%d점' % credit
			elif credit<0: notice+=' · 포인트 저장은 아직 확인하지 못했어요.'
	_finish_catch(rec.place,notice)

## The fish on the card is kept now, in either collection, so it reaches the
## log too; one let go without a record never does.
func _log_kept_catch() -> void:
	if not pending.is_empty(): f.log_landed(int(pending.id),float(pending.cm))

func release_unrecorded():
	if screen!='result' or pending.is_empty(): return
	if not card.can_release_unrecorded or not card.confirming_unrecorded: return
	if _points_result_unconfirmed():
		# This doesn't undo the prior append or start another one. The owner
		# may see its durable result next time this browser profile mounts.
		_points_forbid_further_saves()
		_points_staged_record={}
		_points_unproved_release=false
		_retry_from_disk=false
		_pending_receipt=""
		_previous_receipt_submission={}
		pending={}
		card.hide()
		landing.clear_fish()
		menu('pause')
		notify('저장 결과를 확인하지 못했어요. 이전 기록은 다음 실행에 나타날 수 있어요.')
		return
	var text := '기록 없이 방생했어요.'
	if _points_requested and not _previous_receipt_submission.is_empty() and not _game_records_allowed():
		text='새 기록 없이 방생했어요. 이전 선택의 저장 여부는 확인하지 못했어요.'
	elif not _previous_receipt_submission.is_empty():
		var seen=CatchJournal.new(save_path,_v1_species())
		var result: int=seen.probe_receipt(_previous_receipt_submission)
		if result==OK and seen.continues_history(records):
			_complete_catch(seen,_previous_receipt_submission,true)
			return
		if result!=ERR_DOES_NOT_EXIST or (not records.is_empty() and not seen.continues_history(records)):
			text='새 기록 없이 방생했어요. 이전 선택의 저장 여부는 확인하지 못했어요.'
	_finish_catch('release',text)
func _finish_catch(place, notice):
	_points_unproved_release=false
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
func _next_later_notice() -> void:
	# The HUD shows a line only while the rod is idle; a new cast holds the rest.
	if expire<=0 and f.phase=='idle' and not _later_notices.is_empty():
		notify(_later_notices.pop_front())
## Runs the outing's clock and weather by one play frame. A new period or
## weather waits for the rod to rest, like the other later notices.
func _tick_conditions(dt: float) -> void:
	var before: String=clock.period()
	var tide_before: String=tide_here()
	var passed: float=clock.advance(dt)
	var changed: bool=weather.advance(passed)
	var now: String=clock.period()
	var tide_now: String=tide_here()
	if now!=before:
		_later_notices.append(PERIOD_NEWS[now])
	if tide_now!=tide_before and Tides.NEWS.has(tide_now):
		_later_notices.append(Tides.NEWS[tide_now])
	if changed:
		_later_notices.append('날씨가 바뀌었어요: %s' % Weathers.word(weather.current))
	_sync_bite_conditions()
## The tide where the angler stands now, or '' at a freshwater place.
func tide_here() -> String:
	return Tides.stage_at(map_id,clock.minute)
## Hands the hour, weather and tide to the rod. A cast keeps the conditions it
## was thrown in, so its bite, its notice and its log entry all agree.
func _sync_bite_conditions() -> void:
	if f.phase!='idle':
		return
	f.bite_conditions['time']=clock.period()
	f.bite_conditions['weather']=weather.current
	var tide:=tide_here()
	if tide.is_empty(): f.bite_conditions.erase('tide')
	else: f.bite_conditions['tide']=tide
## How the hour and the weather move the birds, wind and shore beds, in dB.
## The world's sound follows the clock, not the cast in the water. The offsets
## are worked out again only when the part of the day or the weather changes,
## so the physics frame reads a kept table; callers must not change it.
var _sound_period:=''
var _sound_weather:=''
var _sound_bias:={}
func sound_bias() -> Dictionary:
	var period:String=clock.period()
	var now:String=weather.current
	if period!=_sound_period or now!=_sound_weather or _sound_bias.is_empty():
		_sound_period=period
		_sound_weather=now
		_sound_bias=Soundscape.offsets(period,now)
		# Shared with every caller: a write would change the beds, so refuse it.
		_sound_bias.make_read_only()
	return _sound_bias
## The hour, the part of the day and the weather, as the HUD shows them.
## While a cast is out, the part of the day and the weather are the ones the
## cast was thrown in, so the line agrees with what can bite; the clock still
## runs, and the news of a new period waits for the rod to rest.
func conditions_text() -> String:
	var period_id: String=clock.period()
	var weather_id: String=weather.current
	var tide_id: String=tide_here()
	if f!=null and f.phase!='idle':
		period_id=str(f.bite_conditions.get('time',period_id))
		weather_id=str(f.bite_conditions.get('weather',weather_id))
		tide_id=str(f.bite_conditions.get('tide',tide_id))
	var said: String='%s · %s · %s' % [clock.text(),GameClock.WORDS.get(period_id,GameClock.WORDS[clock.period()]),Weathers.word(weather_id)]
	return said if Tides.word(tide_id).is_empty() else '%s · %s' % [said,Tides.word(tide_id)]
## Steps the outing's part of the day on the title or pause screen and sets
## the clock to that period's outing hour. News of a period that the step
## skipped past is dropped, since the picker already says where the day is.
## Refused while a cast is out, so the clock never leaves the period the cast
## bites in; the picker says to reel in first.
func choose_outing(step: int) -> bool:
	if f.phase!='idle':
		picker.refresh()
		return false
	clock.start_outing(GameClock.period_after(clock.period(),step))
	_drop_notices(PERIOD_NEWS.values()+Tides.NEWS.values())
	_sync_bite_conditions()
	picker.refresh()
	return true
## Takes the given lines out of the news that waits for the rod to rest, and
## off the screen if one of them is showing (the pause screen stops its clock).
func _drop_notices(stale: Array) -> void:
	var kept: Array[String]=[]
	for line in _later_notices:
		if not stale.has(line): kept.append(line)
	_later_notices=kept
	# The first arrival comes before the message label exists.
	if message!=null and expire>0.0 and stale.has(message.text):
		expire=0.0
func _angling_notice(text: String) -> void:
	if screen in ['lift','release','result']:
		_later_notices.append(text)
	else:
		notify(text)
func menu(next, capture_click=false):
	var was_visit: bool = screen in ['tank','shop']
	var is_visit: bool = next in ['tank','shop']
	var weather_tank_boundary: bool = (screen=='tank')!=(next=='tank')
	# Even a fresh play entry can hand off the pointer; pause the old epoch.
	if weather_tank_boundary or screen=='play':
		var sanbit := _sanbit_weather_world()
		if sanbit!=null:
			if screen=='play':
				sanbit.pause_sanbit_weather()
			if weather_tank_boundary:
				sanbit.set_sanbit_weather_aquarium(next=='tank')
	screen=next
	_page_touch_index=-1
	_page_emulated_down=false
	if next in ['bag','book']:
		_library_page=0
	if next=='log':
		_log_page=0
	if was_visit and not is_visit:
		_aquarium_walk_guard=_aquarium_movement_held()
	elif is_visit and not was_visit:
		# A stationary menu entry must not carry the lake walk's momentum.
		p.velocity.x=0.0
		p.velocity.z=0.0
	if next!='pause': _from_sign=false
	elif not _from_sign: set_audio(false)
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
	aquarium_decor.set_active(next=='tank' and _game_records_allowed())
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
	log_panel.visible=next=='log'
	hud.visible=play
	_refresh_bail()
	_refresh_lesson()
	status.visible=not play
	status.text='물빛 산책     /     '+place_title()
	title.anchor_top=.49
	title.offset_top=0
	title.add_theme_font_size_override('font_size',66)
	hint.anchor_top=.66
	hint.offset_top=0
	match screen:
		'lift','release','result','shop':
			title.hide()
			hint.hide()
			shade.hide()
			status.hide()
		'intro','pause':
			title.text=place_title() if next=='intro' else ('낚시터 이동' if _from_sign else '잠시 쉬어 가기')
			hint.text='클릭 또는 Enter로 시작     WASD 걷기     좌우 방향키 시점     Shift 달리기     Space 점프\nV 또는 화면 베일 버튼으로 열기 → 좌클릭을 눌렀다 떼서 던지기 → 착수 후 닫기\n입질: 좌클릭으로 챔질·감기 / 끌기·터치: 톡 눌러 떼고 다시 눌러 감기     우클릭: 챔질·당기기\nB 지렁이/새우     N 작은 물고기 미끼     Z 채비 바꾸기     I 가방     J 도감     O 조과 일지\nT 수족관     F 조명     M 소리 켜기/끄기     E 표지판에서 낚시터 이동     Esc 일시 정지'
			# The controls live in Settings; the title shows the first move only.
			hint.hide()
		'tank':
			title.text='나의 수족관'
			title.anchor_top=.085
			hint.anchor_top=.84
			var uncertain: bool=_aquarium_order!=null and not _points_requested and _aquarium_view().uncertain
			hint.text=('전시 중인 물고기 %d마리   ·   Esc로 돌아가기' if uncertain else
				'최근 입수한 물고기 %d마리   ·   Esc로 돌아가기') % (tank.get_child_count()-3)
			if uncertain: hint.text+='\n이전 기록의 전체 입수 순서는 알 수 없어요.'
		'bag','book':
			title.anchor_top=.14
			hint.anchor_top=.32
			_render_library()
		'log':
			title.hide()
			hint.anchor_top=.86
			_render_log()
	if next not in ['bag','book']:
		_refresh_page_controls(1)
	picker.visible=screen in ['intro','pause']
	picker.refresh()
	_points_refresh_intro()
	refresh_front()

## Lays out the title or pause screen around the place cards: a big title on
## the left on the title screen, a small one at the top while cards show.
func refresh_front() -> void:
	if screen in ['intro','pause'] and not (is_instance_valid(_points_intro) and _points_intro.visible):
		var high: bool=screen=='pause' or chrome.travel_open
		title.anchor_top=.075 if high else .30
		title.add_theme_font_size_override('font_size',44 if high else 66)
	chrome.refresh()

## Shows or hides the place cards after the bar's travel button.
func refresh_picker() -> void:
	refresh_front()
	picker.refresh()

## Leaves the title or pause screen for the water, at the chosen place.
func start_from_title(capture_click:=false) -> void:
	if _travel_to!='': travel(_travel_to)
	menu('play',capture_click)

## The catch log, or why it is not kept (O, or the corner button).
func open_log() -> void:
	if f.catch_log==null: notify(LOG_UNAVAILABLE)
	else: menu('log')

func _setup_log_panel() -> void:
	log_panel.name='CatchLogPanel'
	var theme := Theme.new()
	theme.default_font=preload('res://Gowun.ttf')
	theme.default_font_size=20
	log_panel.theme=theme
	var box := StyleBoxFlat.new()
	box.bg_color=Color('07181de3')
	box.border_color=Color('bed2c96e')
	box.set_border_width_all(1)
	box.set_corner_radius_all(12)
	box.set_content_margin_all(22)
	log_panel.add_theme_stylebox_override('panel',box)
	log_panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	ui.add_child(log_panel)
	log_panel.anchor_left=.5
	log_panel.anchor_right=.5
	log_panel.anchor_top=.12
	log_panel.anchor_bottom=.12
	log_panel.grow_horizontal=Control.GROW_DIRECTION_BOTH
	log_panel.hide()

## Fish with a record, in catalog order; fish the catalog lacks come last.
func _log_fish() -> Array:
	var fish: Array = [] if f.catch_log==null else f.catch_log.species()
	fish.sort_custom(_log_before)
	return fish

func _log_before(a, b) -> bool:
	var ra := _log_order(str(a))
	var rb := _log_order(str(b))
	return ra<rb if ra!=rb else str(a)<str(b)

func _log_order(species_id: String) -> int:
	var row := CatchLog.catalog_row(f.catalog,species_id)
	return f.catalog.size() if row<0 else row

func _render_log() -> void:
	var book=f.catch_log
	if book==null:
		return
	var fish := _log_fish()
	var pages := LOG_FIXED_PAGES+fish.size()
	_log_page=clampi(_log_page,0,pages-1)
	if _log_page==0:
		log_panel.show_list(book,f.catalog)
	elif _log_page==1:
		log_panel.show_requests(book,f.catalog)
	else:
		var id: String = str(fish[_log_page-LOG_FIXED_PAGES])
		var row := CatchLog.catalog_row(f.catalog,id)
		log_panel.show_fish(book,f.catalog,id,id if row<0 else str(f.catalog[row].name))
	hint.text='%d / %d 쪽   ·   좌우 방향키·PageUp/PageDown 쪽 넘기기   ·   클릭해서 돌아가기' % [_log_page+1,pages]
	if not book.notice.is_empty():
		hint.text=book.notice+'\n'+hint.text
	log_panel.reset_size()

func _turn_log_page(delta: int) -> void:
	if screen!='log' or f.catch_log==null:
		return
	var pages := LOG_FIXED_PAGES+_log_fish().size()
	var target := clampi(_log_page+delta,0,pages-1)
	if target!=_log_page:
		_log_page=target
		_render_log()

func _library_pages() -> int:
	return maxi(1,ceili(float(f.catalog.size())/float(LIBRARY_PAGE_SIZE)))

func _render_library() -> void:
	var is_book: bool = screen=='book'
	var pages := _library_pages()
	_library_page=clampi(_library_page,0,pages-1)
	var start := _library_page*LIBRARY_PAGE_SIZE
	var end := mini(start+LIBRARY_PAGE_SIZE,f.catalog.size())
	var view := catch_view()
	title.text='어류 도감' if is_book else '보관함    %d마리' % view.filter(func(r): return r.get('place','tank')=='bag').size()
	var discovered:=0
	var trophies:=0
	var rows:=''
	for i in f.catalog.size():
		var count=0
		var longest=0.0
		for rec in view:
			if int(rec.id)==i and (is_book or rec.get('place','tank')=='bag'):
				count+=1
				longest=maxf(longest,rec.cm)
				if SizeClass.of(i,rec.cm)==SizeClass.TROPHY: trophies+=1
		if is_book:
			if count>0: discovered+=1
			if i>=start and i<end:
				rows+='%02d     '%(i+1)
				if count:
					var species: Dictionary=f.catalog[i]
					var notice: String=species.get('conservation',{}).get('notice','')
					var detail: String=str(species.depth_min)+' ~ '+str(species.depth_max)+' m' if notice.is_empty() else '현실: '+notice
					rows+=species.name+'    ·    '+detail+'    /    최고 %.1f cm  %s'%[longest,SizeClass.NAMES[SizeClass.of(i,longest)]]+'\n'
				else:
					# Where a missing fish bites and when it bites best.
					var hint_line:=BookHints.line(f.catalog,i,catchable_species_weights)
					rows+='미발견'+(BookHints.SEP+hint_line if not hint_line.is_empty() else '')+'\n'
		elif i>=start and i<end:
			rows+='%s     %d마리     최대 %.1f cm\n'%[f.catalog[i].name,count,longest]
	hint.text=rows
	if is_book:
		status.text='%s     /     %d종 중 %d종 발견     /     트로피 %d마리' % [place_title(),f.catalog.size(),discovered,trophies]
	if pages>1:
		hint.text+='\n%d / %d 페이지   ·   좌우 방향키·PageUp/PageDown 페이지 이동   ·   클릭해서 돌아가기' % [_library_page+1,pages]
	else:
		hint.text+='\n클릭해서 돌아가기'
	_refresh_page_controls(pages)

func _turn_library_page(delta: int) -> bool:
	if screen not in ['bag','book']:
		return false
	var pages := _library_pages()
	if pages<=1:
		return false
	var target := clampi(_library_page+delta,0,pages-1)
	if target==_library_page:
		return false
	_library_page=target
	_render_library()
	return true

func _setup_page_controls() -> void:
	page_prev.name='PagePrev'
	page_next.name='PageNext'
	_style_library_button(page_prev,'이전 페이지',-250,-70)
	_style_library_button(page_next,'다음 페이지',70,250)
	page_info=label(20,.5,1.0,120,44)
	page_info.name='PageInfo'
	page_info.anchor_left=.5
	page_info.anchor_right=.5
	page_info.anchor_top=1.0
	page_info.anchor_bottom=1.0
	page_info.offset_left=-60
	page_info.offset_right=60
	page_info.offset_top=-94
	page_info.offset_bottom=-46
	page_info.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	page_info.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	page_info.add_theme_color_override('font_color',Color('ffdc94'))
	page_info.hide()
	page_prev.hide()
	page_next.hide()

func _style_library_button(button: Button, text: String, left: float, right: float) -> void:
	ui.add_child(button)
	button.anchor_left=.5
	button.anchor_right=.5
	button.anchor_top=1.0
	button.anchor_bottom=1.0
	button.offset_left=left
	button.offset_right=right
	button.offset_top=-94
	button.offset_bottom=-46
	button.text=text
	button.focus_mode=Control.FOCUS_NONE
	button.mouse_filter=Control.MOUSE_FILTER_IGNORE
	button.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	button.add_theme_font_override('font',preload('res://Gowun.ttf'))
	button.add_theme_font_size_override('font_size',19)
	var normal := StyleBoxFlat.new()
	normal.bg_color=Color('07181de3')
	normal.border_color=Color('bed2c96e')
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(9)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color=Color('23574f')
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color=Color('0b1c2077')
	disabled.border_color=Color('7f978d55')
	var focus := normal.duplicate() as StyleBoxFlat
	focus.draw_center=false
	focus.border_color=Color('ffdc94')
	focus.set_border_width_all(2)
	button.add_theme_stylebox_override('normal',normal)
	button.add_theme_stylebox_override('hover',hover)
	button.add_theme_stylebox_override('pressed',hover)
	button.add_theme_stylebox_override('disabled',disabled)
	button.add_theme_stylebox_override('focus',focus)
	button.add_theme_color_override('font_color',Color('fff4dd'))
	button.add_theme_color_override('font_hover_color',Color('fff4dd'))
	button.add_theme_color_override('font_pressed_color',Color('fff4dd'))
	button.add_theme_color_override('font_disabled_color',Color('8ea29a'))

func _refresh_page_controls(pages: int) -> void:
	var shown: bool = screen in ['bag','book'] and pages>1
	if is_instance_valid(page_prev): page_prev.visible=shown
	if is_instance_valid(page_next): page_next.visible=shown
	if is_instance_valid(page_info): page_info.visible=shown
	if not shown:
		return
	page_prev.disabled=_library_page<=0
	page_next.disabled=_library_page>=pages-1
	page_info.text='%d / %d' % [_library_page+1,pages]

func _page_zone_at(position: Vector2) -> int:
	if screen not in ['bag','book'] or _library_pages()<=1:
		return 0
	if page_prev.visible and page_prev.get_global_rect().has_point(position):
		return -1
	if page_next.visible and page_next.get_global_rect().has_point(position):
		return 1
	return 0

func _route_library_pages(e: InputEvent) -> bool:
	if screen not in ['bag','book']:
		return false
	var pages := _library_pages()
	if pages<=1:
		_page_touch_index=-1
		_page_emulated_down=false
		return false
	if e is InputEventKey:
		if not e.pressed or e.echo or e.ctrl_pressed or e.alt_pressed or e.meta_pressed:
			return false
		var code: int = e.keycode
		var physical: int = e.physical_keycode
		if code in [KEY_LEFT,KEY_PAGEUP] or physical in [KEY_LEFT,KEY_PAGEUP,KEY_A]:
			_turn_library_page(-1)
			get_viewport().set_input_as_handled()
			return true
		if code in [KEY_RIGHT,KEY_PAGEDOWN] or physical in [KEY_RIGHT,KEY_PAGEDOWN,KEY_D]:
			_turn_library_page(1)
			get_viewport().set_input_as_handled()
			return true
		return false
	if e is InputEventScreenTouch:
		if e.pressed:
			var zone := _page_zone_at(e.position)
			if zone!=0:
				_page_touch_index=e.index
				if not _page_emulated_down:
					_turn_library_page(zone)
				get_viewport().set_input_as_handled()
				return true
			return false
		if e.index==_page_touch_index:
			_page_touch_index=-1
			get_viewport().set_input_as_handled()
			return true
		return false
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		var zone := _page_zone_at(e.position)
		if e.device==InputEvent.DEVICE_ID_EMULATION:
			if zone!=0 or _page_touch_index>=0 or _page_emulated_down:
				if e.pressed:
					if not _page_emulated_down and _page_touch_index<0 and zone!=0:
						_turn_library_page(zone)
					_page_emulated_down=true
				else:
					_page_emulated_down=false
				get_viewport().set_input_as_handled()
				return true
			return false
		if zone!=0:
			if e.pressed:
				_turn_library_page(zone)
			get_viewport().set_input_as_handled()
			return true
		return false
	return false
func _reset_hand():
	pointer.reset_gesture()
	_bail_contacts.clear()
	_closed_tap=false
	_relock_touch_index=-1
	_relock_emulated_down=false
	_tap_to_strike=false
	_right_down=false
	p.zoom=false
	p.stop_actions()
	chrome.reset_contacts()
	f.release_actions()
	if f.phase=='charge': f.cancel()

func _setup_bail() -> void:
	ui.add_child(bail_control)
	# Global fishing input precedes GUI dispatch. Own these contacts exactly
	# once (including the synthetic mouse twin), without taking jump focus.
	bail_control.focus_mode=Control.FOCUS_NONE
	bail_control.mouse_filter=Control.MOUSE_FILTER_IGNORE
	bail_control.action_mode=BaseButton.ACTION_MODE_BUTTON_PRESS
	bail_control.accessibility_live=DisplayServer.LIVE_POLITE
	bail_control.add_theme_font_override('font',preload('res://Gowun.ttf'))
	bail_control.add_theme_stylebox_override('normal',pointer_relock.get_theme_stylebox('normal'))
	bail_control.pressed.connect(_toggle_bail)
	get_viewport().size_changed.connect(_layout_bail)
	_layout_bail()

func _layout_bail() -> void:
	# Canvas-items expand keeps a large virtual viewport on small screens.
	var space:=get_viewport().get_visible_rect().size
	var pixels:=get_window().size
	var ratio:=clampf(minf(float(pixels.x)/maxf(1.0,space.x),float(pixels.y)/maxf(1.0,space.y)),.25,1.0)
	_bail_compact=ratio<.75 or space.x<1024
	bail_control.text=''
	if _bail_compact:
		# Below re-lock and camera guidance, above shop, depth and fight HUD.
		bail_control.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		bail_control.offset_left=-16-clampf(110/ratio,174,370)
		bail_control.offset_right=-16
		bail_control.offset_top=maxf(120,space.y*.12+62)
		bail_control.offset_bottom=bail_control.offset_top+clampf(48/ratio,76,180)
		bail_control.add_theme_font_size_override('font_size',roundi(clampf(14/ratio,18,46)))
	else:
		bail_control.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		bail_control.offset_left=-303
		bail_control.offset_right=-36
		bail_control.offset_top=-172
		bail_control.offset_bottom=-96
		bail_control.add_theme_font_size_override('font_size',18)
	_refresh_bail()

func _refresh_bail() -> void:
	bail_control.visible=screen=='play'
	if not bail_control.visible: return
	var caption: String
	if f.phase=='flight':
		caption='줄 풀림\n착수 뒤 닫기' if _bail_compact else '베일 열림 · 줄 풀림\n착수 후 V 또는 터치로 닫기'
	elif f.phase=='charge':
		caption='떼면 투척\nV로 취소' if _bail_compact else '베일 열림 · 떼서 던지기\nV로 취소'
	elif f.bail_open:
		caption='베일 열림\nV · 닫기' if _bail_compact else '베일 열림 · 줄 풀림\nV 또는 터치로 닫기'
	else:
		caption='베일 닫힘\nV · 열기' if _bail_compact else '베일 닫힘 · 감기 준비\nV 또는 터치로 열기'
	if bail_control.text!=caption:
		bail_control.text=caption
		bail_control.accessibility_name=caption
		bail_control.add_theme_color_override('font_color',Color('92ebd9') if f.bail_open else Color('fff4dd'))

func _toggle_bail() -> void:
	if screen!='play' or pointer.mode not in ['drag','locked'] or f.phase=='flight': return
	# Keep the left contact owned until up; no pre-held tap/strike/wind
	# can carry over. A right-hand lift or a view drag can continue.
	_tap_to_strike=false
	_closed_tap=false
	pointer_relock.release_focus()
	f.toggle_bail()
	_refresh_bail()

func _route_bail(e: InputEvent) -> bool:
	var channel: Vector3i
	var contact:=false
	var at:=Vector2.ZERO
	if e is InputEventKey and (e.physical_keycode==KEY_V or (e.physical_keycode==KEY_NONE and e.keycode==KEY_V)):
		channel=Vector3i(0,e.device,0)
		if e.is_pressed() and (e.ctrl_pressed or e.alt_pressed or e.meta_pressed): return false
		if e.echo and e.is_pressed(): return true
	elif e is InputEventJoypadButton and e.button_index==JOY_BUTTON_Y:
		# Supplemental bail shortcut only, not a complete gamepad scheme.
		channel=Vector3i(1,e.device,0)
	elif e is InputEventScreenDrag:
		return _bail_contacts.has(Vector3i(2,e.device,e.index))
	elif e is InputEventScreenTouch:
		channel=Vector3i(2,e.device,e.index)
		at=e.position
		contact=true
	elif e is InputEventMouseMotion:
		return _bail_contacts.has(Vector3i(3,e.device,0))
	elif e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		channel=Vector3i(3,e.device,0)
		if e.pressed and pointer.mode=='locked' and e.device!=InputEvent.DEVICE_ID_EMULATION: return false
		at=e.position
		contact=true
	else:
		return false
	if e.is_canceled() or not e.is_pressed():
		return _bail_contacts.erase(channel)
	if _bail_contacts.has(channel): return true
	if contact and (pointer.down or not bail_control.is_visible_in_tree() or not bail_control.get_global_rect().has_point(at)):
		return false
	if contact:
		_pointer_touch=e is InputEventScreenTouch or e.device==InputEvent.DEVICE_ID_EMULATION
		_refresh_pointer_ui()
	var physical:=not contact or e.device!=InputEvent.DEVICE_ID_EMULATION
	var first:=physical and not _bail_contacts.values().has(true)
	_bail_contacts[channel]=physical
	# Like the re-lock control, switch on physical down. A canceled/late
	# release never acts. Touch's mouse peer is consumed, not a second click.
	if first: _toggle_bail()
	return true

func _setup_pointer_relock() -> void:
	ui.add_child(pointer_relock)
	pointer_relock.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	pointer_relock.offset_left=-216
	pointer_relock.offset_right=-36
	pointer_relock.offset_top=68
	pointer_relock.offset_bottom=112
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
		pointer_help.text='끌어서 시점 이동 / 베일을 열고 가만히 눌렀다 떼면 던지기'
	_refresh_pointer_ui()

func _refresh_pointer_ui() -> void:
	pointer_help.visible=screen=='play' and (pointer.mode=='pending' or (
		pointer.mode=='drag' and f.phase=='idle' and Time.get_ticks_msec()<_pointer_help_until))
	pointer_relock.visible=_can_pointer_relock() and not _pointer_touch

## True until the player has a first fish: none landed in this visit, none
## kept in the bag or tank, and none in the catch log, released ones included.
func needs_lesson() -> bool:
	if _landed_once: return false
	if not records.is_empty() or not ext_records.is_empty(): return false
	return f.catch_log==null or f.catch_log.species().is_empty()

## The first lesson's line for this moment, or '' when there is none.
func lesson_text() -> String:
	if screen!='play' or not needs_lesson(): return ''
	return FirstLesson.line(f.phase,f.bail_open,_pointer_touch)

func _refresh_lesson() -> void:
	var said:=lesson_text()
	if lesson.text!=said: lesson.text=said
	lesson.visible=said!=''

func bite_pointer_hint() -> String:
	if _tap_to_strike and pointer.down and not pointer.dragging:
		return '지금 떼서 챔질'
	if f.bail_open: return '챔질 후 베일을 닫고 다시 눌러 감기'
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
	if is_inside_tree():
		return false
	# Calling the pre-tree profile path selects protected tackle even when
	# its capability is missing, denied, stale, or later fails admission.
	_protected_tackle_requested = true
	if not owner_check.is_valid() or _shop_owner.is_valid():
		return false
	_shop_owner=owner_check
	_shop_profile_dir=profile_dir
	return true

func _points_result_unconfirmed() -> bool:
	return (_points_requested and _points_active and (not _points_staged_record.is_empty()
		or _points_unproved_release or not _previous_receipt_submission.is_empty()))

func _points_forbid_further_saves() -> void:
	if not _points_requested or _points_durability_closed:
		return
	# An unrelated persistent write can also schedule a whole /userfs sync.
	# Leave existing storage alone; a new owner can reconcile on reopen.
	_points_durability_closed=true
	_points_grant_due=false
	_points_grant_in_flight=false
	_points_record_in_flight=false
	if _points_port!=null: _points_port.retire()
	if is_instance_valid(aquarium_decor): aquarium_decor.set_active(false)
	if is_instance_valid(station_shop): station_shop.set_writes_allowed(false)
	f.catch_log=null
	if screen=='result':
		if _points_result_unconfirmed():
			card.hold_points_record(POINTS_CATCH_UNKNOWN)
		else:
			card.save_failed(POINTS_NO_NEW_RECORD)

func _points_can_tag(source) -> bool:
	if not _points_active or source==null or not _game_records_allowed():
		return false
	if _points_projection().phase!='ready' or _points_grant_due or _points_grant_in_flight:
		return false
	var out: Dictionary=source.read_reward_outbox()
	return out.error==OK

func _points_projection() -> Dictionary:
	if _points_port!=null and _points_opt_in:
		var received := _points_port.view()
		if _points_init_failed or _points_durability_closed:
			received.phase='blocked'
			received.can_activate=false
			received.can_transact=false
			received.cast_loadout=ShopCatalog.free_loadout()
		return received
	return {"phase":"blocked" if _points_durability_closed else "off",
		"can_activate":false,"can_transact":false,"wallet":{},
		"cast_loadout":ShopCatalog.free_loadout(),"shrimp_available":false,"outcome_unknown":false}

func _points_buy_line() -> bool:
	if not _points_active or screen!='shop' or _points_grant_due or not _game_records_allowed():
		return false
	return _points_port.request_line_purchase()

func _points_equip_line(line: String) -> bool:
	if not _points_active or screen!='shop' or _points_grant_due or not _game_records_allowed() or not ShopCatalog.valid_line(line):
		return false
	return _points_port.request_line_equip(line)

func _points_push_station(event: Dictionary) -> void:
	if not _points_ui_bound: return
	var view := _points_projection()
	if _points_grant_due and _points_active:
		view.can_transact=false
	if view!=_points_last_view or not event.is_empty():
		_points_last_view=view.duplicate(true)
		station_shop.set_points_view(view,event)

func _points_refresh() -> void:
	_points_refresh_intro()
	_points_push_station({})

func _points_pump() -> void:
	var now := Time.get_ticks_msec()
	if now<_points_next_pump: return
	_points_next_pump=now+70
	if not _points_opt_in:
		_points_refresh_intro()
		return
	if not _game_records_allowed():
		_points_forbid_further_saves()
		_points_refresh()
		return
	# No canonical scans or wallet mutation during charge, flight, bite,
	# fight, the landing transition, or a fresh result's first paint.
	# A settled CatchCard may wait for the prior checkpoint without
	# trapping the user until they leave it or lose the storage deadline.
	var settled_result: bool=screen=='result' and not pending.is_empty() and now>=_points_result_ready_msec
	var safe: bool=(screen in ['intro','pause','shop','tank','bag','book','log'] or settled_result
		or (screen=='play' and f.phase=='idle' and not f.held and not pointer.down))
	if safe: _points_port.pump()
	var event := _points_port.take_confirmation()
	var view := _points_projection()
	if view.phase=='activation_required' and not _points_activation_requested and screen=='intro':
		# The visible opt-in already authorized first establishment. Its
		# still-current explicit intent may run this single activation.
		_points_activation_requested=true
		if not _points_port.request_first_activation():
			_points_init_failed=true
	if view.phase=='blocked':
		if (_points_grant_in_flight or _points_record_in_flight) and screen!='result':
			notify('포인트 저장을 확인하지 못했어요. 기본 장비로 계속 낚을 수 있어요.')
		_points_forbid_further_saves()
		event={}
	if not event.is_empty():
		if event.get('kind')=='record_catch':
			var held := _points_staged_record
			if (held.is_empty() or screen!='result' or pending.is_empty()
					or event.get('id')!=held.permit or held.result!=_points_result_id
					or view.phase!='ready' or event.get('generation',-1)!=view.wallet.get('generation',-2)
					or not _game_records_allowed()):
				_points_forbid_further_saves()
			else:
				_points_staged_record={}
				_points_record_in_flight=false
				_complete_catch(held.target,held.row,held.replayed,true)
				_points_grant_due=true
				_points_next_grant=now+150
			event={}
		elif event.get('kind')=='grant':
			_points_grant_in_flight=false
			_points_grant_due=true
			_points_next_grant=now+250
			if _points_active:
				notify('포인트 +%d점' % ShopCatalog.receipt_value(event.disposition))
			event={}
		elif not _points_active or event.get('kind') not in ['buy_line','equip_line']:
			event={}
	if (view.phase=='ready' and _points_staged_record.is_empty() and screen=='result'
			and card.protected_save_unconfirmed and not card.confirming_unrecorded
			and not _points_durability_closed):
		# Only the controller's fresh exact unchanged proof reaches READY
		# without a record ACK after a failed local attempt.
		_points_unproved_release=false
		_previous_receipt_submission={}
		card.resume_points_record()
	# Publish the exact acknowledged generation and one matching event
	# before submitting any later intent, including a queued receipt.
	_points_refresh_intro()
	_points_push_station(event)
	if _points_grant_due and _points_active and safe and view.phase=='ready' and now>=_points_next_grant:
		_points_grant_due=false
		_points_grant_in_flight=_points_port.request_next_grant()
		_points_push_station({})

func _build_points_intro() -> void:
	_points_intro=PanelContainer.new()
	_points_intro.name='ProtectedPointsTitle'
	ui.add_child(_points_intro)
	_points_intro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_points_intro.anchor_left=.12
	_points_intro.anchor_right=.88
	_points_intro.anchor_top=.25
	_points_intro.anchor_bottom=.64
	var surface := StyleBoxFlat.new()
	surface.bg_color=Color('0d242bf5')
	surface.border_color=Color('90a79a')
	surface.set_border_width_all(1)
	surface.set_corner_radius_all(14)
	for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:
		surface.set_content_margin(side,16)
	_points_intro.add_theme_stylebox_override('panel',surface)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override('separation',8)
	_points_intro.add_child(stack)
	var header := Label.new()
	header.text='산빛 저수지 · 포인트 검수판'
	header.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	header.add_theme_font_override('font',preload('res://Gowun.ttf'))
	header.add_theme_font_size_override('font_size',29)
	header.add_theme_color_override('font_color',Color('fff4dd'))
	stack.add_child(header)
	_points_intro_note=Label.new()
	_points_intro_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_points_intro_note.add_theme_font_override('font',preload('res://Gowun.ttf'))
	_points_intro_note.add_theme_font_size_override('font_size',18)
	_points_intro_note.add_theme_color_override('font_color',Color('eef0da'))
	stack.add_child(_points_intro_note)
	_points_enter=_points_intro_button(stack,'EnableProtectedPoints','포인트 낚시 켜기',_points_start_action)
	_points_basic=_points_intro_button(stack,'StartWithoutPoints','포인트 없이 시작',_points_start_basic)
	_points_basic.call_deferred('grab_focus')

func _points_intro_button(parent: VBoxContainer, node_name: String, button_text: String, pressed_cb: Callable) -> Button:
	var button := Button.new()
	button.name=node_name
	button.text=button_text
	button.custom_minimum_size=Vector2(0,39)
	button.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	button.action_mode=BaseButton.ACTION_MODE_BUTTON_RELEASE
	button.add_theme_font_override('font',preload('res://Gowun.ttf'))
	button.add_theme_font_size_override('font_size',19)
	var normal := StyleBoxFlat.new()
	normal.bg_color=Color('23574f')
	normal.border_color=Color('9bb8a9')
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(7)
	var focus := normal.duplicate() as StyleBoxFlat
	focus.draw_center=false
	focus.border_color=Color('ffd98f')
	focus.set_border_width_all(2)
	button.add_theme_stylebox_override('normal',normal)
	button.add_theme_stylebox_override('focus',focus)
	parent.add_child(button)
	button.pressed.connect(pressed_cb)
	return button

func _points_intro_held() -> bool:
	return (Input.is_key_pressed(KEY_ENTER) or Input.is_key_pressed(KEY_KP_ENTER)
		or Input.is_key_pressed(KEY_SPACE) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))

func _points_refresh_intro() -> void:
	if not is_instance_valid(_points_intro): return
	_points_intro.visible=screen=='intro'
	if not _points_intro.visible: return
	title.hide()
	hint.hide()
	var view := _points_projection()
	if not _points_opt_in:
		_points_basic.text='포인트 없이 시작'
		_points_enter.disabled=not _game_records_allowed()
		_points_enter.text='포인트 낚시 켜기'
		_points_intro_note.text='저장한 물고기로 게임 포인트를 모아 강화 낚싯줄을 장만할 수 있어요. 실제 결제는 없어요. 포인트 전에 남긴 기록은 적립되지 않아요.'
		return
	_points_basic.text='저장 없이 계속'
	match view.phase:
		'ready':
			_points_enter.text='포인트 낚시 시작'
			if not _points_ready_keys_up and not _points_intro_held():
				_points_ready_keys_up=true
			_points_enter.disabled=not _points_ready_keys_up
			_points_intro_note.text='포인트 저장을 확인했어요. 다시 눌러 낚시를 시작하세요.'
		'blocked':
			_points_enter.disabled=true
			_points_intro_note.text='포인트 저장을 확인하지 못했어요. 이번 창에서는 기록을 쓰지 않고 기본 장비로 낚시할 수 있어요.'
		_:
			_points_enter.disabled=true
			_points_intro_note.text='포인트 저장소를 확인하고 있어요. 기다리거나 이번 창에서는 저장하지 않고 낚시를 계속할 수 있어요.'

func _points_start_action() -> void:
	if screen!='intro' or not is_instance_valid(_points_intro) or not _points_intro.visible or _points_enter.disabled:
		return
	if not _points_opt_in:
		if not _game_records_allowed(): return
		_points_opt_in=true
		_points_ready_keys_up=false
		_points_init_failed=not _points_port.choose_points()
		_points_refresh()
		return
	if not _points_ready_keys_up or _points_projection().phase!='ready' or not _game_records_allowed():
		return
	_points_active=true
	_points_grant_due=true
	_points_next_grant=Time.get_ticks_msec()+180
	menu('play')

func _points_start_basic() -> void:
	if screen!='intro' or not is_instance_valid(_points_intro) or not _points_intro.visible: return
	var escaped_opt_in := _points_opt_in
	if escaped_opt_in:
		_points_forbid_further_saves()
	else:
		_points_port.choose_basic()
	_points_active=false
	_points_opt_in=false
	_points_grant_due=false
	_points_push_station({})
	menu('play')
	if escaped_opt_in:
		notify('포인트 확인을 그만뒀어요. 이번 창에서는 새 기록 없이 기본 장비로 낚시해요.')
	else:
		notify('포인트 없이 시작했어요. 새 포인트 설정은 낚시 기록이 없는 프로필에서만 가능해요.')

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
	# New-species rows carry no receipt, so they never earn a shop reward.
	if not pending.is_empty() and ExtendedCollectionStore.is_extended(int(pending.id)): return false
	if _points_requested:
		return _points_can_tag(journal)
	if not _shop_ready_or_new(): return false
	var out: Dictionary=journal.read_reward_outbox()
	return out.error==OK and (_shop_can_write or out.receipts.is_empty())

func _prepare_catch_reward(source) -> bool:
	if _points_requested:
		return _points_can_tag(source)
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

# The shop's read-only selection must follow the same intent as casting.
func _uses_ordinary_bait() -> bool:
	return not (_protected_tackle_requested or _points_requested or _shop_owner.is_valid())

func _resolve_accepted_cast() -> Dictionary:
	# Ordinary play keeps the free B/N bait choice. A requested protected
	# profile never falls back to it: a stale shrimp choice must not leak in.
	var fallback := {'may_cast':true,'loadout':ShopCatalog.free_loadout(),
		'free_bait':_uses_ordinary_bait()}
	if _points_requested:
		if _points_active and _game_records_allowed():
			return {'may_cast':true,'loadout':_points_projection().cast_loadout}
		return fallback
	if not _shop_ready():
		return fallback
	var token := _shop_wallet.issue_cast_token()
	return fallback if token.is_empty() else _shop_wallet.authorize_accepted_cast(token)

func _show_current_tackle() -> void:
	var loadout := ShopCatalog.free_loadout()
	var hint_text := '관리소에서 장비 변경' if _shop_ready_or_new() else '이 창에서는 무료 장비를 써요'
	if _points_requested:
		var points := _points_projection()
		if _points_active and _game_records_allowed():
			loadout=points.cast_loadout
			hint_text='관리소에서 장비 변경' if points.phase=='ready' else '포인트 확인 전에는 기본 장비를 써요'
	elif not _protected_tackle_requested:
		loadout=ShopCatalog.loadout(f.baits[f.bait],ShopCatalog.STARTER_LINE)
		hint_text='B로 무료 미끼 변경'
	elif _shop_ready():
		loadout=_shop_wallet.snapshot().effective_loadout
	var bait: String = '새우 미끼' if loadout.bait==ShopCatalog.SHRIMP else '지렁이 미끼'
	var line: String = '강화 낚싯줄' if loadout.line==ShopCatalog.REINFORCED_LINE else '기본 낚싯줄'
	notify('%s · %s / %s' % [bait,line,hint_text])

func _can_open_shop() -> bool:
	if screen!='play' or f.phase!='idle' or f.held or pointer.down or _aquarium_walk_guard:
		return false
	if not w.has_shop(): return false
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
		if _points_requested:
			_points_push_station({})
		elif not _shop_recovery_due and _shop_recovery.is_empty():
			var was_blocked := _shop_recovery_blocked or (_shop_can_write and not _shop_ready())
			_apply_shop_admission(_shop_admission.inspect())
			if was_blocked and _shop_can_write: _schedule_shop_recovery()
		var display_bait := ""
		if _uses_ordinary_bait():
			display_bait=StationShop.LEGACY_MINNOW if f.minnow_equipped else f.baits[f.bait]
		station_shop.set_legacy_bait_display(display_bait)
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

func _sanbit_weather_world() -> SanbitReservoir:
	if map_id!=MapCatalog.DEFAULT or not is_instance_valid(w) or w.get_script()!=SanbitReservoir:
		return null
	return w as SanbitReservoir

func _try_sanbit_weather(key: InputEventKey) -> bool:
	if key.alt_pressed or key.ctrl_pressed or key.meta_pressed or key.is_canceled():
		return false
	if screen!='play' or get_tree().paused or not p.eye.current or tank_cam.current:
		return false
	if pointer.mode not in ['locked','drag'] or pointer.down or pointer.dragging or _right_down:
		return false
	if f.phase!='idle' or f.held or not pending.is_empty() or _aquarium_walk_guard or not _bail_contacts.is_empty():
		return false
	var focus := get_viewport().gui_get_focus_owner()
	if is_instance_valid(focus) and focus.is_visible_in_tree():
		return false
	var sanbit := _sanbit_weather_world()
	if sanbit==null:
		return false
	var label_text := sanbit.cycle_sanbit_weather(key.shift_pressed)
	if label_text.is_empty():
		return false
	notify('날씨: %s  ·  Shift+K 맑음' % label_text)
	return true

func _input(e):
	if screen=='intro' and is_instance_valid(_points_intro) and _points_intro.visible:
		if e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_ESCAPE:
			_points_start_basic()
			get_viewport().set_input_as_handled()
		# Normal Godot title buttons own the fresh press/release. A blanket
		# mouse-down or held Enter is not an activation or a world cast.
		return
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
		if _route_bail(e):
			get_viewport().set_input_as_handled()
			return
		station_shop.set_offered(_can_open_shop())
		if station_shop.wants_prompt_gui(e):
			return
		if station_shop.handle_input(e):
			get_viewport().set_input_as_handled()
			return
		if _route_pointer_relock(e):
			return
		if chrome.route_play(e):
			get_viewport().set_input_as_handled()
			return
		if _sign_prompt_tapped(e):
			_open_travel_picker()
			get_viewport().set_input_as_handled()
			return
	if screen in ['bag','book'] and _route_library_pages(e):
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
			if e.keycode in [KEY_ENTER,KEY_KP_ENTER]:
				start_from_title()
			elif screen in ['intro','pause'] and e.keycode in [KEY_LEFT,KEY_RIGHT]:
				_show_place_cards()
				choose_place(1 if e.keycode==KEY_RIGHT else -1)
			elif screen in ['intro','pause'] and e.keycode in [KEY_UP,KEY_DOWN]:
				_show_place_cards()
				choose_outing(1 if e.keycode==KEY_DOWN else -1)
			elif screen=='log' and e.keycode in [KEY_LEFT,KEY_RIGHT,KEY_PAGEUP,KEY_PAGEDOWN]:
				_turn_log_page(1 if e.keycode in [KEY_RIGHT,KEY_PAGEDOWN] else -1)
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
				if f.phase=='idle' and (_shop_ready() or _protected_tackle_requested or _points_requested or _shop_owner.is_valid()):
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
			KEY_O: open_log()
			KEY_T: menu('tank')
			KEY_R:
				_reset_hand()
				f.cancel()
				_stand(w.reset_point())
			KEY_G: w.sun.shadow_enabled=not w.sun.shadow_enabled
			KEY_K:
				if _try_sanbit_weather(e):
					get_viewport().set_input_as_handled()
				return
			KEY_E:
				if _near_travel_sign(): _open_travel_picker()
	if e is InputEventMouseButton:
		if screen!='play':
			# The place picker's own buttons and side cards take their clicks.
			if picker.visible and picker.takes_click(e.position): return
			if chrome.takes_click(e.position): return
			if e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
				start_from_title(e.device!=InputEvent.DEVICE_ID_EMULATION)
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
					# A closed-bail look drag is not a rejected cast. Wait for a tap.
					_closed_tap=pointer.uses_drag and f.phase=='idle' and not f.bail_open
					if not _tap_to_strike and not _closed_tap: f.click(true,p,w)
			else:
				var released=pointer.release(e.device,e.position)
				match released:
					FishingPointer.Release.FISH:
						if _closed_tap and f.phase=='idle' and not f.bail_open: notify(f.OPEN_BAIL_HINT)
						if _tap_to_strike and f.phase=='bite': f.click(true,p,w)
						f.click(false,p,w)
					FishingPointer.Release.DRAG:
						f.held=false
						if f.phase=='charge': f.cancel()
				if released!=FishingPointer.Release.IGNORE:
					_tap_to_strike=false
					_closed_tap=false
		if e.button_index==MOUSE_BUTTON_RIGHT and e.pressed!=_right_down:
			if e.pressed and pointer.mode=='pending':
				return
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
		if screen in ['bag','book']:
			_page_touch_index=-1
			_page_emulated_down=false
		if screen=='play': menu('pause')
		elif screen in ['tank','shop']:
			_clear_aquarium_focus()
		if audible: set_audio(false)

func _exit_tree():
	if _points_port!=null: _points_port.retire()
	if _web_profile!=null: _web_profile.detach()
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
	var sanbit := _sanbit_weather_world()
	if sanbit!=null:
		if get_tree().paused or not p.eye.current or tank_cam.current or pointer.mode not in ['locked','drag']:
			sanbit.pause_sanbit_weather()
		else:
			var weather_epoch := sanbit.sanbit_weather_play_epoch()
			sanbit.advance_sanbit_weather(dt,weather_epoch)
	ring_time+=dt
	if (last=='flight' and f.phase=='wait') or (last=='wait' and f.phase=='bite') or (last=='fight' and f.phase=='idle'):
		ring_at=f.bob
		ring_time=0.0
		var contact := Vector3(f.bob.x, w.swell_at(f.bob.x, f.bob.z), f.bob.z)
		if w.scanned:
			w.water.material_override.set_shader_parameter('bite_ring', last == 'wait')
		# Photoreal: a little water thrown up where the float lands or is taken.
		if last!='fight': w.splash_burst(contact,.28 if last=='flight' else .18,.3)
		if audible:
			splash.position=contact
			splash.volume_db=-15 if last=='wait' else -6
			splash.pitch_scale=randf_range(1.05,1.3)
			splash.play()
	_tackle_sounds(last)
	w.water.material_override.set_shader_parameter('ring',Vector3(ring_at.x,ring_at.z,ring_time))
	if audible:
		var land=smoothstep(-1.0,8.0,w.shore(p.position.x,p.position.z))
		var room=10 if w.indoor(p.position) else 0
		var bias:=sound_bias()
		shore_audio.volume_db=lerpf(shore_audio.volume_db,_ambience.shore+bias.shore-16*land-room,dt*2)
		wind.volume_db=lerpf(wind.volume_db,_ambience.wind+bias.wind+7*land-room+w.gust_db(p.position),dt*2)
		audio.volume_db=lerpf(audio.volume_db,_ambience.birds+bias.birds+6*land-room,dt*2)
	gear.update_gear(f, dt)
	landing.follow()
	expire-=dt
	_tick_conditions(dt)
	_next_later_notice()
func _process(_dt):
	if _points_port!=null: _points_pump()
	if _travel_to!='' and screen in ['intro','pause'] and Time.get_ticks_msec()>=_travel_at:
		travel(_travel_to)
	if screen in ['intro','shop','pause'] and (_shop_recovery_due or not _shop_recovery.is_empty()) and Time.get_ticks_msec()>=_shop_next_replay_msec:
		_shop_next_replay_msec=Time.get_ticks_msec()+120
		_step_shop_recovery()
	if screen=='play':
		_refresh_pointer_ui()
		_refresh_bail()
		_turn_view(pointer.web_motion(get_viewport().get_visible_rect().size))
		station_shop.set_offered(_can_open_shop())
	_refresh_lesson()
	sign_prompt.visible=_near_travel_sign()
	if sign_prompt.visible: sign_prompt.text='여기를 눌러 다른 낚시터로 가기' if _pointer_touch else 'E  다른 낚시터로 가기'
	if screen!='play':
		ring_time+=_dt
		w.water.material_override.set_shader_parameter('ring',Vector3(ring_at.x,ring_at.z,ring_time))
	w.reflect_lake(p.eye)
	if screen=='tank':
		for i in range(3,tank.get_child_count()):
			var obj=tank.get_child(i)
			var a=Time.get_ticks_msec()*.00055+i*1.68
			obj.position=Vector3(1.84*sin(a),.79*sin(a*.48+i),.44*cos(a))
			obj.rotation.y=atan2(.44*sin(a),1.84*cos(a))

## The strike's swish. Angling.click() sets the hook from _input, so a
## physics step never sees the bite turn into a fight; the signal rings it.
func _on_struck(distance:float) -> void:
	spool.begin(distance)
	_play_tackle(TackleSounds.STRIKE)

## The rod's and reel's sounds for a physics step whose line was in `last`
## before Angling ticked: a snap on a broken line, and during the fight a
## ratchet click as line comes in or a drag click as it goes.
func _tackle_sounds(last:String) -> void:
	var kind:=StringName()
	if last=='fight' and f.phase=='idle' and f.state.get('result')=='line_break':
		kind=TackleSounds.SNAP
	elif last=='fight' and f.phase=='fight':
		kind=spool.feed(float(f.state.get('distance',0.0)))
	_play_tackle(kind)

func _play_tackle(kind:StringName) -> void:
	if kind==StringName(): return
	tackle_news=kind
	var player:AudioStreamPlayer=spool_audio if kind in [TackleSounds.REEL,TackleSounds.DRAG] else tackle_audio
	player.stream=tackle_clip(kind)
	if audible:
		player.pitch_scale=randf_range(.93,1.07)
		player.play()

## A rod or reel sound, made the first time it is asked for.
func tackle_clip(kind: StringName) -> AudioStreamWAV:
	if not _tackle_clips.has(kind):
		_tackle_clips[kind]=TackleSounds.clip(kind)
	return _tackle_clips[kind]

func set_audio(enabled):
	audible=enabled
	if is_instance_valid(p.footsteps): p.footsteps.set_enabled(enabled)
	for layer in [audio,wind,shore_audio]:
		if enabled: layer.play(randf_range(1.0,minf(12.0,layer.stream.get_length()*.8)))
		else: layer.stop()
	if not audible:
		splash.stop()
		chime.stop()
		tackle_audio.stop()
		spool_audio.stop()
	w.set_audible(enabled)

# --- Places -------------------------------------------------------------------

func place_title() -> String:
	return MapCatalog.find(map_id).get('title','산빛 저수지')

func _stand(at: Dictionary) -> void:
	p.position=at.position
	p.rotation.y=at.yaw
	p.eye.rotation.x=at.get('pitch',-.11)
	p.velocity=Vector3.ZERO

## True while the angler stands idle beside the sign by the dock.
func _near_travel_sign() -> bool:
	if screen!='play' or f.phase!='idle' or f.held or not w.travel_sign_at.is_finite():
		return false
	var d:Vector3=p.global_position-w.travel_sign_at
	return Vector2(d.x,d.z).length()<1.9 and absf(d.y)<1.4

## Both ways in from the sign, E and a tap, open the picker the same way:
## the pause screen titled for travel, with the sound left on.
func _open_travel_picker() -> void:
	_from_sign=true
	menu('pause')

## A tap (or a free-cursor click) on the sign's words opens the picker too,
## so touch screens without an E key get the same way in. Its release then
## lands on the pause screen, where a release does nothing. A real mouse
## counts only with a free cursor: a locked one (web pointer lock or a
## captured desktop mouse) always casts.
func _sign_prompt_tapped(e: InputEvent) -> bool:
	if not (e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT): return false
	if not sign_prompt.visible or not _near_travel_sign(): return false
	if e.device!=InputEvent.DEVICE_ID_EMULATION and (pointer.mode!='drag' or Input.mouse_mode==Input.MOUSE_MODE_CAPTURED): return false
	# Only the words themselves, not the whole centred strip.
	var box:Rect2=sign_prompt.get_global_rect()
	var wide:float=minf(box.size.x,sign_prompt.get_minimum_size().x+24.0)
	return Rect2(box.get_center()-Vector2(wide*.5,box.size.y*.5),Vector2(wide,box.size.y)).has_point(e.position)

func _arrive() -> void:
	w.build_travel_sign()
	# A place may stand something far beyond the usual view (the photoreal
	# tier's real mountains); the eye then sees that far. 0 keeps 420.
	var view_far=w.get('view_far')
	p.eye.far=420.0 if view_far==null else maxf(420.0,float(view_far))
	# Only the reservoir tags walkable surfaces and paints a gravel path.
	# Rebind on every arrival so a trip home reads the rebuilt path.
	if w.has_node('HeroApproach'): p.footsteps.bind_terrain(w)
	_stand(w.spawn())
	p.bound=w.walk_radius
	f.species_weights=_species_weights_here()
	weather.arrive(map_id)
	# News of the tide belongs to the water it was heard at.
	_drop_notices(Tides.NEWS.values())
	_sync_bite_conditions()
	_ambience=w.ambience()
	_apply_beds()
	w.set_audible(audible)
	ring_at=Vector3.ZERO
	ring_time=10.0

## Each place may bring its own looping beds for the three ambience layers.
## No place swaps the wind bed yet: all keep the shared recording, which the
## places set only the level of and whose gusts drive the foliage.
func _apply_beds() -> void:
	if audio.stream==null: return
	for pair in [[audio,'birds_stream','res://birds.mp3'],[wind,'wind_stream','res://nature/wind.mp3'],[shore_audio,'shore_stream','res://nature/shore.mp3']]:
		var layer:AudioStreamPlayer=pair[0]
		var path:String=_ambience.get(pair[1],pair[2])
		if layer.stream.resource_path==path: continue
		layer.stream=load(path)
		layer.stream.loop=true
		if audible: layer.play(_travel_audio_rng.randf_range(0.0,layer.stream.get_length()*.8))

## Step the destination on the title or pause screen. The place is built a
## moment later, so quick presses only build the one they stop on.
## Arrow keys on the title screen bring the place cards up first.
func _show_place_cards() -> void:
	if screen=='intro' and not chrome.travel_open:
		chrome.open_travel()
		refresh_front()

func choose_place(step: int) -> void:
	var ids:=MapCatalog.ids()
	var from:=ids.find(_travel_to if _travel_to!='' else map_id)
	_travel_to=ids[posmod(from+step,ids.size())]
	_travel_at=Time.get_ticks_msec()+350
	picker.refresh()

## Replaces the world with another place. Refused while a fish is being
## landed or decided, so a catch is never carried between places.
func travel(id: String) -> bool:
	if MapCatalog.find(id).is_empty() or not pending.is_empty() or screen in ['lift','release','result']:
		_travel_to=''
		return false
	_travel_to=''
	if id==map_id: return true
	_reset_hand()
	f.cancel()
	var shadows: bool=w.sun.shadow_enabled
	# Free the old place before building the new one, so a single-threaded
	# web build never holds two worlds at once.
	var retired_sanbit := _sanbit_weather_world()
	if retired_sanbit!=null:
		retired_sanbit.retire_sanbit_weather()
	var old=w
	remove_child(old)
	old.free()
	# The factory installs a private construction stream before _ready.
	w=MapCatalog.create(id)
	map_id=id
	add_child(w)
	move_child(w,0)
	w.sun.shadow_enabled=shadows
	gear.world=w
	_arrive()
	if screen in ['intro','pause']: menu(screen)
	return true

# --- New-species history (v2) ---------------------------------------------------

## The v1 journal holds only the original nine species; it rejects later rows.
func _v1_species() -> int:
	return mini(ExtendedCollectionStore.LEGACY_CAP,f.catalog.size())

## Bag/book and best lengths keep the existing grouped read-only view.
## Aquarium recency uses _aquarium_view(), not this v1/v2 concatenation.
func catch_view() -> Array:
	return records+ext_records

func _load_collection() -> void:
	collection=ExtendedCollectionStore.new(ExtendedCollectionStore.path_for(save_path),
		ExtendedCollectionStore.keys_for(f.catalog))
	ext_records=collection.view()

## The Points bridge accounts for one v1 journal only, so new species do not
## bite there until v2 has its own receipts.
func _species_weights_here() -> Array:
	return catchable_species_weights(w.species_weights())

## Also used by the destination preview before the selected world is built.
func catchable_species_weights(weights: Array) -> Array:
	if not _points_requested or f.catalog.size()<=ExtendedCollectionStore.LEGACY_CAP: return weights
	var limited:=[]
	for row in ExtendedCollectionStore.LEGACY_CAP:
		limited.append(1 if weights.is_empty() else (int(weights[row]) if row<weights.size() else 0))
	return limited

## Saves a new-species catch to the v2 file. No receipt and no shop reward.
func _decide_extended(place: String) -> void:
	if _points_requested or collection==null:
		card.save_failed('이 모드에서는 신규 어종을 기록할 수 없어요. 기록 없이 방생할 수 있어요.')
		return
	if not collection.readable():
		card.save_failed('신규 어종 기록 파일을 읽지 못했어요. 파일은 그대로 둘게요.')
		return
	var store=collection
	if _retry_from_disk:
		store=collection.reopen()
	var row: Dictionary=store.row_for(pending,place)
	var error: int=store.append(row)
	if error!=OK:
		var failure='저장하지 못했어요. 공간과 권한을 확인한 뒤 다시 선택해 주세요.'
		if error==ERR_BUSY:
			_retry_from_disk=true
			failure='기록이 바뀌었어요. 다시 선택하면 최신 기록을 읽어 저장해요.'
		elif error==ERR_FILE_CANT_READ:
			failure='신규 어종 기록 파일을 읽지 못했어요. 파일은 그대로 둘게요.'
		card.save_failed(failure)
		return
	var adopted: bool=store!=collection
	collection=store
	ext_records=collection.view()
	_aquarium_catch_committed(AquariumResidentOrder.EXTENDED,place=='tank',adopted)
	if adopted: _sync_tank_from_journal()
	elif place=='tank': stock(ext_records[-1])
	_log_kept_catch()
	_finish_catch(place,({'tank':'수족관 입수','bag':'보관 완료','release':'방생 완료'})[place])
