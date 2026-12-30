extends 'res://maps/MapBase.gd'
## 아마존 흑수강: a blackwater river in the Amazon, in the manner of the Rio
## Negro above Manaus. Tea-dark water mirrors the forest wall and the towering
## afternoon clouds; white sand shows at the banks; trees stand drowned in the
## shallows. The angler fishes from a floating dock below a ribeirinho stilt
## house. A riverboat lies moored downstream, a canoe works along the far
## bank, macaws cross the river, and now and then a pink river dolphin rolls.

const DOCK_Y:=.35
const DOCK_Z:=15.0
const HOUSE_Z:=33.0
const KAPOK:=Vector3(-24,0,44)
const FLOOR_Y:=2.7
const ISLAND:=Vector3(64,0,-46)
const IgapoTrees := preload('res://maps/photoreal/IgapoTrees.gd')
const AmazonGround := preload('res://maps/photoreal/AmazonGround.gd')
const AmazonRidges := preload('res://maps/photoreal/AmazonRidges.gd')
const AmazonLife := preload('res://maps/photoreal/AmazonLife.gd')
const AmazonProps := preload('res://maps/photoreal/AmazonProps.gd')
const AmazonBoto := preload('res://maps/photoreal/AmazonBoto.gd')
var _riverfront := AmazonProps.new()
var _habitat: AmazonLife
## Photoreal tier: 2K scans for the dock's, house's and riverboat's repeated
## flat wood and paint colours (merged into look.paint in _ready; the web tier
## and any key the look already names are untouched).
const PAINTS={
	'855841':{'scan':'weathered_brown_planks','scale':.45,'tint':.32,'rough':.87},
	'704d3b':{'scan':'weathered_brown_planks','scale':.45,'tint':.28,'rough':.86},
	'80543b':{'scan':'weathered_brown_planks','scale':.45,'tint':.3,'rough':.86},
	'432e27':{'scan':'old_wood_floor','scale':.5,'tint':.22,'rough':.9},
	'51362a':{'scan':'old_wood_floor','scale':.5,'tint':.26,'rough':.9},
	'4c3528':{'scan':'old_wood_floor','scale':.5,'tint':.24,'rough':.9},
	'2b2017':{'scan':'old_wood_floor','scale':.8,'detail_only':true,'rough':.85},
	'f0e8d4':{'scan':'wood_peeling_paint_weathered','scale':.7,'detail_only':true,'rough':.72},
	'd9a441':{'scan':'wood_peeling_paint_weathered','scale':.55,'tint':.6,'rough':.72},
	'b8453a':{'scan':'wood_peeling_paint_weathered','scale':.55,'tint':.55,'rough':.72},
	'f2f0ea':{'scan':'wood_peeling_paint_weathered','scale':.8,'detail_only':true,'rough':.55},
	'2d5fa8':{'scan':'wood_peeling_paint_weathered','scale':.9,'tint':.5,'rough':.55},
	'8c8a83':{'scan':'old_wood_floor','scale':.7,'detail_only':true,'rough':.8},
}

func _init():
	super()
	walk_radius=115.0

## The near (south) bank and the far bank, as z along the river.
func zb(x:float)->float:
	return 22.0+3.0*sin(x*.05)+2.0*sin(x*.13+1.0)
func zf(x:float)->float:
	return -82.0+5.0*sin(x*.03+.4)+3.0*sin(x*.11)
func _island(x,z)->float:
	return 13.0-Vector2((x-ISLAND.x)/1.6,z-ISLAND.z).length()
func on_dock(x,z)->bool:
	return (absf(x)<3.6 and absf(z-DOCK_Z)<4.6) or (absf(x)<.9 and z>DOCK_Z and z<HOUSE_Z-2)
func shore(x,z):
	if on_dock(x,z): return 1.0
	var isl=_island(x,z)
	if isl>0: return isl
	var b=z-zb(x)
	var f=zf(x)-z
	if b>0: return b
	if f>0: return f
	return maxf(maxf(b,f),isl)
func height(x,z):
	var s=shore(x,z) if not on_dock(x,z) else z-zb(x)
	if s<0:
		var depth=.3+minf(-s,30)*.22
		return -minf(depth,6.5)+noise.get_noise_2d(x*.25,z*.25)*.25
	var h=minf(s,5)*.1+maxf(0,s-5)*.2+maxf(0,s-25)*.1
	return h+smoothstep(4,14,s)*noise.get_noise_2d(x*.6,z*.6)*.7
func ground_color(x,z)->Color:
	# Alpha 0: the white sand of the banks and the river bed; 1: forest floor.
	var s=shore(x,z) if not on_dock(x,z) else z-zb(x)
	var n=noise.get_noise_2d(x*2,z*2)
	if s<0:
		var bed=Color('cfc2a4').lerp(Color('5c4a35'),clampf(-s/6,0,1))
		return Color(bed.r,bed.g,bed.b,0)
	var sand=Color('f1ead8').lerp(Color('e6dcc4'),.5+n*.5)
	var floor_c=Color('8a7d60').lerp(Color('6f6a49'),.5+n*.5)
	var w=smoothstep(3,7,s)
	var c=sand.lerp(floor_c,w)
	if scanned and s>0:
		# Photoreal tier, Swash's waterline order: dry white sand, then a damp
		# darker band (about 0.72 the linear luminance) just above the water,
		# drying off across the first couple of metres of beach.
		var wet=1.0-smoothstep(.15,2.2,s+noise.get_noise_2d(x*2.1,z*2.1)*.35)
		c=c.lerp(c*Color(.86,.85,.82),wet)
	return Color(c.r,c.g,c.b,w)
func spawn()->Dictionary:
	return {'position':Vector3(.6,DOCK_Y+.62,12.6),'yaw':.06,'pitch':-.08}
func reset_point()->Dictionary:
	return spawn()
func cast_blocked(target:Vector3)->bool:
	if on_dock(target.x,target.z) or absf(target.x-5.4)<1.2 and absf(target.z-DOCK_Z)<3.4: return true
	if Vector2(target.x+46,target.z-4).length()<14: return true
	for t in _trunks:
		if Vector2(target.x-t.x,target.z-t.z).length()<t.y+.6: return true
	return false
## World-space map data for the shared fishing rules, not a new rule engine.
## Trunk circles reuse the exact cast blockers; the canoe remains scenery,
## not a walkable deck or a working boat interaction.
func fishing_features()->Dictionary:
	var cover:Array[Dictionary]=[]
	for t in _trunks:
		cover.append({'center':Vector3(t.x,0,t.z),'trunk_radius':t.y,'cast_clearance':t.y+.6,'bed_depth':maxf(0.,-height(t.x,t.z))})
	var lanes:Array[Dictionary]=[]
	for pair in [[Vector3(27,0,25.06799),Vector3(30.665,0,14.807)],[Vector3(-33,0,21.70513),Vector3(-28.558,0,6.113)]]:
		var stance:Vector3=pair[0]
		stance.y=drawn_height(stance.x,stance.z)
		var target:Vector3=pair[1]
		lanes.append({'stance':stance,'target':target,'depth':maxf(0.,-height(target.x,target.z)),'cast_blocked':cast_blocked(target)})
	return {'kind':'igapo_cover','cover':cover,'casting_lanes':lanes,
		'leader_prep':Vector3(.96,DOCK_Y,13.07),
		'tackle_box':Vector3(1.2,DOCK_Y,DOCK_Z-2.6),
		'leader_stance':Vector3(.6,DOCK_Y,12.6),
		'canoe_approach':Vector3(2.7,DOCK_Y,13.2),
		'canoe_mooring':Vector3(5.4,0,DOCK_Z),
		'house_veranda':Vector3(.05,FLOOR_Y,32.4),
		'transport_mooring':Vector3(-46,0,4)}
func ambience()->Dictionary:
	return AmazonLife.beds()
func hear(period:String,weather_id:String,rod_tip:=Vector3.INF)->void:
	super.hear(period,weather_id,rod_tip)
	if is_instance_valid(_habitat): _habitat.hear(period,weather_id)
func heard(period:String,weather_id:String)->PackedStringArray:
	return AmazonLife.heard_here(period,weather_id)
func set_audible(on:bool):
	super.set_audible(on)
	if is_instance_valid(_habitat): _habitat.power(on)
func _photoreal_air(env:Environment,o:Dictionary):
	super._photoreal_air(env,o)
	AmazonRidges.sky(self,env,o)
	AmazonRidges.water_finish(water)
func reflect_lake(cam):
	if scanned: AmazonRidges.reflect(self,cam)
	else: super.reflect_lake(cam)

## The visible cue while a hooked fish dives into the trees: the nearest
## drowned trunk shakes in place and the water moves against it. No model,
## collision or saved value changes; strength 0 restores the trunk exactly.
func cover_cue(at:Vector3, strength:float, dt:float)->void:
	if _trunks.is_empty() or _trunk_nodes.is_empty():
		return
	if strength<=0.0:
		_rest_cover_tree()
		_cover_ripple_wait=0.0
		return
	var idx:=0
	var best:=INF
	for i in _trunks.size():
		var t:=_trunks[i]
		var d:=Vector2(at.x-t.x,at.z-t.z).length()
		if d<best:
			best=d
			idx=i
	if idx!=_cover_sway_at:
		_rest_cover_tree()
		_cover_sway_at=idx
	var k:=clampf(strength,0.0,1.0)
	if _cover_sway_at>=0 and _cover_sway_at<_trunk_nodes.size():
		var node:Node3D=_trunk_nodes[_cover_sway_at]
		var base:Vector3=_trunk_rot[_cover_sway_at]
		if is_instance_valid(node):
			var t:=_clock
			node.rotation=Vector3(base.x+sin(t*6.3)*.030*k,base.y,base.z+sin(t*8.7+1.1)*.065*k)
	# Water sheeting against the trunk and the fish: touch rings where the
	# two meet, but not every frame. The push is broad enough to read at
	# casting distance in the ordinary first-person view.
	_cover_ripple_wait-=dt
	if _cover_ripple_wait<=0.0:
		_cover_ripple_wait=.35
		var p:=Vector3(at.x,0.0,at.z)
		if _cover_sway_at>=0 and _cover_sway_at<_trunks.size():
			var tree:=_trunks[_cover_sway_at]
			p=Vector3(tree.x,0.0,tree.z).lerp(p,.45)
		touch_water(p,.55*k)
		_ring_at(p,1.05+.35*k)

func _rest_cover_tree()->void:
	if _cover_sway_at<0 or _cover_sway_at>=_trunk_nodes.size(): return
	var node:Node3D=_trunk_nodes[_cover_sway_at]
	if is_instance_valid(node) and _cover_sway_at<_trunk_rot.size():
		node.rotation=_trunk_rot[_cover_sway_at]
	_cover_sway_at=-1
## This place's teeth-and-wire rule is on; every other map leaves it off.
func teeth_enabled()->bool:
	return true

## Horizontal distance to the nearest drowned trunk's axis, for the locked
## forest window (amazon_blackwater.md 4.4). The trunks stay where forest()
## built them; this only reads the same _trunks list cast_blocked uses.
func cover_near(at:Vector3)->float:
	var best:=INF
	for t in _trunks:
		best=minf(best,Vector2(at.x-t.x,at.z-t.z).length())
	return best

func cover_point(at:Vector3)->Vector3:
	var best:=INF
	var out:=Vector3.INF
	for t in _trunks:
		var d:=Vector2(at.x-t.x,at.z-t.z).length()
		if d<best:
			best=d
			out=Vector3(t.x,0.0,t.z)
	return out

## Horizontal unit direction from the cast to its nearest trunk; zero when
## no trunk is near or the cast is on one.
func cover_dir(at:Vector3)->Vector3:
	var p:=cover_point(at)
	if p==Vector3.INF: return Vector3.ZERO
	var d:=Vector3(p.x-at.x,0.0,p.z-at.z)
	return d.normalized() if d.length()>0.001 else Vector3.ZERO

var _trunks:PackedVector3Array=PackedVector3Array()
## The visual trunk nodes, one per _trunks row (same order). Only the sway
## cue turns them; collision, cast_blocked and the baked parts stay untouched.
var _trunk_nodes:Array=[]
var _trunk_rot:Array=[]
var _cover_sway_at:=-1
var _cover_ripple_wait:=0.0

func build():
	Props.bind_place(self,PAINTS)
	_seed_construction(6015)
	set_wind(Vector2(-1,.2),.22)
	terrain()
	weather({
		'horizon':Vector3(.86,.89,.87),'zenith':Vector3(.27,.48,.78),
		'cloud_light':Vector3(1,1,.98),'cloud_dark':Vector3(.66,.7,.76),'cover':Vector2(.46,.74),
		'ambient':Color('c9d3c2'),'ambient_energy':.62 if scanned else .8,
		'fog':.0042,'fog_sky':.35,'fog_color':Color('c1cabd'),'sun_scatter':.12,
		'sun_angle':AmazonRidges.day_angle() if scanned else Vector3(-46,148,0),'sun_color':Color('fff0d6'),'sun_energy':1.95 if scanned else 1.25,
		'deep':Vector3(.022,.011,.005),'shallow':Vector3(.09,.05,.02),
		'reflect_far':Vector3(.97,.96,.92),'reflect_near':Vector3(.8,.78,.72),
		'murk':.2,'clarity':.28,'flow':Vector2(-.05,0),'water_size':560.0,
		'tonemap':Environment.TONE_MAPPER_FILMIC,'exposure':1.04,'white':6.0,'bloom':.2,
	})
	dock()
	palafita()
	riverboat()
	forest()
	# The forest goes on past the far bank: a low, even canopy line.
	if scanned: AmazonRidges.build(self)
	else:
		ridges(Vector3(0,0,-20),236,-PI*.62,PI*.62,15,'3e5a33',.18,160,2.0)
		ridges(Vector3(0,0,-20),300,-PI*.5,PI*.5,22,'48603f',.2,160,8.0)
	life()
	# Photoreal tier: the nature kit along both banks (maps/photoreal/
	# amazon_blackwater.json "kit"); nothing on the web.
	waterside_kit()
	Props.release()

## The ground (the river's banks, bed and sand), apart from the rest so the
## kit sheet (tools/scenery/place_kit_preview.gd) can build it alone.
func terrain():
	noise.seed=811
	noise.frequency=.05
	var land:MeshInstance3D=ground(230,1.15,preload('res://assets/materials/brown_mud_leaves_01_diff.webp'),preload('res://assets/materials/brown_mud_leaves_01_nor.webp'),.22,.6,
		[preload('res://assets/materials/bicolour_gravel_diff.webp'),preload('res://assets/materials/bicolour_gravel_nor.webp'),.55,1.75])
	if scanned: AmazonGround.lay(self,land)

## The nature kit on the two banks, held to low clumps (Dots' bar for this
## place): one or two in the first half of every 10 m of bank, so each 10 m
## keeps 5 m of open white sand along the water, and none within 8 m either
## side of the dock on the near bank and only one in the 10 m past that, so
## the dock, the canoe and the water's reflection stay in sight. Cover gathers
## round those clumps, out from the near (south) or the far bank by the
## distance its row wants; deadwood lies anywhere on the forest's foot.
func kit_spot(rng:RandomNumberGenerator,band:String,d_from:float,d_to:float)->Vector2:
	var d:=rng.randf_range(d_from,d_to)
	var x:float
	var near:bool
	if band=='cover' and not _clumps().is_empty():
		var c:Vector3=_kit_clumps[rng.randi()%_kit_clumps.size()]
		x=c.x+rng.randf_range(-c.z,c.z)
		near=c.y>0.0
	else:
		x=rng.randf_range(-110.0,110.0)
		near=rng.randf()<.6
	return Vector2(x,zb(x)+d) if near else Vector2(x,zf(x)-d)
## The kit's clumps: x along the river, 1 on the near bank or -1 on the far,
## and half their width. Seeded from the kit's own seed, so the kit sheet and
## the game lay the same ones.
var _kit_clumps:=PackedVector3Array()
func _clumps()->PackedVector3Array:
	if not _kit_clumps.is_empty() or not look.get('kit') is Dictionary: return _kit_clumps
	var r=RandomNumberGenerator.new()
	r.seed=int(look.kit.get('seed',1))+1
	for side in [1.0,-1.0]:
		for i in 22:
			var x0:=-110.0+i*10.0
			var flank:bool=side>0.0 and x0<18.0 and x0+10.0>-18.0
			var n:=1 if flank or r.randf()<.6 else 2
			for _k in n:
				var x:=x0+r.randf_range(1.4,3.6)
				if side>0.0 and absf(x)<8.0: continue
				_kit_clumps.append(Vector3(x,side,r.randf_range(.8,1.2)))
	return _kit_clumps
## Not on the dock and its walkway, round the stilt house, the moored
## riverboat or the kapok, or off the ground that is built, a margin in from
## its edge.
func kit_clear(x:float,z:float,margin:float)->bool:
	if absf(x)>110.0-margin or absf(z)>110.0-margin: return false
	if absf(x)<4.6+margin and z>DOCK_Z-5.6-margin and z<HOUSE_Z+6.0+margin: return false
	if Vector2(x,z-HOUSE_Z).length()<9.0+margin: return false
	if Vector2(x+46,z-4).length()<16.0+margin: return false
	return Vector2(x+24,z-44).length()>7.0+margin
## Boulders keep out of the water the angler casts over in front of the
## dock. They need no check against the drowned trees: those stand 2 to 12 m
## out from the bank (forest()) and the kit's boulders within 0.4 m of it
## (amazon_blackwater.json), more than a metre apart however the bank bends,
## so the kit sheet, which builds only the ground, lays them where the game
## does.
func kit_rock_ok(at:Vector3,_tall:float)->bool:
	return not (at.z>0.0 and absf(at.x)<16.0)

func dock():
	_riverfront.dock(self)
func palafita():
	_riverfront.palafita(self)
func riverboat():
	_riverfront.riverboat(self)

## Palms, the drowned forest at the banks, the forest itself, a great kapok.
func forest():
	var crowns_at=[]
	var tall=[]
	for i in 5200:
		var x=_build_randf_range(-130,130)
		var z=_build_randf_range(-130,130)
		var s=shore(x,z)
		if s<4 or on_dock(x,z) or Vector2(x,z-HOUSE_Z).length()<9: continue
		if z>0 and absf(x)<9 and z<HOUSE_Z+6: continue
		var y=height(x,z)
		var h=_build_randf_range(11,19)
		crowns_at.append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3(1.25,1.0,1.25)*h),Vector3(x,y-.4,z)))
		if _build_randf()<.06: tall.append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3(1.4,1.0,1.4)*_build_randf_range(24,30)),Vector3(x,y-.4,z)))
	# Igapó has broad, overlapping crowns outside the open white-sand window.
	if scanned: IgapoTrees.bank(self,crowns_at,tall)
	else:
		crowns(crowns_at,Vector3(.58,.78,.46),[0,1,3],'5a4535')
		crowns(tall,Vector3(.64,.8,.5),[0,3],'6a5644')
	# Igapó: trees standing in the river along both banks, bare-footed.
	var trunk:Mesh
	if not scanned:
		var bark=StandardMaterial3D.new()
		bark.albedo_texture=preload('res://assets/models/dead_tree_trunk_dead_tree_trunk_diff.jpg')
		bark.albedo_color=Color('c4b8a6')
		bark.uv1_triplanar=true
		bark.uv1_world_triplanar=true
		bark.uv1_scale=Vector3(.5,.25,.5)
		trunk=lathe([Vector2(.55,-1.0),Vector2(.42,.4),Vector2(.32,3.0),Vector2(.26,7.0),Vector2(.14,10.0)],9,bark,false)
	var drowned=[]
	var drowned_trunks:Array[Transform3D]=[]
	for i in 900:
		if _trunks.size()>=70: break
		var x=_build_randf_range(-120,120)
		var near=_build_randf()<.5
		var z=zb(x)-_build_randf_range(2,11) if near else zf(x)+_build_randf_range(2,12)
		if near and absf(x)<16: continue
		if Vector2(x+46,z-4).length()<16: continue
		var ok=true
		for t in _trunks:
			if Vector2(x-t.x,z-t.z).length()<3.5: ok=false
		if not ok: continue
		var s=_build_randf_range(.7,1.3)
		var o:Node3D=Node3D.new() if scanned else draw_mesh(self,trunk,Vector3(x,-.4,z),null)
		o.position=Vector3(x,-.4,z)
		o.scale=Vector3(s,s*_build_randf_range(.8,1.2),s)
		o.rotation=Vector3(_build_randf_range(-.05,.05),_build_randf()*TAU,_build_randf_range(-.05,.05))
		if scanned:
			drowned_trunks.append(o.transform)
		_trunks.append(Vector3(x,.5*s,z))
		_trunk_rot.append(o.rotation)
		if scanned: o.free()
		else: _trunk_nodes.append(o)
		var top=9.5*s
		for k in 2:
			var h=_build_randf_range(5,8)*s
			drowned.append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3(1.3,1,1.3)*h),Vector3(x+_build_randf_range(-1,1),top-k*2.2-h*.25,z+_build_randf_range(-1,1))))
	if scanned: _trunk_nodes=IgapoTrees.single(self,'arapari',drowned_trunks)
	else: crowns(drowned,Vector3(.6,.76,.44),[0,2],'5a4535')
	palms()
	if scanned:
		IgapoTrees.shrubs(self)
		IgapoTrees.floor_plants(self)
	kapok(KAPOK)
	if scanned: AmazonGround.root_contacts(self,_trunks)
	# Light reaching down through the canopy behind the house. Photoreal
	# tier: the sun through the volumetric fog draws real shafts instead.
	for i in (0 if scanned else 6):
		var shaft=QuadMesh.new()
		shaft.size=Vector2(5,26)
		var o=draw_mesh(self,shaft,Vector3(-16+i*7,10,46+i%2*6),shaded('res://maps/Shaft.gdshader',{'strength':.07,'tint':Color('fff3cf')}))
		o.rotation=Vector3(0,.6,.42)

func palms():
	var trunks=[]
	var fronds=[]
	var placed=0
	for i in 2400:
		if placed>=150: break
		var x=_build_randf_range(-125,125)
		var z=_build_randf_range(-125,125)
		var s=shore(x,z)
		if s<1.5 or s>22 or on_dock(x,z) or Vector2(x,z-HOUSE_Z).length()<7: continue
		if z>0 and absf(x)<6 and z<HOUSE_Z: continue
		# Açaí grow in clumps of slender stems.
		var stems=_build_randi_range(1,4)
		for k in stems:
			var p=Vector3(x+_build_randf_range(-1.2,1.2),height(x,z)-.2,z+_build_randf_range(-1.2,1.2))
			if scanned:
				if shore(p.x,p.z)<1.2 or on_dock(p.x,p.z) or (p.z>0 and absf(p.x)<6 and p.z<HOUSE_Z):
					p.x=lerpf(x,p.x,.24)
					p.z=lerpf(z,p.z,.24)
				p.y=drawn_height(p.x,p.z)-.19
			var tall=_build_randf_range(7,15)
			var lean=Basis(Vector3(_build_randf_range(-1,1),0,_build_randf_range(-1,1)).normalized(),_build_randf_range(0,.14))
			trunks.append(Transform3D(lean.scaled(Vector3(1,tall,1)),p+lean*Vector3(0,tall*.5,0)))
			var crown=p+lean*Vector3(0,tall,0)
			var n=_build_randi_range(8,11)
			var spin=_build_randf()*TAU
			var size=_build_randf_range(.7,1.15)
			for f in n:
				var b=Basis(Vector3.UP,spin+f*TAU/n+_build_randf_range(-.15,.15))*Basis(Vector3.RIGHT,deg_to_rad(_build_randf_range(78,122)))
				fronds.append(Transform3D(b.scaled(Vector3.ONE*size),crown))
		placed+=1
	if scanned: IgapoTrees.palms(self,trunks,fronds)
	else:
		var frond_m=windy(shaded('res://maps/Frond.gdshader',{'base':Color('2e5a1c'),'tip':Color('7a9a36'),'leaflets':30.0}))
		var frond=QuadMesh.new()
		frond.size=Vector2(1.6,4.2)
		frond.center_offset=Vector3(0,-2.1,0)
		var trunk=CylinderMesh.new()
		trunk.top_radius=.12
		trunk.bottom_radius=.17
		trunk.height=1.0
		trunk.radial_segments=8
		batch(trunk,trunks,paint('6f6252',.9))
		batch(frond,fronds,frond_m)

## Sumaúma: a kapok standing far above the canopy on great plank buttresses.
func kapok(at:Vector3):
	var y=height(at.x,at.z)-.6
	var bark:Material=paint('a59a88',.92)
	if scanned:
		var scan:=Fidelity.scan_material('jolcham_oak_bark_01',.43,Color('c7bba7'))
		if scan!=null: bark=scan
	if not scanned:
		draw_mesh(self,lathe([Vector2(2.2,0),Vector2(1.7,1.5),Vector2(1.3,4),Vector2(1.1,14),Vector2(.9,30),Vector2(.6,40)],14,bark,false),at+Vector3(0,y,0),null)
	var roots:Array[Vector3]=[]
	for i in 7:
		var a=i*TAU/7+_build_randf_range(-.2,.2)
		var reach=_build_randf_range(4.5,6.5)
		var high=_build_randf_range(4,6)
		if scanned:
			roots.append(Vector3(a,reach,high))
		else:
			var fin=BoxMesh.new()
			fin.size=Vector3(.35,1,1)
			var o=draw_mesh(self,fin,Vector3.ZERO,bark)
			o.basis=Basis(Vector3.UP,a)*Basis(Vector3.RIGHT,-atan2(high,reach)*.5).scaled(Vector3(1,high,reach))
			o.position=at+Vector3(sin(a)*reach*.42,y+high*.42,cos(a)*reach*.42)
	if not scanned: solid(at+Vector3(0,y+5,0),Vector3(3.4,10,3.4))
	var limbs=[]
	for i in 7:
		var a=i*TAU/7+.3
		var r=_build_randf_range(5,10)
		limbs.append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3(1.7,.9,1.7)*_build_randf_range(11,15)),at+Vector3(cos(a)*r,y+33-_build_randf_range(0,4),sin(a)*r)))
	limbs.append(Transform3D(Basis().scaled(Vector3(2.0,1.0,2.0)*16),at+Vector3(0,y+36,0)))
	if scanned: IgapoTrees.kapok(self,at)
	else: crowns(limbs,Vector3(.62,.8,.5),[0,3],'8a7e6c')

var _boto:MeshInstance3D
var _boto_skin:ShaderMaterial
var _warm_frames:=0
var _boto_run={}
var _next_boto:=14.0
func life():
	flock(Vector3(10,26,-30),55,4,1.5,Color('c8262a'),Color('1e5bb0'),3.6,'macaw')
	flock(Vector3(-40,18,-50),40,3,1.7,Color('f7f6f0'),Color('e4e2d8'),2.4,'tern')
	flock(Vector3(30,30,-60),60,6,1.0,Color('2a2a2a'),Color('101010'),5.0,'vulture')
	drift('motes',Vector3(0,4,40),Vector3(16,3,8),60,{'blink':0.0,'color':Color('fff4d6'),'size':.02,'wander':.8,'rise':.5,'strength':.4})
	var fireflies=drift('fireflies',Vector3(-14,1.6,30),Vector3(10,1.2,6),24,{'color':Color('d7ff7a'),'size':.035,'wander':1.2,'rise':.4,'blink':1.0,'strength':.9})
	fish_rises(keep('rise_spots',scan_rise_spots.bind(110,3.0,-.8)),9.0,.3,Color('70634a'))
	emitter('res://maps/audio/lapping.ogg',Vector3(0,.2,DOCK_Z-3),4,-8.0,25)
	emitter('res://maps/audio/jungle.ogg',Vector3(-30,8,46),22,-10.0,120)
	emitter('res://maps/audio/jungle.ogg',Vector3(40,8,44),22,-12.0,120)
	_boto=MeshInstance3D.new()
	_boto.name='Boto'
	_boto.mesh=AmazonBoto.mesh()
	_boto_skin=shaded('res://maps/photoreal/AmazonBoto.gdshader')
	_boto.material_override=_boto_skin
	# The shader carries it along its run: everywhere it can reach from here.
	_boto.custom_aabb=AABB(Vector3(-.6,-4.0,-8.5),Vector3(1.2,5.0,11.5))
	_boto.visible=false
	add_child(_boto)
	_habitat=AmazonLife.new()
	_habitat.install(self,fireflies)

func _process(dt):
	super(dt)
	_roll(dt)

## Draws the boto once, out of sight, so that its first roll does not stop the
## game while its shader is made (scripts/Warmup.gd).
func warm_own(at:Vector3)->void:
	if _boto==null or not _boto_run.is_empty(): return
	_boto.position=at
	_boto.basis=Basis.IDENTITY
	_boto_skin.set_shader_parameter('head',3.6)
	_boto.visible=true
	_warm_frames=6

## A boto surfacing: the melon first, the back arching over, the flukes after,
## then gone (AmazonBoto.gdshader bends it; here it only comes further along).
func _roll(dt:float):
	if _boto==null: return
	if _warm_frames>0:
		_warm_frames-=1
		if _warm_frames==0: _boto.visible=false
	if not _boto_run.is_empty():
		_boto_run.t+=dt
		var u:float=_boto_run.t/2.4
		_boto_skin.set_shader_parameter('head',u*(5.0+AmazonBoto.LONG))
		if u>=1.0:
			_boto.visible=false
			_ring_at(_boto_run.from+_boto_run.dir*5.0,1.4)
			_boto_run={}
		return
	_next_boto-=dt
	if _next_boto>0: return
	_next_boto=motion_rng.randf_range(22,48)
	var cam=get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam==null: return
	var fwd=-cam.global_basis.z
	fwd.y=0
	for attempt in 10:
		var d=motion_rng.randf_range(20,55)
		var side=motion_rng.randf_range(-.5,.5)
		var p=cam.global_position+(fwd.normalized().rotated(Vector3.UP,side))*d
		p.y=0
		if height(p.x,p.z)>-2.0 or shore(p.x,p.z)>-4: continue
		var dir=Vector3.FORWARD.rotated(Vector3.UP,motion_rng.randf()*TAU)
		_boto_run={'from':p,'dir':dir,'t':0.0}
		_boto.position=p
		_boto.basis=Basis.looking_at(dir,Vector3.UP)
		_boto_skin.set_shader_parameter('head',0.0)
		_warm_frames=0
		_boto.visible=true
		_ring_at(p+dir*1.2,1.6)
		_splash_at(p,-24.0)
		return
