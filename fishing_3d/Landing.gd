extends Node3D
## Plain drops pooled for spray() off the photoreal tier.
const DROPS:=42
const TugSurfaceCue:=preload("res://scripts/fishing/TugSurfaceCue.gd")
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
	add_child(net)
	var hoop=TorusMesh.new()
	hoop.inner_radius=.425
	hoop.outer_radius=.446
	hoop.ring_segments=8
	var rim=lake.w.draw_mesh(net,hoop,Vector3.ZERO,lake.w.material('c6a671'))
	rim.layers=2
	var shaft=CylinderMesh.new()
	shaft.top_radius=.016
	shaft.bottom_radius=.021
	shaft.height=1.35
	var handle=lake.w.draw_mesh(net,shaft,Vector3(0,.03,1.1),lake.w.material('353a39'))
	handle.rotation.x=PI/2-.05
	handle.layers=2
	var bag=ImmediateMesh.new()
	bag.surface_begin(Mesh.PRIMITIVE_LINES)
	for sign_dir in [-1,1]:
		for i in 40:
			for j in 11:
				for k in [j,j+1]:
					var a=TAU*(i+sign_dir*k*.5)/40
					var radius=.43*sqrt(1-k/11.)
					bag.surface_add_vertex(Vector3(cos(a)*radius,-k*.028,sin(a)*radius))
	bag.surface_end()
	var cord=StandardMaterial3D.new()
	cord.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	cord.albedo_color=Color('233839')
	lake.w.draw_mesh(net,bag,Vector3.ZERO,cord).layers=2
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
	specimen.motion(14,.16)
	specimen.feel(&'fight')
	jumping=false
## While a catch is looked at the water behind it goes dark and out of focus.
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
		dark.albedo_color=Color(.025,.034,.038,.90)
		dark.render_priority=60
		_veil.material_override=dark
		_veil.layers=2
		_veil.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		game.p.eye.add_child(_veil)
	_veil.visible=on
	if on:
		var lens:=CameraAttributesPractical.new()
		lens.dof_blur_far_enabled=true
		lens.dof_blur_far_distance=1.7
		lens.dof_blur_far_transition=.8
		lens.dof_blur_amount=.12
		game.p.eye.attributes=lens
	else: game.p.eye.attributes=null
func clear_fish():
	_stand_out(false)
	if _tug_surface!=null: _tug_surface.clear()
	if is_instance_valid(specimen): specimen.queue_free()
	specimen=null
	net.hide()
	game.gear.line.hide()
	game.gear.bob.hide()
func follow(dt:float):
	var f=game.f
	if f.phase!='fight':
		if specimen!=null: clear_fish()
		return
	if not specimen: create_fish()
	var a=f.timer
	var far_ratio=clampf(f.state.distance/f.initial,0,1)
	var point=f.bob
	var leap=0.
	if f.catalog[f.index].get("leaps",false): leap=maxf(0,sin((a-.32)*3.4))*maxf(0,cos((a-.82)*1.7))
	var facing:float=f.cast_yaw+.6*sin(a*3)
	if f.tug!=null:
		# Body and lip follow the same tug that steers/pulls the line (+X is the fish nose).
		facing=f.cast_yaw+PI*.5-f.tug.heading
		point.y=-f.tug.fz+leap*.94+.025*sin(a*9)
	else:
		point.y=-.065-far_ratio*.34-f.tech.dive*.73+leap*.94+.052*sin(a*9)
	if (point.y>0)!=jumping:
		jumping=point.y>0
		ripple(Vector3(point.x,0,point.z))
	specimen.position=point
	specimen.rotation=Vector3(.15*sin(a*6),facing,leap*cos((a-.32)*3.4)+.1*sin(a*4))
	game.gear.bob.hide()
	f.hook=specimen.to_global(Vector3(.47,0,0))
	f.span_m=game.gear.tip.global_position.distance_to(f.hook)
	game.gear.connect_hanging_line(f.hook,game.w.swell_at(f.hook.x,f.hook.z))
	if f.tug!=null:
		if _tug_surface==null:
			_tug_surface=TugSurfaceCue.new()
			add_child(_tug_surface)
		var away:=Vector3(-sin(f.cast_yaw),0,-cos(f.cast_yaw))
		var real_at:Vector3=away*f.tug.fy+away.cross(Vector3.UP)*f.tug.fx
		_tug_surface.step(dt,f.tug.mode,f.tug.fz,f.tug.reach(),real_at,f.hook,game.w)
	elif _tug_surface!=null:
		_tug_surface.clear()
func lift():
	if _tug_surface!=null: _tug_surface.clear()
	if not specimen: create_fish();specimen.position=game.f.bob
	specimen.feel(&'held')
	elapsed=0
	origin=specimen.global_position
	netted=real_size>=.45
	zoom=1
	angle=Vector2.ZERO
	game.p.eye.rotation.x=clampf(game.p.eye.rotation.x,-.28,.15)
	game.p.eye.fov=68
	destination=game.p.eye.to_global(Vector3(-.08,0,-1.06))
	net.visible=netted
	game.gear.bob.hide()
	game.gear.rod.show()
	ripple(Vector3(origin.x,0,origin.z))
func settle():
	net.hide()
	game.gear.line.hide()
	game.gear.rod.hide()
	specimen.reparent(game.p.eye)
	specimen.motion(4,.038)
	_stand_out(true)
	game.present()
	inspect()
func inspect():
	specimen.position=Vector3(0,.04,-.95)
	specimen.rotation=Vector3(angle.y,angle.x,.02*sin(elapsed*3))
	var aspect=get_viewport().get_visible_rect().size.aspect()
	specimen.scale=Vector3.ONE*minf(1.36,aspect*.78)*zoom*(.71+real_size*.4)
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
		var v=smoothstep(0,1.35,elapsed)
		specimen.position=origin.lerp(destination,v)+Vector3.UP*.16*sin(PI*v)
		specimen.rotation=Vector3(.22*sin(13*elapsed),game.p.rotation.y+.19*sin(elapsed*8),(.12 if netted else 1.36)*v+.14*sin(elapsed*11))
		net.position=specimen.position+Vector3.UP*(-.28+.34*v)
		net.rotation=Vector3(.31*v,game.p.rotation.y-.34,0)
		game.gear.connect_line(specimen.to_global(Vector3(.47,0,0)))
		if elapsed<1.55 and randf()<dt*9: spray(specimen.position,5,.4,false)
		if elapsed>=2.05: settle()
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
