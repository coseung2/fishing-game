extends Control
const SizeClass=preload('res://scripts/data/SizeClass.gd')
const FONT=preload('res://Gowun.ttf')
const GOLD=Color('ffdc94')
const ICE=Color('ddf5ed')
const INK=Color('0c1b20eb')
var game
var dragging=false
var hover=-1
var busy=false
var note=''
var can_release_unrecorded=false
var confirming_unrecorded=false
var active_record=false
## True when no catch of this species was seen before this one.
var first_species=false
var snap_name=''
var previous_save_uncertain := false
var protected_save_unconfirmed := false
var _shop_rewards := Vector2i.ZERO
func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_IGNORE
	hide()
func open(best,first:=false):
	active_record=best
	first_species=first
	dragging=false
	note=''
	_shop_rewards=Vector2i.ZERO
	previous_save_uncertain=false
	protected_save_unconfirmed=false
	can_release_unrecorded=false
	confirming_unrecorded=false
	hover=-1
	show()
	queue_redraw()
func show_shop_rewards(bag: int, tank: int) -> void:
	_shop_rewards=Vector2i(bag,tank)
	queue_redraw()

func save_failed(text):
	note=text
	can_release_unrecorded=true
	queue_redraw()
## Only the dedicated Points adapter enters this state after a real Journal
## call. An existing tentative record may still survive a browser reopen.
func hold_points_record(text: String) -> void:
	protected_save_unconfirmed=true
	previous_save_uncertain=true
	save_failed(text)

func resume_points_record() -> void:
	protected_save_unconfirmed=false
	previous_save_uncertain=false
	note='이전 기록은 새로 저장되지 않았어요. 다시 선택할 수 있어요.'
	queue_redraw()

func label_at(x,y,s,px,col):
	var width=FONT.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	var at=Vector2(x-width*.5,y)
	draw_string_outline(FONT,at,s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,4,Color('09161b77'))
	draw_string(FONT,at,s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,col)
func rect(i): return Rect2(size.x*.5-353+i*179,size.y-96,169,56)
func unrecorded_rect(): return Rect2(size.x*.5-119,size.y-37,238,29)
func confirmation_rect(i): return Rect2(size.x*.5-212+i*218,size.y-96,206,56)
func option(bounds, text, active, color, px=22):
	var style=StyleBoxFlat.new()
	style.bg_color=Color('23574f') if active else INK
	style.border_color=GOLD if active else Color('bed2c96e')
	style.set_border_width_all(1)
	style.set_corner_radius_all(12)
	draw_style_box(style,bounds)
	var pos=bounds.get_center()
	label_at(pos.x,pos.y+px*.36,text,px,color)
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
	var grade=SizeClass.of(int(r.id),r.cm)
	label_at(x,52,rarity+'     /     '+SizeClass.NAMES[grade]+headline(),21,GOLD)
	if grade==SizeClass.TROPHY: draw_trophy(Vector2(x+FONT.get_string_size(fish.name,HORIZONTAL_ALIGNMENT_LEFT,-1,45).x*.5+118,96))
	label_at(x,111,fish.name,45,Color.WHITE)
	var weight='%.2f kg'%(r.grams/1000.) if r.grams>=1000 else '%d g'%r.grams
	label_at(x,size.y-174,'%.1f cm      /      '%r.cm+weight,34,Color.WHITE)
	if confirming_unrecorded:
		var warning := '새 기록 없이 방생해요. 이전 선택의 저장 여부는 확인이 필요해요.' if previous_save_uncertain else '지금 방생하면 이 물고기는 기록이나 수족관에 남지 않아요.'
		if protected_save_unconfirmed:
			warning='이전 기록은 다음 실행에 나타날 수 있어요. 새 기록은 쓰지 않아요.'
		label_at(x,size.y-127,warning,19,GOLD)
		option(confirmation_rect(0),'Esc   취소',hover==0,ICE)
		option(confirmation_rect(1),'Y   돌아가기' if protected_save_unconfirmed else 'Y   기록 없이 방생',hover==1,GOLD)
		return
	label_at(x,size.y-127,'드래그  회전      휠  확대      더블클릭  원위치' if note=='' else note,19,ICE)
	if protected_save_unconfirmed:
		option(unrecorded_rect(),'X   저장 결과 미확인 · 돌아가기',hover==4,ICE,16)
		return
	var choices := ['1   보관','2   방생','3   수족관','P   사진 저장']
	if _shop_rewards.x>0: choices[0]+=' +%d점'%_shop_rewards.x
	if _shop_rewards.y>0: choices[2]+=' +%d점'%_shop_rewards.y
	for i in 4:
		option(rect(i),choices[i],hover==i,GOLD if i==2 else ICE)
	if can_release_unrecorded:
		option(unrecorded_rect(),'X   기록 없이 방생',hover==4,ICE,16)
## The news on the card's top line: a first catch of the species says so (it is
## trivially the longest too), a known species says when it beats its best.
func headline() -> String:
	if first_species: return '     /     처음 잡은 어종'
	if active_record: return '     /     개인 최고 길이'
	return ''
func draw_trophy(at):
	var plate=StyleBoxFlat.new()
	plate.bg_color=Color('5a3d0fd9')
	plate.border_color=GOLD
	plate.set_border_width_all(2)
	plate.set_corner_radius_all(20)
	draw_style_box(plate,Rect2(at-Vector2(92,20),Vector2(184,40)))
	for side in [-1,1]:
		var star=PackedVector2Array()
		for k in 10: star.append(at+Vector2(side*66,0)+Vector2.UP.rotated(TAU*k/10.)*(11. if k%2==0 else 4.6))
		draw_colored_polygon(star,GOLD)
	label_at(at.x,at.y+8,'트로피',23,GOLD)
func _set_confirmation(active):
	confirming_unrecorded=active
	dragging=false
	hover=-1
	queue_redraw()
func _confirmation_input(e):
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode==KEY_ESCAPE: _set_confirmation(false)
		elif e.physical_keycode==KEY_Y and not (e.ctrl_pressed or e.alt_pressed or e.meta_pressed): game.release_unrecorded()
	elif e is InputEventMouseMotion:
		hover=-1
		for i in 2:
			if confirmation_rect(i).has_point(e.position): hover=i
		queue_redraw()
	elif e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and e.pressed and not e.double_click and not e.is_canceled():
		if confirmation_rect(0).has_point(e.position): _set_confirmation(false)
		elif confirmation_rect(1).has_point(e.position): game.release_unrecorded()
func handle(e):
	if busy: return
	if confirming_unrecorded:
		_confirmation_input(e)
		return
	if protected_save_unconfirmed:
		if (e is InputEventKey and e.pressed and not e.echo and e.physical_keycode==KEY_X
				and not (e.ctrl_pressed or e.alt_pressed or e.meta_pressed)):
			_set_confirmation(true)
		elif e is InputEventMouseMotion:
			hover=4 if unrecorded_rect().has_point(e.position) else -1
			queue_redraw()
		elif (e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and e.pressed
				and not e.double_click and not e.is_canceled() and unrecorded_rect().has_point(e.position)):
			_set_confirmation(true)
		return
	var choice=-1
	if e is InputEventKey and e.pressed and not e.echo:
		if can_release_unrecorded and e.physical_keycode==KEY_X:
			_set_confirmation(true)
			return
		choice=[KEY_1,KEY_2,KEY_3,KEY_P].find(e.physical_keycode)
	if e is InputEventMouseMotion:
		hover=4 if can_release_unrecorded and unrecorded_rect().has_point(e.position) else -1
		for i in 4:
			if rect(i).has_point(e.position): hover=i
		if dragging:
			game.landing.angle.x+=e.relative.x*.009
			game.landing.angle.y=clampf(game.landing.angle.y+e.relative.y*.008,-1.4,1.4)
		queue_redraw()
	if e is InputEventMouseButton:
		if e.button_index==MOUSE_BUTTON_LEFT:
			if can_release_unrecorded and e.pressed and unrecorded_rect().has_point(e.position):
				_set_confirmation(true)
				return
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
