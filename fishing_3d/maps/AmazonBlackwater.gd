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
const FLOOR_Y:=2.7
const ISLAND:=Vector3(64,0,-46)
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
	walk_radius=80.0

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
func ambience()->Dictionary:
	return {'birds':-15.0,'wind':-29.0,'shore':-12.0,
		'birds_stream':'res://maps/audio/jungle.ogg','shore_stream':'res://maps/audio/lapping.ogg'}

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
		'ambient':Color('c9d3c2'),'ambient_energy':.8,
		'fog':.0042,'fog_sky':.35,'fog_color':Color('c1cabd'),'sun_scatter':.12,
		'sun_angle':Vector3(-46,148,0),'sun_color':Color('fff0d6'),'sun_energy':1.25,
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
	ground(230,1.15,preload('res://assets/materials/brown_mud_leaves_01_diff.webp'),preload('res://assets/materials/brown_mud_leaves_01_nor.webp'),.22,.6,
		[preload('res://assets/materials/bicolour_gravel_diff.webp'),preload('res://assets/materials/bicolour_gravel_nor.webp'),.55,1.75])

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
	var plank=material(PLANKS[0])
	# Logs under the platform, the deck, a low rail and the walkway ashore.
	var log=CylinderMesh.new()
	log.top_radius=.34
	log.bottom_radius=.34
	log.height=9.4
	var logs=[]
	for x in [-2.7,-.9,.9,2.7]:
		logs.append(Transform3D(Basis(Vector3.RIGHT,PI/2),Vector3(x,DOCK_Y-.42,DOCK_Z)))
	batch(log,logs,material(PLANKS[6]))
	slab(Transform3D(Basis(),Vector3(0,DOCK_Y-.06,DOCK_Z)),Vector3(7.2,.12,9.2),plank)
	var seam=BoxMesh.new()
	seam.size=Vector3(7.18,.13,.02)
	var seams=[]
	for i in 30: seams.append(Transform3D(Basis(),Vector3(0,DOCK_Y-.06,DOCK_Z-4.5+i*.31)))
	batch(seam,seams,paint('2b2017',.9))
	# A roof of palm thatch over the back of the platform, for shade.
	for x in [-3.3,3.3]:
		for z in [DOCK_Z+1.2,DOCK_Z+4.3]:
			box(Vector3(x,DOCK_Y+1.2,z),Vector3(.16,2.4,.16),PLANKS[5],true)
	thatch(Vector3(0,DOCK_Y+2.5,DOCK_Z+2.75),Vector2(7.6,4.4),.28)
	var steps=8
	for i in steps:
		var t=(i+.5)/steps
		var z=lerpf(DOCK_Z+4.6,HOUSE_Z-2.0,t)
		var y=lerpf(DOCK_Y,FLOOR_Y,smoothstep(.15,1.0,t))
		slab(Transform3D(Basis(Vector3.RIGHT,-.18*smoothstep(.0,.4,t)),Vector3(0,y-.06,z)),Vector3(1.4,.1,(HOUSE_Z-2.0-DOCK_Z-4.6)/steps+.06),material(PLANKS[i%3]))
		if i%2==0:
			for x in [-.62,.62]:
				box(Vector3(x,y-1.0,z),Vector3(.12,2.2,.12),PLANKS[5],false)
	# What a ribeirinho leaves on the dock: a fuel drum, a crate, nets, a hammock.
	scenery('metal_jerrycan',Vector3(2.5,DOCK_Y,DOCK_Z+3.6),.45,.3)
	scenery('plastic_crate_01',Vector3(-2.6,DOCK_Y,DOCK_Z+3.2),.6,.2)
	scenery('wooden_bucket_01',Vector3(-2.2,DOCK_Y,DOCK_Z+2.0),.42)
	scenery('folding_wooden_stool',Vector3(-.5,DOCK_Y,DOCK_Z-1.6),.55,.4)
	prop('tackle_box',Vector3(1.2,DOCK_Y,DOCK_Z-2.6),.3)
	hammock(Vector3(-3.3,DOCK_Y+1.7,DOCK_Z+1.2),Vector3(-3.3,DOCK_Y+1.7,DOCK_Z+4.3),Color('d6483a'),Color('f2c14e'))
	var canoe=boat('canoe')
	canoe.position=Vector3(5.4,0,DOCK_Z)
	canoe.rotation.y=.05
	float_on_water(canoe,.5)

## Palm thatch: layered sheets of straw, darker underneath, with a fringe.
func thatch(at:Vector3,size:Vector2,pitch:float):
	var straw=surface('distressed_painted_planks',.9,Color('a88b58'))
	var under=paint('5f4c30',.95)
	for side in [-1.0,1.0]:
		for layer in 3:
			var o=Transform3D(Basis(Vector3.RIGHT,side*pitch),at+Vector3(0,-layer*.07,side*(size.y*.25+layer*.18)))
			slab(o,Vector3(size.x+.3-layer*.1,.08,size.y*.55),straw if layer<2 else under,false)
	var fringe=[]
	for side in [-1.0,1.0]:
		var i=0.0
		while i<size.x:
			fringe.append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3(1,_build_randf_range(.3,.55),1)),at+Vector3(i-size.x*.5,-sin(pitch)*size.y*.55-.18,side*size.y*.52)))
			i+=.09
	var blade=QuadMesh.new()
	blade.size=Vector2(.05,1)
	batch(blade,fringe,paint('a38654',.95))

func hammock(a:Vector3,b:Vector3,c1:Color,c2:Color):
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n=16
	var pts=[]
	for i in n+1:
		var t=float(i)/n
		var p=a.lerp(b,t)+Vector3(0,-sin(t*PI)*.85,0)
		pts.append(p)
	for i in n:
		var p0:Vector3=pts[i]
		var p1:Vector3=pts[i+1]
		var w0=sin(float(i)/n*PI)*.55+.05
		var w1=sin(float(i+1)/n*PI)*.55+.05
		var col=c1 if (i/2)%2==0 else c2
		for v in [[p0,-w0],[p1,-w1],[p1,w1],[p0,-w0],[p1,w1],[p0,w0]]:
			st.set_color(col)
			var dip=Vector3(0,-absf(v[1])*-.25,0)
			st.add_vertex(v[0]+Vector3(v[1],0,0)+dip)
	st.generate_normals()
	var m=StandardMaterial3D.new()
	m.vertex_color_use_as_albedo=true
	m.vertex_color_is_srgb=true
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	m.roughness=.9
	draw_mesh(self,st.commit(),Vector3.ZERO,m)

func palafita():
	var y0=height(0,HOUSE_Z)
	var stilts=[]
	for x in [-4.0,-1.4,1.4,4.0]:
		for z in [HOUSE_Z-2.0,HOUSE_Z+1.5,HOUSE_Z+5.0]:
			stilts.append(Transform3D(Basis(),Vector3(x,(y0+FLOOR_Y)*.5-.4,z)))
	var stilt=CylinderMesh.new()
	stilt.top_radius=.12
	stilt.bottom_radius=.14
	stilt.height=FLOOR_Y-y0+1.2
	batch(stilt,stilts,material(PLANKS[5]))
	for p in stilts: solid(p.origin,Vector3(.28,FLOOR_Y-y0+1,.28))
	# Veranda floor, then the house: painted plank walls, door, shuttered windows.
	slab(Transform3D(Basis(),Vector3(0,FLOOR_Y-.07,HOUSE_Z+1.6)),Vector3(9.2,.14,7.6),material(PLANKS[2]))
	var walls=surface('distressed_painted_planks',.55,Color('7fb3a4'))
	slab(Transform3D(Basis(),Vector3(0,FLOOR_Y+1.3,HOUSE_Z+3.2)),Vector3(8.0,2.6,4.2),walls)
	var trim=paint('f0e8d4',.7)
	var door=BoxMesh.new()
	door.size=Vector3(.95,2.0,.06)
	draw_mesh(self,door,Vector3(-1.2,FLOOR_Y+1.0,HOUSE_Z+1.07),paint('b8453a',.7))
	for x in [1.2,3.0]:
		var shutter=BoxMesh.new()
		shutter.size=Vector3(.9,.8,.06)
		draw_mesh(self,shutter,Vector3(x,FLOOR_Y+1.5,HOUSE_Z+1.07),paint('d9a441',.7))
		var frame=BoxMesh.new()
		frame.size=Vector3(1.04,.94,.04)
		draw_mesh(self,frame,Vector3(x,FLOOR_Y+1.5,HOUSE_Z+1.09),trim)
	# Veranda rail and posts.
	for x in [-4.4,-2.2,0.0,2.2,4.4]:
		box(Vector3(x,FLOOR_Y+1.35,HOUSE_Z-2.1),Vector3(.12,2.7,.12),PLANKS[4],false)
	for x in [-1.0,1.0]:
		var rail=BoxMesh.new()
		rail.size=Vector3(3.4,.08,.08)
		draw_mesh(self,rail,Vector3(x*2.8,FLOOR_Y+.85,HOUSE_Z-2.1),material(PLANKS[4]))
	solid(Vector3(-2.8,FLOOR_Y+.5,HOUSE_Z-2.1),Vector3(3.4,1,.12))
	solid(Vector3(2.8,FLOOR_Y+.5,HOUSE_Z-2.1),Vector3(3.4,1,.12))
	thatch(Vector3(0,FLOOR_Y+3.6,HOUSE_Z+1.6),Vector2(9.8,8.2),.42)
	scenery('plastic_monobloc_chair_01',Vector3(2.4,FLOOR_Y,HOUSE_Z-.6),.8,2.7)
	scenery('pot_enamel_01',Vector3(3.6,FLOOR_Y,HOUSE_Z+.4),.35)
	hammock(Vector3(-4.3,FLOOR_Y+1.8,HOUSE_Z-1.9),Vector3(-4.3,FLOOR_Y+1.8,HOUSE_Z+.9),Color('3a7bc8'),Color('f4f0e6'))
	var lamp=OmniLight3D.new()
	lamp.light_color=Color('ffc27a')
	lamp.light_energy=.5
	lamp.omni_range=5
	lamp.position=Vector3(0,FLOOR_Y+2.3,HOUSE_Z)
	add_child(lamp)

## A two-deck river passenger boat (recreio), moored by the bank downstream.
func riverboat():
	var root=Node3D.new()
	add_child(root)
	root.position=Vector3(-46,0,4)
	root.rotation.y=PI*.5+.06
	var white=paint('f2f0ea',.55)
	var blue=paint('2d5fa8',.5)
	draw_mesh(root,hull(22.0,5.6,1.6,.1),Vector3(0,-.6,0),white)
	var band=BoxMesh.new()
	band.size=Vector3(5.8,.5,18.5)
	draw_mesh(root,band,Vector3(0,.55,.6),blue)
	for deck in 2:
		var y=1.0+deck*2.3
		var floor_m=BoxMesh.new()
		floor_m.size=Vector3(5.2,.14,17.0-deck*3)
		draw_mesh(root,floor_m,Vector3(0,y,1.2+deck*1.2),paint('8c8a83',.8))
		var roof=BoxMesh.new()
		roof.size=Vector3(5.6,.12,17.4-deck*3)
		draw_mesh(root,roof,Vector3(0,y+2.2,1.2+deck*1.2),white)
		var rail=BoxMesh.new()
		rail.size=Vector3(.06,.9,16.6-deck*3)
		for x in [-2.55,2.55]:
			draw_mesh(root,rail,Vector3(x,y+.5,1.2+deck*1.2),blue)
		var posts=[]
		var z=-6.5+deck*2.0
		while z<9.0:
			for x in [-2.6,2.6]: posts.append(Transform3D(Basis(),Vector3(x,y+1.1,z)))
			z+=1.6
		var post=BoxMesh.new()
		post.size=Vector3(.1,2.2,.1)
		for p in posts: draw_mesh(root,post,p.origin,white)
		# Hammocks strung across the open decks, as on every recreio.
		var colours=[Color('d6483a'),Color('f2c14e'),Color('3a7bc8'),Color('4aa36b'),Color('e07a2f'),Color('9b5bb5')]
		for i in 6:
			var hz=-4.0+deck*2+i*1.6
			var hm=MeshInstance3D.new()
			var cap=CapsuleMesh.new()
			cap.radius=.22
			cap.height=4.4
			hm.mesh=cap
			hm.material_override=paint(colours[(i+deck*2)%colours.size()].to_html(false),.9)
			hm.position=Vector3(0,y+1.25,hz)
			hm.rotation=Vector3(0,0,PI/2)
			hm.scale=Vector3(1,1,.55)
			root.add_child(hm)
	var cabin=BoxMesh.new()
	cabin.size=Vector3(3.2,1.8,3.0)
	draw_mesh(root,cabin,Vector3(0,6.4,-3.2),white)
	var glass=BoxMesh.new()
	glass.size=Vector3(3.24,.6,3.04)
	draw_mesh(root,glass,Vector3(0,6.8,-3.2),paint('1d2a33',.15,.3))
	var name_board=Label3D.new()
	name_board.text='N/M BOTO ROSA'
	name_board.font_size=72
	name_board.pixel_size=.008
	name_board.modulate=Color('2d5fa8')
	name_board.outline_size=0
	name_board.position=Vector3(2.95,.55,-6.0)
	name_board.rotation.y=PI*.5
	root.add_child(name_board)
	float_on_water(root,.12)
	emitter('res://maps/audio/engine.ogg',Vector3.ZERO,6,-16.0,60,root)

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
	crowns(crowns_at,Vector3(.54,.77,.48) if scanned else Vector3(.58,.78,.46),[1,3] if scanned else [0,1,3],'5a4535')
	crowns(tall,Vector3(.61,.79,.51) if scanned else Vector3(.64,.8,.5),[1,3] if scanned else [0,3],'6a5644')
	# Igapó: trees standing in the river along both banks, bare-footed.
	var bark=StandardMaterial3D.new()
	bark.albedo_texture=preload('res://assets/models/dead_tree_trunk_dead_tree_trunk_diff.jpg')
	bark.albedo_color=Color('c4b8a6')
	bark.uv1_triplanar=true
	bark.uv1_world_triplanar=true
	bark.uv1_scale=Vector3(.5,.25,.5)
	var trunk=lathe([Vector2(.55,-1.0),Vector2(.42,.4),Vector2(.32,3.0),Vector2(.26,7.0),Vector2(.14,10.0)],9,bark,false)
	if scanned:
		var bark_scan:=Fidelity.scan_material('jolcham_oak_bark_01',.42,Color('b7a58a'))
		var bark_live:Material=bark_scan if bark_scan!=null else bark
		bark.normal_enabled=true
		bark.normal_texture=preload('res://assets/models/dead_tree_trunk_dead_tree_trunk_nor_gl.jpg')
		bark.roughness=.93
		# Keep the visible trunk/crown height and cast blockers unchanged. The
		# submerged foot reaches the bed even at the outer edge of the grove.
		trunk=lathe([Vector2(.74,-5.0),Vector2(.61,-1.7),Vector2(.52,-.55),Vector2(.41,.45),Vector2(.32,3),Vector2(.24,7),Vector2(.08,10.0)],14,bark_live,false)
	var drowned=[]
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
		var o=draw_mesh(self,trunk,Vector3(x,-.4,z),null)
		o.scale=Vector3(s,s*_build_randf_range(.8,1.2),s)
		if scanned: o.name='IgapoRootedTrunk'
		o.rotation=Vector3(_build_randf_range(-.05,.05),_build_randf()*TAU,_build_randf_range(-.05,.05))
		_trunks.append(Vector3(x,.5*s,z))
		_trunk_nodes.append(o)
		_trunk_rot.append(o.rotation)
		var top=9.5*s
		for k in 2:
			var h=_build_randf_range(5,8)*s
			drowned.append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3(1.3,1,1.3)*h),Vector3(x+_build_randf_range(-1,1),top-k*2.2-h*.25,z+_build_randf_range(-1,1))))
	crowns(drowned,Vector3(.6,.76,.44),[0,2],'5a4535')
	palms()
	kapok(Vector3(-24,0,44))
	# Light reaching down through the canopy behind the house. Photoreal
	# tier: the sun through the volumetric fog draws real shafts instead.
	for i in (0 if scanned else 6):
		var shaft=QuadMesh.new()
		shaft.size=Vector2(5,26)
		var o=draw_mesh(self,shaft,Vector3(-16+i*7,10,46+i%2*6),shaded('res://maps/Shaft.gdshader',{'strength':.07,'tint':Color('fff3cf')}))
		o.rotation=Vector3(0,.6,.42)

func palms():
	var frond_m=windy(shaded('res://maps/Frond.gdshader',{'base':Color('2e5a1c'),'tip':Color('7a9a36'),'leaflets':30.0}))
	var frond=QuadMesh.new()
	frond.size=Vector2(1.6,4.2)
	frond.center_offset=Vector3(0,-2.1,0)
	var trunk=CylinderMesh.new()
	trunk.top_radius=.12
	trunk.bottom_radius=.17
	trunk.height=1.0
	trunk.radial_segments=8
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
	batch(trunk,trunks,paint('6f6252',.9))
	if scanned:
		load('res://maps/photoreal/BankTrunks.gd').palm(self,fronds,1.6,4.2,30,Color('2e5a1c'),Color('7a9a36'))
	else:
		batch(frond,fronds,frond_m)

## Sumaúma: a kapok standing far above the canopy on great plank buttresses.
func kapok(at:Vector3):
	var y=height(at.x,at.z)-.6
	var bark:Material=paint('a59a88',.92)
	if scanned:
		var scan:=Fidelity.scan_material('jolcham_oak_bark_01',.43,Color('c7bba7'))
		if scan!=null: bark=scan
	draw_mesh(self,lathe([Vector2(2.2,0),Vector2(1.7,1.5),Vector2(1.3,4),Vector2(1.1,14),Vector2(.9,30),Vector2(.6,40)],14,bark,false),at+Vector3(0,y,0),null)
	for i in 7:
		var a=i*TAU/7+_build_randf_range(-.2,.2)
		var reach=_build_randf_range(4.5,6.5)
		var high=_build_randf_range(4,6)
		if scanned:
			_igapo_buttress(at,a,reach,high,y,bark)
		else:
			var fin=BoxMesh.new()
			fin.size=Vector3(.35,1,1)
			var o=draw_mesh(self,fin,Vector3.ZERO,bark)
			o.basis=Basis(Vector3.UP,a)*Basis(Vector3.RIGHT,-atan2(high,reach)*.5).scaled(Vector3(1,high,reach))
			o.position=at+Vector3(sin(a)*reach*.42,y+high*.42,cos(a)*reach*.42)
	solid(at+Vector3(0,y+5,0),Vector3(3.4,10,3.4))
	var limbs=[]
	for i in 7:
		var a=i*TAU/7+.3
		var r=_build_randf_range(5,10)
		limbs.append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3(1.7,.9,1.7)*_build_randf_range(11,15)),at+Vector3(cos(a)*r,y+33-_build_randf_range(0,4),sin(a)*r)))
	limbs.append(Transform3D(Basis().scaled(Vector3(2.0,1.0,2.0)*16),at+Vector3(0,y+36,0)))
	crowns(limbs,Vector3(.62,.8,.5),[0,3],'8a7e6c')

## A fluted, tapered skirt from trunk to ground rather than a flat flanged box.
## The inside begins beneath the trunk; each tip follows the actual land mesh.
func _igapo_buttress(at:Vector3,angle:float,reach:float,tall:float,trunk_y:float,bark:Material)->void:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var d:=Vector3(sin(angle),0,cos(angle))
	var cross:=Vector3(d.z,0,-d.x)
	var previous:=PackedVector3Array()
	for i in 9:
		var t:=float(i)/8.0
		var centre:=d*lerpf(.72,reach,t)+cross*(sin(t*PI)*reach*.16)
		var floor_y:=drawn_height(at.x+centre.x,at.z+centre.z)-.31
		floor_y=lerpf(trunk_y-.18,floor_y,smoothstep(0.0,.34,t))
		var crest:=maxf(.02,(trunk_y+tall*pow(1.0-t,2.0))-floor_y)
		var foot:=lerpf(.94,.10,t)
		var ring:=PackedVector3Array([
			centre+Vector3.UP*floor_y-cross*foot,
			centre+Vector3.UP*(floor_y+.26*crest)-cross*foot*.34,
			centre+Vector3.UP*(floor_y+crest),
			centre+Vector3.UP*(floor_y+.24*crest)+cross*foot*.38,
			centre+Vector3.UP*floor_y+cross*foot,
		])
		if i>0:
			for j in 5:
				var k:=(j+1)%5
				# The section runs clockwise in (across, up). Its left-hand
				# perpendicular points into air, even where the ridge bends.
				var edge:=((previous[k]-previous[j])+(ring[k]-ring[j]))*.5
				var outward:=Vector3.UP*edge.dot(cross)-cross*edge.y
				_igapo_face(st,previous[j],ring[j],previous[k],outward)
				_igapo_face(st,previous[k],ring[j],ring[k],outward)
		if i==0 or i==8:
			# The two shoulders are concave. These three ears partition
			# the whole section without the overlap of a fan from point 0.
			var outward:Vector3=-d if i==0 else d
			_igapo_face(st,ring[0],ring[1],ring[4],outward)
			_igapo_face(st,ring[1],ring[3],ring[4],outward)
			_igapo_face(st,ring[1],ring[2],ring[3],outward)
		previous=ring
	st.index()
	st.generate_normals()
	var root:=draw_mesh(self,st.commit(),at,bark) as MeshInstance3D
	root.name='KapokButtress'

## Godot renders clockwise triangle fronts. Its face normal is C×B (relative
## to A), not the counter-clockwise cross product used by some mesh tools.
func _igapo_face(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,outward:Vector3)->void:
	var front:=(c-a).cross(b-a).dot(outward)>0.0
	st.add_vertex(a)
	st.add_vertex(b if front else c)
	st.add_vertex(c if front else b)

var _boto:Node3D
var _boto_run={}
var _next_boto:=14.0
func life():
	flock(Vector3(10,26,-30),55,4,1.5,Color('c8262a'),Color('1e5bb0'),3.6)
	flock(Vector3(-40,18,-50),40,3,1.7,Color('f7f6f0'),Color('e4e2d8'),2.4)
	flock(Vector3(30,30,-60),60,6,1.0,Color('2a2a2a'),Color('101010'),5.0)
	drift('motes',Vector3(0,4,40),Vector3(16,3,8),60,{'blink':0.0,'color':Color('fff4d6'),'size':.02,'wander':.8,'rise':.5,'strength':.4})
	drift('fireflies',Vector3(-14,1.6,30),Vector3(10,1.2,6),24,{'color':Color('d7ff7a'),'size':.035,'wander':1.2,'rise':.4,'blink':1.0,'strength':.9})
	fish_rises(scan_rise_spots(110,3.0,-.8),9.0,.3,Color('70634a'))
	emitter('res://maps/audio/lapping.ogg',Vector3(0,.2,DOCK_Z-3),4,-8.0,25)
	emitter('res://maps/audio/jungle.ogg',Vector3(-30,8,46),22,-10.0,120)
	emitter('res://maps/audio/jungle.ogg',Vector3(40,8,44),22,-12.0,120)
	_boto=Node3D.new()
	add_child(_boto)
	var pink=paint('d89a9c',.45)
	var body=lathe([Vector2(.02,-1.3),Vector2(.22,-1.0),Vector2(.34,-.3),Vector2(.32,.4),Vector2(.2,.9),Vector2(.08,1.3),Vector2(.05,1.55)],12,pink)
	var o=draw_mesh(_boto,body,Vector3.ZERO,null)
	o.rotation.x=-PI/2
	var hump=SphereMesh.new()
	hump.radius=.1
	hump.height=.2
	var h=draw_mesh(_boto,hump,Vector3(0,.33,.1),pink)
	h.scale=Vector3(.6,1.2,3.0)
	var beak=CylinderMesh.new()
	beak.top_radius=.04
	beak.bottom_radius=.07
	beak.height=.5
	var bk=draw_mesh(_boto,beak,Vector3(0,-.05,-1.5),pink)
	bk.rotation.x=PI/2
	_boto.visible=false

func _process(dt):
	super(dt)
	_roll(dt)

## A boto surfacing: a slow roll, back and hump breaking the water, then gone.
func _roll(dt:float):
	if _boto==null: return
	if not _boto_run.is_empty():
		_boto_run.t+=dt
		var u:float=_boto_run.t/2.4
		var p:Vector3=_boto_run.from+_boto_run.dir*u*5.0
		var y=-.75+sin(u*PI)*.92
		_boto.position=Vector3(p.x,y,p.z)
		var slope=cos(u*PI)*.92*PI/5.0
		_boto.basis=Basis.looking_at(_boto_run.dir+Vector3(0,slope,0),Vector3.UP)
		if u>=1.0:
			_boto.visible=false
			_ring_at(p,1.4)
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
		_boto.visible=true
		_ring_at(p+dir*1.2,1.6)
		_splash_at(p,-24.0)
		return
