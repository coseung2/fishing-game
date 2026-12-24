extends RefCounted
## PBR shrine island finish. No change to logical land, casting or collider.
const CENTER := Vector2(34.,-18.)
const TORII := Vector2(27.,-25.)
const SHADER := preload('res://assets/photoreal/fuji/ground/FujiIsland.gdshader')
const Rocky := preload('res://maps/RockKit.gd')
const SEED := 37762931

static func path_distance(p:Vector2)->float:
	var p0:=Vector2(30.,-12.)
	var d:=Vector2(36.,-21.)-p0
	return p.distance_to(p0+d*clampf((p-p0).dot(d)/d.length_squared(),0.,1.))

static func protected(p:Vector2, margin:float)->bool:
	return path_distance(p)<1.4+margin or Rect2(28.2,-14.2,3.6,25.).grow(margin).has_point(p) or Rect2(33.5,-23.4,5.,4.7).grow(margin).has_point(p) or p.distance_to(TORII)<3.+margin

static func dirt(p:Vector2,y:float)->Color:
	var n:=.5+.26*sin(p.x*1.6+p.y*.9)+.14*sin(p.x*3.7-p.y*2.3)
	var leaf:=Color('827950').lerp(Color('5f6240'),n)
	var tread:=Color('bbb29d').lerp(Color('968875'),n)
	var cover:=smoothstep(.9,1.55,path_distance(p)+.18*(n-.5))
	var tone:=tread.lerp(leaf,cover)
	tone=tone.lerp(Color('4b4736'),(1.-smoothstep(.03,.36,y))*.66)
	return Color(tone.r,tone.g,tone.b,cover)

static func _material(stone_only:bool)->ShaderMaterial:
	var mat:=ShaderMaterial.new()
	mat.shader=SHADER
	mat.set_shader_parameter('stone_only',stone_only)
	for pair in [['earth','forest_leaves_02'],['stone','dark_rock'],['gravel','sandy_gravel']]:
		var prefix:String='res://assets/photoreal/'+pair[1]
		for suffix in ['_diff.webp','_nor.webp','_arm.webp']:
			if not ResourceLoader.exists(prefix+suffix):return null
		mat.set_shader_parameter(pair[0],load(prefix+'_diff.webp'))
		mat.set_shader_parameter(pair[0]+'_n',load(prefix+'_nor.webp'))
		mat.set_shader_parameter(pair[0]+'_arm',load(prefix+'_arm.webp'))
	return mat

## Fine GroundPatch may overdraw the 3mm skin in moving close-up; match
## its map-local tint pixels as well, leaving all outside island intact.
static func _tint(world,land:MeshInstance3D)->void:
	if not land.material_override is ShaderMaterial:return
	var tex=land.material_override.get_shader_parameter('ground_tint')
	if not tex is ImageTexture:return
	var img:Image=tex.get_image()
	if img==null:return
	var cols:=img.get_width()
	var rows:=img.get_height()
	if cols<2 or rows<2:return
	for j in range(maxi(0,floori((CENTER.y-9.+121.)/242.*rows)-3),mini(rows,ceili((CENTER.y+9.+121.)/242.*rows)+3)):
		for i in range(maxi(0,floori((CENTER.x-9.+121.)/242.*cols)-3),mini(cols,ceili((CENTER.x+9.+121.)/242.*cols)+3)):
			var p:=Vector2(((float(i)+.5)*221./cols-.5)*1.1-121.,((float(j)+.5)*221./rows-.5)*1.1-121.)
			var f:=1.-smoothstep(7.2,7.75,p.distance_to(CENTER))
			if f<=0.:continue
			img.set_pixel(i,j,img.get_pixel(i,j).lerp(dirt(p,world.drawn_height(p.x,p.y)),f))
	tex.set_image(img)

## Reuse original rendered triangles, indices and normals. No hills are raised
## under the player; +3mm avoids coplanar flicker. Rocks break the outer rim.
static func skin(world,mat:Material)->MeshInstance3D:
	var land:MeshInstance3D=world._land
	if land==null:return null
	var src:=land.mesh.surface_get_arrays(0)
	var points:PackedVector3Array=src[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=src[Mesh.ARRAY_NORMAL]
	var idx:PackedInt32Array=src[Mesh.ARRAY_INDEX]
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0,idx.size(),3):
		var p:Vector3=(points[idx[i]]+points[idx[i+1]]+points[idx[i+2]])/3.
		if Vector2(p.x,p.z).distance_to(CENTER)>9.1:continue
		for j in 3:
			var n:=idx[i+j]
			st.set_normal(normals[n])
			st.set_uv(Vector2(points[n].x,points[n].z))
			st.add_vertex(points[n]+Vector3.UP*.003)
	st.index()
	st.generate_tangents()
	var mesh:=st.commit()
	var out:=MeshInstance3D.new()
	out.name='FujiIslandSoil'
	out.mesh=mesh
	out.material_override=mat
	out.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out

## Private seed and original random rolls. The 26 old poses retain their
## angular source identity and widths, not the unnatural fixed 7.4m circle.
static func plan(world,original:Array)->Array:
	var rng:=RandomNumberGenerator.new()
	rng.seed=SEED
	var result:=[]
	var used:=[]
	for i in original.size()+160:
		var a:float
		var span:float
		if i<original.size():
			var old:Transform3D=original[i]
			a=(Vector2(old.origin.x,old.origin.z)-CENTER).angle()
			span=clampf(old.basis.x.length(),.65,1.58)
		else:
			a=rng.randf()*TAU
			span=rng.randf_range(.18,.66)
		var fan:=.5+.34*sin(a*4.0+.8)+.15*cos(a*9.0-.3)
		if i>=original.size() and rng.randf()>fan*.8+.1:continue
		var r:=lerpf(5.75,7.41,fan)+rng.randf_range(-.44,.35)
		var p:=CENTER+Vector2.from_angle(a)*r
		var margin:=span*.65
		if p.distance_to(CENTER)+margin>8.90 or protected(p,margin):continue
		var too_close:=false
		for q in used:
			if p.distance_to(q[0])<(span+q[1])*.26:too_close=true;break
		if too_close:continue
		var support:=float(world.drawn_height(p.x,p.y))
		if support< -1.30 or support> .79:continue
		var low:=support
		for j in 8:
			var s:=p+Vector2.from_angle(TAU*j/8.)*span*.20
			low=minf(low,float(world.drawn_height(s.x,s.y)))
		var tall:=span*rng.randf_range(.56,.91)
		var turn:=rng.randf()*TAU
		var basis:=Basis(Vector3.UP,turn).scaled_local(Vector3(span,tall,span*rng.randf_range(.74,1.05)))
		var variant:=rng.randi_range(0,6)
		var aabb:=_rock(variant).get_aabb()
		var y:=low-aabb.position.y*tall-.035
		if y+(aabb.position.y+aabb.size.y)*tall<-.1:continue
		used.append([p,span])
		result.append({'pose':Transform3D(basis,Vector3(p.x,y,p.y)),'span':span,'support':low,'variant':variant})
	return result

static var _rock_cache:={}
static func _rock(id:int)->Mesh:
	if not _rock_cache.has(id):_rock_cache[id]=Rocky.rock(5820+id,.26,.19+float(id%3)*.04,4,true)
	return _rock_cache[id]

static func add(world,original:Array)->bool:
	var dirt_mat:=_material(false)
	var rock_mat:=_material(true)
	if dirt_mat==null or rock_mat==null or world._land==null:return false
	var holder:=Node3D.new()
	holder.name='FujiShrineIslandFinish'
	var surface:=skin(world,dirt_mat)
	if surface==null:holder.free();return false
	holder.add_child(surface)
	_tint(world,world._land)
	var recipe:=plan(world,original)
	var groups:={}
	for item in recipe:
		if not groups.has(item.variant):groups[item.variant]=[]
		groups[item.variant].append(item.pose)
	for id:int in groups:
		var mesh:Mesh=_rock(id)
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=mesh
		mm.instance_count=groups[id].size()
		for i in mm.instance_count:mm.set_instance_transform(i,groups[id][i])
		var node:=MultiMeshInstance3D.new()
		node.name='IslandRock_%d'%id
		node.multimesh=mm
		node.material_override=rock_mat
		holder.add_child(node)
	holder.set_meta('island_rock_count',recipe.size())
	holder.set_meta('island_rock_recipe',recipe)
	world.add_child(holder)
	return true
