extends Control
const FONT=preload('res://Gowun.ttf')
const SEA=Color('74d3b4')
const SUN=Color('d68917')
const RED=Color('ea4a35')
const DARK=Color('07181de3')
const WHITE=Color('f5f6ed')
var game
const Kit=preload('res://ui/Kit.gd')
var box:=Kit.skin('tin')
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
const FightModel=preload('res://scripts/fishing/FightModel.gd')
var _spool:Texture2D=load('res://ui/art/icon_line.png')
var _hooked_ms:=-1
var disc:=Kit.skin('disc')
var card_box:=Kit.skin('wood')
var card_lit:=Kit.skin('leather',Color(1.25,1.2,1.1))
func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_IGNORE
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
	# The place on top, the hour and weather under it.
	var pill:=Kit.skin('tin')
	pill.content_margin_left=62
	pill.content_margin_bottom=6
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
	place_label.add_theme_color_override('font_color',Kit.GOLD)
	conditions_label.add_child(place_label)
	place_label.position=Vector2(62,4)
	place_label.size=Vector2(320,20)
	weather_icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
	weather_icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	weather_icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	conditions_label.add_child(weather_icon)
	weather_icon.position=Vector2(10,9)
	weather_icon.size=Vector2(40,40)
func _process(_dt):
	# Expose the estimate for as long as the float is out. It stays through a bite:
	# nothing on the screen may change when a fish takes.
	var show_depth:=false
	if visible and game and game.f.phase in ['wait','bite'] and game.f.spin==null:
		var sample: float=game.f.cast_depth_m
		show_depth=is_finite(sample) and sample>0.0
	if show_depth!=depth_label.visible:
		depth_label.text='찌 아래 수심 약 %.1f m'%game.f.cast_depth_m if show_depth else ''
		depth_label.visible=show_depth
	# The tug fight (Angling.tug_mode) shows its bottom gauge alone.
	var show_conditions:bool=visible and game!=null and game.screen=='play' and not (game.f.phase in ['fight','land'] and game.f.tug!=null and not game.f.native_fight())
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
	queue_redraw()
func text(c,s,px=20):
	var width=FONT.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	draw_string(FONT,c+Vector2(-width*.5,px*.34),s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,WHITE)
func arc(c,r,v,color,w=5):
	draw_arc(c,r,-PI*.5,PI*1.5,80,DARK,w+4,true)
	if v>0: draw_arc(c,r,-PI*.5,-PI*.5+TAU*minf(1,v),80,color,w,true)
func line(a,b,col,w=2): draw_line(a,b,col,w,true)
func mouse(c,col,right=false):
	draw_texture_rect(_mouse_right if right else _mouse_left,Rect2(c-Vector2(19,19),Vector2(38,38)),false,Color.WHITE if col!=WHITE else Color(.9,.9,.9))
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
	if Time.get_ticks_msec()<f.speed_until_ms:
		var at:=Vector2(c.x-72,size.y-115)
		var rate: String='감기 속도  %d%%'%f.wind_percent
		draw_string_outline(FONT,at,rate,HORIZONTAL_ALIGNMENT_LEFT,-1,20,5,DARK)
		draw_string(FONT,at,rate,HORIZONTAL_ALIGNMENT_LEFT,-1,20,WHITE)
	# Everything that says what to do belongs to the first lesson. After it the
	# water is left alone: the float tells the bite, the fish tells its run,
	# and only the line's own tightness is shown.
	var teach: bool=game.needs_lesson()
	var lesson: bool=phase in ['bite','fight','land'] and teach
	drawn={'phase':phase,'lesson':lesson,'cards':false,'ring_mouse':false,'words':false,'line':false,'fish':false,'ring':false,'arrow':false,'check':false,'tug':false}
	if phase=='idle':
		var offered: bool=game._can_open_shop()
		if game.expire>0:
			if offered: bottom.y=size.y-34
			var msg=game.message.text
			var w=FONT.get_string_size(msg,HORIZONTAL_ALIGNMENT_LEFT,-1,21).x+48
			draw_style_box(box,Rect2(bottom-Vector2(w/2,22),Vector2(w,46)))
			text(bottom,msg,21)
		elif not offered and teach:
			draw_style_box(disc,Rect2(bottom-Vector2(27,27),Vector2(54,54)))
			if game.w.shore(game.p.position.x,game.p.position.z)>6: text(bottom,'R')
			else: mouse(bottom,SEA)
		return
	if phase=='charge':
		# A ring at the foot of the screen fills clockwise, the percent inside
		# it. A power cast (Shift) has room to 130%, past a notch at 100.
		var limit: float=f.power_limit()
		var at:=Vector2(c.x,size.y-84)
		var ring:=50.0
		var top:=-PI*.5
		var usual:=top+TAU/limit
		var end: float=top+TAU*f.power/limit
		draw_circle(at,ring,Color(DARK,.38),true,-1,true)
		draw_arc(at,ring,0,TAU,96,Color(DARK,.66),16,true)
		draw_arc(at,ring,0,TAU,96,Color(WHITE,.17),10,true)
		if limit>1.0: draw_arc(at,ring,usual,top+TAU,48,Color(RED,.40),10,true)
		var full: bool=f.power>=limit
		if f.power>0:
			var tone:=SUN if full and limit<=1.0 else WHITE
			draw_arc(at,ring,top,minf(end,usual),96,tone,10,true)
			if f.power>1.0: draw_arc(at,ring,usual,end,48,RED,10,true)
			if not full:
				draw_circle(at+Vector2.from_angle(top)*ring,5,tone,true,-1,true)
				draw_circle(at+Vector2.from_angle(end)*ring,5,RED if f.power>1.0 else tone,true,-1,true)
		if limit>1.0:
			var way:=Vector2.from_angle(usual)
			line(at+way*(ring-10),at+way*(ring+10),WHITE,2.5)
		text(at-Vector2(0,5),'%d%%'%roundi(f.power*100),24)
		text(at+Vector2(0,18),'%.0f m'%f.reach_of(f.power),14)
		return
	if f.in_hand(): return
	if phase=='land' or phase=='fight' and (f.tug==null or f.native_fight()):
		var view:Vector2=f.strain_view()
		tension_bar(view.x,view.y,t,lesson,false,100.0)
		if f.tug!=null and phase=='fight' and f.native_fight() and f.tug.drag_notice>0.0: text(Vector2(size.x*.5,size.y-88),'드래그 %.1f kgf'%f.tug.drag(),18)
		if _hooked_ms<0: _hooked_ms=Time.get_ticks_msec()
		fish_mark(lesson)
	else:
		_hooked_ms=-1
		# A lure's own drag, so that a knock or a take is seen as a jump in it.
		if f.spin!=null and phase in ['wait','bite']: tension_bar(f.line_tension(),f.line_limit(),t,false,true)
	# The tug fight (Angling.tug_mode) has no strike window and no timed moves,
	# so no ring, arrow, check or cards at the bite or in the fight, even in the
	# first lesson: its own gauge (TugGauge) draws the fight, and the lesson
	# line gives the keys.
	if phase=='land':
		if teach: action_cards(bottom,false,f.pulling,'감기','들어 올리기')
		return
	if (phase=='bite' and f.tug_mode) or (phase=='fight' and f.tug!=null):
		drawn["tug"]=true
		return
	if not teach: return
	var marker=c
	var cam=game.p.eye
	if not cam.is_position_behind(f.bob): marker=cam.unproject_position(f.bob).clamp(Vector2(82,104),size-Vector2(82,190))
	if phase=='flight': arc(marker,15,f.flown(),WHITE,3)
	if phase=='wait':
		for i in 2:
			var v=fmod(t*.72+i*.5,1.)
			draw_arc(marker,13+28*v,0,TAU,52,Color(WHITE,1-v),2,true)
	# Wound on, a lure sets its own hook: nothing to be told then.
	if phase=='bite' and not (f.spin!=null and f.held):
		var v=1-f.timer/f.strike_window().y
		var q=marker-Vector2(0,60)
		draw_style_box(disc,Rect2(q-Vector2(32,32),Vector2(64,64)))
		arc(q,34,v,RED if v<.32 else SUN,7)
		mouse(q,WHITE)
		drawn["ring_mouse"]=true
		drawn["ring"]=true
		draw_arc(q,41+sin(t*11)*5,0,TAU,70,WHITE,2,true)
		var wording: String = game.bite_pointer_hint()
		var width: float = FONT.get_string_size(wording,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x+36
		var cue=Vector2(clampf(q.x,width*.5+8,size.x-width*.5-8),q.y+58)
		draw_style_box(box,Rect2(cue-Vector2(width*.5,20),Vector2(width,40)))
		text(cue,wording,19)
		drawn["words"]=true
		var pulse: float=.5+.5*sin(t*9)
		action_cards(bottom,pulse>.5,false,'챔질','찌 보기')
	if phase!='fight': return
	var tech=f.tech
	var tension=clampf(f.state.tension/f.line_limit(),0,1)
	var q=bottom-Vector2(0,122)
	var key=''
	var dir=Vector2.ZERO
	match tech.move:
		'side':
			key='왼쪽' if tech.heading>0 else '오른쪽'
			dir=Vector2(-tech.heading,0)
		'run': key='놓기';dir=Vector2.DOWN
		'dive': key='당기기';dir=Vector2.UP
	if not f.beginner and tension>.82: key='놓기';dir=Vector2.DOWN
	draw_style_box(disc,Rect2(q-Vector2(32,32),Vector2(64,64)))
	drawn["ring"]=true
	if key=='':
		mouse(q,SEA if tech.winding else WHITE)
		drawn["ring_mouse"]=true
		arc(q,33,tech.stored/7. if tech.stored>0 else 1.,SEA,4)
	else:
		arc(q,34,tech.window/2.75,SUN,5)
		if dir==Vector2.UP: mouse(q,SEA if f.pulling else WHITE,true)
		else: text(q,key,15 if key.length()>2 else 18)
		drawn["ring_mouse"]=true
		var at=q+dir*61
		draw_style_box(disc,Rect2(at-Vector2(23,23),Vector2(46,46)))
		arrow(at,dir)
		drawn["arrow"]=true
		if tech.matched>0: arc(q,40,tech.matched/.48,SEA,4)
	if tech.flash>.35:
		var check=q+Vector2(54,-39)
		draw_circle(check,14,SEA)
		line(check+Vector2(-7,0),check+Vector2(-2,5),WHITE,3)
		line(check+Vector2(-2,5),check+Vector2(8,-6),WHITE,3)
		drawn["check"]=true
	action_cards(bottom,tech.winding,f.pulling,'감기','당기기')

## How tight the line is: one straight bar across the bottom that fills to the
## right. Its right end is what the weakest part of the tackle holds; the
## stretch before it is marked as danger, where the fill reddens and the
## pointer trembles. Words only for the lesson.
const BAR_LONG:=440.0
const DANGER:=.82
## With whole, what the tackle holds new, the bar's end stands where it gives now:
## a fraying leader draws the red end in towards the needle.
func tension_bar(tension:float, limit:float, t:float, words:bool, only_lure:=false, whole:=0.0) -> void:
	var from:=Vector2(size.x*.5-BAR_LONG*.5,size.y-52)
	var along:=Vector2(BAR_LONG,0)
	if whole>limit+.5:
		var kept:=clampf(limit/whole,.04,1.0)
		line(from-Vector2(2,0),from+along+Vector2(2,0),Color(DARK,.50),12)
		# What is gone: frayed strands past the end.
		for i in 9:
			var u:=lerpf(kept,1.0,(i+.6)/9.0)
			line(from+along*u+Vector2(-3,3.5),from+along*u+Vector2(3,-3.5),Color(RED,.55*(1.0-.7*(u-kept)/maxf(1.0-kept,.01))),1.6)
		along*=kept
	var pull:=clampf(tension/maxf(limit,1.0),0,1)
	var danger:=smoothstep(DANGER-.10,DANGER+.06,pull)
	var slack:=FightModel.SLACK_THRESHOLD/maxf(limit,1.0)
	# What it measures: the line, at the bar's own end.
	draw_texture_rect(_spool,Rect2(from+Vector2(-40,-16),Vector2(32,32)),false)
	line(from-Vector2(2,0),from+along+Vector2(2,0),Color(DARK,.72),12)
	line(from+along*DANGER,from+along,Color(RED,.42),8)
	line(from,from+along*pull,(Color(WHITE,.62) if only_lure else SUN if pull<slack else WHITE).lerp(RED,danger),8)
	# Past the limit the needle leaves the bar, as far as where it snaps at
	# once, and the end mark flashes: this is the while there is to ease off.
	var past:=clampf(tension/maxf(limit,1.0),0,FightModel.SNAPS)
	if past>=1.0: line(from+along,from+along*FightModel.SNAPS,Color(RED,.35),8)
	line(from+along+Vector2(0,-11),from+along+Vector2(0,11),RED.lerp(WHITE,.5+.5*sin(t*28.0)) if past>=1.0 else RED,3)
	var at:=from+along*past
	if pull>DANGER: at.x+=sin(t*80.0)*1.4
	line(at-Vector2(0,14),at+Vector2(0,14),Color(DARK,.72),7)
	line(at-Vector2(0,12),at+Vector2(0,12),WHITE,3.5)
	if words:
		for zone in [[.04,'느슨'],[.45,'적당'],[.91,'위험']]:
			var said:String=zone[1]
			var wide:=FONT.get_string_size(said,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x
			var spot:Vector2=from+along*zone[0]+Vector2(-wide*.5,-22)
			draw_string_outline(FONT,spot,said,HORIZONTAL_ALIGNMENT_LEFT,-1,18,5,DARK)
			draw_string(FONT,spot,said,HORIZONTAL_ALIGNMENT_LEFT,-1,18,RED if zone[0]>.9 else WHITE)
	drawn["line"]=true

## A fish on the hook, and nothing of which or how large: a plain grey shape over
## the bar's left end for as long as it stays on. It comes after the knock and
## the needle's jump, so a watchful hand knows first.
const FISH_GREY:=Color('a3a8ab')
## No kind of fish: a body and a tail, across a width of one.
static var FISH_SHAPE:=_fish_shape()
static func _fish_shape()->PackedVector2Array:
	var out:=PackedVector2Array()
	for i in 15:
		var u:=i/14.0
		out.append(Vector2(lerpf(.50,-.22,u),-.205*pow(sin(PI*pow(u,.72)*.93),.8)))
	for p in [Vector2(-.31,-.045),Vector2(-.50,-.19),Vector2(-.44,0),Vector2(-.50,.19),Vector2(-.31,.045)]: out.append(p)
	for i in 15:
		var u:=1.0-i/14.0
		if i<14: out.append(Vector2(lerpf(.50,-.22,u),.205*pow(sin(PI*pow(u,.72)*.93),.8)))
	return out
func fish_mark(clear_of_words:bool) -> void:
	var since:=(Time.get_ticks_msec()-_hooked_ms)*.001
	var grown:=smoothstep(0.0,.16,since)
	var wide:=48.0*(.6+.4*grown+.12*sin(PI*clampf(since/.32,0,1)))
	var at:=Vector2(size.x*.5-BAR_LONG*.5+20,size.y-52-(76 if clear_of_words else 44))
	draw_style_box(disc,Rect2(at-Vector2.ONE*wide*.5,Vector2.ONE*wide))
	wide*=.80
	var shape:=PackedVector2Array()
	for p in FISH_SHAPE: shape.append(at+p*wide)
	draw_colored_polygon(shape,Color(FISH_GREY,grown))
	shape.append(shape[0])
	draw_polyline(shape,Color(FISH_GREY,grown),1.2,true)
	drawn['fish']=true

## A card for each mouse button on either side of the bar, lit while that
## button does something. Only the first lesson shows them.
func action_cards(bottom:Vector2, left_on:bool, right_on:bool, left_word:String, right_word:String) -> void:
	var side:=96.0
	# Above the row of number keys, whose last slot reaches the left card.
	var o:=bottom-Vector2(0,133)
	var spots:=[[Rect2(o+Vector2(-BAR_LONG*.5-side-24,0),Vector2(side,side)),_mouse_left,left_on,left_word],
		[Rect2(o+Vector2(BAR_LONG*.5+24,0),Vector2(side,side)),_mouse_right,right_on,right_word]]
	for spot in spots:
		var r:Rect2=spot[0]
		draw_style_box(disc,r)
		draw_style_box(card_lit if spot[2] else card_box,r)
		var art:Texture2D=spot[1]
		if art!=null: draw_texture_rect(art,Rect2(r.position+Vector2((side-60)*.5,10),Vector2(60,60)),false,Color(1,1,1,1 if spot[2] else .62))
		text(r.position+Vector2(side*.5,side-15),spot[3],16)
	drawn["cards"]=true
