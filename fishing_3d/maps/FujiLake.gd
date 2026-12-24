extends 'res://maps/MapBase.gd'
## 후지 호숫가: a lake at the foot of Mt Fuji in autumn, in the manner of the
## Fuji Five Lakes in Yamanashi. The angler fishes from a granite embankment
## promenade with stone lanterns; across the still water the snow-capped cone
## stands mirrored in the lake. A red arched bridge leads to a little shrine
## island with a torii in the shallows; rental rowboats wait at a wooden
## jetty; black pines and red maples line the shore.

const FujiIsland := preload('res://assets/photoreal/fuji/ground/FujiIsland.gd')
const FujiGround := preload('res://assets/photoreal/fuji/ground/FujiGround.gd')
const FujiTrees := preload('res://assets/photoreal/fuji/trees/FujiTrees.gd')
const FujiRidges := preload('res://assets/photoreal/fuji/ridges/FujiRidges.gd')
const Waterfront := preload('res://assets/photoreal/fuji/props/FujiWaterfront.gd')
const ShoreLife := preload('res://assets/photoreal/fuji/audio_life/FujiShoreLife.gd')
const FujiLeafFall := preload('res://assets/photoreal/fuji/drift/FujiLeafFall.gd')

var _waterfront := Waterfront.new()
var _shore_life: ShoreLife
var _lanterns: Array[OmniLight3D] = []
var _wick: ShaderMaterial
var _lantern_period := ''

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
## Half the width of the built ground (ground(220, 1.1)).
const GROUND_HALF:=121.0
## Per-place paint bindings remain available for the anglers' portable gear.
## The architectural models supply their own directional joinery/granite scans.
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

func lake_radius(a:float)->float:
	return 1.0+.06*sin(a*3.0+1.1)+.04*sin(a*5.0+.2)
func shore(x,z):
	if _on_island(x,z): return 1.0
	if absf(x-30)<1.6 and z>-10 and z<9.5: return 1.0
	var v=Vector2((x-CENTER.x)/100.0,(z-CENTER.z)/84.0)
	return (v.length()-lake_radius(v.angle()))*84.0
func _on_island(x,z)->bool:
	return Vector2(x,z).distance_to(ISLAND)<ISLAND_R
func height(x,z):
	var v=Vector2((x-CENTER.x)/100.0,(z-CENTER.z)/84.0)
	var s=(v.length()-lake_radius(v.angle()))*84.0
	var isl=ISLAND_R-Vector2(x,z).distance_to(ISLAND)
	if isl>0: return minf(isl*.3,1.4)-.2
	if s<0: return -(.4+minf(-s,40)*.14)+noise.get_noise_2d(x*.3,z*.3)*.2
	# A level promenade along the south shore, rising woods behind it.
	var prom=1.0-smoothstep(8,13,s)
	var h=lerpf(WALK+maxf(0,s-10)*.2,WALK,prom) if z>-10 else minf(s,4)*.2+maxf(0,s-4)*.45
	h+=maxf(0,s-24)*(.5+.3*noise.get_noise_2d(x*.25,z*.25))
	return minf(h,60)+smoothstep(10,20,s)*noise.get_noise_2d(x*.8,z*.8)*.8
func ground_color(x,z)->Color:
	var v=Vector2((x-CENTER.x)/100.0,(z-CENTER.z)/84.0)
	var s=(v.length()-lake_radius(v.angle()))*84.0
	var n=noise.get_noise_2d(x*2,z*2)
	if s<0:
		var bed=Color('a49a84').lerp(Color('6e6a5c'),clampf(-s/10,0,1))
		return Color(bed.r,bed.g,bed.b,0)
	if _on_island(x,z): return Color('8a8a5a')
	# Pale granite chippings on the promenade, leaf litter under the trees.
	var paved=1.0-smoothstep(8.5,10.5,s) if z>-10 else 0.0
	var c=Color('d9d4c8').lerp(Color('cdc7b8'),.5+n*.5).lerp(Color('6b7a44').lerp(Color('8a7a46'),.5+n*.5)*(.95+.08*n),1.0-paved)
	if scanned:
		# Photoreal tier: a dark wet mud and pebble band at the natural
		# waterline, drying out over the first metre of bank.
		var wet=1.0-smoothstep(.05,1.25,s+noise.get_noise_2d(x*2.1,z*2.1)*.3)
		c=c.lerp(Color('433b30'),wet*.62)
	return Color(c.r,c.g,c.b,1.0-paved)
func spawn()->Dictionary:
	return {'position':Vector3(-3,WALK+.62,12.5),'yaw':.12,'pitch':-.1}
func reset_point()->Dictionary:
	return spawn()
func cast_blocked(target:Vector3)->bool:
	if Vector2(target.x,target.z).distance_to(ISLAND)<ISLAND_CLEAR: return true
	if absf(target.x-30)<3 and target.z>-12: return true
	if Vector2(target.x-TORII.x,target.z-TORII.z).length()<TORII_CLEAR: return true
	if absf(target.x-JETTY.x)<3 and target.z>JETTY.z-7: return true
	return false
func ambience()->Dictionary:
	return ShoreLife.beds()

func hear(period: String, weather_id: String, rod_tip := Vector3.INF) -> void:
	super.hear(period, weather_id, rod_tip)
	if _shore_life: _shore_life.hear(period, weather_id)
	if period != _lantern_period: _light_lanterns(period)

func heard(period: String, weather_id: String) -> PackedStringArray:
	return ShoreLife.heard_here(period, weather_id)

func set_audible(on: bool) -> void:
	super.set_audible(on)
	if on and _shore_life:
		# The two retired looping emitters each used a motion draw on unmute.
		# Keep the shared rise/boat schedule; our wildlife and heels use private RNGs.
		motion_rng.randf()
		motion_rng.randf()
	if _shore_life: _shore_life.power(on)


const TORII:=Vector3(27,0,-25)

func build():
	Props.bind_place(self,PAINTS)
	_seed_construction(3776)
	set_wind(Vector2(.4,.9),.3)
	terrain()
	embankment()
	shrine_island()
	jetty()
	woods()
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
	fuji()
	# The surveyed catchment joins outside the playable land. The mountain's
	# own summit DEM above is untouched; plain/headless still has its backdrop.
	if not scanned or not FujiRidges.build(self):
		ridges(CENTER,210,-PI*.95,-PI*.25,46,'40553c',.6,140,1.0)
		ridges(CENTER,210,PI*.25,PI*.95,52,'3f533b',.6,140,7.0)
		ridges(Vector3(0,0,-60),230,-PI*.3,PI*.3,20,'34472f',.5,120,13.0)
	life()
	Props.release()

## The lake's ground: leaf litter in the woods, gravel on the promenade.
func terrain():
	noise.seed=2236
	noise.frequency=.05
	var land: MeshInstance3D = ground(220,1.1,preload('res://nature/forest_floorDiffuse.webp'),preload('res://nature/forest_floornor_gl.webp'),.25,.55,
		[preload('res://assets/materials/bicolour_gravel_diff.webp'),preload('res://assets/materials/bicolour_gravel_nor.webp'),.5,1.7])
	if scanned: FujiGround.apply(self, land)  # Visual displacement; original walk triangles remain authoritative.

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
		var summit:=dem_mountain('fuji',eye+dir*far,scale,floor_m,eye,Vector2(2600,16700),12.0,1,
				look.get('fuji',{}))
		if summit!=null:
			FujiRidges.finish_summit(summit)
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
	# Render-only shore treatment; neither tier owns a walking or casting collider here.
	if scanned:
		FujiGround.embankment(self)
	else:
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
	for lx in [-38.0,-22.0,-8.0,8.0,21.0]:
		toro(Vector3(lx,WALK,_shore_z(lx)+2.6))
	# Benches and anglers' things.
	_waterfront.bench(self,Vector3(-14,WALK,_shore_z(-14)+3.6))
	_waterfront.bench(self,Vector3(14,WALK,_shore_z(14)+3.6))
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

func toro(at: Vector3) -> void:
	var lantern := _waterfront.place(self, &'lantern', at)
	solid(at + Vector3(0,.9,0), Vector3(.6,1.8,.6))
	if not scanned: return
	if _wick == null:
		for s in lantern.mesh.get_surface_count():
			var finish := lantern.get_surface_override_material(s) as ShaderMaterial
			if finish != null and finish.resource_name == 'Fuji_wick':
				_wick = finish
				_wick.set_shader_parameter('ember', .03)
				break
	# Small oil light inside the physically open chamber. No shadow-map cost;
	# daytime and distant lanterns never add lights to the cluster.
	var lamp := OmniLight3D.new()
	lamp.name = "OilLight"
	lamp.position = Vector3(0,1.32,0)
	lamp.light_color = Color('ffbf79')
	lamp.omni_range = 1.75
	lamp.shadow_enabled = false
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 12.
	lamp.distance_fade_length = 6.
	lamp.visible = false
	lantern.add_child(lamp)
	_lanterns.append(lamp)

func _light_lanterns(period: String) -> void:
	_lantern_period = period
	var amount := 0.
	match period:
		'dawn': amount = .18
		'dusk': amount = .52
		'night': amount = .65
	if _wick != null: _wick.set_shader_parameter('ember', .03 + amount * 2.1)
	for lamp in _lanterns:
		lamp.light_energy = amount
		lamp.visible = amount > 0.

func shrine_island():
	# On the unscanned tier, creating the old plank palettes advanced the same
	# private stream that later sets boulder, mooring and forest positions.
	# Warm those materials in their original order without drawing old meshes.
	if not scanned: material(PLANKS[1])
	_waterfront.place(self, &'bridge', Vector3(30,WALK,-1))
	# The 18 original tilted tread colliders stay in the same poses. The
	# seventy real visual deck planks follow that arch, not vice versa.
	var steps = 18
	for i in steps:
		var t = (i+.5)/steps
		var z = lerpf(9.0,-11.0,t)
		var y = WALK-.1+sin(t*PI)*1.6
		var slope = cos(t*PI)*1.6*PI/20.0
		var deck = solid_at(Transform3D(Basis(Vector3.RIGHT,slope),Vector3(30,y,z)),
				Vector3(2.4,.14,20.0/steps+.05))
		deck.set_meta(&'footstep_surface', &'wood')
	for x in [-1.25,1.25]:
		solid(Vector3(30+x,WALK+1.4,-1),Vector3(.15,1.6,20))
	# The island: rocks, a stone path, a small shrine with a copper roof.
	var rocks=[]
	for i in 26:
		var a=_build_randf()*TAU
		rocks.append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3(1.3,.7,1.1)*_build_randf_range(.6,1.4)),Vector3(ISLAND.x+cos(a)*7.4,_build_randf_range(-.4,.3),ISLAND.y+sin(a)*7.4)))
	if not scanned or not FujiIsland.add(self,rocks): boulders(rocks,Color('8b857a'))
	var shrine=Vector3(36,height(36,-21),-21)
	if not scanned: material(PLANKS[9])
	_waterfront.place(self, &'shrine', shrine)
	solid(shrine+Vector3(0,.3,0),Vector3(3.2,.6,2.8))
	solid(shrine+Vector3(0,1.6,0),Vector3(2.2,2.0,1.8))
	scenery('wooden_lantern_01',shrine+Vector3(-1.8,.6,-1.6),.55)
	scenery('wooden_lantern_01',shrine+Vector3(1.8,.6,-1.6),.55)
	_waterfront.place(self, &'torii', TORII, PI*.15)

## The boat hire's jetty: its middle. The landward end sits on the bank's edge
## stones, so one walks out on it level from the promenade to the boats.
const JETTY:=Vector3(-24,WALK-.03,3.25)
func jetty():
	if not scanned:
		material(PLANKS[0])
		material(PLANKS[5])
		material(PLANKS[3])
	var origin := JETTY
	_waterfront.place(self, &'pier', origin)
	# The floor runs on over the edge stones to the promenade: the ground under
	# them falls away to the water.
	var deck = solid_at(Transform3D(Basis(),origin+Vector3(0,0,.6)),Vector3(2.2,.14,13.2))
	deck.set_meta(&'footstep_surface', &'wood')
	for i in 3:
		# Clear the edge of the 2.2 m deck and the 3.7 m yawed hull.
		# The float path, orientation draw and cast rules are unchanged.
		var mooring := _waterfront.mooring_at(i,origin)
		var b := _waterfront.place(self, &'rowboat', mooring, PI*.5+_build_randf_range(-.1,.1))
		float_on_water(b,.6)
	# A lone angler rowing a slow circuit far out on the lake.
	var rower := _waterfront.place(self, &'rowboat')
	sail(rower,[Vector3(-30,0,-60),Vector3(10,0,-82),Vector3(50,0,-70),Vector3(30,0,-110),Vector3(-20,0,-118),Vector3(-50,0,-90)],.9,.3)

func woods():
	var pines=[]
	var maples=[]
	var autumn_red=[]
	var autumn_gold=[]
	var promenade_pines=[]
	var leaves_at=[]
	for i in 2600:
		var x=_build_randf_range(-110,110)
		var z=_build_randf_range(-110,110)
		var s=shore(x,z)
		if s<3 or (z>-12 and s<16 and absf(x)<50) or _on_island(x,z): continue
		var y = drawn_height(x,z) if scanned else height(x,z)-.3
		var tr=Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3.ONE*_build_randf_range(7,13)),Vector3(x,y,z))
		if _build_randf()<.38: maples.append(tr)
		else: pines.append(tr)
	# Specimen trees along the promenade.
	for lx in [-44.0,-31.0,-16.0,-6.0,12.0,24.0]:
		var tr=Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3.ONE*_build_randf_range(6,8)),Vector3(lx,WALK-.2,_shore_z(lx)+7))
		if int(lx)%2!=0:
			if scanned:
				tr.origin.y = drawn_height(lx, tr.origin.z)
				promenade_pines.append(tr)
			else:
				pines.append(tr)
		else:
			leaves_at.append(tr)
			if scanned:
				# Preserve the authored promenade anchors and their leaf drift.
				var specimen:Transform3D=tr
				specimen.origin.y=drawn_height(lx,tr.origin.z)
				if lx<0.0: autumn_red.append(specimen)
				else: autumn_gold.append(specimen)
			else:
				maples.append(tr)
	if scanned:
		FujiTrees.plant(self, pines, maples, autumn_red, autumn_gold, promenade_pines)
	else:
		crowns(pines,Vector3(.5,.62,.5),[1,2],'3d2e25')
		crowns(maples,Vector3(1.25,.55,.3),[0,3],'4a3328')
	for p in leaves_at:
		# Keep each tree’s original yaw and scale for its leaf tips; plant uses the same 26 × 3 motion draws.
		FujiLeafFall.plant(self,p)
	if scanned:
		# Photoreal tier: WeedsJS-style lakeside bands by shore distance:
		# dry meadow grass up the bank, a shorter damp fringe at the water's
		# edge. The new ground pass grows physical susuki culms behind it. The angler's
		# promenade and casting lane (south shore, z > -12) stay clear.
		# Near meadow grass is distance-culled (Grassworks).
		var meadow=[]
		for i in 1500:
			var x=_build_randf_range(-60,60)
			var z=_build_randf_range(15,32)
			var s=shore(x,z)
			if s<7.5: continue
			meadow.append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU)*Basis(Vector3.RIGHT,_build_randf()*.5).scaled(Vector3.ONE*_build_randf_range(.22,.5)),Vector3(x,height(x,z)+.12,z)))
		var fringe=[]
		for i in 1200:
			var a=_build_randf()*TAU
			var v=Vector2(cos(a)*100,sin(a)*84)*(lake_radius(a)+_build_randf_range(.0,.045))
			var p=Vector3(CENTER.x+v.x,0,CENTER.z+v.y)
			if p.z>-12 or _on_island(p.x,p.z): continue
			var s=shore(p.x,p.z)
			if s<-.35 or s>2.2: continue
			fringe.append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU)*Basis(Vector3.RIGHT,_build_randf()*.35).scaled(Vector3.ONE*_build_randf_range(.35,.8)),Vector3(p.x,height(p.x,p.z)+.1,p.z)))
		# The new susuki uses its own seed. Consume only the old successful
		# placement draws so all subsequent construction keeps its original state.
		for i in 900:
			var a=_build_randf()*TAU
			var v=Vector2(cos(a)*100,sin(a)*84)*(lake_radius(a)+_build_randf_range(.0,.05))
			var p=Vector3(CENTER.x+v.x,0,CENTER.z+v.y)
			if p.z>-12 or _on_island(p.x,p.z): continue
			var s=shore(p.x,p.z)
			if s<.3 or s>3.5: continue
			_build_randf()
			_build_randf()
			_build_randf_range(.8,1.5)
		var gn=reeds(meadow,'5d6a3a','8a8550',.022,1.4)
		gn.visibility_range_end=50.0
		gn.visibility_range_end_margin=6.0
		# Swap the smooth wild-shore stripe for distinct seed-head islands.
		# Preserve the construction rolls above, and let the existing kit
		# supply the sparse fringe outside of these islands.
		_wild_shore_colonies(fringe)
		waterside_kit()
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

## Short damp fringe only. FujiGround owns the tall flowering plumes.
func _wild_shore_colonies(fringe: Array) -> void:
	var poses := []
	for src: Transform3D in fringe:
		var at := Vector2(src.origin.x,src.origin.z)
		var d := float(shore(at.x,at.y))
		if d < 0. or d > 2.2 or not kit_clear(at.x,at.y,2.4): continue
		var patch := sin(at.x*.20+at.y*.12)*cos(at.y*.27-at.x*.09)
		if patch < .39: continue
		var root := drawn_height(at.x,at.y)
		if root < -.025: continue
		var usable := true
		for previous: Transform3D in poses:
			if Vector2(previous.origin.x,previous.origin.z).distance_squared_to(at)<.95:
				usable=false
				break
		if not usable: continue
		var yaw := atan2(src.basis.z.x,src.basis.z.z)
		var width := clampf(src.basis.x.length(),.53,.85)
		poses.append(Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3.ONE*width),Vector3(at.x,root-.04,at.y)))
		if poses.size()>=36: break
	preload('res://maps/photoreal/Wetland.gd').batch_cover(self, 'tussock', poses, 76.0)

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
	return Vector2(x-TORII.x,z-TORII.z).length()>TORII_CLEAR+margin

func life():
	flock(Vector3(10,22,-40),40,2,2.2,Color('4a3c30'),Color('2a221c'),1.8)
	flock(Vector3(-30,12,30),14,5,.9,Color('1a1a1c'),Color('0c0c0d'),4.4)
	drift('motes',Vector3(-4,3,4),Vector3(12,2.5,8),40,{'blink':0.0,'color':Color('fff4dc'),'size':.02,'wander':.8,'rise':.6,'strength':.35})
	fish_rises(scan_rise_spots(100,3.0,-.8),11.0,.22,Color('6a7466'))
	# Keep the original bite-relevant rise model above and the distant temple bell;
	# use one field-recorded shore bed, rather than adding a second loop at spawn.
	if audible: motion_rng.randf()  # Replaces the retired bird loop's original start offset.
	now_and_then('res://maps/audio/bell.ogg',Vector3(80,10,-120),45.0,95.0,70.0,-2.0)
	if audible: motion_rng.randf()  # Replaces the retired shore loop's original start offset.
	_shore_life = ShoreLife.new()
	_shore_life.setup(self)
