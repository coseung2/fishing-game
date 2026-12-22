extends Control
const FONT=preload('res://Gowun.ttf')
const SEA=Color('34b39a')
const SUN=Color('d68917')
const RED=Color('ee6281')
const DARK=Color('07181de3')
const WHITE=Color('f5f6ed')
const FAINT=Color('ffffff47')
var game
var history=[]
var elapsed=0.0
var box=StyleBoxFlat.new()
var depth_label:=Label.new()
## The outing's hour, part of the day and weather, in the top left corner, where
## the play screen shows nothing else.
var conditions_label:=Label.new()
## The place's name over that line, and a picture of the weather beside both.
var place_label:=Label.new()
var weather_icon:=TextureRect.new()
## Left and right click cards beside the line gauge, while a fish bites or pulls.
var _mouse_left:Texture2D=load('res://ui/art/icon_mouse_left.png')
var _mouse_right:Texture2D=load('res://ui/art/icon_mouse_right.png')
var card_box:=StyleBoxFlat.new()
var card_lit:=StyleBoxFlat.new()
func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_IGNORE
	box.bg_color=DARK
	box.set_corner_radius_all(14)
	depth_label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	depth_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	depth_label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	depth_label.add_theme_font_override('font',FONT)
	depth_label.add_theme_font_size_override('font_size',21)
	depth_label.add_theme_color_override('font_color',WHITE)
	depth_label.add_theme_stylebox_override('normal',box)
	depth_label.accessibility_name='찌 아래 추정 수심'
	depth_label.accessibility_live=DisplayServer.LIVE_POLITE
	depth_label.hide()
	add_child(depth_label)
	depth_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	depth_label.offset_left=-144
	depth_label.offset_right=144
	depth_label.offset_top=-93
	depth_label.offset_bottom=-47
	conditions_label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	conditions_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
	conditions_label.vertical_alignment=VERTICAL_ALIGNMENT_BOTTOM
	conditions_label.add_theme_font_override('font',FONT)
	conditions_label.add_theme_font_size_override('font_size',18)
	conditions_label.add_theme_color_override('font_color',WHITE)
	# A glass pill: the place on top, the hour and weather under it.
	var pill:=StyleBoxFlat.new()
	pill.bg_color=Color('07181db8')
	pill.border_color=Color(1,1,1,.18)
	pill.set_border_width_all(1)
	pill.set_corner_radius_all(18)
	pill.shadow_color=Color(0,0,0,.28)
	pill.shadow_size=6
	pill.shadow_offset=Vector2(0,3)
	pill.content_margin_left=58
	pill.content_margin_right=16
	pill.content_margin_bottom=8
	pill.anti_aliasing=true
	conditions_label.add_theme_stylebox_override('normal',pill)
	conditions_label.accessibility_name='시각과 날씨와 물때'
	conditions_label.hide()
	add_child(conditions_label)
	conditions_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	conditions_label.offset_left=18
	conditions_label.offset_right=400
	conditions_label.offset_top=16
	conditions_label.offset_bottom=74
	place_label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	place_label.add_theme_font_override('font',FONT)
	place_label.add_theme_font_size_override('font_size',15)
	place_label.add_theme_color_override('font_color',Color('ffd38c'))
	conditions_label.add_child(place_label)
	place_label.position=Vector2(58,7)
	place_label.size=Vector2(320,20)
	weather_icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
	weather_icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	weather_icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	conditions_label.add_child(weather_icon)
	weather_icon.position=Vector2(10,9)
	weather_icon.size=Vector2(40,40)
	for card in [card_box,card_lit]:
		card.bg_color=DARK
		card.set_corner_radius_all(16)
		card.anti_aliasing=true
	card_box.border_color=Color(1,1,1,.16)
	card_box.set_border_width_all(1)
	card_lit.border_color=SUN
	card_lit.set_border_width_all(3)
func _process(dt):
	# Expose the estimate only during the wait after splash.
	var show_depth:=false
	if visible and game and game.f.phase=='wait':
		var sample: float=game.f.cast_depth_m
		show_depth=is_finite(sample) and sample>0.0
	if show_depth!=depth_label.visible:
		depth_label.text='찌 아래 수심 약 %.1f m'%game.f.cast_depth_m if show_depth else ''
		depth_label.visible=show_depth
	# The tug fight (Angling.tug_mode) shows its bottom gauge alone.
	var show_conditions:bool=visible and game!=null and game.screen=='play' and not (game.f.phase=='fight' and game.f.tug!=null)
	if show_conditions:
		var said:String=game.conditions_text()
		if conditions_label.text!=said: conditions_label.text=said
		var where:String=game.place_title()
		if place_label.text!=where: place_label.text=where
		var sky:String=game.chrome.weather_now() if game.get('chrome')!=null else 'sun'
		var pic:Texture2D=load('res://ui/art/icon_%s.png' % sky)
		if weather_icon.texture!=pic: weather_icon.texture=pic
	if show_conditions!=conditions_label.visible: conditions_label.visible=show_conditions
	if not visible or not game: return
	if game.f.phase=='fight':
		elapsed+=dt
		if elapsed>=.05:
			elapsed=fmod(elapsed,.05)
			history.append(clampf(game.f.state.tension/106.4,0,1))
			if history.size()>81: history.pop_front()
	else: history.clear()
	queue_redraw()
func text(c,s,px=20):
	var width=FONT.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	draw_string(FONT,c+Vector2(-width*.5,px*.34),s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,WHITE)
func arc(c,r,v,color,w=5):
	draw_arc(c,r,-PI*.5,PI*1.5,80,DARK,w+4,true)
	if v>0: draw_arc(c,r,-PI*.5,-PI*.5+TAU*minf(1,v),80,color,w,true)
func line(a,b,col,w=2): draw_line(a,b,col,w,true)
func fish(c,col):
	var points=PackedVector2Array()
	for pt in [Vector2(-7,0),Vector2(0,-7),Vector2(9,-6),Vector2(16,0),Vector2(9,6),Vector2(0,7)]: points.append(c+pt)
	draw_colored_polygon(PackedVector2Array([c+Vector2(-6,0),c+Vector2(-16,-8),c+Vector2(-16,8)]),col)
	draw_colored_polygon(points,col)
	draw_circle(c+Vector2(9,-1),1.8,DARK)
func mouse(c,col,right=false):
	draw_rect(Rect2(c-Vector2(9,14),Vector2(18,28)),WHITE,false,2,true)
	draw_rect(Rect2(c+Vector2(1 if right else -7,-12),Vector2(6,11)),col)
	line(c+Vector2(0,-13),c,WHITE)
	line(c+Vector2(-9,0),c+Vector2(9,0),WHITE)
func arrow(c,d):
	var tip=c+d*16
	line(c-d*16,tip,WHITE,4)
	for s in [-1,1]: line(tip,tip-d*12+d.orthogonal()*10*s,WHITE,4)
## What the last frame drew of the bite and fight teaching, for the UI preview's input check:
## the lesson's cards, mouse and words, and the timing ring, the move arrow and
## the check mark. "tug" is true where the tug fight left all of them out.
var drawn:={}
func _draw():
	if not game: return
	var f=game.f
	var c=size*.5
	var bottom=Vector2(c.x,size.y-70)
	var phase=f.phase
	var t=Time.get_ticks_msec()*.001
	var lesson: bool=phase in ['bite','fight'] and game.needs_lesson()
	drawn={'phase':phase,'lesson':lesson,'cards':false,'ring_mouse':false,'words':false,'ring':false,'arrow':false,'check':false,'tug':false}
	if phase=='idle':
		var offered: bool=game._can_open_shop()
		if game.expire>0:
			if offered: bottom.y=size.y-34
			var msg=game.message.text
			var w=FONT.get_string_size(msg,HORIZONTAL_ALIGNMENT_LEFT,-1,21).x+48
			draw_style_box(box,Rect2(bottom-Vector2(w/2,22),Vector2(w,46)))
			text(bottom,msg,21)
		elif not offered:
			draw_circle(bottom,23,DARK)
			if game.w.shore(game.p.position.x,game.p.position.z)>6: text(bottom,'R')
			else: mouse(bottom,SEA)
		return
	if phase=='charge':
		var start=c+Vector2(-165,98)
		line(start,start+Vector2(330,0),DARK,16)
		line(start,start+Vector2(330*f.power,0),SEA,10)
		for i in 11: line(start+Vector2(33*i,-8),start+Vector2(33*i,-13),WHITE,2)
		var handle=start+Vector2(330*f.power,0)
		draw_circle(handle,7,WHITE)
		draw_style_box(box,Rect2(handle-Vector2(44,58),Vector2(88,36)))
		text(handle-Vector2(0,41),'%.1f m'%(14+12*f.power))
		return
	# The tug fight (Angling.tug_mode) has no strike window and no timed moves,
	# so no ring, arrow, check or cards at the bite or in the fight, even in the
	# first lesson: its own gauge (TugGauge) draws the fight, and the lesson
	# line gives the keys.
	if (phase=='bite' and f.tug_mode) or (phase=='fight' and f.tug!=null):
		drawn["tug"]=true
		return
	var marker=c
	var cam=game.p.eye
	if not cam.is_position_behind(f.bob): marker=cam.unproject_position(f.bob).clamp(Vector2(82,104),size-Vector2(82,190))
	if phase=='flight': arc(marker,15,f.timer/.64,WHITE,3)
	if phase=='wait':
		for i in 2:
			var v=fmod(t*.72+i*.5,1.)
			draw_arc(marker,13+28*v,0,TAU,52,Color(WHITE,1-v),2,true)
	if phase=='bite':
		var v=1-f.timer/(6. if f.beginner else 2.4)
		var q=marker-Vector2(0,60)
		draw_circle(q,29,DARK)
		arc(q,34,v,RED if v<.32 else SUN,7)
		drawn["ring"]=true
		# The mouse inside the ring is part of the first lesson's teaching.
		if lesson:
			mouse(q,WHITE,true)
			drawn["ring_mouse"]=true
		draw_arc(q,41+sin(t*11)*5,0,TAU,70,WHITE,2,true)
		# Words only while the first lesson runs; after it the ring says enough.
		if lesson:
			var wording: String = game.bite_pointer_hint()
			var width: float = FONT.get_string_size(wording,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x+24
			var cue=Vector2(clampf(q.x,width*.5+8,size.x-width*.5-8),q.y+58)
			draw_style_box(box,Rect2(cue-Vector2(width*.5,17),Vector2(width,34)))
			text(cue,wording,19)
			drawn["words"]=true
		var pulse: float=.5+.5*sin(t*9)
		if lesson: action_cards(bottom,pulse>.5,pulse>.5,'챔질','챔질',true)
	if phase!='fight': return
	var tech=f.tech
	var tension=clampf(f.state.tension/106.4,0,1)
	var color=RED if tension>.82 else (SUN if tension<.16 else SEA)
	var q=bottom-Vector2(0,112)
	var key=''
	var dir=Vector2.ZERO
	match tech.move:
		'side':
			key='왼쪽' if tech.heading>0 else '오른쪽'
			dir=Vector2(-tech.heading,0)
		'run': key='놓기';dir=Vector2.DOWN
		'dive': key='당기기';dir=Vector2.UP
	if not f.beginner and tension>.82: key='놓기';dir=Vector2.DOWN
	draw_circle(q,31,DARK)
	drawn["ring"]=true
	if key=='':
		if lesson:
			mouse(q,SEA if tech.winding else WHITE)
			drawn["ring_mouse"]=true
		arc(q,33,tech.stored/7. if tech.stored>0 else 1.,SEA,4)
	else:
		arc(q,34,tech.window/2.75,SUN,5)
		# After the first lesson the ring and its arrow carry the move alone.
		if lesson:
			if dir==Vector2.UP: mouse(q,SEA if f.pulling else WHITE,true)
			else: text(q,key,15 if key.length()>2 else 18)
			drawn["ring_mouse"]=true
		var at=q+dir*61
		draw_circle(at,22,DARK)
		arrow(at,dir)
		drawn["arrow"]=true
		if tech.matched>0: arc(q,40,tech.matched/.48,SEA,4)
	if tech.flash>.35:
		var check=q+Vector2(54,-39)
		draw_circle(check,14,SEA)
		line(check+Vector2(-7,0),check+Vector2(-2,5),WHITE,3)
		line(check+Vector2(-2,5),check+Vector2(8,-6),WHITE,3)
		drawn["check"]=true
	var o=bottom-Vector2(225,43)
	draw_style_box(box,Rect2(o,Vector2(450,96)))
	fish(o+Vector2(32,23),WHITE)
	for i in 24:
		draw_rect(Rect2(o+Vector2(62+i*12,18),Vector2(10,10)),SEA if i<tech.reserve*.24 else FAINT)
	text(o+Vector2(399,22),'%.1f m'%(f.span_m),20)
	var origin=o+Vector2(62,80)
	for i in 3: line(origin-Vector2(0,20*i),origin+Vector2(360,-20*i),FAINT,1)
	for i in 9: line(origin+Vector2(i*45,-40),origin+Vector2(i*45,0),FAINT,1)
	line(origin+Vector2(0,-33),origin+Vector2(360,-33),RED,1.5)
	var last=origin
	for i in history.size():
		var a=origin+Vector2((81-history.size()+i)*4.5,-40*history[i])
		if i>0: line(last,a,WHITE,2.5)
		last=a
	if history.size()>0: draw_circle(last,5,color)
	var dial=o+Vector2(32,62)
	arc(dial,16,tension,color,5)
	line(dial,dial+Vector2.UP.rotated(TAU*tension)*12,WHITE,2.5)
	if lesson: action_cards(bottom,tech.winding,f.pulling,'감기','당기기',true)

## A card for each mouse button on either side of the line gauge, lit while
## that button does something. Words only during the first lesson.
func action_cards(bottom:Vector2, left_on:bool, right_on:bool, left_word:String, right_word:String, words:bool) -> void:
	var o:=bottom-Vector2(225,43)
	var side:=96.0
	var spots:=[[Rect2(o+Vector2(-12-side,0),Vector2(side,side)),_mouse_left,left_on,left_word],
		[Rect2(o+Vector2(450+12,0),Vector2(side,side)),_mouse_right,right_on,right_word]]
	for spot in spots:
		var r:Rect2=spot[0]
		draw_style_box(card_lit if spot[2] else card_box,r)
		var art:Texture2D=spot[1]
		var pic:=60.0 if words else 70.0
		var at:=r.position+Vector2((side-pic)*.5,10.0 if words else (side-pic)*.5)
		if art!=null: draw_texture_rect(art,Rect2(at,Vector2(pic,pic)),false,Color(1,1,1,1 if spot[2] else .62))
		if words: text(r.position+Vector2(side*.5,side-15),spot[3],16)
	drawn["cards"]=true
