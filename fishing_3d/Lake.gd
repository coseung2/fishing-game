extends Node3D
var w=preload('res://Reservoir.gd').new()
var p=preload('res://Walker.gd').new()
var f=preload('res://Angling.gd').new()
var gear=preload('res://Tackle.gd').new()
var wind=AudioStreamPlayer.new()
var shore_audio=AudioStreamPlayer.new()
var splash=AudioStreamPlayer3D.new()
var audible=false
var ring_time=10.0
var ring_at=Vector3.ZERO
var audio=AudioStreamPlayer.new()
var hud=preload("res://Hud.gd").new()
var ui=CanvasLayer.new()
const FishingPointer=preload('res://scripts/input/FishingPointer.gd')
var pointer=FishingPointer.new()
var pointer_help
var _tap_to_strike=false
var screen='intro'
var title
var hint
var status
var dot
var message
var shade=ColorRect.new()
var expire=0.0
var landing=preload('res://Landing.gd').new()
var card=preload('res://CatchCard.gd').new()
var pending={}
const CatchJournal=preload('res://scripts/save/CatchJournal.gd')
var journal
var save_path=SAVE
var records=[]
var tank=Node3D.new()
var tank_cam=Camera3D.new()
var prev_screen=''
const SAVE='user://reservoir_demo_v1.json'
func label(size,x,y,wide,high):
	var l=Label.new()
	ui.add_child(l)
	l.anchor_left=x
	l.anchor_top=y
	l.size=Vector2(wide,high)
	l.add_theme_font_override('font',preload('res://Gowun.ttf'))
	l.add_theme_font_size_override('font_size',size)
	l.add_theme_color_override('font_color',Color('fff4dd'))
	l.add_theme_color_override('font_shadow_color',Color('151827cb'))
	l.add_theme_constant_override('shadow_offset_y',2)
	l.add_theme_constant_override('shadow_outline_size',4)
	l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return l
func _ready():
	add_child(w)
	add_child(p)
	p.position=Vector3(.31,.62,27)
	p.rotation.y=.43
	add_child(f)
	add_child(gear)
	gear.setup(w,p.eye)
	add_child(landing)
	landing.setup(self)
	f.landed.connect(landed)
	f.notice.connect(notify)
	audio.stream=preload('res://birds.mp3')
	audio.stream.loop=true
	audio.volume_db=-17
	wind.stream=preload('res://nature/wind.mp3')
	shore_audio.stream=preload('res://nature/shore.mp3')
	splash.stream=preload('res://nature/cast.mp3')
	splash.unit_size=9
	splash.volume_db=-6
	for layer in [wind,shore_audio]:
		layer.stream.loop=true
		layer.volume_db=-20
		add_child(layer)
	add_child(splash)
	add_child(audio)
	add_child(ui)
	ui.add_child(shade)
	ui.add_child(hud)
	hud.game=self
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color=Color('09161b30')
	shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	title=label(66,.066,.49,900,100)
	hint=label(21,.07,.66,1070,100)
	status=label(20,.045,.055,1170,45)
	pointer_help=label(18,.045,.12,1170,36)
	pointer.setup()
	dot=label(27,.5,.5,35,40)
	dot.position-=Vector2(5,21)
	dot.text='·'
	message=label(25,.5,.84,1040,64)
	message.position.x-=520
	message.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	message.modulate=Color('ffd38c')
	card.game=self
	ui.add_child(card)
	journal=CatchJournal.new(save_path,f.catalog.size())
	records=journal.records
	add_child(tank)
	tank.position=Vector3(0,220,0)
	tank.add_child(tank_cam)
	tank_cam.position.z=3.6
	tank_cam.fov=48
	var bg=BoxMesh.new()
	bg.size=Vector3(20,12,.12)
	w.draw_mesh(tank,bg,Vector3(0,0,-2),w.material('154559'))
	var glow=OmniLight3D.new()
	glow.position=Vector3(0,1,1)
	glow.light_color=Color('88edff')
	glow.light_energy=4
	tank.add_child(glow)
	var residents=records.filter(func(r): return r.get('place','tank')=='tank')
	for j in range(maxi(0,residents.size()-10),residents.size()): stock(residents[j])
	menu('intro')
	if not journal.notice.is_empty(): status.text=journal.notice
	if OS.has_feature('web') and not OS.is_userfs_persistent():
		status.text+='     /     브라우저를 닫으면 기록이 사라질 수 있어요.'
func stock(rec):
	if tank.get_child_count()>=13: tank.get_child(3).free()
	var o=gear.fish(tank,int(rec.id),f.catalog[int(rec.id)].color)
	o.scale=Vector3.ONE*clampf(float(rec.cm)/50,.51,1.26)
func landed(i,cm):
	var grams=maxi(1,roundi(pow(cm,3)*[.009,.017,.008,.012,.011][i]*randf_range(.93,1.07)))
	pending={'id':i,'cm':snappedf(cm,.1),'grams':grams}
	menu('lift')
	landing.lift()
func present():
	var best=0.0
	for rec in records:
		if int(rec.id)==pending.id: best=maxf(best,rec.cm)
	menu('result')
	card.open(pending.cm>best)
func decide(place):
	if screen!='result' or pending.is_empty(): return
	var rec=pending.duplicate()
	rec.place=place
	var error=journal.append(rec)
	if error!=OK:
		card.note='저장하지 못했어요. 저장 공간과 권한을 확인한 뒤 다시 선택해 주세요.'
		if error==ERR_BUSY: card.note='기록이 변경됐어요. 원본을 복원한 뒤 다시 선택해 주세요.'
		if error==ERR_FILE_CANT_READ: card.note='기록을 읽지 못했어요. 저장 권한을 확인하고 다시 시작해 주세요.'
		card.queue_redraw()
		return
	pending={}
	card.hide()
	if place=='release':
		menu('release')
		landing.release_fish()
	else:
		if place=='tank': stock(rec)
		landing.clear_fish()
		menu('play')
	notify(({'tank':'수족관 입수','bag':'보관 완료','release':'방생 완료'})[place])
func notify(text):
	message.text=text
	expire=3.4
func menu(next, capture_click=false):
	screen=next
	if next=='pause': set_audio(false)
	var play=screen=='play'
	_reset_hand()
	if play: pointer.begin(capture_click)
	else: pointer.stop()
	_show_pointer_help()
	tank_cam.current=next=='tank'
	if next!='tank': p.eye.current=true
	gear.rod.visible=play
	dot.visible=play
	shade.visible=not play and next!='tank'
	title.visible=not play
	hint.visible=not play
	message.hide()
	hud.visible=play
	status.visible=not play
	status.text='물빛 산책     /     산빛 저수지'
	title.anchor_top=.49
	title.offset_top=0
	hint.anchor_top=.66
	hint.offset_top=0
	match screen:
		'lift','release','result':
			title.hide()
			hint.hide()
			shade.hide()
			status.hide()
		'intro','pause':
			title.text='산빛 저수지' if next=='intro' else '잠시 쉬어 가기'
			hint.text='클릭 또는 Enter로 낚시 시작     WASD 걷기     좌우 방향키 시점     Shift 달리기     Space 점프\n마우스로 시점 이동     왼쪽 버튼을 길게 눌렀다 놓아 던지기     입질이 오면 계속 누르기\nB 미끼     I 가방     J 도감     T 수족관     F 조명     M 새소리 켜기     Esc 일시 정지'
		'tank':
			title.text='나의 수족관'
			title.anchor_top=.085
			hint.anchor_top=.84
			hint.text='최근 입수한 물고기 %d마리   ·   클릭해서 돌아가기' % (tank.get_child_count()-3)
		'bag','book':
			title.anchor_top=.14
			hint.anchor_top=.32
			title.text='어류 도감' if next=='book' else '보관함    %d마리' % records.filter(func(r): return r.get('place','tank')=='bag').size()
			hint.text=''
			for i in f.catalog.size():
				var count=0
				var longest=0.0
				for rec in records:
					if int(rec.id)==i and (next=='book' or rec.get('place','tank')=='bag'):
						count+=1
						longest=maxf(longest,rec.cm)
				if next=='book': hint.text+=('%02d     '%(i+1))+(f.catalog[i].name+'    ·    '+str(f.catalog[i].depth_min)+' ~ '+str(f.catalog[i].depth_max)+' m    /    최고 %.1f cm'%longest if count else '미발견')+'\n'
				else: hint.text+='%s     %d마리     최대 %.1f cm\n'%[f.catalog[i].name,count,longest]
			hint.text+='\n클릭해서 돌아가기'
func _reset_hand():
	pointer.reset_gesture()
	_tap_to_strike=false
	p.zoom=false
	f.held=false
	if f.phase=='charge': f.cancel()

func _show_pointer_help():
	pointer_help.visible=screen=='play' and pointer.mode in ['pending','drag']
	var copy='마우스를 고정하는 중…' if pointer.mode=='pending' else '끌어서 시점 이동  /  누른 채 움직이지 않고 던지기  /  입질엔 톡, 이후 눌러 감기  /  L 고정 시도'
	if pointer_help.text!=copy: pointer_help.text=copy

func _poll_pointer():
	var before=pointer.mode
	if not pointer.poll():
		menu('pause')
		status.text='마우스 연결이 풀렸어요. 클릭해서 다시 고정하거나 Enter로 돌아가세요.'
		return false
	if before!=pointer.mode: _show_pointer_help()
	return true

func _turn_view(delta: Vector2):
	if delta.is_finite() and delta!=Vector2.ZERO: p.look(delta.limit_length(300.0))

func _input(e):
	if screen=='play' and (not e is InputEventMouseMotion or (pointer.mode=='drag' and pointer.down)):
		if not _poll_pointer(): return
	if screen in ['lift','release','result']:
		if e is InputEventKey and e.pressed and e.physical_keycode==KEY_M: set_audio(not audible)
		if screen=='result': card.handle(e)
		return
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode==KEY_ESCAPE:
			menu('pause')
			return
		if screen!='play':
			if e.keycode in [KEY_ENTER,KEY_KP_ENTER]: menu('play')
			return
		match e.physical_keycode:
			KEY_L:
				if OS.has_feature('web') and pointer.mode=='drag' and not pointer.down and f.phase=='idle':
					pointer.begin(true)
					_show_pointer_help()
			KEY_M:
				set_audio(not audible)
			KEY_F: p.lamp.visible=not p.lamp.visible
			KEY_H:
				if f.phase=='idle':
					f.beginner=not f.beginner
					notify('자동 장력 보조' if f.beginner else '수동 장력 조절')
			KEY_B:
				if f.phase=='idle': f.bait=1-f.bait
			KEY_Q: f.cancel('채비 회수')
			KEY_I: menu('bag')
			KEY_J: menu('book')
			KEY_T: menu('tank')
			KEY_E:
				if p.position.distance_to(Vector3(9,.8,42))<3: menu('tank')
			KEY_R:
				f.cancel()
				p.position=Vector3(0,.65,36)
				p.rotation.y=0
				p.eye.rotation.x=-.11
			KEY_G: w.sun.shadow_enabled=not w.sun.shadow_enabled
	if e is InputEventMouseButton:
		if screen!='play':
			if e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
				menu('play',e.device!=InputEvent.DEVICE_ID_EMULATION)
			return # The entry down/up isn't a fishing gesture.
		# Include queued captured motion when releasing the cast between frames.
		_turn_view(pointer.web_motion(get_viewport().get_visible_rect().size))
		if e.is_canceled():
			_reset_hand()
			return
		if e.button_index==MOUSE_BUTTON_LEFT:
			if e.pressed:
				if pointer.press(e.device,e.position):
					# An unlocked look drag must not set the hook on its down event.
					_tap_to_strike=pointer.uses_drag and f.phase=='bite'
					if not _tap_to_strike: f.click(true,p,w)
			else:
				var released=pointer.release(e.device,e.position)
				match released:
					FishingPointer.Release.FISH:
						if _tap_to_strike and f.phase=='bite': f.click(true,p,w)
						f.click(false,p,w)
					FishingPointer.Release.DRAG:
						f.held=false
						if f.phase=='charge': f.cancel()
				if released!=FishingPointer.Release.IGNORE: _tap_to_strike=false
		if e.button_index==MOUSE_BUTTON_RIGHT: p.zoom=e.pressed
	if e is InputEventMouseMotion and screen=='play':
		var delta=pointer.motion(e.device,e.position,e.relative)
		if pointer.dragging:
			f.held=false
			if f.phase=='charge': f.cancel()
		_turn_view(delta)

func _notification(what):
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		if screen=='play': menu('pause')
		elif audible: set_audio(false)

func _exit_tree():
	pointer.stop()

func _physics_process(dt):
	if screen!='play' or not _poll_pointer(): return
	p.step(dt,f.phase=='idle')
	var last=f.phase
	f.tick(dt,p)
	if screen!='play': return
	ring_time+=dt
	if (last=='flight' and f.phase=='wait') or (last=='wait' and f.phase=='bite') or (last=='fight' and f.phase=='idle'):
		ring_at=f.bob
		ring_time=0.0
		if audible:
			splash.position=ring_at
			splash.volume_db=-15 if last=='wait' else -6
			splash.pitch_scale=randf_range(1.05,1.3)
			splash.play()
	w.water.material_override.set_shader_parameter('ring',Vector3(ring_at.x,ring_at.z,ring_time))
	if audible:
		var land=smoothstep(-1.0,8.0,w.shore(p.position.x,p.position.z))
		var room=10 if abs(p.position.x-8)<3.5 and abs(p.position.z-42)<3 else 0
		shore_audio.volume_db=lerpf(shore_audio.volume_db,-10-16*land-room,dt*2)
		wind.volume_db=lerpf(wind.volume_db,-19+7*land-room,dt*2)
		audio.volume_db=lerpf(audio.volume_db,-19+6*land-room,dt*2)
	gear.update_gear(f)
	landing.follow()
	expire-=dt
func _process(_dt):
	if screen=='play':
		_turn_view(pointer.web_motion(get_viewport().get_visible_rect().size))
	else:
		ring_time+=_dt
		w.water.material_override.set_shader_parameter('ring',Vector3(ring_at.x,ring_at.z,ring_time))
	w.reflect_lake(p.eye)
	if screen=='tank':
		for i in range(3,tank.get_child_count()):
			var obj=tank.get_child(i)
			var a=Time.get_ticks_msec()*.00055+i*1.68
			obj.position=Vector3(1.84*sin(a),.79*sin(a*.48+i),.44*cos(a))
			obj.rotation.y=atan2(.44*sin(a),1.84*cos(a))

func set_audio(enabled):
	audible=enabled
	for layer in [audio,wind,shore_audio]:
		if enabled: layer.play(randf_range(1.0,12.0))
		else: layer.stop()
	if not audible: splash.stop()
