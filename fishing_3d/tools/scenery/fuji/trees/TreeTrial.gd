extends SceneTree
## Isolated asset/import, batch, transform, material and gate checks.
## Optional ++ <output.png> uses a real Forward+ frame, never a look approval.
const TREES := preload('res://assets/photoreal/fuji/trees/FujiTrees.gd')
class ProbeWorld extends Node3D:
	func windy(m: ShaderMaterial) -> ShaderMaterial:
		m.set_shader_parameter('gust',0.0)
		m.set_shader_parameter('wind_dir',Vector2(.4,.9).normalized())
		return m

var checks := 0
var failures := 0

func ck(condition: bool, desc: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr('FAILED: ',desc)

func _initialize() -> void:
	call_deferred('_run')

func _run() -> void:
	var w := ProbeWorld.new()
	root.add_child(w)
	var pine := Transform3D(Basis(Vector3.UP,.28).scaled(Vector3.ONE*7.4),Vector3(-3.8,0,0))
	var maple := Transform3D(Basis(Vector3.UP,-.18).scaled(Vector3.ONE*6.8),Vector3(3.8,0,0))
	var extra := Transform3D(Basis(Vector3.UP,.52).scaled(Vector3.ONE*8.0),Vector3(4.0,0,-35))
	var wild_pine:=pine.translated(Vector3(-3,0,-14))
	var wild_maple:=maple.translated(Vector3(3,.2,-10))
	TREES.plant(w,[wild_pine],[wild_maple],[maple],[extra],[pine])
	var uniforms := {}
	for item in TREES.FINISH.get_shader_uniform_list():uniforms[item.name]=true
	for key in ['gust','wind_dir','base_map','relief_map','orm_map','wood','conifer','mirror_only','model_height','ranges']:
		ck(uniforms.has(key),'parsed shader uniform: '+key)
	var counts := {'hero_eye':0,'hero_shade':0,'hero_mirror':0,'bulk_shared':0,'bulk_shade':0}
	for n: MultiMeshInstance3D in w.get_children():
		var label := str(n.name)
		var mm := n.multimesh
		var spec: String = 'momiji' if label.contains('momiji') else 'kuromatsu'
		var hero:=label.contains('_Hero_')
		var expected:Transform3D
		if hero:expected=pine if spec=='kuromatsu' else (maple if label.contains('momiji_0_') else extra)
		else:expected=wild_pine if spec=='kuromatsu' else wild_maple
		ck(n.custom_aabb.size.length()>1.0 && n.custom_aabb.get_center().length()<.001,'tight bounds centred on visibility origin: '+label)
		var tr: Transform3D = mm.get_instance_transform(0)
		# The rendering server's dummy backend does not preserve instance transform
		# buffers; verify exact coordinates only when a drawing device exists.
		if DisplayServer.get_name()!='headless':
			ck((tr.origin+n.position).distance_to(expected.origin)<.001,'instance root at registered position: '+label)
		ck(mm.mesh.get_surface_count()==2,'two physical surfaces: '+label)
		ck(mm.instance_count==1 && mm.use_custom_data,'one registered pose per isolated tile: '+label)
		var saw_wood:=false;var saw_leaf:=false
		for s in mm.mesh.get_surface_count():
			var mat := mm.mesh.surface_get_material(s) as ShaderMaterial
			ck(mat!=null && mat.shader!=null,'game finishing material: '+label)
			if mat==null:continue
			if mat.shader==TREES.FAR:
				saw_leaf=true
				ck(mat.get_shader_parameter('atlas_map') is Texture2D,'far-only branch atlas imported: '+label)
				ck(mat.get_shader_parameter('transition_map') is Texture2D,'same mid source transition atlas imported: '+label)
				ck(mat.get_shader_parameter('mirror_only')==label.contains('mirror'),'far branch mirror culling: '+label)
				ck(label.ends_with('_l5') or label.contains('shade') or label.contains('mirror_far'),'far envelope restricted to far LOD/proxy: '+label)
				continue
			ck(mat.get_shader_parameter('base_map') is Texture2D && mat.get_shader_parameter('relief_map') is Texture2D,'textured PBR: '+label)
			if mat.get_shader_parameter('wood'):
				saw_wood=true
				ck(mat.get_shader_parameter('orm_map') is Texture2D,'bark ORM: '+label)
			else:saw_leaf=true
			ck(mat.get_shader_parameter('conifer')==(spec=='kuromatsu'),'species finish: '+label)
			ck(mat.get_shader_parameter('mirror_only')==label.contains('mirror'),'mirror culling: '+label)
		ck(saw_wood && saw_leaf,'bark and foliage remain distinct: '+label)
		if label.contains('shade'):
			if hero:counts.hero_shade+=1
			else:counts.bulk_shade+=1
			ck(n.layers==4 && n.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,'shadow pass: '+label)
		elif label.contains('mirror'):
			counts.hero_mirror+=1
			ck(hero,'bulk has no mirror-only proxy: '+label)
			ck(n.layers==1 && n.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,'reflection pass: '+label)
		elif hero:
			counts.hero_eye+=1
			ck(n.layers==4 && n.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,'eye pass: '+label)
		else:
			counts.bulk_shared+=1
			ck((label.ends_with('_l2') or label.ends_with('_l3') or label.ends_with('_l4') or label.ends_with('_l5')) && n.layers==1 && n.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,'both cameras share only compact bulk L2/L3: '+label)
	ck(counts=={'hero_eye':12,'hero_shade':3,'hero_mirror':6,'bulk_shared':8,'bulk_shade':2},'3 test heroes and 2 test grove trees use independent LOD/shadow budgets')
	for code: String in ['momiji','kuromatsu']:
		var scene := (load(TREES.DIR+code+'.glb') as PackedScene).instantiate()
		var previous:=2147483647
		for lev in 4:
			var raw := (scene.find_child('l%d'%lev,true,false) as MeshInstance3D).mesh as ArrayMesh
			var triangles:=0
			for s in raw.get_surface_count():triangles+=int(raw.surface_get_array_index_len(s)/3)
			ck(triangles<previous && triangles>100, '%s L%d independent decreasing model'%( [code,lev] ))
			previous=triangles

			for surf in raw.get_surface_count():
				if not raw.surface_get_material(surf).resource_name.to_lower().begins_with('foliage'):continue
				var arr:=raw.surface_get_arrays(surf)
				var verts:PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var pigments:PackedColorArray = arr[Mesh.ARRAY_COLOR]
				var uv:PackedVector2Array = arr[Mesh.ARRAY_TEX_UV2]
				var faces:PackedInt32Array = arr[Mesh.ARRAY_INDEX]
				ck(uv.size()==verts.size() && pigments.size()==verts.size(),'leaf-root attributes survive Godot scene import '+code+str(lev))
				if uv.size()!=verts.size():continue
				# All three vertices of a face decode to the same original petiole.
				# Catches V flipping, color alpha erasure or accidental lightmap
				# regeneration in the actual imported Godot resource.
				var max_seam:=0.
				for iz in range(0,faces.size(),maxi(3,3*int(faces.size()/999))):
					var pins:Array[Vector3]=[]
					for k in 3:
						var vi:=faces[iz+k]
						var offset:=(Vector3(uv[vi].x,pigments[vi].a,uv[vi].y)-Vector3(.5,.5,.5))*(.16 if code=='momiji' else .88)
						pins.append(verts[vi]-offset)
					max_seam=maxf(max_seam,maxf(pins[0].distance_to(pins[1]),pins[0].distance_to(pins[2])))
				ck(max_seam<.014,'same petiole across triangle after GLB/import compression: '+code+' L'+str(lev)+' '+str(max_seam))
		var previous_grove:=2147483647
		for lev in [2,3,4,5]:
			var grove := scene.find_child('grove_l%d'%lev,true,false) as MeshInstance3D
			ck(grove!=null and grove.mesh is ArrayMesh,'actual compact grove mesh '+code+' L%d'%lev)
			if grove!=null:
				var gt:=0
				for surf in grove.mesh.get_surface_count():gt+=int(grove.mesh.surface_get_array_index_len(surf)/3)
				ck(gt<previous_grove,'strictly decreasing grove mesh '+code+' L%d'%lev)
				if lev==3:ck(gt<=14000,'mid-density A/B near actual 3D <=14k')
				if lev==4:ck(gt<=8000,'mid-density A/B middle actual 3D <=8k')
				if lev==5:ck(gt<=1200,'far-only branch envelope <=1200')
				previous_grove=gt
		scene.free()
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		ck(RenderingServer.get_current_rendering_method()=='forward_plus','Forward+ capture')
		var env := WorldEnvironment.new()
		env.environment = Environment.new()
		env.environment.background_mode=Environment.BG_COLOR
		env.environment.background_color=Color(.66,.70,.71)
		env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
		env.environment.ambient_light_color=Color(.9,.93,1)
		env.environment.ambient_light_energy=.78
		w.add_child(env)
		var sun := DirectionalLight3D.new()
		w.add_child(sun)
		sun.rotation_degrees=Vector3(-41,-28,0)
		sun.shadow_enabled=true
		var camera:=Camera3D.new()
		w.add_child(camera)
		camera.position=Vector3(0,3.2,13)
		camera.look_at(Vector3(0,3.7,0),Vector3.UP)
		camera.current=true
		for i in 4:await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		ck(img!=null && img.save_png(args[0])==OK,'rendered output')
		if img!=null:
			var ground := img.get_pixel(1,1)
			var distinct:=0
			for y in range(0,img.get_height(),4):
				for x in range(0,img.get_width(),4):
					var col:=img.get_pixel(x,y)
					if absf(col.r-ground.r)+absf(col.g-ground.g)+absf(col.b-ground.b)>.1:distinct+=1
			ck(distinct>300,'trees drew real pixels')
	print('FUJI_TREE_TRIAL checks=%d failures=%d batches=%s'%( [checks,failures,str(counts)] ))
	w.free()
	quit(1 if failures else 0)
