extends RefCounted
## Static procedural surfaces of the Solbaram map. Only plain arrays are
## retained; nodes, live materials, collision and animation stay with the owner.
const Mesher=preload('res://assets/AquariumMeshes.gd')

# Mesher.finish() indexes and generates tangents before commit. Store its exact
# pre-upload arrays; loading from renderer-compressed normals would round twice.
static func available(place:Node)->bool:
	return place!=null and place.has_method('keep') and place.get('place_id')=='estuary_breakwater' and place.get('bake')!=null

static func surface(place:Node,kind:String,inputs:Array,make:Callable)->ArrayMesh:
	if not available(place):
		return Mesher.finish(make.call())
	var form:=func()->Dictionary:
		var tool:SurfaceTool=make.call()
		tool.index()
		tool.generate_tangents()
		return {'input':inputs,'arrays':tool.commit_to_arrays()}
	var part:Variant=place.keep(kind,form)
	if not part is Dictionary or part.get('input')!=inputs or not arrays_fit(part.get('arrays')):
		return Mesher.finish(make.call())
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,part.arrays)
	return mesh

static func arrays_fit(a:Variant)->bool:
	if not a is Array or a.size()!=Mesh.ARRAY_MAX:return false
	var vs:Variant=a[Mesh.ARRAY_VERTEX]
	if not vs is PackedVector3Array or vs.is_empty():return false
	var n:int=vs.size()
	for pair in [[Mesh.ARRAY_NORMAL,TYPE_PACKED_VECTOR3_ARRAY,n],[Mesh.ARRAY_TANGENT,TYPE_PACKED_FLOAT32_ARRAY,n*4],[Mesh.ARRAY_TEX_UV,TYPE_PACKED_VECTOR2_ARRAY,n]]:
		var data:Variant=a[pair[0]]
		if typeof(data)!=pair[1] or data.size()!=pair[2]:return false
	var colours:Variant=a[Mesh.ARRAY_COLOR]
	if colours!=null and (not colours is PackedColorArray or colours.size()!=n):return false
	var ix:Variant=a[Mesh.ARRAY_INDEX]
	if not ix is PackedInt32Array or ix.is_empty() or ix.size()%3!=0:return false
	for index:int in ix:
		if index<0 or index>=n:return false
	return true

static func put(place:Node3D,key:String,inputs:Array,make:Callable,material:Material,at:=Transform3D.IDENTITY)->MeshInstance3D:
	var n:=MeshInstance3D.new()
	n.mesh=surface(place,key,inputs,make)
	n.material_override=material
	n.transform=at
	n.gi_mode=GeometryInstance3D.GI_MODE_STATIC
	place.add_child(n)
	return n

## Cache a group of geometry-only builders as a unit. No engine objects survive
## the call. The owner still attaches each mesh/material in the original order.
static func group(place:Node,kind:String,inputs:Array,make:Callable,names:Array)->Dictionary:
	var pack:=func()->Dictionary:
		var tools:Dictionary=make.call()
		var rows:={}
		for id in tools:
			var tool:SurfaceTool=tools[id]
			tool.index()
			tool.generate_tangents()
			rows[id]=tool.commit_to_arrays()
		return {'input':inputs,'rows':rows}
	if not available(place):return _group_live(make,names)
	var part:Variant=place.keep(kind,pack)
	if not group_fit(part,inputs,names):
		return _group_live(make,names)
	var meshes:={}
	for id in names:
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,part.rows[id])
		meshes[id]=mesh
	return meshes

static func group_fit(part:Variant,inputs:Array,names:Array)->bool:
	if not part is Dictionary or part.get('input')!=inputs or not part.get('rows') is Dictionary or part.rows.size()!=names.size():return false
	for id in names:
		if not arrays_fit(part.rows.get(id)):return false
	return true

static func install(parent:Node3D,mesh:ArrayMesh,mat:Material,at:=Transform3D.IDENTITY,far:=0.0)->MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.mesh=mesh
	node.material_override=mat
	node.transform=at
	node.gi_mode=GeometryInstance3D.GI_MODE_STATIC
	if far>0.0:node.visibility_range_end=far
	parent.add_child(node)
	return node

static func _group_live(make:Callable,names:Array)->Dictionary:
	var tools:Dictionary=make.call()
	var meshes:={}
	for id in names:meshes[id]=Mesher.finish(tools[id])
	return meshes
