extends RefCounted
## Authored GLB replacement for the two front-row signature buildings only.
## Keep the original _hall() and _village_scan() transforms, signs, RNG and
## collision creation. This helper draws geometry, never collision bodies.
## A false return is atomic: the caller can draw the original procedural model.
const ROOT := "res://assets/photoreal/harbour_fishery/"
const FINISH_SHADER := "res://maps/photoreal/harbour/HarbourFisheryFinish.gdshader"
const GlassShader := preload("res://maps/photoreal/harbour/HarbourBuildingGlass.gdshader")
const TAGS := ["wall", "finish", "metal", "glass", "lit"]
const SPECS := {
	"AuctionHall": {"file":"auction_hall.glb", "size":Vector2(18.4,7.2), "floors":1, "storey":2.91823267936707},
	"Cooperative": {"file":"cooperative.glb", "size":Vector2(9.55829334259033,7.51927042007446), "floors":2, "storey":2.76867246627808},
}


class SurfaceBatch:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	# Build actual world-space triangles, exactly like legacy _fishery_put.
	# Retain vertex colours incl alpha (lighting marker). No helper proxies.
	func append(arrays: Array, pose: Transform3D, skip: Callable = Callable(), tag: String = "") -> bool:
		if pose.basis.determinant() <= .000001:
			return false
		if arrays[Mesh.ARRAY_VERTEX] == null or arrays[Mesh.ARRAY_NORMAL] == null or arrays[Mesh.ARRAY_COLOR] == null:
			return false
		var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var cs: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var ts := PackedVector2Array()
		if arrays[Mesh.ARRAY_TEX_UV] != null:
			ts=arrays[Mesh.ARRAY_TEX_UV]
		if vs.is_empty() or ns.size()!=vs.size() or cs.size()!=vs.size() or (not ts.is_empty() and ts.size()!=vs.size()):
			return false
		var ix := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX]!=null:
			ix=arrays[Mesh.ARRAY_INDEX]
		if ix.is_empty():
			if vs.size()%3!=0:
				return false
			ix.resize(vs.size())
			for i in ix.size(): ix[i]=i
		if ix.size()%3!=0:
			return false
		for j in ix:
			if j<0 or j>=vs.size():
				return false
		var normal_matrix := pose.basis.inverse().transposed()
		var first := vertices.size()
		for i in vs.size():
			var v := pose*vs[i]
			var n := (normal_matrix*ns[i]).normalized()
			var c := cs[i]
			if not v.is_finite() or not n.is_finite() or n.length_squared()<.98:
				return false
			if not is_finite(c.r) or not is_finite(c.g) or not is_finite(c.b) or not is_finite(c.a):
				return false
			vertices.append(v)
			normals.append(n)
			uvs.append(ts[i] if ts.size()==vs.size() else Vector2.ZERO)
			colors.append(c)
		for i in range(0,ix.size(),3):
			var a:=vertices[first+ix[i]]
			var b:=vertices[first+ix[i+1]]
			var c:=vertices[first+ix[i+2]]
			if (b-a).cross(c-a).length_squared()<=1e-15:
				return false
			# Optional owner hook: omit old panes/backs where a deep-room window replaces them.
			if skip.is_valid() and bool(skip.call(tag,(a+b+c)/3.)):
				continue
			indices.append(first+ix[i])
			indices.append(first+ix[i+1])
			indices.append(first+ix[i+2])
		return true

	func as_arrays()->Array:
		var arrays: Array=[]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=vertices
		arrays[Mesh.ARRAY_NORMAL]=normals
		arrays[Mesh.ARRAY_TEX_UV]=uvs
		arrays[Mesh.ARRAY_COLOR]=colors
		arrays[Mesh.ARRAY_INDEX]=indices
		return arrays

	func as_mesh()->ArrayMesh:
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,as_arrays())
		return mesh


static func _collect(node:Node,parent_pose:Transform3D,batches:Dictionary,skip:Callable=Callable())->bool:
	var pose:=parent_pose
	if node is Node3D:
		pose=parent_pose*(node as Node3D).transform
	if node is MeshInstance3D:
		var mesh: ArrayMesh=(node as MeshInstance3D).mesh as ArrayMesh
		if mesh==null:
			return false
		for surface in mesh.get_surface_count():
			if mesh.surface_get_primitive_type(surface)!=Mesh.PRIMITIVE_TRIANGLES:
				return false
			var material:=mesh.surface_get_material(surface)
			var tag:=material.resource_name.to_lower() if material!=null else ""
			if not tag in TAGS:
				tag=mesh.surface_get_name(surface).to_lower()
			if not tag in TAGS:
				push_warning("FisheryModel: invalid material tag "+tag)
				return false
			if not batches.has(tag):
				batches[tag]=SurfaceBatch.new()
			var b:SurfaceBatch=batches[tag]
			if not b.append(mesh.surface_get_arrays(surface),pose,skip,tag):
				push_warning("FisheryModel: invalid mesh data in "+tag)
				return false
	for child in node.get_children():
		if not _collect(child,pose,batches,skip):
			return false
	return true


static func matches(kind:String,size:Vector2,floors:int,storey:float)->bool:
	if not SPECS.has(kind):
		return false
	var spec:Dictionary=SPECS[kind]
	var nominal:Vector2=spec.size
	return size.distance_to(nominal)<.005 and floors==int(spec.floors) and absf(storey-float(spec.storey))<.005


## Preflight both resource and actual triangles. Return batches with identity
## world transform (world-space vertex positions); no nodes are added here.
static func geometry(kind:String,at:Transform3D,size:Vector2,floors:int,storey:float,skip:Callable=Callable())->Dictionary:
	if not matches(kind,size,floors,storey):
		push_warning("FisheryModel: "+kind+" dimensions changed; keeping baseline")
		return {}
	var file:=ROOT+str(SPECS[kind].file)
	if not ResourceLoader.exists(file):
		push_warning("FisheryModel: missing "+file+"; keeping baseline")
		return {}
	var scene:=load(file) as PackedScene
	if scene==null:
		return {}
	var root:=scene.instantiate()
	var batches:Dictionary={}
	var ok:=_collect(root,at,batches,skip)
	root.free()
	if not ok or batches.size()!=TAGS.size():
		return {}
	var tris:=0
	for tag:String in TAGS:
		if not batches.has(tag):
			return {}
		var b:SurfaceBatch=batches[tag]
		if b.indices.is_empty():
			return {}
		tris+=floori(float(b.indices.size())/3.0)
	if tris<=0 or tris>25000:
		push_warning("FisheryModel: "+kind+" exceeds 25k triangles; keeping baseline")
		return {}
	return batches


## Read-only preflight for callers that prepare a window replacement plan
## before place(). True when the footprint matches and the GLB is imported.
static func can_place(kind:String,size:Vector2,floors:int,storey:float)->bool:
	if not matches(kind,size,floors,storey):
		return false
	return ResourceLoader.exists(ROOT+str(SPECS[kind].file))


## Old glazing, frames, blinds and opaque backing cards inside the listed
## openings (from openings()) are dropped so a deep-room insert can take over.
## Wall masonry, sills outside the opening and every other surface stay.
static func strip_filter(strip:Array)->Callable:
	var turns:Array=[]
	for d:Dictionary in strip:
		var tf:Transform3D=d["turn"]
		turns.append([tf.affine_inverse(),d])
	return func(tag:String,p:Vector3)->bool:
		for e:Array in turns:
			var inv:Transform3D=e[0]
			var d:Dictionary=e[1]
			var q:Vector3=inv*p
			var deep:=float(d["deep"])
			var z:=q.z-deep
			var x0:=float(d["x"])-float(d["width"])*.5
			var x1:=float(d["x"])+float(d["width"])*.5
			var y0:=float(d["mid"])-float(d["height"])*.5
			var y1:=float(d["mid"])+float(d["height"])*.5
			if q.x<x0-.08 or q.x>x1+.08 or q.y<y0-.10 or q.y>y1+.03:
				continue
			if tag=="glass":
				if z>-.18 and z<-.115:return true
			elif tag=="metal":
				if z>-.27 and z<-.10:return true
			elif tag=="lit" or tag=="finish":
				var inner:=q.x>x0-.02 and q.x<x1+.02 and q.y>y0-.02 and q.y<y1+.02
				if inner and z>-.72 and z<-.64:return true
				if inner and tag=="finish" and z>-.44 and z<-.32:return true
				if tag=="finish" and z>-.10 and z<.10 and q.x>x0-.07 and q.x<x1+.07 and q.y>y0-.09 and q.y<y0+.02:return true
		return false


static func _material(tag:String,shader:Shader)->Material:
	var material:=ShaderMaterial.new()
	if tag=="glass":
		material.shader=GlassShader
	else:
		material.shader=shader
		# The authored GLBs already use the requested lower vertex brightness.
		# Set role only; don't multiply their colours another time.
		material.set_shader_parameter("material_role",{"wall":0,"finish":1,"metal":2,"lit":3}[tag])
	return material


## Include the actual imported geometry and per-surface tags in the key: the
## same GLB path can be reimported with other vertices or node transforms.
## Resource IDs and material instances aren't stable between boots.
static func _hash_geometry(node:Node,h:HashingContext)->void:
	var desc:Array=[node.get_child_count()]
	if node is Node3D:desc.append(node.transform)
	if node is MeshInstance3D:
		var mesh:=node.mesh as ArrayMesh
		if mesh!=null:
			for i in mesh.get_surface_count():
				var m:=mesh.surface_get_material(i)
				desc.append([mesh.surface_get_primitive_type(i),mesh.surface_get_name(i),m.resource_name.to_lower() if m!=null else '',mesh.surface_get_arrays(i)])
	h.update(var_to_bytes(desc))
	for child in node.get_children():_hash_geometry(child,h)

static func _part_valid(part:Variant,key:PackedByteArray)->bool:
	if not part is Dictionary or part.get('key')!=key or not part.get('surfaces') is Dictionary:return false
	for tag:String in TAGS:
		var a:Variant=part.surfaces.get(tag)
		if not a is Array or a.size()!=Mesh.ARRAY_MAX:return false
		var v:Variant=a[Mesh.ARRAY_VERTEX]
		if not v is PackedVector3Array or v.is_empty():return false
		for pair in [[Mesh.ARRAY_NORMAL,TYPE_PACKED_VECTOR3_ARRAY],[Mesh.ARRAY_TEX_UV,TYPE_PACKED_VECTOR2_ARRAY],[Mesh.ARRAY_COLOR,TYPE_PACKED_COLOR_ARRAY]]:
			var data:Variant=a[pair[0]]
			if typeof(data)!=pair[1] or data.size()!=v.size():return false
		var ix:Variant=a[Mesh.ARRAY_INDEX]
		if not ix is PackedInt32Array or ix.is_empty() or ix.size()%3!=0:return false
		for index:int in ix:
			if index<0 or index>=v.size():return false
	return true

static func _baked_surfaces(world:Node3D,kind:String,at:Transform3D,size:Vector2,floors:int,storey:float,strip:Array)->Dictionary:
	var build:=func()->Dictionary:
		var batches:=geometry(kind,at,size,floors,storey,strip_filter(strip) if not strip.is_empty() else Callable())
		var all:={}
		for tag:String in batches: all[tag]=batches[tag].as_arrays()
		return all
	if not preload('res://maps/photoreal/harbour/HarbourBake.gd').available(world):return build.call()
	if not can_place(kind,size,floors,storey):return {}
	var scene:=load(ROOT+str(SPECS[kind].file)) as PackedScene
	if scene==null:return {}
	var source:=scene.instantiate()
	var h:=HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes([kind,at,size,floors,storey,strip]))
	_hash_geometry(source,h)
	var key:=h.finish()
	source.free()
	var make:=func()->Dictionary:return {'key':key,'surfaces':build.call()}
	var part:Variant=world.keep('harbour_fishery_'+kind,make)
	if not _part_valid(part,key):return build.call()
	return part.surfaces

## Add exactly one visible mesh per finish, no new physics/RNG. Legacy names
## still start Fishery_ and vertices remain world-baked for QA ray probes.
## strip: optional openings (from openings()) whose old panes/backs to omit.
static func place(world:Node3D,kind:String,at:Transform3D,size:Vector2,floors:int,storey:float,strip:Array=[])->bool:
	if not ResourceLoader.exists(FINISH_SHADER):
		return false
	var shader:=load(FINISH_SHADER) as Shader
	if shader==null:
		return false
	var surfaces:=_baked_surfaces(world,kind,at,size,floors,storey,strip)
	if surfaces.is_empty():
		return false
	# Check all resources before adding the first visible node.
	var meshes:Dictionary={}
	for tag:String in TAGS:
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,surfaces[tag])
		if mesh.get_surface_count()!=1:
			return false
		meshes[tag]=mesh
	var tris:=0
	for tag:String in TAGS:
		var node:=MeshInstance3D.new()
		node.name="Fishery_"+kind+"_"+tag
		node.mesh=meshes[tag]
		node.material_override=_material(tag,shader)
		node.gi_mode=GeometryInstance3D.GI_MODE_STATIC
		node.visibility_range_end=260.0
		world.add_child(node)
		tris+=floori(float(surfaces[tag][Mesh.ARRAY_INDEX].size())/3.0)
	world.set_meta("fishery_model_"+kind,{"triangles":tris,"materials":TAGS.size(),"surfaces":TAGS.size()})
	return true


## Exact baseline window lattice for FisheryArchitectureTrial probes.
## It describes actual authored apertures; the geometry trial independently
## ray-tests every position, never creates invisible legacy meshes.
## 'at' is the upper floor's local origin for the hall, ground for cooperative.
static func openings(at:Transform3D,size:Vector2,floors:int,storey:float,kind:int)->Array:
	var result:Array=[]
	for side in 4:
		var long:=size.x if side%2==0 else size.y
		var deep:=(size.y if side%2==0 else size.x)*.5
		var turn:=at*Transform3D(Basis(Vector3.UP,side*PI*.5),Vector3.ZERO)
		var bays:=maxi(2,roundi(long/(2.65 if kind==0 else 2.35)))
		var bay:=long/bays
		for floor_no in floors:
			var low:=floor_no*storey
			for k in bays:
				var x:=-long*.5+(k+.5)*bay
				var wide:=minf(bay-.40,2.25)
				var sill:=.82
				var head:=storey-.52
				if kind==1 and floor_no==0 and side==0:
					sill=.06
					head=storey-.33
				if side%2==1 and k==0 and floor_no==0:
					continue
				var style:=side*19+floor_no*7+k*3+kind
				var mode:="window"
				if kind==1 and floor_no==0 and side==0:
					mode="shop"
				result.append({"turn":turn,"x":x,"mid":low+(sill+head)*.5,"deep":deep,"width":wide,"height":head-sill,"lit":style%4==0,"probe_x":x-wide*.25,"side":side,"floor":floor_no,"bay":k,"style":style,"mode":mode})
	return result


## Original workfloor's two rear service prop envelopes, not extra physics.
static func piloti(at:Transform3D)->Array:
	return [
		{"center":at*Vector3(-5.9,0.,2.48),"size":Vector3(1.65,.97,.74)},
		{"center":at*Vector3(5.9,0.,2.52),"size":Vector3(1.62,1.08,.81)},
	]
