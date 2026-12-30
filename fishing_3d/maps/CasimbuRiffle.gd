extends 'res://maps/MapBase.gd'
## 카심부 여울: a clearwater headwater of the Xingu–Tapajós basin in the dry
## season. Above the angler the river spills over a ledge of black, polished
## rock (a pedral) in four chutes, then runs white between boulders into a
## deep green pool so clear that the sand and stones show on its bed. The
## angler fishes from a flat dark rock shelf on the east bank. Across the pool
## lies a white sand beach with a longtail canoe drawn up, a blue tarp camp
## and a smoking fire; downstream the river braids around rock islands grown
## with riverside shrubs. A Brazil nut tree stands far above the forest.
## Swallows skim the pool, macaws cross high, yellow butterflies drift over
## the sand, river turtles bask on a rock and slip in, and a shoal of small
## fish turns in the shallows by the shelf.

const FALL_Z:=-38.0
const LEDGE:=.9
const SHELF:=Vector3(17.6,.3,-.4)
const TURTLE_ROCK:=Vector3(11.0,0,-16.0)
const CAMP_Z:=6.0
const CasimbuFalls=preload('res://maps/photoreal/CasimbuFalls.gd')
const CasimbuOuterRidges=preload('res://maps/photoreal/CasimbuOuterRidges.gd')
const CasimbuForestLayers=preload('res://maps/photoreal/CasimbuForestLayers.gd')
var _outer_ridges
const CasimbuGrass=preload('res://maps/photoreal/CasimbuGrass.gd')
const CasimbuGround=preload('res://maps/photoreal/CasimbuGround.gd')
const CasimbuBedStones=preload('res://maps/photoreal/CasimbuBedStones.gd')
const CasimbuRapidsBed=preload('res://maps/photoreal/CasimbuRapidsBed.gd')
const CasimbuProps=preload('res://maps/photoreal/CasimbuProps.gd')
const WornStone=preload('res://maps/photoreal/WornStone.gd')
const CasimbuCanoe=preload('res://maps/photoreal/CasimbuCanoe.gd')
const CasimbuTrees=preload('res://maps/photoreal/CasimbuTrees.gd')
const CasimbuTurtleBody=preload('res://maps/photoreal/CasimbuTurtleBody.gd')
const SightFeatures=preload('res://maps/photoreal/CasimbuSightFeatures.gd')
const SightFish=preload('res://scripts/fishing/SightFish.gd')
const CasimbuSightView=preload('res://maps/CasimbuSightView.gd')
## Photoreal tier: 2K scans for the camp's and canoes' repeated flat wood
## colours (merged into look.paint in _ready; the look has no paint keys and
## the web tier keeps its flat colours).
const PAINTS={
	'432e27':{'scan':'old_wood_floor','scale':.5,'tint':.22,'rough':.9},
	'4c3528':{'scan':'old_wood_floor','scale':.5,'tint':.24,'rough':.9},
	'51362a':{'scan':'old_wood_floor','scale':.5,'tint':.26,'rough':.9},
	'704d3b':{'scan':'weathered_brown_planks','scale':.45,'tint':.28,'rough':.86},
}

func _init():
	super()
	walk_radius=78.0

func cx(z:float)->float:
	# Bends past each end of the reach, so the river never runs off the map.
	var bend=.018*pow(maxf(0,z-52),2)-.02*pow(maxf(0,-50-z),2)
	return 3.0*sin(z*.028)+1.5*sin(z*.07+.9)+bend
func hw(z:float)->float:
	return 15.0+2.5*sin(z*.05+.3)
func lift(z:float)->float:
	var t=clampf((FALL_Z+1.5-z)/3.0,0,1)
	return LEDGE*t*t*(3-2*t)
func shore(x,z):
	return absf(x-cx(z))-hw(z)
## True on the white beach of the west bank, opposite the angler.
func _beach(x,z)->float:
	if x>cx(z): return 0.0
	return smoothstep(-26,-14,z)*(1-smoothstep(26,40,z))
func height(x,z):
	var d=shore(x,z)
	var up=lift(z)
	if d<0:
		var t=clampf(-d/maxf(hw(z),1),0,1)
		# Deep pool below the rapids, shallow runs above and below it.
		var pool=exp(-pow((z-2)/17,2))
		var depth=.45+2.1*pool+.2*(.5+.5*sin(z*.17))
		if z<FALL_Z: depth=.55
		elif z<-18: depth=lerpf(.42,depth,smoothstep(-24,-16,z))
		var bed=up-(.12+depth*(1-pow(1-t,2)))
		# Black rock ribs show through the sand of the bed.
		bed+=maxf(0,noise.get_noise_2d(x*.35,z*.35))*.55*(1-pool*.6)
		return bed+noise.get_noise_2d(x*2,z*2)*.06
	var beach=_beach(x,z)
	var h=minf(d,4)*lerpf(.2,.06,beach)
	h+=maxf(0,d-4)*lerpf(.42,.1,beach)*(1+.3*noise.get_noise_2d(x*.3,z*.3))
	h+=maxf(0,d-22)*(.45+.25*noise.get_noise_2d(x*.2,z*.2))
	h+=smoothstep(3,12,d)*noise.get_noise_2d(x*1.4,z*1.4)*(1.1-beach*.8)
	return minf(h,26)+up
func ground_color(x,z)->Color:
	# Alpha 0 shows the gravel and sand texture, 1 the forest floor.
	var d=shore(x,z)
	var n=noise.get_noise_2d(x*2.4,z*2.4)
	if d<0:
		var rock=clampf(noise.get_noise_2d(x*.35,z*.35)*3,0,1)
		var sand=Color('e2d3a6').lerp(Color('c9b88a'),.5+n*.5)
		var bed=sand.lerp(Color('6e665a'),rock*.7)
		bed=bed.lerp(Color('6f9488'),clampf(-d/16,0,.4))
		return Color(bed.r,bed.g,bed.b,0)
	var beach=_beach(x,z)
	var sand=Color('f3ecd8').lerp(Color('e8dcc0'),.5+n*.5)
	var stone_bank=Color('5d5750').lerp(Color('7a7266'),.5+n*.5)
	var floor_c=Color('857653').lerp(Color('6a6a45'),.5+n*.5)
	var edge=sand.lerp(stone_bank,1-beach)
	var w=smoothstep(2.5,6,d) if beach<.5 else smoothstep(10,15,d)
	var c=edge.lerp(floor_c,w)
	if scanned and d>0 and beach>.12:
		# Photoreal tier, Swash's waterline order: dry white sand, then a damp
		# darker band (about 0.72 the linear luminance) just above the water,
		# drying off over the first couple of metres of the beach.
		var wet=1.0-smoothstep(.12,2.0,d+noise.get_noise_2d(x*2.2,z*2.2)*.35)
		c=c.lerp(c*Color(.86,.85,.82),wet)
	return Color(c.r,c.g,c.b,w)
func spawn()->Dictionary:
	return {'position':Vector3(SHELF.x-.3,.62,SHELF.z+.4),'yaw':.9,'pitch':-.1}
func reset_point()->Dictionary:
	return spawn()
func cast_blocked(target:Vector3)->bool:
	# The rapids and the falls, the turtles' rock, the moored canoe, and each
	# rock or shrub of the islands downstream that stands near the surface.
	if target.z<-19: return true
	if Vector2(target.x-TURTLE_ROCK.x,target.z-TURTLE_ROCK.z).length()<2.6: return true
	if Vector2(target.x-13.2,target.z-9.0).length()<3.2: return true
	for snag in _snags:
		if Vector2(target.x-snag.x,target.z-snag.y).length()<snag.z: return true
	return false
## Geometry and observation inputs for the sight-casting rule, built once so
## the rule can ask this map whether it offers the feature every frame.
func fishing_features()->Dictionary:
	if _features.is_empty(): _features=SightFeatures.describe(self)
	return _features
## The live fish state (SightFish) while the rule is on; only maps that expose
## both this and fishing_features kind "sight_cast" turn sight casting on.
func sight_state():
	return _sight
func hear(period:String,weather_id:String,rod_tip:=Vector3.INF)->void:
	super.hear(period,weather_id,rod_tip)
	_period=period
func ambience()->Dictionary:
	return {'birds':-17.0,'wind':-27.0,'shore':-9.0,
		'birds_stream':'res://maps/audio/jungle.ogg','shore_stream':'res://maps/audio/riffle.ogg'}

func build():
	Props.bind_place(self,PAINTS)
	_seed_construction(52817)
	# The dry-season trade wind blows down the river in the afternoon.
	set_wind(Vector2(-.3,1.0),.35)
	terrain()
	weather({
		'horizon':Vector3(.84,.88,.9),'zenith':Vector3(.22,.47,.8),
		'cloud_light':Vector3(1,1,.99),'cloud_dark':Vector3(.7,.74,.8),'cover':Vector2(.52,.78),
		'ambient':Color('cfd8c8'),'ambient_energy':.82,
		'fog':.0036,'fog_sky':.3,'fog_color':Color('c6d0c6'),'sun_scatter':.1,
		'sun_angle':Vector3(-40,124,0),'sun_color':Color('fff1dc') if scanned else Color('ffe2b6'),'sun_energy':2.9 if scanned else 2.1,
		'deep':Vector3(.02,.1,.115),'shallow':Vector3(.07,.21,.2),
		'reflect_far':Vector3(.9,.94,.92),'reflect_near':Vector3(.78,.86,.82),
		'murk':1.2,'clarity':1.9,'flow':Vector2(0,.3),'water_size':220.0,
		'tonemap':Environment.TONE_MAPPER_FILMIC,'exposure':1.05,'white':6.0,'bloom':.2,
	})
	pedral()
	shelf()
	rapids()
	islands()
	beach_camp()
	if scanned: _outer_ridges=CasimbuOuterRidges.add(self)
	forest()
	castanheira(Vector3(-46,0,-22))
	if scanned:
		var Leaves:=load('res://maps/photoreal/CasimbuLeaves.gd')
		Leaves.gallery(self)
		Leaves.palms(self)
		Leaves.castanheira(self)
		Leaves.thicket(self)
		Leaves.floor_cover(self)
		CasimbuForestLayers.far_layers(self,_outer_ridges)
	# Low forested hills of the Brazilian shield, beyond the river.
	ridges(Vector3(0,0,0),240,-PI,PI,24,'47613c',.3,180,3.0)
	ridges(Vector3(0,0,0),310,-PI,PI,38,'5c7457',.4,180,11.0)
	life()
	waterside_kit()
	if scanned:
		CasimbuGround.scatter(self,_soil)
		# Clear water over tawny stone: green only where it is deep.
		water.material_override.set_shader_parameter('absorb',Vector3(.24,.165,.25))
		# Its pools throw the wood back in torn slivers, as the lake's water does.
		water.material_override.set_shader_parameter('lake',1.2)
		water.material_override.set_shader_parameter('rise_broken',1.)
		# A whole wood casts these shadows, every leaf cut out per pixel, and the
		# lower the sun the more of it each pixel of the map passes through.
		_shadow_atlas=4096
		sun.directional_shadow_max_distance=58
	Props.release()

## The ground alone, so the kit sheet (tools/scenery/place_kit_preview.gd)
## can build it without the rest of the place.
func terrain():
	noise.seed=4471
	noise.frequency=.05
	ground(220,1.0,preload('res://assets/materials/brown_mud_leaves_01_diff.webp'),preload('res://assets/materials/brown_mud_leaves_01_nor.webp'),.22,.6,
		[preload('res://assets/materials/bicolour_gravel_diff.webp'),preload('res://assets/materials/bicolour_gravel_nor.webp'),.5,1.9])
	if scanned: CasimbuGround.lay(self)

## The nature kit on one stretch only (Dots' bar for this place): the low
## east bank just downstream of the angler's shelf, KIT_FROM to KIT_TO
## along the river (10 m), in two or three low clumps with open bank
## between them. Its near end stays KIT_ROOM from where the angler stands,
## so the shelf and the water the angler casts over stay as they are; the
## rest of the river keeps its own grass and shrubs. forest() leaves its
## edge and bank tufts out of each clump, so the two never stand in each
## other.
const KIT_FROM:=5.5
const KIT_TO:=15.5
const KIT_ROOM:=4.5
func kit_spot(rng:RandomNumberGenerator,_band:String,d_from:float,d_to:float)->Vector2:
	var d:=rng.randf_range(d_from,d_to)
	var z:=rng.randf_range(KIT_FROM,KIT_TO)
	if not _clumps().is_empty():
		var c:Vector2=_kit_clumps[rng.randi()%_kit_clumps.size()]
		z=c.x+rng.randf_range(-c.y,c.y)
	return Vector2(cx(z)+hw(z)+d,z)
## The kit's clumps: where each stands along the river and half its length.
## Two or three, one to each equal share of the stretch, so open bank lies
## between them. Seeded from the kit's own seed, so the kit sheet and the
## game lay the same ones.
var _kit_clumps:=PackedVector2Array()
func _clumps()->PackedVector2Array:
	if not _kit_clumps.is_empty() or not look.get('kit') is Dictionary: return _kit_clumps
	var r=RandomNumberGenerator.new()
	r.seed=int(look.kit.get('seed',1))+1
	var n:=2 if r.randf()<.5 else 3
	var share:=(KIT_TO-KIT_FROM)/n
	for i in n:
		var half:=r.randf_range(.8,1.1)
		var mid:=KIT_FROM+share*(i+.5)
		var slack:=maxf(share*.5-half-.5,0.0)
		_kit_clumps.append(Vector2(mid+r.randf_range(-slack,slack),half))
	return _kit_clumps
## True inside one of the clumps (with a little room round it): forest()
## leaves its own tufts out there.
func _in_clump(x:float,z:float)->bool:
	if not scanned or x<cx(z) or shore(x,z)>3.0: return false
	for c in _clumps():
		if absf(z-c.x)<c.y+.6: return true
	return false
## Only on the stretch, KIT_ROOM or more from where the angler stands, and
## off the moored canoe and its post (shelf() puts them; on today's bank the
## kit's spots lie more than 5 m from both, so that check is a guard for a
## bank that moves, not one that turns any spot away).
func kit_clear(x:float,z:float,margin:float)->bool:
	if z<KIT_FROM or z>KIT_TO: return false
	var stand:Dictionary=spawn()
	if Vector2(x-stand.position.x,z-stand.position.z).length()<KIT_ROOM+margin: return false
	if Vector2(x-13.2,z-9.0).length()<3.2+margin: return false
	return Vector2(x-15.0,z-7.6).length()>.5+margin

## The ledge: black rock right across the river, four chutes, and the
## shallow run above it on its own raised water.
func pedral():
	var upper=PlaneMesh.new()
	upper.size=Vector2(200,80)
	var u=draw_mesh(self,upper,Vector3(cx(FALL_Z)-30,LEDGE-.12,FALL_Z-40.5),shaded('res://maps/Stream.gdshader',{'speed':.45,'foam':.12,'opacity':.8,'stretch':Vector2(10,14),'water_color':Color('3d6457')}))
	u.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var black=Color('3d3935')
	var ledge=[]
	var x0=cx(FALL_Z)-hw(FALL_Z)-3
	var x1=cx(FALL_Z)+hw(FALL_Z)+3
	var chutes=[-9.5,-2.0,4.5,10.5]
	var x=x0
	while x<x1:
		var gap=false
		for c in chutes:
			if absf(x-(cx(FALL_Z)+c))<1.5: gap=true
		if not gap:
			var r=_build_randf_range(1.0,2.1)
			ledge.append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3(1.3,.75,1.1)*r),Vector3(x,LEDGE*.55+_build_randf_range(-.25,.25),FALL_Z+_build_randf_range(-1.2,1.2))))
		x+=_build_randf_range(.9,1.6)
	# The scanned pedral is one continuous rock; worn blocks lie along its lip
	# and break its line.
	boulders(ledge,black)
	for c in chutes:
		var cxz=cx(FALL_Z)+c
		var w=_build_randf_range(2.2,3.2)
		if scanned:
			# Smaller water-level spray, at the original chute axes.
			load('res://maps/photoreal/MistVolumes.gd').add(self, Vector3(cxz,.48,FALL_Z+2.4),Vector3(w*.73,.72,2.4),
				{'density':.16,'scale':.3,'drift':Vector3(.03,.24,.05),'tint':Color('f2f6f2'),'pool':.4,'edge':.65,'glow':.27},true)
			continue
		for layer in 2:
			var sheet=QuadMesh.new()
			sheet.size=Vector2(w-layer*.6,LEDGE+.5)
			var m=shaded('res://maps/Stream.gdshader',{'speed':1.9+layer*.6,'foam':.8,'opacity':.95-layer*.25,'stretch':Vector2(3,1.6)})
			var o=draw_mesh(self,sheet,Vector3(cxz,LEDGE*.5-.12,FALL_Z+1.0+layer*.25),m)
			o.rotation.x=-.35
			o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var churn=PlaneMesh.new()
		churn.size=Vector2(w+2.2,4.5)
		var ch=draw_mesh(self,churn,Vector3(cxz,.03,FALL_Z+3.6),shaded('res://maps/Stream.gdshader',{'speed':.7,'foam':.9,'opacity':.78,'stretch':Vector2(3,2.5)}))
		ch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var spray=QuadMesh.new()
		spray.size=Vector2(w+2,2.2)
		var sp=draw_mesh(self,spray,Vector3(cxz,.9,FALL_Z+2.4),shaded('res://maps/Mist.gdshader',{'density':.42,'scale':.3,'drift':Vector2(.03,-.4),'tint':Color('f2f6f2')}))
		sp.rotation.x=-.1
	if scanned: CasimbuFalls.add(self,FALL_Z,cx(FALL_Z),hw(FALL_Z),WornStone.finish(Color('a08672'),.46,.8,.10))

## The angler's shelf: a broad black slab worn smooth by floods, with the
## gear a day's fishing leaves on it.
func shelf():
	var rock=stone(Color('6b6258'))
	if scanned:
		# One flood-worn outcrop with two lower ones run into it. What is stood on
		# is still the three plain boxes.
		var Timber:=load('res://maps/photoreal/Timber.gd')
		var worn:Material=WornStone.finish(Color('bdb0a0'),.46,.8,.16)
		for one:Array in [
				[Transform3D(Basis(Vector3.UP,.25),SHELF),Vector3(5.4,.6,4.4),Vector3(6.4,1.8,5.3),SHELF.y+.3,17,.84],
				[Transform3D(Basis(Vector3.UP,-.3).rotated(Vector3.FORWARD,-.05),SHELF+Vector3(-2.2,-.12,1.6)),Vector3(2.8,.5,2.4),Vector3(3.8,1.5,3.4),SHELF.y+.13,23,.76],
				[Transform3D(Basis(Vector3.UP,.5).rotated(Vector3.RIGHT,.06),SHELF+Vector3(1.6,.08,-2.6)),Vector3(3.2,.6,2.6),Vector3(4.2,1.8,3.6),SHELF.y+.36,31,.78]]:
			solid_at(one[0],one[1]).set_meta('footstep_surface','casimbu_rock')
			var at:Vector3=one[0].origin
			draw_mesh(self,Timber.outcrop(one[2],one[4],one[5]),Vector3(at.x,float(one[3])-one[2].y-.02,at.z),worn)
	else:
		slab(Transform3D(Basis(Vector3.UP,.25),SHELF),Vector3(5.4,.6,4.4),rock)
		slab(Transform3D(Basis(Vector3.UP,-.3).rotated(Vector3.FORWARD,-.05),SHELF+Vector3(-2.2,-.12,1.6)),Vector3(2.8,.5,2.4),rock)
		slab(Transform3D(Basis(Vector3.UP,.5).rotated(Vector3.RIGHT,.06),SHELF+Vector3(1.6,.08,-2.6)),Vector3(3.2,.6,2.6),rock)
	# Weathered rocks at the shelf's edges; the low ones go under at the waterline.
	var kinds=['rock_07','rock_09','boulder_01','rock_moss_set_01']
	var round_about:=[]
	for i in 9:
		var a=-1.2+i*.62+_build_randf_range(-.2,.2)
		var p=SHELF+Vector3(cos(a)*_build_randf_range(3.2,4.4),_build_randf_range(-.6,-.2),sin(a)*_build_randf_range(2.8,3.8))
		var span:=_build_randf_range(1.2,2.4)
		var turn:=_build_randf()*TAU
		if not scanned: scenery(kinds[i%kinds.size()],p,span,turn,120)
		# One lay right before the angler half out of the water, wet above and
		# drowned below: a lid on a pot.
		elif Vector2(p.x-14.6,p.z+2.65).length()>.9: round_about.append(Transform3D(Basis(Vector3.UP,turn).scaled(Vector3(1.1,.62,.9)*span*.5),Vector3(p.x,maxf(p.y,height(p.x,p.z)+span*.12),p.z)))
	if scanned: boulders(round_about,Color('5a4f45'))
	var top=SHELF.y+.3
	prop('tackle_box',SHELF+Vector3(1.1,.3,1.3),.5)
	prop('bucket',SHELF+Vector3(1.8,.3,.2))
	scenery('folding_wooden_stool',SHELF+Vector3(1.3,.3,-.6),.55,1.1)
	scenery('fishermans_hat',Vector3(SHELF.x+1.6,top,SHELF.z-1.2),.31,2.0)
	scenery('metal_jerrycan',SHELF+Vector3(2.0,.3,1.4),.42,.4)
	# A dugout tied in the eddy just below the shelf.
	var canoe=boat('canoe','b8453a')
	canoe.position=Vector3(13.2,0,9.0)
	canoe.rotation.y=.4
	float_on_water(canoe,.5)
	if scanned:
		var visual=CasimbuCanoe.replace(self,canoe,false,'b8453a')
		# Heavy green wood: she sits well down in the water.
		visual.position.y=-.07
		CasimbuProps.shelf(self,visual)
		CasimbuCanoe.moor(self,canoe,visual)
	else: box(Vector3(15.0,.4,7.6),Vector3(.1,1.2,.1),PLANKS[5])

## Broken water lying on the river; plain is what the headless tier draws.
## One material to each kind: making one asks the renderer for the shader's
## uniforms, and a place being built on a thread waits for each answer.
var _whites:={}
func _white(speed:float,cover:float,opacity:float,plain:Dictionary)->Material:
	if not scanned: return shaded('res://maps/Stream.gdshader',plain)
	var key:=Vector3(speed,cover,opacity)
	if not _whites.has(key): _whites[key]=shaded('res://maps/photoreal/RiffleFoam.gdshader',{'speed':speed,'cover':cover,'opacity':opacity})
	return _whites[key]

## The river's own rocks are worn round; the shared kit's are split ones.
func boulders(poses:Array,tint:=Color('897e70')):
	if not scanned: return super.boulders(poses,tint)
	var kinds:=[]
	for k in 6: kinds.append([])
	for i in poses.size(): kinds[i%6].append(WornStone.lie(poses[i]))
	var last
	var small:bool=poses.size()>600
	for k in 6:
		if kinds[k].is_empty(): continue
		last=batch(WornStone.of(k,small),seated(kinds[k]),WornStone.river(tint))
	return last

## White water between boulders below the falls, and riffles downstream.
func rapids():
	# The Xingu's rocks are dark, polished by the current to a dull sheen.
	var black=Color('4d4741')
	var rocks=[]
	var foam_at=[]
	for i in 230:
		var z=_build_randf_range(FALL_Z+2.5,-17)
		var x=cx(z)+_build_randf_range(-1,1)*(hw(z)-.5)
		var r=_build_randf_range(.45,1.6)
		var y=height(x,z)+r*.3
		rocks.append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3(1.4,.55,1.1)*r),Vector3(x,y,z)))
		if y>-.2 and _build_randf()<.4: foam_at.append(Vector3(x,0,z+r*.9))
	var shaped_rapids:=false
	if scanned: shaped_rapids=CasimbuRapidsBed.add(self,rocks,black)
	else: boulders(rocks,black)
	# White water tearing off behind the rocks, and a broad run between them.
	for p in foam_at:
		var patch=QuadMesh.new()
		patch.size=Vector2(_build_randf_range(1.6,3.2),_build_randf_range(3,6))
		var turn:=_build_randf_range(-.25,.25)
		# Keep the construction stream's exact original consumption even
		# where the scanned groove's foam replaces this broad patch.
		var centre:Vector3=p+Vector3(0,.03,patch.size.y*.4)
		var mat:Material=_white(1.1,.62,.9,{'speed':1.1,'foam':.75,'opacity':.85,'stretch':Vector2(2,2.4),'body':.15,'fade_y':1.0})
		if shaped_rapids:
			CasimbuRapidsBed.keep_outer_foam(self,patch,centre,turn,mat)
			continue
		var o=draw_mesh(self,patch,centre,mat)
		o.rotation=Vector3(-PI/2,turn,0)
		o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for z in [-33.0,-27.0,-21.0]:
		var strip=QuadMesh.new()
		strip.size=Vector2(hw(z)*1.9,7)
		var centre:=Vector3(cx(z),.022,z)
		var mat:Material=_white(1.0,.34,.8,{'speed':1.0,'foam':.5,'opacity':.6,'stretch':Vector2(6,2.5),'body':.1,'fade_y':1.0})
		if shaped_rapids:
			CasimbuRapidsBed.keep_outer_foam(self,strip,centre,0.,mat)
			continue
		var o=draw_mesh(self,strip,centre,mat)
		o.rotation.x=-PI/2
		o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Stones scattered on the clear bed of the pool, seen from the shelf.
	var bed=[]
	for i in 1100:
		var z=_build_randf_range(-18,95)
		var x=cx(z)+_build_randf_range(-1,1)*(hw(z)+3)
		var d=shore(x,z)
		if d>2.5 or d<-6 or Vector2(x-SHELF.x,z-SHELF.z).length()<3.2: continue
		bed.append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3(1.3,.5,1)*_build_randf_range(.1,.45)),Vector3(x,height(x,z)-.03,z)))
	CasimbuBedStones.add(self,bed,Color('a89c86'))
	for z in [30.0,44.0,57.0,72.0]:
		for k in 3:
			var strip=QuadMesh.new()
			strip.size=Vector2(_build_randf_range(5,9),_build_randf_range(4,7))
			var o=draw_mesh(self,strip,Vector3(cx(z)+(k-1)*hw(z)*(.55 if not scanned else .36)+_build_randf_range(-2,2),.025,z+_build_randf_range(-2,2)),_white(.85,.30,.75,{'speed':.85,'foam':.45,'opacity':.6,'stretch':Vector2(3,2),'body':.15,'fade_y':1.0}))
			o.rotation=Vector3(-PI/2,_build_randf_range(-.2,.2),0)
			o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The turtles' basking rock in the pool.
	var basking_rocks:Array=[Transform3D(Basis(Vector3.UP,.7).scaled(Vector3(1.6,.5,1.2)*1.3),TURTLE_ROCK+Vector3(0,-.05,0)),
		Transform3D(Basis(Vector3.UP,1.9).scaled(Vector3(1.3,.55,1.1)*1.1),TURTLE_ROCK+Vector3(1.1,-.2,.6))]
	boulders(basking_rocks,Color('4a443d'))
	if scanned:_turtle_support=CasimbuTurtleBody.support_triangles(self,basking_rocks)

## Rock islands downstream, grown over with shrubs that flood each wet season.
var _islands:=[Vector3(-4,0,36),Vector3(6,0,52),Vector3(-6,0,66),Vector3(3,0,82)]
## Footprints on the water of what islands() built, as (x, z, radius).
var _snags:=[]
func islands():
	_snags.clear()
	var rocks=[]
	var shrubs=[]
	for c in _islands:
		var cxz=cx(c.z)+c.x
		for i in 26:
			var a=_build_randf()*TAU
			var r=_build_randf_range(0,4.5)
			var p=Vector3(cxz+cos(a)*r*1.4,0,c.z+sin(a)*r)
			var s=_build_randf_range(.8,2.2)*(1.2-r/6)
			var turn=_build_randf()*TAU
			var y=_build_randf_range(-.3,.35)
			rocks.append(Transform3D(Basis(Vector3.UP,turn).scaled(Vector3(1.3,.7,1.1)*s),Vector3(p.x,y,p.z)))
			# A unit sphere scaled this way reaches .65*s sideways and .35*s up.
			if y+.35*s>-.15: _snags.append(Vector3(p.x,p.z,.65*s+.3))
		for i in 7:
			var a=_build_randf()*TAU
			var r=_build_randf_range(0,3)
			var h=_build_randf_range(2.2,4.6)
			var at=Vector3(cxz+cos(a)*r*1.3,.15,c.z+sin(a)*r)
			shrubs.append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3(1.6,1,1.6)*h),at))
			# Crown reaches about .46*h sideways.
			_snags.append(Vector3(at.x,at.z,.46*h+.3))
		for k in 2:
			var at=Vector3(cxz+_build_randf_range(-2,2),.4,c.z+_build_randf_range(-1.5,1.5))
			var span=_build_randf_range(1.6,2.6)
			var yaw:=_build_randf()*TAU
			if not scanned: scenery(['shrub_02','shrub_04'][k],at,span,yaw,120)
			_snags.append(Vector3(at.x,at.z,span*.5+.3))
	boulders(rocks,Color('3a3631'))
	if scanned: preload("res://maps/photoreal/CasimbuIslandShrubs.gd").add(self,rocks,shrubs)
	else: crowns(shrubs,Vector3(.62,.78,.5),[1,2],'4a3c30')

## The far beach: a longtail canoe drawn up, a blue tarp over a hammock,
## a fire of driftwood with a pot on its stones.
func beach_camp():
	var bx=cx(CAMP_Z)-hw(CAMP_Z)-6.5
	var ground_y=height(bx,CAMP_Z)
	var canoe=boat('canoe','2f7a5a')
	canoe.position=Vector3(cx(CAMP_Z-6)-hw(CAMP_Z-6)-1.8,height(cx(CAMP_Z-6)-hw(CAMP_Z-6)-1.8,CAMP_Z-6)+.12,CAMP_Z-6)
	canoe.rotation=Vector3(.03,-.35,.06)
	if scanned:
		var visual=CasimbuCanoe.replace(self,canoe,true,'2f7a5a')
		CasimbuProps.camp(self,visual,bx,ground_y,CAMP_Z)
		CasimbuCanoe.anchor_bank(self,canoe,visual)
	else:
		# Longtail: an engine on the stern with its long shaft out behind.
		var motor=BoxMesh.new()
		motor.size=Vector3(.32,.3,.42)
		draw_mesh(canoe,motor,Vector3(0,.42,2.75),paint('c8382c',.5))
		var shaft=CylinderMesh.new()
		shaft.top_radius=.025
		shaft.bottom_radius=.025
		shaft.height=2.4
		var sh=draw_mesh(canoe,shaft,Vector3(0,.3,3.9),paint('8a8f92',.4,.7))
		sh.rotation.x=PI/2-.2
		# Tarp on four poles, sloping to shed rain.
		var poles=[Vector3(-2,0,-1.6),Vector3(2,0,-1.6),Vector3(-2,0,1.6),Vector3(2,0,1.6)]
		for p in poles:
			var tall=2.3 if p.x<0 else 1.8
			box(Vector3(bx+p.x,ground_y+tall*.5,CAMP_Z+p.z),Vector3(.09,tall,.09),PLANKS[5],true)
		var tarp=BoxMesh.new()
		tarp.size=Vector3(4.6,.03,3.9)
		var t=draw_mesh(self,tarp,Vector3(bx,ground_y+2.08,CAMP_Z),paint('2f6fb5',.6))
		t.rotation.z=-.12
		hammock(Vector3(bx-1.95,ground_y+1.45,CAMP_Z-1.5),Vector3(bx-1.95,ground_y+1.45,CAMP_Z+1.5),Color('e0a23a'),Color('c0392b'))
	scenery('plastic_crate_01',Vector3(bx+1.2,ground_y,CAMP_Z+1.0),.6,.3)
	scenery('wooden_bucket_01',Vector3(bx+1.6,ground_y,CAMP_Z-.9),.4)
	# Fire: a ring of stones, driftwood, embers, a little light and smoke.
	var fire=Vector3(bx+3.6,ground_y,CAMP_Z+.6)
	var ring=[]
	for i in 8:
		var a=i*TAU/8
		ring.append(Transform3D(Basis(Vector3.UP,a).scaled(Vector3(1.2,.7,1)*.22),fire+Vector3(cos(a)*.45,.06,sin(a)*.45)))
	boulders(ring,Color('4a4540'))
	for i in 3:
		var log=CylinderMesh.new()
		log.top_radius=.05
		log.bottom_radius=.06
		log.height=.8
		var o=draw_mesh(self,log,fire+Vector3(0,.12,0),material(PLANKS[6]))
		o.rotation=Vector3(PI/2-.25,i*TAU/3,0)
	scenery('pot_enamel_01',fire+Vector3(0,.18,0),.3)
	drift('fireflies',fire+Vector3(0,.4,0),Vector3(.25,.2,.25),14,{'color':Color('ff8a2a'),'size':.025,'wander':.4,'rise':1.2,'blink':1.0,'strength':1.2})
	var light=OmniLight3D.new()
	light.light_color=Color('ff9c4a')
	light.light_energy=.6
	light.omni_range=4
	light.position=fire+Vector3(0,.5,0)
	add_child(light)
	if scanned:
		# Photoreal tier: a rising column of smoke as volume, thinning upward.
		load('res://maps/photoreal/MistVolumes.gd').add(self, fire + Vector3(.6, 3.6, -.6), Vector3(2.2, 6.0, 2.2),
			{'density': .35, 'scale': .6, 'drift': Vector3(.08, .6, -.04), 'tint': Color('cfcfca'), 'pool': .2, 'edge': .8, 'glow': .2}, true)
	for i in (0 if scanned else 3):
		var smoke=QuadMesh.new()
		smoke.size=Vector2(1.4+i*.8,3)
		var o=draw_mesh(self,smoke,fire+Vector3(i*.5,1.6+i*2.2,-i*.6),shaded('res://maps/Mist.gdshader',{'density':.3-i*.06,'scale':.5,'drift':Vector2(.05,-.5),'tint':Color('dcdcd6')}))
		o.rotation.y=.6

## A hammock strung between two points.
func hammock(a:Vector3,b:Vector3,c1:Color,c2:Color):
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n=16
	var along=(b-a).normalized()
	var across=along.cross(Vector3.UP).normalized()
	for i in n:
		var t0=float(i)/n
		var t1=float(i+1)/n
		var p0=a.lerp(b,t0)+Vector3(0,-sin(t0*PI)*.8,0)
		var p1=a.lerp(b,t1)+Vector3(0,-sin(t1*PI)*.8,0)
		var w0=sin(t0*PI)*.55+.05
		var w1=sin(t1*PI)*.55+.05
		var col=c1 if (i/2)%2==0 else c2
		for v in [p0-across*w0,p1-across*w1,p1+across*w1,p0-across*w0,p1+across*w1,p0+across*w0]:
			st.set_color(col)
			st.add_vertex(v)
	st.generate_normals()
	var m=StandardMaterial3D.new()
	m.vertex_color_use_as_albedo=true
	m.vertex_color_is_srgb=true
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	m.roughness=.9
	draw_mesh(self,st.commit(),Vector3.ZERO,m)

## Gallery forest on both banks, with babaçu palms along the water.
func forest():
	var crowns_at=[]
	var tall=[]
	for i in 5600:
		var x=_build_randf_range(-120,120)
		var z=_build_randf_range(-120,120)
		var d=shore(x,z)
		var beach=_beach(x,z)
		if d<5.5+beach*10: continue
		if Vector2(x-SHELF.x,z-SHELF.z).length()<8: continue
		var y=height(x,z)
		var h=_build_randf_range(10,18)
		crowns_at.append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3(1.2,1.0,1.2)*h),Vector3(x,y-.4,z)))
		if _build_randf()<.05: tall.append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3(1.4,1,1.4)*_build_randf_range(22,27)),Vector3(x,y-.4,z)))
		if d<26 and Vector2(x-SHELF.x,z-SHELF.z).length()<34: solid(Vector3(x,y+2,z),Vector3(.4,5,.4))
	# The high gallery canopy is broadleaf; babaçu have their own lower tier.
	if scanned:
		if _outer_ridges!=null:
			var rooted:Array=_outer_ridges.seat(self,crowns_at)
			rooted.append_array(_outer_ridges.outer_forest(self))
			CasimbuTrees.gallery(self,rooted,_outer_ridges.seat(self,tall))
		else: CasimbuTrees.gallery(self,crowns_at,tall)
	else:
		crowns(crowns_at,Vector3(.59,.75,.46) if scanned else Vector3(.6,.78,.5),[1,3] if scanned else [0,1,3],'5a4535')
		crowns(tall,Vector3(.65,.78,.49) if scanned else Vector3(.66,.8,.54),[1,3] if scanned else [0,3],'6a5644')
	palms()
	if scanned:
		# Photoreal tier: WeedsJS bands by shore distance from the river:
		# short tufts at the soggy water's edge, taller bank grass, then a
		# meadow fringe that meets the ferns and shrubs of the forest edge.
		# The rock shelf and the angler's casting lane stay clear. Grass is
		# distance-culled (Grassworks) and uses deeper, natural olive tones.
		var edge=[]
		var bank=[]
		var meadow=[]
		for i in 1400:
			var z=_build_randf_range(-36,95)
			var side=-1 if i%2 else 1
			var x=cx(z)+side*(hw(z)+_build_randf_range(-.5,8.5))
			var d=shore(x,z)
			if d<-.5 or d>9.0: continue
			if Vector2(x-SHELF.x,z-SHELF.z).length()<6.5: continue
			if side<0 and _beach(x,z)>.25 and absf(z-CAMP_Z)<7.0: continue
			var yaw:float=_build_randf()*TAU
			var pitch:float=_build_randf()*(.4 if d<1.2 else .45)
			var size_m:float=_build_randf_range(.25,.5) if d<1.2 else (_build_randf_range(.4,.85) if d<5.5 else _build_randf_range(.5,.95))
			# Consume the old RNG rolls before filtering so scenery/life aren't
			# reseeded. Sun-baked shelves have gaps; tufts collect in pockets
			# behind the edge instead of a continuous planted ribbon.
			var patch:float=noise.get_noise_2d(z*2.8+19.0,d*5.7+side*27.0)
			patch+=.34*sin(z*.83+side*1.31)+.18*sin(z*1.93+d*.7)
			if patch<(-.24 if d<1.2 else (-.10 if d<5.5 else .03)): continue
			var base_y:=drawn_height(x,z)
			if base_y<-.18 or (_beach(x,z)>.53 and d<2.2 and patch<.27): continue
			var basis:=Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,pitch)
			basis=basis.scaled(Vector3.ONE*size_m)
			# The Wetland blade is centred in Y; seat its own base at the bed.
			var p:=Vector3(x,base_y-.045,z)-basis*Vector3.DOWN*.5
			var pose:=Transform3D(basis,p)
			if d<1.2: edge.append(pose)
			elif d<5.5: bank.append(pose)
			else: meadow.append(pose)
		# The waterside kit's clumps stand where these would (_in_clump).
		edge=edge.filter(func(t): return not _in_clump(t.origin.x,t.origin.z))
		bank=bank.filter(func(t): return not _in_clump(t.origin.x,t.origin.z))
		var grass_report = CasimbuGrass.install(self,[edge,bank,meadow])
		set_meta('casimbu_grass_report',grass_report)
		var plants=['fern_02','shrub_01','shrub_03','grass_medium_01','weed_plant_02','root_cluster_01']
		var local=RandomNumberGenerator.new()
		local.seed=2211
		for i in 110:
			var z=local.randf_range(-36,90)
			var side=-1 if i%2 else 1
			var x=cx(z)+side*(hw(z)+local.randf_range(4.0,8.5))
			if side<0 and _beach(x,z)>.3: continue
			if Vector2(x-SHELF.x,z-SHELF.z).length()<4.5: continue
			if side<0 and absf(z-CAMP_Z)<7.0: continue
			var patch_scale:=local.randf_range(.7,1.6)
			var turn:=local.randf()*TAU
			var pocket:float=noise.get_noise_2d(z*2.8+19.0,shore(x,z)*5.7+side*27.0)+.34*sin(z*.83+side*1.31)
			if pocket<-.12: continue
			var asset:String=plants[i%plants.size()]
			if pocket>.18 and i%4==0: asset='fern_02'
			scenery(asset,Vector3(x,drawn_height(x,z)-.065,z),patch_scale,turn,60)
	else:
		# Bank plants and grass where the forest meets the rock.
		var plants=['fern_02','shrub_01','shrub_03','grass_medium_01','weed_plant_02','root_cluster_01']
		var local=RandomNumberGenerator.new()
		local.seed=2211
		for i in 110:
			var z=local.randf_range(-36,90)
			var side=-1 if i%2 else 1
			var x=cx(z)+side*(hw(z)+local.randf_range(2.5,7))
			if side<0 and _beach(x,z)>.3: continue
			if Vector2(x-SHELF.x,z-SHELF.z).length()<4.5: continue
			scenery(plants[i%plants.size()],Vector3(x,height(x,z)-.08,z),local.randf_range(.7,1.6),local.randf()*TAU,60)
		var grass=[]
		for i in 1400:
			var z=_build_randf_range(-36,95)
			var side=-1 if i%2 else 1
			var x=cx(z)+side*(hw(z)+_build_randf_range(1,6))
			if side<0 and _beach(x,z)>.3: continue
			if Vector2(x-SHELF.x,z-SHELF.z).length()<4: continue
			grass.append(Transform3D((Basis(Vector3.UP,_build_randf()*TAU)*Basis(Vector3.RIGHT,_build_randf()*.45)).scaled(Vector3.ONE*_build_randf_range(.35,.8)),Vector3(x,height(x,z)+.1,z)))
		reeds(grass,'6d7a3c','b9b26e',.03,1.4)
	# Midday light falling through the canopy on the east bank. Photoreal
	# tier: the sun through the volumetric fog draws real shafts instead.
	for i in (0 if scanned else 5):
		var shaft=QuadMesh.new()
		shaft.size=Vector2(5,20)
		var o=draw_mesh(self,shaft,Vector3(30+i*2,8,-14+i*8),shaded('res://maps/Shaft.gdshader',{'strength':.07,'tint':Color('fff3cf')}))
		o.rotation=Vector3(0,-.7,.4)

func palms():
	var frond_m=windy(shaded('res://maps/Frond.gdshader',{'base':Color('2f5a1e'),'tip':Color('86a03c'),'leaflets':34.0}))
	var frond=QuadMesh.new()
	frond.size=Vector2(1.9,5.4)
	frond.center_offset=Vector3(0,-2.7,0)
	var trunk=CylinderMesh.new()
	trunk.top_radius=.22
	trunk.bottom_radius=.3
	trunk.height=1.0
	trunk.radial_segments=8
	var trunks=[]
	var fronds=[]
	var placed=0
	for i in 2000:
		if placed>=90: break
		var z=_build_randf_range(-40,100)
		var side=-1 if _build_randf()<.5 else 1
		var x=cx(z)+side*(hw(z)+_build_randf_range(4,20))
		if side<0 and _beach(x,z)>.4 and shore(x,z)<14: continue
		if Vector2(x-SHELF.x,z-SHELF.z).length()<7: continue
		var p=Vector3(x,height(x,z)-.2,z)
		var tall=_build_randf_range(6,13)
		var lean=Basis(Vector3(_build_randf_range(-1,1),0,_build_randf_range(-1,1)).normalized(),_build_randf_range(0,.12))
		trunks.append(Transform3D(lean.scaled(Vector3(1,tall,1)),p+lean*Vector3(0,tall*.5,0)))
		var crown=p+lean*Vector3(0,tall,0)
		var n=_build_randi_range(10,14)
		var spin=_build_randf()*TAU
		var size=_build_randf_range(.8,1.2)
		for f in n:
			# Babaçu fronds stand up stiffly before they arch over.
			var b=Basis(Vector3.UP,spin+f*TAU/n+_build_randf_range(-.15,.15))*Basis(Vector3.RIGHT,deg_to_rad(_build_randf_range(40,110)))
			fronds.append(Transform3D(b.scaled(Vector3.ONE*size),crown))
		placed+=1
	if scanned:
		CasimbuTrees.palms(self,trunks,fronds)
	else:
		batch(trunk,trunks,paint('7a6c5a',.9))
		batch(frond,fronds,frond_m)

## Castanheira: a Brazil nut tree, straight and bare for most of its height,
## its crown spread out above the rest of the forest.
func castanheira(at:Vector3):
	var y=height(at.x,at.z)-.5
	var bark=paint('7b6a58',.92)
	if not scanned:
		draw_mesh(self,lathe([Vector2(1.6,0),Vector2(1.2,1.2),Vector2(1.0,4),Vector2(.85,20),Vector2(.7,36),Vector2(.45,44)],14,bark,false),at+Vector3(0,y,0),null)
	solid(at+Vector3(0,y+5,0),Vector3(2.4,10,2.4))
	var limbs=[]
	for i in 8:
		var a=i*TAU/8+.4
		var r=_build_randf_range(5,11)
		limbs.append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3(1.8,.8,1.8)*_build_randf_range(10,14)),at+Vector3(cos(a)*r,y+38-_build_randf_range(0,3),sin(a)*r)))
	limbs.append(Transform3D(Basis().scaled(Vector3(2.0,.9,2.0)*15),at+Vector3(0,y+40,0)))
	if scanned: CasimbuTrees.castanheira(self,at+Vector3(0,y,0),limbs)
	else: crowns(limbs,Vector3(.6,.76,.5),[0,3],'7b6a58')

# --- Life ------------------------------------------------------------------

var _turtles:=[]
var _turtle_support:=PackedVector3Array()
var _flutter:MultiMeshInstance3D
var _flutters:=[]
## The visible fish (pure state) and its drawing; neither is saved.
var _sight=null
var _sight_view=null
var _features:={}
var _period:='day'
var _last_sight_rise_msec:=-1

func life():
	# White-banded swallows low over the pool, macaws high, vultures higher.
	var low_swallow=flock(Vector3(cx(-2),2.4,-2),13,7,.38,Color('20283c'),Color('f1f1ee'),9.0,'swallow')
	if scanned:preload('res://maps/photoreal/CasimbuSwallow.gd').replace(low_swallow)
	var macaws=flock(Vector3(-10,24,-40),50,2,1.6,Color('c8262a'),Color('2a5bb0'),3.6,'macaw')
	if scanned:preload('res://maps/photoreal/FlockLooks.gd').macaws(self,macaws)
	flock(Vector3(20,34,-10),70,4,1.2,Color('2a2a2a'),Color('101010'),4.6,'vulture')
	fish_rises(keep('rise_spots',scan_rise_spots.bind(95,2.5,-.6)),8.0,.4,Color('7a7b62'))
	drift('motes',Vector3(32,5,-2),Vector3(5,3,14),60,{'blink':0.0,'color':Color('fff3d0'),'size':.02,'wander':.7,'rise':.5,'strength':.45})
	# The falls roar upstream; the rapids and riffles chatter as you pass.
	for c in [-9.5,4.5]:
		emitter('res://maps/audio/waterfall.ogg',Vector3(cx(FALL_Z)+c,1.0,FALL_Z+2),11,-3.0,110)
	emitter('res://maps/audio/riffle_near.ogg',Vector3(cx(-26),.3,-26),9,-2.0,70)
	for z in [44.0,72.0]:
		emitter('res://maps/audio/riffle_near.ogg',Vector3(cx(z),.3,z),6,-5.0,45)
	emitter('res://maps/audio/jungle_near.ogg',Vector3(-44,8,-6),22,-10.0,120)
	emitter('res://maps/audio/jungle_near.ogg',Vector3(42,8,24),22,-12.0,120)
	turtles()
	_setup_sight()
	butterflies()

## Tracajá basking on their rock; one slides into the water now and then
## and climbs back out a while later.
func turtles():
	var shell_m=paint('3b3a2c',.55)
	var skin_m=paint('5a5a44',.8)
	var spot_m=paint('e6c23a',.6)
	var spots=[Vector3(-.55,.0,-.25),Vector3(.05,.08,.15),Vector3(.65,-.02,-.1)]
	for i in spots.size():
		var t=Node3D.new()
		add_child(t)
		var p=TURTLE_ROCK+spots[i]+Vector3(0,.3,0)
		t.position=p
		t.rotation.y=_build_randf()*TAU
		if scanned:
			CasimbuTurtleBody.build(self,t,p,t.rotation.y,_turtle_support)
		else:
			var shell=SphereMesh.new()
			shell.radius=.2
			shell.height=.16
			var s=draw_mesh(t,shell,Vector3(0,.05,0),shell_m)
			s.scale=Vector3(1,1,1.25)
			var plastron=CylinderMesh.new()
			plastron.top_radius=.19
			plastron.bottom_radius=.17
			plastron.height=.04
			var pl=draw_mesh(t,plastron,Vector3(0,.0,0),skin_m)
			pl.scale=Vector3(1,1,1.25)
			var head=SphereMesh.new()
			head.radius=.055
			head.height=.1
			var hd=draw_mesh(t,head,Vector3(0,.06,-.31),skin_m)
			hd.scale=Vector3(1,.9,1.4)
			# The yellow spots on a young tracajá's head.
			var dot=SphereMesh.new()
			dot.radius=.018
			dot.height=.036
			for sx in [-1,1]: draw_mesh(t,dot,Vector3(sx*.035,.09,-.33),spot_m)
		_turtles.append({'node':t,'home':p,'away':0.0,'next':motion_rng.randf_range(25,70),'slide':-1.0})

func _turtle(dt:float):
	for tt in _turtles:
		var n:Node3D=tt.node
		if tt.slide>=0.0:
			tt.slide+=dt
			var u=minf(tt.slide/1.2,1.0)
			var dir=Vector3(-sin(n.rotation.y),0,-cos(n.rotation.y))
			n.position=tt.home+dir*u*.9+Vector3(0,-u*u*.55,0)
			n.rotation.x=-u*.5
			if u>=1.0:
				n.visible=false
				_splash_at(n.position,-26.0)
				_ring_at(Vector3(n.position.x,0,n.position.z),.7)
				tt.slide=-1.0
				tt.away=motion_rng.randf_range(30,80)
			continue
		if not n.visible:
			tt.away-=dt
			if tt.away<=0:
				n.position=tt.home
				n.rotation.x=0
				n.visible=true
				tt.next=motion_rng.randf_range(40,120)
			continue
		# Now and then a head lifts and turns.
		n.rotation.y+=sin(_clock*.3+tt.home.x*3)*.02*dt
		tt.next-=dt
		if tt.next<=0: tt.slide=0.0

## The sight-casting fish state and its drawing. The piranha shoal, two
## peacock bass, three tambaqui and one aimara are defined here on the real
## water (depth by height()); payara rises are fed from the map's own rises.
func _setup_sight():
	_sight=SightFish.new()
	var rng=RandomNumberGenerator.new()
	rng.seed=73021
	_sight.setup(_sight_tracks(),rng,_shadow_dir())
	_sight_view=CasimbuSightView.new()
	add_child(_sight_view)
	_sight_view.setup(self,_sight)
	_features=SightFeatures.describe(self)

## Unit horizontal direction of the sun's shadow, opposite the light.
func _shadow_dir()->Vector3:
	var z=sun.basis.z
	var flat=Vector3(-z.x,0,-z.z)
	return flat.normalized() if flat.length()>0.001 else Vector3.ZERO

func _sight_depth_y(x:float,z:float,fraction:float)->float:
	var depth=maxf(-height(x,z),.25)
	return -clampf(depth*fraction,.18,maxf(.18,depth-.22))

func _sight_bottom_y(x:float,z:float)->float:
	return height(x,z)+.16

## A deeper holding point for a startled fish; fish y sits above the bed.
func _sight_deep(x:float,z:float)->Vector3:
	return Vector3(x,minf(height(x,z)+.45,-.35),z)

func _sight_loop(x:float,z:float,rx:float,rz:float,fraction:float,n:=40)->PackedVector3Array:
	var out:=PackedVector3Array()
	for i in n:
		var a:=TAU*float(i)/float(n)
		var px:=x+cos(a)*rx
		var pz:=z+sin(a)*rz
		out.append(Vector3(px,_sight_depth_y(px,pz,fraction),pz))
	return out

func _sight_tracks()->Array:
	# Centres keep every fish 5-20 m from the shelf (spawn x 17.3, z 0);
	# the peacock bass turn 3-5 m off the right bank; the aimara rests on the
	# bottom beside a shelf boulder.
	var aimara:=Vector3(13.0,_sight_bottom_y(13.0,-2.8),-2.8)
	return [
		{'species_id':'red_piranha','path':_sight_loop(12.8,4.5,1.2,1.0,.22),'count':1,'phase':0.0,'deep':_sight_deep(10.2,4.0)},
		{'species_id':'peacock_bass','path':_sight_loop(12.4,-5.5,.65,1.5,.43),'count':2,'phase':.1,'deep':_sight_deep(8.6,-4.6)},
		{'species_id':'tambaqui','path':_sight_loop(10.5,5.5,1.2,1.5,.55),'count':3,'phase':.2,'deep':_sight_deep(8.2,4.0)},
		{'species_id':'aimara','pos':aimara,'heading':Vector3(-.7,0,.7),'count':1,'closed':false,'deep':_sight_deep(10.2,-2.2)},
	]

## Rule 4 asks _swim's centre and direction from the state.
func shoal_center()->Vector3:
	return _sight.shoal_center() if _sight!=null else Vector3.ZERO
func shoal_heading()->Vector3:
	return _sight.shoal_heading() if _sight!=null else Vector3.ZERO

## Feet on the bank (Lake calls this every physics frame). Visible fish flee
## by their footstep and shadow distances; invisible ones are not listed.
func tread(at:Vector3,speed:float,dt:float,low:=false,line_out:=false)->void:
	if _sight==null: return
	# WeatherLook turns the sun at dawn, dusk and night; the shadow lantern
	# must follow the sun that is actually drawn, not the one at setup.
	_sight.shadow_dir=_shadow_dir()
	_sight.tread(at,speed,dt,low,line_out)

## Only payara rise in the deep pool at dawn and dusk; other rises keep
## their ordinary spot bonus and nothing hidden is started.
func _note_payara_rise():
	if _sight==null or rises.is_empty(): return
	var r:Dictionary=rises[rises.size()-1]
	var stamp:=int(r.get('msec',0))
	if stamp==_last_sight_rise_msec: return
	_last_sight_rise_msec=stamp
	if _period!='dawn' and _period!='dusk': return
	var p:Vector3=r.at
	if height(p.x,p.z)<=-1.5: _sight.note_rise(Vector3(p.x,0,p.z),true)

## Yellow sulphur butterflies over the beach: each flutters on its own path
## and flaps by folding its two wings.
func butterflies():
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sx in [-1.0,1.0]:
		var w=[Vector3(0,0,-.012),Vector3(.045*sx,0,-.03),Vector3(.05*sx,0,.012),Vector3(.03*sx,0,.035),Vector3(0,0,.02)]
		for tri in [[0,1,2],[0,2,4],[2,3,4]]:
			for i in tri: st.add_vertex(w[i])
	st.generate_normals()
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=st.commit()
	mm.instance_count=22
	unseen(mm)
	_flutter=MultiMeshInstance3D.new()
	_flutter.multimesh=mm
	var m=StandardMaterial3D.new()
	m.albedo_color=Color('f4d63a')
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	m.roughness=.8
	m.emission_enabled=true
	m.emission=Color('6a5a10')
	_flutter.material_override=m
	_flutter.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bx=cx(CAMP_Z)-hw(CAMP_Z)-5
	_flutter.position=Vector3(bx,height(bx,CAMP_Z)+.6,CAMP_Z-4)
	_flutter.custom_aabb=AABB(Vector3(-14,-2,-20),Vector3(28,8,40))
	add_child(_flutter)
	for i in mm.instance_count:
		_flutters.append({'seed':motion_rng.randf()*900.0,'beat':motion_rng.randf_range(9,14),'last':Vector3.ZERO})
func _flit():
	if _flutter==null: return
	var t=_clock
	var mm:MultiMesh=_flutter.multimesh
	for i in _flutters.size():
		var b=_flutters[i]
		var sd:float=b.seed
		var p=Vector3(_track.get_noise_2d(t*1.6,sd)*9,.4+absf(_track.get_noise_2d(t*3,sd+20))*1.4,_track.get_noise_2d(t*1.6,sd+60)*16)
		var v:Vector3=p-b.last if b.last!=Vector3.ZERO else Vector3(0,0,-1)
		b.last=p
		var heading=atan2(-v.x,-v.z) if v.length_squared()>1e-9 else 0.0
		var fold=absf(sin(t*b.beat+sd))
		# Wings fold up about the body axis: scale x down and tip them up.
		var basis=Basis(Vector3.UP,heading)*Basis(Vector3.FORWARD,0.0).scaled(Vector3(.2+.8*(1-fold),1,1))
		mm.set_instance_transform(i,Transform3D(basis*Basis(Vector3.RIGHT,.2),p+Vector3(0,fold*.02,0)))

func _process(dt):
	super(dt)
	_turtle(dt)
	_flit()
	if _sight!=null:
		_sight.tick(dt)
		_note_payara_rise()
		if _sight_view!=null: _sight_view.sync(_sight,_clock)
