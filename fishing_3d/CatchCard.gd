extends Control
const Kit=preload('res://ui/Kit.gd')
const SizeClass=preload('res://scripts/data/SizeClass.gd')
const Purse=preload('res://scripts/shop/Purse.gd')
const FONT=preload('res://Gowun.ttf')
const BOLD=preload('res://ui/BoldFont.tres')
const HomeWater=preload('res://scripts/records/HomeWater.gd')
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
## One of the reservoir's household met again (HomeWater.meets), or {}.
var again:={}
var snap_name=''
var previous_save_uncertain := false
var _shop_rewards := Vector2i.ZERO
var _freed_reward := 0
var _live_count := 0
var _live_value := 0
func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_IGNORE
	hide()
func open(best,first:=false,known:={}):
	active_record=best
	first_species=first
	again=known
	dragging=false
	note=''
	_shop_rewards=Vector2i.ZERO
	_freed_reward=0
	_live_count=0
	_live_value=0
	previous_save_uncertain=false
	can_release_unrecorded=false
	confirming_unrecorded=false
	hover=-1
	show()
	queue_redraw()
func show_shop_rewards(bag: int, tank: int, freed := 0, live_count := 0, live_value := 0) -> void:
	_shop_rewards=Vector2i(bag,tank)
	_freed_reward=freed
	_live_count=live_count
	_live_value=live_value
	queue_redraw()

func save_failed(text):
	note=text
	can_release_unrecorded=true
	queue_redraw()
func label_at(x,y,s,px,col,font:Font=FONT):
	var width=font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	var at=Vector2(x-width*.5,y)
	draw_string(font,at+Vector2(0,1),s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,Kit.SHADOW)
	draw_string(font,at,s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,col)
func rect(i): return Rect2(size.x*.5-374+i*190,size.y-104,178,62)
func unrecorded_rect(): return Rect2(size.x*.5-119,size.y-36,238,29)
func confirmation_rect(i): return Rect2(size.x*.5-232+i*240,size.y-104,224,62)
## A button: its word, and under it in the accent its key and what it brings.
func option(bounds, text, key, active, extra:='', enabled:=true):
	# On a dark ground of its own: whatever lies behind, the words stay clear.
	draw_rect(bounds,Color(Kit.DARK,.82))
	draw_style_box(Kit.skin('leather' if active else 'wood',Color(1.2,1.2,1.2) if active else Color.WHITE if enabled else Color(.55,.55,.55)),bounds)
	var pos=bounds.get_center()
	label_at(pos.x,pos.y-3,text,19,Kit.CREAM if enabled else Kit.CREAM_SOFT)
	label_at(pos.x,pos.y+20,'[ %s ]'%key+extra,14,Kit.GOLD if enabled else Kit.CREAM_SOFT)
## A figure on a pane of its own: the value large, what it is under it.
func tile(i, count, value, called, bright:=false):
	var wide:=164.0
	var box:=Rect2(size.x*.5-(count*wide+(count-1)*14)*.5+i*(wide+14),size.y-216,wide,82)
	draw_style_box(Kit.skin('tin'),box)
	if bright: draw_rect(Rect2(box.position+Vector2(0,box.size.y-2),Vector2(wide,2)),Kit.GOLD)
	var middle=box.get_center().x
	label_at(middle,box.position.y+38,value,23,Kit.CREAM,BOLD)
	label_at(middle,box.position.y+64,called,15,Kit.GOLD if bright else Kit.CREAM_SOFT)
func _draw():
	if not visible or not game or game.pending.is_empty(): return
	var r=game.pending
	var x=size.x*.5
	var fish=game.f.catalog[int(r.id)]
	var rarity={'common':'일반','uncommon':'고급','rare':'희귀'}.get(fish.rarity,'일반')
	var grade=SizeClass.of(int(r.id),r.cm)
	# Several from one line are shown together and put away by one choice.
	var all: Array=[r]+game.strung
	label_at(x,82,fish.name+('  %d마리'%all.size() if all.size()>1 else ''),44,Color.WHITE,BOLD)
	var grams: int=all.reduce(func(sum,one): return sum+int(one.grams),0)
	var weight='%.2f kg'%(grams/1000.) if grams>=1000 else '%d g'%grams
	if all.size()>1: weight='모두 '+weight
	label_at(x,120,'%s  /  %s cm'%[weight,' · '.join(all.map(func(one): return '%.1f'%one.cm))],22,Kit.CREAM)
	if not again.is_empty():
		var told:=HomeWater.story(again)
		var wide:=FONT.get_string_size(told,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+44
		draw_style_box(Kit.skin('tin'),Rect2(x-wide*.5,136,wide,60))
		label_at(x,159,'다시 만난 물고기',17,Kit.GOLD,BOLD)
		label_at(x,184,told,17,Kit.CREAM)
	var news:=headline()
	var figures:=[[SizeClass.NAMES[grade],'크기',grade==SizeClass.TROPHY],[rarity,'희귀도',fish.rarity=='rare']]
	if news!='': figures.append([news,'새 기록',true])
	for i in figures.size(): tile(i,figures.size(),figures[i][0],figures[i][1],figures[i][2])
	if confirming_unrecorded:
		var warning := '새 기록 없이 방생해요. 이전 선택의 저장 여부는 확인이 필요해요.' if previous_save_uncertain else '지금 방생하면 이 물고기는 기록이나 수족관에 남지 않아요.'
		label_at(x,size.y-114,warning,16,Kit.INK_WARM)
		option(confirmation_rect(0),'취소','Esc',hover==0)
		option(confirmation_rect(1),'기록 없이 방생','Y',hover==1)
		return
	if note!='': label_at(x,size.y-114,note,16,Kit.INK_WARM)
	elif _live_count>0: label_at(x,size.y-114,'미끼통 %d마리 · 반값 +%s'%[_live_count,Purse.won(_live_value)],16,Kit.CREAM_SOFT)
	var gains:=[_shop_rewards.x,_freed_reward,_shop_rewards.y,0]
	for i in 4:
		var enabled:=offers(i)
		var ordinary: bool = game.f.purse != null
		var extra := '  +'+Purse.won(gains[i]) if gains[i]>0 else ''
		if ordinary and i==0:
			extra='  가득 참' if not enabled else '  '+Purse.won(gains[i]) if gains[i]>0 else ''
		option(rect(i),['어망에 담기' if ordinary else '보관하기','풀어주기','수족관에 넣기','사진 찍기'][i],['1','2','3','P'][i],hover==i and enabled,extra,enabled)
	if can_release_unrecorded:
		draw_style_box(Kit.skin('leather' if hover==4 else 'wood'),unrecorded_rect())
		label_at(x,size.y-16,'기록 없이 방생  [ X ]',14,Kit.CREAM)
	else: label_at(x,size.y-16,'드래그 회전   휠 확대   더블클릭 원위치',14,Kit.CREAM_SOFT)
## The news on the card: a first catch of the species says so (it is
## trivially the longest too), a known species says when it beats its best.
func headline() -> String:
	if first_species: return '처음 잡은 어종'
	if active_record: return '개인 최고 길이'
	return ''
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
	var choice=-1
	if e is InputEventKey and e.pressed and not e.echo:
		if can_release_unrecorded and e.physical_keycode==KEY_X:
			_set_confirmation(true)
			return
		choice=[KEY_1,KEY_2,KEY_3,KEY_P].find(e.physical_keycode)
	if e is InputEventMouseMotion:
		hover=4 if can_release_unrecorded and unrecorded_rect().has_point(e.position) else -1
		for i in 4:
			if offers(i) and rect(i).has_point(e.position): hover=i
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
					if offers(i) and rect(i).has_point(e.position): choice=i
				if e.double_click:
					game.landing.zoom=1
					game.landing.angle=Vector2.ZERO
		if e.pressed and e.button_index in [4,5]:
			game.landing.zoom=clampf(game.landing.zoom*(1.11 if e.button_index==4 else .9),.55,1.85)
	if choice==3: photo()
	elif offers(choice): game.decide(['bag','release','tank'][choice])
func offers(i: int) -> bool:
	return i>=0 and i<4 and (i!=0 or game==null or game.can_bag_current())
func photo():
	busy=true
	dragging=false
	hide()
	await RenderingServer.frame_post_draw
	var image=get_viewport().get_texture().get_image()
	snap_name='Sanbit-%d-%d.png'%[int(game.pending.id),Time.get_ticks_msec()]
	var path=OS.get_system_dir(OS.SYSTEM_DIR_PICTURES).path_join(snap_name)
	note='사진 폴더에 저장했어요' if image.save_png(path)==OK else '사진을 저장하지 못했어요'
	busy=false
	show()
	queue_redraw()
