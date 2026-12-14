extends Control
const FONT=preload('res://Gowun.ttf')
const GOLD=Color('ffdc94')
const ICE=Color('ddf5ed')
const INK=Color('0c1b20eb')
var game
var dragging=false
var hover=-1
var busy=false
var note=''
var active_record=false
var snap_name=''
func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_IGNORE
	hide()
func open(best):
	active_record=best
	dragging=false
	note=''
	hover=-1
	show()
	queue_redraw()
func label_at(x,y,s,px,col):
	var width=FONT.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	var at=Vector2(x-width*.5,y)
	draw_string_outline(FONT,at,s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,4,Color('09161b77'))
	draw_string(FONT,at,s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,col)
func rect(i): return Rect2(size.x*.5-353+i*179,size.y-96,169,56)
func _draw():
	if not visible or not game or game.pending.is_empty(): return
	var r=game.pending
	var x=size.x*.5
	for i in 80:
		var alpha=.76*pow(1.-i/80.,1.45)
		draw_rect(Rect2(0,i*2.5,size.x,2.7),Color(.02,.07,.09,alpha))
		draw_rect(Rect2(0,size.y-(i+1)*3.5,size.x,3.7),Color(.02,.07,.09,alpha))
	var fish=game.f.catalog[int(r.id)]
	var rarity={'common':'일반','uncommon':'고급','rare':'희귀'}.get(fish.rarity,'일반')
	label_at(x,52,rarity+('     /     개인 최고 길이' if active_record else ''),21,GOLD)
	label_at(x,111,fish.name,45,Color.WHITE)
	var weight='%.2f kg'%(r.grams/1000.) if r.grams>=1000 else '%d g'%r.grams
	label_at(x,size.y-174,'%.1f cm      /      '%r.cm+weight,34,Color.WHITE)
	label_at(x,size.y-127,'드래그  회전      휠  확대      더블클릭  원위치' if note=='' else note,19,ICE)
	for i in 4:
		var style=StyleBoxFlat.new()
		style.bg_color=Color('23574f') if hover==i else INK
		style.border_color=GOLD if hover==i else Color('bed2c96e')
		style.set_border_width_all(1)
		style.set_corner_radius_all(12)
		draw_style_box(style,rect(i))
		var pos=rect(i).get_center()
		label_at(pos.x,pos.y+8,['1   보관','2   방생','3   수족관','P   사진 저장'][i],22,GOLD if i==2 else ICE)
func handle(e):
	if busy: return
	var choice=-1
	if e is InputEventKey and e.pressed and not e.echo:
		choice=[KEY_1,KEY_2,KEY_3,KEY_P].find(e.physical_keycode)
	if e is InputEventMouseMotion:
		hover=-1
		for i in 4:
			if rect(i).has_point(e.position): hover=i
		if dragging:
			game.landing.angle.x+=e.relative.x*.009
			game.landing.angle.y=clampf(game.landing.angle.y+e.relative.y*.008,-1.4,1.4)
		queue_redraw()
	if e is InputEventMouseButton:
		if e.button_index==MOUSE_BUTTON_LEFT:
			dragging=e.pressed
			if e.pressed:
				for i in 4:
					if rect(i).has_point(e.position): choice=i
				if e.double_click:
					game.landing.zoom=1
					game.landing.angle=Vector2.ZERO
		if e.pressed and e.button_index in [4,5]:
			game.landing.zoom=clampf(game.landing.zoom*(1.11 if e.button_index==4 else .9),.55,1.85)
	if choice==3: photo()
	elif choice>=0: game.decide(['bag','release','tank'][choice])
func photo():
	busy=true
	dragging=false
	hide()
	await RenderingServer.frame_post_draw
	var image=get_viewport().get_texture().get_image()
	snap_name='Sanbit-%d-%d.png'%[int(game.pending.id),Time.get_ticks_msec()]
	if OS.has_feature('web'):
		JavaScriptBridge.download_buffer(image.save_png_to_buffer(),snap_name,'image/png')
		note='PNG 다운로드 요청 · 브라우저 다운로드 확인'
	else:
		var path=OS.get_system_dir(OS.SYSTEM_DIR_PICTURES).path_join(snap_name)
		note='사진 폴더에 저장했습니다' if image.save_png(path)==OK else '사진 저장 실패'
	busy=false
	show()
	queue_redraw()
