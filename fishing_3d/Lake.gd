extends Node3D
const SanbitReservoir=preload('res://Reservoir.gd')
## Tools and direct Lake.tscn starts still get the old default world. Boot
## can assign the saved world before anyone asks for it.
var w: Variant:
	get:
		if w == null: w = SanbitReservoir.new()
		return w
const MapCatalog=preload('res://maps/MapCatalog.gd')
const Teeth=preload('res://scripts/fishing/Teeth.gd')
const RigShape=preload('res://scripts/fishing/RigShape.gd')
const MapPicker=preload('res://maps/MapPicker.gd')
const FishingPosition := preload("res://scripts/save/FishingPosition.gd")
## Resume is enabled only by the normal launcher, not isolated scenes/tools.
var persist_position := false
var _played := false
var _resume_at := {}
## The place being fished.
var map_id:=MapCatalog.DEFAULT
var picker=MapPicker.new()
var _ambience:={}
var _travel_audio_rng := RandomNumberGenerator.new()
## Chummed-water cue: its own dice and clock, apart from the bite stream.
var _ground_rng := RandomNumberGenerator.new()
var _ground_cue := 6.0
var _travel_to:=''
var _travel_at:=0
# Keep the same main-thread sky safeguard as the ordinary builder.
var _script_card:=preload('res://maps/ScriptOnCard.gd').new(null,func():preload('res://maps/SkyShaders.gd').ready())
## The next place, building on its own thread while this one is still shown
## (Forward+; elsewhere travel() builds it on the spot).
var _ahead=null
var _ahead_id:=''
var _ahead_work:Thread
var _kept_shaders := preload('res://maps/KeptShaders.gd').new()
## Start fishing as soon as it is ready: the player has already asked to.
var _start_when_ready:=false
var _start_click:=false
## Where the shop or the aquarium was entered from, to go back to.
var _visit_from:='play'
## F1 opened the key list over the water; closing it goes straight back.
var _keys_from_play:=false
## The picker was opened from the sign by the dock, not by Esc.
var _from_sign:=false
var sign_prompt
## The helm's keycaps (E at the ladder's foot; W/S, A/D, E at the helm; Q
## when a line out holds her): short keys only, no words but the key's own.
var helm_keys: PanelContainer = null
var _helm_keys_said: Array = []
var p=preload('res://Walker.gd').new()
var f=preload('res://Angling.gd').new()
## On the open sea the angler has climbed to the upper helm (E at its ladder).
var _helm_up:=false
var gear=preload('res://Tackle.gd').new()
## The rods laid on stands and the stool (Camp.gd).
var camp=preload('res://Camp.gd').new()
## The wide map (Tab): where the angler stands, in numbers, and the pins.
const GeoFrame=preload('res://scripts/geo/GeoFrame.gd')
const FieldPins=preload('res://scripts/geo/FieldPins.gd')
const MapData=preload('res://scripts/geo/MapData.gd')
const CatchLogView=preload('res://scripts/records/CatchLogView.gd')
var geo=GeoFrame.new()
var field_pins=FieldPins.new()
var compass=preload('res://ui/CompassStrip.gd').new()
var field_map=preload('res://ui/FieldMap.gd').new()
var _field_tick:=0.0
## place id -> its picture, drawn at the first look.
var _field_pictures:={}
## Chum running with the tide, and the fish that come to it (Chum).
var chum_drift=preload('res://maps/ChumDrift.gd').new()
var wind=AudioStreamPlayer.new()
var shore_audio=AudioStreamPlayer.new()
var splash=AudioStreamPlayer3D.new()
## The result card's bell: CatchChime.FIRST, CatchChime.RECORD or nothing.
var chime=AudioStreamPlayer.new()
var catch_news:=StringName()
## A finished request has its own bell, so the two can ring together.
var request_bell=AudioStreamPlayer.new()
## The bell at the lodge's door, where the place has one.
var door_chime: DoorChime
## Bells made once per kind, so a result card never builds one while it opens.
var _chime_clips:={}
var audible=false
## The sound went quiet because the window lost the focus, not by the player.
var _hushed:=false
const Preferences:=preload('res://scripts/save/Preferences.gd')
const Graphics:=preload('res://scripts/save/Graphics.gd')
var prefs:=Preferences.new()
## A new player hears the water from the start. A trial or a tool (run with
## --script) and a run without a screen stay muted unless they ask for this:
## nobody is listening, and a loop cut off by the exit is reported as a leak.
var greets_aloud:=false
var graphics:Graphics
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
## The first fishing lesson's cue, shown on the play screen until a first fish.
var lesson=preload('res://ui/LessonCue.gd').new()
## True once a fish has been landed in this visit, before any record is kept.
var _landed_once:=false
var bail_control := Button.new()
var _bail_contacts: Dictionary[Vector3i,bool] = {}
var _closed_tap:=false
var _bail_compact:=false
var _pointer_help_until := 0
var _pointer_touch := false
var _tap_to_strike=false
var _still_crank:=0.0
var _right_down:=false
## Q in a fight is a distinct, uninterrupted 0.8-second hold.
const LINE_CUT_US:=800000
var _line_cut_from_us:=-1
var _line_cut_q_down:=false
var _line_cut_commit_generation:=0
var screen='intro'
var title
var hint
var status
var dot
var message
var shade=ColorRect.new()
## The board the bag's and the book's pages are written on.
var expire=0.0
var warmup=preload('res://scripts/Warmup.gd').new()
var landing=preload('res://Landing.gd').new()
var haul:=preload('res://Haul.gd').new()
var odd_book:=BycatchBook.new()
var card=preload('res://CatchCard.gd').new()
var pending={}
const CatchJournal=preload('res://scripts/save/CatchJournal.gd')
const CatchLog=preload('res://scripts/records/CatchLog.gd')
const CatchLogPanel=preload('res://scripts/records/CatchLogPanel.gd')
const Requests=preload('res://scripts/records/Requests.gd')
const FirstLesson=preload('res://scripts/fishing/FirstLesson.gd')
const HomeWater=preload('res://scripts/records/HomeWater.gd')
const BycatchBook:=preload('res://scripts/records/BycatchBook.gd')
## The fish let go in the reservoir, and what they bring to its shores.
var home=HomeWater.new()
var home_life=preload('res://scripts/fishing/HomeLife.gd').new()
const LOG_UNAVAILABLE := '이 창에서는 조과 일지를 열 수 없어요.'
## The catch log pages: the list, the requests, then one page per fish.
const LOG_FIXED_PAGES := 2
var log_panel=CatchLogPanel.new()
var _log_page := 0
## Angling's lines that come while a catch is on screen; they follow the
## card's own closing line instead of being covered by it.
var _later_notices: Array[String] = []
var _told_purse := false
const Spinning=preload('res://scripts/fishing/Spinning.gd')
const Groundbait=preload('res://scripts/fishing/Groundbait.gd')
const SmeltShoals=preload('res://maps/SmeltShoals.gd')
const GameClock=preload('res://scripts/fishing/GameClock.gd')
const Weathers=preload('res://scripts/fishing/Weathers.gd')
const Tides=preload('res://scripts/fishing/Tides.gd')
const Gyeonji=preload('res://scripts/fishing/Gyeonji.gd')
const GyeonjiView=preload('res://maps/GyeonjiView.gd')
## 물안개 계곡의 견지 화면(모델이 있을 때만), 없으면 null.
var gv=null
var _gy_bail_hidden:=false
const Kit=preload('res://ui/Kit.gd')
const KeyGuide=preload('res://ui/KeyGuide.gd')
const CatchChime=preload('res://scripts/audio/CatchChime.gd')
const DoorChime=preload('res://scripts/audio/DoorChime.gd')
const Soundscape=preload('res://scripts/audio/Soundscape.gd')
const TackleSounds=preload('res://scripts/audio/TackleSounds.gd')
## The rod's swish and the line's snap, and apart from them the reel's ratchet
## and the drag, so a click never cuts off a strike.
var tackle_audio=AudioStreamPlayer.new()
var spool_audio=AudioStreamPlayer.new()
var creak_audio=AudioStreamPlayer.new()
## Something done well (Technique.praised), over the strike that earned it.
var well_audio=AudioStreamPlayer.new()
var spool=TackleSounds.new()
## The reel's own click as it locks and unlocks (V).
const ReelWind=preload('res://scripts/audio/ReelWind.gd')
## The reel while line is wound in, and what is heard once of it: recordings.
var reel_audio:=ReelWind.new()
const CAST_THROW=preload('res://assets/audio/cast_throw.ogg')
const SCISSORS=preload('res://assets/audio/line_scissors.ogg')
const LOCK_CLICK=preload('res://assets/audio/reel_lock.ogg')
const UNLOCK_CLICK=preload('res://assets/audio/reel_unlock.ogg')
var latch_audio:=AudioStreamPlayer.new()
## The last rod or line sound: TackleSounds.STRIKE, SNAP, REEL, DRAG or nothing.
var tackle_news:=StringName()
var _tackle_clips:={}
## The outing's hour and the weather where the angler stands. They shape the
## bites (f.bite_conditions) and run only while the play screen is up.
var clock=GameClock.new()
var weather=Weathers.new()
const ExtendedCollectionStore=preload('res://scripts/save/ExtendedCollectionStore.gd')
const SizeClass=preload('res://scripts/data/SizeClass.gd')
const Feeding=preload('res://scripts/fishing/Feeding.gd')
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
var tank=Node3D.new()
var tank_cam=Camera3D.new()
const AquariumPresentation=preload("res://assets/AquariumPresentation.gd")
const AquariumNavigator=preload("res://scripts/aquarium/AquariumNavigator.gd")
const AquariumDecor=preload("res://scripts/aquarium/AquariumDecor.gd")
const AquariumResidentOrder=preload("res://scripts/aquarium/AquariumResidentOrder.gd")
const AquariumCarousel=preload("res://scripts/aquarium/AquariumCarousel.gd")
const AquariumTanks=preload("res://scripts/aquarium/AquariumTanks.gd")
## The row of tanks on the aquarium screen; `tank` holds the camera, the room
## wall, a light and the fish of the tank on screen.
var aquarium=AquariumCarousel.new()
var _aquarium_order: AquariumResidentOrder
var aquarium_nav=AquariumNavigator.new()
var aquarium_decor=AquariumDecor.new()
var aquarium_save_path: String = AquariumDecor.DEFAULT_PATH
var _aquarium_walk_guard := false
const StationShop=preload("res://scripts/shop/StationShop.gd")
const ShopWallet=preload("res://scripts/shop/ShopWallet.gd")
const Purse=preload("res://scripts/shop/Purse.gd")
const ShopCatalog=preload("res://scripts/shop/ShopCatalog.gd")
const ShopWalletAdmission=preload("res://scripts/shop/ShopWalletAdmission.gd")
var station_shop=StationShop.new()
var fish_portraits=preload('res://ui/FishPortraits.gd').new()
var fish_book=preload('res://ui/FishBook.gd').new()
var tackle_bench=preload('res://ui/TackleBench.gd').new()
var bag_page=preload('res://ui/BagPage.gd').new()
## The auction hall at Solbaram harbour: its book of the day and its page.
const FishMarket=preload('res://scripts/shop/FishMarket.gd')
const MarketStamps=preload('res://scripts/shop/MarketStamps.gd')
const Yoyo=preload('res://scripts/fishing/Yoyo.gd')
const YoyoLog=preload('res://scripts/records/YoyoLog.gd')
const YoyoBayou=preload('res://maps/YoyoBayou.gd')
const WormDig=preload('res://scripts/fishing/WormDig.gd')
const TidalWorms=preload('res://maps/TidalWorms.gd')
var market: FishMarket
var market_stamps: MarketStamps
## 낙우송 호수의 요요 릴 장부와 화면 쪽 노드(모델이 있을 때만 만든다).
var yoyo_log: YoyoLog
var yoyo: Node3D = null
## 노을 갯골 갯지렁이 통과 자리 기억(이번 실행만)과 화면 쪽 노드.
var worm_session: WormDig.Session
var worms: Node3D = null
var market_page=preload('res://ui/MarketPage.gd').new()
## Where the book was opened from, and the aquarium fish it was opened on.
var _book_from := 'play'
var _book_fish := ''
## The cell the tackle page should open on (empty for the whole rod).
var _gear_part := &""
# Set only by configure_shop_profile: a requested protected profile never
# falls back to the free bait choice.
var _protected_tackle_requested := false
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
	l.add_theme_color_override('font_color',Kit.CREAM)
	l.add_theme_color_override('font_shadow_color',Kit.SHADOW)
	l.add_theme_constant_override('shadow_offset_y',2)
	l.add_theme_constant_override('shadow_outline_size',4)
	l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return l
## Called before construction or scene-tree attachment. The catalog ID is
## already validated by Boot; a missing/unknown position keeps the default.
func prepare_resume(id: String, at: Dictionary) -> void:
	assert(not is_inside_tree())
	persist_position = true
	if id != MapCatalog.DEFAULT and not MapCatalog.find(id).is_empty():
		w = MapCatalog.create(id)
		map_id = id
	if at.get("place", "") == map_id:
		_resume_at = at.duplicate()

func _ready():
	# Unlike the loading scene, an attached Lake owns the orderly close.
	_auto_accept_quit_before=get_tree().auto_accept_quit
	get_tree().auto_accept_quit=false
	_owns_quit_policy=true
	_ground_rng.randomize()
	_mobile_cue_rng.randomize()
	# Asked before anything is written beside the save.
	var first_visit:=(greets_aloud or (get_tree().get_script()==null and DisplayServer.get_name()!='headless')) and Preferences.first_visit(save_path)
	graphics=Graphics.new(Graphics.path_for(save_path))
	graphics.apply_display()
	w.entry_shadow_filter = graphics.preferred_shadow_filter()
	add_child(w)
	graphics.apply(get_viewport(), w)
	add_child(p)
	worm_session=WormDig.Session.new()
	_arrive()
	add_child(f)
	f.worm_source=worm_session
	add_child(gear)
	gear.setup(w,p.eye)
	f.rig_allowed=Callable(self,"_rig_allowed")
	add_child(camp)
	camp.setup(self)
	add_child(chum_drift)
	chum_drift.setup(self)
	f.equipment.load_for(save_path)
	# A direct saved-map start needs the same bait rules as a trip there;
	# _arrive ran before Camp had its rods.
	if persist_position and map_id!=MapCatalog.DEFAULT: camp.learn_baits(f.Baits.at_place(map_id))
	add_child(landing)
	add_child(haul)
	landing.setup(self)
	add_child(warmup)
	warmup.setup(self)
	warmup.arrive()
	if persist_position and map_id!=MapCatalog.DEFAULT: chum_drift.arrive()
	f.landed.connect(landed)
	f.hauled.connect(_hauled)
	f.notice.connect(_angling_notice)
	f.request_done.connect(_ring_request)
	f.struck.connect(_on_struck)
	f.latched.connect(_bail_clicked)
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
	latch_audio.volume_db=-5
	add_child(latch_audio)
	spool_audio.volume_db=-14
	add_child(spool_audio)
	add_child(reel_audio)
	add_child(creak_audio)
	well_audio.volume_db=-13
	add_child(well_audio)
	add_child(audio)
	chime.volume_db=-9
	add_child(chime)
	request_bell.volume_db=-11
	add_child(request_bell)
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
	pointer_help.add_theme_stylebox_override('normal',Kit.roomy('tin',Vector2(14,6)))
	ui.add_child(lesson)
	helm_keys=PanelContainer.new()
	helm_keys.name='HelmKeys'
	helm_keys.mouse_filter=Control.MOUSE_FILTER_IGNORE
	helm_keys.add_theme_stylebox_override('panel',Kit.roomy('tin',Vector2(16,6)))
	ui.add_child(helm_keys)
	helm_keys.hide()
	_setup_bail()
	pointer.setup()
	dot=label(27,.5,.5,35,40)
	dot.position-=Vector2(5,21)
	dot.text='•'
	message=label(25,.5,.84,1040,64)
	message.position.x-=520
	message.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	sign_prompt=label(19,.5,.76,640,34)
	sign_prompt.position.x-=320
	sign_prompt.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	sign_prompt.text='[ E ]  다른 낚시터로 가기'
	# A plate behind the words, only as wide as they are.
	var plate:=Panel.new()
	plate.name='Plate'
	plate.show_behind_parent=true
	plate.mouse_filter=Control.MOUSE_FILTER_IGNORE
	plate.add_theme_stylebox_override('panel',Kit.skin('tin'))
	sign_prompt.add_child(plate)
	sign_prompt.hide()
	card.game=self
	ui.add_child(card)
	haul.setup(self)
	ui.add_child(haul.card)
	_setup_log_panel()
	journal=CatchJournal.new(save_path,_v1_species())
	records=journal.records
	_load_collection()
	# Named after this save, so each save keeps its own log.
	f.catch_log=CatchLog.new(CatchLog.path_for(save_path))
	odd_book=BycatchBook.new(BycatchBook.path_for(save_path))
	if odd_book.notice!='': _later_notices.append(odd_book.notice)
	yoyo_log=YoyoLog.new(YoyoLog.path_for(save_path))
	# The initial _arrive ran before the log existed.
	if map_id==Yoyo.PLACE: _attach_yoyo()
	home=HomeWater.new(HomeWater.path_for(save_path))
	_turn_home()
	home.leave_kept(catch_view())
	if home.notice!='': _later_notices.append(home.notice)
	f.home=home
	f.catch_log.home=home
	if needs_lesson():
		clock.start_outing(GameClock.FIRST_OUTING)
		_sync_bite_conditions()
	if is_instance_valid(door_chime): door_chime.called=not needs_lesson()
	if _uses_ordinary_bait():
		f.purse=Purse.new(Purse.path_for(save_path))
		market=FishMarket.new(FishMarket.path_for(save_path),f.purse)
		market_stamps=MarketStamps.new(MarketStamps.path_for(save_path))
		market.attach_stamps(market_stamps)
		if f.purse.notice!='': _later_notices.append(f.purse.notice)
		f.catch_log.purse=f.purse
		f.purse.begin(_kept_fish())
		if not f.purse.locked and not f.purse.enable_gear(f.hook_size):
			_later_notices.append(Purse.UNSAVED)
		_pay_what_is_owed()
	_aquarium_order=AquariumResidentOrder.new(AquariumResidentOrder.path_for(save_path),
		_aquarium_order_revision(),records,ext_records)
	add_child(tank)
	tank.position=Vector3(0,220,0)
	tank.add_child(tank_cam)
	tank_cam.position.z=3.6
	tank_cam.fov=48
	var backdrop=MeshInstance3D.new()
	backdrop.position=Vector3(0,0,-2)
	tank.add_child(backdrop)
	tank.add_child(OmniLight3D.new())
	p.eye.set_cull_mask_value(AquariumPresentation.AQUARIUM_LAYER,false)
	# Keep the three direct stage children and all resident indices stable.
	add_child(aquarium_nav)
	aquarium_nav.setup(tank_cam,ui)
	backdrop.add_child(aquarium_decor)
	aquarium_decor.configure(tank_cam,aquarium_save_path,Callable(AquariumPresentation,"_sand_y"),ui)
	add_child(fish_portraits)
	fish_portraits.setup(func(parent,rec): return gear.fish(parent,int(rec.id),float(rec.cm),int(rec.get('appearance_seed',0))))
	add_child(aquarium)
	aquarium.portraits=fish_portraits
	aquarium.setup(tank,tank_cam,backdrop,aquarium_decor,aquarium_nav,ui,f.catalog,gear,func(): return w,
		func(): return [records,ext_records,_aquarium_view().fish],AquariumTanks.path_for(save_path),aquarium_save_path)
	aquarium.exit_requested.connect(_leave_aquarium)
	aquarium.about=func(): return {'period':clock.period(),'log':f.catch_log}
	aquarium.book_requested.connect(_open_book_from_tank)
	ui.add_child(fish_book)
	fish_book.setup(self,fish_portraits,market_stamps)
	fish_book.closed.connect(_leave_book)
	fish_book.tank_requested.connect(_visit_tank)
	ui.add_child(bag_page)
	bag_page.setup(self,fish_portraits)
	bag_page.closed.connect(func(): start_from_title(true))
	ui.add_child(market_page)
	market_page.setup(self,fish_portraits,market,market_stamps)
	market_page.closed.connect(func(): start_from_title(true))
	ui.add_child(tackle_bench)
	tackle_bench.setup(self)
	tackle_bench.closed.connect(func(): start_from_title(true))
	add_child(station_shop)
	station_shop.setup(ui,null)
	station_shop.open_requested.connect(_open_shop)
	station_shop.exit_requested.connect(_leave_shop)
	station_shop.go_requested.connect(_go_from_station)
	station_shop.desk_source=_station_page
	var proof: Variant = _shop_owner.call() if _shop_owner.is_valid() else false
	var owner_proven: bool = proof is bool and proof and _same_shop_save_profile()
	_shop_admission=ShopWalletAdmission.new(_shop_profile_dir,owner_proven)
	_apply_shop_admission(_shop_admission.inspect())
	if _shop_can_write: _schedule_shop_recovery()
	if _protected_tackle_requested:
		f.set_cast_resolver(_resolve_accepted_cast)
	ui.add_child(picker)
	picker.setup(self)
	chrome.setup(self)
	ui.add_child(compass)
	compass.setup(geo,field_pins,_field_state)
	ui.add_child(field_map)
	field_map.setup(geo,field_pins,null,_field_state)
	field_map.can_open=func()->bool: return screen=='play' and f.phase=='idle' and not _helm_up and not camp.seated()
	field_map.opened.connect(_open_field_map)
	field_map.closed.connect(func()->void: if screen=='map': menu('play',true))
	_field_arrive()
	prefs=Preferences.new(Preferences.path_for(save_path))
	if first_visit:
		prefs.sound=true
		prefs.store() # The next visit finds a save, and must still be heard.
	if prefs.sound: set_audio(true)
	_attach_gyeonji()
	menu('intro')
	_show_history_notices()

## Keep the first history's existing title notice. If both histories have
## something to say, the second follows on the existing idle HUD queue.
func _show_history_notices() -> void:
	if journal!=null and not journal.notice.is_empty():
		status.text=journal.notice
		if collection!=null and not collection.notice.is_empty(): _later_notices.push_front(collection.notice)
	elif collection!=null and not collection.notice.is_empty(): status.text=collection.notice
func _aquarium_order_revision() -> Array:
	return [journal.display_snapshot_digest(),collection.display_snapshot_digest()]

func _aquarium_view() -> Dictionary:
	if _aquarium_order!=null:
		return _aquarium_order.project(records,ext_records)
	var fish=catch_view().filter(func(r): return r.get('place','tank')=='tank')
	return {"fish":fish.slice(maxi(0,fish.size()-AquariumResidentOrder.LIMIT)),"uncertain":false}

func _aquarium_catch_committed(source: String, in_tank: bool, adopted: bool) -> void:
	if _aquarium_order!=null:
		_aquarium_order.committed(_aquarium_order_revision(),source if in_tank else "",adopted)

## Re-read the tanks from the journals; `fresh` is a fish just put in, whose
## tank comes to the front.
func _sync_tank_from_journal(fresh=null):
	aquarium.sync(fresh)
## Adds a fish to the tank on screen without a record (trials).
func stock(rec):
	if tank.get_child_count()>=3+AquariumResidentOrder.LIMIT: tank.get_child(3).free()
	var o=gear.fish(tank,int(rec.id),float(rec.cm),int(rec.get('appearance_seed',0)))
	aquarium.dress(o,float(rec.cm))
## Those that came up on one line with the fish on the card (Angling.strung).
## One choice goes for them all, and each is then kept, logged and paid for as
## a fish of its own: `_put` holds those already written down by that choice.
var strung: Array=[]
var _put: Array=[]
# Receipt-only tally for a multi-fish result whose first append succeeded.
var _card_live_count:=0
var _card_live_points:=0
## One landed fish as the card and the records take it, or {} for no weight.
func _catch_of(i:int,cm:float,own_seed:int)->Dictionary:
	var grams := preload("res://scripts/data/Individual.gd").weight_grams(i,cm,own_seed)
	if grams<=0: return {}
	var out:={'id':i,'cm':snappedf(cm,.1),'grams':grams}
	if own_seed>0: out.appearance_seed=own_seed
	return out
func landed(i,cm):
	if SanbitCatchProfile.grams_per_cm3_for(i)<=0.0 or not (cm is float or cm is int) or not is_finite(cm) or cm<=0.0:
		return
	var caught:=_catch_of(i,cm,f.appearance_seed)
	if caught.is_empty(): return
	_landed_once=true
	pending=caught
	strung=f.strung.map(func(one:Dictionary)->Dictionary: return _catch_of(i,one.cm,one.seed)) if f.index==i else []
	_put=[]
	_card_live_count=0
	_card_live_points=0
	menu('lift')
	landing.lift()
## Something that is no fish has come up (Bycatch): it is looked at like a catch,
## and written in a book of its own.
func _hauled(thing)->void:
	var first:bool=odd_book.note(thing)
	menu('haul')
	haul.show_up(thing,first,f.purse!=null and not f.purse.locked and not odd_book.locked,not odd_book.locked)

func haul_done(thing,what:String)->void:
	if what=='keep': odd_book.keep(thing,map_id,_day_out()/64)
	elif what=='bait':
		var serial:int=f.purse.hauls_paid
		for one in odd_book.owed: serial=maxi(serial,one.serial)
		odd_book.owe(serial+1,'shrimp',int(thing.row().bait))
	if not odd_book.flush(true): _later_notices.append(BycatchBook.UNSAVED)
	menu('play',true)
	if what=='bait': _pay_hauls()
	var back:Vector3=f.target.lerp(p.position,.65)
	if what=='go': w.splash_burst(Vector3(back.x,0,back.z),.10+minf(.2,thing.size*.5),.3)

## The bait that is still owed for what came up: now, and again at the next start
## when the game was closed or could not write in between. Never before it is
## written down that it is owed.
func _pay_hauls()->void:
	if f.purse==null or f.purse.locked or odd_book.locked or odd_book.owed.is_empty() or not odd_book.flush(true): return
	for one in odd_book.owed.duplicate():
		if one.serial<=f.purse.hauls_paid:
			odd_book.struck_out(one.serial)
			continue
		var got:int=f.purse.pay_haul(one.serial,one.bait,one.n)
		if got<0:
			notify('새우 미끼는 저장할 수 있을 때 담아 드려요')
			return
		odd_book.struck_out(one.serial)
		notify('새우 미끼 +%d'%got if got>0 else '새우 통이 가득 찼어요')
	odd_book.flush(true)

func present():
	var best=0.0
	var seen=false
	for rec in catch_view():
		if int(rec.id)==pending.id:
			seen=true
			best=maxf(best,rec.cm)
	menu('result')
	card.open(pending.cm>best,not seen,_met_again())
	_ring_catch_news(CatchChime.FIRST if not seen else CatchChime.AGAIN if not _met_again().is_empty() else CatchChime.RECORD if pending.cm>best else StringName())
	if _can_offer_catch_reward():
		card.show_shop_rewards(ShopCatalog.receipt_value('bag'),ShopCatalog.receipt_value('tank'))
	elif f.purse!=null and not f.purse.locked:
		_show_purse_rewards()
## A choice may keep only the fish that fit. This is an
## admission check; already committed journal fish are reserved even when
## their purse settlement failed, and recovery is never capped.
func _bag_preview() -> Dictionary:
	if pending.is_empty(): return {"count":0,"value":0,"live_count":0,"live_value":0}
	if f.purse==null: return {"count":1+strung.size(),"value":0,"live_count":0,"live_value":0}
	return f.purse.bag_preview([pending]+strung if ExtendedCollectionStore.is_extended(int(pending.id)) else [pending],_kept_fish(),f.catalog)

func _show_purse_rewards() -> void:
	var preview:=_bag_preview()
	card.show_shop_rewards(int(preview.value),0,_worth('release'),int(preview.live_count),int(preview.live_value))

func can_bag_current() -> bool:
	return int(_bag_preview().count)>0

## What the fish on the card brings when it is kept there.
func _worth(place: String) -> int:
	if place=='bag' and f.purse!=null: return int(_bag_preview().value)
	var sum:=0
	var bait_room:int=maxi(0,Purse.BUCKET-f.purse.left(f.Baits.LIVE)) if f.purse!=null else 0
	for one: Dictionary in _put+[pending]+strung:
		var choice:=str(one.get('place',place))
		if choice!=place: continue
		if choice=='bag' and float(one.cm)<=Purse.LIVE_CM and bait_room>0:
			bait_room-=1
			continue
		sum+=Purse.worth(f.catalog[int(one.id)],float(one.cm),choice)
	return sum

## Pays for the fish just kept, once its record is safe; how the card's own
## closing line goes on.
func _settle_card_purse() -> Dictionary:
	var got:Dictionary=f.purse.settle(_kept_fish(),f.catalog)
	if not got.is_empty() and got.saved:
		_card_live_count+=int(got.live)
		_card_live_points+=int(got.live_points)
	return got

func _paid_for(place: String) -> String:
	if f.purse==null or pending.is_empty(): return ''
	var sum:=_worth('release') if place=='release' else 0
	var got: Dictionary=_settle_card_purse()
	if got.is_empty() or not got.saved: return '' # no new fishing-HUD notice
	var told: String = ''
	if sum>0 and got.points>0:
		told='  +'+Purse.won(mini(sum,int(got.points)))
		if got.points>sum: told+='  밀린 +'+Purse.won(got.points-sum)
		told+='  모두 '+Purse.won(f.purse.points)
	if _card_live_count>0: told+='  미끼통 %d마리 · 반값 +%s' % [f.purse.left(f.Baits.LIVE),Purse.won(_card_live_points)]
	return told

## The records a kept fish is paid by (Purse.settle), without a collection
## whose file could not be read.
func _kept_fish() -> Dictionary:
	var out:={}
	if journal.readable(): out['journal']=journal.records
	if collection.readable(): out['extended']=ext_records
	return out

## What has to be on the disk before a fish goes into the records.
func _ready_to_keep() -> void:
	if f.purse==null: return
	f.purse.ready_for_catch()
	if market!=null: market.mind_day(calendar_day.call(),f.purse,_kept_fish())

## Fish kept while the purse could not be written.
func _pay_what_is_owed() -> void:
	_pay_hauls()
	var got: Dictionary=f.purse.settle(_kept_fish(),f.catalog)
	if not got.is_empty() and got.saved and got.points>0:
		_later_notices.append('밀린 돈 +%s  모두 %s' % [Purse.won(got.points),Purse.won(f.purse.points)])

## Between casts: writes down the bait that was used, and tries again what the
## disk refused. Tells of trouble once.
func _mind_purse() -> void:
	if not f.purse.gear_enabled and not f.purse.locked and Time.get_ticks_msec()>=f.purse._retry_at:
		f.purse.enable_gear(f.hook_size)
	var was: bool=f.purse.trouble
	var wrote: bool=f.purse.flush()
	if was and wrote: _pay_what_is_owed()
	elif not odd_book.owed.is_empty() and wrote and odd_book.flush(): _pay_hauls()
	elif f.purse.trouble and not _told_purse:
		_told_purse=true
		_later_notices.append('미끼와 돈을 저장하지 못했어요. 저장 공간을 확인해 주세요')

## Rings the result card's bell for a new species or a new personal best.
## The clip is set even when sound is off, so the choice can be checked.
## The bell for a kind of news, made the first time it is asked for.
func chime_clip(kind: StringName) -> AudioStreamWAV:
	if not _chime_clips.has(kind):
		_chime_clips[kind]=CatchChime.clip(kind)
	return _chime_clips[kind]

func _ring_request() -> void:
	request_bell.stream=chime_clip(CatchChime.REQUEST)
	if audible: request_bell.play()

func _ring_catch_news(kind: StringName) -> void:
	catch_news=kind
	chime.stop()
	chime.stream=chime_clip(kind)
	if audible and chime.stream!=null: chime.play()
func decide(place):
	if screen!='result' or pending.is_empty() or card.confirming_unrecorded or place not in ['bag','tank','release']: return
	if ExtendedCollectionStore.is_extended(int(pending.id)):
		_decide_extended(place)
		return
	var target=journal
	if _retry_from_disk or not _previous_receipt_submission.is_empty():
		target=CatchJournal.new(save_path,_v1_species())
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
	if place=='bag' and not can_bag_current(): return
	var rec=pending.duplicate()
	rec.place=place
	var existing_tag := _pending_receipt
	if place in ['bag','tank']:
		if _pending_receipt.is_empty() and _prepare_catch_reward(target):
			_pending_receipt=CatchJournal.new_receipt_id()
		if not _pending_receipt.is_empty():
			rec.receipt_id=_pending_receipt
	if rec.has('receipt_id'):
		_previous_receipt_submission=rec.duplicate()
	_ready_to_keep()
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
	var adopted: bool=target!=journal
	if adopted:
		# Never adopt a retry snapshot or its tank until the new catch commits.
		journal=target
		records=journal.records
	_aquarium_catch_committed(AquariumResidentOrder.LEGACY,rec.place=='tank' and not replayed,adopted)
	if adopted or (rec.place=='tank' and not replayed):
		_sync_tank_from_journal(records.back() if rec.place=='tank' else null)
	_log_kept_catch()
	var notice: String = ({'tank':'수족관 입수','bag':'어망에 담음' if f.purse!=null else '보관 완료','release':'방생 완료'})[rec.place]
	if rec.has('receipt_id'):
		var credit := _credit_committed_catch(rec)
		if credit>0: notice+='  포인트 +%d점' % credit
		elif credit<0: notice+='  포인트 저장은 아직 확인하지 못했어요.'
	notice+=_paid_for(rec.place)
	_finish_catch(rec.place,notice)

## The fish on the card is kept now, in either collection, so it reaches the
## log too; one let go without a record never does.
func _log_kept_catch() -> void:
	_save_position()
	if not pending.is_empty(): f.log_landed(int(pending.id),float(pending.cm))

func release_unrecorded():
	if screen!='result' or pending.is_empty(): return
	if not card.can_release_unrecorded or not card.confirming_unrecorded: return
	var text := '기록 없이 방생했어요.'
	if not _previous_receipt_submission.is_empty():
		var seen=CatchJournal.new(save_path,_v1_species())
		var result: int=seen.probe_receipt(_previous_receipt_submission)
		if result==OK and seen.continues_history(records):
			_complete_catch(seen,_previous_receipt_submission,true)
			return
		if result!=ERR_DOES_NOT_EXIST or (not records.is_empty() and not seen.continues_history(records)):
			text='새 기록 없이 방생했어요. 이전 선택의 저장 여부는 확인하지 못했어요.'
	_finish_catch('release',text)
## The fish on the card, if it was let go in the reservoir before, or {}.
func _met_again() -> Dictionary:
	return f.known if not f.known.is_empty() and f.known.seed==pending.get('appearance_seed',0) else {}

## The household's days are the schools' (_day_out): the date, and the
## midnights of this outing's clock.
func _turn_home() -> void:
	home.turn(_day_out()/64,_midnights)

## A fish let go in the reservoir stays there, and one of its own kept is gone
## from it (HomeWater). Requests done by that are told after the catch's own.
func _tell_home(place: String) -> void:
	if map_id!=HomeWater.PLACE or pending.is_empty(): return
	var done_before:=PackedStringArray() if f.catch_log==null else Requests.done_ids(f.catch_log,f.catalog)
	_turn_home()
	if not home.settle(str(f.catalog[int(pending.id)].species_id),pending.cm,int(pending.get('appearance_seed',0)),place=='release',_met_again()):
		_later_notices.append(HomeWater.UNSAVED)
	f.known={}
	f.tell_requests(done_before)

func _finish_catch(place, notice):
	if place=='release' and map_id==HomeWater.PLACE and not pending.is_empty() and not home.locked and HomeWater.row_of(str(f.catalog[int(pending.id)].species_id))>=0:
		notice+='  저수지에 남았어요'
	_tell_home(place)
	_retry_from_disk=false
	_pending_receipt=""
	_previous_receipt_submission={}
	pending={}
	strung=[]
	_put=[]
	_card_live_count=0
	_card_live_points=0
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
	if screen=='play' and expire<=0 and f.phase=='idle' and not _later_notices.is_empty():
		notify(_later_notices.pop_front())
## Midnights of the outing's own clock so far.
var _midnights:=0
var calendar_day: Callable = FishMarket.today
## The day the schools go by: the player's own, which turns at their midnight,
## and within it each day of the outing's clock.
func _day_out() -> int:
	return int(calendar_day.call())*64+_midnights
## Runs the outing's clock and weather by one play frame. Nothing is said of a
## new hour, weather or tide: the sky, the shore's sounds and the line in the
## corner (conditions_text) show them.
func _tick_conditions(dt: float) -> void:
	var minute_before: float=clock.minute
	var passed: float=clock.advance(dt)
	if f.purse!=null: f.purse.advance_keepnet(passed)
	if clock.minute<minute_before:
		# Midnight: other fish are about.
		_midnights+=1
		_turn_home()
		if f.Schools.enabled(map_id): f.schools.turn(_day_out())
	weather.advance(passed)
	if yoyo_log!=null: yoyo_log.run(passed)
	_sync_bite_conditions()
	_tend_boils()
## The boils go by the clock, and the birds and the water show them.
func _tend_boils() -> void:
	if f.boils==null: return
	f.boils.turn(w,_day_out(),clock.minute)
	w.boil(f.boils.now)
## How bright the lights on the rods are by the hour (Chemlight).
func chemlight() -> float:
	return {'night':1.0,'dusk':.75,'dawn':.6}.get(clock.period(),0.0)
## The tide where the angler stands now, or '' at a freshwater place.
func tide_here() -> String:
	return Tides.stage_at(map_id,clock.minute)
## Hands the hour, weather and tide to the rod. A cast keeps the conditions it
## was thrown in, so its bite, its notice and its log entry all agree.
func _sync_bite_conditions() -> void:
	# The smelt go about whatever the line does.
	f.schools.minute=clock.minute
	if f.phase!='idle':
		return
	f.bite_conditions['time']=clock.period()
	f.bite_conditions['weather']=weather.current
	var tide:=tide_here()
	if tide.is_empty(): f.bite_conditions.erase('tide')
	else: f.bite_conditions['tide']=tide
	var run:=Tides.run_at(map_id,clock.minute)
	if run.is_empty(): f.bite_conditions.erase('run')
	else: f.bite_conditions['run']=run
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
## runs.
func conditions_text() -> String:
	var period_id: String=clock.period()
	var weather_id: String=weather.current
	var tide_id: String=tide_here()
	if f!=null and f.phase!='idle':
		period_id=str(f.bite_conditions.get('time',period_id))
		weather_id=str(f.bite_conditions.get('weather',weather_id))
		tide_id=str(f.bite_conditions.get('tide',tide_id))
	var said: String='%s  %s  %s' % [clock.text(),GameClock.WORDS.get(period_id,GameClock.WORDS[clock.period()]),Weathers.word(weather_id)]
	return said if Tides.word(tide_id).is_empty() else '%s  %s' % [said,Tides.word(tide_id)]
## Steps the outing's part of the day on the title or pause screen and sets
## the clock to that period's outing hour. Refused while a cast is out, so the
## clock never leaves the period the cast bites in; the picker says to reel in
## first.
func choose_outing(step: int) -> bool:
	if f.phase!='idle':
		picker.refresh()
		return false
	clock.start_outing(GameClock.period_after(clock.period(),step))
	_sync_bite_conditions()
	picker.refresh()
	return true
func _angling_notice(text: String) -> void:
	if leaving: return # the exit path logs failures instead of opening a message
	if screen in ['lift','release','result','haul']:
		_later_notices.append(text)
	else:
		notify(text)
func menu(next, capture_click=false):
	if next not in ['intro','pause']: _forget_script_card()
	if next=='play': _played=true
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
	if next=='book' and screen!='book': _book_from=screen
	if is_visit and not was_visit:
		# The book opened in a tank goes back to that same visit.
		var from: String=_book_from if screen=='book' else screen
		if from not in ['tank','shop']: _visit_from=from
	# A place only looked at on the cards is not gone to.
	if next!=screen: _forget_choice()
	if next!='pause': _keys_from_play=false
	screen=next
	if next=='log':
		_log_page=0
	if was_visit and not is_visit:
		_aquarium_walk_guard=_aquarium_movement_held()
	elif is_visit and not was_visit:
		# A stationary menu entry must not carry the lake walk's momentum.
		p.velocity.x=0.0
		p.velocity.z=0.0
	if next!='pause': _from_sign=false
	var play=screen=='play'
	_reset_hand()
	camp.settle_hands()
	if play:
		w.ready_blocks(p)
		_begin_play_pointer(capture_click)
	else:
		pointer.stop()
		_refresh_pointer_ui()
	tank_cam.current=next=='tank'
	if next!='tank': p.eye.current=true
	aquarium.set_active(next=='tank')
	if next!='play': station_shop.set_offered(false)
	station_shop.set_opened(next=='shop')
	show_rod()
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
	status.text=home_line()
	title.anchor_top=.49
	title.offset_top=0
	title.anchor_left=.066
	hint.anchor_left=.07
	title.add_theme_font_size_override('font_size',66)
	hint.anchor_top=.66
	hint.offset_top=0
	hint.add_theme_font_size_override('font_size',21)
	match screen:
		'lift','release','result','haul','shop':
			title.hide()
			hint.hide()
			shade.hide()
			status.hide()
		'intro','pause':
			title.text=place_title() if next=='intro' else '잠시 쉬어 가기'
			hint.text='클릭 또는 Enter로 시작     WASD 걷기     좌우 방향키 시점     Shift 달리기     Space 점프\nV 또는 화면 릴 버튼으로 릴 풀기 → 좌클릭을 눌렀다 떼서 던지기(Shift+좌클릭: 130%까지 파워 투척) → 착수 후 릴 잠그기\n입질: 좌클릭으로 챔질하고 감기 / 끌기와 터치: 톡 눌러 떼고 다시 눌러 감기     우클릭: 당기기 · Shift+감기: 고속 · [ ]: 감기 속도\nB 미끼 고르기     Z 채비 고르기     U 장비     X 방울·경보기 고르기     I 가방     J 도감     O 조과 일지\n1·2·3 낚싯대 꺼내기·내려놓기     4 의자     5 손전등     T 수족관     M 소리 켜기/끄기     E 표지판에서 낚시터 이동     Esc 일시 정지'
			# The controls live in Settings; the title shows the first move only.
			hint.hide()
		'tank':
			# The aquarium screen draws its own name plates.
			title.hide()
			hint.hide()
			status.hide()
		'book':
			# The book draws its own page.
			title.hide()
			hint.hide()
			status.hide()
			fish_book.open()
		'map':
			title.hide()
			hint.hide()
			status.hide()
		'gear':
			title.hide()
			hint.hide()
			status.hide()
			tackle_bench.open(_gear_part)
			_gear_part = &""
		'bag':
			title.hide()
			hint.hide()
			status.hide()
			bag_page.open()
		'market':
			title.hide()
			hint.hide()
			status.hide()
			market_page.open()
		'log':
			title.hide()
			hint.hide()
			status.hide()
			_render_log()
	if next!='bag': bag_page.close()
	if next!='market': market_page.close()
	if next!='book': fish_book.close()
	if next!='gear': tackle_bench.close()
	if next!='map': field_map.close()
	chrome.travel_open=screen=='pause' and _from_sign
	picker.refresh()
	refresh_front()

## Lays out the title or pause screen around the place cards: a big title on
## the left on the title screen, a small one at the top while cards show.
func refresh_front() -> void:
	if screen in ['intro','pause']:
		var high: bool=chrome.travel_open
		if screen=='pause': title.text='낚시터 이동' if high else '잠시 쉬어 가기'
		title.anchor_top=.105 if high else .30
		title.add_theme_font_size_override('font_size',44 if high else 66)
	chrome.refresh()

## Shows or hides the place cards after the bar's travel button.
func refresh_picker() -> void:
	refresh_front()
	picker.refresh()

## Leaves the title or pause screen for the water, at the chosen place.
func start_from_title(capture_click:=false) -> void:
	if _travel_to!='':
		if _builds_ahead() and _travel_to!=map_id:
			_start_when_ready=true
			_start_click=capture_click
			_travel_at=0
			_travel_cover().open(_travel_to,MapCatalog.find(_travel_to).title,f.catalog)
			# The old place is out of sight and about to go: it stands still, so
			# that the frames the builder waits on come quicker.
			_still_place()
			return
		travel(_travel_to)
	menu('play',capture_click)

## Whether a place is built on a thread of its own behind the travel picture.
## (Godot 4.6 could not load models and shaders there; 4.8 can.) Headless
## trials go at once.
func _builds_ahead() -> bool:
	return preload('res://maps/Fidelity.gd').photoreal()

## The place left behind, stood still while the next is built: [place, its
## mode, [view, its mode] of each mirror].
var _stilled:=[]
func _still_place() -> void:
	if not _stilled.is_empty(): return
	_stilled=[w,w.process_mode,[]]
	for view: SubViewport in w.find_children('*','SubViewport',true,false):
		_stilled[2].append([view,view.render_target_update_mode])
		view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	w.process_mode=Node.PROCESS_MODE_DISABLED

## The way is over, there or not: a place that was not left goes on as before.
func _end_trip() -> void:
	_forget_script_card()
	if not _stilled.is_empty() and is_instance_valid(_stilled[0]) and _stilled[0]==w:
		w.process_mode=_stilled[1]
		for one:Array in _stilled[2]:
			if is_instance_valid(one[0]): one[0].render_target_update_mode=one[1]
	_stilled=[]
	if _cover_node!=null and _cover_node.covers(): _cover_node.lift()

var _cover_node:CanvasLayer
func _travel_cover() -> CanvasLayer:
	if _cover_node==null:
		_cover_node=preload('res://ui/TravelCover.gd').new()
		add_child(_cover_node)
	return _cover_node

## Each frame: starts on the chosen place, and moves there once it is built.
func _tend_travel() -> void:
	if _ahead!=null:
		if _ahead_work!=null:
			if _ahead_work.is_alive(): return
			# Waited for once: a thread that has been joined cannot be again.
			_ahead_work.wait_to_finish()
			_ahead_work=null
		if _ahead_id!=_travel_to: # Another card was turned up meanwhile.
			_ahead.free()
			_ahead=null
			_forget_script_card() # the abandoned builder has joined
			_settle_plants()
	if _travel_to=='' or screen not in ['intro','pause']:
		_forget_script_card()
		if not _stilled.is_empty(): _end_trip() # Called off on the way.
		return
	var away:=_ahead==null and _builds_ahead() and _travel_to!=map_id
	# A visible card reads only the script after a stable dwell. No place
	# is constructed before the player explicitly chooses to go.
	if not _start_when_ready:
		if away and chrome.travel_open and not chrome.settings_open and picker.is_visible_in_tree():
			_script_card.browse(MapCatalog.find(picker.chosen()).get('script',''),Time.get_ticks_msec(),-1,_travel_at)
		else: _forget_script_card()
		return
	if away:
		# Explicit click starts the selected reader without waiting on stale.
		# Keep the cover up until both readers join, before any map builder.
		if not _script_card.ready_for_travel(MapCatalog.find(_travel_to).get('script','')): return
		preload('res://maps/SkyShaders.gd').ready() # Boot has, if it ran.
		_ahead_id=_travel_to
		_ahead=_new_ahead(_ahead_id)
		_ahead_work=Thread.new()
		_ahead_work.start(_ahead.make)
		return
	_start_when_ready=false
	if travel(_travel_to): menu('play',_start_click)
	_end_trip()

func _new_ahead(id: String) -> Node3D:
	return MapCatalog.create(id)

# The current script is retained until the active builder joins and the map
# takes ownership. Closing cards while a builder winds down cannot drop it.
func _forget_script_card() -> void:
	if _ahead_work!=null: return
	_script_card.cancel()

## The place in sight has its own plants' colours, ground and wind again,
## whatever was built ahead of it.
func _settle_plants() -> void:
	preload('res://maps/photoreal/ScanCover.gd').settle(w)
	w.set_wind(w.wind_dir,w.gust)

func _drop_ahead() -> void:
	if _ahead_work!=null: _ahead_work.wait_to_finish()
	_ahead_work=null
	if _ahead!=null: _ahead.free()
	_ahead=null

## The catch log, or why it is not kept (O, or the corner button).
func open_log() -> void:
	if f.catch_log==null: notify(LOG_UNAVAILABLE)
	else: menu('log')

func _setup_log_panel() -> void:
	log_panel.name='CatchLogPanel'
	ui.add_child(log_panel)
	log_panel.closed.connect(func(): start_from_title(true))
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
	hint.text='%d / %d 쪽   좌우 방향키나 PageUp/PageDown으로 쪽 넘기기%s   Esc나 Enter로 닫기' % [_log_page+1,pages,'   위아래 방향키나 휠로 더 보기' if _log_page==1 else '']
	if not book.notice.is_empty():
		hint.text=book.notice+'\n'+hint.text
	log_panel.say_foot(hint.text)

func _turn_log_page(delta: int) -> void:
	if screen!='log' or f.catch_log==null:
		return
	var pages := LOG_FIXED_PAGES+_log_fish().size()
	var target := clampi(_log_page+delta,0,pages-1)
	if target!=_log_page:
		_log_page=target
		_render_log()

## The rod in the hand on the workbench, whole, or opened on one cell (B, N,
## Z, X). Nothing opens during a cast, a fight or a retrieve, or bare-handed.
func open_gear(part: StringName = &"") -> bool:
	if screen!='play' or _bare_handed() or f.phase not in ['idle','wait','bite'] or (f.phase=='bite' and f.spin!=null): return false
	_gear_part = part
	menu('gear')
	return true

## Back to where the book was opened: the lake, the menu, or the same fish.
func _leave_book() -> void:
	if screen!='book': return
	match _book_from:
		'tank':
			menu('tank')
			aquarium.open_fish_of(_book_fish)
		'shop','pause','intro','bag': menu(_book_from)
		_: start_from_title(true)
	_book_fish=''

func _open_book_from_tank(row: int, key: String) -> void:
	if screen!='tank': return
	menu('book')
	_book_fish=key
	fish_book.open(row)

func _visit_tank(row: int) -> void:
	if screen!='book': return
	menu('tank')
	aquarium.visit(row)

## The rod is in sight only on the play screen, in a hand that holds one.
func show_rod() -> void:
	gear.rod.visible=screen=='play' and camp.hand>=0
	if gv!=null: gv.set_on_screen(screen=='play')
	_refresh_bail()

func _bare_handed() -> bool:
	if camp.hand>=0: return false
	return true

func _line_cut_eligible() -> bool:
	return screen=='play' and not get_tree().paused and not chrome.settings_open and not _gyeonji_blocks() \
		and not _helm_up and pointer.mode in ['drag','locked'] and f.can_cut_line()

## Clearing the hold is not a release: focus/menu/another fish cannot
## re-arm while the same Q contact is still down.
func _clear_line_cut() -> void:
	_line_cut_from_us=-1

## Read-only render contract. Active is distinct from progress 0 on the
## first held frame. A generation changes only after the actual cut.
func line_cut_active() -> bool:
	return _line_cut_from_us>=0 and _line_cut_eligible() and Input.is_physical_key_pressed(KEY_Q)

func line_cut_progress() -> float:
	if not line_cut_active(): return 0.0
	return clampf(float(Time.get_ticks_usec()-_line_cut_from_us)/LINE_CUT_US,0.0,1.0)

func line_cut_generation() -> int:
	return _line_cut_commit_generation

func _line_cut_tick() -> void:
	if not Input.is_physical_key_pressed(KEY_Q):
		_line_cut_q_down=false
		_clear_line_cut()
		return
	if not _line_cut_eligible():
		_clear_line_cut()
		return
	if _line_cut_from_us<0 or Time.get_ticks_usec()-_line_cut_from_us<LINE_CUT_US:
		return
	_clear_line_cut()
	if f.cut_line():
		_line_cut_commit_generation+=1
		_reset_hand()
		play_tackle(TackleSounds.CUT)

func _reset_hand():
	_clear_line_cut()
	if worms!=null: worms.cancel_for_seat()
	pointer.reset_gesture()
	_bail_contacts.clear()
	_closed_tap=false
	_tap_to_strike=false
	_right_down=false
	p.zoom=false
	p.stop_actions()
	chrome.reset_contacts()
	f.release_actions()
	if f.phase=='charge': f.cancel()

func _gyeonji_blocks() -> bool:
	return gv!=null and gv.active()

func _setup_bail() -> void:
	ui.add_child(bail_control)
	# Global fishing input precedes GUI dispatch. Own these contacts exactly
	# once (including the synthetic mouse twin), without taking jump focus.
	bail_control.focus_mode=Control.FOCUS_NONE
	bail_control.mouse_filter=Control.MOUSE_FILTER_IGNORE
	bail_control.action_mode=BaseButton.ACTION_MODE_BUTTON_PRESS
	bail_control.set("accessibility_live", int(DisplayServer.LIVE_POLITE))
	bail_control.add_theme_stylebox_override('normal',StyleBoxEmpty.new())
	bail_control.icon=Kit.icon('reel')
	bail_control.expand_icon=true
	bail_control.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
	bail_control.pressed.connect(_toggle_bail)
	get_viewport().size_changed.connect(_layout_bail)
	_layout_bail()

func _layout_bail() -> void:
	# Canvas-items expand keeps a large virtual viewport on small screens.
	var space:=get_viewport().get_visible_rect().size
	var pixels:=get_window().size
	var ratio:=clampf(minf(float(pixels.x)/maxf(1.0,space.x),float(pixels.y)/maxf(1.0,space.y)),.25,1.0)
	_bail_compact=ratio<.75 or space.x<1024
	if _bail_compact:
		# Below re-lock and camera guidance, above shop, depth and fight HUD.
		bail_control.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		bail_control.offset_left=-16-clampf(110/ratio,174,370)
		bail_control.offset_right=-16
		bail_control.offset_top=maxf(120,space.y*.12+62)
		bail_control.offset_bottom=bail_control.offset_top+clampf(48/ratio,76,180)
	else:
		bail_control.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		bail_control.offset_left=-108
		bail_control.offset_right=-36
		bail_control.offset_top=-160
		bail_control.offset_bottom=-88
	_refresh_bail()

## The reel's white symbol, always in sight: solid while it is locked and
## winds, see-through while it is unlocked and the line runs out. (An angler
## calls the part the bail.) Its key is on the first lesson's cue.
const REEL_UNLOCKED:=.5
func _refresh_bail() -> void:
	# 견지대에는 릴이 없다: 스피닝릴 아이콘도 내린다.
	_gy_bail_hidden=gv!=null and gv.active()
	bail_control.visible=screen=='play' and camp.hand>=0 and not _gy_bail_hidden and not (worms!=null and worms.wants_mouse())
	if not bail_control.visible: return
	bail_control.modulate.a=REEL_UNLOCKED if f.bail_open else 1.0
	var said:='릴 풀림, 누르면 잠가요' if f.bail_open else '릴 잠김, 누르면 풀어요'
	if bail_control.accessibility_name!=said: bail_control.accessibility_name=said

## The bail's click, thrown by hand or by the crank.
func _bail_clicked() -> void:
	_refresh_bail()
	if audible:
		latch_audio.stream=UNLOCK_CLICK if f.bail_open else LOCK_CLICK
		latch_audio.play()

func _toggle_bail() -> void:
	if screen!='play' or pointer.mode not in ['drag','locked'] or f.phase=='flight' or camp.hand<0: return
	# Keep the left contact owned until up; no pre-held tap/strike/wind
	# can carry over. A right-hand lift or a view drag can continue.
	_tap_to_strike=false
	_closed_tap=false
	f.toggle_bail()
	_bail_clicked()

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

func _begin_play_pointer(capture_click: bool) -> void:
	pointer.begin(capture_click)
	_show_pointer_help(capture_click and pointer.mode=='drag')

func _show_pointer_help(capture_unavailable: bool = false) -> void:
	_pointer_help_until=Time.get_ticks_msec()+4500
	pointer_help.reset_size.call_deferred()
	if pointer.mode=='pending':
		pointer_help.text='마우스를 고정하는 중…'
	elif capture_unavailable:
		pointer_help.text='고정되지 않았어요. 끌어서 시점을 바꾸세요.'
	else:
		# The first lesson's cue says how to cast; one help at a time.
		pointer_help.text='' if needs_lesson() else '끌어서 시점 이동 / 릴을 풀고 가만히 눌렀다 떼면 던지기'
	_refresh_pointer_ui()

func _refresh_pointer_ui() -> void:
	pointer_help.visible=screen=='play' and pointer_help.text!='' and (pointer.mode=='pending' or (
		pointer.mode=='drag' and f.phase=='idle' and Time.get_ticks_msec()<_pointer_help_until))

## True until the player has a first fish: none landed in this visit, none
## kept in the bag or tank, and none in the catch log, released ones included.
func needs_lesson() -> bool:
	if _landed_once: return false
	if not records.is_empty() or not ext_records.is_empty(): return false
	return f.catch_log==null or f.catch_log.species_count()==0

## The first lesson's cue for this moment (FirstLesson), or [] for none.
func lesson_cue() -> Array:
	if screen!='play' or not needs_lesson() or f.in_hand() or _gyeonji_blocks(): return []
	if f.phase=='land':
		if not f.in_reach: return [['W','A','S','D'],'물가로 다가가기']
		if f.gap>f.WITHIN or not f._within_hand(f.needs_net()): return [['icon:mouse_left'],'당겨 오기']
		return [['Space'],'잠잠할 때 뜰채'] if f.needs_net() else [['icon:mouse_right'],'누르고 있어 들어 올리기']
	if f.phase=='idle' and camp.hand<0: return [['1','2','3'],'낚싯대 들기']
	# Too far back for a cast.
	if f.phase=='idle' and w.shore(p.position.x,p.position.z)>6: return [['R'],'물가로 돌아가기']
	return FirstLesson.cue(f.phase,f.bail_open,_pointer_touch,f.casts_lure(),not f.weighed() and f.story!=null and f.story.style==f.FloatBite.LIFT,strike_words(),f._manual_wind,f.weighed(),f.slack_bite())

func _refresh_lesson() -> void:
	lesson.say(lesson_cue())

## What keycaps the helm shows now, as rows: each row a list of key groups
## and, where a key needs one short word, the word itself. Nothing at other
## places, and nothing that reads as a paragraph.
func _helm_key_spec() -> Array:
	if screen!='play': return []
	# 견지대: 기존 키 안내 줄에 마우스 키 이름만 보인다.
	if _gyeonji_blocks():
		return gv.hint_keys()
	if worms!=null and f.phase=='idle':
		var worm_keys: Array = worms.key_spec(p.global_position)
		if not worm_keys.is_empty(): return worm_keys
	if w==null or not w.has_method('helm_step'): return []
	if _helm_up:
		var keys: Array = [['W','S'],['A','D'],['E']]
		if _helm_lines_blocked(): return [keys, [['Q'],'채비 거두기']]
		return [keys]
	if f.phase in ['charge','flight','retrieve','fight','land'] or f.held: return []
	if not w.helm_ladder_near(p.global_position): return []
	return [[['E']]]

func _show_helm_keys() -> void:
	if helm_keys==null: return
	var spec: Array = _helm_key_spec()
	if spec.is_empty():
		if helm_keys.visible: helm_keys.hide()
		_helm_keys_said=[]
		return
	if spec != _helm_keys_said:
		_helm_keys_said=spec
		for old in helm_keys.get_children():
			helm_keys.remove_child(old)
			old.queue_free()
		var col:=VBoxContainer.new()
		col.mouse_filter=Control.MOUSE_FILTER_IGNORE
		col.add_theme_constant_override('separation',7)
		helm_keys.add_child(col)
		for line: Array in spec:
			var row:=HBoxContainer.new()
			row.mouse_filter=Control.MOUSE_FILTER_IGNORE
			row.add_theme_constant_override('separation',14)
			for item in line:
				if item is String:
					var word:=Kit.words(Label.new(),17)
					word.add_theme_font_override('font',preload('res://Gowun.ttf'))
					word.text=item
					word.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
					row.add_child(word)
				else:
					row.add_child(KeyGuide.caps(item,17,26))
			col.add_child(row)
	helm_keys.visible=true
	helm_keys.size=helm_keys.get_combined_minimum_size()
	var vp:=get_viewport().get_visible_rect().size
	helm_keys.position=Vector2((vp.x-helm_keys.size.x)*.5,vp.y*.812-helm_keys.size.y*.5).round()

## How this pointer strikes: a free one also drags the view, so it strikes as it
## lets go.
func strike_words() -> String:
	if _tap_to_strike and pointer.down and not pointer.dragging: return '떼면 챔질'
	return '톡 눌러 챔질' if pointer.mode!='locked' or _pointer_touch else '챔질'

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

## E at the foot of the upper helm's ladder climbs up; at the helm it climbs
## down to the foot of the ladder again. No words say so.
func _helm_toggle() -> bool:
	if not w.has_method('helm_step'): return false
	if _helm_up: return leave_helm()
	if f.phase in ['charge','flight','retrieve','fight','land'] or f.held: return false
	if not w.helm_ladder_near(p.global_position): return false
	if camp.seated(): camp.stand_up()
	_helm_up=true
	p.clear_walk_recovery()
	p.velocity=Vector3.ZERO
	p.position=w.helm_stand_at()
	p.rotation.y=w.helm.yaw
	p.eye.rotation.x=-.08
	p.eye_height=w.helm_eye_height()
	p.eye.position.y=p.eye_height
	p.reset_physics_interpolation()
	return true

## Down from the upper helm to the foot of her ladder on deck again. A rod
## taken from the stern holder brings the angler down here too (Camp._take).
func leave_helm() -> bool:
	if not _helm_up: return false
	_helm_up=false
	p.position=w.helm_ladder_at()
	p.velocity=Vector3.ZERO
	p.eye_height=p.EYE_HEIGHT
	p.clear_walk_recovery()
	p.reset_physics_interpolation()
	return true

## True while a line is out that the boat may not pull away with: a rig once
## it has left the rod's tip (in the hand or laid), and every laid rod but a
## trolling one. Such a line is gathered first; the throttle does not answer.
func _helm_lines_blocked() -> bool:
	if f.phase in ['charge','flight','wait','bite','retrieve','fight','land']: return true
	for slot in camp.SLOTS:
		if camp.laid(slot) and not _trolling_slot(slot): return true
	return false

## A lure riding on its stern holder is the one line the boat can pull (Troll).
func _trolling_slot(slot: int) -> bool:
	return camp.trolls[slot] != null

## The boat drove a step: the sea shifted past her by `move` (sea metres),
## and the deck turned `turn` rad about her centre. Angler, stance, lay and
## the float of any cast out turn or shift with her.
func _carry_boat(turn: float, move: Vector2) -> void:
	if turn != 0.0: p.carried(turn)
	f.carried(turn,move)
	camp.carried(turn,move)
	if move!=Vector2.ZERO and ring_time<3.0 and ring_at!=Vector3.ZERO:
		ring_at+=Vector3(-move.x,0.0,-move.y)

func _leave_aquarium() -> void:
	if screen!='tank':
		return
	_leave_visit()

## Back to where the shop or the aquarium was entered from: the water, or the
## menu it was picked on. The key or click that leaves is not a fishing one.
func _leave_visit() -> void:
	if _visit_from in ['intro','pause']: menu(_visit_from)
	else: menu('play',true)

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

# The shop's read-only selection must follow the same intent as casting.
func _uses_ordinary_bait() -> bool:
	return not (_protected_tackle_requested or _shop_owner.is_valid())

func _resolve_accepted_cast() -> Dictionary:
	# Ordinary play keeps the free B/N bait choice. A requested protected
	# profile never falls back to it: a stale shrimp choice must not leak in.
	var fallback := {'may_cast':true,'loadout':ShopCatalog.free_loadout(),
		'free_bait':_uses_ordinary_bait()}
	if not _shop_ready():
		return fallback
	var token := _shop_wallet.issue_cast_token()
	return fallback if token.is_empty() else _shop_wallet.authorize_accepted_cast(token)

func _show_current_tackle() -> void:
	var loadout := ShopCatalog.free_loadout()
	var hint_text := '관리소에서 장비 변경' if _shop_ready_or_new() else '이 창에서는 무료 장비를 써요'
	if not _protected_tackle_requested:
		loadout=ShopCatalog.loadout(f.chosen_bait(),ShopCatalog.STARTER_LINE)
		hint_text='B로 무료 미끼 변경'
	elif _shop_ready():
		loadout=_shop_wallet.snapshot().effective_loadout
	var bait: String = f.Baits.WORDS[loadout.bait]+' 미끼'
	var line: String = '강화 낚싯줄' if loadout.line==ShopCatalog.REINFORCED_LINE else '기본 낚싯줄'
	notify('%s  %s. %s' % [bait,line,hint_text])

func _can_open_shop() -> bool:
	if screen!='play' or f.phase!='idle' or f.held or pointer.down or _aquarium_walk_guard:
		return false
	if not w.has_shop(): return false
	# On the step, before the lodge's shut door and facing it.
	var at: Vector3 = p.global_position
	var door: Vector3 = w.DOOR
	if at.x<door.x-1.9 or at.x>door.x or absf(at.z-door.z)>1.25 or at.y>1.1 or not p.is_on_floor():
		return false
	var to_door: Vector3 = Vector3(door.x+.4,p.eye.global_position.y,door.z)-p.eye.global_position
	var facing: Vector3 = -p.eye.global_basis.z
	return Vector2(facing.x,facing.z).normalized().dot(Vector2(to_door.x,to_door.z).normalized()) >= .6

func _open_shop() -> void:
	# Both the prompt Control and E go through the live world gate.
	if _can_open_shop():
		if not _shop_recovery_due and _shop_recovery.is_empty():
			var was_blocked := _shop_recovery_blocked or (_shop_can_write and not _shop_ready())
			_apply_shop_admission(_shop_admission.inspect())
			if was_blocked and _shop_can_write: _schedule_shop_recovery()
		var display_bait := ""
		if _uses_ordinary_bait():
			display_bait=f.chosen_bait()
		station_shop.set_legacy_bait_display(display_bait)
		if f.purse!=null:
			station_shop.set_purse(f.purse,f.hook_size,f.catalog,fish_portraits,f.rust_enabled and f.RustTug.rated_available())
			# Requests done before there was a purse, or while it could not be saved.
			var owed: int=0 if f.catch_log==null else f.purse.pay_requests(Requests.done_ids(f.catch_log,f.catalog))
			if owed>0: station_shop.shelf.say('끝낸 의뢰의 몫 +'+Purse.won(owed))
		menu('shop')

## What the lodge's page shows beside its goods (StationShop.TABS): rows of
## {title, text, done}. Everything is read from what the game already knows.
func _station_page(tab: StringName) -> Array:
	var rows: Array = []
	match tab:
		&"today":
			rows.append({'title':'지금','text':conditions_text()})
			if map_id==HomeWater.PLACE:
				_turn_home()
				rows.append_array(home.page())
			var heard: PackedStringArray=w.heard(clock.period(),weather.current)
			if not heard.is_empty(): rows.append({'title':'물가에서 들리는 소리','text':', '.join(heard)})
			if f.Schools.stations_at(map_id):
				rows.append({'title':'오늘 본 물고기','text':_seen_today(['uncommon'])})
				rows.append({'title':'새벽·저녁에 본 것','text':_seen_today(['rare'])})
			var bait: String=f.chosen_bait()
			var odds: Array=f.odds_now(bait)
			rows.append({'title':'지금 이 미끼로','text':str(f.Baits.WORDS.get(bait,bait))})
			var total := 0.0
			var ranked: Array = []
			for i in odds.size():
				total+=float(odds[i])
				if odds[i]>0: ranked.append([float(odds[i]),i])
			ranked.sort_custom(func(a,b): return a[0]>b[0] or (a[0]==b[0] and a[1]<b[1]))
			for entry in ranked.slice(0,5):
				var share: float=entry[0]/maxf(total,.001)
				rows.append({'title':str(f.catalog[entry[1]].name),'text':'지금 가장 잘 물어요' if entry==ranked[0] else ('자주 물어요' if share>=.12 else '가끔 물어요')})
			# How this place is fished and where; the others tell theirs on their cards (MapPicker).
			rows.append_array(f.Styles.rows(map_id,clock.period(),tide_here()))
		&"requests":
			if f.catch_log==null: rows.append({'title':'의뢰','text':LOG_UNAVAILABLE})
			else:
				for request in Requests.LIST:
					var done: bool=Requests.done(f.catch_log,f.catalog,request)
					var text := '완료' if done else Requests.hint(f.catalog,request)
					var counted: bool=int(request.get('count',0))>1
					if counted and not done: text='%d/%d마리' % [Requests.so_far(f.catch_log,request),int(request.count)]
					if request.has('kinds') and not done:
						text='%d/%d종' % [mini(f.catch_log.species().size(),int(request.kinds)),int(request.kinds)]
					if not done and not counted and not request.has('kinds') and not request.has('home') and text!='': text='잘 무는 곳: '+text
					rows.append({'title':Requests.title(f.catalog,request),'text':text,'done':done})
					if f.purse!=null: rows[-1].pay='' if done else '+'+Purse.won(Purse.REQUESTS[request.id])
		&"records":
			if f.catch_log==null: rows.append({'title':'조과 일지','text':LOG_UNAVAILABLE})
			else:
				rows.append({'title':'지금까지','text':'%d종, 총 %d마리' % [f.catch_log.species().size(),f.catch_log.count()]})
				for id in _log_fish().slice(0,4):
					var row := CatchLog.catalog_row(f.catalog,str(id))
					var best: Dictionary=f.catch_log.best(str(id))
					if row>=0 and not best.is_empty(): rows.append({'title':str(f.catalog[row].name),'text':'가장 큰 기록 %.1fcm' % float(best.cm)})
	return rows

## What the keeper has seen today: by name what the angler has caught before,
## the rest only as so many fish they do not know yet.
func _seen_today(rarities: Array) -> String:
	var said:=PackedStringArray()
	var strange:=0
	for row in f.schools.today(rarities):
		if f.catch_log!=null and not (f.catch_log.best(str(f.catalog[row].species_id)) as Dictionary).is_empty(): said.append(str(f.catalog[row].name))
		else: strange+=1
	if strange>0: said.append('처음 보는 물고기 %d종' % strange)
	return ', '.join(said) if not said.is_empty() else '오늘은 못 봤대요'

## The page's own doors to the screens the keys open.
func _go_from_station(target: StringName) -> void:
	if screen!='shop': return
	match target:
		&"book": menu('book')
		&"log": open_log()
		&"tank": menu('tank')
		&"travel": _open_travel_picker()

func _leave_shop() -> void:
	if screen!='shop':
		return
	_leave_visit()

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
	aquarium.clear_input()

func _route_aquarium_input(e: InputEvent) -> void:
	if aquarium.route_input(e):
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
	notify('날씨: %s  Shift+K 맑음' % label_text)
	return true

func _input(e):
	# No new game or UI actions between the close request and tree teardown.
	if leaving:
		get_viewport().set_input_as_handled()
		return
	if not _resume_at.is_empty(): return
	# Own release even across menus and focus/pointer routes. No key echo
	# or duplicate down may start a second hold on the same contact.
	var fresh_q:=false
	if e is InputEventKey and e.physical_keycode==KEY_Q:
		if not e.pressed or e.is_canceled():
			_line_cut_q_down=false
			_clear_line_cut()
		elif not e.echo and not _line_cut_q_down:
			_line_cut_q_down=true
			fresh_q=true
	if screen=='tank':
		_route_aquarium_input(e)
		return
	if screen=='map': return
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
		if chrome.route_play(e):
			get_viewport().set_input_as_handled()
			return
		if _sign_prompt_tapped(e):
			_open_travel_picker()
			get_viewport().set_input_as_handled()
			return
		if worms!=null and e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and worms.wants_mouse():
			worms.mouse_button(e.pressed)
			get_viewport().set_input_as_handled()
			return
	if screen=='book':
		if fish_book.handle_input(e):
			get_viewport().set_input_as_handled()
		return # The pointer goes to the book's own buttons.
	if screen=='gear':
		if tackle_bench.handle_input(e): get_viewport().set_input_as_handled()
		return
	if screen=='bag':
		if bag_page.handle_input(e): get_viewport().set_input_as_handled()
		return
	if screen=='market':
		if market_page.handle_input(e): get_viewport().set_input_as_handled()
		return
	if chrome.settings_open:
		if e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_F1:
			_toggle_keys()
			get_viewport().set_input_as_handled()
			return
		if chrome.settings.handle_input(e): get_viewport().set_input_as_handled()
		return
	if e is InputEventScreenTouch and e.pressed:
		_pointer_touch=true
	elif e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
		_pointer_touch=e.device==InputEvent.DEVICE_ID_EMULATION
	elif e is InputEventMouseMotion and e.device!=InputEvent.DEVICE_ID_EMULATION:
		_pointer_touch=false
	if screen in ['lift','release','result','haul']:
		if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode==KEY_M: toggle_sound()
		if screen=='result': card.handle(e)
		elif screen=='haul': haul.handle(e)
		return
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode==KEY_ESCAPE:
			_step_back()
			return
		if e.keycode==KEY_F1 and screen in ['play','intro','pause']:
			_toggle_keys()
			return
		if e.physical_keycode==KEY_M and screen in ['intro','pause'] and not chrome.settings_open:
			toggle_sound()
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
			elif screen=='log' and e.keycode in [KEY_UP,KEY_DOWN]: log_panel.slide(1 if e.keycode==KEY_DOWN else -1)
			return
		match e.physical_keycode:
			KEY_M:
				toggle_sound()
			KEY_F: press_slot(4)
			KEY_SPACE: f.use_net(p,w)
			KEY_BRACKETLEFT,KEY_BRACKETRIGHT:
				if not (e.ctrl_pressed or e.alt_pressed or e.meta_pressed):
					f.adjust_wind(1 if e.physical_keycode==KEY_BRACKETRIGHT else -1)
			KEY_U:
				if not (e.ctrl_pressed or e.alt_pressed or e.meta_pressed): open_gear()
			KEY_X: camp.refit()
			KEY_H:
				if f.phase=='idle':
					f.beginner=not f.beginner
					notify('자동 장력 보조' if f.beginner else '수동 장력 조절')
			KEY_1,KEY_2,KEY_3,KEY_4,KEY_5:
				if not (e.ctrl_pressed or e.alt_pressed or e.meta_pressed): press_slot(e.physical_keycode-KEY_1)
			KEY_B,KEY_N:
				if not (e.ctrl_pressed or e.alt_pressed or e.meta_pressed):
					# 견지대를 쥐고 있으면 미끼는 구더기 하나뿐이라, 미끼 키가 곧
					# 구더기를 갈아 깻묵 한 줌을 던지는 동작이 된다. 새 화면은 없다.
					if gv!=null and gv.active():
						gv.rebait()
					else:
						open_gear(&"bait")
			KEY_Q:
				if f.phase in ['fight','land'] and not _gyeonji_blocks():
					# Short Q does nothing, not even reset the held mouse/rod.
					if fresh_q and not e.is_canceled() and not (e.ctrl_pressed or e.alt_pressed or e.meta_pressed) \
						and _line_cut_eligible() and Input.is_physical_key_pressed(KEY_Q):
						_line_cut_from_us=Time.get_ticks_usec()
					get_viewport().set_input_as_handled()
					return
				_reset_hand()
				if gv!=null and gv.active():
					gv.reel_up()
				elif camp.hand<0: camp.gather()
				elif f.on_the_hook():
					# Winding in finds the fish that is on it.
					f.taken_up=1.0
					f.click(true,p,w)
					f.click(false,p,w)
				elif f.phase in ['wait','bite','retrieve'] and f.spin==null: f.reel_up()
				elif f.phase!='retrieve': f.cancel()
			KEY_I: menu('bag')
			KEY_J: menu('book')
			KEY_O: open_log()
			KEY_T: menu('tank')
			KEY_R:
				_reset_hand()
				if f.phase in ['wait','retrieve']: f.keep_bait()
				f.cancel()
				camp.stand_up()
				_helm_up=false
				p.eye_height=p.EYE_HEIGHT
				_stand(w.reset_point())
			KEY_G:
				# For development, as K is: the weather is a bite condition.
				if OS.is_debug_build(): w.sun.shadow_enabled=not w.sun.shadow_enabled
			KEY_K:
				if OS.is_debug_build() and _try_sanbit_weather(e):
					get_viewport().set_input_as_handled()
				return
			KEY_E:
				if _near_travel_sign(): _open_travel_picker()
				elif _helm_toggle(): pass
				elif yoyo!=null and f.phase=='idle' and yoyo.interact(p.global_position): pass
				elif worms!=null and f.phase=='idle' and worms.interact(p.global_position): pass
				elif market_page.offered(): menu('market')
				elif f.phase=='idle' and not f.held and w.has_method('place_e'): w.place_e(p)
	if e is InputEventMouseButton:
		if screen!='play':
			if screen=='log': return # Its own close button takes the click, as on the other pages.
			# The place picker's own buttons and side cards take their clicks, and
			# with the cards up only the chosen one starts there.
			if picker.visible and not picker.starts_at(e.position): return
			if chrome.takes_click(e.position): return
			if e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
				start_from_title(e.device!=InputEvent.DEVICE_ID_EMULATION)
			return # The entry down/up isn't a fishing gesture.
		if e.is_canceled():
			_reset_hand()
			return
		if e.button_index==MOUSE_BUTTON_LEFT:
			if _gyeonji_blocks():
				if e.pressed:
					if pointer.press(e.device,e.position): gv.press(true)
				else:
					var released_gy:=pointer.release(e.device,e.position)
					if released_gy!=FishingPointer.Release.IGNORE: gv.press(false)
				return
			if e.pressed:
				if pointer.press(e.device,e.position):
					if _helm_up:
						# At the helm the hands are on the wheel: only the look.
						_tap_to_strike=false
						_closed_tap=false
					else:
						# An unlocked look drag must not set the hook on its down event.
						_still_crank=0.0
						_tap_to_strike=pointer.uses_drag and f.spin==null and f.phase in ['flight','wait','bite']
						# A closed-bail look drag is not a rejected cast. Wait for a tap.
						_closed_tap=pointer.uses_drag and f.phase=='idle' and not f.bail_open
						if f.phase=='idle': f.power_cast=e.shift_pressed
						if camp.hand<0:
							_closed_tap=false
							_bare_handed()
						elif not _tap_to_strike and not _closed_tap: f.click(true,p,w)
			else:
				var released=pointer.release(e.device,e.position)
				if not _helm_up:
					match released:
						FishingPointer.Release.FISH:
							if camp.hand<0: pass
							elif _closed_tap and f.phase=='idle' and not f.bail_open: notify(f.OPEN_BAIL_HINT)
							if _tap_to_strike and f.phase in ['flight','wait','bite']: f.click(true,p,w)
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
			# Right button: a closer look at the float, and the rod lifted in a fight.
			_right_down=e.pressed
			if _gyeonji_blocks():
				gv.set_lift(e.pressed)
			elif not _helm_up:
				# Held while the float is out, it is looked at closer.
				p.zoom=e.pressed and (f.phase=='idle' or (f.phase in ['wait','bite'] and f.spin==null))
				f.pull(e.pressed,p,w)
			else: p.zoom=false
	if e is InputEventMouseMotion and screen=='play':
		if worms!=null and worms.mouse_motion(e.relative):
			return
		var delta=pointer.motion(e.device,e.position,e.relative)
		if pointer.dragging:
			if f.held and f.phase=='retrieve': f.click(false,p,w,false,false)
			f.held=false
			if f.phase=='charge': f.cancel()
		_turn_view(delta)

func _notification(what):
	if what==NOTIFICATION_WM_CLOSE_REQUEST:
		leave()
		return
	if leaving: return
	if what==NOTIFICATION_PAUSED: _clear_line_cut()
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		_clear_line_cut()
		if screen=='play': menu('pause')
		elif screen in ['tank','shop']:
			_clear_aquarium_focus()
		if audible:
			set_audio(false)
			_hushed=true
	elif what in [NOTIFICATION_APPLICATION_FOCUS_IN,NOTIFICATION_WM_WINDOW_FOCUS_IN] and _hushed:
		set_audio(true)

# The stores are synchronous: finish the same saves that used to run only
# during tree teardown, while the angler and equipment still exist.
var _exit_saved:=false
var _auto_accept_quit_before:=true
var _owns_quit_policy:=false
func _save_before_exit() -> void:
	if _exit_saved: return
	# Guard even failed writes: an orderly close should not repeat the whole
	# sequence during _exit_tree, nor on a second WM/menu close notification.
	_exit_saved=true
	if persist_position and _played and is_instance_valid(p) and not _save_position(false):
		push_warning('Exit save: fishing position was not written')
	if yoyo_log!=null:
		# keep() is void and only writes when a hung reel has elapsed time.
		var due:bool=not yoyo_log.hung.is_empty() and yoyo_log.clock>yoyo_log._kept
		var wanted:float=yoyo_log.clock
		yoyo_log.keep()
		if due and not yoyo_log.path.is_empty() and (yoyo_log.reread or YoyoLog._read(yoyo_log.path).get('clock',-1.0)!=wanted):
			push_warning('Exit save: yoyo clock was not written')
	if is_instance_valid(f):
		# save_wear may already have flushed; the following call is then a
		# no-op, or the existing final retry if that first write failed.
		f.save_wear()
		if not f.equipment.flush(): push_warning('Exit save: tackle wear was not written')
		if f.purse!=null and not f.purse.flush(true): push_warning('Exit save: purse was not written')
		if not home.flush(true): push_warning('Exit save: home water was not written')
		if not odd_book.flush(true): push_warning('Exit save: bycatch book was not written')

func _exit_tree():
	# Safety net for an externally removed scene or a direct tree quit.
	_save_before_exit()
	_drop_ahead()
	if not _script_card.shutdown():
		# An external forced scene/tree teardown has no guaranteed future
		# frames. Do not attempt a potentially deadlocking join while alive.
		push_error('Script card reader still active during external teardown; use leave() to drain')
	pointer.stop()
	if _owns_quit_policy:
		get_tree().auto_accept_quit=_auto_accept_quit_before
		_owns_quit_policy=false

# In unlocked-look mode a stationary hold is a crank. A drag remains a look;
# a tap still sets the hook when a fish bites.
func _stationary_crank(dt:float)->void:
	if not (_tap_to_strike and pointer.down and not pointer.dragging and f.phase=='wait'): return
	_still_crank+=dt
	if _still_crank>=f.LATCH_S:
		_tap_to_strike=false
		f.click(true,p,w)

func _physics_process(dt):
	if leaving: return
	if not _resume_at.is_empty():
		_restore_position()
		_resume_at.clear()
	if screen!='play' or not _poll_pointer(): return
	_stationary_crank(dt)
	if _aquarium_walk_guard and not _aquarium_movement_held():
		_aquarium_walk_guard=false
	if camp.seated() and f.phase not in ['charge','flight','fight'] and not p.wait_for_keys and _wants_to_walk(): camp.stand_up()
	# Bent over the hoe, the first walking key stands the angler up and leaves
	# the work at once so the step is not delayed.
	if worms!=null and p.get('work_eye')!=null and float(p.work_eye)>0.001 and _wants_to_walk():
		worms.stand_for_walk()
	if not _aquarium_walk_guard:
		# On the open sea the helm drives the boat: W/S the lever, A/D the
		# rudder while the angler is up there; the deck and the angler turn
		# with her and the sea shifts past.
		if w.has_method('helm_step'):
			var blocked:=_helm_lines_blocked()
			var thr:=0.0
			var steered:=0.0
			if _helm_up and not blocked:
				thr=float(Input.is_physical_key_pressed(KEY_W))-float(Input.is_physical_key_pressed(KEY_S))
				steered=float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A))
			if blocked and absf(w.helm.throttle)>0.0:
				w.helm.throttle=move_toward(w.helm.throttle,0.0,dt*w.helm.LEVER_SPEED)
			var drove:Dictionary=w.helm_step(dt,thr,steered)
			var turn:float=float(drove.get('turn',0.0))
			var move:Vector2=drove.get('move',Vector2.ZERO)
			if turn!=0.0 or move!=Vector2.ZERO: _carry_boat(turn,move)
		if _helm_up: p.position=w.helm_stand_at()
		# Once the line is out, step within reach of where the cast was made.
		var gy_locked: bool = gv!=null and gv.line_out()
		var stance = null if _helm_up else (gv.stance_point() if gy_locked else (f.stance if f.phase in ['wait','bite','retrieve','fight','land'] else null))
		# A fish at the edge may still be several steps away. Creep along
		# supported ground with the rod out; never jump or walk off a pier.
		if f.phase=='land' and not gy_locked and not _helm_up: stance=p.global_position
		p.step(dt,f.phase=='idle' and not _helm_up and not gy_locked,stance, f.phase=='land' and not gy_locked and not _helm_up)
	var last=f.phase
	f.ground.tick(dt)
	chum_drift.tick(dt)
	f.tick(dt,p,gear.tip.global_position,w)
	# The fight keeps running under the held key. Natural break/catch wins
	# if it happened this tick; a transition from fight to land may keep
	# the hold only until the same fish is actually secured.
	_line_cut_tick()
	if gv!=null: gv.step_tick(dt)
	# 지금 붙잡고 있지 않은 자리들의 신선도도 게임 시간으로 회복한다.
	var gy_key: String = gv.session.site_key_now() if gv!=null and gv.active() and gv.session!=null else ""
	Gyeonji.recover_sites(dt, gy_key)
	var gy_hidden: bool = gv!=null and gv.active()
	if gy_hidden!=_gy_bail_hidden:
		_gy_bail_hidden=gy_hidden
		_refresh_bail()
	if f.rig==Gyeonji.RIG and not _rig_allowed(Gyeonji.RIG) and (gv==null or not gv.line_out()): f.restore_rig_before_gyeonji()
	# While a fish turns for the drowned trees, the tree shakes and the water
	# moves against it; when the window ends the map restores the trunk.
	if w.has_method('cover_cue'):
		var covering:bool=f.phase=='fight' and f.cover != null and f.cover.active
		if covering or _cover_cue_on:
			w.cover_cue(f.target,1.0 if covering else 0.0,dt)
			_cover_cue_on=covering
	elif _cover_cue_on:
		_cover_cue_on=false
	# Wading, the legs push a wake before them.
	if p.position.y<-.04: w.pass_water(&'legs',p.position,0.0,.08,dt)
	if w.has_method('tread'): w.tread(p.position,Vector2(p.velocity.x,p.velocity.z).length(),dt,p.low,f.phase in ['wait','bite','retrieve','fight','land'])
	if screen!='play': return
	var sanbit := _sanbit_weather_world()
	if sanbit!=null:
		if get_tree().paused or not p.eye.current or tank_cam.current or pointer.mode not in ['locked','drag']:
			sanbit.pause_sanbit_weather()
		else:
			var weather_epoch := sanbit.sanbit_weather_play_epoch()
			sanbit.advance_sanbit_weather(dt,weather_epoch)
	if f.phase=='idle' and f.purse!=null: _mind_purse()
	if f.phase=='idle':
		home.flush()
		odd_book.flush()
	ring_time+=dt
	# Where a hooked fish draws the line about, the water is never still.
	if f.phase in ['fight','land'] and last==f.phase and ring_time>(.55 if f.phase=='fight' else 1.1) and not (f.phase=='fight' and f.tug!=null):
		ring_at=f.bob
		ring_time=0.0
		w.touch_water(f.bob,.03)
	if last=='flight' and f.phase=='wait': field_pins.note_cast(w,f.bob)
	_field_tick-=dt
	if _field_tick<=0.0:
		_field_tick=.5
		field_pins.replace(field_pins.gather(w,camp))
	if (last=='flight' and f.phase=='wait') or (last=='wait' and f.phase=='bite' and not f.weighed()) or (last=='fight' and f.phase=='idle'):
		ring_at=f.bob
		ring_time=0.0
		var contact := Vector3(f.bob.x, w.swell_at(f.bob.x, f.bob.z), f.bob.z)
		if w.scanned:
			w.water.material_override.set_shader_parameter('bite_ring', last == 'wait')
		# Photoreal: a little water thrown up where the float lands or is taken.
		if last!='fight': _throw_water(contact,last)
		else: w.touch_water(contact,.06)
		if audible:
			splash.position=contact
			splash.volume_db=-15 if last=='wait' else -6
			splash.pitch_scale=randf_range(1.05,1.3)
			if last=='flight' and _small_float(): splash.volume_db=-15
			elif last=='flight' and f.weighed():
				splash.volume_db=-3
				splash.pitch_scale=randf_range(.78,.92)
			# A take that throws no water is not heard either.
			if last!='wait' or f.story==null or f.story.splash()>0.0: splash.play()
	if f.spin!=null and f.spin.splash>0.0 and f.phase=='wait': _lure_breaks(f.spin.splash)
	if f.phase in ['wait','bite','retrieve'] and last==f.phase and (f.phase=='retrieve' or not f.weighed()): w.pass_water(&'rig',f.bob,f.bob.y,.05,dt)
	_tackle_sounds(last)
	_tend_ground_cue(dt)
	_tend_schools(dt)
	_tend_door_chime(dt)
	w.water.material_override.set_shader_parameter('ring',Vector3(ring_at.x,ring_at.z,ring_time))
	w.set('rise_share',Feeding.rise_share(map_id,clock.period()))
	w.hear(clock.period(),weather.current,gear.tip.global_position if f.phase in ['idle','wait','bite'] and not f.held else Vector3.INF)
	if audible:
		var land=smoothstep(-1.0,8.0,w.shore(p.position.x,p.position.z))
		var room=10 if w.indoor(p.position) else 0
		var bias:=sound_bias()
		shore_audio.volume_db=lerpf(shore_audio.volume_db,_ambience.shore+bias.shore-16*land-room,dt*2)
		wind.volume_db=lerpf(wind.volume_db,_ambience.wind+bias.wind+7*land-room+w.gust_db(p.position),dt*2)
		audio.volume_db=lerpf(audio.volume_db,_ambience.birds+bias.birds+6*land-room,dt*2)
	if f.phase in ['fight','land']: p.zoom=false
	p.zoom_on=f.bob if f.phase in ['wait','bite'] and RigShape.told_apart(f._spot_place) and RigShape.kind(f._cast_rig,f._spot_place)==RigShape.FLOAT else Vector3.INF
	# The dot is there to aim a cast by, and only while one is being aimed.
	dot.modulate.a=1.0 if f.phase=='charge' else 0.0
	gear.light_up(chemlight())
	camp.show_hands(dt)
	if gv==null or not gv.active(): gear.update_gear(f, dt)
	camp.tick(dt)
	camp.show_waiting(dt)
	if yoyo!=null: yoyo.tick(dt)
	if worms!=null: worms.tick(dt)
	landing.follow(dt)
	# The tug model may make a small, water-validated mouth/stone
	# correction. Use that accepted center for its periodic ring too.
	if f.phase=='fight' and last==f.phase and f.tug!=null and ring_time>.55 \
		and is_instance_valid(landing.specimen) and landing.specimen.visible \
		and (f._tug_visual.has_surface or f.tug.result=='landed'):
		ring_at=f.bob
		ring_time=0.0
		w.touch_water(f.bob,.03)
		w.water.material_override.set_shader_parameter('ring',Vector3(ring_at.x,ring_at.z,ring_time))
	haul.follow(dt)
	if w.blocks!=null: w.blocks.near(p.position)
	expire-=dt
	_tick_conditions(dt)
	_next_later_notice()
func _wants_to_walk() -> bool:
	for key in [KEY_W,KEY_A,KEY_S,KEY_D]:
		if Input.is_physical_key_pressed(key): return true
	return false

## Chummed water shows itself: a small splash and ring near one of the spots
## holding at least half strength, every 6-14 s. Its own dice, so the bite
## stream never moves, and rises are never touched.
func _tend_ground_cue(dt: float) -> void:
	if map_id not in Groundbait.PLACES: return
	_ground_cue -= dt
	if _ground_cue > 0.0: return
	var strong: Array = []
	for spot in f.ground.spots:
		if float(spot[1]) >= .5: strong.append(spot)
	if strong.is_empty(): return
	_ground_cue = _ground_rng.randf_range(6.0, 14.0)
	var p: Vector2 = strong[_ground_rng.randi() % strong.size()][0]
	var angle := _ground_rng.randf() * TAU
	var reach := sqrt(_ground_rng.randf()) * 1.5
	var at := Vector3(p.x + cos(angle) * reach, w.swell_at(p.x, p.y), p.y + sin(angle) * reach)
	w.splash_burst(at, .12, .15)

## A school shows itself now and then: top feeders dimple the surface, those
## below send up a string of small rings. Only within sight, and never more
## than where it is.
var _school_cue := 5.0
var _bubbles: Array = []
func _tend_schools(dt: float) -> void:
	if not f.Schools.stations_at(map_id):
		if f.Schools.enabled(map_id) and f.schools.smelt == null:
			_tend_mobile_schools(dt)
		return
	while not _bubbles.is_empty() and _bubbles[0][0] <= 0.0:
		var up: Vector2 = _bubbles.pop_front()[1]
		w.splash_burst(Vector3(up.x, w.swell_at(up.x, up.y), up.y), .035, .05)
	for bubble in _bubbles: bubble[0] -= dt
	_school_cue -= dt
	if _school_cue > 0.0: return
	_school_cue = _ground_rng.randf_range(3.0, 8.0) / (1.0 + (home.share() if map_id == HomeWater.PLACE else 0.0))
	var near: Array = []
	for i in f.schools.stations.size():
		if (f.schools.stations[i][0] as Vector2).distance_to(Vector2(p.position.x, p.position.z)) < 34.0: near.append(i)
	if near.is_empty(): return
	var i: int = near[_ground_rng.randi() % near.size()]
	var at: Vector2 = f.schools.stations[i][0] + Vector2.from_angle(_ground_rng.randf() * TAU) * _ground_rng.randf_range(0.0, 2.2)
	if w.height(at.x, at.y) > -.2: return
	match f.schools.shows(i, clock.period()):
		'surface':
			w.splash_burst(Vector3(at.x, w.swell_at(at.x, at.y), at.y), .10, .12)
		'bottom':
			for n in _ground_rng.randi_range(4, 9):
				_bubbles.append([_ground_rng.randf_range(.12, .4) * (n + 1), at + Vector2.from_angle(_ground_rng.randf() * TAU) * .16])
			_bubbles.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		_: w.splash_burst(Vector3(at.x, w.swell_at(at.x, at.y), at.y), .06, .08)

## The new maps use the same surface cue effects, but take the current school
## centre from the bite model, never a stationary grid point or a decorative fish.
## This timer and RNG are independent of both the legacy Sanbit and bite paths.
var _mobile_cue_rng := RandomNumberGenerator.new()
var _mobile_cue := 8.0
var _mobile_bubbles: Array = []
const QUIET_SCHOOL_PLACES := ["tidal_flat", "casimbu_riffle", "solgae_bend", "mist_valley"]

func _mobile_cue_interval() -> float:
	return _mobile_cue_rng.randf_range(9.0, 16.0) if map_id in QUIET_SCHOOL_PLACES else _mobile_cue_rng.randf_range(6.0, 11.0)

func _mobile_cue_at(at: Vector2) -> bool:
	return at.distance_to(Vector2(p.position.x, p.position.z)) < 34.0 and w.height(at.x, at.y) <= -f.Schools.SHALLOWEST and not w.cast_blocked(Vector3(at.x, 0, at.y))

func _mobile_cue_water(at: Vector2, force: float, share: float) -> void:
	w.splash_burst(Vector3(at.x, w.swell_at(at.x, at.y), at.y), force, share)

func _tend_mobile_schools(dt: float) -> void:
	var schools = f.schools
	var eye := Vector2(p.position.x, p.position.z)
	var period: String = clock.period()
	while not _mobile_bubbles.is_empty() and _mobile_bubbles[0][0] <= 0.0:
		var bubble: Array = _mobile_bubbles.pop_front()
		# A queued string belongs to its own school; it follows the live centre
		# until it surfaces, or is discarded if the water has dried or the player left.
		for rec: Dictionary in schools.schools_near(bubble[2].x, bubble[2].y, period, clock.minute, 9.0):
			if rec.id != bubble[1]: continue
			var up: Vector2 = rec.at + bubble[3]
			if _mobile_cue_at(up): _mobile_cue_water(up, .035, .05)
			break
	for bubble in _mobile_bubbles: bubble[0] -= dt
	_mobile_cue -= dt
	if _mobile_cue > 0.0: return
	_mobile_cue = _mobile_cue_interval()
	var near: Array = schools.schools_near(eye.x, eye.y, period, clock.minute, 34.0)
	near = near.filter(func(rec: Dictionary) -> bool: return rec.slot == 0 and _mobile_cue_at(rec.at))
	if near.is_empty(): return
	var chosen: Dictionary = near[_mobile_cue_rng.randi() % near.size()]
	var at: Vector2 = chosen.at
	match chosen.column:
		"surface":
			_mobile_cue_water(at, .10, .12)
		"bottom":
			for n in _mobile_cue_rng.randi_range(4, 7):
				var offset := Vector2.from_angle(_mobile_cue_rng.randf() * TAU) * .16
				_mobile_bubbles.append([_mobile_cue_rng.randf_range(.12, .4) * (n + 1), chosen.id, at, offset])
			_mobile_bubbles.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		_:
			_mobile_cue_water(at, .06, .08)


## The five things at hand: three rods, the stool and the torch.
func press_slot(slot:int) -> void:
	if screen!='play' or pointer.mode not in ['drag','locked']: return
	if slot<camp.SLOTS:
		# 견지대를 들고 있으면 먼저 온전히 거두고 이전 채비로 돌린 뒤 평소처럼 내려놓는다.
		if gv!=null and gv.active():
			gv.reel_up()
		_reset_hand()
		camp.press(slot)
	elif slot==camp.SLOTS:
		if worms!=null: worms.cancel_for_seat()
		camp.sit()
	else:
		p.torch.toggle()
		_play_tackle(TackleSounds.SWITCH)

func play_tackle(kind:StringName) -> void: _play_tackle(kind)

func _process(_dt):
	if leaving: return
	_script_card.poll()
	_tend_travel()
	if screen in ['intro','shop','pause'] and (_shop_recovery_due or not _shop_recovery.is_empty()) and Time.get_ticks_msec()>=_shop_next_replay_msec:
		_shop_next_replay_msec=Time.get_ticks_msec()+120
		_step_shop_recovery()
	if screen=='play':
		_refresh_pointer_ui()
		_refresh_bail()
		station_shop.set_offered(_can_open_shop())
	_refresh_lesson()
	_show_helm_keys()
	sign_prompt.visible=_near_travel_sign()
	if sign_prompt.visible:
		sign_prompt.text='여기를 눌러 다른 낚시터로 가기' if _pointer_touch else '[ E ]  다른 낚시터로 가기'
		var plate: Control=sign_prompt.get_node('Plate')
		plate.size=Vector2(sign_prompt.get_minimum_size().x+36.0,sign_prompt.size.y+8.0)
		plate.position=(sign_prompt.size-plate.size)*.5
	if screen!='play':
		ring_time+=_dt
		w.water.material_override.set_shader_parameter('ring',Vector3(ring_at.x,ring_at.z,ring_time))
	w.reflect_lake(p.eye)
	if map_id==HomeWater.PLACE: home_life.tick(_dt,w.life,home.fish.size(),home.share())

## The strike's swish. Angling.click() sets the hook from _input, so a
## physics step never sees the bite turn into a fight; the signal rings it.
func _on_struck(distance:float) -> void:
	# A new strike has a new fish, even if cancel/recast both took place
	# between physics steps. It cannot inherit an old Q hold.
	_clear_line_cut()
	spool.begin(distance)
	_play_tackle(TackleSounds.STRIKE)
	if f.phase=='retrieve': w.splash_burst(Vector3(f.bob.x,w.swell_at(f.bob.x,f.bob.z),f.bob.z),.12,.2)

## The splash is as hard as the float came down, or as the fish took it.
func _small_float() -> bool:
	return RigShape.told_apart(f._spot_place) and RigShape.kind(f._cast_rig,f._spot_place)==RigShape.FLOAT

func _throw_water(at: Vector3, last: String) -> void:
	var force: float=.16+.16*clampf(f.power,0.0,1.2) if last=='flight' else .18
	# A float no thicker than a finger drops in with next to nothing.
	if last=='flight' and _small_float(): force=.05
	if last=='wait' and f.story!=null: force=f.story.splash()
	# Taken off the top, a lure goes down in a boil.
	elif last=='wait' and f.spin!=null: force=lerpf(.42,.0,clampf(-f.spin.at.y/.6,0.0,1.0))
	if force>0.0: w.splash_burst(at,force,.3)
	else: w.touch_water(at,.05)

## A lure on the surface: a spit of water at each tap, a trail behind a fast one.
func _lure_breaks(how: float) -> void:
	var at:=Vector3(f.bob.x,w.swell_at(f.bob.x,f.bob.z),f.bob.z)
	w.splash_burst(at,.03+.15*how,.05+.27*how)
	if how<.5: return
	ring_at=f.bob
	ring_time=0.0
	if not audible: return
	splash.position=at
	splash.volume_db=-20
	splash.pitch_scale=randf_range(1.5,1.9)
	splash.play()

## The rod's and reel's sounds for a physics step whose line was in `last`
## before Angling ticked: a snap on a broken line, and during the fight a
## ratchet click as line comes in or a drag click as it goes.
func _tackle_sounds(last:String) -> void:
	var kind:=StringName()
	if last in ['fight','land'] and f.phase=='idle' and f.state.get('result') in ['line_break','leader_break','rod_break','spool_out']:
		kind=TackleSounds.SNAP
	elif last=='fight' and f.phase=='fight' or f.phase=='land':
		kind=spool.feed(float(f.state.get('distance',0.0)))
		_sing()
		if f.state.has('drag_clicks'):
			if f.state.drag_clicks>0: kind=TackleSounds.DRAG
			elif kind==TackleSounds.DRAG: kind=StringName()
	elif last=='flight' and f.phase=='wait' and f.spin!=null: spool.begin(p.position.distance_to(f.bob))
	elif f.phase=='retrieve':
		if last!='retrieve' or f.timer<=.02: spool.begin(p.position.distance_to(f.bob))
		elif f.timer<f.in_s: kind=spool.feed(p.position.distance_to(f.bob))
	elif last=='wait' and f.spin!=null: kind=spool.feed(p.position.distance_to(f.bob)) if f.spin.winding else StringName()
	if f.felt!=StringName():
		if f.felt==&'cast': _line_out()
		elif f.felt==&'net': w.splash_burst(f.bob,.22,.3)
		elif f.felt==&'slip': w.splash_burst(Vector3(f.bob.x,w.swell_at(f.bob.x,f.bob.z),f.bob.z),.16,.25)
		elif f.felt==&'knock':
			# The float being tried: a ring goes out from it, and nothing is heard.
			# A weight lies on the bed: nothing stirs above it.
			if not f.weighed():
				ring_at=f.bob
				ring_time=0.0
		else: kind=TackleSounds.TAP if f.felt==&'tap' else TackleSounds.TAKE
		f.felt=StringName()
	if f.tech.praised:
		f.tech.praised=false
		_play_tackle(TackleSounds.WELL)
	if kind==TackleSounds.REEL:
		tackle_news=kind
		if audible: reel_audio.wound(TackleSounds.REEL_STEP)
	else: _play_tackle(kind)

func _play_tackle(kind:StringName) -> void:
	if kind==StringName(): return
	tackle_news=kind
	# Nothing is wound on a line that has parted.
	if kind in [TackleSounds.SNAP,TackleSounds.CUT]: reel_audio.hush()
	var player:AudioStreamPlayer=spool_audio if kind in [TackleSounds.REEL,TackleSounds.DRAG] else well_audio if kind==TackleSounds.WELL else tackle_audio
	player.stream=SCISSORS if kind==TackleSounds.CUT else tackle_clip(kind)
	if player==spool_audio: player.volume_db=-14
	if audible:
		player.pitch_scale=randf_range(.93,1.07)
		if kind==TackleSounds.REEL: player.pitch_scale*=sqrt(f.wind_scale)
		player.play()

## Near what it can take the line sings, oftener and higher the nearer it is.
var _next_creak:=0.0
var _cover_cue_on:=false
func _sing() -> void:
	if f.cover != null and f.cover.active:
		var at_now:float=Time.get_ticks_msec()*.001
		if at_now<_next_creak: return
		_next_creak=at_now+.30
		tackle_news=TackleSounds.SCRAPE
		creak_audio.stream=tackle_clip(TackleSounds.SCRAPE)
		if not audible: return
		creak_audio.pitch_scale=.92+.10*sin(at_now*11.0)
		creak_audio.volume_db=-15.0
		creak_audio.play()
		return
	if not f.state.has('tension'): return
	var gnaw:bool=(str(f.state.get(Teeth.CAUSE_FIELD,''))==Teeth.FRAY_FROM
		and float(f.state.get('leader',1e9))<float(f.state.get('leader_new',0.0)))
	var view:Vector2=f.strain_view()
	var near:float=smoothstep(.74,1.0,view.x/maxf(view.y,.01))
	var now:float=Time.get_ticks_msec()*.001
	if (near<=0.0 and not gnaw) or now<_next_creak: return
	_next_creak=now+(.28 if gnaw else lerpf(.62,.20,near))
	var kind:StringName=TackleSounds.FRAY if gnaw else TackleSounds.CREAK
	tackle_news=kind
	creak_audio.stream=tackle_clip(kind)
	if not audible: return
	if gnaw:
		creak_audio.pitch_scale=1.0+.07*sin(now*13.0)
		creak_audio.volume_db=-15.0
	else:
		creak_audio.pitch_scale=lerpf(.86,1.5,near)
		creak_audio.volume_db=lerpf(-22.0,-8.0,near)
	creak_audio.play()

## The line running off the spool, from the float's letting go to the water:
## the end of one long run, so it always dies away as the float comes down.
func _line_out() -> void:
	tackle_news=TackleSounds.RUN
	spool_audio.stream=tackle_clip(TackleSounds.RUN)
	if not audible: return
	# A flight longer than the recording is given a slower run of line.
	spool_audio.pitch_scale=minf(1.0,TackleSounds.SHAPE[TackleSounds.RUN][1]/f.air_s())
	spool_audio.volume_db=lerpf(-17.0,-7.0,clampf(f.power,0.0,1.0))
	spool_audio.play(maxf(0.0,TackleSounds.SHAPE[TackleSounds.RUN][1]-f.air_s()))
	tackle_audio.stream=CAST_THROW
	tackle_audio.pitch_scale=lerpf(1.12,.94,clampf(f.power,0.0,1.0))
	tackle_audio.play()

## A rod or reel sound, made the first time it is asked for.
func tackle_clip(kind: StringName) -> AudioStreamWAV:
	if not _tackle_clips.has(kind):
		_tackle_clips[kind]=TackleSounds.clip(kind)
	return _tackle_clips[kind]

## The player's own choice, kept for the next visit too.
func toggle_sound() -> void:
	set_audio(not audible)
	prefs.sound=audible
	prefs.store()

func set_audio(enabled):
	audible=enabled
	_hushed=false
	if is_instance_valid(p.footsteps): p.footsteps.set_enabled(enabled)
	for layer in [audio,wind,shore_audio]:
		if enabled: layer.play(randf_range(1.0,minf(12.0,layer.stream.get_length()*.8)))
		else: layer.stop()
	if not audible:
		splash.stop()
		chime.stop()
		request_bell.stop()
		tackle_audio.stop()
		spool_audio.stop()
		reel_audio.hush()
		well_audio.stop()
		latch_audio.stop()
	w.set_audible(enabled)
	if is_instance_valid(door_chime): door_chime.hush(enabled)

# --- Places -------------------------------------------------------------------

## The status line when there is nothing to tell: the game and the place.
func home_line()->String:
	return 'Evening Angler     /     '+place_title()

func place_title() -> String:
	return MapCatalog.find(map_id).get('title','산빛 저수지')

func _save_position(notice:=true) -> bool:
	if not persist_position: return true
	var saved:=FishingPosition.store(save_path,map_id,p.position,p.rotation.y,p.eye.rotation.x)
	if not saved and notice:
		_later_notices.append('낚시 자리를 저장하지 못했어요.')
	return saved


## The first physics tick can query the attached world's actual colliders.
## A changed shore, moved boat or occupied space keeps the new arrival point.
func _restore_position() -> void:
	# The arrival may already have moved with the first tide/boat update.
	_stand(w.spawn())
	var feet: Vector3 = _resume_at.position
	if Vector2(feet.x,feet.z).length() > p.bound or not p._supported_at(feet,true): return
	var capsule := CapsuleShape3D.new()
	capsule.radius = .32
	capsule.height = 1.76
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.transform.origin = feet + Vector3.UP*.94
	query.collision_mask = p.collision_mask
	query.exclude = [p.get_rid()]
	if not p.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty(): return
	_stand(_resume_at)


func _stand(at: Dictionary) -> void:
	p.clear_walk_recovery()
	p.position=at.position
	p.rotation.y=at.yaw
	p.eye.rotation.x=at.get('pitch',-.11)
	p.velocity=Vector3.ZERO

## True while the angler stands idle beside the sign by the dock.
func _near_travel_sign() -> bool:
	if screen!='play' or f.phase!='idle' or f.held or not w.travel_sign_at.is_finite():
		return false
	# The ladder foot stands near the sign: there E climbs the helm.
	if w.has_method('helm_ladder_near') and w.helm_ladder_near(p.global_position):
		return false
	var d:Vector3=p.global_position-w.travel_sign_at
	return Vector2(d.x,d.z).length()<1.9 and absf(d.y)<1.4

## Both ways in from the sign, E and a tap, open the picker the same way:
## the pause screen titled for travel, with the sound left on.
func _open_travel_picker() -> void:
	_from_sign=true
	menu('pause')

## Esc: one step back. A panel over the menu closes first; the menu, the bag
## and the log go back to the water, and the water opens the menu.
## The menu and window close request share one orderly exit. Keep the last
## position, equipment and record clocks before we ask the engine to quit.
var leaving:=false
func leave() -> void:
	if leaving: return
	leaving=true
	_save_before_exit()
	set_audio(false)
	_quit_game()

var _closing_note: Label

func _show_closing_if_slow(started_ms: int) -> void:
	if _closing_note != null or Time.get_ticks_msec() - started_ms <= 300: return
	# Above the travel cover, even when the paused menu or its HUD is hidden.
	var overlay := CanvasLayer.new()
	overlay.layer = 100
	add_child(overlay)
	_closing_note = Kit.words(Label.new(), 17, Kit.CREAM)
	_closing_note.text = "닫는 중"
	overlay.add_child(_closing_note)
	_closing_note.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_closing_note.position -= Vector2(24, 20)

func _quit_game() -> void:
	# Save and mute have already happened. Keep frames pumping until all
	# owned card readers have joined; no blocking join or abandoned Thread.
	var started_ms := Time.get_ticks_msec()
	_forget_script_card()
	if _script_card.pending_count()>0:
		await _script_card.drain_before_quit(get_tree(), _show_closing_if_slow.bind(started_ms))
	# Likewise let an already running map builder finish while its renderer
	# work can still be serviced. _exit_tree joins it once; no arrival.
	while _ahead_work!=null and _ahead_work.is_alive():
		_show_closing_if_slow(started_ms)
		await get_tree().process_frame
	_finish_quit()

func _finish_quit() -> void:
	get_tree().quit()

func _step_back() -> void:
	if screen=='play': menu('pause')
	elif screen in ['intro','pause'] and chrome.settings_open and not _keys_from_play: chrome.close_settings()
	elif screen in ['intro','pause'] and chrome.travel_open and not _from_sign: chrome.toggle_travel()
	elif screen!='intro': menu('play',true)

func _toggle_keys() -> void:
	if screen=='play':
		menu('pause')
		_keys_from_play=true
		chrome.open_settings('controls')
	elif _keys_from_play: menu('play',true)
	elif chrome.settings_open: chrome.close_settings()
	else: chrome.open_settings('controls')

func _forget_choice() -> void:
	_forget_script_card()
	_travel_to=''
	_start_when_ready=false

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

## 낙우송 호수이고 요요 모델이 다 있을 때만 화면 쪽 노드를 붙인다.
func _attach_yoyo() -> void:
	yoyo=null
	if map_id!=Yoyo.PLACE or yoyo_log==null or not YoyoBayou.models_ready(): return
	var node=YoyoBayou.new()
	node.setup(self,w,yoyo_log)
	w.add_child(node)
	yoyo=node

## 노을 갯골이고 모델이 다 있을 때만 화면 쪽 노드를 붙인다. 맵을 떠나면 통을
## 비우고 자리 기억(last day state)만 이번 실행 동안 남긴다.
func _attach_worms() -> void:
	worms=null
	if worm_session==null: return
	if map_id!=WormDig.PLACE or not TidalWorms.models_ready():
		worm_session.clear_basket()
		return
	var node=TidalWorms.new()
	node.setup(self,w,worm_session)
	w.add_child(node)
	worms=node

## 채비 표시 줄에 붙는 캔 갯지렁이 수. 이 맵에서 통이 비어 있으면 빈 글자.
func worm_chip_note() -> String:
	if worms==null or worm_session==null or map_id!=WormDig.PLACE: return ''
	if worm_session.total()<=0: return ''
	return WormDig.basket_text(worm_session.total())

func _arrive() -> void:
	_helm_up=false
	p.eye_height=p.EYE_HEIGHT
	w.build_travel_sign()
	preload('res://maps/MirrorOnly.gd').part(w,w.mirror,p.eye)
	# A place may stand something far beyond the usual view (the photoreal
	# tier's real mountains); the eye then sees that far. 0 keeps 420.
	var view_far=w.get('view_far')
	p.eye.far=420.0 if view_far==null else maxf(420.0,float(view_far))
	# Only the reservoir tags walkable surfaces and paints a gravel path.
	# Rebind on every arrival so a trip home reads the rebuilt path.
	if w.has_node('HeroApproach'): p.footsteps.bind_terrain(w)
	_stand(w.spawn())
	p.bound=w.walk_radius
	p.wade=w.wade
	f.species_weights=_species_weights_here()
	weather.arrive(map_id)
	f.schools.forget(f._bite_traits)
	if f.Schools.enabled(map_id):
		f.schools.settle(w,f.catalog,f.species_weights,_day_out(),f.reach_of(f.POWER_CAST))
	f.read_sea(f.Boils.new() if f.Boils.enabled(map_id) else null)
	_tend_boils()
	if f.schools.smelt!=null: w.add_child(SmeltShoals.of(w,f.schools))
	_sync_bite_conditions()
	_ambience=w.ambience()
	_apply_beds()
	w.set_audible(audible)
	if w.has_method('bind_weir'): w.bind_weir(save_path,clock,calendar_day.call())
	_hang_door_chime()
	ring_at=Vector3.ZERO
	ring_time=10.0
	f.ground.clear()
	f.chum.clear()
	camp.learn_baits(f.Baits.at_place(map_id))
	_ground_cue=_ground_rng.randf_range(6.0,14.0)
	_mobile_bubbles.clear()
	_mobile_cue = _mobile_cue_interval()
	if field_map.is_inside_tree(): _field_arrive()
	# On the first call gear is not set up yet; _ready attaches it after setup.
	if gear.world!=null: _attach_gyeonji()
	_attach_yoyo()
	_attach_worms()

func _field_state()->Dictionary:
	return {'screen':screen,'phase':f.phase,'helm_up':_helm_up,'at':GeoFrame.flat(w,p.position),'yaw':p.rotation.y}

func _field_arrive()->void:
	field_pins.leave()
	geo=GeoFrame.new({'map_id':map_id})
	compass.geo=geo
	field_map.geo=geo
	field_map.data=MapData.new()
	field_map.catches=[]
	field_pins.replace(field_pins.gather(w,camp))

## The place's heights as its ground is drawn, read off the mesh: some places
## work long over each height(). Those without such a mesh are asked.
func _drawn_heights()->Callable:
	var half:float=w._ground_half
	if w._land==null or half<=0.0: return Callable(w,'height')
	var points:PackedVector3Array=w._land.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var step:float=w._ground_step
	var row:=roundi(2.0*half/step)+1
	if points.size()!=row*row: return Callable(w,'height')
	return func(x:float,z:float)->float:
		var i:=clampf((x+half)/step,0.0,row-1.001)
		var j:=clampf((z+half)/step,0.0,row-1.001)
		var at:=int(j)*row+int(i)
		return lerpf(lerpf(points[at].y,points[at+1].y,fmod(i,1.0)),lerpf(points[at+row].y,points[at+row+1].y,fmod(i,1.0)),fmod(j,1.0))

## Whether a jetty, a breakwater or a deck stands over the water at a spot.
func _boards_at(x:float,z:float)->bool:
	var ray:=PhysicsRayQueryParameters3D.create(Vector3(x,9.0,z),Vector3(x,.05,z),p.collision_mask,[p.get_rid()])
	var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
	return not hit.is_empty() and hit.normal.y>.7

## The picture comes from the place's own heights, once for each place. The sea
## has no banks to draw.
func _open_field_map()->void:
	field_pins.replace(field_pins.gather(w,camp))
	if not w.has_method('sea_at'):
		if not _field_pictures.has(map_id):
			var r:float=w.walk_radius+20.0
			_field_pictures[map_id]=MapData.from_heights(_drawn_heights(),Rect2(-r,-r,2.0*r,2.0*r),maxf(1.0,r/125.0),'height',_boards_at)
		field_map.data=_field_pictures[map_id]
	field_map.catches=[]
	if f.catch_log!=null:
		for one in f.catch_log.recent():
			if one.get('place','')==map_id and one.has(CatchLog.AT):
				field_map.catches.append([GeoFrame.spot_of(one[CatchLog.AT]),CatchLogView.word_of(f.catalog,one.species)])
	field_map.center=field_map.area().get_center()
	menu('map')
	field_map.refresh()

## 물안개 계곡의 여울 자리에서만 견지대를 고를 수 있다. 모델이 없으면 꺼진다.
func _rig_allowed(id: String) -> bool:
	if id!=Gyeonji.RIG: return true
	return gv!=null and Gyeonji.can_equip(map_id,w,p.position)

func _attach_gyeonji() -> void:
	_drop_gyeonji()
	if map_id!=Gyeonji.PLACE or not Gyeonji.models_ready(): return
	var node=GyeonjiView.new()
	add_child(node)
	node.setup(self,w,p,gear)
	gv=node
	if f.rig==Gyeonji.RIG and not _rig_allowed(Gyeonji.RIG): f.restore_rig_before_gyeonji()

func _drop_gyeonji() -> void:
	if gv==null: return
	# 맵을 떠날 때도 먼저 견지를 거둬 이전 채비·손·옛 낚싯대를 되돌린다.
	gv.reel_up()
	gv.dispose()
	gv.queue_free()
	gv=null

## The wind bell over the lodge's door goes with the place it hangs in.
func _hang_door_chime() -> void:
	door_chime=null
	if not w.has_shop(): return
	door_chime=DoorChime.new()
	w.add_child(door_chime)
	door_chime.position=w.DOOR+Vector3(-.35,.75,.5)
	door_chime.hush(audible)
	# An angler with fish behind them has found the door already.
	door_chime.called=not needs_lesson()

func _tend_door_chime(dt: float) -> void:
	if not is_instance_valid(door_chime): return
	door_chime.tick(dt)
	# The first fish is put away and the rod rests: time to call.
	if not door_chime.called and f.phase=='idle' and not needs_lesson(): door_chime.call_out()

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
	if not chrome.travel_open:
		chrome.open_travel()
		refresh_front()

func choose_place(step: int) -> void:
	var ids:=MapCatalog.ids()
	var from:=ids.find(_travel_to if _travel_to!='' else map_id)
	var next_id:String=ids[posmod(from+step,ids.size())]
	if next_id!=picker.chosen(): _forget_script_card()
	_travel_to=next_id
	_travel_at=Time.get_ticks_msec()+350
	picker.refresh()

## Replaces the world with another place. Refused while a fish is being
## landed or decided, so a catch is never carried between places.
func travel(id: String) -> bool:
	if MapCatalog.find(id).is_empty() or not pending.is_empty() or screen in ['lift','release','result','haul']:
		_forget_script_card()
		_travel_to=''
		return false
	if id!=map_id and _script_card.pending_count()>0: return false # no map construction while a reader is unjoined
	_travel_to=''
	if id==map_id:
		_forget_script_card()
		return true
	if map_id==WormDig.PLACE and worm_session!=null: worm_session.clear_basket()
	_helm_up=false
	p.eye_height=p.EYE_HEIGHT
	_reset_hand()
	if f.phase in ['wait','bite']: f.keep_bait()
	f.cancel()
	haul.clear()
	camp.gather()
	camp.stand_up()
	var shadows: bool=w.sun.shadow_enabled
	# The old place goes before a new one is built here; one built ahead is
	# ready to step into.
	var retired_sanbit := _sanbit_weather_world()
	if retired_sanbit!=null:
		retired_sanbit.retire_sanbit_weather()
	var old=w
	_drop_gyeonji()
	_kept_shaders.hold()
	remove_child(old)
	old.free()
	# The factory installs a private construction stream before _ready.
	w=_ahead if _ahead!=null and _ahead_id==id and _ahead_work==null else MapCatalog.create(id)
	_ahead=null if w==_ahead else _ahead
	preload('res://maps/photoreal/ScanCover.gd').settle(w)
	map_id=id
	w.entry_shadow_filter = graphics.preferred_shadow_filter()
	add_child(w)
	move_child(w,0)
	w.sun.shadow_enabled=shadows
	gear.world=w
	graphics.apply(get_viewport(), w)
	_arrive()
	warmup.arrive()
	chum_drift.arrive()
	_forget_script_card() # new map holds its ordinary script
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

func _species_weights_here() -> Array:
	return FishMarket.odds_here(map_id,catchable_species_weights(w.species_weights()),calendar_day.call(),f.catalog)

## Also used by the destination preview before the selected world is built.
func catchable_species_weights(weights: Array) -> Array:
	return weights

## Saves a new-species catch to the v2 file. No receipt and no shop reward.
func _decide_extended(place: String) -> void:
	if collection==null:
		card.save_failed('이 모드에서는 신규 어종을 기록할 수 없어요. 기록 없이 방생할 수 있어요.')
		return
	if not collection.readable():
		card.save_failed('신규 어종 기록 파일을 읽지 못했어요. 파일은 그대로 둘게요.')
		return
	if place=='bag' and f.purse!=null:
		_decide_extended_bag()
		return
	var admitted:int=1+strung.size()
	_ready_to_keep()
	# Off the line one by one; each is safe in the file before the next.
	for n in range(admitted):
		if not _keep_extended(place): return
		if strung.is_empty(): break
		_put.append(pending.merged({'place':place}))
		pending=strung.pop_front()
	var words: String=({'tank':'수족관 입수','bag':'어망에 담음' if f.purse!=null else '보관 완료','release':'방생 완료'})[place]
	var count:int=1+_put.filter(func(rec:Dictionary)->bool:return rec.get('place')==place).size()
	if count>1: words+=' %d마리' % count
	_finish_catch(place,words+_paid_for(place))

## Only admitted fish are written, in their original order. The original
## remaining card is retained until each individual append succeeds.
func _decide_extended_bag() -> void:
	var indices:Array = _bag_preview().indices
	if indices.is_empty(): return
	var remaining:Array = [pending]+strung
	var removed:=0
	for original:int in indices:
		var index:=original-removed
		pending=remaining[index]
		strung=remaining.duplicate()
		strung.remove_at(index)
		if not _keep_extended('bag'):
			# The store only returns OK for the verified canonical append.
			# Keep this fish and all skipped fish on the card on failure.
			pending=remaining[0]
			strung=remaining.slice(1)
			_settle_card_purse()
			_show_purse_rewards()
			return
		remaining.remove_at(index)
		removed+=1
		if remaining.is_empty():
			var count:int=1+_put.filter(func(rec:Dictionary)->bool:return rec.get('place')=='bag').size()
			var words:="어망에 담음"
			if count>1: words+=" %d마리"%count
			_finish_catch('bag',words+_paid_for('bag'))
			return
		_put.append(pending.merged({'place':'bag'}))
		landing.remove_kept(index)
		pending=remaining[0]
		strung=remaining.slice(1)
	_settle_card_purse()
	_show_purse_rewards()
	card.queue_redraw()

## Writes down the fish on the card. False, with the card saying why, when it
## could not be; those already written stay, and the next choice goes for the
## rest.
func _keep_extended(place: String) -> bool:
	var store=collection
	if _retry_from_disk:
		store=collection.reopen()
		# A verified backup restore has already committed to disk, even if
		# appending this new catch later fails. Only this fresh successful read
		# owns the notice; an ordinary reopen has no recovery notice.
		if store.readable() and not store.notice.is_empty(): _later_notices.append(store.notice)
	var row: Dictionary=store.row_for(pending,place)
	_ready_to_keep()
	var error: int=store.append(row)
	if error!=OK:
		landing.show_left(1+strung.size())
		var failure='저장하지 못했어요. 공간과 권한을 확인한 뒤 다시 선택해 주세요.'
		if error==ERR_BUSY:
			_retry_from_disk=true
			failure='기록이 바뀌었어요. 다시 선택하면 최신 기록을 읽어 저장해요.'
		elif error==ERR_FILE_CANT_READ:
			failure='신규 어종 기록 파일을 읽지 못했어요. 파일은 그대로 둘게요.'
		card.save_failed(failure)
		return false
	_retry_from_disk=false
	var adopted: bool=store!=collection
	collection=store
	ext_records=collection.view()
	_aquarium_catch_committed(AquariumResidentOrder.EXTENDED,place=='tank',adopted)
	if adopted or place=='tank': _sync_tank_from_journal(ext_records.back() if place=='tank' else null)
	_log_kept_catch()
	return true
