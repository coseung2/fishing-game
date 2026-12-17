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
var look_after=0
var _left_down:=false
var _right_down:=false
var _bite_tap:=false
var _drag_pixels:=0.0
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
const SanbitCatchProfile=preload('res://scripts/data/SanbitCatchProfile.gd')
var journal
var save_path=SAVE
# Read-only gameplay view of the active CatchJournal's committed records.
var records=[]
var _retry_from_disk=false
var _web_save_hint_shown=false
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
	_sync_tank_from_journal()
	menu('intro')
	if not journal.notice.is_empty(): status.text=journal.notice
	if OS.has_feature('web') and not OS.is_userfs_persistent():
		status.text+='     /     브라우저를 닫으면 기록이 사라질 수 있어요.'
func _sync_tank_from_journal():
	# The camera, backdrop and light are always the first three nodes.
	for i in range(tank.get_child_count()-1,2,-1): tank.get_child(i).free()
	var residents=records.filter(func(r): return r.get('place','tank')=='tank')
	for i in range(maxi(0,residents.size()-10),residents.size()): stock(residents[i])
func stock(rec):
	if tank.get_child_count()>=13: tank.get_child(3).free()
	var o=gear.fish(tank,int(rec.id),f.catalog[int(rec.id)].color)
	o.scale=Vector3.ONE*clampf(float(rec.cm)/50,.51,1.26)
func landed(i,cm):
	var coefficient := SanbitCatchProfile.grams_per_cm3_for(i)
	if coefficient<=0.0 or not (cm is float or cm is int) or not is_finite(cm) or cm<=0.0:
		return
	var grams=maxi(1,roundi(pow(cm,3)*coefficient*randf_range(.93,1.07)))
	pending={'id':i,'cm':snappedf(cm,.1),'grams':grams}
	menu('lift')
	landing.lift()
func present():
	var best=0.0
	for rec in records:
		if int(rec.id)==pending.id: best=maxf(best,rec.cm)
	menu('result')
	card.open(pending.cm>best)
	if not _web_save_hint_shown and OS.has_feature('web') and not OS.is_userfs_persistent():
		_web_save_hint_shown=true
		card.note='이 창을 닫으면 낚시 기록이 사라질 수 있어요.'
func decide(place):
	if screen!='result' or pending.is_empty() or card.confirming_unrecorded: return
	var target=journal
	if _retry_from_disk:
		target=CatchJournal.new(save_path,f.catalog.size())
		if not target.continues_history(records):
			card.save_failed('이전 기록을 확인할 수 없어요. 기록 파일은 그대로 둘게요.')
			return
	var rec=pending.duplicate()
	rec.place=place
	var error=target.append(rec)
	if error!=OK:
		var failure='저장하지 못했어요. 공간과 권한을 확인한 뒤 다시 선택해 주세요.'
		if error==ERR_BUSY:
			_retry_from_disk=true
			failure='기록이 바뀌었어요. 다시 선택하면 최신 기록을 읽어 저장해요.'
		elif error==ERR_FILE_CANT_READ:
			_retry_from_disk=true
			failure='기록을 읽지 못했어요. 저장 권한을 확인한 뒤 다시 선택해 주세요.'
		card.save_failed(failure)
		return
	if target!=journal:
		# Never adopt a retry snapshot or its tank until the new catch commits.
		journal=target
		records=journal.records
		_sync_tank_from_journal()
	elif place=='tank': stock(rec)
	_finish_catch(place,({'tank':'수족관 입수','bag':'보관 완료','release':'방생 완료'})[place])
func release_unrecorded():
	if screen!='result' or pending.is_empty(): return
	if not card.can_release_unrecorded or not card.confirming_unrecorded: return
	_finish_catch('release','기록 없이 방생했어요.')
func _finish_catch(place, notice):
	_retry_from_disk=false
	pending={}
	card.hide()
	if place=='release':
		menu('release')
		landing.release_fish()
	else:
		landing.clear_fish()
		menu('play')
	notify(notice)
func notify(text):
	message.text=text
	expire=3.4
func _drop_actions():
	_left_down=false
	_right_down=false
	_bite_tap=false
	_drag_pixels=0.0
	p.stop_actions()
	f.release_actions()

func menu(next):
	screen=next
	look_after=Time.get_ticks_msec()+300
	if next=='pause': set_audio(false)
	var play=screen=='play'
	_drop_actions()
	if not play and f.phase=='charge': f.cancel()
	if OS.has_feature("web"):
		Input.mouse_mode=Input.MOUSE_MODE_HIDDEN if play else Input.MOUSE_MODE_VISIBLE
		if play:
			JavaScriptBridge.eval("document.querySelector('canvas').requestPointerLock?.()?.catch(()=>console.info('Using free mouse look'))")
		else:
			JavaScriptBridge.eval("if(document.pointerLockElement) document.exitPointerLock()")
	else:
		Input.mouse_mode=Input.MOUSE_MODE_CAPTURED if play else Input.MOUSE_MODE_VISIBLE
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
			hint.text='클릭하면 낚시터로    /    마우스로 시점 이동     WASD 걷기     Shift 달리기     Space 점프\n왼쪽 길게 눌렀다 놓아 던지기   /   입질에 우클릭   /   우클릭 당기기 · 놓고 좌클릭 유지해 감기\nB 미끼     I 가방     J 도감     T 수족관     F 조명     M 새소리 켜기     Esc 일시 정지'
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
			var discovered:=0
			for i in f.catalog.size():
				var count=0
				var longest=0.0
				for rec in records:
					if int(rec.id)==i and (next=='book' or rec.get('place','tank')=='bag'):
						count+=1
						longest=maxf(longest,rec.cm)
				if next=='book':
					if count>0: discovered+=1
					hint.text+=('%02d     '%(i+1))+(f.catalog[i].name+'    ·    '+str(f.catalog[i].depth_min)+' ~ '+str(f.catalog[i].depth_max)+' m    /    최고 %.1f cm'%longest if count else '미발견')+'\n'
				else: hint.text+='%s     %d마리     최대 %.1f cm\n'%[f.catalog[i].name,count,longest]
			if next=='book':
				status.text='산빛 저수지     /     %d종 중 %d종 발견' % [f.catalog.size(),discovered]
			hint.text+='\n클릭해서 돌아가기'
func _input(e):
	if screen in ['lift','release','result']:
		if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode==KEY_M: set_audio(not audible)
		if screen=='result': card.handle(e)
		return
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode==KEY_ESCAPE:
			menu('pause')
			return
		if screen!='play': return
		match e.physical_keycode:
			KEY_M:
				set_audio(not audible)
			KEY_F: p.lamp.visible=not p.lamp.visible
			KEY_H:
				if f.phase=='idle':
					f.beginner=not f.beginner
					notify('자동 장력 보조' if f.beginner else '수동 장력 조절')
			KEY_B:
				if f.phase=='idle':
					f.bait=1-f.bait
					if f.bait==1:
						notify('새우 미끼: 지렁이보다 메기가 나올 비중이 높아요')
					else:
						notify('지렁이 미끼: 새우보다 송사리와 잉어가 나올 비중이 높아요')
			KEY_Q:
				_drop_actions()
				f.cancel('채비 회수')
			KEY_I: menu('bag')
			KEY_J: menu('book')
			KEY_T: menu('tank')
			KEY_E:
				if p.position.distance_to(Vector3(9,.8,42))<3: menu('tank')
			KEY_R:
				_drop_actions()
				f.cancel()
				p.position=Vector3(0,.65,36)
				p.rotation.y=0
				p.eye.rotation.x=-.11
			KEY_G: w.sun.shadow_enabled=not w.sun.shadow_enabled
	if e is InputEventMouseButton:
		if e.button_index not in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]: return
		if screen!='play':
			if e.pressed and not e.canceled and e.button_index==MOUSE_BUTTON_LEFT:
				menu('play')
			return
		if e.canceled:
			_drop_actions()
			if f.phase=='charge': f.cancel()
			return
		if e.button_index==MOUSE_BUTTON_RIGHT:
			if e.pressed==_right_down: return
			_right_down=e.pressed
			p.zoom=e.pressed and f.phase=='idle'
			f.pull(e.pressed,p,w)
			return
		if e.pressed==_left_down: return
		_left_down=e.pressed
		if e.pressed:
			if f.phase not in ['idle','bite','fight']: return
			p.zoom=false
			_bite_tap=f.phase=='bite' and OS.has_feature('web') and not p.has_capture()
			_drag_pixels=0.0
			if not _bite_tap: f.click(true,p,w)
		else:
			if _bite_tap and _drag_pixels<=8.0 and f.phase=='bite': f.click(true,p,w)
			_bite_tap=false
			f.click(false,p,w)
	if e is InputEventMouseMotion and screen=='play':
		if _bite_tap: _drag_pixels+=e.relative.length()
		if Time.get_ticks_msec()>look_after and e.relative.length()<300: p.look(e)
func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT or what==NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if screen=='play': menu('pause')
		elif audible: set_audio(false)
func _physics_process(dt):
	if screen!='play': return
	var footwork=f.phase in ['wait','bite','fight']
	p.step(dt,f.phase=='idle',f.stance if footwork else null)
	var last=f.phase
	f.tick(dt,p,gear.tip.global_position)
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
	if screen!='play':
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
