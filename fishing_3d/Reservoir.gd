extends 'res://maps/MapBase.gd'
## 산빛 저수지: the original map. Its terrain, pier, lodge and forest are unchanged.
## Weather is local to this Reservoir, drawn with its fixed plain-tier shaders.
## Fog affects the visible background, not the sky's radiance cubemap.
enum WeatherField {
	FOG, FOG_COLOR, FOG_SKY_AFFECT, AMBIENT, AMBIENT_ENERGY, SUN, SUN_ENERGY
}

const _WEATHER_LABELS := ["맑음", "노을", "아침 안개"]
const _WEATHER_SECONDS := 3.0
const _WEATHER_TIME_EPS := 1e-9
# Ambient and sun scaled with the clear base (ambient .73 -> .5, sun
# 1.04 -> 1.2), so dusk and mist keep their tuned balance against it
# instead of washing back to the old milky fill.
const _WEATHER_LOOKS := [
	[.0073, Color("b39b84"), .58, Color("d6c8bb"), .47, Color("ffbd7c"), 1.08],
	[.019, Color("b8c9ce"), .91, Color("d7e3e6"), .49, Color("f0f3f1"), .72]
]
var _weather_mode := 0
var _weather_epoch := 0
var _weather_play_epoch := -1
var _weather_elapsed := 0.0
var _weather_transition := false
var _weather_aquarium := false
var _weather_retired := false
var _weather_return_mode := 0
var _weather_clear: Array = []
var _weather_from: Array = []
var _weather_to: Array = []
var _weather_sample: Array = []
var _weather_world: WorldEnvironment
var _weather_env: Environment
var _weather_sky: Sky
var _weather_sky_material: ShaderMaterial
var _weather_water: ShaderMaterial
var _weather_water_shader: Shader

## Named spots in the reservoir: [x, z, radius m, kind]. The kinds are named
## in Spots.SPOTS; the map only says where they are.
const POINTS := [
	[12.0, 8.0, 3.0, "hollow"],
	[-4.0, 14.0, 3.0, "hollow"],
	[8.0, 30.0, 2.8, "weedline"],
	[-28.0, 24.0, 2.8, "weedline"],
	[32.0, -6.0, 2.8, "weedline"],
	[-12.0, 24.0, 3.2, "sunken"],
	[24.0, 6.0, 3.2, "sunken"],
]

## The named spot at a water point: the nearest point's kind while it lies
## within its radius, else "".
func spot_at(x: float, z: float) -> String:
	var best := ''
	var near := INF
	for point in POINTS:
		var d := Vector2(point[0] - x, point[1] - z).length()
		if d < near:
			near = d
			best = str(point[3]) if d <= float(point[2]) else ''
	return best

## The wooded headland on the west shore (maps/photoreal/SanbitHeadland.gd).
const Head:=preload('res://maps/photoreal/SanbitHeadland.gd')
## Set while the ground is painted: the back's top is wood's floor, not bank,
## and the trodden way goes round behind it. The scatter keeps the old answers.
var painting:=false

func shore(x,z):
	var d:float=Vector2(x,z).length()-37+noise.get_noise_2d(x,z)*minf(9,absf(x)*.83)
	if painting and Head.ridge(x,z,d,noise)>1.2: return maxf(d,9.0)
	return d

## How fast the ground climbs round the headland, metres a metre; 0 elsewhere.
func steepness(x:float,z:float)->float:
	if not Head.near(x,z): return 0.0
	return Vector2(height(x+.5,z)-height(x-.5,z),height(x,z+.5)-height(x,z-.5)).length()
## The noise's broad swells alone: its fine octaves stood the wood's floor up
## in cones.
var _swell:FastNoiseLite
func height(x,z):
	if _swell==null or _swell.seed!=noise.seed or _swell.frequency!=noise.frequency:
		_swell=noise.duplicate()
		_swell.fractal_octaves=1
	var d = shore(x,z)
	var h = minf(d*.24,1.25)+maxf(0,d-8)*(.13+.15*noise.get_noise_2d(x*.43,z*.43))+maxf(0,d-29)*(.21+.18*sin(x*.06)+noise.get_noise_2d(x*.32,z*.32)*.33)
	h += smoothstep(4,21,d)*_swell.get_noise_2d(x*2,z*2)*1.15
	# Across the water the wood climbs a hillside, crown over crown.
	if scanned: h += maxf(0.0,d-11.0)*.34*(1.0-smoothstep(-8.0,34.0,z))*(1.0-.45*smoothstep(38.0,80.0,d))
	var back:=Head.ridge(x,z,d,noise)
	if back>h-.8: h=maxf(h,back)+pow(maxf(.8-absf(h-back),0.0),2)/3.2
	# The ledge the sitting rock lies on, to cast from.
	var sit:=Head.ROCK.distance_to(Vector2(x,z))
	if sit<3.0: h=lerpf(h,.24,1.0-smoothstep(1.2,2.8,sit))
	return lerpf(h,.57,1-smoothstep(0,4,maxf(absf(x-4)-8,absf(z-42)-4)))
func terrain():
	noise.seed = 1287
	noise.frequency = .061
	if scanned and _terrain_scan(): return
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in range(241):
		for i in range(241):
			var x = i-120
			var z = j-120
			var d = shore(x,z)
			var c = Color('607148').lerp(Color('a48b68'),1-smoothstep(.9,2.2,absf(d-5+sin(x*.3))))
			if d<2: c=Color('9d8465')
			if d>23: c=Color('414e4f')
			var ao = .68+.23*noise.get_noise_2d(x*6,z*6)+_build_randf()*.14
			if absf(x-8)<4.6 and absf(z-42)<4: ao*=.5
			st.set_color(c.lerp(Color.WHITE,.55)*ao)
			st.add_vertex(Vector3(x,height(x,z),z))
			if i>0 and j>0:
				var t = j*241+i
				for v in [t-242,t-241,t,t-242,t,t-1]: st.add_index(v)
	st.generate_normals()
	var mat = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.albedo_texture=preload('res://nature/forest_floorDiffuse.webp')
	mat.normal_enabled=true
	mat.normal_texture=preload('res://nature/forest_floornor_gl.webp')
	mat.uv1_triplanar=true
	mat.uv1_world_triplanar=true
	mat.uv1_scale=Vector3.ONE*.25
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var land = draw_mesh(self,st.commit(),Vector3.ZERO,mat)
	land.create_trimesh_collision()
	for child in land.get_children():
		if child is StaticBody3D: child.set_meta(&"footstep_surface",&"soil")

## Photoreal tier: scanned forest floor and stony bank with the fine relief
## over them (ScanDress.lay), lower under the lodge's floor and the pier's boards.
func _terrain_scan()->bool:
	if dress==null: dress=Head.new(self)
	return dress.lay(240,'forest_leaves_03','forest_ground_04',.43,.32,Vector2(.075,.085),
		[[Rect2(4,38.4,8.4,7.2),.2],[Rect2(-1.8,20,3.6,20),.3]])
func ground_color(x,z)->Color:
	return dress.colour(x,z)

func _pier_surface() -> Material:
	var scan := Fidelity.scan('weathered_brown_planks')
	if scan.is_empty(): return null
	var deck := ShaderMaterial.new()
	deck.shader = load('res://maps/photoreal/PierTimber.gdshader')
	deck.set_shader_parameter('wood',scan.albedo)
	deck.set_shader_parameter('relief',scan.normal)
	deck.set_shader_parameter('arm',scan.arm)
	return deck

func pier():
	var deck := _pier_surface() if scanned else null
	var bolts := []
	solid(Vector3(0,.33,31),Vector3(3,.49,16),&"wood")
	for j in range(64):
		var z = 38.87-j*.25
		var board = box(Vector3(0,.49,z),Vector3(3,.17,.238),_build_pick(['855841','704d3b','80543b','936447']))
		if deck != null:
			board.material_override = deck
			for x in [-1.27,1.27]:
				for dz in [-.064,.064]: bolts.append(Transform3D(Basis.IDENTITY,Vector3(x,.575,z+dz)))
	if not bolts.is_empty():
		var head := CylinderMesh.new()
		head.height = .003
		head.top_radius = .009
		head.bottom_radius = .011
		head.radial_segments = 8
		head.rings = 0
		var iron := StandardMaterial3D.new()
		iron.albedo_color = Color('554d42')
		iron.metallic = .68
		iron.roughness = .57
		batch(head,bolts,iron).visibility_range_end = 16.0
	var mossy=[]
	var rope:Mesh=null
	var hemp:Material=Fidelity.scan_material('jolcham_oak_bark_01',2.6,Color('c9b48c')) if scanned else null
	if hemp==null: hemp=material('6b5034')
	var iron_band:Material=Fidelity.scan_material('rust_coarse_01',2.2,Color('6b625a')) if scanned else null
	if iron_band==null: iron_band=material('373632')
	for side in [-1,1]:
		box(Vector3(side*1.27,.29,31),Vector3(.16,.25,16),'432e27')
		for j in range(6):
			var p = Vector3(side*1.38,.52,23.3+3*j)
			var pole=CylinderMesh.new()
			pole.height=1.76
			pole.top_radius=.081
			pole.bottom_radius=.102
			pole.radial_segments=24
			pole.rings=1
			draw_mesh(self,pole,p,material('51362a'))
			solid(p,Vector3(.18,1.76,.18))
			for dy in [.6,.79]:
				var band=CylinderMesh.new()
				band.height=.048
				band.top_radius=.091
				band.bottom_radius=.091
				band.radial_segments=12
				draw_mesh(self,band,p+Vector3.UP*dy,iron_band)
			if scanned: mossy.append(Transform3D(Basis(),p+Vector3(0,-.42,0)))
			if j<5:
				solid(p+Vector3(0,.63,1.5),Vector3(.075,.11,3))
				if rope==null: rope=_laid_rope()
				draw_mesh(self,rope,p,hemp)
	if scanned and not mossy.is_empty():
		# Wet algae and moss round the piles at the waterline.
		var ring=CylinderMesh.new()
		ring.top_radius=.104
		ring.bottom_radius=.118
		ring.height=.34
		ring.radial_segments=12
		ring.rings=1
		batch(ring,mossy,Fidelity.scan_material('mossy_rock',2.2,Color('46543c')))

## A rope laid of three strands, hung slack between two piles 3 m apart.
func _laid_rope()->ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps:=78
	var at:=func(strand:int,k:int,n:int)->Array:
		var t:=float(k)/steps
		var turn:=t*3.0/.115*TAU+strand*TAU/3.0
		var slack:=Vector3(0,.69-.27*sin(t*PI)+.006*sin(t*41.0),3.0*t)
		var core:=slack+Vector3(cos(turn),sin(turn),0)*.0118
		var a:=n*TAU/5.0
		var out:=Vector3(cos(a),sin(a),0)
		return [core+out*.0122,out]
	for strand in 3:
		for k in steps:
			for n in 5:
				for c in [[0,0],[1,0],[1,1],[0,0],[1,1],[0,1]]:
					var v:Array=at.call(strand,k+c[0],n+c[1])
					st.set_normal(v[1])
					st.add_vertex(v[0])
	return st.commit()

func _wood_box(finish: Material, pos: Vector3, size: Vector3, colour: String, collision := false, surface: StringName = &"") -> void:
	var piece = box(pos,size,colour,collision,surface)
	if finish != null: piece.material_override = finish
	# Whatever reaches down to the soil gets muddy at the foot (SetDressing).
	if scanned and pos.y-size.y*.5<.75 and (absf(pos.x-8.0)>3.2 or absf(pos.z-42.0)>2.8): footed.append(piece)

var footed:=[]

const LODGE:='res://assets/photoreal/lodge/lodge.glb'

func lodge():
	if scanned and ResourceLoader.exists(LODGE) and _lodge_cabin(): return
	var glass := ShaderMaterial.new()
	glass.shader = preload('res://maps/photoreal/LodgeGlass.gdshader')
	var room := StandardMaterial3D.new()
	room.albedo_color = Color('15110e')
	room.roughness = .92
	room.emission_enabled = true
	room.emission = Color('8a5a30')
	room.emission_energy_multiplier = .055
	var lamp := StandardMaterial3D.new()
	lamp.albedo_color = Color('ffb45f')
	lamp.emission_enabled = true
	lamp.emission = Color('ffb45f')
	lamp.emission_energy_multiplier = 1.15
	var roof := Fidelity.scan_material('grey_roof_01',.38,Color('89979b')) if scanned else null
	var siding := Fidelity.scan_material('weathered_plank_siding',.33,Color('c6a38b')) if scanned else null
	var timber := Fidelity.scan_material('dark_wooden_planks',.42) if scanned else null
	var floorboards := Fidelity.scan_material('old_wood_floor',.32) if scanned else null
	_wood_box(floorboards,Vector3(8,.56,42),Vector3(7,.18,6),'634838',true,&"wood")
	for side in [-1,1]:
		_wood_box(siding,Vector3(8,2,42+side*2.94),Vector3(7,2.9,.15),'855139',true)
		_wood_box(siding,Vector3(4.6,2,42+side*1.99),Vector3(.2,2.9,1.98),'72422a',true)
		var slope = box(Vector3(8+side*1.97,4.13,42),Vector3(4.46,.19,7.4),'2a383c')
		if timber!=null:
			# Barge boards and an eaves board close the roof's cut edges.
			for edge in [[Vector3(0,-.02,3.72),Vector3(4.56,.27,.05)],[Vector3(0,-.02,-3.72),Vector3(4.56,.27,.05)],[Vector3(side*2.25,-.02,0),Vector3(.05,.27,7.5)]]:
				var board:=MeshInstance3D.new()
				var plank:=BoxMesh.new()
				plank.size=edge[1]
				board.mesh=plank
				board.position=edge[0]
				board.material_override=timber
				slope.add_child(board)
		slope.rotation.z = -side*.42
		if roof != null: slope.material_override = roof
		for j in range(3):
			var p = Vector3(5.9+j*2.09,2.16,42+side*3.10)
			var pane = box(p,Vector3(1.42,1.31,.03),'ffcf80')
			if scanned:
				pane.material_override = glass
				# Recessed dark room behind the glass, with one warm lamp fill.
				box(p+Vector3(0,0,-side*.045),Vector3(1.38,1.27,.004),'15110e').material_override = room
				box(p+Vector3(.26,-.34,-side*.038),Vector3(.2,.19,.004),'ffb45f').material_override = lamp
				# Timber reveal closes the gap from wall face to the projecting frame.
				_wood_box(timber,p+Vector3(0,.71,side*.015),Vector3(1.72,.1,.13),'352b28')
				_wood_box(timber,p+Vector3(0,-.71,side*.015),Vector3(1.72,.1,.13),'352b28')
				for k in [-1,1]:
					_wood_box(timber,p+Vector3(k*.85,0,side*.015),Vector3(.1,1.45,.13),'352b28')
			for k in [-1,0,1]:
				_wood_box(timber,p+Vector3(.72*k,0,side*.03),Vector3(.06,1.34,.06),'352b28')
				_wood_box(timber,p+Vector3(0,k*.65,side*.03),Vector3(1.45,.06,.06),'352b28')
	_wood_box(siding,Vector3(11.4,2,42),Vector3(.2,2.9,6),'6b4836',true)
	if scanned:
		# The doorway: jambs, a head with boarding over it, and a worn sill.
		for side in [-1,1]: _wood_box(timber,Vector3(4.58,1.68,42+side*.95),Vector3(.3,2.1,.14),'352b28')
		_wood_box(timber,Vector3(4.58,2.78,42),Vector3(.32,.16,2.16),'352b28')
		_wood_box(siding,Vector3(4.6,3.16,42),Vector3(.2,.62,2.0),'72422a')
		_wood_box(timber,Vector3(4.52,.6,42),Vector3(.36,.14,1.96),'352b28')
	_wood_box(timber,Vector3(8,3.53,42),Vector3(7,.23,6),'49352d',true)
	for j in range(9):
		_wood_box(siding,Vector3(8,3.69+j*.16,42),Vector3(6.8-j*.75,.17,6),'72422a')
	_lodge_door()

## Photoreal tier: the keeper's log cabin (tools/scenery/lodge/make_lodge.py),
## on the same walls, floor and roof the plain one collides with.
func _lodge_cabin()->bool:
	var wood:=Fidelity.scan_material('rough_wood',.8)
	if wood==null: return false
	var node:Node3D=load(LODGE).instantiate()
	node.name='Lodge'
	node.position=Vector3(8,.57,42)
	add_child(node)
	var glass:=ShaderMaterial.new()
	glass.shader=preload('res://maps/photoreal/LodgeGlass.gdshader')
	glass.set_shader_parameter('glass_tint',Color(.60,.61,.57))
	glass.set_shader_parameter('reflection_tint',Color(.30,.34,.33))
	var room:=StandardMaterial3D.new()
	room.albedo_color=Color('2a1c12')
	room.roughness=.9
	room.emission_enabled=true
	room.emission=Color('8a5a30')
	room.emission_energy_multiplier=.10
	var lamp:=StandardMaterial3D.new()
	lamp.albedo_color=Color('ffb45f')
	lamp.roughness=.9
	lamp.emission_enabled=true
	lamp.emission=Color('ffb45f')
	lamp.emission_energy_multiplier=2.2
	var cloth:=StandardMaterial3D.new()
	cloth.albedo_color=Color('cbbda4')
	cloth.roughness=.9
	cloth.cull_mode=BaseMaterial3D.CULL_DISABLED
	cloth.emission_enabled=true
	cloth.emission=Color('7a5a38')
	cloth.emission_energy_multiplier=.07
	cloth.vertex_color_use_as_albedo=true
	cloth.metallic_specular=.1
	# A woven cloth that lets the daylight through.
	cloth.normal_enabled=true
	cloth.normal_texture=load('res://assets/photoreal/hands/sleeve_nor.webp')
	cloth.normal_scale=.5
	cloth.uv1_scale=Vector3.ONE*3.0
	cloth.backlight_enabled=true
	cloth.backlight=Color('6b6250')
	var finish:={'glass':glass,'room':room,'lamp':lamp,'cloth':cloth}
	for sheet in [['log','rough_wood',1.0,Color('d2b699')],['cut','rough_wood',1.4,Color('ffdcae')],['timber','rough_wood',1.1,Color('b59a80')],
			['shake','rough_wood',1.0,Color('cfc3b2')],['paint','wood_peeling_paint_weathered',.62,Color('c9e0d2')],
			['iron','rust_coarse_01',2.0,Color('4c4844')],['bark','knotted_pine_bark',1.2,Color('b9a48c')]]:
		var m:=Fidelity.scan_material(sheet[1],sheet[2],sheet[3])
		if m==null: continue
		# The model's own unwrap follows the grain; its colours carry each
		# piece's tint and the shade in the joints.
		m.uv1_triplanar=false
		m.uv1_world_triplanar=false
		m.vertex_color_use_as_albedo=true
		m.metallic_specular=.22 # Dry weathered wood has no gloss to glitter with.
		finish[sheet[0]]=m
	for part:MeshInstance3D in node.find_children('*','MeshInstance3D',true,false):
		for i in part.mesh.get_surface_count():
			part.set_surface_override_material(i,finish.get(part.mesh.surface_get_material(i).resource_name))
	solid(Vector3(8,.56,42),Vector3(7,.18,6),&"wood")
	for side in [-1,1]:
		solid(Vector3(8,2,42+side*2.94),Vector3(7,2.9,.15))
		solid(Vector3(4.6,2,42+side*1.99),Vector3(.2,2.9,1.98))
	solid(Vector3(11.4,2,42),Vector3(.2,2.9,6))
	solid(Vector3(8,3.53,42),Vector3(7,.23,6))
	# The firewood by the door.
	solid(Vector3(4.28,1.13,39.86),Vector3(.44,1.1,1.6))
	_lodge_door()
	return true

## The keeper's door stays shut: nobody walks in, E at the step opens the
## management page (Lake._can_open_shop). The leaves, ironwork and name board
## are modelled in tools/scenery/life/creatures.py.
func _lodge_door()->void:
	solid(Vector3(4.6,1.72,42),Vector3(.2,2.14,2.0))
	var sheet:={'wood':['wood_peeling_paint_weathered',.62,Color('c9e0d2')],'iron':['rust_coarse_01',2.6,Color('4c4844')],
		'sign':['wooden_planks',.9,Color('d8bd98')]}
	var node:Node3D=load('res://assets/photoreal/life/door.glb').instantiate()
	node.name='LodgeDoor'
	node.position=Vector3(4.52,.672,42)
	add_child(node)
	for part:MeshInstance3D in node.find_children('*','MeshInstance3D',true,false):
		for i in part.mesh.get_surface_count():
			var id:String=part.mesh.surface_get_material(i).resource_name
			var m:Material=Fidelity.scan_material(sheet[id][0],sheet[id][1],sheet[id][2]) if scanned and sheet.has(id) else null
			if m==null: m=material({'wood':'5f7a70','iron':'3a3632','sign':'7a5f45','letters':'efe3c8'}.get(id,'efe3c8'))
			elif id in ['wood','sign']:
				# Each board carries its own piece of the scan, along its grain.
				m.uv1_triplanar=false
				m.uv1_world_triplanar=false
			part.set_surface_override_material(i,m)
	# A lamp under the eaves by the name board, warm against the shade.
	var bulb:=OmniLight3D.new()
	bulb.position=Vector3(3.55,2.95,42)
	bulb.light_color=Color('ffbd75')
	bulb.omni_range=3.2
	bulb.light_energy=.5
	add_child(bulb)
func forest():
	if scanned:
		_forest_scan()
		return
	var near=[]
	var far=[]
	var reeds=[]
	for i in range(3650):
		var x=_build_randf_range(-107,107)
		var z=_build_randf_range(-107,107)
		var d=shore(x,z)
		if d<1.4 or absf(d-5)<2 or (absf(x-4)<10 and absf(z-41)<6): continue
		var h=_build_randf_range(4.0,13.2)
		var p=Vector3(x,height(x,z)-.44,z)
		var tr=Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3.ONE*h),p)
		if Head.on_way(x,z,1.9): continue
		if d<36:
			near.append(tr)
			solid(p+Vector3.UP*2,Vector3(.34,5,.34))
		else: far.append(tr)
	var bark=CylinderMesh.new()
	bark.bottom_radius=.021
	bark.top_radius=.009
	bark.height=.5
	bark.radial_segments=7
	bark.rings=0
	var trunks=[]
	for tr in near: trunks.append(tr.translated_local(Vector3.UP*.25))
	batch(bark,trunks,material('51362a'))
	var sheet=ShaderMaterial.new()
	sheet.shader=preload('res://Crown.gdshader')
	sheet.set_shader_parameter('foliage',preload('res://nature/trees.webp'))
	for kind in 4:
		var st=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for j in 3:
			var a=j*PI/3
			for uv in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
				st.set_uv(Vector2((kind+.01+.98*uv.x)/4,uv.y))
				st.set_normal(Vector3(cos(a),0,sin(a)).cross(Vector3.UP))
				st.add_vertex(Vector3(cos(a)*(uv.x-.5)*.57,1.-uv.y,sin(a)*(uv.x-.5)*.57))
		var group=[]
		var all=near+far
		for i in range(kind,all.size(),4): group.append(all[i])
		batch(st.commit(),group,sheet)
	var stone=StandardMaterial3D.new()
	stone.albedo_texture=preload('res://nature/rocky_terrain_02Diffuse.webp')
	stone.normal_enabled=true
	stone.normal_texture=preload('res://nature/rocky_terrain_02nor_gl.webp')
	stone.uv1_world_triplanar=true
	stone.uv1_triplanar=true
	stone.albedo_color=Color('897e70')
	var rocks=[]
	for i in 1800:
		var a=_build_randf()*TAU
		var point=Vector3(sin(a),0,cos(a))*_build_randf_range(29,47)
		if absf(shore(point.x,point.z))>1.7 or (absf(point.x)<3 and point.z>0): continue
		point.y=height(point.x,point.z)-.09
		var r=.08+pow(_build_randf(),3)*.69
		rocks.append(Transform3D(Basis(Vector3.UP,a*13).scaled(Vector3(1.3,.7,1)*r),point))
	var rock=SphereMesh.new()
	rock.radial_segments=8
	rock.rings=4
	batch(rock,rocks,stone)
	for i in 5400:
		var a=_build_randf()*TAU
		var p=Vector3(sin(a),0,cos(a))*_build_randf_range(31,49)
		var d=shore(p.x,p.z)
		if absf(p.x)<2.2 or d<-.48 or d>2.2 or (p.x<14 and p.z>38 and p.x>0): continue
		p.y=height(p.x,p.z)
		for j in 4:
			var b=Basis(Vector3.UP,_build_randf()*TAU)*Basis(Vector3.RIGHT,_build_randf()*.54)
			reeds.append(Transform3D(b.scaled(Vector3.ONE*_build_randf_range(.46,1.45)),p+Vector3(_build_randf()*.4,.25,0)))
	var blade=CylinderMesh.new()
	blade.radial_segments=3
	blade.rings=0
	blade.top_radius=0
	blade.bottom_radius=.026
	blade.height=1
	batch(blade,reeds,material('908147'))
## Photoreal tier: the wood, the nature kit in the shallows and all that grows
## and lies under the trees, dressed by maps/photoreal/ScanDress.gd from the
## answers below.
func _forest_scan():
	dress.wood(_tree_spots())
	waterside_kit()
	dress.cover()

## The lodge's outer walls in plan: from, to, and outward. The step before the
## door in the west wall is left clear.
func walls()->Array:
	return [[Vector2(4.5,39.0),Vector2(11.5,39.0),Vector2(0,-1)],[Vector2(4.5,45.0),Vector2(11.5,45.0),Vector2(0,1)],
		[Vector2(11.5,39.0),Vector2(11.5,45.0),Vector2(1,0)],[Vector2(4.5,39.0),Vector2(4.5,40.9),Vector2(-1,0)],[Vector2(4.5,43.1),Vector2(4.5,45.0),Vector2(-1,0)]]

## Metres from the lodge's walls, below zero inside them.
func yard(x:float,z:float)->float:
	var q:=Vector2(absf(x-8.0)-3.5,absf(z-42.0)-3.0)
	return Vector2(maxf(q.x,0.0),maxf(q.y,0.0)).length()+minf(maxf(q.x,q.y),0.0)

## The step before the lodge's door, and `wide` metres to either side of it.
func doorway(x:float,z:float,wide:float)->bool:
	return x<4.5 and absf(z-42.0)<wide
## The pier's boards.
func paved(x:float,_z:float)->bool:
	return absf(x)<2.0
## The ring path round the basin (d ~ 5 m).
func trail(x:float,z:float,d:float)->float:
	var shore_path:=d-5.0+sin(x*.3)*.8
	if not painting or not Head.near(x,z): return shore_path
	var way:float=Head.way_off(x,z)
	# The path by the water runs into the way round at both its ends.
	return way if absf(z)<16.0 or way<absf(shore_path) else shore_path
## The far side as the pier sees it.
func across(_x:float,z:float)->bool:
	return z<20.0
## The stretch by the pier keeps its view of the lake.
func keeps_view(x:float,z:float,d:float)->bool:
	return z>26.0 and absf(x)<17.0 and d<5.0
func near_stance(x:float,z:float)->bool:
	return z>14.0 and absf(x)<24.0
func landmarks()->Array:
	return LANDMARK_ROCKS+[.3,2.0,-1.55,-2.8,1.42,-.45]
## Lodge, doorstep, posts and the pier's first piles, each with its own soil.
func feet()->void:
	_soil.foot(Vector2(8.07,42),Vector2(3.5,3.0),0.0,.0,.6,.8,1.0)
	# The doorstep's own bank of trodden soil.
	_soil.foot(Vector2(4.42,42),Vector2(.1,1.02),0.0,.0,.55,.62,.7)
	for x in [7.0-2.0,7.0,9.0]:
		dress.posts.append(Vector2(x,47))
		_soil.foot(Vector2(x,47),Vector2.ZERO,0.0,.05,.34,.8,.9)
	for x in [-.62,.62]:
		var at:=Vector2(-1.85,39.8)+Vector2(x,0).rotated(-(PI+.24))
		dress.posts.append(at)
		_soil.foot(at,Vector2(.055,.055),0.0,.02,.36,.8,.95)
	for x in [-1.38,1.38]: _soil.foot(Vector2(x,38.3),Vector2.ZERO,0.0,.1,.3,.6,.9)
## One broad stone to step in over at the lodge's door, and two before it.
func set_stones()->Array:
	return [[3.98,42.02,1.0,Color('8a857b'),.66],[3.3,41.5,.6,Color('7d776c'),.76],[2.75,42.35,.66,Color('8b8375'),.76]]
## None come up through the pier's planks, which lie almost on the yard.
func stone_ok(x:float,z:float,size:float)->bool:
	return absf(x)>1.62+size*.6 or z>39.02+size*.6 or z<22.9

## Photoreal tier: the nature kit on the bank, by the "kit" rows in
## maps/photoreal/sanbit_reservoir.json (MapBase.waterside_kit). Real reed and
## cattail clumps stand in the shallows along the waterline, tussocks and
## ferns cover the bank behind them, a few big mossy boulders sit half in the
## water, logs and stumps lie at the forest edge, and solid pines and oaks
## stand in front of the billboard forest, all swaying in the evening breeze.
## The pier, its casting lane, the lodge and the ring path stay clear.

## Where the mossy landmark boulders lie, as angles round the shore; the kit's
## boulders keep clear of them.
const LANDMARK_ROCKS:=[.62,1.15,1.72,2.25,2.85,-.7,-1.25,-1.9,-2.5,-3.05,.95,-2.15]
var _landmarks:=[]

## Reeds and cover in a ring just round the water, the bank's pieces a
## little further out.
func kit_spot(rng:RandomNumberGenerator,band:String,_d_from:float,_d_to:float)->Vector2:
	var a=rng.randf()*TAU
	var r=rng.randf_range(28.0,58.0) if band=='cover' else rng.randf_range(36.0,66.0)
	return Vector2(sin(a)*r,cos(a)*r)
func kit_shore(rng:RandomNumberGenerator,d_from:float,d_to:float)->Vector3:
	return round_shore(rng.randf()*TAU,rng.randf_range(d_from,d_to))
## The pier and its casting lane, and the lodge.
func kit_clear(x:float,z:float,margin:float)->bool:
	return not ((absf(x)<3.8+margin and z>20.0-margin) or (absf(x-4)<10.5+margin and absf(z-42)<5.2+margin))
## The ring path round the reservoir.
func kit_path(x:float,z:float)->bool:
	return absf(trail(x,z,shore(x,z)))<1.6
## Nothing of the kit's cover stands on the way round or on the rock face.
func kit_keep(_piece:String,at:Vector2,_scale:float)->bool:
	return not (Head.on_way(at.x,at.y,1.3) or (Head.near(at.x,at.y) and steepness(at.x,at.y)>1.15))

func kit_rock_ok(at:Vector3,tall:float)->bool:
	if _landmarks.is_empty():
		for a in LANDMARK_ROCKS: _landmarks.append(round_shore(a,.05))
	for mark in _landmarks:
		if Vector2(mark.x-at.x,mark.z-at.z).length()<2.5+tall*.6: return false
	return true

## Where the wood's trees stand, by kind (ScanDress.KINDS), each with a solid
## trunk where the player could reach it.
func _tree_spots()->Array:
	var groups=[[],[],[],[]]
	for i in 5200:
		var x=_build_randf_range(-120,120)
		var z=_build_randf_range(-120,120)
		var d=shore(x,z)
		if d<2.1 or absf(d-5)<2.1 or (absf(x-4)<10 and absf(z-41)<6) or (absf(x)<3.6 and z>20): continue
		var h=_build_randf_range(5.0,13.5)
		var rot=_build_randf()*TAU
		var p=Vector3(x,height(x,z)-.35,z)
		var pick=_build_randf()
		if d>25.0: pick-=.10
		var kind=0
		if pick<.30: kind=0
		elif pick<.56: kind=2
		elif pick<.80: kind=1
		else: kind=3
		# Mixed broadleaves stand inland; the bank keeps pines and firs.
		if d<13.0 and (kind==1 or kind==3): kind=2 if pick<.5 else 0
		# Left out after its rolls, so every other tree stands where it did.
		if Head.on_way(x,z,1.9) or (Head.near(x,z) and steepness(x,z)>1.3) or Head.OLD_PINE.distance_to(Vector2(x,z))<6.5: continue
		groups[kind].append(Transform3D(Basis(Vector3.UP,rot).scaled(Vector3.ONE*h),p))
		if d<36: solid(p+Vector3.UP*2,Vector3(.34,5,.34))
	return groups

## The point at an angle round the lake where shore() reaches `target`.
func round_shore(a:float,target:float)->Vector3:
	var lo=24.0
	var hi=52.0
	for k in 26:
		var mid=(lo+hi)*.5
		if shore(sin(a)*mid,cos(a)*mid)<target: lo=mid
		else: hi=mid
	var r=(lo+hi)*.5
	return Vector3(sin(a)*r,0,cos(a)*r)

## The forest's far reflection needs its leaves: at the shared 640 pixels wide
## it broke into squares, so the photoreal lake mirrors at 1280.
func reflect_lake(cam):
	if not scanned:
		super.reflect_lake(cam)
		return
	var view:Vector2=get_viewport().get_visible_rect().size
	var resolution:=Vector2i(1280,maxi(288,roundi(1280*view.y/view.x)))
	if reflection.size!=resolution: reflection.size=resolution
	mirror.fov=cam.fov
	var point:Vector3=cam.global_position*Vector3(1,-1,1)
	mirror.look_at_from_position(point,point+(-cam.global_basis.z).bounce(Vector3.UP),Vector3.UP)

## Photoreal tier: a clear autumn morning over the reservoir. The place's own
## values are the "air" rows of maps/photoreal/sanbit_reservoir.json, which win
## over the ones given here.
func _atmosphere_scan():
	var env:Environment=weather({
		'horizon':Vector3(.92,.55,.28),'zenith':Vector3(.08,.15,.36),
		'cloud_light':Vector3(.92,.74,.54),'cloud_dark':Vector3(.26,.26,.40),'cover':Vector2(.38,.82),
		'ambient':Color('9fb4cc'),'ambient_energy':.74,'fill':.64,
		'fog':.0036,'fog_color':Color('a9bccb'),'sun_scatter':.20,'fog_sky':.05,
		'sun_angle':Vector3(-26,-62,0),'sun_color':Color('fff0da'),'sun_energy':1.10,
		'deep':Vector3(.028,.08,.085),'shallow':Vector3(.055,.105,.09),
		'reflect_far':Vector3(.66,.70,.72),'reflect_near':Vector3(.38,.43,.45),
		'murk':.9,'clarity':.8,'water_size':240.0,'shore_fade':1.1,'shore_foam':.22,
		'tonemap':Environment.TONE_MAPPER_FILMIC,'exposure':.98,'white':6.0,'bloom':.16,
	})
	# A whole forest casts these shadows: half the map's side draws in a third
	# of the time, and leaf shade is soft anyway.
	_shadow_atlas=4096
	reflection.msaa_3d=Viewport.MSAA_2X
	# The lake has its own mirror; the renderer's half-size screen reflections
	# only laid coarse blocks over it.
	env.ssr_enabled=false
	# A whole wood of leaves: their cuts are spread over these samples
	# (alpha_to_coverage), which keeps the far bank from crawling as one turns.
	# Anything that blends frames wipes out the line in the air, or boils.
	_view_msaa=Viewport.MSAA_4X
	# A wooded valley's water is steeped in leaves: it takes the blue as well as
	# the red, and shows olive over its shallows instead of a pool's turquoise.
	water.material_override.set_shader_parameter('absorb',Vector3(.30,.265,.50))
	water.material_override.set_shader_parameter('lake',4.6)
	# Seen through, not looked at: things below swim with the surface, soften
	# with every metre, and the depth has a colour of its own instead of black.
	water.material_override.set_shader_parameter('refraction',.16)
	water.material_override.set_shader_parameter('silt',1.15)
	# Wooded ridges beyond the basin's own rim, fading into the evening air.
	if view_far>0.0: return
	ridges(Vector3.ZERO,250.0,-PI*.92,PI*.92,84.0,'3a4744',.75,160,3.0)
	ridges(Vector3.ZERO,430.0,-PI*.9,PI*.9,158.0,'48586a',.6,160,9.0)

func build():
	_seed_construction(45678)
	if scanned:
		# A light evening breeze moves the crowns and the reeds on the desktop tier.
		set_wind(Vector2(.72,.68),.4)
	terrain()
	pier()
	lodge()
	forest()
	atmosphere()
	preload("res://assets/SetDressing.gd").new().place(self)
	if scanned:
		# What marks the sunken points from the bank: boughs out of the water.
		var Sunken := preload('res://maps/photoreal/SunkenTree.gd')
		Sunken.lay(self,'broad_b',Vector2(-12,24),Vector2(-18.5,31.5),9.5,.6)
		Sunken.lay(self,'broad_b',Vector2(24,6),Vector2(32.5,9.5),9.0,2.6)
	# Late October in the shallows.
	if scanned: dress.turn(.62)
	life=preload('res://maps/LakeLife.gd').new()
	life.setup(self)

## Fry, darters, frogs, crickets and the rest (maps/LakeLife.gd).
var life
func hear(period:String,weather_id:String,rod_tip:=Vector3.INF)->void:
	life.hear(period,weather_id)
	life.rod_tip=rod_tip
	if skies!=null: skies.want(period,weather_id)
func heard(period:String,weather_id:String)->PackedStringArray:
	return life.heard(period,weather_id)

func atmosphere():
	if scanned:
		_atmosphere_scan()
		return
	var env=Environment.new()
	var world=WorldEnvironment.new()
	world.environment=env
	env.background_mode=Environment.BG_SKY
	env.sky=Sky.new()
	var sky=ShaderMaterial.new()
	sky.shader=preload('res://Clouds.gdshader')
	env.sky.sky_material=sky
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color('c3d2dc')
	env.ambient_light_energy=.5
	env.fog_enabled=true
	env.fog_density=.0042
	env.fog_light_color=Color('97abb4')
	env.fog_sun_scatter=0
	# Fog thickens the distance but leaves the sky its own blue: at 1 it
	# painted the whole sky the fog's grey, the milky veil over everything.
	env.fog_sky_affect=.3
	# A film curve rolls the highlights off like a camera instead of
	# clipping them flat, so the light reads as light, not as paint.
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure=1.18
	env.tonemap_white=6.0
	add_child(world)
	sun.rotation_degrees=Vector3(-32,72,0)
	sun.light_color=Color('ffe3ba')
	sun.light_energy=1.2
	sun.light_angular_distance=.25
	sun.shadow_enabled=true
	sun.directional_shadow_max_distance=48
	add_child(sun)
	var g=PlaneMesh.new()
	g.size=Vector2(110,110)
	var m=ShaderMaterial.new()
	m.shader=load('res://Water.gdshader')
	water=draw_mesh(self,g,Vector3.ZERO,m)

	water.layers=2
	water.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(reflection)
	reflection.size=Vector2i(640,360)
	reflection.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	reflection.add_child(mirror)
	mirror.cull_mask=1
	mirror.current=true
	m.set_shader_parameter('surface',reflection.get_texture())

	_weather_world=world
	_weather_env=env
	_weather_sky=env.sky
	_weather_sky_material=sky
	_weather_water=m
	_weather_water_shader=m.shader

func _sanbit_weather_owns_visuals() -> bool:
	return not _weather_retired and is_instance_valid(_weather_world) and _weather_world.get_parent()==self \
		and _weather_world.environment==_weather_env and _weather_env!=null \
		and _weather_env.sky==_weather_sky and _weather_sky!=null \
		and _weather_sky.sky_material==_weather_sky_material and _weather_sky_material!=null \
		and _weather_env.fog_enabled and _weather_env.fog_sun_scatter==0.0 \
		and is_instance_valid(sun) and sun.get_parent()==self and is_instance_valid(water) \
		and water.material_override==_weather_water and _weather_water!=null \
		and _weather_water.shader==_weather_water_shader and _weather_water_shader!=null

func _weather_capture_origin() -> bool:
	if not _sanbit_weather_owns_visuals() or Fidelity.photoreal():
		return false
	# Read the actual component values, including setter rounding, on accepted
	# retargets only. Never read/write or force default sky/water overrides.
	_weather_sample=[_weather_env.fog_density, _weather_env.fog_light_color, _weather_env.fog_sky_affect,
		_weather_env.ambient_light_color, _weather_env.ambient_light_energy, sun.light_color, sun.light_energy]
	if _weather_clear.is_empty():
		_weather_clear=_weather_sample.duplicate()
	return true

func _weather_write(slot: int, value: Variant) -> void:
	match slot:
		WeatherField.FOG: _weather_env.fog_density=value
		WeatherField.FOG_COLOR: _weather_env.fog_light_color=value
		WeatherField.FOG_SKY_AFFECT: _weather_env.fog_sky_affect=value
		WeatherField.AMBIENT: _weather_env.ambient_light_color=value
		WeatherField.AMBIENT_ENERGY: _weather_env.ambient_light_energy=value
		WeatherField.SUN: sun.light_color=value
		WeatherField.SUN_ENERGY: sun.light_energy=value

func _weather_disarm_play_epoch() -> void:
	_weather_epoch+=1
	_weather_play_epoch=-1

func _weather_forget_curve() -> void:
	_weather_transition=false
	_weather_elapsed=0.0
	_weather_from=[]
	_weather_to=[]

func _weather_restore_clear() -> void:
	_weather_forget_curve()
	if not _weather_clear.is_empty() and _sanbit_weather_owns_visuals():
		for i in _weather_clear.size():
			if _weather_sample[i]!=_weather_clear[i]:
				_weather_write(i,_weather_clear[i])
	_weather_clear=[]
	_weather_sample=[]

func _weather_start_curve(selected: int) -> bool:
	if not _weather_capture_origin():
		return false
	# Retarget from the exact last applied sample, not an old preset or wall clock.
	_weather_from=_weather_sample.duplicate()
	_weather_to=_weather_clear if selected==0 else _WEATHER_LOOKS[selected-1]
	_weather_elapsed=0.0
	_weather_transition=true
	_weather_mode=selected
	_weather_disarm_play_epoch()
	return true

## Ordinary K always blends. The explicitly requested Shift+K is an exact reset.
func cycle_sanbit_weather(reset: bool) -> String:
	if _weather_aquarium or not _sanbit_weather_owns_visuals() \
			or Fidelity.photoreal():
		return ""
	if reset:
		_weather_disarm_play_epoch()
		_weather_return_mode=0
		_weather_mode=0
		_weather_restore_clear()
		return _WEATHER_LABELS[0]
	var selected := (_weather_mode+1)%_WEATHER_LABELS.size()
	if not _weather_start_curve(selected):
		return ""
	_weather_return_mode=0
	return _WEATHER_LABELS[selected]

## A pause keeps the last visible sample and elapsed play time, not a live ticket.
func pause_sanbit_weather() -> void:
	if _weather_play_epoch>=0:
		_weather_disarm_play_epoch()

## Lake asks only when its own play camera/pointer/world have been revalidated.
func sanbit_weather_play_epoch() -> int:
	if _weather_retired or _weather_aquarium:
		return -1
	if _weather_return_mode>0:
		var remembered := _weather_return_mode
		_weather_return_mode=0
		if not _weather_start_curve(remembered):
			_weather_mode=0
	_weather_play_epoch=_weather_epoch
	return _weather_play_epoch

func advance_sanbit_weather(dt: float, epoch: int) -> void:
	if not _weather_transition or _weather_retired or _weather_aquarium or epoch<0 \
			or epoch!=_weather_play_epoch or epoch!=_weather_epoch or not is_finite(dt) or dt<=0.0:
		return
	if not _sanbit_weather_owns_visuals():
		retire_sanbit_weather()
		return
	_weather_elapsed=minf(_WEATHER_SECONDS,_weather_elapsed+dt)
	var done := _weather_elapsed>=_WEATHER_SECONDS-_WEATHER_TIME_EPS
	if done and _weather_mode==0:
		_weather_restore_clear()
		return
	var t := _weather_elapsed/_WEATHER_SECONDS
	var alpha := t*t*(3.0-2.0*t)
	for i in _weather_sample.size():
		var target: Variant = _weather_to[i]
		var value: Variant = target
		if not done:
			match i:
				WeatherField.FOG_COLOR,WeatherField.AMBIENT,WeatherField.SUN:
					var from_color: Color = _weather_from[i]
					var to_color: Color = target
					value=from_color.lerp(to_color,alpha)
				_:
					value=lerpf(float(_weather_from[i]),float(target),alpha)
		if value!=_weather_sample[i]:
			_weather_write(i,value)
			_weather_sample[i]=value
	if done:
		_weather_elapsed=_WEATHER_SECONDS
		_weather_transition=false
		_weather_from=[]
		_weather_to=[]

## Clear before switching the shared World3D to the aquarium camera. On return
## the valid play camera starts a new 3 s curve from actual Clear, not old time.
func set_sanbit_weather_aquarium(active: bool) -> void:
	if _weather_retired or active==_weather_aquarium:
		return
	_weather_disarm_play_epoch()
	_weather_aquarium=active
	if active:
		_weather_return_mode=_weather_mode
		_weather_restore_clear()

## The old map synchronously frees its resources immediately after this call.
## No callback or sampled write can reach the next world's instances.
func retire_sanbit_weather() -> void:
	_weather_disarm_play_epoch()
	_weather_retired=true
	_weather_mode=0
	_weather_return_mode=0
	_weather_forget_curve()
	_weather_clear=[]
	_weather_sample=[]

func cast_blocked(target:Vector3)->bool:
	return absf(target.x)<1.6 and target.z>22.7
func has_shop()->bool:
	return true
## Where the lodge's shut door is reached from: the middle of its face.
const DOOR:=Vector3(4.45,1.75,42.0)
