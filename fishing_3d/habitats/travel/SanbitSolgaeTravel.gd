extends Node
## Explicit native launch, completely nonpersistent. No default routing.
## Sanbit stays alive: rebuilding Reservoir would reseed shared fishing RNG.
const SHORE := preload("res://habitats/travel/SanbitTravelShore.gd")
const SOLGAE := preload("res://habitats/solgae/SolgaeExcursion.tscn")
const FONT := preload("res://Gowun.ttf")
const SANBIT_GATE := Rect2(Vector2(2.35,40.60),Vector2(1.69,1.60))
const SOLGAE_GATE := Rect2(Vector2(-1.02,32.70),Vector2(2.04,1.11))
const SANBIT_SIGN := Vector3(3.25,0.57,40.18)
const SOLGAE_SIGN := Vector3(-1.42,0.58,34.63)
const QUIET_KEYS := [KEY_W,KEY_A,KEY_S,KEY_D,KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN,KEY_SPACE,KEY_SHIFT,KEY_C]

var stock
var excursion
var outing_view: SubViewport
var _outing_layer: CanvasLayer
var _prompt: Label
var _armed: Node
var _focus_live := true
var _queued := false
var _ticket := 0
var _old_3d := false
var _old_render := SubViewport.UPDATE_DISABLED
var _old_process := Node.PROCESS_MODE_INHERIT
var _old_input := false
var _old_audio := false
var _audio_pending := false
var _loop_positions: Array[float]=[]

func _ready() -> void:
	var captions := CanvasLayer.new()
	captions.layer=62
	add_child(captions)
	_prompt=Label.new()
	_prompt.add_theme_font_override("font",FONT)
	_prompt.add_theme_font_size_override("font_size",21)
	_prompt.add_theme_color_override("font_color",Color("fcf0d7"))
	_prompt.add_theme_color_override("font_outline_color",Color("13241e"))
	_prompt.add_theme_constant_override("outline_size",5)
	_prompt.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_prompt.mouse_filter=Control.MOUSE_FILTER_IGNORE
	captions.add_child(_prompt)
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt.offset_left=-260.0
	_prompt.offset_right=260.0
	_prompt.offset_top=-98.0
	_prompt.offset_bottom=-59.0
	if OS.has_feature("web") or OS.has_feature("mobile"):
		_prompt.text="이 두 낚시터 출조는 PC에서만 따로 실행할 수 있습니다."
		set_process_input(false)
		set_process(false)
		return
	_prompt.hide()
	stock=SHORE.new()
	stock.name="SanbitTripShore"
	add_child(stock)
	_place_sign(stock.w,SANBIT_SIGN,0.0,"솔개 물굽이\n출조 · E")

func _place_sign(world: Node3D, at: Vector3, yaw: float, caption: String) -> void:
	var anchor := Node3D.new()
	anchor.name="RouteSign"
	anchor.position=at
	anchor.rotation.y=yaw
	world.add_child(anchor)
	var wood := StandardMaterial3D.new()
	wood.albedo_color=Color("777055")
	wood.roughness=0.93
	var paint := StandardMaterial3D.new()
	paint.albedo_color=Color("315447")
	paint.roughness=0.94
	for y: float in [0.58,1.32]:
		var panel := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size=Vector3(0.075,1.16,0.08) if y<1.0 else Vector3(0.81,0.37,0.07)
		panel.mesh=mesh
		panel.material_override=wood if y<1.0 else paint
		panel.position.y=y
		anchor.add_child(panel)
	var label := Label3D.new()
	label.font=FONT
	label.font_size=42
	label.pixel_size=0.0029
	label.modulate=Color("f7eacf")
	label.outline_modulate=Color("212e20")
	label.outline_size=7
	label.position=Vector3(0.0,1.33,0.037)
	label.text=caption
	anchor.add_child(label)

func _active_stage():
	return excursion if is_instance_valid(excursion) else stock

func _at_gate(game) -> bool:
	if not is_instance_valid(game) or game.screen!="play" or not game.p.is_on_floor():
		return false
	var at: Vector3=game.p.global_position
	if not at.is_finite() or at.y<0.53 or at.y>0.69:
		return false
	var local: bool=game==excursion
	var footprint := SOLGAE_GATE if local else SANBIT_GATE
	if not footprint.has_point(Vector2(at.x,at.z)):
		return false
	var toward: Vector3=(SOLGAE_SIGN if local else SANBIT_SIGN)-at
	toward.y=0.0
	return -game.p.global_basis.z.dot(toward.normalized())>=0.52

func _neutral(game) -> bool:
	if (not _focus_live or not _at_gate(game) or game.f.phase!="idle"
		or not game.pending.is_empty() or is_instance_valid(game.landing.specimen)
		or game.pointer.mode!="locked" or game.pointer.down or game.f.held
		or game._right_down or game.f.pulling or game._aquarium_walk_guard):
		return false
	for key: Key in QUIET_KEYS:
		if Input.is_physical_key_pressed(key) or Input.is_key_pressed(key):
			return false
	return Vector2(game.p.velocity.x,game.p.velocity.z).length_squared()<0.0025

func _input(event: InputEvent) -> void:
	if _queued:
		get_viewport().set_input_as_handled()
		return
	var game = _active_stage()
	if not is_instance_valid(game):
		return
	if event is InputEventKey and event.physical_keycode==KEY_E:
		if is_instance_valid(_armed) or _neutral(game):
			get_viewport().set_input_as_handled()
			var plain: bool=not (event.shift_pressed or event.ctrl_pressed or event.alt_pressed or event.meta_pressed)
			if event.pressed:
				if plain and not event.echo and _neutral(game):
					_armed=game
			else:
				var origin := _armed
				_armed=null
				if plain and origin==game and _neutral(game):
					if game==stock and not stock.trip_earned:
						stock.notify("산빛에서 먼저 한 마리를 낚아 방생하세요.")
						return
					_queued=true
					_ticket+=1
					_transfer.call_deferred(_ticket,game)
			return
	if (game==stock and _audio_pending and event is InputEventKey
		and event.physical_keycode==KEY_M and event.pressed and stock.screen=="play"):
		_audio_pending=false # Fresh user input outranks state resumption.
	if game==excursion:
		# No container forwards a second copy. The views share logical size
		# and native Input, so the event is already in local coordinates.
		get_viewport().set_input_as_handled()
		outing_view.push_input(event,true)

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		_focus_live=false
		_armed=null
		_queued=false
		_ticket+=1
	elif what in [NOTIFICATION_APPLICATION_FOCUS_IN,NOTIFICATION_WM_WINDOW_FOCUS_IN]:
		_focus_live=true

func _transfer(ticket: int, game: Node) -> void:
	if ticket!=_ticket:
		return
	_queued=false
	if game!=_active_stage() or not _neutral(game):
		return
	if game==stock:
		if stock.trip_earned:
			_enter_solgae()
	else:
		_leave_solgae()

func _stock_loops() -> Array[AudioStreamPlayer]:
	return [stock.audio,stock.wind,stock.shore_audio]

func _logical_view_size() -> Vector2i:
	return Vector2i(get_viewport().get_visible_rect().size)

func _enter_solgae() -> void:
	var size := _logical_view_size()
	if size.x<64 or size.y<64 or not SOLGAE.can_instantiate():
		stock.notify("물굽이를 지금 열 수 없어요.")
		return
	var next: Node=SOLGAE.instantiate()
	if not is_instance_valid(next):
		stock.notify("물굽이를 지금 열 수 없어요.")
		return
	_old_3d=get_viewport().disable_3d
	_old_render=stock.w.reflection.render_target_update_mode
	_old_process=stock.process_mode
	_old_input=stock.is_processing_input()
	_old_audio=stock.audible
	_audio_pending=false
	_loop_positions.clear()
	for loop in _stock_loops():
		_loop_positions.append(loop.get_playback_position() if loop.playing else -1.0)
	stock.menu("pause")
	stock.set_process_input(false)
	stock.process_mode=Node.PROCESS_MODE_DISABLED
	stock.ui.hide()
	stock.hide()
	stock.w.reflection.render_target_update_mode=SubViewport.UPDATE_DISABLED
	get_viewport().disable_3d=true

	_outing_layer=CanvasLayer.new()
	_outing_layer.layer=48
	add_child(_outing_layer)
	outing_view=SubViewport.new()
	outing_view.size=size
	outing_view.world_3d=World3D.new()
	outing_view.audio_listener_enable_3d=true
	outing_view.handle_input_locally=true
	outing_view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	_outing_layer.add_child(outing_view)
	var frame := TextureRect.new()
	frame.texture=outing_view.get_texture()
	frame.mouse_filter=Control.MOUSE_FILTER_IGNORE
	frame.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	_outing_layer.add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	excursion=next
	outing_view.add_child(excursion)
	if (excursion.get_world_3d()==stock.get_world_3d()
		or not is_instance_valid(excursion.w.water) or excursion.screen!="intro"
		or excursion._game_records_allowed()):
		_leave_solgae()
		stock.status.text="별도 물굽이를 확인하지 못했어요. Enter로 산빛에 돌아가세요."
		return
	_place_sign(excursion.w,SOLGAE_SIGN,PI*0.84,"산빛 저수지\n귀환 · E")

func _leave_solgae() -> void:
	# _transfer is deferred. Tear down the other pointer synchronously,
	# before any fresh activation of the parked Sanbit instance.
	if is_instance_valid(excursion) and is_instance_valid(excursion.w.water):
		excursion.menu("pause")
	outing_view.gui_disable_input=true
	outing_view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	_outing_layer.free()
	_outing_layer=null
	outing_view=null
	excursion=null
	get_viewport().disable_3d=_old_3d
	stock.show()
	stock.ui.show()
	stock.process_mode=_old_process
	stock.set_process_input(_old_input)
	stock.w.reflect_lake(stock.p.eye)
	stock.w.reflection.render_target_update_mode=_old_render
	stock.status.text="산빛 저수지에 돌아왔어요. 클릭 또는 Enter로 이어가세요."
	_audio_pending=_old_audio

func _process(_delta: float) -> void:
	var game = _active_stage()
	if not is_instance_valid(game):
		return
	if is_instance_valid(_armed) and (_armed!=game or not _neutral(game)):
		_armed=null
	if game==excursion:
		var size := _logical_view_size()
		if size.x>=64 and size.y>=64 and outing_view.size!=size:
			outing_view.size=size
	elif _audio_pending and stock.screen=="play":
		_audio_pending=false
		# Reuse live loop offsets, not the randomizing M-toggle code path.
		if not stock.audible:
			stock.audible=true
			var loops := _stock_loops()
			for i in loops.size():
				if _loop_positions[i]>=0.0:
					loops[i].play(_loop_positions[i])
	var near := _at_gate(game)
	_prompt.visible=near
	if near:
		if game==stock and not stock.trip_earned: _prompt.text="첫 손맛 · 산빛에서 한 마리를 낚아 방생하세요"
		else: _prompt.text="E · 산빛으로 돌아가기" if game==excursion else "E · 솔개 물굽이로 출조"

func _exit_tree() -> void:
	if is_instance_valid(outing_view):
		get_viewport().disable_3d=_old_3d
