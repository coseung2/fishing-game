extends Control
## Screen furniture around the lake: the title screen's start button, the
## glass bar at the bottom (travel, aquarium, book, settings), the play
## screen's corner buttons and the bait chip. It only reads the game and calls
## the same functions the keys call; it owns no state the save keeps.
##
## Global fishing input runs before the GUI, so Lake asks takes_click() before
## a title click starts play, and routes play clicks through route_play().
const FONT=preload('res://Gowun.ttf')
const MapCatalog=preload('res://maps/MapCatalog.gd')
const Rigs=preload('res://scripts/fishing/Rigs.gd')
const TEAL=Color('34b39a')
const AMBER=Color('d68917')
const DARK=Color('07181d')
const CREAM=Color('fff4dd')
const GOLD=Color('ffd38c')
const LESSON_WIDTH := 1040.0
const LESSON_BAIL_GAP := 16.0

var game
## The place cards are open on the title screen (the pause screen always shows them).
var travel_open:=false
var settings_open:=false

var _left_shade:=TextureRect.new()
var _bottom_shade:=TextureRect.new()
var _subtitle:Label
var start_button:=Button.new()
var _first_step:=HBoxContainer.new()
var bar:=PanelContainer.new()
var _bar_buttons:={}
var settings:=PanelContainer.new()
var _sound_button:=Button.new()
var _controls:Label
var corner:=HBoxContainer.new()
var _corner_buttons:={}
var _sound_icon:TextureRect
var chip:=PanelContainer.new()
var _chip_icon:TextureRect
var _chip_text:Label
var _chip_said:=''
var pill:=PanelContainer.new()
var _pill_icon:TextureRect
var _pill_text:Label
var _contacts:={}
var _armed:=''

static func icon(id:String) -> Texture2D:
	return load('res://ui/art/icon_%s.png' % id)

static func glass(radius:=18, alpha:=.72, border:=Color(1,1,1,.16)) -> StyleBoxFlat:
	var s:=StyleBoxFlat.new()
	s.bg_color=Color(DARK,alpha)
	s.border_color=border
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	s.shadow_color=Color(0,0,0,.3)
	s.shadow_size=12
	s.shadow_offset=Vector2(0,4)
	s.anti_aliasing=true
	return s

static func caption(size:int, color:=CREAM) -> Label:
	var l:=Label.new()
	l.add_theme_font_override('font',FONT)
	l.add_theme_font_size_override('font_size',size)
	l.add_theme_color_override('font_color',color)
	l.add_theme_color_override('font_shadow_color',Color('151827cb'))
	l.add_theme_constant_override('shadow_offset_y',2)
	l.add_theme_constant_override('shadow_outline_size',3)
	l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return l

static func keycap(word:String, size:=15) -> PanelContainer:
	var cap:=PanelContainer.new()
	var s:=StyleBoxFlat.new()
	s.bg_color=Color('f5f1e4')
	s.border_color=Color('b8ad94')
	s.border_width_bottom=3
	s.set_corner_radius_all(6)
	s.content_margin_left=7
	s.content_margin_right=7
	s.content_margin_top=1
	s.content_margin_bottom=2
	cap.add_theme_stylebox_override('panel',s)
	cap.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var l:=Label.new()
	l.text=word
	l.add_theme_font_override('font',FONT)
	l.add_theme_font_size_override('font_size',size)
	l.add_theme_color_override('font_color',DARK)
	l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	cap.add_child(l)
	return cap

static func picture(id:String, side:float) -> TextureRect:
	var t:=TextureRect.new()
	t.texture=icon(id)
	t.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size=Vector2(side,side)
	t.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return t

func setup(owner_game) -> void:
	game=owner_game
	name='ScreenChrome'
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	_build_shades()
	_build_title()
	_build_bar()
	_build_settings()
	_build_corner()
	_build_chip()
	_build_pill()
	refresh()

func _shade(rect:TextureRect, from:Vector2, to:Vector2, alpha:float) -> void:
	var g:=Gradient.new()
	g.set_color(0,Color(DARK,alpha))
	g.set_color(1,Color(DARK,0))
	var tex:=GradientTexture2D.new()
	tex.gradient=g
	tex.fill_from=from
	tex.fill_to=to
	tex.width=64
	tex.height=64
	rect.texture=tex
	rect.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode=TextureRect.STRETCH_SCALE
	rect.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(rect)

func _build_shades() -> void:
	# Darken the left for the title and the bottom for the bar; the scene stays the hero.
	_shade(_left_shade,Vector2(0,.5),Vector2(1,.5),.62)
	_left_shade.anchor_bottom=1
	_left_shade.anchor_right=.62
	_shade(_bottom_shade,Vector2(.5,1),Vector2(.5,0),.55)
	_bottom_shade.anchor_left=0
	_bottom_shade.anchor_right=1
	_bottom_shade.anchor_top=.72
	_bottom_shade.anchor_bottom=1

func _build_title() -> void:
	_subtitle=caption(24,GOLD)
	add_child(_subtitle)
	_subtitle.anchor_left=.066
	_subtitle.anchor_top=.30
	_subtitle.offset_top=96
	_subtitle.offset_right=800
	_subtitle.offset_bottom=_subtitle.offset_top+36
	add_child(start_button)
	start_button.name='StartFishing'
	start_button.anchor_left=.066
	start_button.anchor_top=.30
	start_button.offset_left=4
	start_button.offset_top=150
	start_button.offset_right=start_button.offset_left+300
	start_button.offset_bottom=start_button.offset_top+66
	start_button.focus_mode=Control.FOCUS_NONE
	start_button.text='낚시 시작'
	start_button.icon=icon('start')
	start_button.expand_icon=false
	start_button.add_theme_constant_override('icon_max_width',46)
	start_button.add_theme_constant_override('h_separation',14)
	start_button.add_theme_font_override('font',FONT)
	start_button.add_theme_font_size_override('font_size',30)
	start_button.add_theme_color_override('font_color',Color('fffaf0'))
	start_button.add_theme_color_override('font_hover_color',Color('ffffff'))
	start_button.add_theme_color_override('font_pressed_color',Color('ffffff'))
	start_button.accessibility_name='낚시 시작 (클릭 또는 Enter)'
	start_button.tooltip_text='클릭 또는 Enter로 시작'
	var normal:=StyleBoxFlat.new()
	normal.bg_color=AMBER
	normal.set_border_width_all(2)
	normal.border_width_bottom=5
	normal.border_color=Color('f2b552')
	normal.set_corner_radius_all(20)
	normal.shadow_color=Color(0,0,0,.38)
	normal.shadow_size=16
	normal.shadow_offset=Vector2(0,6)
	normal.content_margin_left=22
	normal.content_margin_right=26
	normal.anti_aliasing=true
	var hover:=normal.duplicate() as StyleBoxFlat
	hover.bg_color=Color('e59a26')
	var down:=normal.duplicate() as StyleBoxFlat
	down.bg_color=Color('b8720f')
	down.border_width_bottom=2
	start_button.add_theme_stylebox_override('normal',normal)
	start_button.add_theme_stylebox_override('hover',hover)
	start_button.add_theme_stylebox_override('pressed',down)
	start_button.add_theme_stylebox_override('focus',StyleBoxEmpty.new())
	# The first thing to do once standing at the water, with key caps, not a paragraph.
	add_child(_first_step)
	_first_step.anchor_left=.066
	_first_step.anchor_top=.30
	_first_step.offset_left=6
	_first_step.offset_top=236
	_first_step.offset_right=900
	_first_step.offset_bottom=_first_step.offset_top+34
	_first_step.add_theme_constant_override('separation',8)
	_first_step.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_first_step.add_child(keycap('V'))
	var open:=caption(19)
	open.text='베일 열기'
	_first_step.add_child(open)
	var then:=caption(19,GOLD)
	then.text='  →  '
	_first_step.add_child(then)
	_first_step.add_child(picture('mouse_left',30))
	var cast:=caption(19)
	cast.text='눌렀다 떼서 던지기'
	_first_step.add_child(cast)

func _bar_button(id:String, word:String, key:String, action:Callable) -> Button:
	var b:=Button.new()
	b.name='Bar_'+id
	b.text=word
	b.icon=icon(id)
	b.add_theme_constant_override('icon_max_width',38)
	b.add_theme_constant_override('h_separation',10)
	b.focus_mode=Control.FOCUS_NONE
	b.flat=false
	b.custom_minimum_size=Vector2(176,58)
	b.add_theme_font_override('font',FONT)
	b.add_theme_font_size_override('font_size',20)
	b.add_theme_color_override('font_color',CREAM)
	b.add_theme_color_override('font_hover_color',Color('ffffff'))
	b.add_theme_color_override('font_pressed_color',GOLD)
	var idle:=StyleBoxFlat.new()
	idle.bg_color=Color(1,1,1,0)
	idle.set_corner_radius_all(14)
	idle.content_margin_left=12
	idle.content_margin_right=14
	var lit:=idle.duplicate() as StyleBoxFlat
	lit.bg_color=Color(1,1,1,.09)
	var held:=idle.duplicate() as StyleBoxFlat
	held.bg_color=Color(AMBER,.28)
	held.border_color=Color(AMBER,.9)
	held.set_border_width_all(1)
	b.add_theme_stylebox_override('normal',idle)
	b.add_theme_stylebox_override('hover',lit)
	b.add_theme_stylebox_override('pressed',held)
	b.add_theme_stylebox_override('hover_pressed',held)
	b.add_theme_stylebox_override('focus',StyleBoxEmpty.new())
	b.tooltip_text=word+('  ('+key+')' if key!='' else '')
	b.pressed.connect(action)
	_bar_buttons[id]=b
	return b

func _build_bar() -> void:
	add_child(bar)
	bar.name='TitleBar'
	bar.anchor_left=.5
	bar.anchor_right=.5
	bar.anchor_top=1
	bar.anchor_bottom=1
	bar.offset_left=-400
	bar.offset_right=400
	bar.offset_top=-96
	bar.offset_bottom=-22
	bar.grow_horizontal=Control.GROW_DIRECTION_BOTH
	var s:=glass(24,.62,Color(1,1,1,.2))
	s.content_margin_left=10
	s.content_margin_right=10
	s.content_margin_top=7
	s.content_margin_bottom=7
	bar.add_theme_stylebox_override('panel',s)
	var row:=HBoxContainer.new()
	row.alignment=BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override('separation',8)
	bar.add_child(row)
	row.add_child(_bar_button('travel','낚시터 이동','',toggle_travel))
	row.add_child(_bar_button('aquarium','수족관','T',func(): _go('tank')))
	row.add_child(_bar_button('book','어류 도감','J',func(): _go('book')))
	row.add_child(_bar_button('settings','설정','',toggle_settings))
	for id in ['travel','settings']:
		(_bar_buttons[id] as Button).toggle_mode=true

func _build_settings() -> void:
	add_child(settings)
	settings.name='SettingsPanel'
	settings.anchor_left=.5
	settings.anchor_right=.5
	settings.anchor_top=1
	settings.anchor_bottom=1
	settings.offset_left=-470
	settings.offset_right=470
	settings.offset_bottom=-114
	settings.offset_top=-430
	settings.grow_vertical=Control.GROW_DIRECTION_BEGIN
	var s:=glass(22,.86,Color(1,1,1,.2))
	s.set_content_margin_all(22)
	settings.add_theme_stylebox_override('panel',s)
	var stack:=VBoxContainer.new()
	stack.add_theme_constant_override('separation',14)
	settings.add_child(stack)
	var head:=HBoxContainer.new()
	head.add_theme_constant_override('separation',14)
	stack.add_child(head)
	var heading:=caption(26)
	heading.text='설정'
	heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	head.add_child(heading)
	_sound_button.focus_mode=Control.FOCUS_NONE
	_sound_button.add_theme_font_override('font',FONT)
	_sound_button.add_theme_font_size_override('font_size',19)
	_sound_button.add_theme_constant_override('icon_max_width',30)
	_sound_button.add_theme_constant_override('h_separation',8)
	_sound_button.custom_minimum_size=Vector2(190,48)
	var pill:=glass(14,.5,Color(1,1,1,.22))
	pill.content_margin_left=12
	pill.content_margin_right=14
	pill.shadow_size=0
	_sound_button.add_theme_stylebox_override('normal',pill)
	_sound_button.add_theme_stylebox_override('hover',pill)
	_sound_button.add_theme_stylebox_override('pressed',pill)
	_sound_button.add_theme_stylebox_override('focus',StyleBoxEmpty.new())
	_sound_button.pressed.connect(func():
		game.set_audio(not game.audible)
		refresh())
	head.add_child(_sound_button)
	var close:=Button.new()
	close.text='닫기'
	close.focus_mode=Control.FOCUS_NONE
	close.add_theme_font_override('font',FONT)
	close.add_theme_font_size_override('font_size',19)
	close.custom_minimum_size=Vector2(90,48)
	close.add_theme_stylebox_override('normal',pill)
	close.add_theme_stylebox_override('hover',pill)
	close.add_theme_stylebox_override('pressed',pill)
	close.add_theme_stylebox_override('focus',StyleBoxEmpty.new())
	close.pressed.connect(toggle_settings)
	head.add_child(close)
	var sub:=caption(18,GOLD)
	sub.text='조작 방법'
	stack.add_child(sub)
	_controls=caption(17,Color('e7ecdf'))
	_controls.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_controls.add_theme_constant_override('line_spacing',6)
	stack.add_child(_controls)
	settings.hide()

func _corner_button(id:String, key:String, tip:String) -> Control:
	var holder:=Control.new()
	holder.custom_minimum_size=Vector2(46,46)
	holder.mouse_filter=Control.MOUSE_FILTER_IGNORE
	holder.tooltip_text=tip
	var disc:=Panel.new()
	var s:=glass(23,.66,Color(1,1,1,.2))
	s.shadow_size=6
	disc.add_theme_stylebox_override('panel',s)
	disc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	disc.mouse_filter=Control.MOUSE_FILTER_IGNORE
	holder.add_child(disc)
	var pic:=picture(id,32)
	pic.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	pic.offset_left=-16
	pic.offset_top=-16
	pic.offset_right=16
	pic.offset_bottom=16
	holder.add_child(pic)
	var cap:=keycap(key,11)
	cap.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	cap.offset_left=-14
	cap.offset_top=-12
	cap.offset_right=8 if key.length()>1 else 4
	cap.offset_bottom=6
	cap.grow_horizontal=Control.GROW_DIRECTION_BEGIN
	holder.add_child(cap)
	_corner_buttons[id]=holder
	if id=='sound_on': _sound_icon=pic
	return holder

func _build_corner() -> void:
	add_child(corner)
	corner.name='PlayCorner'
	corner.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	corner.offset_left=-36-5*46-4*10
	corner.offset_right=-36
	corner.offset_top=16
	corner.offset_bottom=62
	corner.add_theme_constant_override('separation',10)
	corner.mouse_filter=Control.MOUSE_FILTER_IGNORE
	corner.add_child(_corner_button('bag','I','가방 (I)'))
	corner.add_child(_corner_button('book','J','어류 도감 (J)'))
	corner.add_child(_corner_button('log','O','조과 일지 (O)'))
	corner.add_child(_corner_button('sound_on','M','소리 켜기/끄기 (M)'))
	corner.add_child(_corner_button('pause','Esc','일시 정지 (Esc)'))
	corner.hide()

func _build_chip() -> void:
	add_child(chip)
	chip.name='TackleChip'
	chip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	chip.offset_left=-303
	chip.offset_right=-36
	chip.offset_top=-86
	chip.offset_bottom=-36
	chip.grow_horizontal=Control.GROW_DIRECTION_BEGIN
	var s:=glass(25,.66,Color(1,1,1,.18))
	s.content_margin_left=8
	s.content_margin_right=16
	s.shadow_size=6
	chip.add_theme_stylebox_override('panel',s)
	chip.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var row:=HBoxContainer.new()
	row.add_theme_constant_override('separation',8)
	row.mouse_filter=Control.MOUSE_FILTER_IGNORE
	chip.add_child(row)
	_chip_icon=picture('worm',38)
	row.add_child(_chip_icon)
	_chip_text=caption(17)
	_chip_text.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	_chip_text.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_chip_text.clip_text=true
	row.add_child(_chip_text)
	chip.accessibility_name='지금 미끼와 채비'
	chip.hide()

func _build_pill() -> void:
	add_child(pill)
	pill.name='TitleConditions'
	pill.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	pill.offset_left=24
	pill.offset_top=22
	pill.offset_bottom=70
	var s:=glass(24,.6,Color(1,1,1,.18))
	s.content_margin_left=8
	s.content_margin_right=18
	s.shadow_size=6
	pill.add_theme_stylebox_override('panel',s)
	pill.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var row:=HBoxContainer.new()
	row.add_theme_constant_override('separation',8)
	row.mouse_filter=Control.MOUSE_FILTER_IGNORE
	pill.add_child(row)
	_pill_icon=picture('sun',34)
	row.add_child(_pill_icon)
	_pill_text=caption(19)
	_pill_text.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	row.add_child(_pill_text)
	pill.accessibility_name='시각과 날씨'
	pill.hide()

## The picture for the weather, and the moon for a clear night.
static func weather_icon(weather_id:String, period_id:String) -> String:
	match weather_id:
		'rain': return 'rain'
		'fog': return 'fog'
		'overcast': return 'overcast'
	return 'moon' if period_id=='night' else 'sun'

func weather_now() -> String:
	if game.clock==null or game.weather==null: return 'sun'
	var period_id:String=game.clock.period()
	var weather_id:String=game.weather.current
	if game.f!=null and game.f.phase!='idle':
		period_id=str(game.f.bite_conditions.get('time',period_id))
		weather_id=str(game.f.bite_conditions.get('weather',weather_id))
	return weather_icon(weather_id,period_id)

# --- What the bar does -------------------------------------------------------

func _go(next:String) -> void:
	settings_open=false
	game.menu(next)

func toggle_travel() -> void:
	settings_open=false
	if game.screen=='intro':
		travel_open=not travel_open
		game.refresh_picker()
	refresh()

func open_travel() -> void:
	if game.screen=='intro' and not travel_open:
		travel_open=true
		settings_open=false
		refresh()

func toggle_settings() -> void:
	settings_open=not settings_open
	refresh()

## A title or pause click that the bar or the settings panel takes, so it
## does not also start fishing.
func takes_click(at:Vector2) -> bool:
	for area: Control in [bar,settings]:
		if area.is_visible_in_tree() and area.get_global_rect().has_point(at): return true
	return false

# --- Play screen corner buttons ----------------------------------------------

func _corner_at(at:Vector2) -> String:
	if not corner.is_visible_in_tree(): return ''
	for id in _corner_buttons:
		var holder:Control=_corner_buttons[id]
		if holder.get_global_rect().grow(4).has_point(at): return id
	return ''

## Takes a play-screen press on a corner button, and its release, which acts.
## A locked mouse always fishes; a touch's mouse twin is one contact with it.
func route_play(e:InputEvent) -> bool:
	var channel:Vector3i
	var at:=Vector2.ZERO
	if e is InputEventScreenDrag:
		return _contacts.has(Vector3i(2,e.device,e.index))
	elif e is InputEventScreenTouch:
		channel=Vector3i(2,e.device,e.index)
		at=e.position
	elif e is InputEventMouseMotion:
		return _contacts.has(Vector3i(3,e.device,0))
	elif e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		channel=Vector3i(3,e.device,0)
		if e.pressed and game.pointer.mode=='locked' and e.device!=InputEvent.DEVICE_ID_EMULATION: return false
		at=e.position
	else:
		return false
	if e.is_canceled():
		# Only a contact this chrome owns ends here; a cancel of the fishing
		# hand or the pointer goes on to the game's own reset.
		if not _contacts.has(channel): return false
		_contacts.erase(channel)
		if _contacts.is_empty(): _armed=''
		return true
	if not e.is_pressed():
		if not _contacts.has(channel): return false
		_contacts.erase(channel)
		if _contacts.is_empty() and _armed!='':
			var chosen:=_armed
			_armed=''
			if _corner_at(at)==chosen or e is InputEventScreenTouch or e.device==InputEvent.DEVICE_ID_EMULATION:
				_act(chosen)
		return true
	if _contacts.has(channel): return true
	if game.pointer.down or game.f.phase not in ['idle','wait']: return false
	var id:=_corner_at(at)
	if id=='' and _contacts.is_empty(): return false
	_contacts[channel]=true
	if _armed=='': _armed=id
	return true

func reset_contacts() -> void:
	_contacts.clear()
	_armed=''

func _act(id:String) -> void:
	match id:
		'bag': game.menu('bag')
		'book': game.menu('book')
		'log': game.open_log()
		'sound_on':
			game.set_audio(not game.audible)
			refresh()
		'pause': game.menu('pause')

# --- Each frame --------------------------------------------------------------

func _bait_now() -> Array:
	var f=game.f
	if f.rig=='lure': return ['lure','루어']
	if f.minnow_equipped: return ['minnow','작은 물고기']
	var id:String=str(f.baits[f.bait]) if f.bait>=0 and f.bait<f.baits.size() else 'worm'
	return [id if id in ['worm','shrimp'] else 'worm','새우' if id=='shrimp' else '지렁이']

func _process(_dt:float) -> void:
	if game==null or not is_instance_valid(game): return
	var front: bool=bar.visible
	pill.visible=front and game.clock!=null
	if pill.visible:
		var said:String=game.conditions_text()
		if _pill_text.text!=said:
			_pill_text.text=said
			pill.reset_size()
		var pic:=icon(weather_now())
		if _pill_icon.texture!=pic: _pill_icon.texture=pic
	var status:Label=game.status
	if status!=null and game.screen in ['intro','pause']:
		# A notice (a save warning, a lost mouse) still shows, under the pill.
		var shown: bool=front and status.text!='물빛 산책     /     '+game.place_title()
		if status.visible!=shown: status.visible=shown
		_place_status(status,.13 if front else .055)
	elif status!=null:
		_place_status(status,.055)
	if game.screen=='play':
		var phase:String=game.f.phase
		var calm:bool=phase in ['idle','wait','charge','flight']
		corner.visible=true
		corner.modulate.a=1.0 if phase in ['idle','wait'] else .45
		chip.visible=calm
		if chip.visible:
			var now:=_bait_now()
			var rig:String=str(Rigs.info(game.f.rig).get('title',''))
			var said:String=now[1] if now[0]=='lure' or rig=='' else '%s  ·  %s' % [now[1],rig]
			if said!=_chip_said:
				_chip_said=said
				_chip_text.text=said
				_chip_icon.texture=icon(now[0])
				chip.accessibility_name='지금 미끼와 채비: '+said
		_place_lesson(phase)
	if _sound_icon!=null:
		var want:=icon('sound_on' if game.audible else 'sound_off')
		if _sound_icon.texture!=want: _sound_icon.texture=want

var _status_span:=NAN
func _place_status(status:Label, top:float) -> void:
	if is_nan(_status_span): _status_span=status.anchor_bottom-status.anchor_top
	if not is_equal_approx(status.anchor_top,top):
		# Bottom first when moving down, top first when moving up, so neither pushes the other.
		if top>status.anchor_top:
			status.anchor_bottom=top+_status_span
			status.anchor_top=top
		else:
			status.anchor_top=top
			status.anchor_bottom=top+_status_span

## The first lesson sits low in the middle, where the next move is made.
## Keep its backing out of the bail button without changing the hit target.
func _place_lesson(phase:String) -> void:
	var lesson:Label=game.lesson
	if lesson==null: return
	var up: bool=phase in ['bite','fight'] or (game.sign_prompt!=null and game.sign_prompt.visible)
	var canvas:=get_viewport_rect().size
	var low_y:=canvas.y-160.0
	var width:=minf(LESSON_WIDTH,canvas.x-2.0*LESSON_BAIL_GAP)
	var bail:Control=game.bail_control
	if not up and lesson.visible and bail.is_visible_in_tree():
		var bounds:=bail.get_global_rect()
		var available:=2.0*(bounds.position.x-LESSON_BAIL_GAP-canvas.x*.5)
		if available<width and low_y<bounds.end.y and low_y+44.0>bounds.position.y:
			# Include margins and the text outline. If it cannot fit beside the
			# bail button, keep the original width and vertical placement.
			var needed:=ceilf(lesson.get_minimum_size().x)+8.0
			if needed<=available:
				width=minf(width,needed)
	var top:=.17 if up else 1.0
	if not is_equal_approx(lesson.anchor_top,top):
		if top>lesson.anchor_top:
			lesson.anchor_bottom=top
			lesson.anchor_top=top
		else:
			lesson.anchor_top=top
			lesson.anchor_bottom=top
		lesson.offset_top=0.0 if up else -160.0
		lesson.offset_bottom=lesson.offset_top+44.0
	# Both edges follow the centre at a live window resize.
	if not is_equal_approx(lesson.anchor_right,.5):
		lesson.anchor_right=.5
	if not is_equal_approx(lesson.offset_left,-width*.5) or not is_equal_approx(lesson.offset_right,width*.5):
		lesson.offset_left=-width*.5
		lesson.offset_right=width*.5

## Shows what fits the screen the game is on.
func refresh() -> void:
	if game==null: return
	var screen:String=game.screen
	var points_title: bool=is_instance_valid(game._points_intro) and game._points_intro.visible
	var front: bool=screen in ['intro','pause'] and not points_title
	if screen!='intro': travel_open=false
	if not front: settings_open=false
	var cards: bool=screen=='pause' or travel_open
	_left_shade.visible=front
	_bottom_shade.visible=front
	var hero: bool=screen=='intro' and not cards and not settings_open and not points_title
	_subtitle.visible=hero
	start_button.visible=hero
	_first_step.visible=hero
	if hero:
		_subtitle.text='물빛 산책   ·   '+str(MapCatalog.find(game.map_id).get('region',''))
	bar.visible=front
	settings.visible=front and settings_open
	if settings.visible:
		_sound_button.text='소리 켜짐' if game.audible else '소리 꺼짐'
		_sound_button.icon=icon('sound_on' if game.audible else 'sound_off')
		_controls.text=game.hint.text
	(_bar_buttons['travel'] as Button).set_pressed_no_signal(cards)
	(_bar_buttons['settings'] as Button).set_pressed_no_signal(settings_open)
	var play: bool=screen=='play'
	corner.visible=play
	chip.visible=play and chip.visible
	if not play:
		chip.hide()
		reset_contacts()
	if game.picker!=null and front:
		game.picker.visible=cards and not settings_open
