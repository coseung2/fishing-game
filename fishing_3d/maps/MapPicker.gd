extends PanelContainer
## Destination picker on the title and pause screens, as cards: the chosen
## place in the middle in an amber outline, its neighbours beside it, and a
## button to fish there. Under the picture: < place >, its region,
## a few whole species names and how many of the total this save has caught.
## Under it, < part of the day > moves the clock to that period's outing
## hour, while the rod rests.
const FONT=preload('res://Gowun.ttf')
const MapCatalog=preload('res://maps/MapCatalog.gd')
const GameClock=preload('res://scripts/fishing/GameClock.gd')
const Tides=preload('res://scripts/fishing/Tides.gd')
const Weathers=preload('res://scripts/fishing/Weathers.gd')
const CARD_WIDTH := 540.0
const CARD_SIDE_PAD := 16.0
const SPECIES_FONT_SIZE := 17
const SPECIES_EXAMPLES := 5
var game
var place_name:=Label.new()
var region:=Label.new()
var about:=Label.new()
var climate:=Label.new()
var fish:=Label.new()
var back:=Button.new()
var next:=Button.new()
var hour:=Label.new()
var earlier:=Button.new()
var later:=Button.new()

## Neighbouring places, shown as small cards beside the chosen one.
var prev_card:=PanelContainer.new()
var next_card:=PanelContainer.new()
var _prev_thumb:=TextureRect.new()
var _next_thumb:=TextureRect.new()
var _prev_name:=Label.new()
var _next_name:=Label.new()
var _thumb:=TextureRect.new()
## Starts fishing at the chosen place, like Enter or a click on the scene.
var go:=Button.new()

static func card_art(id:String) -> Texture2D:
	var path:='res://ui/art/place_%s.webp' % id
	return load(path) if ResourceLoader.exists(path) else null

static func _glass(radius:int, alpha:float, border:Color, width:=1) -> StyleBoxFlat:
	var s:=StyleBoxFlat.new()
	s.bg_color=Color(Color('07181d'),alpha)
	s.border_color=border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.shadow_color=Color(0,0,0,.32)
	s.shadow_size=14
	s.shadow_offset=Vector2(0,5)
	s.anti_aliasing=true
	return s

func _side_card(card:PanelContainer, thumb:TextureRect, title:Label, step:int) -> void:
	var s:=_glass(16,.55,Color(1,1,1,.16))
	s.set_content_margin_all(8)
	card.add_theme_stylebox_override('panel',s)
	card.custom_minimum_size=Vector2(170,0)
	card.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	card.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	card.tooltip_text='이전 낚시터' if step<0 else '다음 낚시터'
	card.modulate=Color(1,1,1,.82)
	var stack:=VBoxContainer.new()
	stack.add_theme_constant_override('separation',6)
	stack.mouse_filter=Control.MOUSE_FILTER_IGNORE
	card.add_child(stack)
	thumb.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb.custom_minimum_size=Vector2(154,77)
	thumb.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stack.add_child(thumb)
	title.add_theme_font_override('font',FONT)
	title.add_theme_font_size_override('font_size',17)
	title.add_theme_color_override('font_color',Color('fff4dd'))
	title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	title.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stack.add_child(title)
	card.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
			game.choose_place(step)
			card.accept_event())

func setup(owner_game) -> void:
	game=owner_game
	name='MapPicker'
	anchor_left=.5
	anchor_right=.5
	anchor_top=1
	anchor_bottom=1
	offset_left=-520
	offset_right=520
	offset_top=-520
	# Long species lists wrap upward, never past the bottom of the screen.
	grow_vertical=Control.GROW_DIRECTION_BEGIN
	grow_horizontal=Control.GROW_DIRECTION_BOTH
	# Above the glass bar of the title and pause screens.
	offset_bottom=-112
	var style:=StyleBoxEmpty.new()
	add_theme_stylebox_override('panel',style)
	var row:=HBoxContainer.new()
	row.add_theme_constant_override('separation',12)
	row.alignment=BoxContainer.ALIGNMENT_CENTER
	add_child(row)
	var arrow:=_glass(32,.6,Color(1,1,1,.2))
	arrow.shadow_size=6
	var arrow_lit:=arrow.duplicate() as StyleBoxFlat
	arrow_lit.border_color=Color('d68917')
	for b in [back,next]:
		b.add_theme_font_override('font',FONT)
		b.add_theme_font_size_override('font_size',34)
		b.custom_minimum_size=Vector2(64,64)
		b.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		b.focus_mode=Control.FOCUS_NONE
		b.add_theme_stylebox_override('normal',arrow)
		b.add_theme_stylebox_override('hover',arrow_lit)
		b.add_theme_stylebox_override('pressed',arrow_lit)
		b.add_theme_stylebox_override('focus',StyleBoxEmpty.new())
		b.add_theme_color_override('font_color',Color('fff4dd'))
	back.text='<'
	next.text='>'
	back.tooltip_text='이전 낚시터'
	next.tooltip_text='다음 낚시터'
	back.pressed.connect(func(): game.choose_place(-1))
	next.pressed.connect(func(): game.choose_place(1))
	_side_card(prev_card,_prev_thumb,_prev_name,-1)
	_side_card(next_card,_next_thumb,_next_name,1)
	# The chosen place: picture, name, region, fish and hour, in amber outline.
	var main:=PanelContainer.new()
	main.name='ChosenPlace'
	var chosen_style:=_glass(20,.78,Color('d68917'),3)
	chosen_style.content_margin_left=CARD_SIDE_PAD
	chosen_style.content_margin_right=CARD_SIDE_PAD
	chosen_style.content_margin_top=10
	chosen_style.content_margin_bottom=10
	main.add_theme_stylebox_override('panel',chosen_style)
	main.custom_minimum_size=Vector2(CARD_WIDTH,0)
	main.size_flags_vertical=Control.SIZE_SHRINK_END
	var info:=VBoxContainer.new()
	info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	info.alignment=BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override('separation',3)
	main.add_child(info)
	row.add_child(back)
	row.add_child(prev_card)
	row.add_child(main)
	row.add_child(next_card)
	row.add_child(next)
	_thumb.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	_thumb.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_thumb.custom_minimum_size=Vector2(300,140)
	_thumb.mouse_filter=Control.MOUSE_FILTER_IGNORE
	info.add_child(_thumb)
	for l in [place_name,region,about,climate,fish]:
		l.add_theme_font_override('font',FONT)
		l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		info.add_child(l)
	# Only split between the count and examples, never inside an example.
	fish.autowrap_mode=TextServer.AUTOWRAP_OFF
	fish.max_lines_visible=2
	var hour_row:=HBoxContainer.new()
	hour_row.alignment=BoxContainer.ALIGNMENT_CENTER
	hour_row.add_theme_constant_override('separation',10)
	info.add_child(hour_row)
	var small:=_glass(14,.4,Color(1,1,1,.18))
	small.shadow_size=0
	for b in [earlier,later]:
		b.add_theme_font_override('font',FONT)
		b.add_theme_font_size_override('font_size',18)
		b.custom_minimum_size=Vector2(44,44)
		b.focus_mode=Control.FOCUS_NONE
		b.add_theme_stylebox_override('normal',small)
		b.add_theme_stylebox_override('hover',small)
		b.add_theme_stylebox_override('pressed',small)
		b.add_theme_stylebox_override('focus',StyleBoxEmpty.new())
	earlier.text='<'
	later.text='>'
	earlier.tooltip_text='이른 시간대'
	later.tooltip_text='늦은 시간대'
	earlier.pressed.connect(func(): game.choose_outing(-1))
	later.pressed.connect(func(): game.choose_outing(1))
	hour.add_theme_font_override('font',FONT)
	hour.add_theme_font_size_override('font_size',17)
	hour.add_theme_color_override('font_color',Color('fff4dd'))
	hour.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	hour_row.add_child(earlier)
	hour_row.add_child(hour)
	hour_row.add_child(later)
	place_name.add_theme_font_size_override('font_size',26)
	place_name.add_theme_color_override('font_color',Color('fff4dd'))
	region.add_theme_font_size_override('font_size',16)
	region.add_theme_color_override('font_color',Color('ffd38c'))
	about.add_theme_font_size_override('font_size',15)
	about.add_theme_color_override('font_color',Color('e5eee9'))
	about.max_lines_visible=2
	climate.add_theme_font_size_override('font_size',14)
	climate.add_theme_color_override('font_color',Color('9fd8cf'))
	climate.max_lines_visible=2
	fish.add_theme_font_size_override('font_size',SPECIES_FONT_SIZE)
	fish.add_theme_color_override('font_color',Color('dce9e5'))
	go.name='FishHere'
	go.text='이곳에서 낚시하기'
	go.focus_mode=Control.FOCUS_NONE
	go.custom_minimum_size=Vector2(0,52)
	go.add_theme_font_override('font',FONT)
	go.add_theme_font_size_override('font_size',22)
	go.add_theme_color_override('font_color',Color('fffaf0'))
	go.add_theme_color_override('font_hover_color',Color('ffffff'))
	var go_style:=StyleBoxFlat.new()
	go_style.bg_color=Color('d68917')
	go_style.border_color=Color('f2b552')
	go_style.set_border_width_all(2)
	go_style.border_width_bottom=4
	go_style.set_corner_radius_all(16)
	go_style.anti_aliasing=true
	var go_lit:=go_style.duplicate() as StyleBoxFlat
	go_lit.bg_color=Color('e59a26')
	go.add_theme_stylebox_override('normal',go_style)
	go.add_theme_stylebox_override('hover',go_lit)
	go.add_theme_stylebox_override('pressed',go_lit)
	go.add_theme_stylebox_override('focus',StyleBoxEmpty.new())
	go.tooltip_text='클릭 또는 Enter'
	# Not a control of its own: a click here, like one on the chosen card or
	# the scene, is the title screen's start (Lake's global click).
	go.mouse_filter=Control.MOUSE_FILTER_IGNORE
	info.add_child(go)
	refresh()

## The parts that take a click themselves: the arrows and the side cards.
## A click anywhere else, the chosen card included, starts fishing there.
func takes_click(at:Vector2) -> bool:
	if not is_visible_in_tree(): return false
	for part: Control in [back,next,earlier,later,prev_card,next_card]:
		if part.is_visible_in_tree() and part.get_global_rect().has_point(at): return true
	return false

## The place that Enter or a click will start at, which may still be building.
func chosen() -> String:
	if game==null: return MapCatalog.DEFAULT
	return game._travel_to if game._travel_to!='' else game.map_id

func refresh() -> void:
	if game==null: return
	var id:=chosen()
	var place:=MapCatalog.find(id)
	var i:=MapCatalog.index_of(id)
	place_name.text='%s     %d / %d' % [place.title,i+1,MapCatalog.PLACES.size()]
	_thumb.texture=card_art(id)
	var ids:=MapCatalog.ids()
	var before:String=ids[posmod(i-1,ids.size())]
	var after:String=ids[posmod(i+1,ids.size())]
	_prev_thumb.texture=card_art(before)
	_next_thumb.texture=card_art(after)
	_prev_name.text=str(MapCatalog.find(before).get('title',''))
	_next_name.text=str(MapCatalog.find(after).get('title',''))
	region.text=place.region+('   불러오는 중' if id!=game.map_id else '')+'   좌우 방향키로 이동'
	about.text=str(place.get('about',''))
	var weather_now: String=''
	if id==game.map_id and game.get('weather')!=null:
		weather_now='현재 날씨 %s  ' % Weathers.word(game.weather.current)
	climate.text=weather_now+Weathers.climate_text(id)
	fish.text=_species_line(id)
	var angler=game.get('f')
	var resting: bool=angler==null or angler.phase=='idle'
	earlier.disabled=not resting
	later.disabled=not resting
	hour.text=_hour_line(resting)

## The part of the day and the hour the clock is at, the tide there at a sea
## place, and how to change it, kept short enough to fit between the arrows
## without widening the panel (about 370 px at this size with the tide).
func _hour_line(resting: bool) -> String:
	var clock=game.get('clock')
	if clock==null: return ''
	var now:='시간대 %s  %s' % [GameClock.WORDS[clock.period()],clock.text()]
	var tide:=Tides.word(Tides.stage_at(chosen(),clock.minute))
	if not tide.is_empty(): now+='  '+tide
	return now+('  위아래 키로 변경' if resting else '  채비 거둔 뒤 변경')

## Count all catchable rows; show only complete examples that fit the card.
func _species_line(id:String) -> String:
	var weights:Array=game.catchable_species_weights(MapCatalog.find(id).get('species',[]))
	var caught_ids:={}
	for rec in game.catch_view(): caught_ids[int(rec.id)]=true
	var names:=PackedStringArray()
	var caught:=0
	var total:=0
	for row in game.f.catalog.size():
		if not weights.is_empty() and (row>=weights.size() or int(weights[row])<=0): continue
		total+=1
		if caught_ids.has(row): caught+=1
		var fish_name:String=game.f.catalog[row].name
		if not names.has(fish_name): names.append(fish_name)

	if total==0: return '낚이는 물고기 없음'
	var count:='낚이는 물고기   발견 %d / %d종' % [caught,total]
	var examples:=PackedStringArray()
	var details:=''
	# Budget from the card minimum, not the Label's size before its first layout.
	var available:=CARD_WIDTH-2.0*CARD_SIDE_PAD-8.0
	for fish_name in names:
		examples.append(fish_name)
		var more:=total-examples.size()
		var line:=', '.join(examples)
		if more>0: line+=' 외 %d종' % more
		if FONT.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,SPECIES_FONT_SIZE).x>available:
			examples.remove_at(examples.size()-1)
			continue
		details=line
		if examples.size()==SPECIES_EXAMPLES: break
	return count if details.is_empty() else count+'\n'+details
