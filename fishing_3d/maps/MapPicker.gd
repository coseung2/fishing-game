extends PanelContainer
## Destination picker on the title and pause screens, as cards: the chosen
## place in the middle on a sheet of paper, its neighbours beside it, and a
## button to fish there. Under the picture: < place >, its region,
## a few whole species names and how many of the total this save has caught.
## Under it, < part of the day > moves the clock to that period's outing
## hour, while the rod rests.
const FONT=preload('res://Gowun.ttf')
const Kit=preload('res://ui/Kit.gd')
const MapCatalog=preload('res://maps/MapCatalog.gd')
const GameClock=preload('res://scripts/fishing/GameClock.gd')
const Tides=preload('res://scripts/fishing/Tides.gd')
const Weathers=preload('res://scripts/fishing/Weathers.gd')
const Styles=preload('res://scripts/fishing/Styles.gd')
const CARD_WIDTH := 540.0
const CARD_SIDE_PAD := 16.0
const SPECIES_FONT_SIZE := 17
const SPECIES_EXAMPLES := 5
var game
var place_name:=Label.new()
var region:=Label.new()
var about:=Label.new()
var climate:=Label.new()
## How the place is fished and, by the sea, what the tide now means.
var way:=Label.new()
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
var _chosen_card:PanelContainer

static func card_art(id:String) -> Texture2D:
	var path:='res://ui/art/place_%s.webp' % id
	return load(path) if ResourceLoader.exists(path) else null

func _side_card(card:PanelContainer, thumb:TextureRect, title:Label, step:int) -> void:
	# A photograph print, its name written on the white below.
	var s:=Kit.roomy('slip',Vector2(8,8))
	card.add_theme_stylebox_override('panel',s)
	card.custom_minimum_size=Vector2(170,0)
	card.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	card.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	card.tooltip_text='이전 낚시터' if step<0 else '다음 낚시터'
	card.modulate=Color(.86,.86,.86)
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
	title.add_theme_color_override('font_color',Kit.INK)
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
	for b in [back,next]:
		b.add_theme_font_override('font',FONT)
		b.add_theme_font_size_override('font_size',34)
		b.custom_minimum_size=Vector2(64,64)
		b.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		b.focus_mode=Control.FOCUS_NONE
		Kit.dress(b,'disc')
	back.text='<'
	next.text='>'
	back.tooltip_text='이전 낚시터'
	next.tooltip_text='다음 낚시터'
	back.pressed.connect(func(): game.choose_place(-1))
	next.pressed.connect(func(): game.choose_place(1))
	_side_card(prev_card,_prev_thumb,_prev_name,-1)
	_side_card(next_card,_next_thumb,_next_name,1)
	# The chosen place: picture, name, region, fish and hour, on one sheet.
	var main:=PanelContainer.new()
	main.name='ChosenPlace'
	_chosen_card=main
	var chosen_style:=Kit.roomy('paper',Vector2(CARD_SIDE_PAD,14))
	main.add_theme_stylebox_override('panel',chosen_style)
	main.custom_minimum_size=Vector2(CARD_WIDTH,0)
	main.size_flags_vertical=Control.SIZE_SHRINK_END
	var info:=VBoxContainer.new()
	info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	info.alignment=BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override('separation',5)
	main.add_child(info)
	row.add_child(back)
	row.add_child(prev_card)
	row.add_child(main)
	row.add_child(next_card)
	row.add_child(next)
	_thumb.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	_thumb.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_thumb.custom_minimum_size=Vector2(300,150)
	_thumb.mouse_filter=Control.MOUSE_FILTER_IGNORE
	info.add_child(_thumb)
	for l in [place_name,region,about,way,climate,fish]:
		l.add_theme_font_override('font',FONT)
		l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		info.add_child(l)
	place_name.add_theme_font_override('font',Kit.BOLD)
	# Only split between the count and examples, never inside an example.
	fish.autowrap_mode=TextServer.AUTOWRAP_OFF
	fish.max_lines_visible=2
	var hour_row:=HBoxContainer.new()
	hour_row.alignment=BoxContainer.ALIGNMENT_CENTER
	hour_row.add_theme_constant_override('separation',10)
	info.add_child(hour_row)
	for b in [earlier,later]:
		b.add_theme_font_override('font',FONT)
		b.add_theme_font_size_override('font_size',18)
		b.custom_minimum_size=Vector2(44,44)
		b.focus_mode=Control.FOCUS_NONE
		Kit.dress(b,'wood',Vector2(8,4))
	earlier.text='<'
	later.text='>'
	earlier.tooltip_text='이른 시간대'
	later.tooltip_text='늦은 시간대'
	earlier.pressed.connect(func(): game.choose_outing(-1))
	later.pressed.connect(func(): game.choose_outing(1))
	hour.add_theme_font_override('font',FONT)
	hour.add_theme_font_size_override('font_size',17)
	hour.add_theme_color_override('font_color',Kit.INK)
	hour.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	hour_row.add_child(earlier)
	hour_row.add_child(hour)
	hour_row.add_child(later)
	place_name.add_theme_font_size_override('font_size',26)
	place_name.add_theme_color_override('font_color',Kit.INK)
	region.add_theme_font_size_override('font_size',16)
	region.add_theme_color_override('font_color',Kit.GOLD)
	about.add_theme_font_size_override('font_size',15)
	about.add_theme_color_override('font_color',Kit.INK_SOFT)
	about.max_lines_visible=2
	way.name='Way'
	way.add_theme_font_size_override('font_size',15)
	way.add_theme_color_override('font_color',Kit.INK)
	way.max_lines_visible=4
	climate.add_theme_font_size_override('font_size',14)
	climate.add_theme_color_override('font_color',Kit.INK_SOFT)
	climate.max_lines_visible=2
	fish.add_theme_font_size_override('font_size',SPECIES_FONT_SIZE)
	fish.add_theme_color_override('font_color',Kit.INK_SOFT)
	go.name='FishHere'
	go.text='이곳에서 낚시하기'
	go.focus_mode=Control.FOCUS_NONE
	go.custom_minimum_size=Vector2(0,52)
	go.add_theme_font_override('font',FONT)
	go.add_theme_font_size_override('font_size',22)
	go.add_theme_color_override('font_color',Kit.CREAM)
	go.add_theme_color_override('font_hover_color',Color('ffffff'))
	Kit.dress(go,'leather')
	go.tooltip_text='클릭 또는 Enter'
	# Not a control of its own: a click here, like one on the chosen card or
	# the scene, is the title screen's start (Lake's global click).
	go.mouse_filter=Control.MOUSE_FILTER_IGNORE
	info.add_child(go)
	refresh()

## The parts that take a click themselves: the arrows and the side cards.
func takes_click(at:Vector2) -> bool:
	if not is_visible_in_tree(): return false
	for part: Control in [back,next,earlier,later,prev_card,next_card]:
		if part.is_visible_in_tree() and part.get_global_rect().has_point(at): return true
	return false

## A click that starts fishing at the chosen place: on its own card, clear of
## the arrows for the hour.
func starts_at(at:Vector2) -> bool:
	return not takes_click(at) and _chosen_card.get_global_rect().has_point(at)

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
	var here: bool=id==game.map_id
	region.text=place.region+('   지금 있는 곳' if here else '   가는 중' if game._start_when_ready else '')
	go.text='이곳에서 낚시하기' if here else '이곳으로 이동하기'
	about.text=str(place.get('about',''))
	way.text=_way_text(id)
	way.visible=not way.text.is_empty()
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

func _way_text(id: String) -> String:
	var said:=PackedStringArray()
	if Styles.has_style(id): said.append(str(Styles.STYLES[id].tip))
	var clock=game.get('clock')
	var stage: String='' if clock==null else Tides.stage_at(id,clock.minute)
	if Tides.ABOUT.has(stage): said.append('%s: %s' % [Tides.word(stage),Tides.ABOUT[stage]])
	return '\n'.join(said)

## The part of the day and the hour the clock is at, the tide there at a sea
## place, and how to change it, kept short enough to fit between the arrows
## without widening the panel (about 370 px at this size with the tide).
func _hour_line(resting: bool) -> String:
	var clock=game.get('clock')
	if clock==null: return ''
	var now:='시간대 %s  %s' % [GameClock.WORDS[clock.period()],clock.text()]
	var tide:=Tides.word(Tides.stage_at(chosen(),clock.minute))
	if not tide.is_empty(): now+='  '+tide
	return now+('  [ ↑ ↓ ]' if resting else '  채비 거둔 뒤 변경')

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
