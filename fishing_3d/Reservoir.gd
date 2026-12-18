extends 'res://maps/MapBase.gd'
## 산빛 저수지: the original map. Its terrain, pier, lodge and forest are unchanged.

# Sanbit-only looks. Clear is the actual material/environment state captured
# before the first nonclear write, not a fourth set of duplicated defaults.
const SANBIT_WEATHER_VERSION := "sanbit-uniforms-v1"
const _WEATHER_LABELS := ["맑음", "노을", "아침 안개"]
const _WEATHER_SKY_PARAMS := [&"horizon", &"zenith", &"cloud_light", &"cloud_dark", &"cover"]
const _WEATHER_WATER_PARAMS := [&"deep", &"shallow", &"reflect_far", &"reflect_near"]
const _WEATHER_LOOKS := [
	{
		"sky": [Vector3(.90,.65,.42), Vector3(.27,.42,.56),
			Vector3(.95,.79,.61), Vector3(.47,.45,.43), Vector2(.31,.73)],
		"water": [Vector3(.063,.126,.128), Vector3(.053,.113,.116),
			Vector3(.92,.90,.82), Vector3(.91,.90,.85)],
		"fog": .0073, "fog_color": Color("b39b84"),
		"ambient": Color("d6c8bb"), "ambient_energy": .69,
		"sun": Color("ffbd7c"), "sun_energy": .94
	},
	{
		"sky": [Vector3(.65,.73,.77), Vector3(.44,.55,.64),
			Vector3(.79,.82,.83), Vector3(.58,.66,.70), Vector2(.21,.63)],
		"water": [Vector3(.070,.142,.153), Vector3(.058,.132,.149),
			Vector3(.84,.90,.95), Vector3(.86,.92,.96)],
		"fog": .019, "fog_color": Color("b8c9ce"),
		"ambient": Color("d7e3e6"), "ambient_energy": .71,
		"sun": Color("f0f3f1"), "sun_energy": .62
	}
]
var _weather_mode := 0
var _weather_applied := 0
var _weather_aquarium := false
var _weather_clear: Dictionary = {}
var _weather_env: Environment
var _weather_sky: ShaderMaterial
var _weather_water: ShaderMaterial

func shore(x,z):
	return Vector2(x,z).length()-37+noise.get_noise_2d(x,z)*minf(9,absf(x)*.83)
func height(x,z):
	var d = shore(x,z)
	var h = minf(d*.24,1.25)+maxf(0,d-8)*(.13+.15*noise.get_noise_2d(x*.43,z*.43))+maxf(0,d-29)*(.21+.18*sin(x*.06)+noise.get_noise_2d(x*.32,z*.32)*.33)
	h += smoothstep(4,21,d)*noise.get_noise_2d(x*2,z*2)*1.8
	return lerpf(h,.57,1-smoothstep(0,4,maxf(absf(x-4)-8,absf(z-42)-4)))
func terrain():
	noise.seed = 1287
	noise.frequency = .061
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
func pier():
	solid(Vector3(0,.33,31),Vector3(3,.49,16),&"wood")
	for j in range(64):
		var z = 38.87-j*.25
		box(Vector3(0,.49,z),Vector3(3,.17,.238),_build_pick(['855841','704d3b','80543b','936447']))
	for side in [-1,1]:
		box(Vector3(side*1.27,.29,31),Vector3(.16,.25,16),'432e27')
		for j in range(6):
			var p = Vector3(side*1.38,.52,23.3+3*j)
			var pole=CylinderMesh.new()
			pole.height=1.76
			pole.top_radius=.081
			pole.bottom_radius=.102
			pole.radial_segments=12
			pole.rings=1
			draw_mesh(self,pole,p,material('51362a'))
			solid(p,Vector3(.18,1.76,.18))
			for dy in [.6,.79]:
				var band=CylinderMesh.new()
				band.height=.048
				band.top_radius=.091
				band.bottom_radius=.091
				band.radial_segments=12
				draw_mesh(self,band,p+Vector3.UP*dy,material('373632'))
			if j<5:
				solid(p+Vector3(0,.63,1.5),Vector3(.075,.11,3))
				var rope=ImmediateMesh.new()
				rope.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
				for k in 14:
					for n in 5:
						for pt in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
							var t=(k+pt.x)/14.
							var angle=(n+pt.y)*TAU/5.
							rope.surface_set_normal(Vector3(cos(angle),sin(angle),0))
							rope.surface_add_vertex(Vector3(.018*cos(angle),.69-.27*sin(t*PI)+.018*sin(angle),3*t))
				rope.surface_end()
				draw_mesh(self,rope,p,material('6b5034'))
func lodge():
	box(Vector3(8,.56,42),Vector3(7,.18,6),'634838',true,&"wood")
	for side in [-1,1]:
		box(Vector3(8,2,42+side*2.94),Vector3(7,2.9,.15),'855139',true)
		box(Vector3(4.6,2,42+side*1.99),Vector3(.2,2.9,1.98),'72422a',true)
		box(Vector3(8+side*1.97,4.13,42),Vector3(4.46,.19,7.4),'2a383c').rotation.z = -side*.42
		for j in range(3):
			var p = Vector3(5.9+j*2.09,2.16,42+side*3.04)
			box(p,Vector3(1.42,1.31,.04),'ffcf80')
			for k in [-1,0,1]:
				box(p+Vector3(.72*k,0,side*.04),Vector3(.075,1.4,.08),'352b28')
				box(p+Vector3(0,k*.65,side*.04),Vector3(1.51,.075,.08),'352b28')
	box(Vector3(11.4,2,42),Vector3(.2,2.9,6),'6b4836',true)
	box(Vector3(8,3.53,42),Vector3(7,.23,6),'49352d',true)
	for j in range(9): box(Vector3(8,3.69+j*.16,42),Vector3(6.8-j*.75,.17,6),'72422a')
	box(Vector3(9.6,1.03,42),Vector3(1.5,.85,3.2),'614535',true)
	box(Vector3(9.6,1.98,42),Vector3(1.36,1.04,3.1),'326773')
	box(Vector3(9.6,2.54,42),Vector3(1.5,.08,3.25),'ffcf80')
	var bulb = OmniLight3D.new()
	bulb.position = Vector3(7,2.9,42)
	bulb.light_color = Color('ffbd75')
	bulb.omni_range = 6
	add_child(bulb)
func forest():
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
				st.set_normal(Vector3.UP)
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
func _ready():
	_seed_construction(45678)
	terrain()
	pier()
	lodge()
	forest()
	atmosphere()
	preload("res://assets/SetDressing.gd").new().place(self)

func atmosphere():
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
	env.ambient_light_energy=.73
	env.fog_enabled=true
	env.fog_density=.0056
	env.fog_light_color=Color('97abb4')
	env.fog_sun_scatter=0
	add_child(world)
	sun.rotation_degrees=Vector3(-32,72,0)
	sun.light_color=Color('ffe3ba')
	sun.light_energy=1.04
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
	_weather_env=env
	_weather_sky=sky
	_weather_water=m

## One accepted key press applies one look. No per-frame shader writes/tween.
func cycle_sanbit_weather(reset: bool) -> String:
	var selected := 0 if reset else (_weather_mode + 1) % _WEATHER_LABELS.size()
	if _weather_aquarium or not _present_sanbit_weather(selected):
		return ""
	_weather_mode=selected
	return _WEATHER_LABELS[selected]

## The aquarium shares the lake's World3D. Restore its ordinary lighting
## before the tank camera is made current, without changing the selected look.
func set_sanbit_weather_aquarium(active: bool) -> void:
	if _present_sanbit_weather(0 if active else _weather_mode):
		_weather_aquarium=active

func _weather_read_raw(mat: ShaderMaterial, names: Array) -> Array:
	var values: Array = []
	for uniform: StringName in names:
		values.append(mat.get_shader_parameter(uniform))
	return values

func _present_sanbit_weather(selected: int) -> bool:
	if selected==_weather_applied:
		return true
	if _weather_env==null or _weather_sky==null or _weather_water==null:
		return false
	if _weather_applied==0:
		_weather_clear={
			"sky": _weather_read_raw(_weather_sky,_WEATHER_SKY_PARAMS),
			"water": _weather_read_raw(_weather_water,_WEATHER_WATER_PARAMS),
			"fog": _weather_env.fog_density, "fog_color": _weather_env.fog_light_color,
			"ambient": _weather_env.ambient_light_color, "ambient_energy": _weather_env.ambient_light_energy,
			"sun": sun.light_color, "sun_energy": sun.light_energy
		}
	var look: Dictionary = _weather_clear if selected==0 else _WEATHER_LOOKS[selected-1]
	# The original ShaderMaterials never leave their owners. Passing an actual
	# null here removes our override and restores that stock shader's default.
	for i in _WEATHER_SKY_PARAMS.size():
		_weather_sky.set_shader_parameter(_WEATHER_SKY_PARAMS[i],look.sky[i])
	for i in _WEATHER_WATER_PARAMS.size():
		_weather_water.set_shader_parameter(_WEATHER_WATER_PARAMS[i],look.water[i])
	_weather_env.fog_density=look.fog
	_weather_env.fog_light_color=look.fog_color
	_weather_env.ambient_light_color=look.ambient
	_weather_env.ambient_light_energy=look.ambient_energy
	sun.light_color=look.sun
	sun.light_energy=look.sun_energy
	_weather_applied=selected
	if selected==0:
		_weather_clear.clear()
	return true

func cast_blocked(target:Vector3)->bool:
	return absf(target.x)<1.6 and target.z>22.7
func has_shop()->bool:
	return true
func indoor(at:Vector3)->bool:
	return abs(at.x-8)<3.5 and abs(at.z-42)<3
