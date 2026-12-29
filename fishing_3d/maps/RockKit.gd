extends RefCounted
## Rocks and shoreline foam shared by the coastal maps.
##
## rock(): a jagged rock mesh, made by pushing a subdivided sphere in and out
## with layered noise, flattening its top a little (wave-cut benches) and
## giving every face its own normal, so it reads as fractured stone instead
## of a smooth pebble. A handful of seeds give enough shapes for a coast.
## foam_ring() / foam_band(): flat strips that carry Foam.gdshader, laid
## round a rock's foot or along a waterline, where the swell breaks white.

## A jagged rock about one metre across; scale it per instance.
## jag: how far faces are pushed (0.15 boulder .. 0.45 lava), bench: how much
## of the top is cut flat (0 none .. 0.5 table rock).
## smooth: shared, averaged normals (weathered stone for the photoreal tier)
## instead of flat fractured faces.
static func rock(seed:int,jag:=.32,bench:=.2,detail:=3,smooth:=false,foot:=Color(1,1,1,0))->ArrayMesh:
	var noise:=FastNoiseLite.new()
	noise.seed=seed
	noise.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency=1.3
	noise.fractal_type=FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves=4
	var cells:=FastNoiseLite.new()
	cells.seed=seed+7
	cells.noise_type=FastNoiseLite.TYPE_CELLULAR
	cells.frequency=2.2
	var arrays:=preload('res://maps/PlainShapes.gd').ball(8*detail,4*detail)
	var verts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var top:=.5-bench*.5
	for i in verts.size():
		var v:=verts[i]
		var dir:=v.normalized()
		var r:=.5*(1.0+noise.get_noise_3dv(dir*1.7)*jag*2.0-absf(cells.get_noise_3dv(dir*1.5))*jag*.9)
		var p:=dir*r
		# Wave-cut bench: the top is shaved flat.
		if p.y>top: p.y=top+(p.y-top)*.18
		# A flat foot, so it sits on the ground.
		if p.y<-.38: p.y=-.38+(p.y+.38)*.3
		verts[i]=p
	var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	if smooth:
		var sm:=SurfaceTool.new()
		sm.begin(Mesh.PRIMITIVE_TRIANGLES)
		for t in range(0,indices.size(),3):
			for k in [0,1,2]:
				var p:=verts[indices[t+k]]
				sm.set_uv(Vector2(p.x+p.z,p.y))
				# A smooth rock set in earth can carry its colour up its foot.
				if foot.a>0.0: sm.set_color(foot.lerp(Color.WHITE,smoothstep(0.0,.26,p.y+noise.get_noise_3dv(p*5.0)*.08)))
				sm.add_vertex(p)
		sm.index()
		sm.generate_normals()
		return sm.commit()
	# Unshare vertices so each face is flat-shaded: fractured planes.
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for t in range(0,indices.size(),3):
		var a:=verts[indices[t]]
		var b:=verts[indices[t+1]]
		var c:=verts[indices[t+2]]
		var nrm:=(c-a).cross(b-a).normalized()
		if nrm.dot(a+b+c)<0.0: nrm=-nrm
		for p in [a,b,c]:
			st.set_normal(nrm)
			st.set_uv(Vector2(p.x+p.z,p.y))
			if foot.a>0.0: st.set_color(foot.lerp(Color.WHITE,smoothstep(0.0,.26,p.y+noise.get_noise_3dv(p*5.0)*.08)))
			st.add_vertex(p)
	return st.commit()

## A shader material for basalt or granite rock, shared per colour.
## scan: a Poly Haven scan id laid over the rock on the photoreal tier only
## (see Fidelity.gd); ignored on the web. detail_scale is repeats per metre.
static func stone_material(base:Color,wet_line:=.35,vesicles:=1.0,lichen:=.4,scan:='',detail_scale:=.35)->ShaderMaterial:
	var m:=ShaderMaterial.new()
	m.shader=preload('res://maps/Basalt.gdshader')
	m.set_shader_parameter('base_color',base)
	m.set_shader_parameter('wet_line',wet_line)
	m.set_shader_parameter('vesicles',vesicles)
	m.set_shader_parameter('lichen',lichen)
	m.set_shader_parameter('detail_scale',detail_scale)
	if scan=='': scan=preload('res://maps/Fidelity.gd').rock_scan
	if scan!='':
		var s:Dictionary=preload('res://maps/Fidelity.gd').scan(scan)
		if not s.is_empty():
			m.set_shader_parameter('detail_albedo',s.albedo)
			m.set_shader_parameter('detail_normal',s.normal)
			m.set_shader_parameter('detail_arm',s.arm)
			m.set_shader_parameter('detail_mix',.85)
	return m

## Photoreal tier: baked porous black basalt boulders (see
## tools/blender/bake_basalt_rocks.py) - six ~1 m boulders and two small wall
## stones - with their PBR maps in assets/photoreal. Returns
## {meshes: Array, stones: Array, mats: Dictionary by name} or {} on the web
## tier or when the assets are missing. Only call from scanned branches.
static func basalt_rocks()->Dictionary:
	var dir:='res://assets/photoreal/'
	if not ResourceLoader.exists(dir+'basalt_boulders.glb'): return {}
	var packed:Resource=load(dir+'basalt_boulders.glb')
	if packed==null or not packed is PackedScene: return {}
	var root:Node=(packed as PackedScene).instantiate()
	var found:Dictionary={}
	for mi in root.find_children('*','MeshInstance3D',true,false):
		var m:MeshInstance3D=mi
		if m.mesh!=null: found[String(m.name)]=m.mesh
	var names:Array=['boulder_0','boulder_1','boulder_2','boulder_3','boulder_4','boulder_5']
	var out:Dictionary={'meshes':[],'stones':[],'mats':{}}
	for n in names:
		if found.has(n):
			var bm:Mesh=found[n]
			var ab:=bm.surface_get_arrays(0)
			if ab[Mesh.ARRAY_TANGENT]==null or (ab[Mesh.ARRAY_TANGENT] as PackedFloat32Array).is_empty():
				bm.generate_tangents()
			out.meshes.append(bm)
	for n in ['stone_0','stone_1']:
		if found.has(n):
			var sm:Mesh=found[n]
			var sa:=sm.surface_get_arrays(0)
			if sa[Mesh.ARRAY_TANGENT]==null or (sa[Mesh.ARRAY_TANGENT] as PackedFloat32Array).is_empty():
				sm.generate_tangents()
			out.stones.append(sm)
	if (out.meshes as Array).size()<names.size() or (out.stones as Array).size()<2:
		root.free()
		return {}
	var all_names:Array=names.duplicate()+['stone_0','stone_1']
	for n in all_names:
		var diff:Texture2D=load(dir+str(n)+'_diff.webp')
		var nor:Texture2D=load(dir+str(n)+'_nor.webp')
		var arm:Texture2D=load(dir+str(n)+'_arm.webp')
		if diff==null or nor==null or arm==null: continue
		var mat:=StandardMaterial3D.new()
		mat.albedo_texture=diff
		mat.normal_enabled=true
		mat.normal_texture=nor
		mat.normal_scale=1.0
		mat.roughness_texture=arm
		mat.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		mat.ao_enabled=true
		mat.ao_texture=arm
		mat.ao_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
		mat.ao_light_affect=.5
		mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		(out.mats as Dictionary)[String(n)]=mat
	root.free()
	if (out.mats as Dictionary).size()<all_names.size(): return {}
	return out

## A copy of a mesh with every normal pointing straight up: sunlit, mostly
## horizontal shelves and slabs on the photoreal tier.
static func up_normals(mesh:ArrayMesh)->ArrayMesh:
	var arr:=mesh.surface_get_arrays(0)
	var verts:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
	var nrm:=PackedVector3Array()
	nrm.resize(verts.size())
	nrm.fill(Vector3.UP)
	arr[Mesh.ARRAY_NORMAL]=nrm
	var out:=ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	return out

## A flat ring of foam round a rock's foot at the waterline.
static func foam_ring(radius:float,width:=1.6,segments:=40,seed:=0.0)->ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in segments:
		var a0:=i*TAU/segments
		var a1:=(i+1)*TAU/segments
		var u0:=float(i)/segments
		var u1:=float(i+1)/segments
		# A rock's foot is never round: wobble the ring so its edge follows no circle.
		var r0:=radius*(1.0+.22*sin(a0*3.0+seed)+.12*sin(a0*5.0+seed*2.3))
		var r1:=radius*(1.0+.22*sin(a1*3.0+seed)+.12*sin(a1*5.0+seed*2.3))
		var q:=[Vector3(cos(a0)*r0,0,sin(a0)*r0),Vector3(cos(a1)*r1,0,sin(a1)*r1),
			Vector3(cos(a1)*(r1+width),0,sin(a1)*(r1+width)),Vector3(cos(a0)*(r0+width),0,sin(a0)*(r0+width))]
		var uv:=[Vector2(u0,0),Vector2(u1,0),Vector2(u1,1),Vector2(u0,1)]
		for k in [0,1,2,0,2,3]:
			st.set_normal(Vector3.UP)
			st.set_uv(uv[k])
			st.add_vertex(q[k])
	return st.commit()

## A thin skin that follows a height function over a patch, keeping only the
## cells where keep(x, z) is at least 0.5: used to lay a rock surface on a
## shelf the terrain already shapes. lift raises it off the terrain.
static func skin(height:Callable,keep:Callable,from:Vector2,to:Vector2,step:=.25,lift:=.015)->ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx:=int((to.x-from.x)/step)
	var nz:=int((to.y-from.y)/step)
	for j in nz:
		for i in nx:
			var x0:=from.x+i*step
			var z0:=from.y+j*step
			var c:=[Vector2(x0,z0),Vector2(x0+step,z0),Vector2(x0+step,z0+step),Vector2(x0,z0+step)]
			var ok:=true
			for q in c: ok=ok and float(keep.call(q.x,q.y))>=.5
			if not ok: continue
			for k in [0,1,2,0,2,3]:
				var q:Vector2=c[k]
				st.set_uv(q)
				st.add_vertex(Vector3(q.x,float(height.call(q.x,q.y))+lift,q.y))
	st.generate_normals()
	return st.commit()

## A band of foam along a waterline given as points (land side first is not
## needed: the band runs seaward of each point by width along out_dir).
static func foam_band(points:PackedVector3Array,out_dirs:PackedVector3Array,width:=2.2)->ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var along:=0.0
	for i in points.size()-1:
		var a:=points[i]
		var b:=points[i+1]
		var seg:=a.distance_to(b)
		var q:=[a,b,b+out_dirs[i+1]*width,a+out_dirs[i]*width]
		var uv:=[Vector2(along/40.0,0),Vector2((along+seg)/40.0,0),Vector2((along+seg)/40.0,1),Vector2(along/40.0,1)]
		for k in [0,1,2,0,2,3]:
			st.set_normal(Vector3.UP)
			st.set_uv(uv[k])
			st.add_vertex(q[k])
		along+=seg
	return st.commit()

## Spray bursting up off a rock or a bow: soft white puffs thrown up and
## falling back, in bursts. Add the returned node where it belongs.
static func spray(at:Vector3,size:float,later:=Callable())->GPUParticles3D:
	var p:=GPUParticles3D.new()
	p.amount=70
	p.lifetime=1.6
	p.explosiveness=.85
	p.randomness=.5
	p.preprocess=2.0
	p.position=at
	var mat:=ParticleProcessMaterial.new()
	mat.emission_shape=ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius=size*.5
	mat.direction=Vector3(0,1,0)
	mat.spread=35.0
	mat.initial_velocity_min=2.0*size
	mat.initial_velocity_max=3.6*size
	mat.gravity=Vector3(0,-9.0,0)
	mat.scale_min=.08*size
	mat.scale_max=.22*size
	var fade:=Gradient.new()
	fade.set_color(0,Color(1,1,1,.75))
	fade.set_color(1,Color(1,1,1,0))
	var apply:=func()->void: _attach_spray_ramp(p,mat,fade)
	if later.is_valid(): later.call(apply)
	else: apply.call()
	var quad:=QuadMesh.new()
	quad.size=Vector2(1,1)
	var look:=StandardMaterial3D.new()
	look.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	look.vertex_color_use_as_albedo=true
	look.vertex_color_is_srgb=true
	look.billboard_mode=BaseMaterial3D.BILLBOARD_PARTICLES
	look.albedo_texture=puff()
	if preload('res://maps/Fidelity.gd').photoreal():
		# Soft particles: puffs fade where they meet rock and water instead
		# of showing as flat discs, and thinner, as real spray is.
		look.proximity_fade_enabled=true
		look.proximity_fade_distance=.8
		look.albedo_color=Color(1,1,1,.55)
	quad.material=look
	p.draw_pass_1=quad
	p.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

## A gradient texture auto-updates; only construct it and attach the
## completed process material on the scene thread.
static func _attach_spray_ramp(p:GPUParticles3D,mat:ParticleProcessMaterial,fade:Gradient)->void:
	if OS.get_thread_caller_id()!=OS.get_main_thread_id():
		push_error("RockKit spray texture attachment requires the scene thread")
		return
	var ramp:=GradientTexture1D.new()
	ramp.gradient=fade
	mat.color_ramp=ramp
	p.process_material=mat

## A soft round puff texture for spray.
static func puff()->ImageTexture:
	var img:=Image.create(32,32,false,Image.FORMAT_RGBA8)
	for j in 32:
		for i in 32:
			var d:=Vector2(i-15.5,j-15.5).length()/15.5
			var a:=clampf(1.0-d,0.0,1.0)
			img.set_pixel(i,j,Color(1,1,1,a*a))
	return ImageTexture.create_from_image(img)
