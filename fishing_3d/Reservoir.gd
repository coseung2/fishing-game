extends Node3D
const Waters=preload('res://Waters.gd')
var site=0
var noise = FastNoiseLite.new()
var mats = {}
var trees = []
var reed_mat=ShaderMaterial.new()
var sun = DirectionalLight3D.new()
var water
func material(hex):
	if not mats.has(hex):
		var m = StandardMaterial3D.new()
		m.albedo_color = Color(hex)
		m.roughness = .83
		if hex in ['b9a264','3f4242','857c65','d8aa57']:
			m.metallic=.68
			m.roughness=.32
		if hex == 'ffcf80':
			m.emission_enabled = true
			m.emission = Color('ffb04c')
			m.emission_energy_multiplier = .34
		if hex in ['855841','704d3b','80543b','936447','51362a','432e27','4c3528','855139','72422a','6b4836','634838','614535']:
			m.albedo_texture = preload('res://nature/weathered_planksDiffuse.webp')
			m.normal_enabled = true
			m.normal_texture = preload('res://nature/weathered_planksnor_gl.webp')
			m.uv1_triplanar=true
			m.uv1_world_triplanar=true
			m.uv1_scale=Vector3(.61,.74,.67)
			m.roughness_texture=preload('res://assets/materials/distressed_painted_planks_rough.webp')
			m.albedo_color = Color('cdbaa5').lerp(Color.WHITE,randf()*.52)
		mats[hex] = m
	return mats[hex]
func draw_mesh(parent,geo,pos,mat):
	var o = MeshInstance3D.new()
	o.mesh = geo
	o.position = pos
	o.material_override = mat
	parent.add_child(o)
	return o
func solid(pos,size):
	var b = StaticBody3D.new()
	var c = CollisionShape3D.new()
	c.shape = BoxShape3D.new()
	c.shape.size = size
	b.add_child(c)
	b.position = pos
	add_child(b)
func box(pos,size,hex,collide=false):
	var g = BoxMesh.new()
	g.size = size
	if collide: solid(pos,size)
	return draw_mesh(self,g,pos,material(hex))
func shore(x,z):
	var width=Waters.MAPS[site][2]
	var curve=sin(z*.12+site)*minf(8,absf(x)*.45) if width<.6 else 0.0
	return Vector2((x+curve)/width,z).length()-37+noise.get_noise_2d(x,z)*minf(9,absf(x)*.83)
func height(x,z):
	var d = shore(x,z)
	var h = minf(d*.24,1.25)+maxf(0,d-8)*(.13+.15*noise.get_noise_2d(x*.43,z*.43))+maxf(0,d-29)*(.21+.18*sin(x*.06)+noise.get_noise_2d(x*.32,z*.32)*.33)
	h += smoothstep(4,21,d)*noise.get_noise_2d(x*2,z*2)*1.8
	return lerpf(h,.57,1-smoothstep(0,4,maxf(absf(x-4)-8,absf(z-42)-4)))
func terrain():
	noise.seed = 1287+site*73
	noise.frequency = .061
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in range(121):
		for i in range(121):
			var x = i*2-120
			var z = j*2-120
			var d = shore(x,z)
			var c = Color('607148').lerp(Color('a48b68'),1-smoothstep(.9,2.2,absf(d-5+sin(x*.3))))
			if d<2:
				c=Color('55493b').lerp(Color('9d8465'),smoothstep(-.2,1.55,d))
			if d>23: c=Color('414e4f')
			if site>=9: c=Color('a2bed0') if d<20 else Color('72889a')
			elif site>=5 and d<4: c=Color('e5bb79')
			var ao = .68+.23*noise.get_noise_2d(x*6,z*6)+randf()*.14
			if absf(x-8)<4.6 and absf(z-42)<4: ao*=.5
			var wet=1.0-smoothstep(.04,.38,height(x,z))
			st.set_color(c.lerp(Color.WHITE,.55-.28*wet)*ao)
			st.add_vertex(Vector3(x,height(x,z),z))
			if i>0 and j>0:
				var t = j*121+i
				for v in [t-122,t-121,t,t-122,t,t-1]: st.add_index(v)
	st.generate_normals()
	var mat = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture=preload('res://nature/forest_floorDiffuse.webp')
	if site>=9: mat.albedo_color=Color(1.38,1.56,1.82)
	mat.normal_enabled=true
	mat.normal_texture=preload('res://nature/forest_floornor_gl.webp')
	mat.uv1_triplanar=true
	mat.uv1_world_triplanar=true
	mat.uv1_scale=Vector3.ONE*.25
	# The mirror is below the shoreline. Never reflect the underside of the terrain.
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	var land = draw_mesh(self,st.commit(),Vector3.ZERO,mat)
	land.create_trimesh_collision()
	land.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
func pier():
	solid(Vector3(0,.33,31),Vector3(3,.49,16))
	for j in range(64):
		var z = 38.87-j*.25
		box(Vector3(0,.49,z),Vector3(3,.17,.238),['855841','704d3b','80543b','936447'].pick_random())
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
	box(Vector3(8,.56,42),Vector3(7,.18,6),'634838',true)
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
func batch(geo,poses,mat):
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=geo
	mm.instance_count=poses.size()
	for i in poses.size(): mm.set_instance_transform(i,poses[i])
	var node=MultiMeshInstance3D.new()
	node.multimesh=mm
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.material_override=mat
	add_child(node)
func forest():
	var near=[]
	var far=[]
	var reeds=[]
	for i in range(3650 if site<5 else (1400 if site<9 else 0)):
		var x=randf_range(-107,107)
		var z=randf_range(-107,107)
		var d=shore(x,z)
		if d<1.4 or absf(d-5)<2 or (absf(x-4)<10 and absf(z-41)<6): continue
		var h=randf_range(4.0,13.2)
		var p=Vector3(x,height(x,z)-.44,z)
		var tr=Transform3D(Basis(Vector3.UP,randf()*TAU).scaled(Vector3.ONE*h),p)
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
		var a=randf()*TAU
		var point=Vector3(sin(a),0,cos(a))*randf_range(29,47)
		if absf(shore(point.x,point.z))>1.7 or (absf(point.x)<3 and point.z>0): continue
		point.y=height(point.x,point.z)-.09
		var r=.08+pow(randf(),3)*.69
		rocks.append(Transform3D(Basis(Vector3.UP,a*13).scaled(Vector3(1.3,.7,1)*r),point))
	var rock=SphereMesh.new()
	rock.radial_segments=8
	rock.rings=4
	batch(rock,rocks,stone)
	for i in 5400:
		var a=randf()*TAU
		var p=Vector3(sin(a),0,cos(a))*randf_range(31,49)
		var d=shore(p.x,p.z)
		if absf(p.x)<2.2 or d<-.48 or d>2.2 or (p.x<14 and p.z>38 and p.x>0): continue
		p.y=height(p.x,p.z)
		for j in 4:
			var b=Basis(Vector3.UP,randf()*TAU)*Basis(Vector3.RIGHT,randf()*.54)
			reeds.append(Transform3D(b.scaled(Vector3.ONE*randf_range(.46,1.45)),p+Vector3(randf()*.4,.25,0)))
	var blade=CylinderMesh.new()
	blade.radial_segments=3
	blade.rings=0
	blade.top_radius=0
	blade.bottom_radius=.026
	blade.height=1
	reed_mat.shader=preload('res://Reeds.gdshader')
	batch(blade,reeds,reed_mat)
func _ready():
	seed(45678+site*514)
	terrain()
	pier()
	lodge()
	forest()
	atmosphere()
	Waters.extras(self)
	preload("res://assets/SetDressing.gd").new().place(self)
	combine_props()

func combine_props():
	# Merge static primitives by material; leave collision and animated nodes intact.
	var groups={}
	for obj in find_children('*','MeshInstance3D',true,false):
		if not obj.mesh is PrimitiveMesh or not obj.material_override is StandardMaterial3D: continue
		var key=obj.material_override
		if not groups.has(key): groups[key]=[]
		groups[key].append(obj)
	for mat in groups:
		if groups[mat].size()<2: continue
		var st=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for obj in groups[mat]:
			st.append_from(obj.mesh,0,global_transform.affine_inverse()*obj.global_transform)
			obj.queue_free()
		var merged=draw_mesh(self,st.commit(),Vector3.ZERO,mat)
		if merged.get_aabb().size.length()<3: merged.layers=2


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
	env.fog_density=.0044 if site<9 else .0065
	env.fog_light_color=Color('97abb4')
	env.fog_sun_scatter=0
	env.tonemap_mode=Environment.TONE_MAPPER_AGX
	if site==4:
		env.ambient_light_energy=.24
		env.fog_light_color=Color('344666')
		env.background_energy_multiplier=.17
	elif site>=9: env.fog_light_color=Color('b9d5df')
	add_child(world)
	sun.rotation_degrees=Vector3(-32,72,0)
	sun.light_color=Color('ffe3ba')
	sun.light_energy=.21 if site==4 else 1.04
	if site==4 or site>=9: sun.light_color=Color('bbd7ff')
	sun.light_angular_distance=.25
	sun.shadow_enabled=true
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance=32
	add_child(sun)
	var g=PlaneMesh.new()
	g.size=Vector2(110,110)
	var m=ShaderMaterial.new()
	m.shader=load('res://Water.gdshader')
	m.set_shader_parameter('basin',Color(Waters.MAPS[site][3]))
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
var reflection=SubViewport.new()
var mirror=Camera3D.new()
func reflect_lake(cam):
	var size=get_viewport().get_visible_rect().size
	var width=640 if sun.shadow_enabled else 384
	var resolution=Vector2i(width,maxi(144,roundi(width*size.y/size.x)))
	if reflection.size!=resolution: reflection.size=resolution
	mirror.fov=cam.fov
	var direction=(-cam.global_basis.z).bounce(Vector3.UP)
	var point=cam.global_position*Vector3(1,-1,1)
	mirror.look_at_from_position(point,point+direction,Vector3.UP)
