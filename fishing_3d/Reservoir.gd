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

func shore(x,z):
	return Vector2(x,z).length()-37+noise.get_noise_2d(x,z)*minf(9,absf(x)*.83)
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
	return lerpf(h,.57,1-smoothstep(0,4,maxf(absf(x-4)-8,absf(z-42)-4)))
## The same drawn ground, read from the laid mesh's own heights: thousands of
## plants ask, and working each out afresh took seconds.
func drawn_height(x:float,z:float)->float:
	if _soil!=null and absf(x)<119.0 and absf(z)<119.0: return _soil.level(x,z)
	return super.drawn_height(x,z)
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

## The fine ground round the player (GroundPatch.gd), null off that tier.
var _soil=null

## Photoreal tier: scanned forest floor and stony bank, chosen per vertex by
## ground_color's alpha (1 forest floor, 0 pebbles), with the baked height AO.
func _terrain_scan()->bool:
	var land=scan_ground(240,1.0,'forest_leaves_03','forest_ground_04',.43,.32,.55)
	if land==null: return false
	var soil:ShaderMaterial=land.material_override
	soil.set_shader_parameter('steep',.25)
	soil.set_shader_parameter('sheen',.12)
	var patch=load('res://maps/photoreal/GroundPatch.gd')
	if patch.ready_for('forest_leaves_03','forest_ground_04'):
		# Lower under the lodge's floor and the pier's boards.
		_soil=patch.lay(self,land,1.0,120.0,'forest_leaves_03','forest_ground_04',Vector2(.075,.085),
			[[Rect2(4,38.4,8.4,7.2),.2],[Rect2(-1.8,20,3.6,20),.3]])
	for child in land.get_children():
		if child is StaticBody3D: child.set_meta(&"footstep_surface",&"soil")
	return true

## Photoreal ground tint and main/alt mask: leaf litter under the forest, a
## pebble bank that darkens wet toward the water, and the trodden ring path.
## The web terrain authors its own vertex colours in terrain().
func ground_color(x,z)->Color:
	var d=shore(x,z)
	var n=noise.get_noise_2d(x*2.3+17.0,z*2.3-9.0)
	var wob=noise.get_noise_2d(x*1.1-5.0,z*1.1+23.0)
	var mottle=.86+.16*n
	# Forest floor: leaf litter with mossier patches, darkening up the slope
	# into the shaded wooded rim.
	var forest=Color(.98,.86,.62)*mottle
	var moss=smoothstep(.15,.85,noise.get_noise_2d(x*.7+50.0,z*.7+8.0))
	forest=forest.lerp(Color(.72,.80,.46),moss*.5)
	var up=smoothstep(20.0,34.0,d+wob*3.0)
	forest=forest.lerp(Color(.55,.43,.27)*mottle,up*.95)
	# Under the wood on the far slopes hardly any sun reaches the ground.
	forest=forest.lerp(Color(.21,.20,.11)*mottle,smoothstep(25.0,38.0,d+wob*4.0)*.95)
	# Trodden ring path round the basin (d ~ 5 m).
	var path=1.0-smoothstep(.7,1.9,absf(d-5.0+sin(x*.3)*.8+wob*.7))
	# Litter creeps over its sides in tongues and lies about on it.
	var strewn=noise.get_noise_2d(x*5.3+11.0,z*5.3-47.0)*.75+noise.get_noise_2d(x*11.0-7.0,z*11.0+5.0)*.45
	path=clampf(path*(.86+strewn*.9)-(1.0-path)*maxf(-strewn,0.0)*.8,0.0,1.0)
	var trail=Color(.80,.80,.78)*mottle
	# Pebble bank: dry at the top, damp dark, a saturated wet film at the
	# waterline and a darker bed below it.
	var bank=1.0-smoothstep(1.1,2.7,d+wob*1.0)
	var dry=Color(.84,.80,.72)*mottle
	var damp=1.0-smoothstep(.6,2.2,d)
	var wet=1.0-smoothstep(-.15,.42,d)
	var k=lerpf(1.25,1.18,damp)*lerpf(1.0,.80,wet)
	# Darkens only with depth: one vertex to the metre, a steep bank would
	# carry the bed's colour up out of the water.
	if d<0.0: k*=lerpf(.34,1.0,smoothstep(-5.0,-.4,d))
	var pebble=dry*k
	# The bed: brown silt between the stones, and leaves that have sunk and
	# lie in the hollows, the more the deeper.
	var under=smoothstep(-.4,-1.8,d)
	pebble=pebble.lerp(Color(.62,.54,.40)*mottle*k,under*.75)
	var sunk=under*smoothstep(-.12,.30,noise.get_noise_2d(x*1.9+70.0,z*1.9-31.0)+.10)
	pebble=pebble.lerp(Color(.62,.45,.24)*mottle*k,sunk)
	# Late October: the leaves have only begun to come down, and lie in drifts
	# with bare soil between them.
	var laid=lerpf(.38,1.0,smoothstep(-.32,.30,noise.get_noise_2d(x*3.1-20.0,z*3.1+64.0)+.10*n))
	var tint=forest.lerp(pebble,clampf(bank,0.0,1.0))
	tint=tint.lerp(trail,path*(1.0-clampf(bank,0.0,1.0)))
	return Color(tint.r,tint.g,tint.b,clampf(maxf((1.0-maxf(bank,path))*laid,sunk*.9),0.0,1.0))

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
## Photoreal tier: baked impostor crowns on the same forested rim, mossy
## stones along the waterline and layered reeds that follow the bank from
## the shallows up to the forest edge, leaving the pier and its casting lane
## clear.
func _forest_scan():
	_scan_trees()
	_scan_rocks()
	# The scanned meadow (_scan_cover) stands in for the coded blades.
	if not ResourceLoader.exists('res://assets/photoreal/understory/grass.glb'): _scan_reeds()
	waterside_kit()
	var cover=load('res://maps/photoreal/ScanCover.gd') if ResourceLoader.exists('res://maps/photoreal/ScanCover.gd') else null
	if cover!=null and cover.ready(): _scan_cover(cover)

## Undergrowth from scans: meadow on the bank, ferns, herbs and brush along
## the forest edge thinning into litter under the trees, and stumps, roots,
## fallen branches and mossy boulders where the ground would carry them. The
## pier, its casting lane, the lodge and the trodden path stay clear.
func _scan_cover(cover)->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=20261222
	var stand:=FastNoiseLite.new()
	stand.seed=77
	stand.frequency=.085
	var sets:={'weed_plantain':[],'weed_clover':[],'weed_dandelion':[],'weed_sorrel':[],'weed_nettle':[],'weed_sedge':[],'weed_stems':[],'weed_moss':[],'bank':[],'grass':[],'meadow':[],'fern':[],'shrub':[],'herb':[],'dock':[],'branch':[],'litter':[]}
	var put:=func(list:String,x:float,z:float,s:float,sink:=.03)->void:
		var h:float=drawn_height(x,z)+(_soil.heaped(x,z) if _soil!=null else 0.0)
		var up:=Vector3(drawn_height(x-.5,z)-drawn_height(x+.5,z),1.6,drawn_height(x,z-.5)-drawn_height(x,z+.5)).normalized()
		var b:=Basis(Quaternion(Vector3.UP,up))*Basis(Vector3.UP,rng.randf()*TAU)
		sets[list].append(Transform3D(b.scaled_local(Vector3.ONE*s),Vector3(x,h-sink,z)))
	var step:=.92
	var n:=int(150.0/step)
	for j in n:
		for i in n:
			var x:=(i-n*.5+rng.randf())*step
			var z:=(j-n*.5+rng.randf())*step
			var roll:=rng.randf()
			var size:=rng.randf()
			var d:float=shore(x,z)
			# The waterline: leaves the ripples have carried in, and sedge
			# leaning out over them from the last of the soil.
			if d>-.35 and d<.75 and kit_clear(x,z,.3):
				if rng.randf()<.62: put.call('litter',x,z,rng.randf_range(.45,.85),-.012 if d>0.0 else .0)
				if d>-.1 and stand.get_noise_2d(x*1.3+55.0,z*1.3)>-.08 and rng.randf()<.42:
					for k in rng.randi_range(2,4): put.call('weed_sedge',x+rng.randfn(0.0,.16),z+rng.randfn(0.0,.16),rng.randf_range(1.2,2.1),.02)
				if d>.05 and rng.randf()<.22: put.call('weed_moss',x,z,rng.randf_range(.7,1.5),.0)
			if d<.35 or d>34.0: continue
			if not kit_clear(x,z,.3):
				# The yard round the lodge: no beds of plants, but the same
				# leaves and twigs blow over it as everywhere.
				if absf(x)<2.0 or _lodge_gap(x,z)<.15: continue
				if rng.randf()<.42: put.call('litter',x,z,lerpf(.7,1.15,rng.randf()),.0)
				if rng.randf()<.34 and not (x<4.5 and absf(z-42.0)<1.7): put.call(_weed(rng) if rng.randf()<.35 else ['weed_plantain','weed_clover','weed_dandelion'][rng.randi()%3],x,z,rng.randf_range(.7,1.2),.0)
				if rng.randf()<.16: put.call('branch',x,z,rng.randf_range(.12,.36),-.045)
				if rng.randf()<.10 and _lodge_gap(x,z)>.8 and not (x<4.5 and absf(z-42.0)<2.2): put.call('grass',x,z,rng.randf_range(.35,.7))
				continue
			var trail:float=absf(d-5.0+sin(x*.3)*.8)
			# Feet and wind keep the trail's middle nearly clear; its sides gather.
			if d>.9 and rng.randf()<(.16 if trail<1.0 else (.6 if trail<1.5 else 1.0))-smoothstep(14.0,30.0,d)*.7:
				put.call('litter',x,z,lerpf(.8,1.2,rng.randf()),.0)
				if trail>1.8 and rng.randf()<.45: put.call('litter',x+rng.randf_range(-.5,.5),z+rng.randf_range(-.5,.5),lerpf(.6,1.0,rng.randf()),.0)
			# Twigs shed by the trees over them.
			if d>1.6 and rng.randf()<(.10 if trail<1.4 else .34): put.call('branch',x+rng.randf_range(-.4,.4),z,rng.randf_range(.12,.42),-.045)
			if trail<1.0+size*.5: continue
			var lush:=stand.get_noise_2d(x,z)
			# Low weeds between the grasses, in drifts of their own kind, and
			# moss where the wood keeps the ground damp.
			var kin:=stand.get_noise_2d(x*1.7+300.0,z*1.7)
			if rng.randf()<.30-smoothstep(10.0,24.0,d)*.18:
				put.call('weed_clover' if kin>.18 else ('weed_plantain' if kin>-.08 else ('weed_dandelion' if kin>-.26 else 'weed_sorrel')),x+rng.randf_range(-.3,.3),z,rng.randf_range(.75,1.3),.0)
			if rng.randf()<.07+smoothstep(4.0,14.0,d)*.12: put.call('weed_moss',x+rng.randf_range(-.4,.4),z+rng.randf_range(-.4,.4),rng.randf_range(.6,1.6),.0)
			if d<8.0:
				if roll<.74+lush*.3: put.call('bank',x,z,lerpf(.62,1.12,size))
				elif roll<.80 and d>1.2: put.call('meadow',x,z,lerpf(.6,1.0,size))
				elif roll<.835 and trail<2.6: put.call('dock',x,z,lerpf(.7,1.2,size))
				elif roll<.87: put.call('herb',x,z,lerpf(.6,1.0,size))
				if d>1.3 and rng.randf()<.022+maxf(lush,0.0)*.06: put.call('shrub',x,z,lerpf(.5,.95,size),.08)
			else:
				var shade:=smoothstep(9.0,26.0,d)
				if roll<lerpf(.5,.17,shade)+lush*.35: put.call('grass',x,z,lerpf(.5,1.0,size))
				elif roll<lerpf(.56,.27,shade)+maxf(-lush,0.0)*.5: put.call('fern',x,z,lerpf(.75,1.45,size))
				elif roll<.62: put.call('herb',x,z,lerpf(.6,1.1,size))
				if rng.randf()<lerpf(.05,.016,shade)+maxf(lush,0.0)*.05: put.call('shrub',x,z,lerpf(.65,1.15,size),.08)
				elif rng.randf()<.02: put.call('branch',x,z,lerpf(.7,1.4,size),-.02)
	if _soil!=null: _plant_feet(rng,put)
	cover.spread(self,'grass',sets.bank,17.0,115.0)
	cover.spread(self,'grass',sets.grass,15.0,105.0)
	cover.spread(self,'meadow',sets.meadow,17.0,90.0)
	cover.spread(self,'fern',sets.fern,20.0,85.0)
	cover.spread(self,'herb',sets.herb,13.0,46.0)
	cover.spread(self,'dock',sets.dock,12.0,34.0)
	cover.spread(self,'shrub',sets.shrub,20.0,130.0,true)
	cover.spread(self,'branch',sets.branch,14.0,42.0)
	# Leaves and weeds take their height from the relief ground's own map;
	# without it they would hang in the air, so they are left out.
	if _soil!=null:
		cover.spread(self,'litter',sets.litter,9.0,30.0,true)
		_soil.dress(cover.skin(self,'litter'))
		leaf_shade=cover.skin(self,'litter').next_pass
		_soil.dress(leaf_shade)
		for id:String in sets:
			if id.begins_with('weed'):
				_soil.dress(cover.skin(self,id))
				cover.spread(self,id,sets[id],7.0,26.0 if id!='weed_moss' else 20.0,id!='weed_moss')
		_scatter_stones(rng,stand)
	# Deadwood at the forest edge.
	var wood:={'stump_a':[],'stump_b':[],'roots':[]}
	var ids:=['stump_a','stump_b','roots','stump_b','stump_a']
	for i in 26:
		for t in 40:
			var at:=_shore_point(rng.randf()*TAU,rng.randf_range(7.4,20.0))
			if not kit_clear(at.x,at.z,2.0) or kit_path(at.x,at.z) or not kit_tree_ok(Vector2(at.x,at.z)): continue
			var id:String=ids[i%ids.size()]
			var s:=rng.randf_range(.75,1.2)
			wood[id].append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*s),Vector3(at.x,drawn_height(at.x,at.z)-.12*s,at.z)))
			break
	for id in wood: cover.spread(self,id,wood[id],24.0,120.0,true,.3)
	# Boulders in groups, a big one with smaller ones round its foot, most of
	# them half in the water.
	var stones:={'moss_a':[],'moss_b':[],'grey_a':[],'grey_b':[]}
	var bed:=func(id:String,x:float,z:float,s:float,drop:float)->void:
		var b:=Basis(Vector3.UP,rng.randf()*TAU)*Basis(Vector3.RIGHT,rng.randf_range(-.18,.18))
		# Soil and shade close round it (its scan is about 1.3 times s across).
		if _soil!=null and s>.2: _soil.foot(Vector2(x,z),Vector2.ZERO,0.0,s*.62,.16+s*.22,.7,.8)
		stones[id].append(Transform3D(b.scaled_local(Vector3.ONE*s),Vector3(x,drawn_height(x,z)-drop*s,z)))
	for a in LANDMARK_ROCKS+[.3,2.0,-1.55,-2.8,1.42,-.45]:
		var at:=_shore_point(a,rng.randf_range(-.6,.5))
		if not kit_clear(at.x,at.z,2.2): continue
		var big:=rng.randf_range(.55,1.05)
		bed.call('moss_a' if rng.randf()<.7 else 'grey_a',at.x,at.z,big,.34)
		for k in rng.randi_range(2,5):
			var q:=at+Vector3(rng.randfn(0.0,1.0),0,rng.randfn(0.0,1.0)).normalized()*rng.randf_range(1.1,2.6)
			if not kit_clear(q.x,q.z,1.0): continue
			bed.call(['moss_b','grey_b','moss_b'][k%3],q.x,q.z,rng.randf_range(.28,.7),.22)
	for i in 34:
		var at:=_shore_point(rng.randf()*TAU,rng.randf_range(8.0,26.0))
		if kit_clear(at.x,at.z,2.0) and not kit_path(at.x,at.z): bed.call(['moss_a','moss_b','grey_b'][i%3],at.x,at.z,rng.randf_range(.35,.8),.3)
	for id in stones: cover.spread(self,id,stones[id],30.0,170.0,true,.45)
	# Loose stones washed along the waterline.
	stones={'moss_a':[],'moss_b':[],'grey_a':[],'grey_b':[]}
	for i in 260:
		var at:=_shore_point(rng.randf()*TAU,rng.randf_range(-1.3,3.4))
		if kit_clear(at.x,at.z,.2): bed.call(['grey_b','moss_b','grey_a'][i%3],at.x,at.z,rng.randf_range(.12,.2)+pow(rng.randf(),2.4)*.2,.2)
	for id in stones: cover.spread(self,id,stones[id],9.0,60.0)

## The lodge's outer walls in plan: from, to, and outward. The step before the
## door in the west wall is left clear.
func _lodge_walls()->Array:
	return [[Vector2(4.5,39.0),Vector2(11.5,39.0),Vector2(0,-1)],[Vector2(4.5,45.0),Vector2(11.5,45.0),Vector2(0,1)],
		[Vector2(11.5,39.0),Vector2(11.5,45.0),Vector2(1,0)],[Vector2(4.5,39.0),Vector2(4.5,40.9),Vector2(-1,0)],[Vector2(4.5,43.1),Vector2(4.5,45.0),Vector2(-1,0)]]

## Metres from the lodge's walls, below zero inside them.
func _lodge_gap(x:float,z:float)->float:
	var q:=Vector2(absf(x-8.0)-3.5,absf(z-42.0)-3.0)
	return Vector2(maxf(q.x,0.0),maxf(q.y,0.0)).length()+minf(maxf(q.x,q.y),0.0)

## What stands in the ground here, before anything is laid round it: the soil
## map (GroundPatch.foot) for the lodge, posts and trunks near the paths.
var _posts:=[Vector2(7.0-2.0,47.0),Vector2(7,47),Vector2(9,47)]
func _set_feet()->void:
	_soil.foot(Vector2(8.07,42),Vector2(3.5,3.0),0.0,.0,.6,.8,1.0)
	# The doorstep's own bank of trodden soil.
	_soil.foot(Vector2(4.42,42),Vector2(.1,1.02),0.0,.0,.55,.62,.7)
	for p in _posts: _soil.foot(p,Vector2.ZERO,0.0,.05,.34,.8,.9)
	for x in [-.62,.62]:
		var at:=Vector2(-1.85,39.8)+Vector2(x,0).rotated(-(PI+.24))
		_posts.append(at)
		_soil.foot(at,Vector2(.055,.055),0.0,.02,.36,.8,.95)
	for x in [-1.38,1.38]:
		for z in [38.3]: _soil.foot(Vector2(x,z),Vector2.ZERO,0.0,.1,.3,.6,.9)

## Grass, weeds and blown leaves gather where a foot or a mower does not reach:
## along the walls and round posts, trunks and boulders.
func _plant_feet(rng:RandomNumberGenerator,put:Callable)->void:
	for side in _lodge_walls():
		var along:Vector2=side[1]-side[0]
		for i in int(along.length()*5.0):
			var p:Vector2=side[0]+along*rng.randf()+side[2]*(.36+absf(rng.randfn(0.0,.18)))
			var pick:=rng.randf()
			if shore(p.x,p.y)<1.2 or (p.x<4.5 and absf(p.y-42.0)<1.6): continue
			put.call('grass' if pick<.30 else ('meadow' if pick<.38 else _weed(rng)),p.x,p.y,rng.randf_range(.4,.85) if pick<.38 else rng.randf_range(.75,1.25))
			if rng.randf()<.55:
				var m:Vector2=p+side[2]*rng.randf_range(-.16,.1)
				put.call('weed_moss',m.x,m.y,rng.randf_range(.5,1.1),.0)
		for i in int(along.length()*1.6):
			var p:Vector2=side[0]+along*rng.randf()+side[2]*rng.randf_range(.3,.75)
			put.call('litter',p.x,p.y,rng.randf_range(.45,.8),.0)
	for p in _posts:
		for i in 4:
			var q:Vector2=p+Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(.1,.3)
			put.call('grass' if i<1 else _weed(rng),q.x,q.y,rng.randf_range(.6,1.0))
	for t in _trunks:
		if rng.randf()<.25: continue
		for i in rng.randi_range(2,4):
			var q:Vector2=t+Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(.24,.55)
			put.call(['grass','fern',_weed(rng),'weed_moss'][rng.randi()%4],q.x,q.y,rng.randf_range(.45,.95))
		put.call('litter',t.x+rng.randf_range(-.3,.3),t.y+rng.randf_range(-.3,.3),rng.randf_range(.6,.9),.0)

## The shade under the fallen leaves; WeatherLook turns it with the sun.
var leaf_shade:ShaderMaterial

## The weeds that come up against a wall or a post.
func _weed(rng:RandomNumberGenerator)->String:
	return ['weed_plantain','weed_nettle','weed_sorrel','weed_dandelion','weed_sedge','weed_stems','weed_clover','weed_nettle'][rng.randi()%8]

## Trunks near enough to walk up to, in plan.
var _trunks:Array[Vector2]=[]

## Loose stones, each its own: thick along the waterline, where the lake has
## washed the soil out from between them, thinning up the bank, with small
## ones trodden into the path.
func _scatter_stones(rng:RandomNumberGenerator,stand:FastNoiseLite)->void:
	var laid:Dictionary=keep('stones',func()->Dictionary:
		var rows:Array=_soil.bed_stones(_stone_spots(rng,stand),rng)
		return {'rows':rows,'rng':rng.state})
	rng.state=laid.rng # Whatever is placed next goes on from there.
	_soil.stones(self,laid.rows)

func _stone_spots(rng:RandomNumberGenerator,stand:FastNoiseLite)->Array:
	var rocks:=[Color('86827a'),Color('736f69'),Color('958c7c'),Color('645e55'),Color('857460'),Color('a39a88'),Color('524e49'),Color('8a765f'),Color('6f665c'),Color('b0a896')]
	var spots:=[]
	for j in range(-56,56):
		for i in range(-56,56):
			var d0:float=shore(i+.5,j+.5)
			if d0<-4.5 or d0>13.0: continue
			var patchy:=clampf(1.0+stand.get_noise_2d(i*3.1+40.0,j*3.1)*2.2,.35,1.9)
			# Only as many tries as the likeliest spot in this square needs.
			var most:=1.0 if d0<3.9 else (.11 if d0<8.9 else .013)
			for k in int(ceilf(130.0*patchy*most)):
				var x:=i+rng.randf()
				var z:=j+rng.randf()
				var d:=d0 if d0>8.0 or d0<-3.0 else float(shore(x,z))
				var trail:=absf(d-5.0+sin(x*.3)*.8)
				var bank:=smoothstep(-3.6,-.4,d)*(1.0-smoothstep(.9,2.3,d))
				var chance:=maxf(maxf(bank,.10*(1.0-smoothstep(.9,1.6,trail))),.012)
				if rng.randf()*most>chance or _lodge_gap(x,z)<.12: continue
				var size:=minf(.036*pow(maxf(rng.randf(),.002),-.5),lerpf(.12,.32,bank))
				spots.append([x,z,size,rocks[rng.randi()%rocks.size()].darkened(rng.randf()*.25),rng.randf_range(.08,.4)+.14*smoothstep(1.0,2.0,d)])
	# The lodge's footing: fieldstones set shoulder to shoulder under the
	# walls, chinked with small ones, and one broad stone to step in over.
	for side in _lodge_walls():
		var along:Vector2=side[1]-side[0]
		var n:=int(along.length()/.235)
		for i in n:
			var p:Vector2=side[0]+along*((i+rng.randf_range(.3,.7))/n)+side[2]*rng.randf_range(-.02,.07)
			spots.append([p.x,p.y,rng.randf_range(.27,.44),rocks[rng.randi()%rocks.size()].darkened(rng.randf()*.2),rng.randf_range(.30,.5)])
			for k in 3:
				var q:Vector2=side[0]+along*rng.randf()+side[2]*(.12+absf(rng.randfn(0.0,.16)))
				spots.append([q.x,q.y,rng.randf_range(.05,.15),rocks[rng.randi()%rocks.size()].darkened(rng.randf()*.25),rng.randf_range(.2,.5)])
	spots.append([3.98,42.02,1.0,Color('8a857b'),.66])
	spots.append([3.3,41.5,.6,Color('7d776c'),.76])
	spots.append([2.75,42.35,.66,Color('8b8375'),.76])
	# None come up through the pier's planks, which lie almost on the yard.
	return spots.filter(func(s:Array)->bool: return absf(s[0])>1.62+s[2]*.6 or s[1]>39.02+s[2]*.6 or s[1]<22.9)

## Photoreal tier: the nature kit on the bank, by the "kit" rows in
## maps/photoreal/sanbit_reservoir.json (MapBase.waterside_kit). Real reed and
## cattail clumps stand in the shallows along the waterline, tussocks and
## ferns cover the bank behind them, a few big mossy boulders sit half in the
## water, logs and stumps lie at the forest edge, and solid pines and oaks
## stand in front of the billboard forest, all swaying in the evening breeze.
## The pier, its casting lane, the lodge and the ring path stay clear.

## Where _scan_rocks sets its mossy landmark boulders, as angles round the
## shore; the kit's boulders keep clear of them.
const LANDMARK_ROCKS:=[.62,1.15,1.72,2.25,2.85,-.7,-1.25,-1.9,-2.5,-3.05,.95,-2.15]
var _landmarks:=[]

## Reeds and cover in a ring just round the water, the bank's pieces a
## little further out.
func kit_spot(rng:RandomNumberGenerator,band:String,_d_from:float,_d_to:float)->Vector2:
	var a=rng.randf()*TAU
	var r=rng.randf_range(28.0,58.0) if band=='cover' else rng.randf_range(36.0,66.0)
	return Vector2(sin(a)*r,cos(a)*r)
func kit_shore(rng:RandomNumberGenerator,d_from:float,d_to:float)->Vector3:
	return _shore_point(rng.randf()*TAU,rng.randf_range(d_from,d_to))
## The pier and its casting lane, and the lodge.
func kit_clear(x:float,z:float,margin:float)->bool:
	return not ((absf(x)<3.8+margin and z>20.0-margin) or (absf(x-4)<10.5+margin and absf(z-42)<5.2+margin))
## The ring path round the reservoir.
func kit_path(x:float,z:float)->bool:
	return absf(shore(x,z)-5.0+sin(x*.3)*.8)<1.6
func kit_rock_ok(at:Vector3,tall:float)->bool:
	if _landmarks.is_empty():
		for a in LANDMARK_ROCKS: _landmarks.append(_shore_point(a,.05))
	for mark in _landmarks:
		if Vector2(mark.x-at.x,mark.z-at.z).length()<2.5+tall*.6: return false
	return true

func _scan_trees():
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
		groups[kind].append(Transform3D(Basis(Vector3.UP,rot).scaled(Vector3.ONE*h),p))
		if d<36: solid(p+Vector3.UP*2,Vector3(.34,5,.34))
	var real_trees=load('res://maps/photoreal/ScanTrees.gd') if ResourceLoader.exists('res://maps/photoreal/ScanTrees.gd') else null
	if real_trees!=null and real_trees.ready():
		_plant_scans(real_trees,groups)
		return
	if ResourceLoader.exists('res://maps/photoreal/BankTrunks.gd'):
		load('res://maps/photoreal/BankTrunks.gd').plant(self, groups)
	var tints=[Vector3(.72,.84,.80),Vector3(.80,.86,.74),Vector3(.66,.80,.78),Vector3(.80,.86,.72)]
	for k in 4:
		if not groups[k].is_empty(): crowns(groups[k],tints[k],[k],'51362a')
	# A denser belt along the basin rim and straight along its edge so the
	# terrain's boundary ridge reads as wooded mountain rather than bare ground.
	var rim=[[],[],[],[]]
	for i in 1500:
		var x=_build_randf_range(-120,120)
		var z=_build_randf_range(-120,120)
		if maxf(absf(x),absf(z))<106.0: continue
		var h=_build_randf_range(6.0,14.0)
		var pick=_build_randf()
		var kind=0 if pick<.34 else (2 if pick<.64 else (1 if pick<.84 else 3))
		rim[kind].append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3.ONE*h),Vector3(x,height(x,z)-.35,z)))
	for side in 4:
		for k in 180:
			if _build_randf()<.06: continue
			var t=-120.0+k*1.34+_build_randf_range(-.6,.6)
			var x=t
			var z=-119.6
			if side==1: z=119.6
			elif side==2: x=-119.6; z=t
			elif side==3: x=119.6; z=t
			var pick2=_build_randf()
			var kind2=0 if pick2<.40 else (2 if pick2<.76 else (1 if pick2<.92 else 3))
			var h2=_build_randf_range(7.0,14.0)
			rim[kind2].append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3.ONE*h2),Vector3(x,height(x,z)-.35,z)))
	for k in 4:
		if not rim[k].is_empty(): crowns(rim[k],tints[k],[k],'51362a')

## Photoscanned pines, firs and broadleaves on the trees' own places, so the
## trunks still stand where the player bumps into them, and the wooded hills
## beyond the basin.
func _plant_scans(trees,groups:Array)->void:
	var poses={'pine_a':[],'pine_b':[],'fir_a':[],'fir_b':[],'broad_a':[],'broad_b':[]}
	var ids=[['pine_a','pine_b'],['broad_a','broad_a'],['fir_a','fir_b'],['broad_b','broad_a']]
	var stand:=FastNoiseLite.new()
	stand.seed=404
	stand.frequency=.05
	for k in 4:
		for i in groups[k].size():
			var t:Transform3D=groups[k][i]
			var h:float=t.basis.y.length()
			var own:=fposmod(sin(t.origin.x*12.9898+t.origin.z*78.233)*43758.5453,1.0)
			var id:String=ids[k][int(own*2.0)]
			# Stands of tall old trees, middling wood and gaps grown up in
			# saplings, so the far shore is a skyline and not a hedge.
			var age:=stand.get_noise_2d(t.origin.x,t.origin.z)+(own-.5)*.5
			var grown:=lerpf(.58,1.62,smoothstep(-.42,.5,age))
			# Here and there an old one stands clear over all the rest.
			if fposmod(own*31.7,1.0)>.93 and not id.begins_with('broad'): grown*=1.32
			if age<-.24: grown=lerpf(.2,.42,fposmod(own*5.77,1.0))
			# The bank's own birch and maple, among its pines.
			if k!=1 and k!=3 and stand.get_noise_2d(t.origin.x*2.2+90.0,t.origin.z*2.2)>-.02: id='broad_a' if own<.7 else 'broad_b'
			# No pine hangs its needles in the face of whoever walks the path.
			if id.begins_with('pine') and shore(t.origin.x,t.origin.z)<9.5: id='broad_a'
			var leafy:=id.begins_with('broad')
			var tall:float=(h*(.82 if leafy else 1.2)+(1.0 if leafy else 1.6))*grown
			# The front rank is young: the slope behind shows over it.
			if t.origin.z<20.0: tall*=lerpf(.62,1.0,smoothstep(9.0,26.0,shore(t.origin.x,t.origin.z)))
			# The low forked scan is an old tree already at seven metres.
			if id=='broad_b': tall=minf(tall,6.8)
			var wide:=lerpf(.9,1.18,fposmod(own*7.31,1.0))
			poses[id].append(Transform3D(Basis(t.basis.get_rotation_quaternion()).scaled(Vector3(wide,1,wide)*tall),t.origin+Vector3.UP*.22))
	# Young growth along the water: broadleaf bushes and small firs in clumps,
	# with open bank between them.
	var young:=RandomNumberGenerator.new()
	young.seed=7719
	for i in 2600:
		var x:=young.randf_range(-62,62)
		var z:=young.randf_range(-62,62)
		var d:float=shore(x,z)
		var roll:=young.randf()
		var spun:=young.randf()*TAU
		var pick:=young.randf()
		if d<1.3 or d>13.0 or kit_path(x,z) or not kit_clear(x,z,3.0): continue
		# The stretch by the pier keeps its view of the lake.
		if z>26.0 and absf(x)<17.0 and d<5.0: continue
		# Close along the inner side of the path, thinner toward the water.
		var beside:=d>6.8 and d<9.6
		if stand.get_noise_2d(x*2.6-40.0,z*2.6)<(-.16 if beside else .06+(.16 if d<3.5 else 0.0)): continue
		var tall:=lerpf(.9,3.1,roll*roll)*(1.0 if d>3.5 else .7)
		var id:='broad_a' if pick<.62 or beside else ('broad_b' if pick<.72 or d<7.0 else ('fir_b' if pick<.88 else 'pine_b'))
		var broad:=lerpf(1.15,1.9,fposmod(pick*7.0,1.0)) if id.begins_with('broad') else 1.1
		poses[id].append(Transform3D(Basis(Vector3.UP,spun).scaled(Vector3(broad,1,broad)*tall),Vector3(x,height(x,z)-.05,z)))
	# Round the far water bushes lean out over it, so the bank is leaves down
	# to the waterline, with gaps to stand and cast from.
	for i in 5200:
		var x:=young.randf_range(-62,62)
		var z:=young.randf_range(-62,62)
		var d:float=shore(x,z)
		var roll:=young.randf()
		var spun:=young.randf()*TAU
		var pick:=young.randf()
		if (z>14.0 and absf(x)<24.0) or not kit_clear(x,z,4.0): continue
		var wet:=d>.25 and d<2.6
		if not wet and (d<6.9 or d>13.0): continue
		if stand.get_noise_2d(x*2.1+200.0,z*2.1)<(-.24 if wet else -.36): continue
		if young.randf()>(.85 if wet else .55): continue
		var tall:=lerpf(1.1,2.7,roll) if wet else lerpf(1.3,4.2,roll*roll)
		var id:='broad_a' if pick<.8 else ('broad_b' if pick<.92 or wet else 'fir_b')
		var broad:=lerpf(1.3,2.0,fposmod(pick*7.0,1.0)) if id!='fir_b' else 1.1
		# Toward the light over the water.
		var out:=Vector3(-x,0,-z).normalized()
		var lean:=Basis(out.cross(Vector3.UP).normalized(),-.28 if wet else -.06)
		poses[id].append(Transform3D(lean*Basis(Vector3.UP,spun).scaled(Vector3(broad,1,broad)*tall),Vector3(x,height(x,z)-.12,z)))
	# Saplings and brush all up the far slope, over what was bare ground.
	for i in 5200:
		var x:=young.randf_range(-95,95)
		var z:=young.randf_range(-105,12)
		var roll:=young.randf()
		var spun:=young.randf()*TAU
		var pick:=young.randf()
		var d:float=shore(x,z)
		if d<11.0 or d>46.0 or roll>.30: continue
		var id:='broad_a' if pick<.66 else ('broad_b' if pick<.80 else 'fir_b')
		var wide:=lerpf(1.2,1.9,fposmod(pick*9.0,1.0)) if id!='fir_b' else 1.15
		poses[id].append(Transform3D(Basis(Vector3.UP,spun).scaled(Vector3(wide,1,wide)*lerpf(1.6,4.6,roll*3.3)),Vector3(x,height(x,z)-.15,z)))
	if _soil!=null:
		for id in poses:
			for t:Transform3D in poses[id]:
				var d:float=shore(t.origin.x,t.origin.z)
				if d>22.0: continue
				var at:=Vector2(t.origin.x,t.origin.z)
				var girth:=clampf(t.basis.y.length()*.017,.08,.3)
				_soil.foot(at,Vector2.ZERO,0.0,girth,.3+girth*1.6,.75,.95)
				if d<14.0: _trunks.append(at)
		_set_feet()
	trees.plant(self,poses,{'broad_a':.60,'broad_b':.55,'fir_b':.30})
	var hills=load('res://maps/photoreal/ScanHills.gd')
	if hills.ready('sanbit_hills'): hills.build(self,'sanbit_hills',120.0,0.0,640.0)

func _scan_rocks():
	# Scanned boulders and stones stand in for these (_scan_cover).
	if ResourceLoader.exists('res://assets/photoreal/understory/rock_moss_set_01.glb'): return
	var shapes=[]
	for k in 3: shapes.append(RockKitScan.rock(900+k,.24,.16,3,true))
	var groups=[[],[],[]]
	for i in 560:
		var a=_build_randf()*TAU
		var r=_build_randf_range(33.0,45.5)
		var x=sin(a)*r
		var z=cos(a)*r
		var d=shore(x,z)
		if d<-1.2 or d>3.4: continue
		if (absf(x)<3.6 and z>20) or (absf(x-4)<10 and absf(z-41)<6): continue
		var s=.06+pow(_build_randf(),2.2)*.8
		var p=Vector3(x,height(x,z)+s*.26,z)
		groups[i%3].append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3(s*1.35,s*.62,s)),p))
	var m=stone(Color('8a8378'))
	for k in 3:
		if not groups[k].is_empty(): batch(shapes[k],seated(groups[k],.16),m)
	# A few mossy boulders sitting on the bank as landmarks.
	var models=['rock_moss_set_01','rock_moss_set_02','boulder_01']
	for a in LANDMARK_ROCKS:
		var at=_shore_point(a,_build_randf_range(-.25,.35))
		if (at.z>20 and absf(at.x)<5) or (absf(at.x-4)<11 and absf(at.z-42)<6): continue
		scenery(models[(int(absf(a)*10.0))%3],Vector3(at.x,height(at.x,at.z),at.z),_build_randf_range(1.1,2.4),_build_randf()*TAU,85)

func _shore_point(a:float,target:float)->Vector3:
	var lo=24.0
	var hi=52.0
	for k in 26:
		var mid=(lo+hi)*.5
		if shore(sin(a)*mid,cos(a)*mid)<target: lo=mid
		else: hi=mid
	var r=(lo+hi)*.5
	return Vector3(sin(a)*r,0,cos(a)*r)

func _blade(p:Vector3,rot:float,lean:float,s:float)->Transform3D:
	return Transform3D((Basis(Vector3.UP,rot)*Basis(Vector3.RIGHT,lean)).scaled(Vector3.ONE*s),p+Vector3(0,.5*s,0))

func _tuft(list:Array,x:float,z:float,s:float,count:int,spread:=.28)->void:
	var rot=_build_randf()*TAU
	var lean=_build_randf()*.4
	for j in count:
		var px=x+_build_randf_range(-spread,spread)
		var pz=z+_build_randf_range(-spread,spread)
		var p=Vector3(px,height(px,pz)-.12,pz)
		list.append(_blade(p,rot+_build_randf_range(-.9,.9),lean+_build_randf()*.35,s*_build_randf_range(.72,1.15)))

func _scan_reeds():
	var lush=[]
	var gold=[]
	var sedge=[]
	var grass=[]
	for i in 8200:
		var a=_build_randf()*TAU
		var r=_build_randf_range(31.5,44.5)
		var x=sin(a)*r
		var z=cos(a)*r
		var d=shore(x,z)
		if d<-1.8 or d>6.2: continue
		if (absf(x)<3.8 and z>20) or (absf(x-4)<10.5 and absf(z-42)<5.2): continue
		if d<-0.35:
			if _build_randf()>.22: continue
			_tuft(lush,x,z,_build_randf_range(.65,1.25),2+int(_build_randf()*2.0))
		elif d<1.15:
			if _build_randf()<.45: _tuft(gold,x,z,_build_randf_range(.6,1.3),3)
			else: _tuft(lush,x,z,_build_randf_range(.7,1.55),3+int(_build_randf()*2.0))
		elif d<2.4:
			if _build_randf()<.5: _tuft(sedge,x,z,_build_randf_range(.35,.75),3)
			else: _tuft(grass,x,z,_build_randf_range(.22,.5),3)
		else:
			if absf(d-5.0+sin(x*.3)*.8)<1.25: continue
			if _build_randf()<.4: continue
			_tuft(grass,x,z,_build_randf_range(.18,.42),2+int(_build_randf()*2.0),.35)
	for item in [[lush,'3e4a26','6c6d44',.012,1.25,150.0,true],[gold,'665f36','978a5c',.011,1.05,150.0,true],
			[sedge,'48522c','79804c',.011,1.4,95.0,false],[grass,'3c4a2a','667040',.010,1.6,70.0,false]]:
		if item[0].is_empty(): continue
		var node=reeds(item[0],item[1],item[2],item[3],item[4])
		node.visibility_range_end=item[5]
		if not item[6]: node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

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
	# Leaves are cut out per pixel, which SMAA smooths; two samples serve the rest.
	_view_msaa=Viewport.MSAA_2X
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
	if scanned: _turn_waterside()
	life=preload('res://maps/LakeLife.gd').new()
	life.setup(self)
	if scanned and env_node()!=null:
		skies=preload('res://maps/photoreal/WeatherLook.gd').new()
		skies.setup(self,env_node().environment)

## Late October in the shallows: reeds, sedge and lily pads going to straw.
func _turn_waterside()->void:
	for node:GeometryInstance3D in find_children('*','GeometryInstance3D',true,false):
		var mesh:Mesh=node.multimesh.mesh if node is MultiMeshInstance3D and node.multimesh!=null else (node.mesh if node is MeshInstance3D else null)
		if mesh==null or mesh.get_surface_count()==0: continue
		var worn:Material=node.material_override
		if worn==null: worn=node.get_active_material(0) if node is MeshInstance3D else mesh.surface_get_material(0)
		if worn is ShaderMaterial and worn.shader!=null and worn.shader.resource_path==FOLIAGE: node.set_instance_shader_parameter('season',.62)

## Fry, darters, frogs, crickets and the rest (maps/LakeLife.gd).
var life
## One weather for sky, light, wind, water, ground and rain (photoreal tier).
var skies
func env_node()->WorldEnvironment:
	for c in get_children():
		if c is WorldEnvironment: return c
	return null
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
