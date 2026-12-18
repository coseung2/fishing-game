extends PanelContainer
## Destination picker on the title and pause screens: < place >, its region,
## the species that bite there and how many of them this save has caught.
const FONT=preload('res://Gowun.ttf')
const MapCatalog=preload('res://maps/MapCatalog.gd')
var game
var place_name:=Label.new()
var region:=Label.new()
var fish:=Label.new()
var back:=Button.new()
var next:=Button.new()

func setup(owner_game) -> void:
	game=owner_game
	name='MapPicker'
	anchor_left=.5
	anchor_right=.5
	anchor_top=1
	anchor_bottom=1
	offset_left=-330
	offset_right=330
	offset_top=-150
	offset_bottom=-24
	var style:=StyleBoxFlat.new()
	style.bg_color=Color('0b1d22d0')
	style.border_color=Color('ffd38c66')
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left=12
	style.content_margin_right=12
	style.content_margin_top=8
	style.content_margin_bottom=8
	add_theme_stylebox_override('panel',style)
	var row:=HBoxContainer.new()
	row.add_theme_constant_override('separation',12)
	add_child(row)
	for b in [back,next]:
		b.add_theme_font_override('font',FONT)
		b.add_theme_font_size_override('font_size',34)
		b.custom_minimum_size=Vector2(64,64)
		b.focus_mode=Control.FOCUS_NONE
	back.text='<'
	next.text='>'
	back.tooltip_text='이전 낚시터'
	next.tooltip_text='다음 낚시터'
	back.pressed.connect(func(): game.choose_place(-1))
	next.pressed.connect(func(): game.choose_place(1))
	var info:=VBoxContainer.new()
	info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	info.alignment=BoxContainer.ALIGNMENT_CENTER
	row.add_child(back)
	row.add_child(info)
	row.add_child(next)
	for l in [place_name,region,fish]:
		l.add_theme_font_override('font',FONT)
		l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		info.add_child(l)
	place_name.add_theme_font_size_override('font_size',27)
	place_name.add_theme_color_override('font_color',Color('fff4dd'))
	region.add_theme_font_size_override('font_size',17)
	region.add_theme_color_override('font_color',Color('ffd38c'))
	fish.add_theme_font_size_override('font_size',16)
	fish.add_theme_color_override('font_color',Color('cfe3e0'))
	refresh()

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
	region.text=place.region+('     ·     불러오는 중' if id!=game.map_id else '')+'     ·     좌우 방향키로 이동'
	fish.text=_species_line(id)

## Species that bite at the place, marking the ones this save already holds.
func _species_line(id:String) -> String:
	var weights:Array=game.catchable_species_weights(MapCatalog.find(id).get('species',[]))
	var names:=[]
	var caught:=0
	var total:=0
	for row in game.f.catalog.size():
		if not weights.is_empty() and (row>=weights.size() or int(weights[row])<=0): continue
		total+=1
		var seen:=false
		for rec in game.catch_view():
			if int(rec.id)==row:
				seen=true
				break
		if seen: caught+=1
		names.append(game.f.catalog[row].name)
	return '낚이는 물고기 %d / %d 발견   ·   %s' % [caught,total,'  ·  '.join(names)]
