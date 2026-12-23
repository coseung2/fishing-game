extends Node3D
## Plain drops pooled for spray() off the photoreal tier.
const DROPS:=42
const TugSurfaceCue:=preload("res://scripts/fishing/TugSurfaceCue.gd")
const Net:=preload('res://assets/LandingNet.gd')
var game
var specimen
var net=Node3D.new()
var origin=Vector3.ZERO
var elapsed=0.0
var jumping=false
var zoom=1.0
var angle=Vector2.ZERO
var drops=[]
var destination=Vector3.ZERO
var netted=false
var real_size=.5
var _tug_surface:TugSurfaceCue
func setup(lake):
	game=lake
	net=Net.build()
	add_child(net)
	net.hide()
	var geo=SphereMesh.new()
	geo.rings=3
	geo.radial_segments=6
	var mat=StandardMaterial3D.new()
	mat.albedo_color=Color('bfe2ec')
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	for i in DROPS:
		var drop=lake.w.draw_mesh(self,geo,Vector3.ZERO,mat)
		drop.layers=2
		drop.hide()
		drops.append([drop,Vector3.ZERO,0.])
## foam false for water shaken off a fish in the air: drops only.
func spray(pos,amount,force,foam:=true):
	# Photoreal: lit droplets, spray and foam in place of the plain drops.
	if game.w.splash_burst(pos,force,float(amount)/DROPS,foam): return
	for i in amount:
		var drop=drops[i]
		drop[0].position=pos+Vector3(randf_range(-.14,.14),0,randf_range(-.08,.08))*force
		drop[0].scale=Vector3(.014,.034,.014)*randf_range(.45,1.6)*force
		drop[0].show()
		drop[1]=Vector3(randf_range(-1,1),randf_range(.4,2.7),randf_range(-1,1))*force
		drop[2]=.65
func ripple(pos):
	game.ring_at=pos
	game.ring_time=0
	spray(pos,DROPS,1.1)
	if game.audible:
		game.splash.position=pos
		game.splash.play()
func create_fish():
	var f=game.f
	specimen=game.gear.fish(self,f.index,f.hooked_cm,f.appearance_seed)
	specimen.in_open_air()
	real_size=f.hooked_cm*.01
	specimen.scale=Vector3.ONE*real_size
	specimen.motion(8,.16)
	specimen.feel(&'fight')
	jumping=false
	_was=f.bob
	_nose=Vector3.ZERO
	_pose=0.0
	_leap_at=randf_range(2.5,6.0)
	_leap=-1.0
## While a catch is looked at the water behind it is a little darker.
var _veil: MeshInstance3D
func _stand_out(on: bool):
	if _veil==null:
		if not on: return
		_veil=MeshInstance3D.new()
		var sheet:=QuadMesh.new()
		sheet.size=Vector2(16,10)
		_veil.mesh=sheet
		var dark:=StandardMaterial3D.new()
		dark.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		dark.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		dark.albedo_color=Color(.025,.034,.038,.66)
		dark.render_priority=60
		_veil.material_override=dark
		_veil.layers=2
		_veil.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		game.p.eye.add_child(_veil)
	_veil.visible=on
func clear_fish():
	_stand_out(false)
	if _tug_surface!=null: _tug_surface.clear()
	if is_instance_valid(specimen): specimen.queue_free()
	specimen=null
	net.hide()
	game.gear.line.hide()
	game.gear.bob.hide()
## Where the fish was, which way it swims, and how far it lies on its side.
var _was:=Vector3.ZERO
var _nose:=Vector3.ZERO
var _pose:=0.0
## A jump: seconds until the next, and since this one began.
var _leap_at:=4.0
var _leap:=-1.0
## How high a jump goes for the fish's length, and no higher (m).
const LEAPS:=1.3
const LEAPS_M:=.55
const GRAVITY:=9.8
func follow(dt:float):
	var f=game.f
	if f.phase not in ['fight','land']:
		if specimen!=null: clear_fish()
		return
	if not specimen: create_fish()
	if f.phase=='land':
		_beside_bank(dt)
		return
	var point:Vector3=f.bob
	if f.tug!=null: point.y=-f.tug.fz
	else:
		var far_ratio=clampf(f.state.distance/f.initial,0,1)
		point.y=-.065-far_ratio*.34-f._sunk*.73
	point.y+=_jump(dt)
	if (point.y>0)!=jumping:
		jumping=point.y>0
		ripple(Vector3(point.x,0,point.z))
	_swim(point,dt)
	_hang()
	if f.tug!=null:
		if _tug_surface==null:
			_tug_surface=TugSurfaceCue.new()
			add_child(_tug_surface)
		var away:=Vector3(-sin(f.cast_yaw),0,-cos(f.cast_yaw))
		var real_at:Vector3=away*f.tug.fy+away.cross(Vector3.UP)*f.tug.fx
		_tug_surface.step(dt,f.tug.mode,f.tug.fz,f.tug.reach(),real_at,f.hook,game.w)
	elif _tug_surface!=null:
		_tug_surface.clear()
## A few kinds jump, now and then: up and down again as anything thrown is.
func _jump(dt:float)->float:
	var f=game.f
	if not f.catalog[f.index].get('leaps',false): return 0.0
	if _leap<0.0:
		_leap_at-=dt
		if _leap_at>0.0 or float(f.state.get('stamina',0.0))<25.0: return 0.0
		_leap=0.0
	_leap+=dt
	var high:=minf(real_size*LEAPS,LEAPS_M)+.35
	var up:=sqrt(2.0*GRAVITY*high)
	var at:=up*_leap-.5*GRAVITY*_leap*_leap
	if at<0.0:
		_leap=-1.0
		_leap_at=randf_range(6.0,13.0)
		return 0.0
	return at
## Body and tail follow where it really goes: a fish drawn in comes head first
## behind the line, one that runs turns away from it.
func _swim(point:Vector3,dt:float)->void:
	var f=game.f
	var went:Vector3=(point-_was)*Vector3(1,0,1)
	_was=point
	var speed:=went.length()/maxf(dt,.0001)
	var to_rod:Vector3=((game.gear.tip.global_position-point)*Vector3(1,0,1)).normalized()
	var way:Vector3=(went.normalized() if speed>.12 else to_rod)
	if _nose==Vector3.ZERO: _nose=to_rod
	_nose=_nose.lerp(way,1.0-exp(-dt*3.2)).normalized() if _nose.dot(way)>-.98 else (_nose+_nose.cross(Vector3.UP)*.1).normalized()
	var beat:=clampf(5.0+speed*5.5,4.0,13.0)/clampf(sqrt(real_size/.3),.8,1.7)
	specimen.motion(beat,.16)
	specimen.position=point
	var a:float=f.timer
	var rise:=clampf((GRAVITY*.12*(1.0-_leap*3.0)) if _leap>=0.0 else 0.0,-1.0,1.0)
	# Tired, it goes over on its side.
	var spent:=1.0-smoothstep(12.0,45.0,float(f.state.get('stamina',100.0)))
	_pose=move_toward(_pose,.75*spent,dt*.8)
	specimen.rotation=Vector3(.06*sin(a*2.3)+_pose,atan2(-_nose.z,_nose.x),rise+.04*sin(a*1.9))
func _hang()->void:
	var f=game.f
	game.gear.bob.hide()
	f.hook=specimen.to_global(Vector3(.47,0,0))
	f.span_m=game.gear.tip.global_position.distance_to(f.hook)
	game.gear.connect_hanging_line(f.hook,game.w.swell_at(f.hook.x,f.hook.z))
## Wound in and lying at the bank: on its side while it rests, up and thrashing
## when it kicks, hanging from the rod as that lifts it, or in the net.
## How near the netted fish is carried before it is looked at.
const TAKEN:=Vector3(-.10,-.20,-.80)
var _kicked:=false
var _across:=0.0
var _carried:=Vector3.ZERO
func _beside_bank(dt:float)->void:
	var f=game.f
	if _tug_surface!=null: _tug_surface.clear()
	var swell:float=game.w.swell_at(f.bob.x,f.bob.z)
	var low:Vector3=f.bob+Vector3.UP*(swell-.045)
	if f.kicking!=_kicked:
		_kicked=f.kicking
		if _kicked: ripple(Vector3(low.x,0,low.z))
	elif f.kicking and randf()<dt*5.0: spray(Vector3(low.x,swell,low.z),8,.45)
	var eye:Camera3D=game.p.eye
	var held:=eye.to_global(TAKEN)
	var to_rod:Vector3=((game.gear.tip.global_position-low)*Vector3(1,0,1)).normalized()
	_nose=_nose.lerp(to_rod,1.0-exp(-dt*(1.2 if f.kicking else 3.0))).normalized()
	_pose=move_toward(_pose,.15 if f.kicking else 1.15,dt*(6.0 if f.kicking else 1.6))
	specimen.motion(17.0 if f.kicking else 3.2,.16)
	specimen.feel(&'held' if f.raised>.3 or f.netted>=0.0 else &'fight')
	var t:float=f.timer
	# Spent, it lies across the line, its side showing.
	_across=move_toward(_across,0.0 if f.kicking else .95,dt*(4.0 if f.kicking else 1.1))
	var turn:=Vector3(_pose,atan2(-_nose.z,_nose.x)+_across+(.35*sin(t*15.0) if f.kicking else .05*sin(t*1.7)),0)
	var at:=low
	if f.raised>0.0 or f.reached>=0.0:
		# Out of the water nose first, on the line from the rod tip.
		var up:=smoothstep(0.0,1.0,f.raised)
		var under:Vector3=game.gear.tip.global_position+Vector3.DOWN*(.42+real_size*.5)
		var hung:=under.lerp(held,smoothstep(.35,1.0,f.raised))
		at=low.lerp(hung,up)
		at.y=maxf(at.y,lerpf(low.y,hung.y,up))
		# Hung nose up it turns on the line, its flank to the angler.
		var hangs:=Vector3(.12*sin(t*9.0),lerp_angle(turn.y,game.p.rotation.y+.35*sin(t*2.3),smoothstep(0.0,.4,f.raised)),1.35+.10*sin(t*11.0))
		turn=turn.lerp(hangs,smoothstep(0.0,.45,f.raised))
		turn.y=hangs.y
		if f.raised>.1 and f.raised<.5 and randf()<dt*7.0: spray(at+Vector3.DOWN*real_size*.4,3,.22,false)
	net.visible=f.net_in>=0.0 or f.netted>=0.0
	if net.visible:
		# Only the net and its pole: they come in from below the view.
		var hand:=eye.to_global(Vector3(-.42,-.80,-.22))
		var away_:=eye.to_global(Vector3(-.75,-1.05,-.55))
		var under_it:=low+Vector3.DOWN*.16
		var hoop:Vector3
		if f.netted>=0.0:
			var up:=smoothstep(0.0,1.0,f.netted/f.NET_UP_S)
			# Up out of the water first, and then in.
			hoop=under_it.lerp(eye.to_global(Vector3(-.10,-.24,-1.18)),smoothstep(.18,1.0,up))+Vector3.UP*.42*sin(PI*up)
			# It slides head first to the foot of the bag; a long one's tail
			# stands out over the rim. Its flank is to the angler.
			var sunk:=smoothstep(.05,.45,up)
			var long:=clampf((real_size-.30)/.35,0.0,1.0)
			turn=Vector3(.30+.10*sin(t*8.0)*(1.0-up),game.p.rotation.y+.12,-lerpf(.18,.62,long)*sunk+.06*sin(t*6.0))
			at=hoop+Vector3.DOWN*lerpf(-.10,Net.DEEP*lerpf(.66,.36,long),sunk)
			if up<.5 and randf()<dt*9.0: spray(hoop+Vector3.DOWN*.2,4,.25,false)
		else: hoop=away_.lerp(under_it,smoothstep(0.0,.75,f.net_in/f.NET_S))
		var back:=(hand-hoop).normalized()
		var right:=Vector3.UP.cross(back).normalized()
		# Flat enough to scoop, tipped back as it carries the weight.
		Net.reach(net,hand.distance_to(hoop))
		net.global_transform=Transform3D(Basis(right,back.cross(right),back),hoop)
		game.gear.reach(at,0.0)
	elif f.reached>=0.0:
		# Round the body, just behind the gills.
		game.gear.reach(at+Basis.from_euler(turn)*Vector3(real_size*.10,0,0),smoothstep(0.0,.7,f.reached/f.HAND_S),Vector3.UP,real_size*.075)
	else: game.gear.reach(at,0.0)
	specimen.position=at
	specimen.rotation=turn
	_carried=at
	_hang()
## The fish is in the hand or in the net: it is brought before the eyes at once.
const SHOW_S:=.38
var _from:=Transform3D.IDENTITY
func lift():
	if _tug_surface!=null: _tug_surface.clear()
	if not specimen:
		create_fish()
		specimen.position=game.p.eye.to_global(TAKEN)
	specimen.feel(&'held')
	specimen.motion(4,.038)
	elapsed=0
	netted=game.f.needs_net()
	zoom=1
	angle=Vector2.ZERO
	game.p.eye.rotation.x=clampf(game.p.eye.rotation.x,-.28,.15)
	game.p.eye.fov=68
	net.hide()
	game.gear.reach(Vector3.ZERO,0.0)
	game.gear.bob.hide()
	game.gear.line.hide()
	game.gear.rod.hide()
	specimen.reparent(game.p.eye)
	_from=specimen.transform
func settle():
	_stand_out(true)
	game.present()
	inspect()
func _shown_size()->float:
	var aspect=get_viewport().get_visible_rect().size.aspect()
	return minf(1.36,aspect*.78)*zoom*(.71+real_size*.4)
func inspect():
	specimen.position=Vector3(0,.04,-.95)
	specimen.rotation=Vector3(angle.y,angle.x,.02*sin(elapsed*3))
	specimen.scale=Vector3.ONE*_shown_size()
	# Always just behind it, however large it is drawn.
	if _veil!=null: _veil.position.z=-1.5*maxf(1.0,zoom)
func _process(dt):
	elapsed+=dt
	for drop in drops:
		if drop[2]<=0: continue
		drop[2]-=dt
		drop[1].y-=dt*7
		drop[0].position+=drop[1]*dt
		if drop[2]<=0 or drop[0].position.y<0: drop[0].hide()
	if game.screen=='lift':
		var v=smoothstep(0,SHOW_S,elapsed)
		specimen.position=_from.origin.lerp(Vector3(0,.04,-.95),v)
		var was:=_from.basis.get_rotation_quaternion() if absf(_from.basis.determinant())>1e-9 else Quaternion.IDENTITY
		specimen.basis=Basis(was.slerp(Quaternion.IDENTITY,v)).scaled(Vector3.ONE*maxf(.01,lerpf(real_size,_shown_size(),v)))
		if elapsed>=SHOW_S: settle()
	elif game.screen=='result': inspect()
	elif game.screen=='release':
		var v=minf(1,elapsed/1.05)
		specimen.position=origin.lerp(destination,v)+Vector3.UP*sin(v*PI)*.33
		specimen.rotation.y=game.p.rotation.y+1.55*v
		if v>=1:
			ripple(destination)
			clear_fish()
			game.menu('play')
func release_fish():
	_stand_out(false)
	specimen.reparent(self)
	specimen.motion(11,.16)
	specimen.feel(&'calm')
	specimen.scale=Vector3.ONE*real_size
	origin=specimen.position
	destination=game.f.target.lerp(game.p.position,.65)
	destination.y=0
	elapsed=0
