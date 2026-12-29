extends Node3D
## Plain drops pooled for spray() off the photoreal tier.
const DROPS:=42
const TugSurfaceCue:=preload("res://scripts/fishing/TugSurfaceCue.gd")
const Net:=preload('res://assets/LandingNet.gd')
var game
var specimen
var net: Node3D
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
## The others that came up on the same line (Angling.strung), above it.
var more: Array[Node3D]=[]
## The room between two hooks of the branched rig (m), how large each fish
## is shown when there are one, two or three of them to look at, and how far
## the string is raised above the grade tiles.
const APART:=.15
const SHOWN:=[1.0,.80,.66]
const STACK:=.30
const LIFT:=.05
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
	_was=f._tug_legacy_bob if f.tug!=null and f._tug_legacy_bob.is_finite() else f.bob
	_seen_at=Vector3.INF
	_tug_rendered=false
	_tug_world_id=0
	_tug_visible_nose=Vector3.ZERO
	_nose=Vector3.ZERO
	_pose=0.0
	_leap_at=randf_range(2.5,6.0)
	_leap=-1.0
	for one in f.strung:
		var other=game.gear.fish(self,f.index,one.cm,one.seed)
		other.in_open_air()
		other.scale=Vector3.ONE*float(one.cm)*.01
		other.motion(9,.16)
		other.feel(&'fight')
		other.set_meta('long',float(one.cm)*.01)
		more.append(other)
## The rest of the string hangs on the line over the first, each by its lip and
## each beating in its own time.
func _hang_more(up:=0.0)->void:
	if more.is_empty(): return
	var way:Vector3=(game.gear.tip.global_position-game.f.hook).normalized()
	for k in more.size():
		var one:=more[k]
		var turn:Vector3=specimen.rotation+Vector3(.25*sin(elapsed*7.0+k*2.1),(.9+.5*k)*(-1.0 if k%2 else 1.0)+.2*sin(elapsed*3.1+k),0.0)
		one.rotation=turn
		var at:Vector3=game.f.hook+way*APART*(k+1)
		one.global_position=at-one.global_basis*Vector3(.47,0,0)
		one.motion(4.0 if up>.3 else 11.0,.16)
## Only this many are left on the card: those already put away go from view.
func show_left(count:int)->void:
	while more.size()+1>count and not more.is_empty():
		specimen.queue_free()
		specimen=more.pop_front()
		real_size=specimen.get_meta('long')
## A small fish may be put into the bait bucket even if the fish before it
## cannot fit. Remove that particular specimen, not a different one.
func remove_kept(index:int)->void:
	if index==0:
		if not more.is_empty(): show_left(more.size())
	elif index<=more.size():
		more.pop_at(index-1).queue_free()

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
	_seen_at=Vector3.INF
	_tug_rendered=false
	_tug_world_id=0
	_tug_visible_nose=Vector3.ZERO
	_shut_in=0.0
	_over=false
	_round=[0]
	if _tug_surface!=null: _tug_surface.clear()
	if is_instance_valid(specimen): specimen.queue_free()
	specimen=null
	for one in more: one.queue_free()
	more.clear()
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
## Where the fish is seen, kept round what stands in the water: the fight itself
## knows only how far off it is and which way (TugFight).
var _seen_at:=Vector3.INF
## Only the optional tug visual: both the displayed center and true lip
## must stay in water even if a previous stone-avoidance step was used.
var _tug_rendered:=false
var _tug_world_id:=0
var _tug_last_transform:=Transform3D.IDENTITY
var _tug_visible_nose:=Vector3.ZERO
var _meant:=Vector3.ZERO
var _round:=[0]
var _shut_in:=0.0
var _over:=false
func _kept_out(point:Vector3,dt:float)->Vector3:
	var stones=game.w.get('blocks')
	if stones==null: return point
	const FLAT:=Vector3(1,0,1)
	if _seen_at==Vector3.INF:
		_seen_at=point+stones.aside(point,game.p.position,Vector3.ZERO)
		_meant=point
	var gap:Vector3=(point-_seen_at)*FLAT
	# It keeps up with where it should be, and swims after that when it was held up.
	var step:float=((point-_meant)*FLAT).length()+dt*minf(3.5,1.0+3.0*gap.length())
	_meant=point
	# Shut in by rocks, it is hauled over them.
	_shut_in=_shut_in+dt if gap.length()>1.2 else maxf(0.0,_shut_in-dt)
	if _shut_in>2.0: _over=true
	var over:=_over
	var to:Vector3=stones.along(_seen_at,_seen_at+gap.limit_length(step),.12+real_size*.2,_round,stones.CLIMBS if over else stones.BLOCKED)
	var high:float=stones.crest(to,((to-_seen_at)*FLAT).normalized(),stones.CLIMBS if over else stones.BLOCKED)
	if not over: high=maxf(high,minf(stones.beneath(Vector3(to.x,point.y,to.z)),stones.BLOCKED-.001))
	if over and high<stones.BLOCKED:
		_over=false
		_shut_in=0.0
	var from:=_seen_at
	point.x=to.x
	point.z=to.z
	if over: point.y=maxf(point.y,high+real_size*.16)
	elif high<stones.BLOCKED: point.y=maxf(point.y,minf(high+real_size*.16,-.05))
	# An edge on the very way there: up or down first, and on with the next step.
	point=stones.clear_step(from,point)
	_seen_at=point
	return point
## Keep the existing body orientation and mouth attachment. If a large
## fish's mouth extends into an invalid point, move its body by the smallest
## checked fraction of that offset, or retain the last safe rendered pose.
## Neither this nor stone avoidance advances the fight or changes its line.
func _safe_tug_pose(f) -> bool:
	var visual=f._tug_visual
	var world=game.w
	var world_ok:bool=visual.usable_world(world)
	var world_id:int=world.get_instance_id() if world_ok else 0
	if world_id!=_tug_world_id:
		_tug_rendered=false
		_tug_visible_nose=Vector3.ZERO
		_tug_world_id=world_id
	if not world_ok: return true
	if not visual.has_surface: return false
	var center:Vector3=specimen.global_position
	var lip:Vector3=specimen.to_global(Vector3(.47,0,0))
	var safe:bool=visual.water_at(world,center) and visual.water_at(world,lip)
	if not safe and visual.water_at(world,center):
		var shift:Vector3=(center-lip)*Vector3(1,0,1)
		for i in 4:
			var delta:=shift*(float(i+1)*.25)
			if visual.water_at(world,center+delta) and visual.water_at(world,lip+delta):
				specimen.global_position=center+delta
				safe=true
				break
	if _tug_rendered:
		var previous_center:=_tug_last_transform.origin
		var previous_lip:=_tug_last_transform*Vector3(.47,0,0)
		if visual.water_at(world,previous_center) and visual.water_at(world,previous_lip):
			if safe:
				# The model correction may be wider than the projected
				# step, especially for a trophy mouth beside an obstacle.
				var step:Vector3=(specimen.global_position-previous_center)*Vector3(1,0,1)
				if step.length()>visual.MAX_VISUAL_STEP:
					var limited:=step.limit_length(visual.MAX_VISUAL_STEP)
					specimen.global_position-=step-limited
				var now_center:Vector3=specimen.global_position
				var now_lip:Vector3=specimen.to_global(Vector3(.47,0,0))
				safe=visual.water_at(world,now_center) and visual.water_at(world,now_lip) \
					and visual._step_safe(world,Vector3(previous_center.x,0,previous_center.z),Vector3(now_center.x,0,now_center.z)) \
					and visual._step_safe(world,Vector3(previous_lip.x,0,previous_lip.z),Vector3(now_lip.x,0,now_lip.z))
			if not safe:
				specimen.global_transform=_tug_last_transform
				safe=true
	if not safe: return false
	_tug_rendered=true
	_tug_last_transform=specimen.global_transform
	var displayed:Vector3=specimen.global_position
	# All visual consumers use the accepted center, and the hanging line
	# still attaches at the real model lip (_hang).
	f.bob.x=displayed.x
	f.bob.z=displayed.z
	# Keep _seen_at/_was/_nose as the original canonical pose history.
	# The renderer alone follows this accepted safe center.
	visual.accept_displayed(world,displayed)
	return true

func follow(dt:float):
	var f=game.f
	if f.phase not in ['fight','land']:
		if specimen!=null: clear_fish()
		return
	if not specimen: create_fish()
	if f.phase=='land':
		if f.tug!=null: specimen.show()
		_beside_bank(dt)
		return
	var live_tug:bool=f.tug!=null and f.tug.result!='landed'
	var projected:Vector3=f.bob
	var point:Vector3=f._tug_legacy_bob if f.tug!=null and f._tug_legacy_bob.is_finite() else f.bob
	if f.tug!=null: point.y=-f.tug.fz
	else:
		var far_ratio=clampf(f.state.distance/f.initial,0,1)
		point.y=-.065-far_ratio*.34-f._sunk*.73
	# Advance the original stone-clearance and body-pose history ONCE.
	# A terminal bank retry uses that original lip, not a rendered pose
	# altered by the long-run projection or a prior last-water hold.
	var depth_y:=point.y
	point=_kept_out(point,dt)
	var jump:=_jump(dt)
	point.y+=jump
	if not live_tug:
		# The original Classic ordering is unchanged.
		var jumped:bool=(point.y>0)!=jumping
		if jumped:
			jumping=point.y>0
			if f.tug==null: ripple(Vector3(point.x,0,point.z))
		_swim(point,dt)
		if f.tug!=null:
			var visual=f._tug_visual
			var lip:Vector3=specimen.to_global(Vector3(.47,0,0))
			if visual.usable_world(game.w) and (not visual.water_at(game.w,specimen.global_position) or not visual.water_at(game.w,lip)):
				# Keep the exact old retry lip even when its visual is dry.
				_hang()
				specimen.hide()
				game.gear.line.hide()
				if _tug_surface!=null: _tug_surface.clear()
				return
			specimen.show()
			if jumped: ripple(Vector3(point.x,0,point.z))
	else:
		_swim(point,dt)
		var visual=f._tug_visual
		# Near the bank keep the old actual safe body and lip, including
		# its stone avoidance. Far out, only translate the rendered model
		# along the real bearing; leave the original pose state untouched.
		var old_lip:Vector3=specimen.to_global(Vector3(.47,0,0))
		if not visual.completed or not f._tug_near or not visual.water_at(game.w,point) or not visual.water_at(game.w,old_lip):
			var displaced:=Vector3(projected.x,depth_y+jump,projected.z)
			# Retain old vertical clearance near the same point; elsewhere
			# query vertical clearance at the new actual wet point rather
			# than reusing a distant obstacle height or a second path pass.
			if ((point-displaced)*Vector3(1,0,1)).length()<.25:
				displaced.y=point.y
			else:
				var stones=game.w.get('blocks')
				if stones!=null:
					var way:Vector3=((displaced-game.p.position)*Vector3(1,0,1)).normalized()
					var high:float=stones.crest(displaced,way)
					high=maxf(high,minf(stones.beneath(displaced),stones.BLOCKED-.001))
					if high<stones.BLOCKED:
						displaced.y=maxf(displaced.y,minf(high+real_size*.16,-.05)+jump)
			specimen.global_position=displaced
			# The old compressed center may have stopped moving although the
			# visibly projected fish is still running. Turn only the drawn
			# model from its live displacement; canonical _nose stays intact.
			if not f._tug_near and _tug_rendered:
				var went:=((displaced-_tug_last_transform.origin)*Vector3(1,0,1))
				if went.length()>dt*.12:
					var direction:=went.normalized()
					if _tug_visible_nose==Vector3.ZERO:_tug_visible_nose=_nose
					_tug_visible_nose=_tug_visible_nose.lerp(direction,1.0-exp(-dt*3.2)).normalized() if _tug_visible_nose.dot(direction)>-.98 else (_tug_visible_nose+_tug_visible_nose.cross(Vector3.UP)*.1).normalized()
					specimen.rotation.y=atan2(-_tug_visible_nose.z,_tug_visible_nose.x)
		if not _safe_tug_pose(f):
			specimen.hide()
			game.gear.bob.hide()
			game.gear.line.hide()
			if _tug_surface!=null: _tug_surface.clear()
			return
		specimen.show()
		_tug_visible_nose=specimen.global_basis.x.normalized()
		_tug_visible_nose.y=0.0
		_tug_visible_nose=_tug_visible_nose.normalized()
		point=specimen.global_position
		if (point.y>0)!=jumping:
			jumping=point.y>0
			ripple(Vector3(point.x,0,point.z))
	game.w.pass_water(&'fish',point,point.y,real_size*.28,dt)
	_stir(point,point.y,dt)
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
## A hooked fish near the top beats with its tail and rolls, and the water over
## it heaves: broader for a long fish, livelier for a fresh one, less the deeper.
var _stir_at:=.3
func _stir(at:Vector3,under:float,dt:float)->void:
	_stir_at-=dt
	if _stir_at>0.0 or under>.05: return
	_stir_at=randf_range(.35,.85)
	var near:=1.0-smoothstep(.08,.55,-under)
	if near<=.02: return
	var life:=clampf(float(game.f.state.get('stamina',60.0))/100.0,.5,1.0)
	var back:Vector3=specimen.global_basis.x.normalized()*real_size*-.35
	game.w.touch_water(at+Vector3(back.x,0,back.z),clampf(real_size*1.1,.12,.8)*life*near)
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
	_hang_more(f.raised if f.phase=='land' else 0.0)
## Wound in and lying at the bank: on its side while it rests, up and thrashing
## when it kicks, hanging from the rod as that lifts it, or in the net.
## How near the netted fish is carried before it is looked at.
const TAKEN:=Vector3(-.10,-.20,-.80)
var _kicked:=false
var _across:=0.0
var _carried:=Vector3.ZERO
## Beside the boat the water is right under the rail, and a fish as long as a
## man lying across it would be inside the hull. It is drawn along the rail
## instead, as far out as its body needs and the angler can see it over the
## side: metres out from its true place.
const OFF_MOST:=2.7
const CharterBoat:=preload('res://maps/photoreal/CharterBoat.gd')
var _off:=0.0
var _rail_out:=Vector3.ZERO
var _rail_yaw:=NAN
var _lies:=Vector2.ZERO
var _lies_wait:=0.0
var _unseen:=true
func _lies_off(low:Vector3,yaw:float)->float:
	var f=game.f
	var eye_y:float=game.p.eye.global_position.y
	var nose:Vector3=Basis(Vector3.UP,yaw)*Vector3.RIGHT*real_size
	var reach:float=((low-game.p.global_position)*Vector3(1,0,1)).dot(_rail_out)
	var off:=clampf(_over_side()+real_size*.12+.25-reach,0.0,OFF_MOST)
	while off<=OFF_MOST:
		var at:=low+_rail_out*off
		var clear:=true
		# Close enough together that no corner of the hull slips between.
		for i in 9:
			var point:=nose*(i-4)*.14
			if f._sea_hull_at(at+point,eye_y,game.w,game.p) or f._sea_hull_at(at+point-_rail_out*(real_size*.1+.06),eye_y,game.w,game.p):
				clear=false
				break
		if clear: return off
		off+=.14
	return OFF_MOST
## How far out the water comes into the angler's sight over the boat's side:
## the eye's line past the outer edge of the capping, carried down to the sea.
func _over_side()->float:
	var eye:Vector3=game.p.eye.global_position
	var turned:=Basis(Vector3.UP,-game.w.helm.yaw)
	var from:=turned*eye
	var way:=turned*_rail_out
	var edge:=INF
	if absf(way.x)>.001: edge=minf(edge,(CharterBoat.HALF-from.x*signf(way.x))/absf(way.x))
	if way.z>.001: edge=minf(edge,(CharterBoat.STERN-from.z)/way.z)
	var top:=CharterBoat.sheer(CharterBoat.along(from.z))
	if edge<=0.0 or not is_finite(edge) or eye.y<top+.2: return 0.0
	return edge*eye.y/(eye.y-top)
## Along the rail, the side or the stern, whichever lets it lie nearest; it
## keeps the way it has unless another is much nearer. (yaw, metres out)
func _lies_along(low:Vector3)->Vector2:
	var best:=Vector2(NAN,INF)
	var ways:Array[float]=[]
	if not is_nan(_rail_yaw): ways.append(_rail_yaw)
	var along:=_rail_out.cross(Vector3.UP)
	ways.append(atan2(-along.z,along.x))
	ways.append(game.w.helm.yaw)
	ways.append(game.w.helm.yaw+PI*.5)
	for yaw in ways:
		if (Basis(Vector3.UP,yaw)*Vector3.RIGHT).dot(_nose)<0.0 and yaw!=_rail_yaw: yaw+=PI
		var off:=_lies_off(low,yaw)
		if off<best.y-.25: best=Vector2(yaw,off)
	return best
func _beside_bank(dt:float)->void:
	var f=game.f
	if _tug_surface!=null: _tug_surface.clear()
	var at_sea:bool=game.map_id=='open_sea'
	if at_sea and f.net_in<0.0 and f.netted<0.0 and f.reached<0.0:
		var fish_at:Vector3=f.bank_at+f.bank_away*f.gap
		if f._sea_hull_at(fish_at,game.p.eye.global_position.y,game.w,game.p):
			# The dry terminal projection is under the deck until its
			# logical fish has swum to open water. No surface fish or wake.
			_unseen=true
			specimen.hide()
			net.hide()
			game.gear.bob.hide()
			game.gear.line.hide()
			game.gear._hide_leader()
			_kicked=f.kicking
			return
	var swell:float=game.w.swell_at(f.bob.x,f.bob.z)
	var low:Vector3=f.bob+Vector3.UP*(swell-.045)
	var rail_yaw:=NAN
	if at_sea:
		var out:Vector3=((f.bank_at-game.p.global_position)*Vector3(1,0,1)).normalized()
		if f.gap<.6 and out!=Vector3.ZERO:
			_rail_out=out
			_lies_wait-=dt
			if _lies_wait<=0.0 or _unseen:
				_lies_wait=.2
				_lies=_lies_along(low)
			# Out from under the hull it comes up where there is room for it.
			_off=_lies.y if _unseen else move_toward(_off,_lies.y,dt*1.5)
			_rail_yaw=_lies.x if _unseen or is_nan(_rail_yaw) else lerp_angle(_rail_yaw,_lies.x,1.0-exp(-dt*5.0))
			rail_yaw=_rail_yaw
		else:
			_off=move_toward(_off,0.0,dt*1.5)
			_rail_yaw=NAN
		low+=_rail_out*_off
		# It floats on the wave where it lies, not on the one at the rail.
		swell=game.w.swell_at(low.x,low.z)
		low.y=swell-.045
		_unseen=false
		specimen.show()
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
	if not is_nan(rail_yaw): turn.y=rail_yaw+(.12*sin(t*15.0) if f.kicking else .04*sin(t*1.7))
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
		if at_sea:
			# Aboard, the pole goes over the rail and not through the side.
			var level:=Basis(Vector3.UP,eye.global_rotation.y)
			hand=eye.global_position+level*Vector3(-.55,-.26,-.10)
			away_=eye.global_position+level*Vector3(-1.0,-.30,-.60)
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
	if at_sea and f.netted<0.0 and f.reached<0.0 and f.raised<.05:
		# The logical centre can be wet while the large animated body
		# still overlaps a rail. Do not let its lip or tail poke through.
		var eye_y:float=game.p.eye.global_position.y
		for point in [Vector3.ZERO,Vector3(.47,0,0),Vector3(-.47,0,0),Vector3(0,0,.19),Vector3(0,0,-.19)]:
			if f._sea_hull_at(specimen.to_global(point),eye_y,game.w,game.p):
				_unseen=true
				specimen.hide()
				game.gear.line.hide()
				game.gear._hide_leader()
				return
	game.w.pass_water(&'fish',at,at.y-swell,real_size*.28,dt)
	if f.raised<=.1: _stir(at,at.y-swell,dt)
	if net.visible: game.w.pass_water(&'net',net.global_position,net.global_position.y-swell,.26,dt)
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
	_off=0.0
	_rail_yaw=NAN
	_unseen=true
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
	for one in more:
		one.feel(&'held')
		one.motion(4,.038)
		one.reparent(game.p.eye)
		one.set_meta('from',one.transform)
## Where the k-th fish of the string is looked at, the longest at the bottom.
func _place_of(k:int)->Vector3:
	var lift:=LIFT if not more.is_empty() else 0.0
	return Vector3(0,.04+lift+STACK*SHOWN[more.size()]*(k-more.size()*.5),-.95)
func settle():
	_stand_out(true)
	game.present()
	inspect()
func _shown_size()->float:
	var aspect=get_viewport().get_visible_rect().size.aspect()
	return minf(1.36,aspect*.78)*zoom*(.71+real_size*.4)*SHOWN[more.size()]
func inspect():
	specimen.position=_place_of(0)
	specimen.rotation=Vector3(angle.y,angle.x,.02*sin(elapsed*3))
	specimen.scale=Vector3.ONE*_shown_size()
	for k in more.size():
		more[k].position=_place_of(k+1)
		more[k].rotation=Vector3(angle.y,angle.x,.02*sin(elapsed*3+1.7*(k+1)))
		more[k].scale=specimen.scale*(float(more[k].get_meta('long'))/real_size)
	# Always just behind it, however large it is drawn.
	if _veil!=null: _veil.position.z=-1.5*maxf(1.0,zoom)
## A fish on its way from the line to before the eyes, v of it done.
func _bring(one:Node3D,from:Transform3D,to:Vector3,long:float,shown:float,v:float)->void:
	one.position=from.origin.lerp(to,v)
	var was:=from.basis.get_rotation_quaternion() if absf(from.basis.determinant())>1e-9 else Quaternion.IDENTITY
	one.basis=Basis(was.slerp(Quaternion.IDENTITY,v)).scaled(Vector3.ONE*maxf(.01,lerpf(long,shown,v)))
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
		_bring(specimen,_from,_place_of(0),real_size,_shown_size(),v)
		for k in more.size():
			var long:float=more[k].get_meta('long')
			_bring(more[k],more[k].get_meta('from'),_place_of(k+1),long,_shown_size()*long/real_size,v)
		if elapsed>=SHOW_S: settle()
	elif game.screen=='result': inspect()
	elif game.screen=='release':
		var v=minf(1,elapsed/1.05)
		specimen.position=origin.lerp(destination,v)+Vector3.UP*sin(v*PI)*.33
		specimen.rotation.y=game.p.rotation.y+1.55*v
		for k in more.size():
			more[k].position=specimen.position+Vector3(.10*(k+1),.07*(k+1)*(1.0-v),-.06*(k+1))
			more[k].rotation.y=specimen.rotation.y+.35*(k+1)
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
	for one in more:
		one.reparent(self)
		one.motion(11,.16)
		one.feel(&'calm')
		one.scale=Vector3.ONE*float(one.get_meta('long'))
	origin=specimen.position
	destination=game.f.target.lerp(game.p.position,.65)
	destination.y=0
	elapsed=0
