extends 'res://maps/MapBase.gd'
## 검은여 갯바위: a headland of black basalt on Jeju's south coast. The angler
## stands on a lava shelf at the tip of the point and casts into clear, deep
## blue water that drops away steeply from the rocks. Jagged black rocks
## crowd the waterline and the swell breaks white round them; offshore, wave-cut
## rocks (yeo) stand in rings of foam. Divers' floats bob off the point,
## cormorants fly low over the yeo, gulls ride the wind and two boats work the
## reef. Inland the lava rises in stepped shelves to fields closed by black
## dry-stone walls, a small white light marks the next point, and Hallasan's
## long slope and its parasitic cones fill the sky behind.

const RockKit=preload('res://maps/RockKit.gd')

## The shelf at the point's tip, and how far the point reaches out to sea.
const LEDGE_TOP:=1.55
const POINT_Z:=-8.0
## Rocks that break the surface offshore: x, z, radius.
const YEO:=[Vector3(-16,0,-34),Vector3(13,0,-40),Vector3(-31,0,-15),Vector3(27,0,-21)]
## Where the next point's light stands.
const LIGHT:=Vector3(-58,0,-4)
## Photoreal tier: how far loose rocks settle into the ground (part of height).
const SEAT:=.06
## Photoreal coast: two offshore stacks and eight independent volumes
## of basalt along the shore. In the shore frame, +x follows the coast and
## +z moves inland. The rear outcrops lean into the front four on dry rock;
## the submerged bases have their own separated footprints. There is no
## rectangular backing mesh or collision, and no shared resource is changed.
const BASALT_FRAME:=Vector3(46.7,PI/6.0,-1.47)
const STACKS:=[Vector3(-38,8.5,-7.2),Vector3(61,9.0,-7.5)]
## [source, start (along x, height before seating, inland depth),
## pitch/yaw/roll, scale]. Stable irregular choices for same-shot reviews.
const BASALT_MASSES:=[
	['jeju_stack_b',Vector3(-7.83,1.8,1.02),Vector3(.11,-.35,-.16),Vector3(.92,.99,.89)],
	['jeju_shoulder_a',Vector3(-3.71,1.9,-.05),Vector3(.15,.50,.22),Vector3(1.02,1.23,.78)],
	['jeju_stack_a',Vector3(1.02,2.0,1.02),Vector3(.12,-.63,.13),Vector3(.95,1.04,.90)],
	['jeju_shoulder_a',Vector3(6.60,2.1,.68),Vector3(-.08,.36,.16),Vector3(1.11,1.02,.90)],
	['jeju_shoulder_b',Vector3(-7.34,2.0,4.08),Vector3(-.34,.32,.25),Vector3(1.13,1.38,.90)],
	['jeju_stack_b',Vector3(-2.20,2.2,3.17),Vector3(-.21,.31,-.14),Vector3(.94,.73,.88)],
	['jeju_shoulder_b',Vector3(3.35,2.2,3.14),Vector3(-.16,-.41,.27),Vector3(1.19,1.32,1.02)],
	['jeju_shoulder_b',Vector3(8.86,2.1,4.18),Vector3(-.15,.48,-.14),Vector3(.89,1.14,1.01)],
]
## The seven original west rocks retain their poses, especially the End0
## shoulder and the dry walking pocket. Three dry chips taper the east edge;
## the obsolete underwater east shoulder/fragments are not carried forward.
const WEST_ENDS:=[
	['jeju_shoulder_a',-11.0,2.4,5.0,.4],['jeju_shoulder_b',-13.4,1.0,2.8,-.7],
	['jeju_shard_a',-12.3,-.5,.9,1.1],['jeju_shard_b',-14.6,.4,.6,2.3],['jeju_shard_a',-15.2,2.6,.7,4.0],
	['jeju_shard_b',-12.6,5.2,.5,.6],['jeju_shard_a',-14.2,4.0,.45,5.2],
]
const EAST_CHIPS:=[
	['jeju_shard_a',Vector3(10.2,1.75,4.85),Vector3(0.0,.37,0.0),Vector3(.95,1.82,1.10)],
	['jeju_shard_b',Vector3(9.4,1.7,4.12),Vector3(0.0,-.81,.11),Vector3(1.31,1.30,.96)],
	['jeju_shard_a',Vector3(7.4,1.7,5.23),Vector3(0.0,.63,-.11),Vector3(.82,1.45,1.05)],
]
const DESKTOP_COAST:='res://maps/photoreal/JejuBasaltPbr.tres'
## Photoreal tier: 2K scans for the two boats' repeated flat wood, metal and
## painted hull colours (merged into look.paint in _ready; the look has no
## paint keys and the web tier keeps its flat materials).
const PAINTS={
	'f1efe8':{'scan':'green_metal_rust','scale':.8,'detail_only':true,'rough':.5,'metal':0.0},
	'8b8f8c':{'scan':'concrete_floor_02','scale':.9,'tint':1.0},
	'f4f2ec':{'scan':'green_metal_rust','scale':.7,'detail_only':true,'rough':.5,'metal':0.0},
	'd9d6cc':{'scan':'green_metal_rust','scale':.8,'detail_only':true,'rough':.5,'metal':.25},
	'2f5f9e':{'scan':'rusty_metal_02','scale':1.3,'tint':.85,'metal':0.0},
	'b83a33':{'scan':'rusty_metal_02','scale':1.3,'tint':.85,'metal':0.0},
}
const JEJU_SWELL:=.2
const MIRROR_DRY_MARGIN:=.03

func _init():
	super()
	walk_radius=40.0

## The waterline's z: an irregular basalt coast with a headland at x=0 and a
## smaller one carrying the light to the west.
static func zs(x:float)->float:
	return 4.0*sin(x*.07)+2.5*sin(x*.19+1.0)-2.5*sin(1.0)+POINT_Z*exp(-pow(x/9.0,2.0))+absf(x)*.04-9.0*exp(-pow((x-LIGHT.x)/7.0,2.0))

static func coast(x:float,z:float)->float:
	# A ragged edge everywhere but the point itself, whose shelf stays put.
	return z-zs(x)+ragged(x*1.3,z*1.3)*1.4*smoothstep(7.0,14.0,absf(x))

## The actual waterline's z at x, ragged edge included (coast(x, z) == 0).
## The ragged term can bend coast() back on itself, so walk outward from
## zs(x) in 5 cm steps to the nearest sign change, then bisect it down to
## under a millimetre.
static func zline(x:float)->float:
	var z0:=zs(x)
	var c0:=coast(x,z0)
	if c0==0.0: return z0
	var step:=.05
	var lo:=z0
	var hi:=z0
	var found:=false
	for i in 120:
		for sgn in [1.0,-1.0]:
			var z:float=z0+sgn*step*(i+1)
			if signf(coast(x,z))!=signf(c0):
				lo=z-sgn*step
				hi=z
				found=true
				break
		if found: break
	if not found: return z0
	for i in 24:
		var mid:=(lo+hi)*.5
		if signf(coast(x,mid))==signf(coast(x,lo)): lo=mid
		else: hi=mid
	return (lo+hi)*.5

## Signed distance to the nearest offshore rock's rim, positive on the rock.
static func yeo(x:float,z:float)->float:
	var best:=-INF
	for r in YEO:
		best=maxf(best,3.2-Vector2(x-r.x,z-r.z).length())
	return best

func shore(x,z):
	return maxf(coast(x,z),yeo(x,z))

## How much of the shelf at the tip of the point covers (x, z): 1 on the
## shelf, 0 off it, with a broken, irregular edge.
func shelf(x:float,z:float)->float:
	var ragged:=noise.get_noise_2d(x*1.1,z*1.1)*1.3
	var across:=1.0-smoothstep(4.0+ragged,6.5+ragged,absf(x))
	var along:=1.0-smoothstep(1.5+ragged,4.0+ragged,z-POINT_Z-3.5)
	return across*along

func height(x,z):
	var d:=coast(x,z)
	var rough:=noise.get_noise_2d(x*.6,z*.6)*.35+noise.get_noise_2d(x*2.1,z*2.1)*.08
	var y:=yeo(x,z)
	if d<0.0:
		# The rocks drop away steeply into deep, clear water.
		var bed:=-(1.2+minf(-d,22.0)*.62)+rough*1.5
		if y>-4.0:
			bed=maxf(bed,lerpf(bed,-.45,smoothstep(-4.0,0.6,y)))
		return bed
	# Lava benches rising inland in steps, ragged near the sea.
	var h:=.55+minf(d,4.0)*.25+maxf(0.0,d-4.0)*.09+maxf(0.0,d-30.0)*.12
	var step:=floorf(h/.7)*.7
	h=lerpf(h,step+.7*smoothstep(.55,1.0,fposmod(h/.7,1.0)),.55*smoothstep(2.0,8.0,d))
	h+=rough*smoothstep(0.0,6.0,d)*1.6
	return lerpf(h,LEDGE_TOP+rough*.04,shelf(x,z))

func ground_color(x,z)->Color:
	var d:=coast(x,z)
	var n:=noise.get_noise_2d(x*2.4,z*2.4)
	if d<0.0:
		# Under water: dark rock with pale sand pockets further out.
		var bed:=Color('2a2c2e').lerp(Color('a49e86'),smoothstep(6.0,20.0,-d)*(.5+.5*n))
		return Color(bed.r,bed.g,bed.b,0)
	var rock:=Color('1c1d20').lerp(Color('34363a'),smoothstep(.0,6.0,d))*(.92+.1*n)
	var grass:=Color('3f5a2a').lerp(Color('5b6c31'),.5+.5*n)
	var to_grass:=smoothstep(18.0,28.0,d+n*3.0)
	if scanned:
		# The scans carry their own colour: tint only lightly, darker low down.
		var shade:=lerpf(.58,.78,smoothstep(.0,6.0,d))*(.94+.08*n)
		var t:=Color(shade,shade,shade*1.05).lerp(Color(.80,.88,.68),to_grass)
		return Color(t.r,t.g,t.b,to_grass)
	var c:=rock.lerp(grass,to_grass)
	return Color(c.r,c.g,c.b,to_grass)

func spawn()->Dictionary:
	return {'position':Vector3(0,LEDGE_TOP+.04,POINT_Z+4.6),'yaw':0.0,'pitch':-.16}
func reset_point()->Dictionary:
	return spawn()
func cast_blocked(target:Vector3)->bool:
	# The offshore rocks and the wash round them, and the rocks at the foot
	# of the coast that stand out of the water.
	if yeo(target.x,target.z)>-1.4: return true
	for r in _sea_rocks:
		if Vector2(target.x-r.x,target.z-r.z).length()<r.y: return true
	# Photoreal tier: the basalts and stacks, where they stand in the
	# water (the open water round them stays open).
	if _coast_kit and _kit_blocks(target): return true
	return false
func ambience()->Dictionary:
	return {'birds':-25.0,'wind':-15.0,'shore':-7.0,
		'birds_stream':'res://maps/audio/gulls.ogg','shore_stream':'res://maps/audio/surf.ogg'}

## Rocks standing in the sea along the coast: x, radius, z.
var _sea_rocks:=PackedVector3Array()
var _shapes:=[]
## Photoreal tier: baked basalt boulder and wall-stone meshes with PBR maps.
var _basalt:={}
## Photoreal tier: whether the independent coast masses stand here (the
## kit is on disk), so the loose rocks leave their ground to them.
var _coast_kit:=false
## The complete photoreal arrangement, staged before the procedural shore
## yields any ground. Casts use only the rock triangles cut by the water.
var _coast_nodes:Array[Node3D]=[]
var _coast_material:ShaderMaterial
var _kit_footprints:Array[PackedVector2Array]=[]
var _kit_rims:=[]
var coast_kit_drop:=''
var coast_rocks_laid:=0
var coast_rocks_left:=0

func _basalt_ready()->bool:
	return scanned and not _basalt.is_empty()

func build():
	Props.bind_place(self,PAINTS)
	_seed_construction(64091)
	noise.seed=6409
	noise.frequency=.05
	set_wind(Vector2(-.4,-.9),.8)
	for s in 6:
		if scanned: _shapes.append(RockKit.rock(640+s,(.30+.04*s)*.9,.15+.06*(s%3),4,true))
		else: _shapes.append(RockKit.rock(640+s,.30+.04*s,.15+.06*(s%3)))
	if scanned: _basalt=RockKit.basalt_rocks()
	if scanned:
		_coast_kit=_coast_load()
	# Alpha 1 is the grassy fields inland; alpha 0 the basalt and the sea bed.
	# Photoreal tier: scanned grass inland and the same basalt scan as the
	# rocks and the shelf, so the shelf melts into the shore around it.
	if scan_ground(200,1.0,'sparse_grass','dark_rock',.2,.3,.7)==null:
		ground(200,1.0,preload('res://nature/forest_floorDiffuse.webp'),preload('res://nature/forest_floornor_gl.webp'),.25,.7,
			[preload('res://assets/materials/asphalt_02_diff.webp'),preload('res://assets/materials/asphalt_02_nor.webp'),.18,.55])
	shelf_rocks()
	coast_rocks()
	yeo_rocks()
	coast_kit()
	surf()
	stone_walls()
	fields()
	light()
	diver_floats()
	boats()
	gear()
	var air:Dictionary={'sky_light':true,
		'horizon':Vector3(.74,.85,.94),'zenith':Vector3(.2,.42,.8),
		'cloud_light':Vector3(1,1,.97),'cloud_dark':Vector3(.64,.7,.78),'cover':Vector2(.36,.74),
		'ambient':Color('c5d6e2'),'ambient_energy':.82,
		'fog':.0014,'fog_color':Color('a8c2d6'),'sun_scatter':.1,
		'sun_angle':Vector3(-38,-160,0),'sun_color':Color('fff2dc'),'sun_energy':1.3,
		'deep':Vector3(.0,.09,.24),'shallow':Vector3(.02,.34,.36),
		'reflect_far':Vector3(.7,.84,.95),'reflect_near':Vector3(.55,.72,.86),
		'swell':JEJU_SWELL,'murk':.35,'clarity':.85,'water_size':1200.0,
		'tonemap':Environment.TONE_MAPPER_FILMIC,'exposure':1.08,'white':6.0,'bloom':.16,
		'mirror_far':2600.0,'vfog':0.0,'shore_fade':1.0,'shore_foam':.7,
	}
	if scanned:
		# Photoreal tier: clear coastal daylight; the sky, ambient and fog take
		# cooler sky colours instead of the flat web fill.
		air['ambient']=Color('b8d2e8')
		air['fog_color']=Color('b4cbdc')
		air['sun_color']=Color('fff6e8')
	weather(air)
	# Islands out to sea; behind, Hallasan's long slope and its cones (oreum).
	var far1:='3f5a52'; var far2:='52675f'; var hala:='5a6b5b'
	var cone1:='4f6440'; var cone2:='4b5f3e'; var cone3:='56683f'
	var hala_r:=900.0; var hala_top:=300.0; var hala_jag:=.25
	if scanned:
		# Photoreal tier: hazy blue-green volcanic silhouettes, not lime walls;
		# Hallasan sits lower and farther so it reads as distant slope.
		far1='354a4d'; far2='3e5054'; hala='4d5f62'
		cone1='40524b'; cone2='3c4d46'; cone3='485a4c'
		hala_r=980.0; hala_top=150.0; hala_jag=.38
	ridges(Vector3.ZERO,420,-PI*.75,-PI*.62,46,far1,.7,90,3.0)
	ridges(Vector3.ZERO,560,-PI*.36,-PI*.28,30,far2,.6,70,8.0)
	ridges(Vector3(0,0,120),hala_r,PI*.2,PI*.8,hala_top,hala,hala_jag,180,12.0)
	ridges(Vector3(0,0,90),330,PI*.3,PI*.42,48,cone1,.35,40,21.0)
	ridges(Vector3(0,0,90),380,PI*.58,PI*.66,62,cone2,.35,40,27.0)
	ridges(Vector3(0,0,60),260,PI*.12,PI*.9,24,cone3,.6,140,33.0)
	life()
	Props.release()

## The shelf's broken rim: jagged black rocks round its edges and front, so
## the flat floor the angler stands on ends in fractured lava, not a cut.
func shelf_rocks():
	var local:=RandomNumberGenerator.new()
	local.seed=64093
	var poses=[[],[],[],[],[],[]]
	var a:=-PI*.95
	while a<PI*.95:
		# Round the shelf: an ellipse reaching out over the water at the front.
		var x:=sin(a)*6.4
		var z:=POINT_Z+3.6-cos(a)*3.4
		a+=.21+local.randf()*.12
		# Leave the front clear in the casting line.
		if absf(x)<2.2 and z<POINT_Z+1.5: continue
		var s:=local.randf_range(1.0,2.2)
		var y:float=minf(height(x,z),LEDGE_TOP)-s*.32
		poses[local.randi()%6].append(Transform3D(Basis(Vector3.UP,local.randf()*TAU).scaled(Vector3(s*1.2,s*.8,s)),Vector3(x,y,z)))
		if z>POINT_Z+1.0: solid(Vector3(x,y+s*.3,z),Vector3(s*.9,s*.6,s*.8))
	# The shelf's front edge: low rocks whose tops sit just under the floor, so
	# the edge reads as broken lava without blocking the cast.
	for i in 9:
		var x:=-3.6+i*.9+local.randf_range(-.2,.2)
		var z:=zs(x)
		var s:=local.randf_range(.9,1.5)
		poses[local.randi()%6].append(Transform3D(Basis(Vector3.UP,local.randf()*TAU).scaled(Vector3(s*1.3,s*.9,s)),Vector3(x,LEDGE_TOP-.25-s*.35,z-.6-local.randf()*.5)))
	# The front lip below the angler: low wet rocks in the swell.
	for i in 8:
		var x:=local.randf_range(-3.0,3.0)
		var z:=zs(x)-local.randf_range(.8,2.0)
		var s:=local.randf_range(.8,1.6)
		poses[local.randi()%6].append(Transform3D(Basis(Vector3.UP,local.randf()*TAU).scaled(Vector3(s*1.4,s*.6,s)),Vector3(x,-.5+local.randf()*.3,z)))
	var m:=RockKit.stone_material(Color('19191b'),.35,1.0,.5,'dark_rock')
	if _basalt_ready():
		# Photoreal tier: baked porous basalt boulders instead of procedural blobs.
		var rocks:Array=_basalt.meshes
		var mats:Dictionary=_basalt.mats
		for k in 6: _basalt_boulder_batch('Shelf%d'%k,rocks[k],seated(poses[k],SEAT),mats['boulder_%d'%k])
	else:
		for k in 6: batch(_shapes[k],seated(poses[k],SEAT),m)
	# The shelf's own surface: pitted lava with the salt band and lichen.
	var lift:=.07 if scanned else .012
	var floor_mesh:=RockKit.skin(func(x,z): return height(x,z),func(x,z): return shelf(x,z) if height(x,z)>LEDGE_TOP-.25 else 0.0,Vector2(-8,POINT_Z-1),Vector2(8,POINT_Z+10),.25,lift)
	if scanned:
		draw_mesh(self,RockKit.up_normals(floor_mesh),Vector3.ZERO,RockKit.stone_material(Color('6a645c'),.3,1.0,.55,'dark_rock',.8))
	else:
		draw_mesh(self,floor_mesh,Vector3.ZERO,RockKit.stone_material(Color('1e1e21'),.35,1.0,.55,'dark_rock'))

## Jagged black rocks crowding the waterline both ways from the point, some
## standing out in the water, a second, smaller row up the shore.
func coast_rocks():
	var local:=RandomNumberGenerator.new()
	local.seed=64091
	var poses=[[],[],[],[],[],[]]
	var x:=-80.0
	while x<80.0:
		x+=local.randf_range(1.1,2.4)
		if absf(x)<7.0: continue
		var z:=zline(x)+local.randf_range(-1.8,1.4)
		var s:=local.randf_range(1.2,3.6)
		var y:float=minf(height(x,z),.8)-s*.25+local.randf_range(-.3,.2)
		if _coast_kit and _kit_covers(x,z,s*.6):
			# The cliff or a stack stands here: take the rolls the rock would.
			local.randi(); local.randf(); local.randf()
			coast_rocks_left+=1
			continue
		coast_rocks_laid+=1
		poses[local.randi()%6].append(Transform3D(Basis(Vector3.UP,local.randf()*TAU).scaled(Vector3(s*1.3,s*(.6+local.randf()*.5),s)),Vector3(x,y,z)))
		if coast(x,z)<-.3: _sea_rocks.append(Vector3(x,s*.85,z))
		elif s>1.6: solid(Vector3(x,y+s*.35,z),Vector3(s,s*.7,s*.9))
	# Up the shore: broken lava, thinning out toward the fields.
	for i in 420:
		var px:=local.randf_range(-80.0,80.0)
		var pz:=local.randf_range(-10.0,34.0)
		var d:=coast(px,pz)
		if d<1.0 or d>22.0 or shelf(px,pz)>.05: continue
		if absf(px)<4.0 and pz<POINT_Z+12.0: continue
		if local.randf()>1.0-smoothstep(4.0,22.0,d)*.8: continue
		var s:=local.randf_range(.4,1.5)*(1.0-smoothstep(10.0,22.0,d)*.5)
		if _coast_kit and _kit_covers(px,pz,s*.6):
			local.randi(); local.randf()
			coast_rocks_left+=1
			continue
		coast_rocks_laid+=1
		var py:float=height(px,pz)
		poses[local.randi()%6].append(Transform3D(Basis(Vector3.UP,local.randf()*TAU).scaled(Vector3(s*1.2,s*.85,s)),Vector3(px,py-s*.15,pz)))
		if s>1.0: solid(Vector3(px,py+s*.2,pz),Vector3(s,s*.5,s*.9))
	var m:=RockKit.stone_material(Color('19191b'),.35,1.0,.45,'dark_rock')
	if _basalt_ready():
		var rocks:Array=_basalt.meshes
		var mats:Dictionary=_basalt.mats
		for k in 6: _basalt_boulder_batch('Shore%d'%k,rocks[k],seated(poses[k],SEAT),mats['boulder_%d'%k])
	else:
		for k in 6: batch(_shapes[k],seated(poses[k],SEAT),m)

## The mirror camera is below its fixed y=0 plane. A completely buried
## boulder can occlude it even in open water. Fail closed on tilted water
## planes and subtract the greatest possible swell (and swash, if enabled).
## Jeju's tide stages affect fishing, not the water plane's elevation.
func _basalt_mirror_floor()->float:
	var air:Dictionary=look.get('air',{})
	var rest=air.get('water_at',Vector3.ZERO)
	var up:float=global_basis.y.y
	if not rest is Vector3 or up<=0.0 or not is_zero_approx(global_basis.x.y) or not is_zero_approx(global_basis.z.y):
		return -INF
	# Swell.gdshaderinc: the absolute weighted sum is at most 1, and
	# noise is in [0,1]. The vertex stage moves the plane; WaterReal's
	# fragment swash can expose up to a further `swash` metres at the edge.
	var wave:=maxf(float(air.get('swell',JEJU_SWELL)),0.0)*(SWELL_MIX.x+SWELL_MIX.y)*(SWELL_WEIGHT.x+SWELL_WEIGHT.y+SWELL_WEIGHT.z)
	var swash_max:=maxf(float(_shore_spec().get('swash',0.0)),0.0)
	var rest_y:float=(global_transform*rest).y
	return minf(0.0,rest_y-maxf(up,1.0)*wave-swash_max)-MIRROR_DRY_MARGIN

## Only the baked basalt scatter calls this. A world-transformed mesh box
## bounds every static vertex including imported LODs, not merely the pivot.
## Keep a stone in the mirror unless its entire box clears the lowest water.
## The exact meshes, materials and transforms still go to the main camera.
func _basalt_boulder_batch(label:String,geo:Mesh,poses:Array,mat:Material)->void:
	if poses.is_empty(): return
	var reflected:=[]
	var main_only:=[]
	var local_box:=geo.get_aabb()
	var world_from_map:=global_transform
	var floor:=_basalt_mirror_floor()
	for xf:Transform3D in poses:
		if ((world_from_map*xf)*local_box).end.y<floor: main_only.append(xf)
		else: reflected.append(xf)
	if not reflected.is_empty():
		var node:MultiMeshInstance3D=batch(geo,reflected,mat)
		node.name='JejuBasalt%sMirrored'%label
	if not main_only.is_empty():
		var buried:MultiMeshInstance3D=batch(geo,main_only,mat)
		buried.name='JejuBasalt%sMainOnly'%label
		# The existing water layer is visible to the player, not to the
		# planar mirror's layer-1 camera. The bed, casts and solids stay put.
		buried.layers=2

## Each yeo: a stack of big black rocks standing out of the swell.
func yeo_rocks():
	var local:=RandomNumberGenerator.new()
	local.seed=64094
	var poses=[[],[],[],[],[],[]]
	for r in YEO:
		for k in 6:
			var a:=k*TAU/6.0+local.randf()*.7
			var rr:=local.randf_range(.3,2.0)
			var s:=local.randf_range(1.8,3.6)*(1.25 if k==0 else 1.0)
			var y:=local.randf_range(-.5,.2)+(.5 if k==0 else 0.0)
			if scanned: y+=.55
			poses[local.randi()%6].append(Transform3D(Basis(Vector3.UP,local.randf()*TAU).scaled(Vector3(s,s*(.8+local.randf()*.5),s*.9)),Vector3(r.x+cos(a)*rr,y,r.z+sin(a)*rr)))
	var m:=RockKit.stone_material(Color('151517'),.45,1.0,.0,'dark_rock')
	if _basalt_ready():
		var rocks:Array=_basalt.meshes
		var mats:Dictionary=_basalt.mats
		for k in 6: _basalt_boulder_batch('Yeo%d'%k,rocks[k],seated(poses[k],.0),mats['boulder_%d'%k])
	else:
		for k in 6: batch(_shapes[k],seated(poses[k],.0),m)

## Place each rock independently on the actual ground, then derive its
## water mask and static collision from its rendered triangles.
func coast_kit()->void:
	if not _coast_kit: return
	for piece in _coast_nodes:
		_kit_seat(piece)
		add_child(piece)
		piece.add_to_group(&'coast_kit')
		var kind:String=piece.get_meta(&'coast_kind')
		if kind=='end': piece.add_to_group(&'coast_kit_ends')
		for mesh:MeshInstance3D in piece.find_children('*','MeshInstance3D',true,false):
			mesh.material_override=_coast_material
			mesh.set_instance_shader_parameter('water_level',0.0)
			mesh.set_instance_shader_parameter('wet_reach',.25)
			mesh.visibility_range_end=300.0 if kind=='end' else 400.0
		var rim:=_kit_section(piece,0.0)
		if not rim[1].is_empty(): _kit_rims.append(rim)
		if piece.get_meta(&'coast_solid'):
			piece.set_meta(&'hull',_rock_surface(piece))

## Static concave bodies follow the same rigid frame and rendered triangles.
## The west End0 body therefore retains its proven dry undercut. There is no
## bounding slab, box, or convex wall spanning the gaps between the masses.
func _rock_surface(piece:Node3D)->StaticBody3D:
	var body:=StaticBody3D.new()
	body.name=str(piece.name)+'Hull'
	body.position=piece.position
	add_child(body)
	var local:=body.global_transform.affine_inverse()
	var faces:=PackedVector3Array()
	for mesh:MeshInstance3D in piece.find_children('*','MeshInstance3D',true,false):
		faces.append_array((local*mesh.global_transform)*mesh.mesh.get_faces())
	var shape:=ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var col:=CollisionShape3D.new()
	col.shape=shape
	body.add_child(col)
	return body

## Stage every required mesh before culling any original stone. If an asset
## is missing, leave the procedural shore unmodified.
func _coast_load()->bool:
	var kit=load('res://maps/photoreal/NatureKit.gd')
	if kit==null or not ResourceLoader.exists(DESKTOP_COAST): return false
	_coast_material=load(DESKTOP_COAST) as ShaderMaterial
	if _coast_material==null or _coast_material.shader==null: return false
	var turn:=Basis(Vector3.UP,BASALT_FRAME.y)
	var frame:=Transform3D(turn,Vector3(BASALT_FRAME.x,0,BASALT_FRAME.z))
	var plan:Array=[]
	for i in BASALT_MASSES.size():
		var row:Array=BASALT_MASSES[i]
		var pose:=frame*Transform3D(Basis.from_euler(row[2])*Basis.from_scale(row[3]),row[1])
		plan.append(['JejuMass%d'%i,row[0],0.0,pose,'mass',true])
	for i in STACKS.size():
		var at:Vector3=STACKS[i]
		var pose:=Transform3D(Basis(Vector3.UP,1.3+2.1*i),Vector3(at.x,0,at.z))
		plan.append(['JejuStack%d'%i,'jeju_stack_a' if i==0 else 'jeju_stack_b',at.y,pose,'stack',true])
	for i in WEST_ENDS.size():
		var row:Array=WEST_ENDS[i]
		var pose:=frame*Transform3D(Basis(Vector3.UP,row[4]),Vector3(row[1],0,row[2]))
		plan.append(['JejuEnd%d'%i,row[0],row[3],pose,'end',float(row[3])>=.9])
	for i in EAST_CHIPS.size():
		var row:Array=EAST_CHIPS[i]
		var pose:=frame*Transform3D(Basis.from_euler(row[2])*Basis.from_scale(row[3]),row[1])
		plan.append(['JejuEnd%d'%(WEST_ENDS.size()+i),row[0],0.0,pose,'end',i==0])
	for row in plan:
		var piece:Node3D
		if row[1]!=coast_kit_drop and kit.has(row[1]): piece=kit.piece(row[1],row[2])
		if piece!=null:
			var pose:Transform3D=row[3]
			if row[2]>0.0: pose.basis*=Basis.from_scale(piece.scale)
			piece.transform=pose
			piece.name=row[0]
			piece.set_meta(&'coast_kind',row[4])
			piece.set_meta(&'coast_solid',row[5])
			_coast_nodes.append(piece)
			var outline:=_kit_footprint(piece)
			if outline.size()>=3:
				_kit_footprints.append(outline)
				continue
		for loaded in _coast_nodes: loaded.free()
		_coast_nodes.clear()
		_kit_footprints.clear()
		return false
	return true

## Before seating we only need the horizontal occupied space. The root and
## every mesh may be rotated and scaled, so take the complete projected hull.
func _kit_footprint(piece:Node3D)->PackedVector2Array:
	var projected:=PackedVector2Array()
	for mesh:MeshInstance3D in piece.find_children('*','MeshInstance3D',true,false):
		if mesh.mesh==null or mesh.mesh.get_surface_count()==0: continue
		var xf:=mesh.transform
		var parent:=mesh.get_parent() as Node3D
		while parent!=piece:
			xf=parent.transform*xf
			parent=parent.get_parent() as Node3D
		xf=piece.transform*xf
		for p in mesh.mesh.get_faces():
			var q:=xf*p
			projected.append(Vector2(q.x,q.z))
	return Geometry2D.convex_hull(projected) if projected.size()>=3 else projected

## Seat each independent mass on the ground mesh, not on another rock or
## an arbitrary flat water plane. Its lowest four sides still have support.
func _kit_seat(piece:Node3D)->void:
	var sink:=0.0
	for foot in kit_feet(piece):
		sink=maxf(sink,foot.y-drawn_height(foot.x,foot.z)+.05)
	piece.position.y-=sink

## Where the water's surface (y level) cuts a piece: its outline there, as
## [edges, sides]. edges holds two points, (x, z) in the place's space, for
## each triangle the surface crosses (where two of its edges cross it), and
## sides one number for each: +1 where the rock's outward face there looks
## toward +x, -1 toward -x, for _kit_inside (the triangle's own face, turned
## the way its smooth normals point, so a rounded edge cannot flip it).
func _kit_section(piece:Node3D,level:float)->Array:
	var edges:=PackedVector2Array()
	var sides:=PackedFloat32Array()
	for mesh:MeshInstance3D in piece.find_children('*','MeshInstance3D',true,false):
		var xf:=mesh.global_transform
		for surface in mesh.mesh.get_surface_count():
			var arrays:=mesh.mesh.surface_get_arrays(surface)
			var points:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
			var order:=PackedInt32Array()
			if arrays[Mesh.ARRAY_INDEX]!=null: order=arrays[Mesh.ARRAY_INDEX]
			var count:=order.size() if not order.is_empty() else points.size()
			for t in range(0,count-2,3):
				var corner:Array[Vector3]=[]
				var smooth:=Vector3.ZERO
				for e in 3:
					var v:int=order[t+e] if not order.is_empty() else t+e
					corner.append(xf*points[v])
					smooth+=xf.basis*normals[v]
				var flat:=(corner[1]-corner[0]).cross(corner[2]-corner[0])
				var out:float=flat.x if flat.dot(smooth)>=0.0 else -flat.x
				var cut:=PackedVector2Array()
				for e in 3:
					var a:=corner[e]
					var b:=corner[(e+1)%3]
					if (a.y-level)*(b.y-level)<0.0:
						var q:=a.lerp(b,(level-a.y)/(b.y-a.y))
						cut.append(Vector2(q.x,q.z))
				if cut.size()==2:
					edges.append_array(cut)
					sides.append(signf(out))
	return [edges,sides]

## Whether p lies inside an outline from _kit_section: walking from p toward
## +x, each edge crossed on the way out of the rock counts +1 and each on
## the way in -1; inside when they come to more than 0 (so a notch in the
## outline stays open water, and two lumps that overlap are still rock).
static func _kit_inside(p:Vector2,outline:Array)->bool:
	var edges:PackedVector2Array=outline[0]
	var sides:PackedFloat32Array=outline[1]
	var turns:=0.0
	for i in sides.size():
		var a:=edges[i*2]
		var b:=edges[i*2+1]
		if (a.y-p.y)*(b.y-p.y)<0.0 and a.x+(p.y-a.y)/(b.y-a.y)*(b.x-a.x)>p.x:
			turns+=sides[i]
	return turns>0.0

## Casts hit only the real sections at the water plane. A dry overhang or
## the notch between individual basalts cannot fill open water with a box.
func _kit_blocks(target:Vector3)->bool:
	for outline in _kit_rims:
		if _kit_inside(Vector2(target.x,target.z),outline): return true
	return false

## Omit a legacy scatter stone only near an actual new rock footprint,
## rather than clearing the coast to a long rectangular runway.
func _kit_covers(x:float,z:float,reach:float)->bool:
	var p:=Vector2(x,z)
	for outline in _kit_footprints:
		if Geometry2D.is_point_in_polygon(p,outline): return true
		for i in range(outline.size()-1):
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p,outline[i],outline[i+1]))<=reach: return true
	return false

## White water: foam rings round each yeo and round the rocks standing in the
## sea, and a band of surf along the whole waterline, all pulsing with the
## swell, plus spray thrown up where the biggest seas hit.
func surf():
	var foam:=shaded('res://maps/Foam.gdshader',{'length_m':30.0,'strength':1.0})
	for r in YEO:
		var o=draw_mesh(self,RockKit.foam_ring(2.6,1.6,40,r.x),Vector3(r.x,.06,r.z),foam)
		o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# On the photoreal tier the water's own lapping edge rings every rock
	# and runs along the coast; only the yeo keep their white water.
	if scanned:
		for r in YEO: add_child(RockKit.spray(Vector3(r.x,.6,r.z),2.4))
		return
	var small:=shaded('res://maps/Foam.gdshader',{'length_m':8.0,'strength':.8})
	for r in _sea_rocks:
		var o=draw_mesh(self,RockKit.foam_ring(r.y*.7,.9,20,r.x*1.7),Vector3(r.x,.05,r.z),small)
		o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The surf band follows the waterline, seaward, along the whole coast.
	var pts:=PackedVector3Array()
	var outs:=PackedVector3Array()
	var x:=-90.0
	while x<=90.0:
		var z:=zline(x)
		var slope:=zline(x+.5)-zline(x-.5)
		pts.append(Vector3(x,.05,z+.2))
		outs.append(Vector3(slope,0,-1.0).normalized())
		x+=1.0
	var band=draw_mesh(self,RockKit.foam_band(pts,outs,2.4),Vector3.ZERO,shaded('res://maps/Foam.gdshader',{'length_m':40.0,'strength':.85}))
	band.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for r in YEO: add_child(RockKit.spray(Vector3(r.x,.6,r.z),2.4))
	add_child(RockKit.spray(Vector3(-4.5,.4,POINT_Z+1.0),1.6))
	add_child(RockKit.spray(Vector3(5.0,.4,POINT_Z+1.5),1.4))

## Jeju's dry-stone walls (batdam): loose black stones piled with gaps of
## light between them, winding round the fields and climbing the slope.
func stone_walls():
	var local:=RandomNumberGenerator.new()
	local.seed=64092
	var poses=[[],[],[],[],[],[]]
	for wall in 5:
		var z0:=28.0+wall*9.0
		var x:=-75.0
		while x<75.0:
			var z:=z0+4.0*sin(x*.05+wall)+2.0*sin(x*.13+wall*2.0)
			# Gates where a field opens to the track.
			if fposmod(x+wall*17.0,30.0)>2.6:
				for layer in 3:
					var s:=local.randf_range(.34,.52)*(1.0-layer*.12)
					var y:float=height(x,z)+s*.3+layer*.33
					var axis:=Vector3(local.randf()-.5,local.randf()-.5,local.randf()-.5).normalized()
					poses[local.randi()%6].append(Transform3D(Basis(axis,local.randf()*TAU).scaled(Vector3.ONE*s),
						Vector3(x+local.randf_range(-.1,.1),y,z+local.randf_range(-.08,.08))))
			x+=.42
		# The wall blocks the way, gates and all but the gaps.
		var wx:=-75.0
		while wx<75.0:
			if fposmod(wx+wall*17.0,30.0)>3.0:
				var wz:=z0+4.0*sin(wx*.05+wall)+2.0*sin(wx*.13+wall*2.0)
				solid(Vector3(wx,height(wx,wz)+.5,wz),Vector3(1.0,1.0,.5))
			wx+=1.0
	var m:=RockKit.stone_material(Color('25262a'),-5.0,1.0,.55,'dark_rock')
	if _basalt_ready():
		# Photoreal tier: small baked basalt stones, cheaper than the procedural
		# rock and with the same porous face as the boulders.
		var stones:Array=_basalt.stones
		var mats:Dictionary=_basalt.mats
		for k in 6: batch(stones[k%2],poses[k],mats['stone_%d'%(k%2)])
	else:
		for k in 6: batch(_shapes[k],poses[k],m)

## Grass and low shrubs in the fields, silver grass along the walls, and a
## few windbent trees further up.
func fields():
	if scanned:
		_fields_scanned()
		return
	var local:=RandomNumberGenerator.new()
	local.seed=64095
	var grass=[]
	var silver=[]
	for i in 6000:
		var x:=local.randf_range(-80.0,80.0)
		var z:=local.randf_range(10.0,80.0)
		if coast(x,z)<16.0: continue
		var p:=Vector3(x,height(x,z),z)
		if local.randf()<.18:
			silver.append(Transform3D((Basis(Vector3.UP,local.randf()*TAU)*Basis(Vector3.RIGHT,local.randf()*.3)).scaled(Vector3.ONE*local.randf_range(.9,1.6)),p+Vector3(0,.4,0)))
		else:
			grass.append(Transform3D((Basis(Vector3.UP,local.randf()*TAU)*Basis(Vector3.RIGHT,local.randf()*.4)).scaled(Vector3.ONE*local.randf_range(.4,.8)),p+Vector3(0,.2,0)))
	reeds(grass,'5d6f34','9aa15a')
	reeds(silver,'9c9a7a','e6e0c8',.02,.7)
	var plants:=['shrub_01','shrub_02','shrub_03','shrub_04']
	for i in 70:
		var x:=local.randf_range(-70.0,70.0)
		var z:=local.randf_range(14.0,70.0)
		if coast(x,z)<12.0: continue
		scenery(plants[i%plants.size()],Vector3(x,height(x,z)-.05,z),local.randf_range(.8,1.8),local.randf()*TAU,90)
	var trees=[]
	for i in 40:
		var x:=local.randf_range(-80.0,80.0)
		var z:=local.randf_range(40.0,90.0)
		var h:=local.randf_range(5.0,9.0)
		trees.append(Transform3D(Basis(Vector3.UP,local.randf()*TAU).scaled(Vector3.ONE*h),Vector3(x,height(x,z)-.3,z)))
	crowns(trees,Vector3(.6,.72,.62),[0,1],'3f3328')

## Ground cover follows the lee of the batdam, not the basalt shelf or
## the wall footprint. Give each gate a clear approach on both sides.
func _fields_scanned():
	var wetland=load('res://maps/photoreal/Wetland.gd')
	var local:=RandomNumberGenerator.new()
	local.seed=64195
	var field_grass:Array=[]
	var silver:Array=[]
	for wall in 5:
		for i in 30:
			var centre:=lerpf(-72.0,72.0,(float(i)+local.randf()*.8)/30.0)
			var lee:=local.randf_range(1.7,4.0)
			for k in local.randi_range(3,6):
				var x:=centre+local.randf_range(-1.6,1.6)
				var z:=28.0+wall*9.0+4.0*sin(x*.05+wall)+2.0*sin(x*.13+wall*2.0)+lee+local.randf_range(-.38,.38)
				if not _field_root(x,z,1.45): continue
				var y:=drawn_height(x,z)
				if k==0 and lee<2.8:
					var scale:=local.randf_range(.48,.70)
					var b:=Basis(Vector3.UP,local.randf()*TAU).scaled(Vector3(scale,scale*.96,scale))
					silver.append(Transform3D(b,Vector3(x,y-.05,z)))
				else:
					var b:=Basis(Vector3.UP,local.randf()*TAU).scaled(Vector3.ONE*local.randf_range(.56,.92))
					field_grass.append(Transform3D(b,Vector3(x,y-.045,z)))
	wetland.batch_cover(self,'grass',field_grass,114.0)
	wetland.batch_cover(self,'reeds_b',silver,96.0)
	var shrubs:=['shrub_01','shrub_02','shrub_03','shrub_04']
	for i in 54:
		var x:=local.randf_range(-68.0,68.0)
		var z:=local.randf_range(29.0,71.0)
		if not _field_root(x,z,2.4): continue
		var p:=Vector3(x,drawn_height(x,z)-.04,z)
		scenery(shrubs[i%shrubs.size()],p,local.randf_range(.68,1.28),local.randf()*TAU,84)
	var trees:Array=[]
	for i in 38:
		var x:=local.randf_range(-75.0,75.0)
		var z:=local.randf_range(53.0,91.0)
		if not _field_root(x,z,3.9): continue
		var h:=local.randf_range(4.6,7.7)
		# Slight lean inland; a broken windbreak rather than even orchard rows.
		var b:=Basis(Vector3.RIGHT,local.randf_range(.05,.15))*Basis(Vector3.UP,local.randf()*TAU)
		trees.append(Transform3D(b.scaled(Vector3(h*.84,h,h)),Vector3(x,drawn_height(x,z)-.16,z)))
	crowns(trees,Vector3(.6,.72,.62),[0,1],'3f3328')
	for mat in load('res://maps/photoreal/NatureKit.gd').foliage_materials(): windy(mat)

func _field_root(x:float,z:float,wall_clearance:float)->bool:
	if coast(x,z)<25.0 or shelf(x,z)>.02 or drawn_height(x,z)<2.0: return false
	if absf(x)<6.0: return false
	for wall in 5:
		var wz:=28.0+wall*9.0+4.0*sin(x*.05+wall)+2.0*sin(x*.13+wall*2.0)
		var d:=absf(z-wz)
		var along:=fposmod(x+wall*17.0,30.0)
		if d<wall_clearance or (d<6.6 and (along<4.8 or along>28.2)): return false
	var slope:=Vector2(drawn_height(x+.75,z)-drawn_height(x-.75,z),
		drawn_height(x,z+.75)-drawn_height(x,z-.75)).length()/1.5
	return slope<.43

## The next point west carries a small white harbour light.
func light():
	var at:=Vector3(LIGHT.x,0,zline(LIGHT.x)+1.5)
	var y:float=height(at.x,at.z)
	var white=paint('f1efe9',.5)
	var tower:=lathe([Vector2(1.3,0),Vector2(1.1,1.0),Vector2(.95,6.5),Vector2(1.15,6.7),Vector2(1.15,7.0),Vector2(.7,7.1),Vector2(.7,8.1),Vector2(.0,8.6)],16,white)
	draw_mesh(self,tower,Vector3(at.x,y-.2,at.z),white)
	var lamp:=CylinderMesh.new()
	lamp.top_radius=.6
	lamp.bottom_radius=.6
	lamp.height=.9
	draw_mesh(self,lamp,Vector3(at.x,y+7.6,at.z),glow('ffd9a0',.8))
	var band:=CylinderMesh.new()
	band.top_radius=1.02
	band.bottom_radius=1.08
	band.height=.6
	draw_mesh(self,band,Vector3(at.x,y+3.4,at.z),paint('2f6db5',.5))

## Divers' orange floats with net bags, riding the swell off the point.
func diver_floats():
	for at in [Vector3(-9,0,-22),Vector3(-12.5,0,-25.5),Vector3(18,0,-15)]:
		var root:=Node3D.new()
		add_child(root)
		root.position=at
		var ball=SphereMesh.new()
		ball.radius=.32
		ball.height=.6
		draw_mesh(root,ball,Vector3(0,.05,0),paint('f06a1e',.5))
		var pole=CylinderMesh.new()
		pole.top_radius=.012
		pole.bottom_radius=.012
		pole.height=1.1
		draw_mesh(root,pole,Vector3(0,.6,0),paint('d9d6cc',.6))
		var bag=SphereMesh.new()
		bag.radius=.22
		bag.height=.38
		draw_mesh(root,bag,Vector3(.35,-.1,.1),paint('2a4a3c',.8))
		float_on_water(root,1.0)

## Two boats working the reef further out, riding the swell.
func boats():
	var a:=boat('fishing','2f5f9e')
	a.position=Vector3(-70,0,-120)
	a.rotation.y=1.1
	float_on_water(a,1.0)
	var b:=boat('fishing','b83a33')
	b.position=Vector3(55,0,-150)
	b.rotation.y=-.6
	float_on_water(b,1.0)

## A bait bucket, a cool box and boots on the shelf.
func gear():
	prop('bucket',Vector3(-1.9,LEDGE_TOP,POINT_Z+5.4),.4)
	var cooler=BoxMesh.new()
	cooler.size=Vector3(.66,.42,.42)
	draw_mesh(self,cooler,Vector3(2.2,LEDGE_TOP+.21,POINT_Z+6.2),paint('2f6fb0',.5))
	solid(Vector3(2.2,LEDGE_TOP+.21,POINT_Z+6.2),Vector3(.66,.42,.42))
	scenery('rubber_boots',Vector3(-2.6,LEDGE_TOP,POINT_Z+6.6),.36,.6)

## Gulls on the wind, cormorants low over the yeo, spray drifting off the
## rocks, and fish breaking over the drop-off.
func life():
	flock(Vector3(0,18,-20),26,6,1.0,Color('efeeea'),Color('2b2b2e'),5.0)
	flock(Vector3(-10,4,-30),14,3,1.2,Color('202224'),Color('101112'),6.5)
	drift('motes',Vector3(0,1.2,-12),Vector3(20,1.5,10),40,{'blink':0.0,'color':Color('f4fbff'),'size':.02,'wander':1.0,'rise':.4,'strength':.4})
	fish_rises(scan_rise_spots(50,3.0,-3.0),6.0,.4,Color('4a5d66'))
