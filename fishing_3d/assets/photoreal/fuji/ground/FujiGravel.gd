extends RefCounted
## 3D water-worn scanned gravel, actual millimetre/metre dimensions.
## No change to walking, casts, construction RNG or other maps.
const ROOT:="res://assets/photoreal/understory/"
const HERE:="res://assets/photoreal/fuji/ground/"
const Apron=preload("res://assets/photoreal/fuji/ground/FujiBankApron.gd")
const TILE:=9.
const SEED:=5662201
const PALETTE:=[Color("67635b"),Color("777269"),Color("91877a"),Color("80796e"),Color("6c6b65"),Color("a0998b"),Color("595b56")]
const LOD_END:=[6.5,15.5,27.0]

static func clear(p:Vector2,pad:float)->bool:
	return not (Rect2(-25.6,-7.,3.2,18.3).grow(pad).has_point(p)
		or Rect2(28.,-13.,4.,25.).grow(pad).has_point(p)
		or Rect2(-6.,10.8,5.8,3.9).grow(pad).has_point(p)
		or p.distance_to(Vector2(34.,-18.))<8.+pad)

static func plan(world,rim:PackedFloat32Array)->Array:
	var rng:=RandomNumberGenerator.new()
	rng.seed=SEED
	var samples:=[]
	# Irregular clustered gravel on the actual promenade. Asset texture
	# still represents the fines; true meshes add only loose top stones.
	# A stratified .30m grid avoids overlapping clusters and full-width rows.
	for ix in 274:
		var x0:float=-46.+ix*.30
		for iz in 33:
			var x:=x0+rng.randf_range(-.138,.138)
			var d:=2.10+iz*.30+rng.randf_range(-.138,.138)
			var z:=float(world._shore_z(x))+d
			var p:=Vector2(x,z)
			if not clear(p,.16) or Apron.contains(rim,p,.07) or world.drawn_height(x,z)<.7:continue
			var bank:=float(world.shore(x,z))
			if bank<1.9 or bank>11.7:continue
			# Thicker outside the worn walking lane and around runoff,
			# sparser where feet grind the small grains into the path.
			var fan:=.5+.5*sin(x*.57+z*.84+sin(z*.53)*1.4)
			var foot:=smoothstep(.2,.9,absf(bank-4.8)/3.)
			var chance:=lerpf(.31,.76,foot)*lerpf(.45,1.,fan)
			if rng.randf()>chance:continue
			var wide:=samples.size()%7==0
			var length_:=rng.randf_range(.0202,.0500) if wide else rng.randf_range(.0050,.0198)
			var tile:=Vector2i(floori(x/TILE),floori(z/TILE))
			var kind:=posmod(tile.x*3+tile.y*5+(rng.randi()%2)*4,9)
			samples.append([p,length_,kind,rng.randf()*TAU,rng.randf_range(.78,1.04),PALETTE[rng.randi_range(0,PALETTE.size()-1)],rng.randf_range(.40,.62)])
	return samples

static func _shadow_mesh()->ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 8 segments, a real graded 2-ring AO penumbra; blended contact
	# projection is a shadow surface only, not a substitute for 3D stones.
	var sides:=8
	for i in sides:
		var a:=i*TAU/sides
		var b:=(i+1)*TAU/sides
		var da:=Vector3(cos(a),0,sin(a))
		var db:=Vector3(cos(b),0,sin(b))
		var points:=[Vector3.ZERO,da*.57,db*.57,da*.57,da,db,da*.57,db,db*.57]
		var alpha:=[.92,.66,.66,.66,0.,0.,.66,0.,.66]
		for n in points.size():
			st.set_color(Color(1.,1.,1.,alpha[n]))
			st.set_normal(Vector3.UP)
			st.add_vertex(points[n])
	st.index()
	return st.commit()

static func _finish(skin,id:String)->ShaderMaterial:
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://assets/photoreal/fuji/ground/FujiGravelStone.gdshader")
	for p:Array in [['colour','color'],['relief','normal'],['arm','arm']]:
		mat.set_shader_parameter(p[0],load(ROOT+id+"_"+p[1]+".webp"))
	skin.dress(mat)
	return mat

static func _forms()->Array:
	var scene:PackedScene=load(ROOT+"cobbles.glb")
	var root:=scene.instantiate()
	var forms:=[]
	for kind in 9:
		var chain:=[]
		for l in 3:
			var node:=root.find_child("%d_l%d"%[kind,l],true,false) as MeshInstance3D
			if node!=null:chain.append(node.mesh)
		if chain.size()==3:forms.append(chain)
	root.free()
	return forms

static func build(world, holder:Node3D, skin, rim:PackedFloat32Array)->Node3D:
	var root:=Node3D.new()
	root.name="FujiFineGravel"
	holder.add_child(root)
	var forms:=_forms()
	if forms.size()!=9:return root
	var material:=[_finish(skin,"namaqualand_stones_01"),_finish(skin,"namaqualand_rocks_01")]
	var shadow:=ShaderMaterial.new()
	shadow.shader=preload("res://assets/photoreal/fuji/ground/FujiGravelContact.gdshader")
	skin.dress(shadow)
	var disk:=_shadow_mesh()
	var poses:=plan(world,rim)
	var bins:={}
	var measured:=PackedFloat32Array()
	var contact_widths:=PackedFloat32Array()
	var burial:=PackedFloat32Array()
	var max_scene_tris:=0
	var near_tris:=0
	for s:Array in poses:
		var p:Vector2=s[0]
		var key:=Vector3i(floori(p.x/TILE),int(s[2]),floori(p.y/TILE))
		if not bins.has(key):bins[key]=[]
		bins[key].append(s)
	for key:Vector3i in bins:
		var arr:Array=bins[key]
		var meshes:Array=forms[key.y]
		var bound:AABB=meshes[0].get_aabb()
		var width:=maxf(bound.size.x,bound.size.z)
		var center:=Vector3((key.x+.5)*TILE,0.,(key.z+.5)*TILE)
		center.y=world.drawn_height(center.x,center.z)
		var tfs:=[]
		var aos:=[]
		for s:Array in arr:
			var p:Vector2=s[0]
			var length_:float=s[1]
			var sc:=length_/width
			var flat:float=s[4]
			var b:=Basis(Vector3.UP,float(s[3])).scaled_local(Vector3(sc,sc*flat,sc))
			var thickness:=bound.size.y*sc*flat
			var y:=float(world.drawn_height(p.x,p.y))-bound.position.y*sc*flat-thickness*float(s[6])
			var at:=Vector3(p.x,y,p.y)-center
			tfs.append(Transform3D(b,at))
			# Contact ellipse scales with the actual scan footprint, not a
			# random decal. Slight wider penumbra than the stone silhouette.
			var footprint:=Basis(Vector3.UP,float(s[3])).scaled_local(Vector3(bound.size.x*sc*.59,1.,bound.size.z*sc*.59))
			aos.append(Transform3D(footprint,Vector3(p.x,float(world.drawn_height(p.x,p.y)),p.y)-center))
			measured.append(maxf(bound.size.x*b.x.length(),bound.size.z*b.z.length()))
			contact_widths.append(2.*maxf(footprint.x.length(),footprint.z.length()))
			burial.append(float(s[6]))
		for l in 3:
			var mm:=MultiMesh.new()
			mm.transform_format=MultiMesh.TRANSFORM_3D
			mm.use_colors=true
			mm.mesh=meshes[l]
			mm.instance_count=arr.size()
			for i in arr.size():
				mm.set_instance_transform(i,tfs[i])
				mm.set_instance_color(i,arr[i][5])
			var node:=MultiMeshInstance3D.new()
			node.name="Gravel_%s_%d_%d_l%d"%[key.x,key.y,key.z,l]
			node.multimesh=mm
			node.position=center
			node.material_override=material[0 if key.y<5 else 1]
			node.layers=4 # tiny bed stones: only the true eye, not reflection
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if l>0:node.visibility_range_begin=LOD_END[l-1]
			node.visibility_range_end=LOD_END[l]
			node.visibility_range_begin_margin=.7 if l>0 else 0.
			node.visibility_range_end_margin=.7
			node.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			root.add_child(node)
			var tris:=0
			for s:int in meshes[l].get_surface_count():tris+=meshes[l].surface_get_array_index_len(s)/3
			max_scene_tris+=tris*arr.size()
			if l==0:near_tris+=tris*arr.size()
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=disk
		mm.instance_count=arr.size()
		for i in arr.size():mm.set_instance_transform(i,aos[i])
		var ao:=MultiMeshInstance3D.new()
		ao.name="GravelContact_%d_%d_%d"%[key.x,key.y,key.z]
		ao.multimesh=mm
		ao.position=center
		ao.material_override=shadow
		ao.layers=4
		ao.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ao.visibility_range_end=17.
		root.add_child(ao)
	var big:=0
	for length_:float in measured:
		if length_>=.02:big+=1
	root.set_meta("sizes_m",measured)
	root.set_meta("contact_widths_m",contact_widths)
	root.set_meta("burial_fraction",burial)
	root.set_meta("gravel_count",poses.size())
	root.set_meta("large_count",big)
	root.set_meta("contact_count",poses.size())
	root.set_meta("all_lod_triangles",max_scene_tris)
	root.set_meta("all_near_triangles",near_tris)
	root.set_meta("contact_triangles",24*poses.size())
	return root
