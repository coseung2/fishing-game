extends Node3D
var w=preload('res://Reservoir.gd').new()
var p=preload('res://Walker.gd').new()
var f=preload('res://Angling.gd').new()
var gear=preload('res://Tackle.gd').new()
var wind=AudioStreamPlayer.new()
var shore_audio=AudioStreamPlayer.new()
var splash=AudioStreamPlayer3D.new()
var audible=false
var fx=preload('res://SurfaceFX.gd').new()
var audio=AudioStreamPlayer.new()
var hud=preload("res://Hud.gd").new()
var ui=CanvasLayer.new()
var look_after=0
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
var save_path=SAVE
var records=[]
var tank=Node3D.new()
var tank_mat=ShaderMaterial.new()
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
const Waters=preload('res://Waters.gd')
var selection=0
var page=0
var sample_index=0
var sample
const FishLibrary=preload('res://FishLibrary.gd')
func browse(delta):
	if FishLibrary.scans.is_empty(): return
	sample_index=wrapi(sample_index+delta,0,FishLibrary.scans.size())
	var data=FishLibrary.scans[sample_index]
	if sample==null:
		sample=preload('res://Specimen.gd').new()
		tank_cam.add_child(sample)
		sample.position=Vector3(0,0,-1.05)
		sample.scale=Vector3.ONE*.82
		sample.motion(1.4,.025)
	sample.display_model(data.uid,true)
	sample.rotation=Vector3.ZERO
	var label=data.title.split('🐟')[-1].strip_edges().left(48)
	if f.discovered.has(f.base_count+sample_index): label='✓ '+label
	if label.is_empty(): label=data.uid.left(8)
	hint.text='%s  ·  %d / %d\n← → 전환   PgUp/PgDn 10칸   A D 회전   Enter 조사 낚시   Esc 복귀'%[label,sample_index+1,FishLibrary.scans.size()]

func travel(id):
	f.cancel()
	landing.clear_fish()
	var old=w
	remove_child(old)
	old.queue_free()
	w=preload('res://Reservoir.gd').new()
	w.site=id
	add_child(w)
	selection=id
	gear.world=w
	fx.mat=w.water.material_override
	fx.pulse=Vector4(0,0,5,0)
	fx.previous=fx.pulse
	fx.drops.hide()
	w.sun.shadow_enabled=fx.detailed
	for mat in [fx.mat,w.reed_mat]: mat.set_shader_parameter('detail',fx.detailed)
	f.survey=-1
	f.pool=f.at_site(id)
	f.focus=f.objective()
	p.position=Vector3(0,.65,27)
	p.rotation.y=0
	p.eye.rotation.x=-.13
	p.velocity=Vector3.ZERO
	menu('play')
	notify(Waters.MAPS[id][0])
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
	if FileAccess.file_exists(save_path):
		var saved=JSON.parse_string(FileAccess.get_file_as_string(save_path))
		if saved is Array:
			for item in saved:
				if not item is Dictionary or not item.has('id') or not item.has('cm'): continue
				if item.has('uid'):
					var found=FishLibrary.scans.find_custom(func(entry): return entry.uid==item.uid)
					if found<0: continue
					item.id=f.base_count+found
				if int(item.id)>=0 and int(item.id)<f.catalog.size(): records.append(item)
	for record in records: f.discovered[int(record.id)]=true
	f.pool=f.at_site(w.site)
	f.focus=f.objective()
	add_child(fx)
	fx.setup(w.water.material_override)
	add_child(tank)
	tank.position=Vector3(0,220,0)
	tank.add_child(tank_cam)
	tank_cam.position.z=3.6
	tank_cam.fov=48
	var bg=BoxMesh.new()
	bg.size=Vector3(20,12,.12)
	tank_mat.shader=preload('res://Tank.gdshader')
	w.draw_mesh(tank,bg,Vector3(0,0,-2),tank_mat)
	var glow=OmniLight3D.new()
	glow.position=Vector3(0,1,1)
	glow.light_color=Color('88edff')
	glow.light_energy=4
	tank.add_child(glow)
	var residents=records.filter(func(r): return r.get('place','tank')=='tank')
	for j in range(maxi(0,residents.size()-10),residents.size()): stock(residents[j])
	menu('intro')
func stock(rec):
	if tank.get_child_count()>=13: tank.get_child(3).free()
	var o=gear.fish(tank,int(rec.id),f.catalog[int(rec.id)].color)
	o.coating.set_shader_parameter('aquarium',true)
	o.scale=Vector3.ONE*clampf(float(rec.cm)/50,.51,1.26)
func landed(i,cm):
	var grams=maxi(1,roundi(pow(cm,3)*f.catalog[i].mass_factor*randf_range(.93,1.07)))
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
	if rec.id>=f.base_count:
		rec.uid=f.catalog[rec.id].scan
		f.survey=-1
	records.append(rec)
	var new_entry=not f.discovered.has(int(rec.id))
	f.discovered[int(rec.id)]=true
	if rec.id==f.focus: f.focus=f.objective()
	var file=FileAccess.open(save_path,FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(records))
		file.close()
	pending={}
	card.hide()
	var badge=('첫 발견 · %s   %d/%d'%[f.catalog[rec.id].name,f.caught_count(),f.base_count]) if new_entry else ''
	if rec.has('uid'): badge='표본 조사 완료 · %d / %d'%[f.discovered.size()-f.caught_count(),FishLibrary.scans.size()]
	if place=='release':
		menu('release')
		landing.release_fish()
	else:
		if place=='tank': stock(rec)
		landing.clear_fish()
		menu('play')
	notify(badge if new_entry and file else ({'tank':'수족관 입수','bag':'보관 완료','release':'방생 완료'})[place] if file else '기기에 저장되지 않았습니다')
func notify(text):
	message.text=text
	expire=3.4
func menu(next):
	if sample!=null and next!='museum':
		sample.free()
		sample=null
	for j in range(3,tank.get_child_count()): tank.get_child(j).visible=next!='museum'
	screen=next
	look_after=Time.get_ticks_msec()+300
	if next=='pause': set_audio(false)
	var play=screen=='play'
	p.turn=0
	p.zoom=false
	f.held=false
	f.release_rod()
	if not play and f.phase=='charge': f.cancel()
	if OS.has_feature("web"):
		Input.mouse_mode=Input.MOUSE_MODE_HIDDEN if play else Input.MOUSE_MODE_VISIBLE
		if play:
			JavaScriptBridge.eval("document.querySelector('canvas').requestPointerLock?.()?.catch(()=>console.info('Using free mouse look'))")
		else:
			JavaScriptBridge.eval("if(document.pointerLockElement) document.exitPointerLock()")
	else:
		Input.mouse_mode=Input.MOUSE_MODE_CAPTURED if play else Input.MOUSE_MODE_VISIBLE
	tank_cam.current=next in ['tank','museum']
	if next not in ['tank','museum']: p.eye.current=true
	gear.rod.visible=play
	dot.visible=play
	shade.visible=not play and next not in ['tank','museum']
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
			hint.text='클릭하면 낚시터로    /    마우스로 시점 이동     WASD 걷기     Shift 달리기     Space 점프\n좌클릭 길게 후 놓기 · 던지기     입질 우클릭 · 챔질     좌클릭 · 감기\nWASD 추적     우클릭 드래그 · 반대 당김     휠 · 드랙     Shift · 줄 풀기\nN 낚시터 이동     B 미끼     I 가방     J 도감     T 수족관    V 표본실     F 조명     M 새소리 켜기     Esc 일시 정지'
		'museum':
			title.anchor_top=.1
			title.text='표본실  %d / %d'%[f.discovered.size()-f.caught_count(),FishLibrary.scans.size()]
			hint.anchor_top=.8
			browse(0)
		'tank':
			title.text='나의 수족관'
			title.anchor_top=.085
			hint.anchor_top=.84
			hint.text='최근 입수한 물고기 %d마리   ·   클릭해서 돌아가기' % (tank.get_child_count()-3)
		'waters':
			title.anchor_top=.16
			title.text='낚시터 선택'
			hint.anchor_top=.36
			var item=Waters.MAPS[selection]
			var names=[]
			var region_pool=f.at_site(selection)
			var n=0
			for id in region_pool:
				if f.discovered.has(id): n+=1
				elif names.size()<3: names.append(f.catalog[id].name)
			names.push_front('발견 %d/%d'%[n,region_pool.size()])
			hint.text='%02d / %02d     %s    ·    %s\n\n%s\n\n←  →  선택     Enter 이동     Esc 돌아가기'%[selection+1,Waters.MAPS.size(),['중위도','적도','극지'][item[1]],item[0],'  ·  '.join(names)]
		'bag','book':
			title.anchor_top=.14
			hint.anchor_top=.32
			title.text='도감  %d / %d'%[f.caught_count(),f.base_count] if next=='book' else '보관함    %d마리' % records.filter(func(r): return r.get('place','tank')=='bag').size()
			hint.text=''
			var items=range(f.base_count) if next=='book' else f.discovered.keys().filter(func(k): return records.any(func(rec): return int(rec.id)==k and rec.get('place','tank')=='bag'))
			page=wrapi(page,0,maxi(1,ceili(items.size()/5.)))
			for i in items.slice(page*5,page*5+5):
				var count=0
				var longest=0.0
				for rec in records:
					if int(rec.id)==i and (next=='book' or rec.get('place','tank')=='bag'):
						count+=1
						longest=maxf(longest,rec.cm)
				if next=='book': hint.text+=('%02d     '%(i+1))+(f.catalog[i].name+'    ·    '+str(f.catalog[i].depth_min)+' ~ '+str(f.catalog[i].depth_max)+' m    /    최고 %.1f cm'%longest if count else ('미발견   ·   '+Waters.MAPS[int(f.catalog[i].sites[0])][0] if i>=15 else '미발견'))+'\n'
				else: hint.text+='%s     %d마리     최대 %.1f cm\n'%[f.catalog[i].name,count,longest]
			hint.text+='\n←  %d / %d  →     클릭해서 돌아가기'%[page+1,maxi(1,ceili(items.size()/5.))]
func _input(e):
	if screen in ['lift','release','result']:
		if e is InputEventKey and e.pressed and e.physical_keycode==KEY_M: set_audio(not audible)
		if screen=='result': card.handle(e)
		return
	if e is InputEventKey and e.pressed and not e.echo:
		if screen=='museum':
			match e.keycode:
				KEY_ENTER,KEY_KP_ENTER:
					if f.phase=='idle':
						f.survey=f.base_count+sample_index
						menu('play')
						notify('조사 낚시 · 다음 한 마리   /   Q 취소')
				KEY_PAGEUP: browse(-10)
				KEY_PAGEDOWN: browse(10)
				KEY_LEFT: browse(-1)
				KEY_RIGHT: browse(1)
				KEY_ESCAPE: menu('play')
			return
		if screen=='waters':
			match e.keycode:
				KEY_LEFT,KEY_RIGHT:
					selection=wrapi(selection+(1 if e.keycode==KEY_RIGHT else -1),0,Waters.MAPS.size())
					menu('waters')
				KEY_ENTER,KEY_KP_ENTER: travel(selection)
				KEY_ESCAPE: menu('play')
			return
		if screen in ['bag','book'] and e.keycode in [KEY_LEFT,KEY_RIGHT]:
			page+=1 if e.keycode==KEY_RIGHT else -1
			menu(screen)
			return
		if e.keycode==KEY_ESCAPE:
			menu('pause')
			return
		if screen!='play': return
		match e.physical_keycode:
			KEY_V:
				if f.phase=='idle': menu('museum')
			KEY_N:
				if f.phase=='idle':
					selection=w.site
					menu('waters')
			KEY_M:
				set_audio(not audible)
			KEY_F: p.lamp.visible=not p.lamp.visible
			KEY_H:
				if f.phase=='idle':
					f.beginner=not f.beginner
					notify('자동 장력 보조' if f.beginner else '수동 장력 조절')
			KEY_B:
				if f.phase=='idle':
					f.bait=(f.bait+1)%f.baits.size()
					notify('미끼 · '+f.bait_names[f.bait])
			KEY_Q:
				f.survey=-1
				f.cancel('채비 회수')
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
			KEY_G:
				fx.detailed=not fx.detailed
				w.sun.shadow_enabled=fx.detailed
				for mat in [w.water.material_override,w.reed_mat,tank_mat]:
					mat.set_shader_parameter('detail',fx.detailed)
				get_tree().call_group('reservoir_fish','set_detail',fx.detailed)
				notify('그래픽 · 고급' if fx.detailed else '그래픽 · 절약')
	if e is InputEventMouseButton:
		if screen!='play':
			if e.pressed and e.button_index==1:
				menu('play')
			return
		if e.button_index==1: f.click(e.pressed,p,w)
		if e.button_index==MOUSE_BUTTON_RIGHT:
			p.zoom=e.pressed and f.phase=='idle'
			f.rod_button(e.pressed,p,w)
		if e.pressed and f.phase=='fight' and e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			f.drag_level=clampi(f.drag_level+(1 if e.button_index==MOUSE_BUTTON_WHEEL_UP else -1),1,10)
	if e is InputEventMouseMotion and screen=='play' and Time.get_ticks_msec()>look_after and e.relative.length()<300:
			if f.rod_down: f.sweep_by(e.relative.x)
			else: p.look(e)
func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		if screen=='play': menu('pause')
		elif audible: set_audio(false)
func _physics_process(dt):
	if screen!='play': return
	p.step(dt,f.phase=='idle')
	var last=f.phase
	var before=f.bob
	f.tick(dt,p)
	if (last=='flight' and f.phase=='wait') or (last=='wait' and f.phase=='bite') or (last=='fight' and f.phase=='idle' and screen=='play'):
		fx.impact(f.bob,.34 if last=='wait' else (.62+.38*f.power if last=='flight' else 1.05))
		if audible:
			splash.position=f.bob
			splash.volume_db=-15 if last=='wait' else -6
			splash.pitch_scale=randf_range(1.05,1.3)
			splash.play()
	fx.advance(dt,f.bob,f.bob-before,f.phase=='fight')
	if screen!='play': return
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
	if screen=='museum' and sample!=null:
		sample.rotation.y+=_dt*2.*(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)))
	if screen!='play':
		fx.advance(_dt,f.bob,Vector3.ZERO,false)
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
