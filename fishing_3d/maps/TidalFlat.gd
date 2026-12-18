extends 'res://maps/MapBase.gd'
## 노을 갯골: a tidal creek winding out across a West Sea mudflat at sunset,
## at mid tide. The angler stands on the concrete apron of a small sluice in
## the sea dike, at the head of the creek, and casts down the channel. Either
## side of the channel the wet mud lies just above the water, cut by rills and
## dotted with rows of old laver stakes; red seepweed reddens the salt marsh
## along the dike, a small fishing boat lies tilted on the mud waiting for the
## flood, and low islands stand far out on the horizon. Gulls and herons work
## the flats, and mullet roll in the creek.

## The creek's head under the apron, and where the flats meet the open sea.
const HEAD_Z:=20.0
const SEA_Z:=-150.0
## The sluice apron the angler stands on.
const FRONT:=17.0
const APRON_TOP:=1.1
## The dike crest behind the apron.
const DIKE_TOP:=3.2

func _init():
	super()
	walk_radius=60.0

## Centre line of the creek, meandering more as it nears the sea, 0 at the head.
static func cx(z:float)->float:
	return _wander(z)-_wander(HEAD_Z)
static func _wander(z:float)->float:
	return 6.0*sin(z*.03)+2.5*sin(z*.085+1.3)
## Half width of the creek: narrow at the sluice, opening seaward.
static func half_width(z:float)->float:
	return 6.5+.07*maxf(0.0,HEAD_Z-z)

## Signed distance from the creek's bank, water negative; the head is rounded.
static func creek(x:float,z:float)->float:
	if z>HEAD_Z:
		return Vector2(x-cx(HEAD_Z),z-HEAD_Z).length()-half_width(HEAD_Z)
	return absf(x-cx(z))-half_width(z)

static func shore_at(x:float,z:float)->float:
	return minf(creek(x,z),z-SEA_Z)

func shore(x,z):
	return shore_at(x,z)

func height(x,z):
	var d:=shore_at(x,z)
	if d<0.0:
		# A muddy V: steep banks, a soft bed 3 m down in the middle.
		var depth:=minf(3.2,-d*.55)
		return -(.25+depth+noise.get_noise_2d(x*.35,z*.35)*.15)
	# The flat: barely above the water, wettest by the creek, drying inland.
	var h:=.05+.18*smoothstep(0.0,40.0,d)
	# Shallow rills draining into the creek, and soft ripples in the mud.
	var rill:=absf(sin(x*.11+z*.02+noise.get_noise_2d(x*.2,z*.2)*2.0))
	h-=.06*(1.0-smoothstep(.0,.12,rill))*smoothstep(1.0,4.0,d)
	h+=noise.get_noise_2d(x*1.3,z*1.3)*.025
	# The dike behind the sluice: a stone face up to a level crest road.
	if z>22.0:
		var rise:=smoothstep(22.0,30.0,z)*DIKE_TOP
		var back:=smoothstep(38.0,44.0,z)*(DIKE_TOP-1.0)
		h=maxf(h,rise-back)
	return h

func ground_color(x,z)->Color:
	var d:=shore_at(x,z)
	var n:=noise.get_noise_2d(x*2.2,z*2.2)
	# Alpha 0 is the mud texture: creek bed, flats and marsh.
	if d<0.0:
		var bed:=Color('5a5045').lerp(Color('3f3832'),clampf(-d/5.0,0.0,1.0))
		return Color(bed.r,bed.g,bed.b,0)
	var wet:=Color('5f564b').lerp(Color('857766'),smoothstep(0.0,40.0,d))*(.94+.08*n)
	# Seepweed reddens the higher marsh near the dike.
	var marsh:=smoothstep(6.0,16.0,z)*smoothstep(8.0,20.0,d)
	wet=wet.lerp(Color('8e4a3c'),marsh*.55*(.7+.3*n))
	if z>22.0:
		var stone:=Color('a9a59a')*(.95+.06*n)
		var c:=wet.lerp(stone,smoothstep(22.0,26.0,z))
		return Color(c.r,c.g,c.b,smoothstep(22.0,26.0,z))
	return Color(wet.r,wet.g,wet.b,0)

func spawn()->Dictionary:
	return {'position':Vector3(0,APRON_TOP+.04,19.2),'yaw':0.0,'pitch':-.14}
func reset_point()->Dictionary:
	return spawn()
func cast_blocked(target:Vector3)->bool:
	# Under the apron and against the sluice wall.
	if absf(target.x)<3.6 and target.z>FRONT-.5: return true
	# The boat on the mud and the stake rows are on the flat, so they never
	# sit on castable water.
	return false
func ambience()->Dictionary:
	return {'birds':-22.0,'wind':-20.0,'shore':-14.0,
		'birds_stream':'res://maps/audio/gulls.ogg','shore_stream':'res://maps/audio/lapping.ogg'}

func _ready():
	_seed_construction(52101)
	noise.seed=5210
	noise.frequency=.05
	set_wind(Vector2(.7,.7),.45)
	ground(200,1.2,preload('res://assets/materials/brown_mud_leaves_01_diff.webp'),preload('res://assets/materials/brown_mud_leaves_01_nor.webp'),.22,.45,
		[preload('res://assets/materials/brown_mud_leaves_01_diff.webp'),preload('res://assets/materials/brown_mud_leaves_01_nor.webp'),.3,1.1])
	sluice()
	dike()
	stakes()
	marsh()
	stranded_boat()
	weather({
		'horizon':Vector3(1.0,.74,.52),'zenith':Vector3(.32,.42,.66),
		'cloud_light':Vector3(1.0,.78,.58),'cloud_dark':Vector3(.56,.46,.52),'cover':Vector2(.28,.64),
		'ambient':Color('d4bfa6'),'ambient_energy':.74,
		'fog':.0045,'fog_sky':.5,'fog_color':Color('d0b394'),'sun_scatter':.3,
		'sun_angle':Vector3(-10,168,0),'sun_color':Color('ffb877'),'sun_energy':1.15,
		'deep':Vector3(.05,.06,.06),'shallow':Vector3(.11,.11,.1),
		'reflect_far':Vector3(.78,.64,.52),'reflect_near':Vector3(.5,.46,.42),
		'murk':.9,'water_size':600.0,
		'tonemap':Environment.TONE_MAPPER_FILMIC,'exposure':1.05,'white':5.0,'bloom':.3,'bloom_threshold':.9,
		'mirror_far':1600.0,
	})
	# Low islands far out on the flats, and the coast curving away behind.
	ridges(Vector3(0,0,0),300,-PI*.82,-PI*.18,16,'5a5a60',.45,140,4.0)
	ridges(Vector3(0,0,0),230,PI*.12,PI*.88,30,'52604a',.55,120,7.0)
	life()

## The sluice: a concrete apron over the creek head, its gate housing in the
## dike, and a painted rail along the apron's sides.
func sluice():
	var concrete=surface('concrete_wall_004',.35,Color('cfcbc1'))
	var deck=surface('concrete_floor_worn_001',.3,Color('c9c3b6'))
	# Apron: walkable top and a body down into the creek bed.
	slab(Transform3D(Basis(),Vector3(0,APRON_TOP-.1,(FRONT+28.0)*.5)),Vector3(7.2,.2,28.0-FRONT),deck)
	slab(Transform3D(Basis(),Vector3(0,(APRON_TOP-4.0)*.5-.1,(FRONT+28.0)*.5)),Vector3(7.2,APRON_TOP+3.8,28.0-FRONT),concrete,false)
	# Gate housing at the back: two piers and a beam with a winch house.
	for side in [-1.0,1.0]:
		slab(Transform3D(Basis(),Vector3(side*3.0,APRON_TOP+1.3,25.6)),Vector3(1.0,2.6,1.6),concrete)
	slab(Transform3D(Basis(),Vector3(0,APRON_TOP+2.75,25.6)),Vector3(7.0,.5,1.8),concrete,false)
	slab(Transform3D(Basis(),Vector3(0,APRON_TOP+3.65,25.6)),Vector3(3.0,1.3,1.6),paint('d8d2c4',.8),false)
	var gate=BoxMesh.new()
	gate.size=Vector3(5.0,2.4,.12)
	draw_mesh(self,gate,Vector3(0,APRON_TOP+1.2,26.3),paint('3d5b6e',.55,.4))
	# Rails on both sides, as on a working sluice.
	var post=CylinderMesh.new()
	post.top_radius=.03
	post.bottom_radius=.03
	post.height=1.0
	var posts=[]
	var z:=FRONT+.3
	while z<24.5:
		for side in [-1.0,1.0]:
			posts.append(Transform3D(Basis(),Vector3(side*3.5,APRON_TOP+.5,z)))
		z+=1.6
	batch(post,posts,paint('e2c23a',.5,.2))
	for side in [-1.0,1.0]:
		var bar=BoxMesh.new()
		bar.size=Vector3(.06,.06,24.5-FRONT)
		draw_mesh(self,bar,Vector3(side*3.5,APRON_TOP+1.0,(FRONT+24.5)*.5),paint('e2c23a',.5,.2))
		solid(Vector3(side*3.5,APRON_TOP+.5,(FRONT+24.5)*.5),Vector3(.1,1.0,24.5-FRONT))
	# A bucket and a cool box where an angler left them.
	prop('bucket',Vector3(-2.4,APRON_TOP,20.6),.5)
	scenery('plastic_crate_01',Vector3(2.5,APRON_TOP,21.4),.55,.3,60)

## The sea dike running away either side, faced with stone, with a crest road.
func dike():
	var face=stone(Color('9e998d'))
	for side in [-1.0,1.0]:
		var length:=110.0
		var mid:float=side*(4.0+length*.5)
		slab(Transform3D(Basis(Vector3.RIGHT,-.34),Vector3(mid,DIKE_TOP*.5-.1,26.0)),Vector3(length,.4,9.0),face,false)
		slab(Transform3D(Basis(),Vector3(mid,DIKE_TOP-.05,33.0)),Vector3(length,.1,6.0),surface('asphalt_02',.25,Color('8a8782')),false)
## Rows of old laver stakes standing out of the mud on both flats.
func stakes():
	var local:=RandomNumberGenerator.new()
	local.seed=52101
	var pole=CylinderMesh.new()
	pole.top_radius=.045
	pole.bottom_radius=.06
	pole.height=1.6
	var poses=[]
	# Seven rows keep the furthest (z -104) on the terrain mesh, which ends at 120.
	for row in 7:
		var side:=-1.0 if row%2==0 else 1.0
		var z0:=-20.0-row*14.0
		var x0:=cx(z0)+side*(half_width(z0)+6.0+local.randf_range(0.0,10.0))
		for k in 26:
			var x:=x0+side*k*1.4
			var z:=z0+local.randf_range(-.3,.3)
			if creek(x,z)<1.5: continue
			var tilt:=Basis(Vector3(local.randf_range(-1,1),0,local.randf_range(-1,1)).normalized(),local.randf_range(0,.12))
			poses.append(Transform3D(tilt,Vector3(x,height(x,z)+.55,z)))
	batch(pole,poses,material(PLANKS[6]))

## Red seepweed on the high marsh along the dike, and a
## few grasses where the mud dries.
func marsh():
	var local:=RandomNumberGenerator.new()
	local.seed=52102
	# Seepweed grows in low succulent clumps: squashed low-poly domes, two
	# reds so the marsh does not read as one flat colour.
	var clump=SphereMesh.new()
	clump.radial_segments=7
	clump.rings=3
	clump.radius=.5
	clump.height=.6
	var reds=[[],[]]
	var patches:=0
	while patches<170:
		var cxp:=local.randf_range(-70.0,70.0)
		var czp:=local.randf_range(-12.0,22.0)
		if shore_at(cxp,czp)<4.0 or (absf(cxp)<5.0 and czp>12.0): continue
		if local.randf()>smoothstep(-8.0,18.0,czp): continue
		patches+=1
		var spread:=local.randf_range(1.0,2.6)
		for k in 36:
			var x:=cxp+local.randfn(0.0,spread*.5)
			var z:=czp+local.randfn(0.0,spread*.5)
			if shore_at(x,z)<3.0: continue
			var r:=local.randf_range(.1,.22)
			var bs:=Basis(Vector3.UP,local.randf()*TAU).scaled(Vector3(r*1.3,r*.6,r))
			reds[k%2].append(Transform3D(bs,Vector3(x,height(x,z)+r*.1,z)))
	batch(clump,reds[0],paint('6a2723',.9))
	batch(clump,reds[1],paint('7f3a2c',.9))
	var grass=[]
	for i in 500:
		var x:=local.randf_range(-60.0,60.0)
		var z:=local.randf_range(14.0,24.0)
		if absf(x)<5.0 or shore_at(x,z)<6.0: continue
		grass.append(Transform3D(Basis(Vector3.UP,local.randf()*TAU).scaled(Vector3.ONE*local.randf_range(.5,1.0)),Vector3(x,height(x,z)+.2,z)))
	reeds(grass,'8a8a4e','c9bf82')

## A small fishing boat resting on its keel on the west flat, heeled over,
## waiting for the tide.
func stranded_boat():
	var b:=boat('fishing','3d6f9e')
	var z:=-34.0
	var x:=cx(z)-half_width(z)-9.0
	b.position=Vector3(x,height(x,z)+.4,z)
	b.rotation=Vector3(0,.6,.16)
	solid(Vector3(x,height(x,z)+.8,z),Vector3(3.0,1.6,8.0))

## Gulls over the flats, a heron or two standing on the mud, haze drifting
## in the low sun, and mullet rolling in the creek.
func life():
	flock(Vector3(0,22,-40),40,6,1.0,Color('ecebe6'),Color('2a2a2c'),5.0)
	flock(Vector3(-20,9,-60),18,2,1.7,Color('b8bcc0'),Color('3a3d42'),2.2)
	drift('motes',Vector3(0,1.4,-10),Vector3(40,1.5,40),50,{'blink':0.0,'color':Color('ffe2c0'),'size':.02,'wander':.8,'rise':.2,'strength':.4})
	fish_rises(scan_rise_spots(70,3.0,-1.2),7.0,.4,Color('6d6a5e'))
