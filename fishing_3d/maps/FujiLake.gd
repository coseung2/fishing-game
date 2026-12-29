extends 'res://maps/MapBase.gd'
## 후지 호숫가: a lake at the foot of Mt Fuji in autumn, in the manner of the
## Fuji Five Lakes in Yamanashi. The angler fishes from a granite embankment
## promenade with stone lanterns; across the still water the snow-capped cone
## stands mirrored in the lake. A red arched bridge leads to a little shrine
## island with a torii in the shallows; rental rowboats wait at a wooden
## jetty; black pines and red maples line the shore.

const CENTER:=Vector3(0,0,-74)
const WALK:=1.0
const FUJI:=Vector3(-40,0,-372)
## The shrine island: its centre (x, z), the radius of its ground, and how
## far round it no line is cast and the nature kit keeps off.
const ISLAND:=Vector2(34,-18)
const ISLAND_R:=7.5
const ISLAND_CLEAR:=9.0
## Room round the torii in the shallows.
const TORII_CLEAR:=3.0
## On the island: the hokora (x, z) and its turn, facing the stepping stones
## that come in from the bridge's end.
const SHRINE:=Vector2(36,-21)
const SHRINE_YAW:=-.55
const ISLAND_PATH:=[Vector2(30.1,-12.0),Vector2(31.0,-13.7),Vector2(32.4,-15.1),Vector2(33.5,-16.7),Vector2(34.3,-18.3),Vector2(35.2,-19.7)]
## Half the width of the built ground (ground(220, 1.1)).
const GROUND_HALF:=121.0
const Walker:=preload('res://Walker.gd')
const Timber:=preload('res://maps/photoreal/Timber.gd')
const Mesher:=preload('res://assets/AquariumMeshes.gd')
const WornStone:=preload('res://maps/photoreal/WornStone.gd')
const ArrivalPrefetch:=preload('res://maps/photoreal/ArrivalPrefetch.gd')
## The wooded headland on the east shore: one broad back that comes down from
## the hill to the lake and cuts the straight way along the water. Its ridge
## line as (x, z, height of the top above the lake).
const CREST:=[Vector3(62,-17,3.6),Vector3(68,-10,6.0),Vector3(73,-1,8.0),Vector3(74,8,9.8),Vector3(75,18,11.0)]
## The flanks fall this much a metre (about thirty degrees).
const FLANK:=.6
## A short rock face along the foot on the near side, which nobody climbs; the
## stairs are cut through it. The headland is on its left going along it.
const SCARP:=[Vector2(73,-19.5),Vector2(67,-22.5),Vector2(61,-23.8),Vector2(56.5,-20.5),Vector2(54,-15),
	Vector2(54,-9),Vector2(55.5,-3),Vector2(58.5,4),Vector2(63,10),Vector2(68,15),Vector2(71,20),Vector2(73,28)]
const SCARP_HIGH:=2.3
## The stairs over it: foot by the lake path, the crest, the foot beyond.
const STAIR:=[Vector2(56,11),Vector2(75,18),Vector2(89,-3)]
## The crest the stairs reach, where the mountain opens again.
const STAIR_TOP:=11.0
## The other fork: a shore path under the rock face, out to the tip.
const LEDGE:=[Vector2(37,3),Vector2(46,-3),Vector2(52,-9),Vector2(52,-16),Vector2(55,-21.5),Vector2(60,-25.5),Vector2(64,-25.8)]
const LEDGE_TOP:=.5
## No tree stands this near the stairs or the ledge.
const PATH_ROOM:=3.0
## From the crest, no tree this side of the line to the summit (degrees), so
## far out (metres).
const VIEW_HALF:=18.0
const VIEW_REACH:=60.0
## One great cedar by the crest, seen over the wood from the promenade.
const GREAT_CEDAR:=Vector2(79,24)
const GREAT_CEDAR_TALL:=19.0
const CEDAR_NEAR:=130.0

## Photoreal tier: 2K scans for the bridge's, shrine's, jetty's and rowboats'
## repeated flat wood and vermilion/black paint colours (merged into
## look.paint in _ready; the web tier keeps its flat materials).
const PAINTS={
	'855841':{'scan':'weathered_brown_planks','scale':.45,'tint':.32,'rough':.87},
	'704d3b':{'scan':'weathered_brown_planks','scale':.45,'tint':.28,'rough':.86},
	'936447':{'scan':'weathered_brown_planks','scale':.45,'tint':.3,'rough':.86},
	'432e27':{'scan':'old_wood_floor','scale':.5,'tint':.22,'rough':.9},
	'6b4836':{'scan':'weathered_brown_planks','scale':.5,'tint':.32,'rough':.86},
	'c23b22':{'scan':'wood_peeling_paint_weathered','scale':.55,'tint':.55,'rough':.7},
	'd0401f':{'scan':'wood_peeling_paint_weathered','scale':.55,'tint':.55,'rough':.65},
	'1d1b1a':{'scan':'old_wood_floor','scale':.5,'detail_only':true,'rough':.6},
	'1c1b1b':{'scan':'old_wood_floor','scale':.5,'detail_only':true,'rough':.55},
}

func _init():
	super()
	walk_radius=105.0

func lake_radius(a:float)->float:
	return 1.0+.06*sin(a*3.0+1.1)+.04*sin(a*5.0+.2)
func shore(x,z):
	if _on_island(x,z): return 1.0
	if absf(x-30)<1.6 and z>-10 and z<9.5: return 1.0
	var s:=_bank(x,z)
	if s>=0.0 or not _by_headland(x,z): return s
	return maxf(s,_head_shore(x,z))
## Metres from the lake's own edge, before the headland.
func _bank(x,z)->float:
	var v=Vector2((x-CENTER.x)/100.0,(z-CENTER.z)/84.0)
	return (v.length()-lake_radius(v.angle()))*84.0
func _on_island(x,z)->bool:
	return Vector2(x,z).distance_to(ISLAND)<ISLAND_R
func height(x,z):
	var h:float=_lie(x,z)
	if not _by_headland(x,z): return h
	var face:=_along(SCARP,x,z)
	if _inland(x,z,face):
		var up:=maxf(h,_back(x,z))
		# The rock face: a short step up from the path or the ground before it.
		var foot:=maxf(h,LEDGE_TOP)
		up=maxf(up,foot+_lip(x,z,h,face))
		h=lerpf(maxf(h,minf(up,foot)),up,smoothstep(0.0,.9,face.x))
	else: h=_ledge(x,z,h,face)
	return _stairs(x,z,h)
## The lie of the land without the headland.
func _lie(x,z)->float:
	var v=Vector2((x-CENTER.x)/100.0,(z-CENTER.z)/84.0)
	var s=(v.length()-lake_radius(v.angle()))*84.0
	var isl=ISLAND_R-Vector2(x,z).distance_to(ISLAND)
	if isl>0: return minf(isl*.3,1.4)-.2
	if s<0: return -(.4+minf(-s,40)*.14)+noise.get_noise_2d(x*.3,z*.3)*.2
	# A level promenade along the south shore, rising woods behind it.
	var prom=1.0-smoothstep(8,13,s)
	var h=lerpf(WALK+maxf(0,s-10)*.2,WALK,prom)
	# Past its ends the bank steepens into the hills over thirty metres.
	if z<-10: h=lerpf(minf(s,4)*.2+maxf(0,s-4)*.45,h,smoothstep(-40.0,-10.0,z))
	h+=maxf(0,s-24)*(.5+.3*noise.get_noise_2d(x*.25,z*.25))
	return minf(h,60)+smoothstep(10,20,s)*noise.get_noise_2d(x*.8,z*.8)*.8
func ground_color(x,z)->Color:
	if Vector2(x,z).distance_to(ISLAND)<ISLAND_R+.6: return _island_color(x,z)
	var s:=_bank(x,z)
	var n=noise.get_noise_2d(x*2,z*2)
	var high:=0.0
	if _by_headland(x,z):
		var up:float=height(x,z)
		var wet:=maxf(s,_head_shore(x,z))
		# Damp earth along the foot of the rock and up its face, where the
		# gravel of the lake bed would otherwise run up it.
		if up>-.05 and _along(SCARP,x,z).x<2.3 and _along(STAIR,x,z).x>1.6 and _along(LEDGE,x,z).x>_ledge_half(x,z)*.8:
			return Color('4a4430').lerp(Color('62573a'),.5+n)
		if up>.05 and wet>0.0:
			# Packed earth on the stairs, earth and gravel on the shore path,
			# rock on the face, the wood's floor over the rest.
			if _along(STAIR,x,z).x<1.6: return Color('6f5a40').lerp(Color('82694a'),.5+n*.5)
			if _along(LEDGE,x,z).x<_ledge_half(x,z)+.3 and up<1.2:
				var grit:=Color('6d6251').lerp(Color('8a7f6b'),.5+n)
				return Color(grit.r,grit.g,grit.b,clampf(.45+n*1.6,0.0,1.0))
			high=up-_lie(x,z)
			var steep:=maxf(absf(height(x+.6,z)-height(x-.6,z)),absf(height(x,z+.6)-height(x,z-.6)))/1.2
			if high>.3 and steep>1.0:
				return Color('6a675c').lerp(Color('8a8676'),.5+n*.5)
			if high>.3: s=maxf(s,11.0) # No paving up there.
	if s<0 and high<=.3:
		var bed=Color('a49a84').lerp(Color('6e6a5c'),clampf(-s/10,0,1))
		return Color(bed.r,bed.g,bed.b,0)
	# Pale granite chippings on the promenade, leaf litter under the trees.
	var paved=(1.0-smoothstep(8.5,10.5,s))*smoothstep(-18.0,-10.0,z)
	var c=Color('d9d4c8').lerp(Color('cdc7b8'),.5+n*.5).lerp(Color('6b7a44').lerp(Color('8a7a46'),.5+n*.5)*(.95+.08*n),1.0-paved)
	if scanned:
		# Photoreal tier: a dark wet mud and pebble band at the natural
		# waterline, drying out over the first metre of bank.
		var wet=1.0-smoothstep(.05,1.25,s+noise.get_noise_2d(x*2.1,z*2.1)*.3)
		c=c.lerp(Color('433b30'),wet*.62)
	return Color(c.r,c.g,c.b,1.0-paved)
## The island: the lake's gravel under water, wet stones at the waterline,
## moss and fallen leaves inland. Alpha 0 is the gravel scan, 1 the forest floor.
func _island_color(x:float,z:float)->Color:
	var h:float=height(x,z)
	var n=noise.get_noise_2d(x*2.6,z*2.6)
	if h<-.06:
		var s:=_bank(x,z)
		var bed:=Color('a49a84').lerp(Color('6e6a5c'),clampf(-s/10,0,1))
		return Color(bed.r,bed.g,bed.b,0)
	var wet:=Color('4a4438').lerp(Color('6a6354'),clampf(.5+n,0,1))
	var floor_:=Color('566232').lerp(Color('7a6440'),clampf(.5+noise.get_noise_2d(x*5.0,z*5.0)*1.6,0,1))
	var inland:=smoothstep(.12,.45,h+n*.2)
	var c:=wet.lerp(floor_,inland)
	return Color(c.r,c.g,c.b,inland)
func spawn()->Dictionary:
	return {'position':Vector3(-3,WALK+.62,12.5),'yaw':.12,'pitch':-.1}
func reset_point()->Dictionary:
	return spawn()
func cast_blocked(target:Vector3)->bool:
	if Vector2(target.x,target.z).distance_to(ISLAND)<ISLAND_CLEAR: return true
	if absf(target.x-30)<3 and target.z>-12: return true
	if Vector2(target.x-TORII.x,target.z-TORII.z).length()<TORII_CLEAR: return true
	if absf(target.x+24)<3 and target.z>-1: return true
	return false
func ambience()->Dictionary:
	return {'birds':-20.0,'wind':-25.0,'shore':-13.0,'shore_stream':'res://maps/audio/lapping_lake.ogg'}

const TORII:=Vector3(27,0,-25)

## The first ground and stone skins are ordinary immutable texture loads.
## Start only these eight at most; Fidelity.scan() still takes them in its usual
## order through REUSE. No privately loaded tree/cover geometry is requested.
func _arrival_textures()->Array:
	var paths:Array=[]
	if not scanned or not Fidelity.photoreal(): return paths
	var g:Variant=look.get('ground',{})
	if g is Dictionary and look.has('ground'):
		for id in [g.get('main',''),g.get('alt',g.get('main',''))]:
			var prefix:=Fidelity.DIR+str(id)
			if ResourceLoader.exists(prefix+'_diff.webp'):
				for suffix in ['_diff.webp','_nor.webp','_arm.webp']: paths.append(prefix+suffix)
	# _toros() always asks Timber.finish for mossy_rock in the embankment.
	# Only two of that scan fit the eight-resource cohort; ARM loads as before.
	var stone:=Fidelity.DIR+'mossy_rock'
	if ResourceLoader.exists(stone+'_diff.webp'):
		paths.append_array([stone+'_diff.webp',stone+'_nor.webp'])
	return paths

func build():
	var arrival:=ArrivalPrefetch.new()
	arrival.request(_arrival_textures())
	Props.bind_place(self,PAINTS)
	_seed_construction(3776)
	set_wind(Vector2(.4,.9),.3)
	terrain()
	embankment()
	arrival.close() # Collect our own requests even when synchronous loads joined them.
	shrine_island()
	jetty()
	woods()
	headland()
	weather({
		'horizon':Vector3(.80,.87,.95),'zenith':Vector3(.22,.42,.76),
		'cloud_light':Vector3(1,1,1),'cloud_dark':Vector3(.72,.78,.86),'cover':Vector2(.5,.82),
		'ambient':Color('cfdcea'),'ambient_energy':.82,
		'fog':.0021,'fog_sky':.25,'fog_color':Color('b6c8dc'),'sun_scatter':.05,
		'sun_angle':Vector3(-30,22,0),'sun_color':Color('fff4e2'),'sun_energy':1.18,
		'deep':Vector3(.05,.15,.24),'shallow':Vector3(.1,.22,.24),
		'reflect_far':Vector3(.85,.92,1.0),'reflect_near':Vector3(.7,.8,.88),
		'murk':.5,'water_size':520.0,'water_at':Vector3(0,0,-140),
		'tonemap':Environment.TONE_MAPPER_FILMIC,'exposure':1.06,'white':6.0,'bloom':.16,
		'mirror_far':4000.0,
	})
	_bed_light()
	fuji()
	# Wooded hills round the lake, lower ones in front of the mountain.
	var west:=ridges(CENTER,210,-PI*.95,-PI*.25,46,'40553c',.6,140,1.0)
	var east:=ridges(CENTER,210,PI*.25,PI*.95,52,'3f533b',.6,140,7.0)
	var front:=ridges(Vector3(0,0,-60),230,-PI*.3,PI*.3,20,'34472f',.5,120,13.0)
	if _hill_forest(): _plant_hills(west,east,front)
	life()
	Props.release()

## Photoreal tier: the shape of the light net on the bed, from the look's kit
## (WaterReal.gdshader; MapBase.weather() already hands over its strength).
func _bed_light()->void:
	var kit=look.get('kit')
	if not scanned or not kit is Dictionary or not water is MeshInstance3D: return
	var m=(water as MeshInstance3D).material_override
	for k in ['caustic_scale','caustic_fade','caustic_ripple','bed_lift']:
		if m is ShaderMaterial and kit.has(k): m.set_shader_parameter(k,float(kit[k]))

## The lake's ground: leaf litter in the woods, gravel on the promenade.
func terrain():
	noise.seed=2236
	noise.frequency=.05
	var land:MeshInstance3D=ground(220,1.1,preload('res://nature/forest_floorDiffuse.webp'),preload('res://nature/forest_floornor_gl.webp'),.25,.55,
		[preload('res://assets/materials/bicolour_gravel_diff.webp'),preload('res://assets/materials/bicolour_gravel_nor.webp'),.5,1.7])
	# The scans are laid from the side on the steep faces too, where the plan
	# projection drags them out into streaks.
	var skin:=land.material_override if land.material_override!=null else land.mesh.surface_get_material(0)
	if skin is ShaderMaterial: (skin as ShaderMaterial).set_shader_parameter('steep',1.0)

## The mountain: a concave cone, snow on its upper third in streaks down its
## gullies, darker volcanic rock below. Vertex colours carry the shading.
func fuji():
	# Photoreal tier: the real mountain from elevation data, at its real
	# proportions and real bearing from Kawaguchiko (16.9 km NNE of the
	# summit), set back beyond the lake's hills so its foot hides behind
	# them. In life it rises about 10 degrees there; photographs from the
	# shore are taken long, so it is drawn about 14 degrees high (the
	# telephoto view).
	if scanned:
		var eye:=Vector3(spawn().position.x,0,spawn().position.z)
		var dir:=(Vector3(FUJI.x,0,FUJI.z)-eye).normalized()
		var far:=float(look.get('fuji_distance',2400.0))
		var rise:=deg_to_rad(float(look.get('fuji_degrees',14.0)))
		# The plains and lower forest round the foot (below about 1300 m)
		# stand behind the lake's own hills in life; they sink below the
		# horizon here, so the mountain rises straight out of those hills.
		var floor_m:=float(look.get('fuji_floor',1300.0))
		var scale:=tan(rise)*far/(3745.0-floor_m)
		if dem_mountain('fuji',eye+dir*far,scale,floor_m,eye,Vector2(2600,16700),12.0,1,
				look.get('fuji',{}))!=null:
			return
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var H=124.0
	var R=226.0
	var seg=128
	var rings=44
	# The air between the lake and the mountain, mixed in once as for ridges,
	# but lighter: on a clear autumn day the cone stands out sharp.
	var air=clampf(1.0-exp(-haze_density*FUJI.length()*.5),0.0,.5)
	var verts=[]
	for j in rings+1:
		# Rings bunch up toward the summit, where the profile turns fastest.
		var t=sin(float(j)/rings*PI*.5)
		var row=[]
		for i in seg+1:
			var a=TAU*i/seg
			var gully=noise.get_noise_1d(a*40)*.5+noise.get_noise_1d(a*110)*.25
			# Concave flanks that steepen toward a broad summit, whose rim
			# rounds over into a nearly flat top instead of a cut-off plug.
			var r=R*(pow(1.0-t,1.9)*.95+.05*sqrt(maxf(0.0,1.0-pow(t,20.0))))*(1.0+gully*.05*(1-t))
			row.append(Vector3(cos(a)*r,H*t,sin(a)*r))
		verts.append(row)
	for j in rings:
		for i in seg:
			for v in [[j,i],[j+1,i],[j+1,i+1],[j,i],[j+1,i+1],[j,i+1]]:
				var p:Vector3=verts[v[0]][v[1]]
				var t=p.y/H
				var a=TAU*v[1]/seg
				var streak=noise.get_noise_1d(a*90)*.16+noise.get_noise_1d(a*31)*.08
				var snow=smoothstep(.64+streak,.69+streak,t)
				# Lit from the south-west: the right flank falls into shade.
				var gully=.94+.12*noise.get_noise_1d(a*60)
				var lit=(.7+.3*cos(a-PI*.75))*gully
				var rock=Color('7b87a6').lerp(Color('8a849a'),clampf(t*1.3,0,1))*lit
				var c=rock.lerp(Color('f6f8fc')*lerpf(.76,1.0,lit),snow)
				st.set_color(c.lerp(haze_color,air*(1.25-t*.85)))
				st.add_vertex(p)
	st.generate_normals()
	var m=StandardMaterial3D.new()
	m.vertex_color_use_as_albedo=true
	m.vertex_color_is_srgb=true
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	m.disable_fog=true
	var o=draw_mesh(self,st.commit(),FUJI+Vector3(0,-14,0),m)
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func embankment():
	var granite=surface('concrete_wall_004',.5,Color('c9c4b8'))
	var paving=surface('concrete_floor_worn_001',.35,Color('cfc9bc'))
	# The wall's face follows the shore, in short straight runs.
	var x=-46.0
	while x<26:
		var z0=_shore_z(x)
		var z1=_shore_z(x+4)
		var mid=Vector3(x+2,WALK-1.3,(z0+z1)*.5)
		var yaw=atan2(z1-z0,4.0)
		slab(Transform3D(Basis(Vector3.UP,-yaw),mid),Vector3(4.05,2.6,.9),granite,false)
		slab(Transform3D(Basis(Vector3.UP,-yaw),mid+Vector3(0,1.32,.0)),Vector3(4.1,.12,1.1),paving,false)
		x+=4
	# Stone lanterns (toro) along the promenade.
	var lantern_feet:=[]
	for lx:float in [-38.0,-22.0,-8.0,8.0,21.0]: lantern_feet.append(Vector3(lx,WALK,_shore_z(lx)+2.6))
	_toros(lantern_feet)
	# Benches and anglers' things.
	scenery('painted_wooden_bench',Vector3(-14,WALK,_shore_z(-14)+3.6),1.6,PI,90)
	scenery('painted_wooden_bench',Vector3(14,WALK,_shore_z(14)+3.6),1.6,PI,90)
	prop('rod_pod',Vector3(-2.2,WALK,_shore_z(-2.2)+.9),0.0)
	prop('ice_box',Vector3(-4.6,WALK,13.4),.2)
	prop('fold_chair',Vector3(-1.7,WALK,13.6),.3)
	scenery('wicker_basket_01',Vector3(-5.2,WALK,12.6),.42,.5)
	for lx in [-30.0,0.0,30.0]:
		scenery('street_lamp_01',Vector3(lx+5,WALK,_shore_z(lx+5)+6.5),4.4,PI,110)
func _shore_z(x:float)->float:
	var z=12.0
	while z>-10 and shore(x,z)>0: z-=.25
	return z+.25

## The stone lanterns along the promenade: a hexagonal footing, a waisted
## shaft, a firebox with barred windows and a broad cap whose corners curl.
## All of them go into one mesh of stone and one of panes; each panes' light
## burns with the shrine's lanterns (hear), so none shows by day.
func _toros(feet:Array)->void:
	var stone:=Mesher.surface()
	var panes:=Mesher.surface()
	for i in feet.size():
		var at:Vector3=feet[i]
		_toro(stone,panes,at,i*17.0)
		solid(at+Vector3(0,.9,0),Vector3(.6,1.8,.6))
		var lamp:=OmniLight3D.new()
		lamp.position=at+Vector3(0,1.33,0)
		lamp.light_color=Color('ffb060')
		lamp.omni_range=3.2
		lamp.omni_attenuation=.9
		lamp.light_size=.12
		lamp.light_specular=.3
		lamp.distance_fade_enabled=true
		lamp.distance_fade_begin=28.0
		lamp.distance_fade_length=8.0
		add_child(lamp)
		_lanterns.append(lamp)
	Timber.put(self,stone,Timber.finish('mossy_rock',1.0,Color('b9b4a6'),.95))
	var paper:=StandardMaterial3D.new()
	paper.albedo_color=Color('2b241c')
	paper.roughness=.9
	paper.emission_enabled=true
	paper.emission=Color('ffa552')
	Timber.put(self,panes,paper).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lantern_panes.append(paper)
	_burn()

func _toro(stone:SurfaceTool,panes:SurfaceTool,at:Vector3,seed_value:float)->void:
	_turned(stone,at,[Vector2(0,0),Vector2(.4,0),Vector2(.43,.03),Vector2(.43,.15),Vector2(.39,.19),Vector2(.2,.23),Vector2(0,.23)],6,seed_value)
	_turned(stone,at,[Vector2(.17,.2),Vector2(.15,.32),Vector2(.13,.56),Vector2(.165,.585),Vector2(.165,.645),Vector2(.13,.67),Vector2(.14,.94),Vector2(.18,1.0)],12,seed_value+1.0)
	_turned(stone,at,[Vector2(0,.99),Vector2(.2,.99),Vector2(.33,1.07),Vector2(.355,1.09),Vector2(.355,1.13),Vector2(.32,1.155),Vector2(0,1.155)],6,seed_value+2.0)
	for y:float in [1.15,1.47]:
		_turned(stone,at,[Vector2(0,y),Vector2(.245,y),Vector2(.26,y+.012),Vector2(.26,y+.038),Vector2(.245,y+.05),Vector2(0,y+.05)],6,seed_value+y)
	_turned(panes,at,[Vector2(.19,1.19),Vector2(.19,1.48)],6,0.0,0.0)
	for k in 6:
		var corner:=k*TAU/6.0
		Timber.piece(stone,Transform3D(Basis(Vector3.UP,PI/2-corner),at+Vector3(cos(corner)*.222,1.335,sin(corner)*.222)),Vector3(.06,.29,.055),.012)
		# The two solid sides face the water and the hill: walking the path
		# one sees the bars.
		var face:=corner+TAU/12.0
		var out:=Vector3(cos(face),0,sin(face))
		var turn:=Basis(Vector3.UP,PI/2-face)
		if k==1 or k==4:
			Timber.piece(stone,Transform3D(turn,at+out*.185+Vector3(0,1.335,0)),Vector3(.2,.29,.035),.008)
		else:
			for x:float in [-.04,.04]: Timber.piece(stone,Transform3D(turn,at+out*.197+turn.x*x+Vector3(0,1.335,0)),Vector3(.018,.29,.022),.004)
			Timber.piece(stone,Transform3D(turn,at+out*.197+Vector3(0,1.335,0)),Vector3(.2,.018,.022),.004)
	_toro_cap(stone,at)
	_turned(stone,at,[Vector2(0,1.84),Vector2(.12,1.84),Vector2(.125,1.87),Vector2(.07,1.9),Vector2(.095,1.95),Vector2(.115,2.0),Vector2(.085,2.06),Vector2(.025,2.11),Vector2(0,2.135)],14,seed_value+3.0,.004)

## The lantern's cap: six hollow slopes, the eaves lifted toward the corners,
## each corner ending in a curl.
func _toro_cap(tool:SurfaceTool,at:Vector3)->void:
	for k in 6:
		var a:=Vector3(cos(k*TAU/6.0),0,sin(k*TAU/6.0))
		var b:=Vector3(cos((k+1)*TAU/6.0),0,sin((k+1)*TAU/6.0))
		var eave:=func(u:float)->Vector3:
			return at+a.lerp(b,u)*.54+Vector3(0,1.55+.07*pow(absf(u*2.0-1.0),3.0),0)
		var slope:=func(u:float,v:float)->Vector3:
			var low:Vector3=eave.call(u)
			var high:Vector3=at+a.lerp(b,u)*.09+Vector3(0,1.87,0)
			var p:=low.lerp(high,v)
			p.y=lerpf(low.y,high.y,pow(v,1.7))
			return p
		var out:=(a+b).normalized()
		for i in 6:
			var u0:=i/6.0
			var u1:=(i+1)/6.0
			for j in 5:
				_slab_face(tool,slope.call(u0,j/5.0),slope.call(u1,j/5.0),slope.call(u1,(j+1)/5.0),slope.call(u0,(j+1)/5.0),Vector3.UP+out*.4)
			var e0:Vector3=eave.call(u0)
			var e1:Vector3=eave.call(u1)
			var drop:=Vector3(0,-.055,0)
			_slab_face(tool,e0+drop,e1+drop,e1,e0,out)
			_slab_face(tool,e0+drop,e1+drop,at+a.lerp(b,u1)*.22+Vector3(0,1.5,0),at+a.lerp(b,u0)*.22+Vector3(0,1.5,0),Vector3.DOWN)
		var ridge:=PackedVector3Array()
		for j in 6: ridge.append(slope.call(0.0,1.0-j/5.0)+Vector3(0,.008,0))
		for q:Vector2 in [Vector2(.572,1.64),Vector2(.597,1.675),Vector2(.59,1.713),Vector2(.556,1.722),Vector2(.54,1.695)]:
			ridge.append(at+a*q.x+Vector3(0,q.y,0))
		Mesher.rod(tool,ridge,.026,7)

## A turned or many-sided stone: `profile` is (radius, height) from its foot
## up, its corners a little uneven by `worn` metres.
func _turned(tool:SurfaceTool,at:Vector3,profile:Array,sides:int,seed_value:float,worn:=.008)->void:
	var rows:=[]
	for j in profile.size():
		var q:Vector2=profile[j]
		var row:=[]
		for i in sides+1:
			var k:=i%sides
			var r:=q.x
			if r>0.0: r+=(Mesher.salt(seed_value+k*7.3+j*3.1)-.5)*worn*2.0
			row.append(at+Vector3(cos(k*TAU/sides)*r,q.y,sin(k*TAU/sides)*r))
		rows.append(row)
	for j in profile.size()-1:
		var rise:Vector2=profile[j+1]-profile[j]
		for i in sides:
			var mid:=(i+.5)*TAU/sides
			var hint:=Vector3(cos(mid),0,sin(mid))*rise.y-Vector3.UP*rise.x
			_slab_face(tool,rows[j][i],rows[j][i+1],rows[j+1][i+1],rows[j+1][i],hint)

## One flat face, a to d going round it, turned toward `out`; its UVs are the
## metres along its first edge and up from it.
func _slab_face(tool:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,d:Vector3,out:Vector3)->void:
	var n:=(c-a).cross(d-b)
	if n.length_squared()<.0000000001: return
	n=n.normalized()
	if n.dot(out)<0.0: n=-n
	var u:Vector3=(b-a) if a.distance_squared_to(b)>.000001 else (c-d)
	u=u.normalized()
	var v:=n.cross(u)
	var list:=[]
	for p:Vector3 in [a,b,c,d]: list.append([p,n,Vector2(p.dot(u),p.dot(v))])
	_wound(tool,list[0],list[1],list[2])
	_wound(tool,list[0],list[2],list[3])

## One triangle of [place, normal, uv(, tint)], wound to face along its normals.
func _wound(tool:SurfaceTool,a:Array,b:Array,c:Array)->void:
	var front:Vector3=(c[0]-a[0]).cross(b[0]-a[0])
	if front.dot(a[1]+b[1]+c[1])<0.0:
		var t:=b
		b=c
		c=t
	for v:Array in [a,b,c]: Mesher._vert(tool,v[0],v[1],v[2],v[3] if v.size()>3 else Color.WHITE)

func shrine_island():
	_taiko_bridge()
	# The island: rocks, stepping stones, a hokora, moss and two pines.
	var rocks=[]
	for i in 26:
		var a=_build_randf()*TAU
		var yaw:=_build_randf()*TAU
		var size:=_build_randf_range(.6,1.4)
		var turned:=Basis(Vector3.UP,yaw).scaled(Vector3(1.2,.8,1.1)*size)
		var lift:=_build_randf_range(-.4,.3)
		# In toward the island until the bed is near the surface: outside it
		# the lake drops three metres and a rock would hang in the water.
		var at:=Vector2(ISLAND.x+cos(a)*7.4,ISLAND.y+sin(a)*7.4)
		for step in 12:
			var rim:=at+(at-ISLAND).normalized()*size*.4
			if drawn_height(rim.x,rim.y)>=-.6: break
			at=at.move_toward(ISLAND,.2)
		# Never lower than the ground itself: the shore stands above the lift there,
		# and a third of the rocks lay wholly under it.
		var bed:=drawn_height(at.x,at.y)
		rocks.append(Transform3D(turned,Vector3(at.x,clampf(lift,bed,bed+.15),at.y)))
	boulders(rocks,Color('8b857a'))
	_stepping_stones()
	_hokora()
	_island_shore()
	_island_growth()
	torii(TORII,PI*.15)

## Flat stones from the bridge's end to the shrine's step, the first of them
## standing out of the shallows.
func _stepping_stones()->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=3791
	var poses:=[[],[],[]]
	var k:=0
	for i in ISLAND_PATH.size()-1:
		var a:Vector2=ISLAND_PATH[i]
		var b:Vector2=ISLAND_PATH[i+1]
		var run:=0.0
		while run<a.distance_to(b):
			var p:=a.move_toward(b,run)+Vector2(rng.randf_range(-.09,.09),rng.randf_range(-.09,.09))
			var top:=maxf(drawn_height(p.x,p.y),-.02)+rng.randf_range(.04,.065)
			var size:=Vector3(rng.randf_range(.26,.36),.09,rng.randf_range(.22,.31))
			var yaw:=rng.randf()*TAU
			# The first few would lie buried under the bridge's steps.
			if p.y<STEPS_FOOT.z-.2: poses[k%3].append(Transform3D(Basis(Vector3.UP,yaw)*Basis.from_scale(size),Vector3(p.x,top-.085,p.y)))
			run+=rng.randf_range(.66,.78)
			k+=1
	var mat:Material=Fidelity.scan_material('mossy_rock',.9,Color('c2bcae')) if scanned else null
	if mat==null: mat=stone(Color('9a948a'),false)
	for j in 3:
		if not poses[j].is_empty(): batch(WornStone.of(j),poses[j],mat)

## A small hokora: a stone base in two steps, a wooden cell with vermilion posts
## and a lattice door, and a deep-eaved roof of weathered copper.
func _hokora()->void:
	var turn:=Basis(Vector3.UP,SHRINE_YAW)
	var at:=Vector3(SHRINE.x,drawn_height(SHRINE.x,SHRINE.y),SHRINE.y)
	var low:=at.y
	for cx in [-1.15,0.0,1.15]:
		for cz in [-1.0,0.0,1.0]:
			var q:Vector3=at+turn*Vector3(cx,0,cz)
			low=minf(low,drawn_height(q.x,q.z))
	low-=at.y+.1
	var pose:=Transform3D(turn,at)
	var rock:=Mesher.surface()
	var red:=Mesher.surface()
	var wood:=Mesher.surface()
	var dark:=Mesher.surface()
	var straw:=Mesher.surface()
	var paper:=Mesher.surface()
	Timber.masonry(rock,Vector3(0,low,0),Vector3(2.2,.3-low,1.9),.17,7)
	Timber.masonry(rock,Vector3(0,.3,-.06),Vector3(1.6,.28,1.35),.14,11)
	Timber.piece(rock,Transform3D(Basis(),Vector3(0,.06,1.12)),Vector3(.8,.16,.32),.03)
	# Floor, posts and the beams they carry.
	Timber.piece(dark,Transform3D(Basis(),Vector3(0,.62,0)),Vector3(1.24,.08,1.0),.012)
	for x in [-.52,.52]:
		for z in [-.41,.41]: Timber.piece(red,Transform3D(Basis(),Vector3(x,1.12,z)),Vector3(.11,.92,.11),.016)
		Timber.piece(red,Transform3D(Basis(),Vector3(x,1.625,0)),Vector3(.12,.1,.98),.014)
		# The gable's boards.
		Timber.piece(wood,Transform3D(Basis(),Vector3(x,1.80,0)),Vector3(.03,.26,.52),.008)
		Timber.piece(wood,Transform3D(Basis(),Vector3(x,1.98,0)),Vector3(.03,.14,.24),.008)
	for z in [-.41,.41]: Timber.piece(red,Transform3D(Basis(),Vector3(0,1.625,z)),Vector3(1.22,.1,.12),.014)
	# Plank walls behind and at the sides.
	for i in 8:
		var along:=-.405+i*.116
		Timber.piece(wood,Transform3D(Basis(),Vector3(along,1.12,-.43)),Vector3(.108,.92,.035),.006)
		if i<7:
			for x in [-.53,.53]: Timber.piece(wood,Transform3D(Basis(),Vector3(x,1.12,-.35+i*.116)),Vector3(.035,.92,.108),.006)
	# The dark within, and the lattice door before it.
	Timber.piece(dark,Transform3D(Basis(),Vector3(0,1.12,.37)),Vector3(.93,.92,.02),.004)
	for x in [-.45,0.0,.45]: Timber.piece(wood,Transform3D(Basis(),Vector3(x,1.12,.425)),Vector3(.05,.9,.045),.008)
	for y in [.70,1.02,1.54]: Timber.piece(wood,Transform3D(Basis(),Vector3(0,y,.425)),Vector3(.94,.05,.045),.008)
	for i in 8:
		var x:=-.3925+i*.112
		if absf(x)>.04: Timber.piece(wood,Transform3D(Basis(),Vector3(x,1.28,.42)),Vector3(.02,.5,.022),.004)
	for y in [1.15,1.28,1.41]: Timber.piece(wood,Transform3D(Basis(),Vector3(0,y,.415)),Vector3(.9,.018,.018),.003)
	# The offering box on the lower step, slats over its mouth.
	Timber.piece(wood,Transform3D(Basis(),Vector3(0,.43,.82)),Vector3(.5,.24,.24),.014)
	for i in 4: Timber.piece(dark,Transform3D(Basis(),Vector3(0,.565,.73+i*.06)),Vector3(.5,.03,.028),.006)
	# A straw rope across the front, folded paper hung from it.
	var rope:=PackedVector3Array()
	for i in 13:
		var t:=i/12.0*2.0-1.0
		rope.append(Vector3(t*.57,1.57-.07*(1.0-t*t),.5))
	Mesher.rod(straw,rope,.028,8)
	for x in [-.3,0.0,.3]:
		for j in 3:
			Timber.piece(paper,Transform3D(Basis(),Vector3(x+(j%2)*.045,1.47-.07*(1.0-pow(x/.57,2.0))-j*.062,.505)),Vector3(.055,.068,.006),.001)
	var skin:={
		rock:Timber.finish('mossy_rock',.8,Color('b9b4a6'),.95),
		red:Timber.finish('wood_peeling_paint_weathered',.9,Color('b24a30'),.8),
		wood:Timber.finish('weathered_brown_planks',.7,Color('9c8670'),.9),
		dark:Timber.finish('old_wood_floor',.8,Color('4a3b30'),.95),
		straw:paint('b39a62',.95),
		paper:paint('e8e2d4',.85),
	}
	for tool:SurfaceTool in skin: Timber.put(self,tool,skin[tool],pose)
	_hokora_roof(pose,skin[dark])
	solid_at(Transform3D(turn,at+Vector3(0,.55,0)),Vector3(2.2,1.5,1.9))
	for x in [-.86,.86]: _lantern(pose*Vector3(x,.295,.72))

## The two lanterns before the hokora and the promenade's stone ones burn from
## dusk till dawn (hear): warm panes, and a small light round each. No shadows,
## and nothing is lit by day.
const LANTERN_GLOW:={'dusk':.6,'night':1.0,'dawn':.45}
const LANTERN_LIGHT:=.6
const LANTERN_PANE:=2.2
var _lanterns:Array[OmniLight3D]=[]
var _lantern_panes:Array[StandardMaterial3D]=[]
var _lantern_lit:=0.0

## `at` is where its foot stands on the stone: scenery() would let it down to
## the ground under the stone base.
func _lantern(at:Vector3)->void:
	var stood:Node3D=scenery('wooden_lantern_01',at,.42,SHRINE_YAW)
	stood.position.y=at.y
	for mesh:MeshInstance3D in stood.find_children('*','MeshInstance3D',true,false):
		for s in mesh.mesh.get_surface_count():
			var was:=mesh.mesh.surface_get_material(s) as StandardMaterial3D
			if was==null or not was.resource_name.contains('glass'): continue
			# Its own copy: the model's materials are every place's.
			var pane:=was.duplicate() as StandardMaterial3D
			pane.emission_enabled=true
			pane.emission=Color('ffa552')
			mesh.set_surface_override_material(s,pane)
			_lantern_panes.append(pane)
	var lamp:=OmniLight3D.new()
	lamp.position=at+Basis(Vector3.UP,SHRINE_YAW)*Vector3(0,.3,.1)
	lamp.light_color=Color('ffb060')
	lamp.omni_range=2.8
	lamp.omni_attenuation=.8
	lamp.light_size=.1
	lamp.light_specular=.3
	add_child(lamp)
	_lanterns.append(lamp)
	_burn()

## The flames as the hour has them, wavering very slightly.
func _burn()->void:
	for i in _lanterns.size():
		var waver:=1.0+.04*sin(_clock*7.1+i*2.4)+.03*sin(_clock*13.7+i*5.1)
		_lanterns[i].visible=_lantern_lit>0.0
		_lanterns[i].light_energy=LANTERN_LIGHT*_lantern_lit*waver
	for i in _lantern_panes.size():
		var waver:=1.0+.04*sin(_clock*7.1+i*2.4)+.03*sin(_clock*13.7+i*5.1)
		_lantern_panes[i].emission_energy_multiplier=LANTERN_PANE*_lantern_lit*waver

func hear(period:String,weather_id:String,rod_tip:=Vector3.INF)->void:
	super.hear(period,weather_id,rod_tip)
	var lit:float=LANTERN_GLOW.get(period,0.0)
	if is_equal_approx(lit,_lantern_lit): return
	_lantern_lit=lit
	_burn()

func _process(dt):
	super._process(dt)
	if _lantern_lit>0.0: _burn()

## Height of the hokora's roof: hollow like a hung cloth from the ridge (v 0)
## to the eave (v 1), the eave's ends lifted. u runs along it, -1 to 1.
func _hokora_eave(u:float,v:float,front:bool)->Vector3:
	var eave:=1.63 if front else 1.74
	var y:float=eave+(2.22-eave)*pow(1.0-v,1.5)+.07*pow(absf(u),3.0)*v*v
	return Vector3(u*.98,y,v*(1.02 if front else -.8))

func _hokora_roof(pose:Transform3D,trim:Material)->void:
	var copper=surface('rusty_metal_03',.9,Color('55806c'))
	var tiles:=Mesher.surface()
	var edge:=Mesher.surface()
	for front:bool in [true,false]:
		var top:=[]
		var under:=[]
		for j in 11:
			var row:=[]
			var low:=[]
			for i in 17:
				var p:=_hokora_eave(i/8.0-1.0,j/10.0,front)
				row.append(p)
				low.append(p-Vector3(0,.075,0))
			top.append(row)
			under.append(low)
		Timber.put(self,_skinned(top,false),copper,pose)
		Timber.put(self,_skinned(under,true),trim,pose)
		# Boards close the eave and the two verges.
		for i in 16: _board(edge,_hokora_eave(i/8.0-1.0,1.0,front),_hokora_eave((i+1)/8.0-1.0,1.0,front),Vector2(.045,.1))
		for u:float in [-1.0,1.0]:
			for j in 8: _board(edge,_hokora_eave(u,j/8.0,front),_hokora_eave(u,(j+1)/8.0,front),Vector2(.055,.12))
		# Standing seams down the sheets.
		for i in 9:
			var seam:=PackedVector3Array()
			for j in 9: seam.append(_hokora_eave(i/4.6-.87,j/8.0,front)+Vector3(0,.012,0))
			Mesher.rod(tiles,seam,.016,6)
	Timber.piece(edge,Transform3D(Basis(),Vector3(0,2.25,0)),Vector3(2.08,.12,.17),.03)
	# Billets across the ridge and the forked finials at its ends.
	for x in [-.6,-.2,.2,.6]: Mesher.rod(edge,PackedVector3Array([Vector3(x,2.35,-.2),Vector3(x,2.35,.2)]),.052,10)
	for x in [-1.0,1.0]:
		for lean:float in [-.72,.72]:
			Timber.piece(edge,Transform3D(Basis(Vector3.RIGHT,lean),Vector3(x,2.4,0)),Vector3(.045,.66,.075),.01)
	Timber.put(self,tiles,copper,pose)
	Timber.put(self,edge,trim,pose)

## A sheet of the roof as a tool Timber.put() takes.
func _skinned(rows:Array,under:bool)->SurfaceTool:
	var tool:=Mesher.surface()
	tool.append_from(Timber.skin(rows,false,under),0,Transform3D())
	return tool

## A bevelled board from a to b: size across and up.
func _board(tool:SurfaceTool,a:Vector3,b:Vector3,size:Vector2)->void:
	var along:=b-a
	Timber.piece(tool,Transform3D(Basis.looking_at(along.normalized()),(a+b)*.5),Vector3(size.x,size.y,along.length()+.012),.008)

## Where something may stand on the island: between the two radii, clear of the
## stones and the shrine by `room`, and out of the water. INF if none was found.
func _island_spot(rng:RandomNumberGenerator,from:float,to:float,room:float)->Vector2:
	for i in 10:
		var p:=ISLAND+Vector2.from_angle(rng.randf()*TAU)*sqrt(rng.randf_range(from*from,to*to))
		if _along(ISLAND_PATH,p.x,p.y).x<room+.3 or p.distance_to(SHRINE)<1.45+room: continue
		if drawn_height(p.x,p.y)<.04: continue
		return p
	return Vector2.INF

## Wet gravel round the water's edge and mossed stones above it.
func _island_shore()->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=3793
	var pebbles:=[[],[],[]]
	for i in 420:
		var p:=ISLAND+Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(5.6,7.35)
		var size:=rng.randf_range(.05,.13)+(.1 if rng.randf()<.06 else 0.0)
		var turn:=rng.randf()*TAU
		var g:=drawn_height(p.x,p.y)
		if g<-.3 or _along(ISLAND_PATH,p.x,p.y).x<.45: continue
		pebbles[i%3].append(Transform3D(Basis(Vector3.UP,turn)*Basis.from_scale(Vector3(size*1.2,size*.55,size)),Vector3(p.x,g+size*.12,p.y)))
	var gravel:=WornStone.finish(Color('8f877a'),.9,.1,.3)
	for k in 3:
		if pebbles[k].is_empty(): continue
		batch(WornStone.of(k,true),pebbles[k],gravel).visibility_range_end=75.0
	if not scanned or not Cover.ready(): return
	for row:Array in [['moss_b',22,.28,.55],['grey_b',14,.45,.95]]:
		var poses:=[]
		for i in int(row[1]):
			var p:=_island_spot(rng,4.6,6.9,.3)
			var size:=rng.randf_range(row[2],row[3])
			var turn:=rng.randf()*TAU
			if p==Vector2.INF: continue
			poses.append(Transform3D(Basis(Vector3.UP,turn)*Basis.from_scale(Vector3.ONE*size),Vector3(p.x,drawn_height(p.x,p.y)-size*.22,p.y)))
		Cover.spread(self,row[0],poses,26.0,90.0)

## Two pines on the far side, moss, leaves, low shrubs and tufts. The pines
## stand well right of the torii and the mountain as one arrives.
func _island_growth()->void:
	if not scanned: return
	var pines:={'pine_a':[_pine(Vector2(38.6,-19.0),6.4,.7,.13)],'pine_b':[_pine(Vector2(34.4,-23.9),5.0,2.9,.19)]}
	for id:String in pines:
		var foot:Vector3=pines[id][0].origin
		solid(foot+Vector3(0,1.1,0),Vector3(.35,2.2,.35))
	if HillTrees.ready():
		for id:String in pines: TreeFeet.seat(self,id,pines[id])
		HillTrees.plant(self,pines)
	if not Cover.ready(): return
	var laid:Array=keep('island_cover',_island_places)
	var sets:Dictionary=laid[0]
	_note_moss('island',sets.weed_moss)
	var before:=get_child_count()
	for id:String in sets: Cover.spread(self,id,sets[id],24.0,90.0)
	Cover.spread(self,'shrub',laid[1],24.0,100.0,true)
	# No GroundPatch lies here for the leaves and the moss to hug: they take
	# skins of their own that lie where they are put, and names of their own.
	var leaf:=_leaf_skin()
	for i in range(before,get_child_count()):
		var node:=get_child(i) as GeometryInstance3D
		if node==null: continue
		if str(node.name).begins_with('ScanCover_litter'): node.material_override=leaf
		if str(node.name).begins_with('ScanCover_weed_moss'): node.material_override=_moss_skin()
		node.name='IslandCover_%d'%i

func _island_places()->Array:
	var rng:=RandomNumberGenerator.new()
	rng.seed=3797
	var sets:={}
	# [piece, how many, from and to the island's middle, size, room to the path]
	for row:Array in [['litter',34,0.0,4.6,.4,.75,.35],['weed_clover',26,.5,5.2,.6,1.1,.05],
			['grass',34,2.5,5.9,.26,.48,.45],['fern',18,1.8,5.3,.4,.7,.5],['weed_bushy',14,2.0,5.6,.5,.9,.45]]:
		var poses:=[]
		for i in int(row[1]):
			var p:=_island_spot(rng,row[2],row[3],row[6])
			var size:=rng.randf_range(row[4],row[5])
			if p!=Vector2.INF: _lay(poses,rng,Vector3(p.x,0,p.y),0.0,0.0,size)
		sets[row[0]]=poses
	var moss:=[]
	for i in 170:
		var p:=_island_spot(rng,0.0,5.6,0.0)
		var turn:=rng.randf()*TAU
		var size:=rng.randf_range(.35,.8)
		if p!=Vector2.INF: _lay_pad(moss,p,turn,size)
	sets['weed_moss']=moss
	# Low shrubs behind the shrine and under the pines, none toward the bridge.
	var shrubs:=[]
	for at:Vector2 in [Vector2(38.3,-21.6),Vector2(37.4,-23.3),Vector2(35.9,-23.9),Vector2(39.0,-18.2),Vector2(38.9,-16.4),
			Vector2(33.6,-22.9),Vector2(39.7,-20.3),Vector2(32.4,-22.0),Vector2(37.3,-15.2)]:
		_lay(shrubs,rng,Vector3(at.x,0,at.y),0.0,0.0,rng.randf_range(.38,.66))
	sets.erase('weed_bushy') # A lake weed: it is drawn under water only. Rolled, so the rest stay put.
	return [sets,shrubs]

## A flat pad of moss laid with the slope where the ground under its four
## corners is dry and near a plane, then let down until no corner hangs.
func _lay_pad(into:Array,p:Vector2,turn:float,size:float)->void:
	var reach:=Vector2(.27,.2)*size
	var spots:Array[Vector2]=[]
	for c:Vector2 in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]: spots.append((c*reach).rotated(-turn))
	var heights:Array[float]=[]
	for q:Vector2 in spots: heights.append(drawn_height(p.x+q.x,p.y+q.y))
	var lowest:float=heights.min()
	var highest:float=heights.max()
	if lowest<.03 or highest-lowest>.16: return
	var up:=Vector3(drawn_height(p.x-.2,p.y)-drawn_height(p.x+.2,p.y),.4,drawn_height(p.x,p.y-.2)-drawn_height(p.x,p.y+.2)).normalized()
	var y:=drawn_height(p.x,p.y)
	var hangs:=0.0
	for i in spots.size(): hangs=maxf(hangs,y-(up.x*spots[i].x+up.z*spots[i].y)/up.y-heights[i])
	if hangs>.06: return
	var lie:=Basis(Quaternion(Vector3.UP,up))*Basis(Vector3.UP,turn)
	into.append(Transform3D(lie.scaled_local(Vector3.ONE*size),Vector3(p.x,y-hangs-.008,p.y)))

## A pine `tall` metres high, turned and leaning a little out over the water.
func _pine(at:Vector2,tall:float,yaw:float,lean:float)->Transform3D:
	var out:=(at-ISLAND).normalized()
	var tilt:=Basis(Vector3(out.y,0,-out.x),lean)
	return Transform3D((tilt*Basis(Vector3.UP,yaw))*Basis.from_scale(Vector3.ONE*tall),Vector3(at.x,drawn_height(at.x,at.y),at.y))

## The great torii in the shallows: two posts leaning in, each stayed by a
## lower post before and behind it, the tie beam wedged through them, and two
## lintels bent in one curve under a dark cap. The paint is the shrine's,
## gone dark where the water reaches it, with weed round each foot.
func torii(at:Vector3,yaw:float):
	var root:=Node3D.new()
	add_child(root)
	root.position=at
	root.rotation.y=yaw
	var red:=Timber.finish('wood_peeling_paint_weathered',.9,Color('b24a30'),.8)
	red.vertex_color_use_as_albedo=true
	var dark:=Timber.finish('old_wood_floor',.8,Color('3a2e28'),.9)
	var weed:=Timber.finish('mossy_rock',1.4,Color('57663a'),.4)
	var paint_red:=Mesher.surface()
	var paint_dark:=Mesher.surface()
	var growth:=Mesher.surface()
	var gilt:=Mesher.surface()
	var lay:=Transform3D(Basis(Vector3.UP,yaw),at)
	# The posts' line: x at a height, leaning toward the middle as it rises.
	var post_x:=func(y:float)->float: return 2.1-.03*(y-2.4)
	for side:float in [-1.0,1.0]:
		for z:float in [0.0,-1.25,1.25]:
			var main:=z==0.0
			var head_y:=5.3 if main else 3.05
			var w:=lay*Vector3(side*2.15,0,z)
			var foot_y:=minf(-1.0,drawn_height(w.x,w.z)-.3)
			var line:=func(y:float)->Vector3: return Vector3(side*post_x.call(y),y,z)
			var r0:=.31 if main else .17
			var r1:=.26 if main else .15
			_column(paint_red,line.call(foot_y),line.call(head_y),r0,r1,20 if main else 14,true)
			var r:=lerpf(r0,r1,(-foot_y)/(head_y-foot_y))
			_column(growth,line.call(-.5),line.call(.13),r+.012,r+.008,20 if main else 14,false,.13)
			if not main:
				Timber.piece(paint_dark,Transform3D(Basis(),line.call(head_y+.04)),Vector3(.46,.08,.46),.02)
				Mesher.lathe(paint_dark,line.call(head_y+.075),PackedVector2Array([Vector2(.3,0),Vector2(0,.17)]),4,Basis(Vector3.UP,PI/4))
		# The ties to the stays, pinned at their ends.
		for y:float in [1.25,2.7]:
			var x:float=side*post_x.call(y)
			Timber.piece(paint_red,Transform3D(Basis(),Vector3(x,y,0)),Vector3(.12,.2,2.96),.018)
			for z:float in [-1.43,1.43]: Timber.piece(paint_red,Transform3D(Basis(),Vector3(x,y,z)),Vector3(.075,.3,.06),.012)
		Mesher.lathe(paint_red,Vector3(side*post_x.call(5.2),5.16,0),PackedVector2Array([Vector2(.27,0),Vector2(.36,.03),Vector2(.36,.11),Vector2(.3,.14)]),20)
		for d:float in [-.33,.33]:
			Timber.piece(paint_red,Transform3D(Basis(Vector3.FORWARD,d*.12),Vector3(side*post_x.call(4.5)+d,4.53,0)),Vector3(.13,.11,.42),.02)
	Timber.piece(paint_red,Transform3D(Basis(),Vector3(0,4.3,0)),Vector3(5.7,.36,.24),.025)
	Timber.piece(paint_red,Transform3D(Basis(),Vector3(0,4.85,0)),Vector3(.34,.76,.2),.02)
	for z:float in [-.13,.13]:
		Timber.piece(paint_dark,Transform3D(Basis(),Vector3(0,4.85,z)),Vector3(.52,.66,.06),.01)
		for y:float in [4.5,5.2]: Timber.piece(gilt,Transform3D(Basis(),Vector3(0,y,z*1.08)),Vector3(.62,.055,.08),.012)
		for x:float in [-.283,.283]: Timber.piece(gilt,Transform3D(Basis(),Vector3(x,4.85,z*1.08)),Vector3(.055,.7,.08),.012)
	_sweep(paint_red,_eight(.2,.13,.03),5.34,.30,3.45,3.56,0.0)
	_sweep(paint_red,_eight(.27,.15,.035),5.62,.36,3.72,3.92,.2)
	_sweep(paint_dark,PackedVector2Array([Vector2(-.37,0),Vector2(.37,0),Vector2(.37,.035),Vector2(0,.175),Vector2(-.37,.035)]),5.77,.39,3.95,4.0,0.0)
	Timber.put(root,paint_red,red)
	Timber.put(root,paint_dark,dark)
	Timber.put(root,growth,weed)
	Timber.put(root,gilt,paint('a8853f',.45,.6))

## A painted post from `foot` to `head`. U runs up it in metres so the grain
## stands with it, V twice round so the seam closes. `wet` darkens it from the
## water up, unevenly; `ragged` breaks its top edge by so many metres.
func _column(tool:SurfaceTool,foot:Vector3,head:Vector3,r0:float,r1:float,sides:int,wet:bool,ragged:=0.0)->void:
	var long:=foot.distance_to(head)
	var way:=(head-foot)/long
	var side:=way.cross(Vector3.BACK).normalized()
	var other:=way.cross(side)
	var stops:=[0.0,1.0]
	for i in range(1,int(long/.3)): stops.append(i*.3/long)
	for y:float in [-.1,.05,.15,.25,.35,.45,.55,.7]:
		var t:=(y-foot.y)/(head.y-foot.y)
		if t>0.0 and t<1.0: stops.append(t)
	stops.sort()
	var rings:=[]
	for t:float in stops:
		var ring:=[]
		var r:=lerpf(r0,r1,t)
		for s in sides+1:
			var a:=s*TAU/sides
			var n:=side*cos(a)+other*sin(a)
			var p:=foot+way*(t*long)+n*r
			var tint:=Color.WHITE
			if wet:
				var line:=p.y+(Mesher.salt((s%sides)*3.7+foot.x*5.0+foot.z)-.5)*.22
				tint=Color(.36,.34,.33).lerp(Color.WHITE,smoothstep(.16,.62,line))
			if ragged>0.0 and t==1.0: p+=way*(Mesher.salt((s%sides)*9.1+foot.x+foot.z*3.0)-.5)*ragged*2.0
			ring.append([p,n,Vector2(t*long,s*2.0/(sides*.9)),tint])
		rings.append(ring)
	for i in rings.size()-1:
		for s in sides:
			_wound(tool,rings[i][s],rings[i][s+1],rings[i+1][s+1])
			_wound(tool,rings[i][s],rings[i+1][s+1],rings[i+1][s])

## An eight-sided cross section, `deep` either side and `tall` up and down.
func _eight(deep:float,tall:float,cut_by:float)->PackedVector2Array:
	return PackedVector2Array([Vector2(-deep+cut_by,-tall),Vector2(deep-cut_by,-tall),Vector2(deep,-tall+cut_by),Vector2(deep,tall-cut_by),
		Vector2(deep-cut_by,tall),Vector2(-deep+cut_by,tall),Vector2(-deep,tall-cut_by),Vector2(-deep,-tall+cut_by)])

## A lintel along x that bends up toward its ends. `profile` is its convex cross
## section (z, height about the middle line y0); the ends are cut on the slant,
## from `half` at the foot to `half_top` above, and grow taller by `swell`.
func _sweep(tool:SurfaceTool,profile:PackedVector2Array,y0:float,rise:float,half:float,half_top:float,swell:float)->void:
	var low:=INF
	var high:=-INF
	var middle:=Vector2.ZERO
	for q:Vector2 in profile:
		low=minf(low,q.y)
		high=maxf(high,q.y)
		middle+=q/profile.size()
	var at:=func(s:float,q:Vector2)->Vector3:
		var x:=s*lerpf(half,half_top,(q.y-low)/(high-low))
		return Vector3(x,y0+rise*pow(absf(s),2.4)+q.y*(1.0+swell*s*s),q.x)
	var round_it:=0.0
	const STEPS:=28
	for e in profile.size():
		var q0:Vector2=profile[e]
		var q1:Vector2=profile[(e+1)%profile.size()]
		var edge:=q1-q0
		var flat:=Vector2(edge.y,-edge.x).normalized()
		if flat.dot((q0+q1)*.5-middle)<0.0: flat=-flat
		var run:=edge.length()
		for i in STEPS:
			var quad:=[]
			for c:Array in [[i,q0,round_it],[i+1,q0,round_it],[i+1,q1,round_it+run],[i,q1,round_it+run]]:
				var s:float=c[0]*2.0/STEPS-1.0
				var lean:=rise*2.4*pow(absf(s),1.4)*signf(s)/half
				var n:=Vector3(-lean*flat.y,flat.y,flat.x).normalized()
				quad.append([at.call(s,c[1]),n,Vector2(s*half,c[2])])
			_wound(tool,quad[0],quad[1],quad[2])
			_wound(tool,quad[0],quad[2],quad[3])
		round_it+=run
	for s:float in [-1.0,1.0]:
		for e in profile.size():
			var n:=Vector3(s,0,0)
			_wound(tool,[at.call(s,middle),n,middle],[at.call(s,profile[e]),n,profile[e]],[at.call(s,profile[(e+1)%profile.size()]),n,profile[(e+1)%profile.size()]])

func jetty():
	_jetty_timber()
	var fittings:=_row_fittings()
	for i in 3:
		var b=boat('row')
		b.position=Vector3(JETTY_X+(3.2 if i%2==1 else -3.2),0,-4+i*3.2)
		b.rotation.y=PI*.5+_build_randf_range(-.1,.1)
		float_on_water(b,.6)
		draw_mesh(b,fittings,Vector3.ZERO,material(PLANKS[3]))
		for x:float in [-1.0,1.0]:
			# The oars' blades (boat() lays the looms).
			var blade:=BoxMesh.new()
			blade.size=Vector3(.13,.36,.018)
			var loom:=Transform3D(Basis.from_euler(Vector3(PI/2,x*.25,x*.22)),Vector3(x*.55,.28,.1))
			draw_mesh(b,blade,Vector3.ZERO,material(PLANKS[1])).transform=loom*Transform3D(Basis(),Vector3(0,1.32,0))
		_moor(b)
	# A lone angler rowing a slow circuit far out on the lake.
	var rower=boat('row')
	sail(rower,[Vector3(-30,0,-60),Vector3(10,0,-82),Vector3(50,0,-70),Vector3(30,0,-110),Vector3(-20,0,-118),Vector3(-50,0,-90)],.9,.3)

# --- Timber over the water ----------------------------------------------------
## The taiko bridge runs along BRIDGE_X from the promenade (z 9) to the island
## (z -11), of the shrine's own timber. Its collision is eighteen flat slabs
## and a wall each side, and its boards lie on the slabs' tops.
const BRIDGE_X:=30.0
const BRIDGE_STEPS:=18
## The bents' places: a pair of piles down to the ground or the bed, a cap
## beam under the girders and, over water, a tie.
const BRIDGE_BENTS:=[4.6,1.2,-2.3,-5.8,-8.9,-10.75]
const JETTY_X:=-24.0
## Where the steps at the island end reach dry ground.
const STEPS_FOOT:=Vector3(BRIDGE_X,.1,-13.3)

func _deck_y(z:float)->float:
	return WALK-.1+sin((9.0-z)/20.0*PI)*1.6

## A squared beam from a to b.
func _beam(tool:SurfaceTool,a:Vector3,b:Vector3,wide:float,tall:float)->void:
	Timber.piece(tool,Transform3D(Basis.looking_at(b-a),(a+b)*.5),Vector3(wide,tall,snappedf(a.distance_to(b),.01)+.01),minf(wide,tall)*.14)

## A round pile from under the ground at (x, z) up to `top`, a mesh of its own
## so that a line goes between the piles (WaterBlocks).
func _pile(x:float,z:float,top:float,radius:float,mat:Material)->void:
	var tool:=Mesher.surface()
	var foot:=drawn_height(x,z)-.35
	Timber.pole(tool,PackedVector3Array([Vector3(0,foot-top,0),Vector3.ZERO]),radius*1.1,radius,int(x*31.0+z*17.0),14,.08)
	Timber.put(self,tool,mat,Transform3D(Basis(),Vector3(x,top,z)))

func _taiko_bridge()->void:
	var red:=Timber.finish('wood_peeling_paint_weathered',.9,Color('b24a30'),.8)
	var wood:=Timber.finish('weathered_brown_planks',.7,Color('9c8670'),.9)
	var dark:=Timber.finish('old_wood_floor',.8,Color('4a3b30'),.95)
	var boards:=Mesher.surface()
	var frame:=Mesher.surface()
	var caps:=Mesher.surface()
	var long:=20.0/BRIDGE_STEPS
	for i in BRIDGE_STEPS:
		var t:=(i+.5)/BRIDGE_STEPS
		var z:=lerpf(9.0,-11.0,t)
		var slope:=cos(t*PI)*1.6*PI/20.0
		var slab_at:=Transform3D(Basis(Vector3.RIGHT,slope),Vector3(BRIDGE_X,_deck_y(z),z))
		solid_at(slab_at,Vector3(2.4,.14,long+.05))
		for j in 5:
			var jog:=Mesher.salt(i*5.0+j)-.5
			Timber.piece(boards,slab_at*Transform3D(Basis(),Vector3(jog*.04,.04,-long*.5+(j+.5)*long/5.0)),Vector3(2.42,.06,long/5.0-.012),.008)
		for x:float in [-1.08,1.08]:
			Timber.piece(frame,slab_at*Transform3D(Basis(),Vector3(x,-.11,0)),Vector3(.16,.24,long+.04),.022)
	# The railing: posts every third slab, two rails and a short strut between.
	for x:float in [-1.23,1.23]:
		for k in BRIDGE_STEPS:
			var z0:=9.0-k*long
			var z1:=z0-long
			var a:=Vector3(BRIDGE_X+x,_deck_y(z0),z0)
			var b:=Vector3(BRIDGE_X+x,_deck_y(z1),z1)
			_beam(frame,a+Vector3(0,.96,0),b+Vector3(0,.96,0),.11,.09)
			_beam(frame,a+Vector3(0,.55,0),b+Vector3(0,.55,0),.06,.08)
			var mid:=(a+b)*.5
			Timber.piece(frame,Transform3D(Basis(),mid+Vector3(0,.34,0)),Vector3(.06,.5,.06),.01)
		for k in range(0,BRIDGE_STEPS+1,3):
			var z:=9.0-k*long
			var at:=Vector3(BRIDGE_X+x,_deck_y(z),z)
			Timber.piece(frame,Transform3D(Basis(),at+Vector3(0,.42,0)),Vector3(.13,1.34,.13),.018)
			Mesher.lathe(caps,at+Vector3(0,1.09,0),PackedVector2Array([Vector2(.085,0),Vector2(.085,.035),Vector2(.052,.06),Vector2(.052,.085),Vector2(.078,.13),Vector2(.06,.17),Vector2(.012,.215),Vector2(0,.22)]),14)
	for z:float in BRIDGE_BENTS:
		var cap:=_deck_y(z)-.32
		Timber.piece(frame,Transform3D(Basis(),Vector3(BRIDGE_X,cap,z)),Vector3(2.55,.18,.2),.022)
		for x:float in [-.92,.92]: _pile(BRIDGE_X+x,z,cap,.125,red)
		if cap>.78 and drawn_height(BRIDGE_X,z)<.0:
			Timber.piece(frame,Transform3D(Basis(),Vector3(BRIDGE_X,.38,z)),Vector3(2.3,.1,.08),.012)
	Timber.put(self,boards,wood)
	Timber.put(self,frame,red)
	Timber.put(self,caps,dark)
	for x:float in [-1.25,1.25]:
		solid(Vector3(BRIDGE_X+x,WALK+1.4,-1),Vector3(.15,1.6,20))
	_island_steps(red,wood,dark)

## Wooden steps from the deck's island end down to dry ground: the bank there
## lies under the walker's water limit, and the deck stands a metre over it.
## The walker goes on a plain ramp through the treads' middles, too gentle to
## need a hop; unseen walls keep the sides of it.
func _island_steps(red:Material,wood:Material,dark:Material)->void:
	var high:=Vector3(BRIDGE_X,_deck_y(-11.0)+.07,-11.0)
	var foot:=STEPS_FOOT
	var rise:=Basis(Vector3.RIGHT,-atan2(high.y-foot.y,high.z-foot.z))
	var run:=foot.distance_to(high)
	var mid:=(high+foot)*.5
	# Thick downwards, so there is nothing to crawl under.
	solid_at(Transform3D(rise,mid-rise.y*.35),Vector3(2.4,.7,run))
	var guard:=StaticBody3D.new()
	guard.name='BridgeStepsGuard'
	guard.collision_layer=Walker.BODY_ONLY
	guard.collision_mask=0
	add_child(guard)
	var boards:=Mesher.surface()
	var frame:=Mesher.surface()
	var caps:=Mesher.surface()
	var tread:=(high.z-foot.z)/5.0
	for i in 5:
		var z:=high.z-(i+.5)*tread
		var top:=lerpf(foot.y,high.y,(z-foot.z)/(high.z-foot.z))
		for j in 2:
			Timber.piece(boards,Transform3D(Basis(),Vector3(BRIDGE_X,top-.035,z+(.5-j)*tread*.5)),Vector3(2.34,.07,snappedf(tread*.5-.008,.01)),.01)
	for x:float in [-1.21,1.21]:
		_guard(guard,Transform3D(rise,mid+Vector3(x*1.033,.5,0)),Vector3(.15,1.6,run))
		_beam(frame,high+Vector3(x,-.07,0),foot+Vector3(x,-.07,0),.1,.34)
		var end:=Vector3(BRIDGE_X+x*1.017,lerpf(foot.y,high.y,.08),lerpf(foot.z,high.z,.08))
		var head:=high+Vector3(x*1.017,0,0)
		_beam(frame,head+Vector3(0,.89,0),end+Vector3(0,.89,0),.11,.09)
		_beam(frame,head+Vector3(0,.48,0),end+Vector3(0,.48,0),.06,.08)
		Timber.piece(frame,Transform3D(Basis(),end+Vector3(0,.4,0)),Vector3(.13,1.3,.13),.018)
		Mesher.lathe(caps,end+Vector3(0,1.05,0),PackedVector2Array([Vector2(.085,0),Vector2(.085,.035),Vector2(.052,.06),Vector2(.052,.085),Vector2(.078,.13),Vector2(.06,.17),Vector2(.012,.215),Vector2(0,.22)]),14)
	var under:=lerpf(foot.y,high.y,(-12.0-foot.z)/(high.z-foot.z))-.3
	Timber.piece(frame,Transform3D(Basis(),Vector3(BRIDGE_X,under,-12.0)),Vector3(2.4,.14,.16),.018)
	for x:float in [-.92,.92]: _pile(BRIDGE_X+x,-12.0,under,.11,red)
	Timber.put(self,boards,wood)
	Timber.put(self,frame,red)
	Timber.put(self,caps,dark)

## The jetty: boards with gaps and ragged ends on two stringers and piles, and
## a gangway from the promenade. Its own collision is the old slab; the
## gangway adds one, and unseen walls keep the walker out of the water (they
## stop no line or cast: those rays ask for other layers).
func _jetty_timber()->void:
	var wood:=Timber.finish('weathered_brown_planks',.7,Color('9c8670'),.9)
	var dark:=Timber.finish('old_wood_floor',.8,Color('4a3b30'),.95)
	var boards:=Mesher.surface()
	var frame:=Mesher.surface()
	var rope:=Mesher.surface()
	var top:=WALK-.28
	solid_at(Transform3D(Basis(),Vector3(JETTY_X,WALK-.35,0)),Vector3(2.2,.14,12))
	for i in 46:
		var z:=-6.0+(i+.5)*12.0/46.0
		var half:=1.1+(Mesher.salt(i*3.1)-.45)*.13
		var other:=1.1+(Mesher.salt(i*7.7)-.45)*.13
		Timber.piece(boards,Transform3D(Basis(Vector3.UP,(Mesher.salt(i*1.7)-.5)*.012),Vector3(JETTY_X+(other-half)*.5,top-.03+(Mesher.salt(i*5.3)-.5)*.007,z)),Vector3(snappedf(half+other,.02),.055,.246),.008)
	for x:float in [-.8,.8]:
		Timber.piece(frame,Transform3D(Basis(),Vector3(JETTY_X+x,top-.14,0)),Vector3(.12,.16,12.0),.016)
	for z:float in [-5.6,-2.5,.5,3.5,5.8]:
		Timber.piece(frame,Transform3D(Basis(),Vector3(JETTY_X,top-.27,z)),Vector3(2.3,.11,.12),.014)
		for x:float in [-.98,.98]: _pile(JETTY_X+x,z,top-.06,.095,dark)
	# The gangway, from the jetty up to the paving.
	var low:=Vector3(JETTY_X,top,5.95)
	var high:=Vector3(JETTY_X,WALK+.07,10.1)
	var rise:=Basis(Vector3.RIGHT,-atan2(high.y-low.y,high.z-low.z))
	var run:=low.distance_to(high)
	var lay:=Transform3D(rise,(low+high)*.5)
	solid_at(lay*Transform3D(Basis(),Vector3(0,-.07,0)),Vector3(1.4,.14,run))
	for i in 15:
		var half:=.7+(Mesher.salt(i*9.1)-.5)*.07
		Timber.piece(boards,lay*Transform3D(Basis(),Vector3(0,-.028,-run*.5+(i+.5)*run/15.0)),Vector3(snappedf(half*2.0,.02),.05,run/15.0-.014),.008)
		if i%3==1: Timber.piece(frame,lay*Transform3D(Basis(),Vector3(0,.004,-run*.5+(i+.5)*run/15.0)),Vector3(1.3,.016,.04),.004)
	for x:float in [-.55,.55]:
		Timber.piece(frame,lay*Transform3D(Basis(),Vector3(x,-.12,0)),Vector3(.1,.13,run),.014)
		_pile(JETTY_X+x,8.0,lay.origin.y-.1,.085,dark)
	var guard:=StaticBody3D.new()
	guard.name='JettyGuard'
	guard.collision_layer=Walker.BODY_ONLY
	guard.collision_mask=0
	add_child(guard)
	for x:float in [-1.14,1.14]:
		_guard(guard,Transform3D(Basis(),Vector3(JETTY_X+x,top+.55,0)),Vector3(.08,1.1,12.0))
	_guard(guard,Transform3D(Basis(),Vector3(JETTY_X,top+.55,-6.08)),Vector3(2.36,1.1,.08))
	for x:float in [-.95,.95]:
		_guard(guard,Transform3D(Basis(),Vector3(JETTY_X+x,top+.55,6.05)),Vector3(.4,1.1,.08))
	for x:float in [-.75,.75]:
		_guard(guard,Transform3D(rise,Vector3(JETTY_X+x,(top+WALK+.07)*.5+.54,7.8)),Vector3(.08,1.1,3.6))
	# A mooring post beside each boat (jetty()).
	for i in 3:
		var side:float=1.0 if i%2==1 else -1.0
		_pile(JETTY_X+side*1.19,-4.0+i*3.2,top+.34,.07,dark)
	Timber.put(self,boards,wood)
	Timber.put(self,frame,dark)

func _guard(body:StaticBody3D,xf:Transform3D,size:Vector3)->void:
	var piece:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=size
	piece.shape=box
	piece.transform=xf
	body.add_child(piece)

## A slack line from a boat's near end to its mooring post.
func _moor(b:Node3D)->void:
	var side:=signf(b.position.x-JETTY_X)
	var lie:=Transform3D(Basis(Vector3.UP,b.rotation.y),b.position)
	var end:=lie*Vector3(0,.33,1.78)
	var other:=lie*Vector3(0,.42,-1.78)
	if absf(other.x-JETTY_X)<absf(end.x-JETTY_X): end=other
	var post:=Vector3(JETTY_X+side*1.19,WALK+.0,b.position.z)
	var path:=PackedVector3Array()
	for i in 9:
		var t:=i/8.0
		path.append(post.lerp(end,t)-Vector3(0,.22*sin(t*PI),0))
	var tool:=Mesher.surface()
	Mesher.rod(tool,path,.016,6)
	for turn in 3:
		var ring:=PackedVector3Array()
		for k in 13: ring.append(Vector3(post.x+cos(k*TAU/12.0)*.085,post.y-turn*.034,post.z+sin(k*TAU/12.0)*.085))
		Mesher.rod(tool,ring,.016,6)
	Timber.put(self,tool,paint('b39a62',.95))

## Floor boards, ribs and a gunwale for boat('row')'s hull (MapBase.hull(3.7,
## 1.35, .5, .2), set .18 down), in the boat's own space.
func _row_fittings()->ArrayMesh:
	var tool:=Mesher.surface()
	for x:float in [-.11,.11]: Timber.piece(tool,Transform3D(Basis(),Vector3(x,-.115,.05)),Vector3(.2,.025,2.5),.006)
	for x:float in [-.33,.33]: Timber.piece(tool,Transform3D(Basis(),Vector3(x,-.115,.4)),Vector3(.2,.025,1.6),.006)
	var rows:=[]
	for i in 13:
		var t:=i/12.0
		var z:=lerpf(1.85,-1.85,t)
		var w:=.675*(1.0-pow(maxf(0.0,(t-.55)/.45),1.7))*(.86+.14*sin(t*PI))
		var sheer:=.5*(1.0+.35*pow(t,3))-.18
		var chine:=-.075*sin(t*PI)+.09-.18
		rows.append([Vector3(-w*1.2,sheer,z),Vector3(-w*.72,chine,z),Vector3(w*.72,chine,z),Vector3(w*1.2,sheer,z)])
	for i in 12:
		for k:int in [0,3]: _beam(tool,rows[i][k],rows[i+1][k],.07,.05)
	_beam(tool,rows[0][0],rows[0][3],.07,.05)
	var inward:=Vector3(.95,1,1)
	for i:int in [2,5,7,9]:
		_beam(tool,rows[i][0]*inward,rows[i][1]*inward,.05,.045)
		_beam(tool,rows[i][3]*inward,rows[i][2]*inward,.05,.045)
	return Mesher.finish(tool)

func woods():
	var pines=[]
	var maples=[]
	var autumn_red=[]
	var autumn_gold=[]
	var leaves_at=[]
	for i in 2600:
		var x=_build_randf_range(-110,110)
		var z=_build_randf_range(-110,110)
		var s=shore(x,z)
		if s<3 or (z>-12 and s<16 and absf(x)<50) or _on_island(x,z): continue
		var y=height(x,z)
		var tr=Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3.ONE*_build_randf_range(7,13)),Vector3(x,y-.3,z))
		var maple:bool=_build_randf()<.38
		# The headland has its own cedars (headland()).
		if _on_scarp(x,z) or _kept_open(x,z): continue
		if maple: maples.append(tr)
		else: pines.append(tr)
	# Specimen trees along the promenade.
	for lx in [-44.0,-31.0,-16.0,-6.0,12.0,24.0]:
		var tr=Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3.ONE*_build_randf_range(6,8)),Vector3(lx,WALK-.2,_shore_z(lx)+7))
		if int(lx)%2!=0:
			pines.append(tr)
		else:
			leaves_at.append(tr.origin)
			if scanned:
				# Broadleaf scans on the two banks, rather than recoloured pine
				# sprays on close specimens. Keep the authored promenade roots.
				var specimen:Transform3D=tr
				specimen.origin.y=drawn_height(lx,tr.origin.z)-.05
				if lx<0.0: autumn_red.append(specimen)
				else: autumn_gold.append(specimen)
			else:
				maples.append(tr)
	if _hill_forest():
		# Behind the promenade, scanned trees on the spots and at the heights
		# below; the far bank's are the hill wood (_plant_hills).
		_near_wood(pines,maples,autumn_red,autumn_gold)
	else:
		crowns(pines,Vector3(.5,.62,.5),[0,2] if scanned else [1,2],'3d2e25')
		crowns(maples,Vector3(1.15,.57,.32) if scanned else Vector3(1.25,.55,.3),[1,3] if scanned else [0,3],'4a3328')
		if scanned:
			crowns(autumn_red,Vector3(1.42,.43,.24),[1],'4a3328')
			crowns(autumn_gold,Vector3(1.20,.70,.30),[3],'4a3328')
	for p in leaves_at:
		drift('leaves',p+Vector3(0,.3,0),Vector3(3,.6,3),26,{'color_a':Color('c4361c'),'color_b':Color('e0862a'),'fall_height':5.5,'fall_speed':.5,'size':.05})
	if scanned:
		# Photoreal tier: WeedsJS-style lakeside bands by shore distance:
		# dry meadow grass up the bank, a shorter damp fringe at the water's
		# edge and pale susuki plumes standing just behind it. The angler's
		# promenade and casting lane (south shore, z > -12) stay clear.
		# Near meadow grass is distance-culled (Grassworks).
		var meadow=[]
		for i in 1500:
			var x=_build_randf_range(-60,60)
			var z=_build_randf_range(15,32)
			var s=shore(x,z)
			if s<7.5: continue
			var tuft:=Transform3D(Basis(Vector3.UP,_build_randf()*TAU)*Basis(Vector3.RIGHT,_build_randf()*.5).scaled(Vector3.ONE*_build_randf_range(.22,.5)),Vector3(x,height(x,z)+.12,z))
			if not _near_path(x,z,1.8): meadow.append(tuft)
		var fringe=[]
		for i in 1200:
			var a=_build_randf()*TAU
			var v=Vector2(cos(a)*100,sin(a)*84)*(lake_radius(a)+_build_randf_range(.0,.045))
			var p=Vector3(CENTER.x+v.x,0,CENTER.z+v.y)
			if p.z>-12 or _on_island(p.x,p.z): continue
			var s=shore(p.x,p.z)
			if s<-.35 or s>2.2: continue
			fringe.append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU)*Basis(Vector3.RIGHT,_build_randf()*.35).scaled(Vector3.ONE*_build_randf_range(.35,.8)),Vector3(p.x,height(p.x,p.z)+.1,p.z)))
		var susuki=[]
		for i in 900:
			var a=_build_randf()*TAU
			var v=Vector2(cos(a)*100,sin(a)*84)*(lake_radius(a)+_build_randf_range(.0,.05))
			var p=Vector3(CENTER.x+v.x,0,CENTER.z+v.y)
			if p.z>-12 or _on_island(p.x,p.z): continue
			var s=shore(p.x,p.z)
			if s<.3 or s>3.5: continue
			susuki.append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU)*Basis(Vector3.RIGHT,_build_randf()*.35).scaled(Vector3.ONE*_build_randf_range(.8,1.5)),Vector3(p.x,height(p.x,p.z)+.5,p.z)))
		var gn=reeds(meadow,'5d6a3a','8a8550',.022,1.4)
		gn.visibility_range_end=50.0
		gn.visibility_range_end_margin=6.0
		# Swap the smooth wild-shore stripe for distinct seed-head islands.
		# Preserve the construction rolls above, and let the existing kit
		# supply the sparse fringe outside of these islands.
		_wild_shore_colonies(fringe, susuki)
		waterside_kit()
		_plant_kit_ferns()
	else:
		var grass=[]
		for i in 1800:
			var x=_build_randf_range(-60,60)
			var z=_build_randf_range(14,30)
			grass.append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU)*Basis(Vector3.RIGHT,_build_randf()*.5).scaled(Vector3.ONE*_build_randf_range(.25,.55)),Vector3(x,height(x,z)+.12,z)))
		reeds(grass,'7c8a4a','b7ae6a',.02,1.4)
		var susuki=[]
		for i in 900:
			var a=_build_randf()*TAU
			var v=Vector2(cos(a)*100,sin(a)*84)*(lake_radius(a)+_build_randf_range(.0,.05))
			var p=Vector3(CENTER.x+v.x,0,CENTER.z+v.y)
			if p.z>-12 or _on_island(p.x,p.z): continue
			susuki.append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU)*Basis(Vector3.RIGHT,_build_randf()*.35).scaled(Vector3.ONE*_build_randf_range(.8,1.5)),Vector3(p.x,height(p.x,p.z)+.5,p.z)))
		reeds(susuki,'9a8a5a','e6dcc0',.02,1.0)

# --- The headland ------------------------------------------------------------
## Everything the headland touches lies in this box.
func _by_headland(x,z)->bool:
	return x>33.0 and x<93.0 and z>-32.0 and z<32.0

## Distance in plan to a line of points: x the distance, y the segment, z how
## far along that segment (0 to 1).
func _along(line:Array,x:float,z:float)->Vector3:
	var best:=Vector3(INF,0,0)
	var p:=Vector2(x,z)
	for i in line.size()-1:
		var a:=Vector2(line[i].x,line[i].y)
		var b:=Vector2(line[i+1].x,line[i+1].y)
		var t:=clampf((p-a).dot(b-a)/(b-a).length_squared(),0.0,1.0)
		var d:=p.distance_to(a.lerp(b,t))
		if d<best.x: best=Vector3(d,i,t)
	return best

## Whether (x, z) lies on the headland's side of its rock face.
func _inland(x:float,z:float,face:Vector3)->bool:
	var i:=int(face.y)
	return (SCARP[i+1]-SCARP[i]).cross(Vector2(x,z)-SCARP[i])<0.0

## How high the rock face stands over its foot: a shelf as wide as the back of
## the headland, dying away at both ends and where the hill is already high.
func _lip(x:float,z:float,under:float,face:Vector3)->float:
	var ends:=1.0
	if int(face.y)==0: ends=smoothstep(0.0,1.0,face.z)
	elif int(face.y)==SCARP.size()-2: ends=smoothstep(0.0,1.0,1.0-face.z)
	return SCARP_HIGH*ends*(1.0-smoothstep(6.0,10.0,under))*(1.0-smoothstep(14.0,19.0,_along(CREST,x,z).x))

## The back of the headland: a rounded top coming down to the lake, even flanks
## and nothing on them bigger than half a metre.
func _back(x:float,z:float)->float:
	var at:=_along(CREST,x,z)
	var i:=int(at.y)
	var top:=lerpf(CREST[i].z,CREST[i+1].z,at.z)
	var out:=maxf(0.0,at.x-1.0)
	return top-FLANK*(sqrt(out*out+2.0)-sqrt(2.0))+.45*noise.get_noise_2d(x*3.0,z*3.0)

## Half the width of the shore path, wandering between three quarters and one
## and a half metres.
func _ledge_half(x:float,z:float)->float:
	return 1.1+.25*sin(z*.71+x*.33)+.12*sin(z*1.9-x*.8)

## The shore path under the rock face, out to the tip and no further.
func _ledge(x:float,z:float,h:float,face:Vector3)->float:
	if h>=LEDGE_TOP: return h
	var at:=_along(LEDGE,x,z)
	var out:=at.x-_ledge_half(x,z)
	# No slot of water between the path and the rock.
	if face.x<1.8 and at.x<3.5: out=minf(out,0.0)
	if out>=1.0: return h
	return lerpf(h,LEDGE_TOP+.1*noise.get_noise_2d(x*5,z*5),1.0-smoothstep(0.0,1.0,out))

## The stairs' own even slope, cut and banked through whatever lies there.
func _stairs(x:float,z:float,h:float)->float:
	var at:=_along(STAIR,x,z)
	if at.x>=5.5: return h
	var foot:Vector2=STAIR[0] if at.y<.5 else STAIR[2]
	var low:float=_lie(foot.x,foot.y)
	var up:=at.z if at.y<.5 else 1.0-at.z
	return lerpf(h,lerpf(low,STAIR_TOP,up),1.0-smoothstep(1.6,5.5,at.x))

## Positive where the headland or its path stands out of the lake: metres in
## from the new waterline, near enough.
func _head_shore(x:float,z:float)->float:
	var out:=_ledge_half(x,z)+.5-_along(LEDGE,x,z).x
	var face:=_along(SCARP,x,z)
	if _inland(x,z,face):
		var at:=_along(CREST,x,z)
		var i:=int(at.y)
		out=maxf(out,minf(face.x+2.0,1.0+lerpf(CREST[i].z,CREST[i+1].z,at.z)/FLANK-at.x+SCARP_HIGH))
		out=maxf(out,minf(face.x,6.0-face.x))
	return maxf(out,1.6-_along(STAIR,x,z).x)

func _on_headland(x:float,z:float)->bool:
	if not _by_headland(x,z): return false
	return _inland(x,z,_along(SCARP,x,z)) and float(height(x,z))-float(_lie(x,z))>.4

func _on_scarp(x:float,z:float)->bool:
	return _by_headland(x,z) and _along(SCARP,x,z).x<1.6

func _near_path(x:float,z:float,room:float)->bool:
	if not _by_headland(x,z): return false
	return _along(STAIR,x,z).x<room or _along(LEDGE,x,z).x<room

## Ground where no tree stands: the paths, and the view from the crest.
func _kept_open(x:float,z:float)->bool:
	return _near_path(x,z,PATH_ROOM) or _in_view(x,z)

## The wedge from the crest toward the summit.
func _in_view(x:float,z:float)->bool:
	var to:=Vector2(x,z)-STAIR[1]
	if to.length()>VIEW_REACH or to.length()<.5: return false
	var half:=VIEW_HALF+10.0*(1.0-smoothstep(18.0,30.0,to.length()))
	return absf((Vector2(FUJI.x,FUJI.z)-STAIR[1]).angle_to(to))<deg_to_rad(half)

## The headland's own cedars and maples, between the trees woods() set there,
## and the dark belt on the lake side of the stairs that hides the mountain on
## the way up: [transform, kind 0 to 3].
func _cedar_places()->Array:
	var rng:=RandomNumberGenerator.new()
	rng.seed=3781
	var trees:=[]
	var z:=-26.0
	while z<28.0:
		var x:=38.0
		while x<90.0:
			var px:=x+rng.randf_range(-1.2,1.2)
			var pz:=z+rng.randf_range(-1.2,1.2)
			var tall:=rng.randf_range(7.0,12.5)
			var turn:=rng.randf()*TAU
			var pick:=rng.randf()
			x+=3.4
			var by_stair:=_along([STAIR[0],STAIR[1]],px,pz)
			var lake_side:bool=(STAIR[1]-STAIR[0]).cross(Vector2(px,pz)-STAIR[0])<0.0
			var belt:bool=lake_side and by_stair.x<12.0
			if not (_on_headland(px,pz) or belt): continue
			if shore(px,pz)<1.2 or _on_scarp(px,pz) or _near_path(px,pz,PATH_ROOM) or Vector2(px,pz).distance_to(GREAT_CEDAR)<3.5: continue
			if _in_view(px,pz):
				# Young growth, its tops under the line from the crest to the lake.
				var under:float=STAIR_TOP+.6-Vector2(px,pz).distance_to(STAIR[1])*.04-drawn_height(px,pz)
				tall=minf(tall*.65,under)
				if tall<2.0: continue
			if absf(px-30.0)<3.0 or Vector2(px,pz).distance_to(ISLAND)<ISLAND_CLEAR: continue
			# Mostly cedar, with maples turned red and gold among them.
			var kind:=(0 if pick<.33 else 1) if pick<.65 else (2 if pick<.83 else 3)
			if belt and by_stair.x<9.0: kind=kind%2
			trees.append([Transform3D(Basis(Vector3.UP,turn)*Basis.from_scale(Vector3.ONE*tall),Vector3(px,drawn_height(px,pz),pz)),kind])
			if not _in_view(px,pz): continue
			# Young growth stands close: a second one beside each.
			var by:=Vector2(px,pz)+Vector2.from_angle(turn*1.7)*1.6
			if shore(by.x,by.y)<1.0 or _on_scarp(by.x,by.y) or _near_path(by.x,by.y,PATH_ROOM): continue
			trees.append([Transform3D(Basis(Vector3.UP,turn*2.3)*Basis.from_scale(Vector3.ONE*tall*.7),Vector3(by.x,drawn_height(by.x,by.y),by.y)),(kind+1)%4])
		z+=3.4
	return trees

func headland()->void:
	_stair_stones()
	_headland_rocks()
	_face_wall()
	_stair_rail()
	var trees:Array=keep('headland_wood',_cedar_places)
	var foot:=Vector3(GREAT_CEDAR.x,drawn_height(GREAT_CEDAR.x,GREAT_CEDAR.y),GREAT_CEDAR.y)
	for row:Array in trees:
		var at:Vector3=row[0].origin
		if _near_path(at.x,at.z,6.0): solid(at+Vector3(0,1.6,0),Vector3(.45,5,.45))
	solid(foot+Vector3(0,2,0),Vector3(.9,6,.9))
	if _hill_forest():
		var ids:=['fir_a','fir_b','broad_a','broad_b']
		var poses:={'fir_a':[],'fir_b':[],'broad_a':[],'broad_b':[]}
		for row:Array in trees: poses[ids[row[1]]].append(row[0])
		poses=keep('headland_seats',_seated.bind([poses],[HILL_TURNING]))[0]
		HillTrees.plant(self,poses,HILL_TURNING)
		_great_cedar(foot)
		_headland_cover()
		_face_growth()
	else:
		var crown:=[]
		for row:Array in trees: crown.append(row[0])
		crown.append(Transform3D(Basis.from_scale(Vector3.ONE*GREAT_CEDAR_TALL),foot))
		crowns(crown,Vector3(.5,.62,.5),[1,2],'3d2e25')

## The far goal: ordinary trees turn to light meshes past 27 m and their
## trunks vanish, so this one keeps its near mesh much further.
func _great_cedar(foot:Vector3)->void:
	var before:=get_child_count()
	HillTrees.plant(self,{'fir_a':[Transform3D(Basis(Vector3.UP,.9).scaled(Vector3.ONE*GREAT_CEDAR_TALL),foot-Vector3(0,.4,0))]})
	var spare:Array[Node]=[]
	for i in range(before,get_child_count()):
		var node:=get_child(i) as GeometryInstance3D
		if node==null or node.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY: continue
		if node.layers==1: continue
		if node.visibility_range_begin<=0.0: node.visibility_range_end=CEDAR_NEAR
		elif node.visibility_range_end>0.0: spare.append(node)
		else: node.visibility_range_begin=CEDAR_NEAR
	for node in spare:
		remove_child(node)
		node.free()

## Walking stops on the slope of the face itself, but a run of hops can carry
## one up it. This stops that, set back where the ground is already steep, and
## it stops no line or cast (those rays ask for layers it is not on), and its
## top stays under the ground above, so one can still walk off the edge.
func _face_wall()->void:
	var body:=StaticBody3D.new()
	body.collision_layer=Walker.BODY_ONLY
	body.collision_mask=0
	add_child(body)
	for i in SCARP.size()-1:
		var a:Vector2=SCARP[i]
		var b:Vector2=SCARP[i+1]
		var way:=(b-a).normalized()
		var into:=Vector2(way.y,-way.x)
		var run:=.5
		while run<a.distance_to(b):
			var p:=a+way*run
			run+=1.0
			# Where the face stands, and also where the stairs' bank has worn
			# it down beside their foot.
			var low:float=height(p.x-into.x*.2,p.y-into.y*.2)
			var high:float=maxf(height(p.x+into.x*1.2,p.y+into.y*1.2),low+.8)
			if _lip(p.x,p.y,_lie(p.x,p.y),_along(SCARP,p.x,p.y))<1.0 or _along(STAIR,p.x,p.y).x<4.0: continue
			# Flush with the drawn ground on the uphill side.
			var top:float=drawn_height(p.x+into.x*.8,p.y+into.y*.8)
			if top-low<.3: continue
			var piece:=CollisionShape3D.new()
			var box:=BoxShape3D.new()
			box.size=Vector3(.3,top-low,1.15)
			piece.shape=box
			piece.position=Vector3(p.x+into.x*.65,(low+top)*.5,p.y+into.y*.65)
			piece.rotation.y=atan2(way.x,way.y)
			body.add_child(piece)

## A wooden rail on the headland side of the stairs, from the rock face to the
## crest, so the climb is by the stairs. It starts down along the face, where the
## stairs' bank wears it into a slope one could walk up.
func _stair_rail()->void:
	var a:Vector2=STAIR[0]
	var b:Vector2=STAIR[1]
	var way:=(b-a).normalized()
	var side:=Vector2(way.y,-way.x)
	var posts:=[]
	for p:Vector2 in [Vector2(59.4,5.0),Vector2(60.6,6.6),Vector2(61.8,8.2),Vector2(63.0,9.8),Vector2(64.1,11.2)]:
		posts.append(Vector3(p.x,drawn_height(p.x,p.y),p.y))
	var run:=0.0
	while run<a.distance_to(b)-2.0:
		var p:=a+way*run+side*1.85
		run+=1.6
		if p.x<65.0: continue
		posts.append(Vector3(p.x,drawn_height(p.x,p.y),p.y))
	var body:=StaticBody3D.new()
	add_child(body)
	var stakes:=[]
	var rails:=[]
	for i in posts.size():
		stakes.append(Transform3D(Basis(Vector3.UP,atan2(way.x,way.y)),posts[i]+Vector3(0,.45,0)))
		if i==0: continue
		var from:Vector3=posts[i-1]
		var to:Vector3=posts[i]
		var turn:=Basis.looking_at(to-from)
		var long:=from.distance_to(to)
		for up:float in [.5,.86]:
			rails.append(Transform3D(turn*Basis.from_scale(Vector3(1,1,long)),(from+to)*.5+Vector3(0,up,0)))
		var piece:=CollisionShape3D.new()
		var box:=BoxShape3D.new()
		box.size=Vector3(.12,1.35,long+.1)
		piece.shape=box
		piece.transform=Transform3D(turn,(from+to)*.5+Vector3(0,.47,0))
		body.add_child(piece)
	var wood:Material=paint('6b4836',.9)
	var stake:=BoxMesh.new()
	stake.size=Vector3(.13,1.1,.13)
	var bar:=BoxMesh.new()
	bar.size=Vector3(.06,.08,1.0)
	batch(stake,stakes,wood)
	batch(bar,rails,wood)

func _inland_at(p:Vector2)->bool:
	return _inland(p.x,p.y,_along(SCARP,p.x,p.y))

## Mossed flat stones laid up the stairs; one walks on the slope under them.
func _stair_stones()->void:
	var Timber:=load('res://maps/photoreal/Timber.gd')
	var poses:=[[],[],[]]
	var rng:=RandomNumberGenerator.new()
	rng.seed=3782
	for i in STAIR.size()-1:
		var a:Vector2=STAIR[i]
		var b:Vector2=STAIR[i+1]
		var way:=(b-a).normalized()
		var run:=.3
		while run<a.distance_to(b):
			var p:=a+way*run+way.orthogonal()*rng.randf_range(-.28,.28)
			var yaw:=atan2(way.x,way.y)+rng.randf_range(-.14,.14)
			poses[rng.randi()%3].append(Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3(rng.randf_range(.75,1.05),1.0,rng.randf_range(.85,1.15))),Vector3(p.x,drawn_height(p.x,p.y)-.12,p.y)))
			run+=.6
	var mat:Material=Fidelity.scan_material('mossy_rock',.9,Color(.70,.70,.73)) if scanned else null
	if mat==null: mat=paint('8f9080',.95)
	for k in 3:
		if not poses[k].is_empty(): batch(Timber.outcrop(Vector3(2.3,.17,.5),41+k,.9),poses[k],mat)

## Where the rock of the face breaks out, in metres along SCARP from its south
## end. Between these the face is earth, grass and fern.
const OUTCROPS:=[13.0,31.0,45.0]

## Bare rock along the face, and wet stones where the shore path meets the lake.
func _headland_rocks()->void:
	_outcrop_stones(_outcrops())
	var rng:=RandomNumberGenerator.new()
	rng.seed=3785
	var wet:=[]
	for i in range(1,LEDGE.size()-1):
		var a:Vector2=LEDGE[i]
		var b:Vector2=LEDGE[i+1]
		var way:=(b-a).normalized()
		var run:=0.0
		while run<a.distance_to(b):
			var mid:=a+way*run
			# The lake lies to the right going out to the tip.
			var p:=mid+Vector2(-way.y,way.x)*(_ledge_half(mid.x,mid.y)+rng.randf_range(.0,.8))*(1.0 if _inland_of(mid,way) else -1.0)
			var size:=rng.randf_range(.16,.55)
			var turn:=rng.randf()*TAU
			run+=rng.randf_range(.35,.9)
			if _along(SCARP,p.x,p.y).x<1.2: continue
			# Deep water would leave it hanging: bring it in until the bed is near.
			for step in 8:
				if drawn_height(p.x,p.y)>=-.45: break
				p=p.move_toward(mid,.2)
			var bed:=drawn_height(p.x,p.y)
			if bed<-.45: continue
			wet.append(Transform3D(Basis(Vector3.UP,turn).scaled(Vector3(1.1,.8,1.0)*size),Vector3(p.x,bed,p.y)))
	_mossed_rocks(wet,Color('55524b'),Color(.4,.4,.36))

## The way the drawn ground faces at (x, z).
func _face_normal(x:float,z:float)->Vector3:
	return Vector3(drawn_height(x-.55,z)-drawn_height(x+.55,z),1.1,drawn_height(x,z-.55)-drawn_height(x,z+.55)).normalized()

## A rock set into the ground it lies on: past 35 degrees it leans with the
## slope, its middle a little under the surface, and its underside stands out
## no more than 0.1 m anywhere.
func _set_in_slope(q:Vector2,size:float,turn:float,stretch:Vector3)->Transform3D:
	var up:=_face_normal(q.x,q.y)
	var lean:=Basis(Quaternion(Vector3.UP,up)) if up.y<cos(deg_to_rad(35.0)) else Basis()
	var t:=Transform3D((lean*Basis(Vector3.UP,turn)).scaled_local(stretch*size),Vector3(q.x,drawn_height(q.x,q.y),q.y))
	t.origin-=up*size*.11
	var out:=0.0
	for v:Vector3 in [Vector3(0,-.38,0),Vector3(.35,-.22,0),Vector3(-.35,-.22,0),Vector3(0,-.22,.35),Vector3(0,-.22,-.35),
			Vector3(.25,-.22,.25),Vector3(-.25,-.22,.25),Vector3(.25,-.22,-.25),Vector3(-.25,-.22,-.25)]:
		var w:=t*v
		out=maxf(out,(w.y-drawn_height(w.x,w.z))*_face_normal(w.x,w.z).y)
	t.origin-=up*maxf(0.0,out-.1)
	return t

## The point `run` metres along SCARP and the way it goes there.
func _scarp_at(run:float)->Array:
	for i in SCARP.size()-1:
		var a:Vector2=SCARP[i]
		var b:Vector2=SCARP[i+1]
		if run<=a.distance_to(b) or i==SCARP.size()-2: return [a.move_toward(b,maxf(run,0.0)),(b-a).normalized()]
		run-=a.distance_to(b)
	return [SCARP[0],Vector2.RIGHT]

## A few large blocks standing together at each outcrop, with smaller ones
## broken off round them.
func _outcrops()->Array:
	var rng:=RandomNumberGenerator.new()
	rng.seed=3783
	var rocks:=[]
	for centre:float in OUTCROPS:
		# [along from the middle, up the face, size]
		var pieces:=[Vector3(0.0,.5,rng.randf_range(1.5,1.8))]
		for side:float in [-1.0,1.0]: pieces.append(Vector3(side*rng.randf_range(.9,1.4),rng.randf_range(.2,.55),rng.randf_range(1.0,1.35)))
		for k in 4: pieces.append(Vector3(rng.randf_range(-2.4,2.4),rng.randf_range(0.0,.75),rng.randf_range(.55,.85)))
		for piece:Vector3 in pieces:
			var at:=_scarp_at(centre+piece.x)
			var p:Vector2=at[0]
			var way:Vector2=at[1]
			var into:=Vector2(way.y,-way.x)
			var size:=piece.z
			var turn:=atan2(way.x,way.y)+PI*.5+rng.randf_range(-.35,.35)
			var q:=p+into*(piece.y*.9)
			var low:float=height(p.x-into.x*.3,p.y-into.y*.3)
			var high:float=height(p.x+into.x*1.1,p.y+into.y*1.1)
			if high-low<.8 or _along(STAIR,q.x,q.y).x<size+1.2 or _along(LEDGE,q.x,q.y).x<_ledge_half(q.x,q.y)+size*.3: continue
			rocks.append(_set_in_slope(q,size,turn,Vector3(1.0,.8,1.2)))
	return rocks

## Dull stone for the face, rounded blocks among broken angular ones, each foot
## stained with the earth it sits in.
func _outcrop_stones(poses:Array)->void:
	var mat:StandardMaterial3D=Fidelity.scan_material('dark_rock',.7,Color(1.08,1.02,.93)) if scanned else null
	if mat==null:
		boulders(poses,Color('5c584e'))
		return
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	for k in 5:
		var some:=[]
		for i in range(k,poses.size(),5): some.append(poses[i])
		var broken:=k%2==1
		if not some.is_empty(): batch(RockKitScan.rock(900+k,.18 if broken else .12,.22 if broken else .14,3 if broken else 4,not broken,Color(.66,.52,.34)),some,mat)

## Grass and fern on the bare face between the outcrops.
func _face_growth()->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=3786
	var sets:={'grass':[],'fern':[],'weed_bushy':[]}
	var long:=0.0
	for i in SCARP.size()-1: long+=(SCARP[i] as Vector2).distance_to(SCARP[i+1])
	var run:=0.0
	while run<long:
		var at:=_scarp_at(run)
		var here:=run
		run+=rng.randf_range(.3,.6)
		var way:Vector2=at[1]
		var q:Vector2=at[0]+Vector2(way.y,-way.x)*rng.randf_range(.1,.9)
		var pick:String=['grass','grass','fern','fern','weed_bushy'][rng.randi()%5]
		var size:=rng.randf_range(.55,1.0)
		var turn:=rng.randf()*TAU
		if OUTCROPS.any(func(c:float)->bool: return absf(c-here)<2.6): continue
		if _along(STAIR,q.x,q.y).x<2.0 or _along(LEDGE,q.x,q.y).x<_ledge_half(q.x,q.y) or height(q.x,q.y)<.3: continue
		var lean:=Basis(Quaternion(Vector3.UP,Vector3.UP.slerp(_face_normal(q.x,q.y),.6).normalized()))
		sets[pick].append(Transform3D((lean*Basis(Vector3.UP,turn)).scaled_local(Vector3.ONE*size),Vector3(q.x,drawn_height(q.x,q.y)-.06,q.y)))
	sets.erase('weed_bushy') # A lake weed: it is drawn under water only. Rolled, so the rest stay put.
	for id:String in sets: Cover.spread(self,id,sets[id],20.0,120.0)

## The same pale mossed stone as the stairs: the place's own stone reads black
## on a face turned from the sun.
func _mossed_rocks(poses:Array,plain:Color,tint:Color)->void:
	var mat:Material=Fidelity.scan_material('mossy_rock',.8,tint) if scanned else null
	if mat==null:
		boulders(poses,plain)
		return
	for k in 3:
		var some:=[]
		for i in range(k,poses.size(),3): some.append(poses[i])
		if not some.is_empty(): batch(RockKitScan.rock(900+k,.22,.18,4,true),some,mat)

## Whether turning (-way.y, way.x) from p along the path goes away from the
## rock face, out to the water.
func _inland_of(p:Vector2,way:Vector2)->bool:
	var side:=Vector2(-way.y,way.x)
	return _along(SCARP,p.x+side.x,p.y+side.y).x>_along(SCARP,p.x-side.x,p.y-side.y).x

## Fallen leaves, ferns and grass over the headland, as thick as under the wood
## beside it.
func _headland_cover()->void:
	if not Cover.ready(): return
	var laid:Array=keep('headland_cover',_headland_places)
	var sets:Dictionary=laid[0]
	for where:String in laid[1]: _note_moss(where,laid[1][where])
	for id:String in sets:
		if id=='weed_moss': _spread_moss(sets[id],10.0,34.0)
		elif id!='litter': Cover.spread(self,id,sets[id],10.0,34.0)
	# The leaves go last, so that the new children are all theirs to re-skin.
	var before:=get_child_count()
	Cover.spread(self,'litter',sets.litter,10.0,42.0)
	var leaf:=_leaf_skin()
	for i in range(before,get_child_count()):
		var node:=get_child(i) as GeometryInstance3D
		if node!=null: node.material_override=leaf

func _headland_places()->Array:
	var rng:=RandomNumberGenerator.new()
	rng.seed=3784
	var sets:={'litter':[],'fern':[],'grass':[],'weed_moss':[],'weed_stems':[],'weed_bushy':[]}
	# A fringe hanging over the lip of the rock.
	for i in SCARP.size()-1:
		var a:Vector2=SCARP[i]
		var b:Vector2=SCARP[i+1]
		var way:=(b-a).normalized()
		var run:=0.0
		while run<a.distance_to(b):
			var p:=a+way*run+Vector2(way.y,-way.x)*rng.randf_range(1.0,1.8)
			var size:=rng.randf_range(.8,1.4)
			var pick:String=['fern','weed_bushy','grass','weed_moss'][rng.randi()%4]
			run+=rng.randf_range(.5,.9)
			if _near_path(p.x,p.y,1.7) or height(p.x,p.y)<1.0: continue
			_lay(sets[pick],rng,Vector3(p.x,0,p.y),0.0,0.0,size)
	var on_lip:int=sets.weed_moss.size()
	# Ferns on the banks the stairs are cut through.
	for i in 500:
		var at:=rng.randf_range(0.0,1.0)
		var way:=(STAIR[1] as Vector2)-(STAIR[0] as Vector2)
		var off:=rng.randf_range(2.1,4.5)*(1.0 if rng.randf()<.5 else -1.0)
		var p:Vector2=(STAIR[0] as Vector2)+way*at+way.normalized().orthogonal()*off
		var size:=rng.randf_range(.7,1.3)
		var pick:String=['fern','fern','weed_bushy','grass','weed_moss'][rng.randi()%5]
		if shore(p.x,p.y)>1.0: _lay(sets[pick],rng,Vector3(p.x,0,p.y),0.0,0.0,size)
	var on_banks:int=sets.weed_moss.size()
	for i in 4200:
		var x:=rng.randf_range(38.0,90.0)
		var z:=rng.randf_range(-27.0,28.0)
		var pick:String=['litter','litter','litter','litter','fern','fern','grass','weed_moss','weed_stems','weed_bushy'][rng.randi()%10]
		var size:=rng.randf_range(.7,1.35)
		if not _on_headland(x,z) and _along(STAIR,x,z).x>6.0: continue
		if shore(x,z)<.6 or _near_path(x,z,1.5) or _on_scarp(x,z): continue
		_lay(sets[pick],rng,Vector3(x,0,z),0.0,0.0,size)
	# Seated a heap at a time, each on a stream of its own.
	var on_lip_pads:=_seated_moss(sets.weed_moss.slice(0,on_lip),3787)
	var bank_pads:=_seated_moss(sets.weed_moss.slice(on_lip,on_banks),3788)
	var head_pads:=_seated_moss(sets.weed_moss.slice(on_banks),3789)
	sets.weed_moss=on_lip_pads+bank_pads+head_pads
	sets.erase('weed_bushy') # As above.
	return [sets,{'lip':on_lip_pads,'stair_banks':bank_pads,'headland':head_pads}]

# --- The hill wood (photoreal tier) -----------------------------------------
## Scanned trees over the two side hills and the bare rim of the built ground:
## the far meshes of Sanbit's trees (ScanTrees.plant_far), with no solids and
## no shadows. Placed by the lie of the land, not by where anyone looks, on a
## random stream of their own: nothing else in the place moves.
## Of the spots rolled for moss round the headland and the wood, this share
## gets a pad: all of them at once would litter the view.
const MOSS_KEPT:=.35
## The scanned fern is about two thirds as wide as the kit's sword fern.
const KIT_FERN_SIZE:=1.5
var _moss:ShaderMaterial
const HillTrees:=preload('res://maps/photoreal/ScanTrees.gd')
const Cover:=preload('res://maps/photoreal/ScanCover.gd')
const TreeFeet:=preload('res://maps/photoreal/TreeFeet.gd')
## Beyond this line (toward the far bank) the hill wood replaces the crowns.
const HILL_FROM:=-70.0
## The far banks closing up (_hill_wood's second pass): outward of this, spots
## every so many metres, and trunks no nearer than this share of two heights.
const HILL_BANK_X:=70.0
const HILL_BANK_STEP:=3.4
const HILL_BANK_ROOM:=.16
## Metres between candidate spots. About 1,100 trees at 5.6; 6.4 gives 800.
const HILL_STEP:=5.6
const HILL_SEED:=48031
## How many of the broadleaves have turned.
const HILL_TURNING:={'broad_a':.9,'broad_b':.85}
## Each foot: how far round the trunk the ground is tried, and how far under
## the lowest of those the tree goes, metres. No downhill side hangs in the air.
const HILL_FOOT:=.4
const HILL_SINK:=.2
## Rows of vertices across a hill, foot to back (MapBase._ridges_lit).
const HILL_ROWS:=16

func _hill_forest()->bool:
	return scanned and bool(look.get('lit_ridges',true)) and HillTrees.ready()

## The wood behind the promenade in Sanbit's scanned trees, near and middle
## meshes and all, on the transforms woods() rolled for the crowns. The crowns
## had no solids and neither have these.
func _near_wood(pines:Array,maples:Array,red:Array,gold:Array)->void:
	var poses:={'pine_a':[],'pine_b':[],'broad_a':[],'broad_b':[]}
	for i in pines.size():
		if pines[i].origin.z>=HILL_FROM: poses[['pine_a','pine_b'][i%2]].append(pines[i])
	for i in maples.size():
		if maples[i].origin.z>=HILL_FROM: poses[['broad_a','broad_b'][i%2]].append(maples[i])
	var seated:Array=keep('wood_seats',_seated.bind([poses,{'broad_a':red},{'broad_b':gold}],[HILL_TURNING,{'broad_a':.99},{'broad_b':.98}]))
	poses=seated[0]
	red=seated[1].broad_a
	gold=seated[2].broad_b
	HillTrees.plant(self,poses,HILL_TURNING)
	_dress_feet(poses.values()+[red,gold])
	_specimens('broad_a',red,.99,['9e330d','8c1f0a','bf520f'])
	_specimens('broad_b',gold,.98,['d69e24','bf6b14','e6b833'])

## What gathers where a trunk stands: blown leaves on every side, ferns, moss
## and grass, and leaves over the wood's floor between. Eye range only.
## Each stand of `stands` ({kind: poses}) let down into the ground it is on.
func _seated(stands:Array,turnings:Array)->Array:
	for k in stands.size():
		for id:String in stands[k]: TreeFeet.seat(self,id,stands[k][id],turnings[k].get(id,0.0))
	return stands

func _dress_feet(woods:Array)->void:
	if not Cover.ready(): return
	var sets:Dictionary=keep('wood_cover',_wood_cover.bind(woods))
	_note_moss('wood',sets.weed_moss)
	for id:String in sets:
		if id=='weed_moss': _spread_moss(sets[id],10.0,34.0)
		else: Cover.spread(self,id,sets[id],10.0,34.0 if id!='litter' else 42.0)
	var leaf:=_leaf_skin()
	for node in get_children():
		if str(node.name).begins_with('ScanCover_litter'): node.material_override=leaf

## Where it all lies. Each piece asks the ground five times how high it is, and
## that took a third of the way here: baked.
func _wood_cover(woods:Array)->Dictionary:
	var rng:=RandomNumberGenerator.new()
	rng.seed=HILL_SEED+2
	var sets:={'litter':[],'fern':[],'grass':[],'weed_moss':[],'weed_stems':[],'weed_bushy':[]}
	for wood:Array in woods:
		for t:Transform3D in wood:
			if Vector2(t.origin.x,t.origin.z).length()>walk_radius+12.0: continue
			var wide:=clampf(t.basis.x.length()*.045,.32,.7)
			var turn:=rng.randf()*TAU
			for k in 5: _lay(sets.litter,rng,t.origin,turn+k*TAU/5.0,wide*rng.randf_range(.7,1.25),rng.randf_range(.7,1.1))
			for k in rng.randi_range(3,5):
				var pick:String=['fern','grass','weed_moss','weed_stems','weed_bushy','weed_moss'][rng.randi()%6]
				_lay(sets[pick],rng,t.origin,rng.randf()*TAU,wide*rng.randf_range(.8,1.7),rng.randf_range(.5,1.0))
	var half:=int(walk_radius/2.0)
	for j in range(-half,half):
		for i in range(-half,half):
			var at:=Vector3((i+rng.randf())*2.0,0,(j+rng.randf())*2.0)
			var d:=float(shore(at.x,at.z))
			if d<9.0+3.0*noise.get_noise_2d(at.x*2.0,at.z*2.0) or Vector2(at.x,at.z).length()>walk_radius+8.0: continue
			if rng.randf()<.55: _lay(sets.litter,rng,at,0.0,0.0,rng.randf_range(.8,1.5))
			elif rng.randf()<.22: _lay(sets['fern' if rng.randf()<.5 else 'weed_stems'],rng,at,0.0,0.0,rng.randf_range(.6,1.1))
	sets.weed_moss=_seated_moss(sets.weed_moss,3792)
	sets.erase('weed_bushy') # As above.
	return sets

## No GroundPatch lies under this place, so its moss wears a skin of its own
## that lies where the pad is put, darker and less yellow than elsewhere.
func _moss_skin()->ShaderMaterial:
	if _moss==null:
		_moss=(Cover.skin(self,'weed_moss') as ShaderMaterial).duplicate() as ShaderMaterial
		_moss.set_shader_parameter('bare',1.0)
		_moss.set_shader_parameter('shade',Vector3(.55,.66,.7))
		windy(_moss)
	return _moss

## The spots `laid` for moss thinned to MOSS_KEPT of them, each a small pad
## where one can lie (_lay_pad). The stream that laid them is not drawn on.
func _seated_moss(laid:Array,from_seed:int)->Array:
	var rng:=RandomNumberGenerator.new()
	rng.seed=from_seed
	var out:=[]
	for t:Transform3D in laid:
		var roll:=rng.randf()
		var turn:=rng.randf()*TAU
		var size:=rng.randf_range(.35,.8)
		if roll<MOSS_KEPT: _lay_pad(out,Vector2(t.origin.x,t.origin.z),turn,size)
	return out

func _spread_moss(poses:Array,near:float,far:float)->void:
	var before:=get_child_count()
	Cover.spread(self,'weed_moss',poses,near,far)
	for i in range(before,get_child_count()): (get_child(i) as GeometryInstance3D).material_override=_moss_skin()

## Where each heap of moss was laid, for tools/scenery/fuji_moss_check.gd.
func _note_moss(where:String,poses:Array)->void:
	var laid:Dictionary=get_meta('moss',{})
	laid[where]=poses.duplicate()
	set_meta('moss',laid)

## The scan's own leaf skin hugs a GroundPatch's relief, and this ground has
## none: here the leaves lie on it as they are.
func _leaf_skin()->Material:
	var leaf:=StandardMaterial3D.new()
	leaf.albedo_texture=load(Cover.DIR+'fallen_color.webp')
	leaf.albedo_color=Color(.76,.68,.60)
	leaf.normal_enabled=true
	leaf.normal_texture=load(Cover.DIR+'fallen_normal.webp')
	leaf.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	leaf.alpha_scissor_threshold=.4
	leaf.cull_mode=BaseMaterial3D.CULL_DISABLED
	leaf.roughness=.9
	leaf.metallic_specular=.25
	return leaf

func _lay(into:Array,rng:RandomNumberGenerator,from:Vector3,way:float,out:float,size:float)->void:
	var x:=from.x+cos(way)*out
	var z:=from.z+sin(way)*out
	var up:=Vector3(drawn_height(x-.4,z)-drawn_height(x+.4,z),.8,drawn_height(x,z-.4)-drawn_height(x,z+.4)).normalized()
	var b:=Basis(Quaternion(Vector3.UP,up))*Basis(Vector3.UP,rng.randf()*TAU)
	into.append(Transform3D(b.scaled_local(Vector3.ONE*size),Vector3(x,drawn_height(x,z)-.01,z)))

## Broadleaves of one autumn colour. Their turning share is no other tree's,
## so their leaf materials are their own and no other place changes.
func _specimens(id:String,poses:Array,turning:float,colours:Array)->void:
	if poses.is_empty(): return
	for mesh:ArrayMesh in HillTrees.meshes(self,id,turning):
		for part in mesh.get_surface_count():
			var m:=mesh.surface_get_material(part) as ShaderMaterial
			if m.shader.resource_path!=HillTrees.SHADER: continue
			for k in 3: m.set_shader_parameter(['turned_a','turned_b','turned_c'][k],Color(colours[k]))
	HillTrees.plant(self,{id:poses},{id:turning})

func _plant_hills(west:MeshInstance3D,east:MeshInstance3D,front:MeshInstance3D)->void:
	var rows:Array=keep('hill_wood',_hill_wood.bind(west,east,front))
	HillTrees.plant_far(self,rows,HILL_TURNING)
	# For tools/scenery/fuji_hill_trees_check.gd.
	set_meta('hill_trees',rows)
	set_meta('hill_meshes',[west,east,front])

## The trees as ScanTrees.far_rows() gives them: [id, tile, middle, count, buffer].
func _hill_wood(west:MeshInstance3D,east:MeshInstance3D,front:MeshInstance3D)->Array:
	var sheets:=[_hill_sheet(west,CENTER,true),_hill_sheet(east,CENTER,true),
		_hill_sheet(front,Vector3(0,0,-60),false)]
	var rng:=RandomNumberGenerator.new()
	rng.seed=HILL_SEED
	var poses:={'pine_a':[],'pine_b':[],'broad_a':[],'broad_b':[]}
	var taken:={}
	# far_rows() sizes each tree by its mesh's height, known once it is loaded.
	for id:String in poses: HillTrees.meshes(self,id,HILL_TURNING.get(id,0.0))
	for j in int(560.0/HILL_STEP):
		for i in int(520.0/HILL_STEP):
			# Jittered and warped so no rows show, gathered into copses with
			# openings between, thinner behind the angler (PR #251's rules).
			var x:=-260.0+(i+rng.randf_range(-.48,.48))*HILL_STEP
			var z:=-340.0+(j+rng.randf_range(-.48,.48))*HILL_STEP
			x+=HILL_STEP*.6*sin(z*.117+x*.031)
			z+=HILL_STEP*.6*sin(x*.097-z*.043)
			if not _hill_spot(sheets,x,z): continue
			var north:=smoothstep(-.62,.62,cos(atan2(x-CENTER.x,CENTER.z-z)))
			var copse:=sin(x*.103+z*.043)*.43+sin(z*.057-x*.035)*.57
			var patch:=sin(x*.217+sin(z*.077)*1.8)*.27
			if rng.randf()>lerpf(.35,1.0,north)*lerpf(.32,1.40,smoothstep(-.75,.60,copse+patch)): continue
			# The near wood's mix, about three pines to two broadleaves, in drifts.
			var broad:=rng.randf()<.38+.22*sin(x*.047+sin(z*.031)*2.1)
			var id:String=('broad_a' if rng.randf()<.6 else 'broad_b') if broad else ('pine_a' if rng.randf()<.6 else 'pine_b')
			var tall:=rng.randf_range(7.0,11.5) if broad else rng.randf_range(8.0,13.0)
			tall*=_by_water(x,z)
			var size:=Vector3(rng.randf_range(.9,1.2),1.0,rng.randf_range(.9,1.2))*tall
			poses[id].append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU)*Basis.from_scale(size),Vector3(x,_hill_foot(sheets,x,z)-HILL_SINK,z)))
			_take_room(taken,x,z,tall)
	# The copses left the banks beside the lake mostly bare. A finer second
	# pass, on a stream of its own, fills from 3 m off the water to the crests
	# wherever no tree stands yet.
	var fill:=RandomNumberGenerator.new()
	fill.seed=HILL_SEED+1
	for j in int((HILL_FROM+130.0)/HILL_BANK_STEP):
		for i in int(430.0/HILL_BANK_STEP):
			var x:=-215.0+(i+fill.randf_range(-.45,.45))*HILL_BANK_STEP
			var z:=-130.0+(j+fill.randf_range(-.45,.45))*HILL_BANK_STEP
			if absf(x)<HILL_BANK_X or z>=HILL_FROM or not _hill_spot(sheets,x,z): continue
			var broad:=fill.randf()<.38+.22*sin(x*.047+sin(z*.031)*2.1)
			var id:String=('broad_a' if fill.randf()<.6 else 'broad_b') if broad else ('pine_a' if fill.randf()<.6 else 'pine_b')
			var tall:=fill.randf_range(7.0,11.5) if broad else fill.randf_range(8.0,13.0)
			tall*=_by_water(x,z)
			if not _has_room(taken,x,z,tall): continue
			# Not at a drop, where the foot would have to sink deep.
			var foot:=_hill_foot(sheets,x,z)
			if _hill_top(sheets,x,z).x-foot>.8: continue
			var size:=Vector3(fill.randf_range(.9,1.2),1.0,fill.randf_range(.9,1.2))*tall
			poses[id].append(Transform3D(Basis(Vector3.UP,fill.randf()*TAU)*Basis.from_scale(size),Vector3(x,foot-HILL_SINK,z)))
			_take_room(taken,x,z,tall)
	return HillTrees.far_rows(poses)

## Low by the water: under half height 3 m off it, full from 18 m.
func _by_water(x:float,z:float)->float:
	return lerpf(.45,1.0,smoothstep(3.0,18.0,float(shore(x,z))))

## The lowest drawn surface at the middle and round the foot of a trunk.
func _hill_foot(sheets:Array,x:float,z:float)->float:
	var low:=_hill_top(sheets,x,z).x
	for side:Vector2 in [Vector2(HILL_FOOT,0),Vector2(-HILL_FOOT,0),Vector2(0,HILL_FOOT),Vector2(0,-HILL_FOOT)]:
		var there:=_hill_top(sheets,x+side.x,z+side.y).x
		if there!=-INF: low=minf(low,there)
	return low

## The trunks planted so far, by 6 m squares: (x, z, height).
func _take_room(taken:Dictionary,x:float,z:float,tall:float)->void:
	var cell:=Vector2i(floori(x/6.0),floori(z/6.0))
	if not taken.has(cell): taken[cell]=[]
	taken[cell].append(Vector3(x,z,tall))

func _has_room(taken:Dictionary,x:float,z:float,tall:float)->bool:
	var cell:=Vector2i(floori(x/6.0),floori(z/6.0))
	for a in range(-1,2):
		for b in range(-1,2):
			for other:Vector3 in taken.get(cell+Vector2i(a,b),[]):
				if Vector2(x-other.x,z-other.y).length()<HILL_BANK_ROOM*(tall+other.z): return false
	return true

## The drawn surface at (x, z): x its height (-INF for none), y how far up a
## hill it is, z 1 where it is a side hill, 2 the front hill, 0 the ground.
func _hill_top(sheets:Array,x:float,z:float)->Vector3:
	var inside:=maxf(absf(x),absf(z))<GROUND_HALF-.05
	var top:=Vector3(drawn_height(x,z) if inside else -INF,0.0,0.0)
	for sheet:Dictionary in sheets:
		var at:=_hill_at(sheet,x,z)
		if at.x>top.x: top=Vector3(at.x,at.y,1.0 if sheet.planted else 2.0)
	return top

## Whether a hill tree may stand at (x, z): on a side hill where it is what
## shows, else on the ground's bare rim and far bank.
func _hill_spot(sheets:Array,x:float,z:float)->bool:
	var top:=_hill_top(sheets,x,z)
	# Not past the crest, where no one sees it, nor in the water.
	if top.z==1.0: return top.y<=.82 and top.x>=.6
	if top.z==2.0 or top.x==-INF or maxf(absf(x),absf(z))>=GROUND_HALF-.6: return false
	if z>=HILL_FROM and maxf(absf(x),absf(z))<=110.0: return false
	var s:float=shore(x,z)
	return not (s<3.0 or (z>-12.0 and s<16.0 and absf(x)<50.0) or Vector2(x,z).distance_to(ISLAND)<ISLAND_CLEAR)

## A hill mesh read back as its grid: columns of one bearing and rows of one
## radius about `center`, both evenly spaced.
func _hill_sheet(hill:MeshInstance3D,center:Vector3,planted:bool)->Dictionary:
	var pos:PackedVector3Array=hill.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var cols:=int(pos.size()/float(HILL_ROWS))
	var first:=pos[0]-center
	var last:=pos[cols-1]-center
	var back:=pos[(HILL_ROWS-1)*cols]-center
	return {'pos':pos,'cols':cols,'center':center,'planted':planted,
		'a0':atan2(first.x,-first.z),'a1':atan2(last.x,-last.z),
		'r0':Vector2(first.x,first.z).length(),'r1':Vector2(back.x,back.z).length()}

## 반지름과 각도로 고른 칸의 두 삼각형으로 높이(x)를 추정한다.
## 원호와 직선 모서리 사이에서는 두 번째 삼각형 밖으로 외삽할 수 있다.
## 범위 밖이면 x는 -INF다. y는 앞쪽부터 뒤까지의 반지름 비율로, 범위 밖에서도 자르지 않는다.
func _hill_at(sheet:Dictionary,x:float,z:float)->Vector2:
	var center:Vector3=sheet.center
	var dx:=x-center.x
	var dz:=z-center.z
	var u:float=(sqrt(dx*dx+dz*dz)-sheet.r0)/(sheet.r1-sheet.r0)
	var v:float=(atan2(dx,-dz)-sheet.a0)/(sheet.a1-sheet.a0)
	if u<0.0 or u>1.0 or v<0.0 or v>1.0: return Vector2(-INF,u)
	var cols:int=sheet.cols
	var i:=mini(int(v*(cols-1)),cols-2)
	var j:=mini(int(u*(HILL_ROWS-1)),HILL_ROWS-2)
	var pos:PackedVector3Array=sheet.pos
	var a:=pos[j*cols+i]
	var b:=pos[j*cols+i+1]
	var c:=pos[(j+1)*cols+i]
	var d:=pos[(j+1)*cols+i+1]
	var p:=Vector2(x,z)
	# The cell's two triangles share the diagonal b-c.
	var w:=_hill_weights(p,a,b,c)
	if minf(w.x,minf(w.y,w.z))>=-.001: return Vector2(a.y*w.x+b.y*w.y+c.y*w.z,u)
	w=_hill_weights(p,b,d,c)
	return Vector2(b.y*w.x+d.y*w.y+c.y*w.z,u)

func _hill_weights(p:Vector2,a:Vector3,b:Vector3,c:Vector3)->Vector3:
	var ab:=Vector2(b.x-a.x,b.z-a.z)
	var ac:=Vector2(c.x-a.x,c.z-a.z)
	var ap:=p-Vector2(a.x,a.z)
	var den:=ab.cross(ac)
	var s:=ap.cross(ac)/den
	var t:=ab.cross(ap)/den
	return Vector3(1.0-s-t,s,t)

## Small susuki islands land just behind shallows, away from both
## the scenic promenade and the shrines/boat approaches. Wetland supplies
## textured, arching leaves and real seed heads, with its usual mid LOD.
func _wild_shore_colonies(fringe:Array,susuki:Array)->void:
	var wetland=load('res://maps/photoreal/Wetland.gd')
	if wetland==null: return
	var batch_defs:=[['tussock', fringe, 0.0, 2.2, .39, 36],['reeds_b', susuki, .35, 3.5, .31, 26]]
	for item in batch_defs:
		var poses:=[]
		for src:Transform3D in item[1]:
			var at:=Vector2(src.origin.x,src.origin.z)
			var d:=float(shore(at.x,at.y))
			if d<float(item[2]) or d>float(item[3]) or not kit_clear(at.x,at.y,2.4): continue
			var patch:=sin(at.x*.20+at.y*.12)*cos(at.y*.27-at.x*.09)
			if patch<float(item[4]): continue
			var root:=drawn_height(at.x,at.y)
			if root<-.025: continue
			var usable:=true
			for previous:Transform3D in poses:
				if Vector2(previous.origin.x,previous.origin.z).distance_squared_to(at)<.95:
					usable=false
					break
			if not usable: continue
			var yaw:=atan2(src.basis.z.x,src.basis.z.z)
			var scale:=clampf(src.basis.x.length(),.53,.85)
			poses.append(Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3.ONE*scale),Vector3(at.x,root-.04,at.y)))
			if poses.size()>=int(item[5]): break
		wetland.batch_cover(self,item[0],poses,76.0)

## The nature kit goes round the wild shores: at an angle round the lake,
## out from its edge by about the distance wanted (a little further, since
## the shore distance grows more slowly at the lake's long ends).
func kit_spot(rng:RandomNumberGenerator,_band:String,d_from:float,d_to:float)->Vector2:
	var a=rng.randf()*TAU
	var edge=Vector2(cos(a)*100.0,sin(a)*84.0)*lake_radius(a)
	var p=edge+edge.normalized()*rng.randf_range(d_from*1.2-1.0,d_to*1.2+1.0)
	return Vector2(CENTER.x+p.x,CENTER.z+p.y)
## Not on the promenade or the jetty, the island, the bridge or round the
## torii, and only on the ground that is built, a margin in from its edge.
func kit_clear(x:float,z:float,margin:float)->bool:
	if z>-12.0-margin or absf(x)>GROUND_HALF-5.0-margin or z<-GROUND_HALF+5.0+margin: return false
	if Vector2(x,z).distance_to(ISLAND)<ISLAND_CLEAR+margin: return false
	if _on_headland(x,z) or _near_path(x,z,PATH_ROOM+margin): return false
	return Vector2(x-TORII.x,z-TORII.z).length()>TORII_CLEAR+margin

## The nature kit's sword fern is an emerald unlike anything else in the
## autumn wood: its spots are noted here and get the scanned fern instead
## (_plant_kit_ferns). The kit rolls and counts them as before.
var _kit_ferns:Array=[]
func kit_keep(piece:String,at:Vector2,size:float)->bool:
	if piece!='fern' or not Cover.ready(): return true
	_kit_ferns.append([at,size])
	return false

func _plant_kit_ferns()->void:
	var poses:=[]
	for spot:Array in _kit_ferns:
		var at:Vector2=spot[0]
		var up:=Vector3(drawn_height(at.x-.4,at.y)-drawn_height(at.x+.4,at.y),.8,drawn_height(at.x,at.y-.4)-drawn_height(at.x,at.y+.4)).normalized()
		var turn:=fposmod(sin(at.x*41.3+at.y*17.9)*4375.5,1.0)*TAU
		var lie:=Basis(Quaternion(Vector3.UP,up))*Basis(Vector3.UP,turn)
		poses.append(Transform3D(lie.scaled_local(Vector3.ONE*float(spot[1])*KIT_FERN_SIZE),Vector3(at.x,drawn_height(at.x,at.y)-.03,at.y)))
	Cover.spread(self,'fern',poses,16.0,float(look.kit.get('cover_range',140.0)),true)

func life():
	flock(Vector3(10,22,-40),40,2,2.2,Color('4a3c30'),Color('2a221c'),1.8)
	flock(Vector3(-30,12,30),14,5,.9,Color('1a1a1c'),Color('0c0c0d'),4.4)
	drift('motes',Vector3(-4,3,4),Vector3(12,2.5,8),40,{'blink':0.0,'color':Color('fff4dc'),'size':.02,'wander':.8,'rise':.6,'strength':.35})
	fish_rises(scan_rise_spots(100,3.0,-.8),11.0,.22,Color('6a7466'))
	# A bush warbler in the trees behind; a temple bell somewhere across the water.
	emitter('res://maps/audio/uguisu.ogg',Vector3(-10,6,28),14,-4.0,90)
	now_and_then('res://maps/audio/bell.ogg',Vector3(80,10,-120),45.0,95.0,70.0,-2.0)
	emitter('res://maps/audio/lapping_lake_near.ogg',Vector3(-3,.2,10),4,-10.0,25)
