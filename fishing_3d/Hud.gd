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
func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_IGNORE
	box.bg_color=DARK
	box.set_corner_radius_all(14)
func _process(dt):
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
func mouse(c,col):
	draw_rect(Rect2(c-Vector2(9,14),Vector2(18,28)),WHITE,false,2,true)
	draw_rect(Rect2(c-Vector2(7,12),Vector2(6,11)),col)
	line(c+Vector2(0,-13),c,WHITE)
	line(c+Vector2(-9,0),c+Vector2(9,0),WHITE)
func arrow(c,d):
	var tip=c+d*16
	line(c-d*16,tip,WHITE,4)
	for s in [-1,1]: line(tip,tip-d*12+d.orthogonal()*10*s,WHITE,4)
func _draw():
	if not game: return
	var f=game.f
	var c=size*.5
	var bottom=Vector2(c.x,size.y-70)
	var phase=f.phase
	var t=Time.get_ticks_msec()*.001
	if phase in ['idle','wait','charge','flight']:
		var target=f.survey if f.survey>=0 else f.focus
		var label='수역 조사 완료' if target<0 else ('조사  ' if f.survey>=0 else '목표  ')+f.catalog[target].name.left(16)
		var bait='B   '+f.bait_names[f.bait]
		if target>=0:
			var wanted=f.catalog[target].baits
			for i in f.baits.size():
				if f.baits[i] in wanted:
					bait+='   /   추천 '+f.bait_names[i]
					break
		var center=Vector2(158,61)
		draw_style_box(box,Rect2(18,18,280,86))
		text(center-Vector2(0,22),game.Waters.MAPS[game.w.site][0]+'    ·    %d / %d'%[f.caught_count(),f.base_count],16)
		text(center,label,19)
		text(center+Vector2(0,23),bait,15)
	if phase=='idle':
		if game.expire>0:
			var msg=game.message.text
			var w=FONT.get_string_size(msg,HORIZONTAL_ALIGNMENT_LEFT,-1,21).x+48
			draw_style_box(box,Rect2(bottom-Vector2(w/2,22),Vector2(w,46)))
			text(bottom,msg,21)
		elif game.p.position.distance_to(Vector3(9,.8,42))<3:
			draw_circle(bottom,24,DARK);text(bottom,'E')
		else:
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
		text(q,'우클릭',16)
		draw_arc(q,41+sin(t*11)*5,0,TAU,70,WHITE,2,true)
	if phase!='fight': return
	var tech=f.tech
	var tension=clampf(f.state.tension/106.4,0,1)
	var color=RED if tension>.82 else (SUN if tension<.16 else SEA)
	var q=bottom-Vector2(0,112)
	var key=''
	var dir=Vector2.ZERO
	match tech.move:
		'side':
			key='우클릭'
			dir=Vector2(-tech.heading,0)
		'run': key='Shift';dir=Vector2.DOWN
		'dive': key='우클릭';dir=Vector2.UP
	if not f.beginner and tension>.82: key='Shift';dir=Vector2.DOWN
	draw_circle(q,31,DARK)
	if key=='':
		mouse(q,SEA if f.held else WHITE)
		arc(q,33,tech.stored/7. if tech.stored>0 else 1.,SEA,4)
	else:
		arc(q,34,tech.window/2.75,SUN,5)
		text(q,key,18 if key.length()>1 else 26)
		var at=q+dir*61
		draw_circle(at,22,DARK)
		arrow(at,dir)
		if tech.matched>0: arc(q,40,tech.matched/.48,SEA,4)
	if tech.flash>.35:
		var check=q+Vector2(54,-39)
		draw_circle(check,14,SEA)
		line(check+Vector2(-7,0),check+Vector2(-2,5),WHITE,3)
		line(check+Vector2(-2,5),check+Vector2(8,-6),WHITE,3)
	var o=bottom-Vector2(225,43)
	draw_style_box(box,Rect2(o,Vector2(450,96)))
	fish(o+Vector2(32,23),WHITE)
	for i in 24:
		draw_rect(Rect2(o+Vector2(62+i*12,18),Vector2(10,10)),SEA if i<tech.reserve*.24 else FAINT)
	text(o+Vector2(399,22),'%.1f m'%(game.p.position.distance_to(f.bob)),20)
	text(o+Vector2(406,63),'드랙 %d'%f.drag_level,15)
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
