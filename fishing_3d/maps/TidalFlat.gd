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

const RockKit=preload('res://maps/RockKit.gd')
## Photoreal tier: the two PLANK wood colours the beached rowboat uses that
## the place's look.paint does not name yet (merged into look.paint in
## _ready; the look's own keys and the web tier are untouched).
const PAINTS={
	'704d3b':{'scan':'weathered_brown_planks','scale':.45,'tint':.28,'rough':.86},
	'936447':{'scan':'weathered_brown_planks','scale':.45,'tint':.3,'rough':.86},
}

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
	if scanned:
		# Photoreal tier: the flats are two scanned muds. Wet, rippled mud
		# (alpha 0) lies low by the creek and in the rills; drier, paler mud
		# (alpha 1) lies higher up. Seepweed reddens the marsh along the dike.
		var hgt:float=height(x,z)
		var dry:=smoothstep(4.0,22.0,d+n*2.5)*smoothstep(.08,.22,hgt)
		var tint:=Color(.64,.65,.66).lerp(Color(1.0,.97,.92),dry)*(.93+.09*n)
		var marsh:=smoothstep(5.0,15.0,z)*smoothstep(8.0,20.0,d)*smoothstep(.10,.20,hgt)
		tint=tint.lerp(Color(.80,.56,.46),marsh*.28*(.7+.3*n))
		return Color(tint.r,tint.g,tint.b,dry)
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
	Props.bind_place(self,PAINTS)
	_seed_construction(52101)
	set_wind(Vector2(.7,.7),.45)
	terrain()
	# Photoreal tier: the mirror-wet band on the low mud that makes the
	# channel edge and rills shine at sunset comes from the "kit" in
	# maps/photoreal/tidal_flat.json (MapBase._shore_ground, from ground(),
	# weather() and waterside_kit()), with the water's edge lapping up the mud.
	mud_skin()
	banks()
	sluice()
	dike()
	stakes()
	marsh()
	shell_beds()
	stranded_boat()
	boardwalk()
	weather({'sky_light':true,
		'horizon':Vector3(1.0,.74,.52),'zenith':Vector3(.32,.42,.66),
		'cloud_light':Vector3(1.0,.78,.58),'cloud_dark':Vector3(.56,.46,.52),'cover':Vector2(.28,.64),
		'ambient':Color('d4bfa6'),'ambient_energy':.74,
		'fog':.0045,'fog_sky':.5,'fog_color':Color('d0b394'),'sun_scatter':.3,
		'sun_angle':Vector3(-26,168,0),'sun_color':Color('ffb877'),'sun_energy':1.15,
		'deep':Vector3(.04,.05,.05),'shallow':Vector3(.08,.08,.075),
		'reflect_far':Vector3(.86,.66,.48),'reflect_near':Vector3(.3,.3,.31),
		'murk':.6,'clarity':.15,'water_size':600.0,
		'tonemap':Environment.TONE_MAPPER_FILMIC,'exposure':1.05,'white':5.0,'bloom':.3,'bloom_threshold':.9,
		'mirror_far':1600.0,
	})
	# Low islands far out on the flats, and the coast curving away behind.
	if scanned:
		# Photoreal tier: dusk silhouettes, muted so the haze tints them.
		ridges(Vector3(0,0,0),340,-PI*.82,-PI*.18,12,'52545c',.45,140,4.0)
		ridges(Vector3(0,0,0),330,PI*.12,PI*.88,18,'5f5c5a',.5,140,7.0)
	else:
		ridges(Vector3(0,0,0),300,-PI*.82,-PI*.18,16,'5a5a60',.45,140,4.0)
		ridges(Vector3(0,0,0),230,PI*.12,PI*.88,30,'52604a',.55,120,7.0)
	life()
	waterside_kit()
	Props.release()

## The ground, on its own so the kit sheet (tools/scenery/place_kit_preview.gd)
## can lay it as the game does.
func terrain():
	noise.seed=5210
	noise.frequency=.05
	ground(200,1.2,preload('res://assets/materials/brown_mud_leaves_01_diff.webp'),preload('res://assets/materials/brown_mud_leaves_01_nor.webp'),.22,.45,
		[preload('res://assets/materials/brown_mud_leaves_01_diff.webp'),preload('res://assets/materials/brown_mud_leaves_01_nor.webp'),.3,1.1])

## Photoreal waterside kit (MapBase.waterside_kit, tools/scenery/README.md
## section 1): only low salt-marsh tufts, in one or two clumps on each 10 m of
## the creek's upper banks below the sluice (z -24 to 16, both sides), so at
## least 80% of the bank's mud lies bare; no trees, rocks or deadwood.
const KIT_FROM:=-24.0
const KIT_TO:=16.0
const KIT_STEP:=10.0
const KIT_ROOM:=4.5
func kit_spot(rng:RandomNumberGenerator,_band:String,d_from:float,d_to:float)->Vector2:
	var d:=rng.randf_range(d_from,d_to)
	var c:=Vector3(KIT_TO,1.0,1.0)
	if not _clumps().is_empty():
		c=_kit_clumps[rng.randi()%_kit_clumps.size()]
	var z:=c.x+rng.randf_range(-c.y,c.y)
	return Vector2(cx(z)+c.z*(half_width(z)+d),z)
## The clumps (z of the middle, half its length along the bank, side): on
## each side, one clump of 1.4 to 1.8 m or two of 0.9 to 1 m in every 10 m, so
## the clumps take at most 2 m of each 10 m. Fixed by the kit's seed, so the
## sheet and the game lay the same ones.
var _kit_clumps:=PackedVector3Array()
func _clumps()->PackedVector3Array:
	if not _kit_clumps.is_empty() or not look.get('kit') is Dictionary: return _kit_clumps
	var r=RandomNumberGenerator.new()
	r.seed=int(look.kit.get('seed',1))+1
	for side in [-1.0,1.0]:
		var top:=KIT_TO
		while top>KIT_FROM+.5:
			var n:=1 if r.randf()<.5 else 2
			var share:=KIT_STEP/n
			for i in n:
				var half:=r.randf_range(.7,.9) if n==1 else r.randf_range(.45,.5)
				var mid:=top-share*(i+.5)
				var slack:=maxf(share*.5-half-.3,0.0)
				_kit_clumps.append(Vector3(mid+r.randf_range(-slack,slack),half,side))
			top-=KIT_STEP
	return _kit_clumps
## True inside one of the clumps (with a little room round it): the marsh
## reeds and shell beds leave their own out there.
func _in_clump(x:float,z:float)->bool:
	if not scanned or creek(x,z)>3.2: return false
	var side:=signf(x-cx(z))
	for c in _clumps():
		if c.z==side and absf(z-c.x)<c.y+.5: return true
	return false
## Each 10 m of bank (one side) keeps at least KIT_BARE of its mud bare: the
## tufts' footprints (their width and depth in kit.json, as ellipses, by
## scale) may cover at most the rest of 10 m by KIT_BAND, the tussock row's
## width (-0.1 to 1.6 m from the water). Past that a tuft is left out; the
## ones in the other stretches stay where they are.
const KIT_BAND:=1.7
const KIT_BARE:=.8
var _kit_used:={}
func kit_keep(piece:String,at:Vector2,scale:float)->bool:
	var p:Dictionary=load('res://maps/photoreal/NatureKit.gd').kit().get('pieces',{}).get(piece,{})
	if p.is_empty(): return true
	var area:=PI*.25*(float(p.max[0])-float(p.min[0]))*(float(p.max[2])-float(p.min[2]))*scale*scale
	var cell:=Vector2i(int(signf(at.x-cx(at.y))),floori((KIT_TO-at.y)/KIT_STEP))
	var used:float=_kit_used.get(cell,0.0)
	if used+area>KIT_STEP*KIT_BAND*(1.0-KIT_BARE): return false
	_kit_used[cell]=used+area
	return true
## Only on the stretch, KIT_ROOM or more from where the angler stands, and
## off the sluice apron.
func kit_clear(x:float,z:float,margin:float)->bool:
	if z<KIT_FROM or z>KIT_TO: return false
	var stand:Dictionary=spawn()
	if Vector2(x-stand.position.x,z-stand.position.z).length()<KIT_ROOM+margin: return false
	return not (absf(x)<3.6+margin and z>FRONT-.5-margin)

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
	var lines=[]
	var fringe=[]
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
			# Laver nets: two dark, sagging lines strung between the stakes,
			# with a ragged fringe of weed hanging from the lower one.
			if k>0 and creek(x-side*1.4,z)>=1.5:
				for y in [.55,.95]:
					lines.append(Transform3D(Basis(),Vector3(x-side*.7,height(x,z)+y,z)))
				fringe.append(Transform3D(Basis(),Vector3(x-side*.7,height(x,z)+.4,z)))
	batch(pole,poses,material(PLANKS[6]))
	var line:=BoxMesh.new()
	line.size=Vector3(1.4,.025,.025)
	batch(line,lines,paint('2b2a26',.9))
	var weed:=BoxMesh.new()
	weed.size=Vector3(1.2,.28,.01)
	batch(weed,fringe,paint('2f3a24',.95))

## Red seepweed on the high marsh along the dike, and a
## few grasses where the mud dries.
func marsh():
	if scanned:
		_marsh_scanned()
		return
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

## Photoreal marsh: seepweed in low succulent clumps along the high marsh, and
## reeds, rushes and grass tufts banded by distance from the water and height
## (WeedsJS: waterline -> marsh reeds -> drier grass), keeping the casting lane
## below the apron clear.
func _marsh_scanned():
	var local:=RandomNumberGenerator.new()
	local.seed=52102
	var clump:=SphereMesh.new()
	clump.radial_segments=8
	clump.rings=4
	clump.radius=.5
	clump.height=.62
	var reds=[[],[],[]]
	var patches:=0
	var guard:=0
	while patches<230 and guard<4000:
		guard+=1
		var cxp:=local.randf_range(-68.0,68.0)
		var czp:=local.randf_range(-10.0,22.0)
		if shore_at(cxp,czp)<4.5 or (absf(cxp)<5.0 and czp>12.0): continue
		if local.randf()>smoothstep(-4.0,12.0,czp)*.75+.1: continue
		patches+=1
		var spread:=local.randf_range(.7,2.6)
		var count:=local.randi_range(22,52)
		for k in count:
			var x:=cxp+local.randfn(0.0,spread*.5)
			var z:=czp+local.randfn(0.0,spread*.5)
			if shore_at(x,z)<3.2 or (absf(x)<4.2 and z<26.0): continue
			var hgt:float=height(x,z)
			if hgt<.075: continue
			var r:=local.randf_range(.07,.20)*(1.0-smoothstep(.12,.24,hgt)*.35)
			var bs:=Basis(Vector3.UP,local.randf()*TAU).scaled(Vector3(r*1.35,r*local.randf_range(.45,.8),r*local.randf_range(.9,1.3)))
			var pick:=local.randi()%10
			reds[0 if pick<5 else (1 if pick<8 else 2)].append(Transform3D(bs,Vector3(x,hgt+r*.12,z)))
	batch(clump,reds[0],paint('5a2622',.85))
	batch(clump,reds[1],paint('76362b',.85))
	batch(clump,reds[2],paint('5d4b3c',.9))
	# Reeds clumped on the wet marsh near the dike and the creek's upper bank.
	var reeds_dark=[]
	var reeds_olive=[]
	var count:=0
	var tries:=0
	while count<280 and tries<9000:
		tries+=1
		var x:=local.randf_range(-66.0,66.0)
		var z:=local.randf_range(-6.0,23.5)
		var d:=shore_at(x,z)
		if d<1.6: continue
		if absf(x)<4.8 and z<27.0: continue
		var hgt:float=height(x,z)
		if hgt<.075 or hgt>.25: continue
		var want:=smoothstep(2.0,7.0,d)*(1.0-smoothstep(.16,.24,hgt))*(.35+.65*smoothstep(0.0,14.0,z))
		if local.randf()>want: continue
		count+=1
		# The waterside kit's clumps stand where these would (_in_clump):
		# the tuft is still rolled, so the rest stay where they were.
		var drop:=_in_clump(x,z)
		var blades:=local.randi_range(4,8)
		var tall:=local.randf_range(.75,1.55)
		for k in blades:
			var bx:=x+local.randf_range(-.22,.22)
			var bz:=z+local.randf_range(-.22,.22)
			var bh:=tall*local.randf_range(.6,1.1)
			var tilt:=Vector3(local.randf_range(-1,1),0,local.randf_range(-1,1)).normalized()
			var basis:=Basis(Vector3.UP,local.randf()*TAU)*Basis(tilt,local.randf_range(.02,.2))
			basis=basis.scaled(Vector3(local.randf_range(.8,1.25),bh,local.randf_range(.8,1.25)))
			var pos:=Vector3(bx,height(bx,bz)+bh*.5-.03,bz)
			var dark:=local.randf()<.55
			if drop: continue
			if dark: reeds_dark.append(Transform3D(basis,pos))
			else: reeds_olive.append(Transform3D(basis,pos))
	reeds(reeds_dark,'3d472a','7e7754',.022,.8)
	reeds(reeds_olive,'514e30','958a60',.02,.75)
	# Dry grass tufts higher on the flat.
	var grass=[]
	for i in 750:
		var x:=local.randf_range(-70.0,70.0)
		var z:=local.randf_range(-2.0,24.0)
		if shore_at(x,z)<6.0 or (absf(x)<4.8 and z<27.0): continue
		if height(x,z)<.12: continue
		for k in local.randi_range(3,7):
			var bx:=x+local.randf_range(-.18,.18)
			var bz:=z+local.randf_range(-.18,.18)
			var bh:=local.randf_range(.28,.62)
			var tilt:=Vector3(local.randf_range(-1,1),0,local.randf_range(-1,1)).normalized()
			var basis:=Basis(Vector3.UP,local.randf()*TAU)*Basis(tilt,local.randf_range(.05,.32)).scaled(Vector3(1,bh,1))
			grass.append(Transform3D(basis,Vector3(bx,height(bx,bz)+bh*.5-.02,bz)))
	reeds(grass,'6d6840','b3a577',.024,.9)

## A small fishing boat resting on its keel on the west flat, heeled over,
## waiting for the tide.
func stranded_boat():
	var b:=boat('fishing','3d6f9e')
	var z:=-34.0
	var x:=cx(z)-half_width(z)-9.0
	b.position=Vector3(x,height(x,z)+.4,z)
	b.rotation=Vector3(0,.6,.16)
	solid(Vector3(x,height(x,z)+.8,z),Vector3(3.0,1.6,8.0))

	# Two small boats further out, beached on the mud with their anchors out.
	for k in 2:
		var bz:=-60.0-k*30.0
		var bx:float=cx(bz)+(1.0 if k==0 else -1.0)*(half_width(bz)+7.0)
		var small:=boat('row' if k==0 else 'jon')
		small.position=Vector3(bx,height(bx,bz)+.15,bz)
		small.rotation=Vector3(.05,1.2+k*1.9,(.14 if k==0 else -.1))

## Gulls over the flats, a heron or two standing on the mud, haze drifting
## in the low sun, and mullet rolling in the creek.
func life():
	flock(Vector3(0,22,-40),40,6,1.0,Color('ecebe6'),Color('2a2a2c'),5.0)
	# A wheeling flock of small shorebirds low over the far flat.
	flock(Vector3(25,3,-70),22,24,.45,Color('d8d4cc'),Color('4a4640'),9.0)
	flock(Vector3(-20,9,-60),18,2,1.7,Color('b8bcc0'),Color('3a3d42'),2.2)
	drift('motes',Vector3(0,1.4,-10),Vector3(40,1.5,40),50,{'blink':0.0,'color':Color('ffe2c0'),'size':.02,'wander':.8,'rise':.2,'strength':.4})
	fish_rises(scan_rise_spots(70,3.0,-1.2),7.0,.4,Color('6d6a5e'))

## The mud itself: a skin over the flats and the creek's banks carrying
## Mud.gdshader (wet gloss, ripples, burrows, pools, cracks, red marsh), in
## place of the plain terrain texture, which stays below as the creek bed.
func mud_skin():
	if scanned:
		# Photoreal tier: the flats are the two scanned muds laid by ground()
		# (see ground_color), so the painted mud skin is not drawn over them.
		return
	var mesh:=RockKit.skin(func(x,z): return height(x,z),func(x,z): return 1.0 if z<23.0 and height(x,z)>-.35 else 0.0,
		Vector2(-110,-118),Vector2(110,23),1.0,.01)
	var m:=ShaderMaterial.new()
	m.shader=preload('res://maps/Mud.gdshader')
	m.set_shader_parameter('marsh_z',4.0)
	draw_mesh(self,mesh,Vector3.ZERO,m)

## The creek's banks slump: blocks of mud broken off the edge lie at the
## waterline, glossy and wet, so the bank reads as soft mud, not a cut.
func banks():
	var local:=RandomNumberGenerator.new()
	local.seed=52103
	var shapes:=[RockKit.rock(521,.16,.45),RockKit.rock(522,.2,.5),RockKit.rock(523,.14,.4)]
	if scanned:
		# Photoreal tier: rounded, smooth-shaded slumped mud, not flat plates.
		shapes=[RockKit.rock(521,.10,.12,3,true),RockKit.rock(522,.13,.15,3,true),RockKit.rock(523,.09,.10,3,true)]
	var poses=[[],[],[]]
	var z:=HEAD_Z-4.0
	while z>-120.0:
		z-=local.randf_range(1.0,2.6)
		for side in [-1.0,1.0]:
			if local.randf()<.35: continue
			var x:float=cx(z)+side*(half_width(z)+local.randf_range(-.6,.6))
			var s:=local.randf_range(.8,2.2)
			poses[local.randi()%3].append(Transform3D(Basis(Vector3.UP,local.randf()*TAU).scaled(Vector3(s*1.6,s*(.42 if scanned else .35),s)),Vector3(x,local.randf_range(-.12,.08)-(.14 if scanned else 0.0),z)))
	var m:=ShaderMaterial.new()
	m.shader=preload('res://maps/Mud.gdshader')
	m.set_shader_parameter('wet_top',.5)
	m.set_shader_parameter('dry_top',.8)
	m.set_shader_parameter('gloss',.35)
	if scanned:
		# Soaked dark West Sea mud on the slumped bank blocks: glistening and
		# nearly as dark as the wet rim beside it, so they read as torn mud.
		m.set_shader_parameter('wet_mud',Color(.27,.19,.13))
		m.set_shader_parameter('dry_mud',Color(.35,.26,.18))
		m.set_shader_parameter('gloss',.6)
		m.set_shader_parameter('wet_top',.45)
		m.set_shader_parameter('dry_top',.8)
	for k in 3: batch(shapes[k],poses[k],m)

## Oyster and shell beds crusting the creek's edge, pale grey-white.
func shell_beds():
	var local:=RandomNumberGenerator.new()
	local.seed=52104
	var shell:=SphereMesh.new()
	shell.radial_segments=6
	shell.rings=3
	shell.radius=.5
	shell.height=.5
	var poses=[]
	for bed in 26:
		var z:=local.randf_range(-110.0,8.0)
		var side:=-1.0 if local.randf()<.5 else 1.0
		var x:float=cx(z)+side*(half_width(z)+local.randf_range(.5,3.0))
		for k in 40:
			var px:=x+local.randfn(0.0,.9)
			var pz:=z+local.randfn(0.0,1.4)
			if creek(px,pz)<.2: continue
			var r:=local.randf_range(.05,.13)
			var t:=Transform3D(Basis(Vector3(local.randf(),1,local.randf()).normalized(),local.randf()*TAU).scaled(Vector3(r*1.5,r*.5,r)),Vector3(px,height(px,pz)+r*.15,pz))
			# The waterside kit's clumps stand where these would (_in_clump);
			# drawn after the rolls, so the rest stay where they were.
			if not _in_clump(px,pz): poses.append(t)
	batch(shell,poses,paint('b9b4a8',.6))

## A wooden walkway on posts runs from the dike out across the east flat,
## for diggers and birdwatchers; its far end stands over the mud.
func boardwalk():
	var plank=material(PLANKS[2])
	var post=CylinderMesh.new()
	post.top_radius=.07
	post.bottom_radius=.08
	post.height=2.0
	var posts=[]
	var z:=22.0
	var x0:=24.0
	while z>-30.0:
		var x:=x0+z*.12
		for side in [-.8,.8]:
			# From the mud up to the underside of the deck (1.11 m), no higher.
			var foot:float=height(x+side,z)
			var tall:=maxf(.1,1.11-foot)
			posts.append(Transform3D(Basis().scaled(Vector3(1,tall/2.0,1)),Vector3(x+side,foot+tall*.5,z)))
		z-=2.5
	batch(post,posts,material(PLANKS[5]))
	var dir:=Vector3(.12,0,1).normalized()
	var length:=52.0
	var mid:=Vector3(x0+(22.0-26.0)*.12,1.15,-4.0)
	var turn:=Basis(Vector3.UP,atan2(dir.x,dir.z))
	# The deck is walkable; the posts hold it up from the mud.
	slab(Transform3D(turn,mid),Vector3(1.8,.08,length),plank)
	# Handrails on short posts along both edges, with their own collision.
	var rail_posts=[]
	var t:=-length*.5
	while t<=length*.5:
		for side in [-.85,.85]:
			rail_posts.append(Transform3D(turn,mid+turn*Vector3(side,.45,t)))
		t+=2.5
	var rail_post:=BoxMesh.new()
	rail_post.size=Vector3(.06,.9,.06)
	batch(rail_post,rail_posts,material(PLANKS[4]))
	for side in [-.85,.85]:
		slab(Transform3D(turn,mid+turn*Vector3(side,.88,0)),Vector3(.06,.06,length),material(PLANKS[4]))
		solid_at(Transform3D(turn,mid+turn*Vector3(side,.5,0)),Vector3(.08,1.0,length))
	# A ramp at each end, about 20 degrees, from the deck down to the mud.
	for end in [-1.0,1.0]:
		var top:Vector3=mid+dir*(length*.5*end)
		var foot:Vector3=top+dir*(3.0*end)
		foot.y=height(foot.x,foot.z)
		top.y=mid.y+.04
		var run:Vector3=foot-top
		var along:=Basis.looking_at(run.normalized(),Vector3.UP)
		slab(Transform3D(along,(top+foot)*.5-along.y*.04),Vector3(1.6,.08,run.length()+.1),plank)
