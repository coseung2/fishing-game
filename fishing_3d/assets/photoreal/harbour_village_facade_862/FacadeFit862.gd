extends RefCounted
## Hill-house facades only. This optional helper is loaded by HarbourVillage at
## runtime. It never builds collisions, calls RNG, observes a camera, or touches
## nets/lanes/row 0. Visibility-range selection runs in Godot on the 3D device.
const ImportMemo := preload("res://maps/photoreal/harbour/HarbourImportMemo.gd")
const Village := preload("res://maps/photoreal/harbour/HarbourVillage.gd")
const ROOT := "res://assets/photoreal/harbour_village_facade_862/"
const WALL_SHADER := ROOT + "FacadeWall862.gdshader"
const FITTING_SHADER := ROOT + "FacadeMetal862.gdshader"
const IDS := ["tile_courtyard", "tin_lean_to", "stair_slab", "corner_balcony", "tank_roof"]
const TIERS := ["near","mid","far"]
const CELL := 18.0
const SAFE_NEAR := 10.0
const MID_SPAN := 22.0
const END := 260.0
# The source exporter re-fitted three body meshes slightly differently in X/Z
# per historical body LOD. Roof authored against the far-body frame; map once
# into the matching fixed body frame, then apply the actual house transform.
const ROOF_NEAR_FIT := {
	"tile_courtyard": Vector4(.99643634,.98592530,.01496738,-.02929939),
	"stair_slab": Vector4(.97586865,1.,-.10617792,0.),
	"corner_balcony": Vector4(.97708560,1.,.10655196,0.),
}
var assets: Dictionary = {}
var mounts: Array[Dictionary] = []
var materials: Dictionary = {}
var ready := false

func _fit(id:String, body:String, family:String) -> Transform3D:
	if family=="roof" and body=="near" and ROOF_NEAR_FIT.has(id):
		var f: Vector4 = ROOF_NEAR_FIT[id]
		return Transform3D(Basis.from_scale(Vector3(f.x,1.,f.y)),Vector3(f.z,0.,f.w))
	return Transform3D.IDENTITY

func _key(family:String, id:String, body:String, tier:String) -> String:
	return ("wall_%s_%s_%s" % [id,body,tier]) if family=="wall" else ("%s_%s_%s" % [family,id,tier])

func _read(node:Node, parent:Transform3D, allowed:Array, slices:Array) -> bool:
	var pose:=parent
	if node is Node3D: pose=parent*(node as Node3D).transform
	if not pose.is_finite() or pose.basis.determinant()<=.00001:return false
	if node is MeshInstance3D:
		var mesh:Mesh=(node as MeshInstance3D).mesh
		if mesh==null or mesh.get_surface_count()==0:return false
		for si in mesh.get_surface_count():
			if mesh.surface_get_primitive_type(si)!=Mesh.PRIMITIVE_TRIANGLES:return false
			var mat:=mesh.surface_get_material(si)
			var tag:=mat.resource_name.to_lower() if mat!=null else ""
			if tag not in allowed:return false
			var a:=mesh.surface_get_arrays(si)
			var vs=a[Mesh.ARRAY_VERTEX];var ix=a[Mesh.ARRAY_INDEX]
			if vs==null or vs.size()<3 or ix==null or ix.is_empty() or ix.size()%3!=0:return false
			for attr:int in [Mesh.ARRAY_NORMAL,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_COLOR]:
				if a[attr]==null or a[attr].size()!=vs.size():return false
			# Resource import has already validated indices: keep build-time work
			# bounded. Full finite/normal/index/winding/LOD checks belong in trial.
			slices.append({"tag":tag,"arrays":a,"pose":pose,"tri":int(ix.size()/3)})
	for child:Node in node.get_children():
		if not _read(child,pose,allowed,slices):return false
	return true

func _load_entry(path:String, allowed:Array) -> Dictionary:
	var ps:=load(path) as PackedScene
	if ps==null:return {}
	var root:=ps.instantiate()
	var slices:Array=[]
	if root==null:return {}
	var ok:=_read(root, Transform3D.IDENTITY, allowed, slices)
	root.free()
	if not ok or slices.is_empty():return {}
	var tags:Dictionary={}
	var tri:=0
	var first:=true
	var bb:=AABB()
	for s:Dictionary in slices:
		var a:Array=s.arrays;var p:Transform3D=s.pose
		var vs:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		# Vertex bounds are needed once for the shared logical range centre.
		for v:Vector3 in vs:
			var av:=p*v
			if not av.is_finite():return {}
			if first:bb=AABB(av,Vector3.ZERO);first=false
			else:bb=bb.expand(av)
		tri+=int(s.tri);tags[s.tag]=true
	if tri<=0 or tri>20000:return {}
	for tag:String in allowed:
		if not tags.has(tag):return {}
	return {"slices":slices,"tri":tri,"bb":bb}

func _uniform(sh:Shader, expected:StringName) -> bool:
	if sh==null:return false
	for item:Dictionary in sh.get_shader_uniform_list():
		if StringName(item.get("name",""))==expected:return true
	return false

func prepare(_host) -> bool:
	if ready:return true
	var names:Dictionary={}
	for id:String in IDS:
		for tier:String in TIERS:
			for body:String in ["near","far"]:
				names[_key("wall",id,body,tier)]=["wall_static","wall"]
			for family:String in ["roof","equipment"]:
				names[_key(family,id,"",tier)]=["metal862"] if family=="roof" else ["metal862","paint862"]
	if not ResourceLoader.exists(WALL_SHADER) or not ResourceLoader.exists(FITTING_SHADER):return false
	for key:String in names:
		if not ResourceLoader.exists(ROOT+key+".glb"):return false
	var sh_wall:=load(WALL_SHADER) as Shader
	var sh_fit:=load(FITTING_SHADER) as Shader
	if not _uniform(sh_wall,&"plaster_exposure") or not _uniform(sh_fit,&"exposed_metal"):return false
	var staged:Dictionary={}
	var keep_world:Node=_host.keeper if _host is Village else null
	var stage:Array=[]
	for key:String in names:stage.append(["facade862",ROOT+key+".glb"])
	ImportMemo.prefetch(keep_world,stage)
	for key:String in names:
		var path:=ROOT+key+".glb"
		var allowed:Array=names[key]
		var entry:=ImportMemo.checked(keep_world,"facade862",path,func()->Dictionary: return _load_entry(path,allowed))
		if entry.is_empty():
			ImportMemo.clear_prefetch(keep_world)
			return false
		staged[key]=entry
	ImportMemo.clear_prefetch(keep_world)
	# A mislabeled or half-built kit must not silently disable prior walls.
	for id:String in IDS:
		for family:String in ["wall","roof","equipment"]:
			for body:String in (["near","far"] if family=="wall" else [""]):
				var n:int=staged[_key(family,id,body,"near")].tri
				var m:int=staged[_key(family,id,body,"mid")].tri
				var f:int=staged[_key(family,id,body,"far")].tri
				if not (n>m and m>f and f>0):return false
	var wm:=ShaderMaterial.new();wm.shader=sh_wall
	var mm:=ShaderMaterial.new();mm.shader=sh_fit;mm.set_shader_parameter("exposed_metal",true)
	var pm:=ShaderMaterial.new();pm.shader=sh_fit;pm.set_shader_parameter("exposed_metal",false)
	materials={"wall":wm,"metal862":mm,"paint862":pm}
	assets=staged
	ready=true
	return true

func record(id:String, body:String, pose:Transform3D, paint:Dictionary) -> void:
	if ready:mounts.append({"id":id,"body":body,"pose":pose,"paint":paint})

func _world_bounds(bb:AABB, t:Transform3D) -> AABB:
	# Transform3D * AABB expands all eight corners (not an inverse transform).
	return t * bb

func _cell_info(items:Array) -> Dictionary:
	var first:=true;var bounds:=AABB()
	for h:Dictionary in items:
		for family:String in ["wall","roof","equipment"]:
			var pose:Transform3D=h.pose*_fit(h.id,h.body,family)
			for tier:String in TIERS:
				var bb:AABB=assets[_key(family,h.id,h.body,tier)].bb
				var b:=_world_bounds(bb,pose)
				if first:bounds=b;first=false
				else:bounds=bounds.merge(b)
	return {"center":bounds.get_center(),"volume":bounds,"radius":bounds.size.length()*.5}

func _append_piece(batch, sl:Dictionary, xf:Transform3D, paint:Dictionary) -> void:
	batch.append(sl.arrays,xf*(sl.pose as Transform3D),paint)

# Deterministic ownership variation. Each type always keeps at least one actual
# service installation; the lowest structural hash of each repeated group
# omits its optional outdoor service bundle. Never shift an attachment site.
func _equipment_distribution() -> int:
	var groups:Dictionary={}
	for entry:Dictionary in mounts:
		var p:Vector3=(entry.pose as Transform3D).origin
		entry["service_fit"]=true
		entry["lot_hash"]=Village._hash_mix(862,roundi(p.x*8.),roundi(p.z*8.))
		if not groups.has(entry.id):groups[entry.id]=[]
		(groups[entry.id] as Array).append(entry)
	var installed:=mounts.size()
	for id:String in groups:
		var group:Array=groups[id]
		group.sort_custom(func(a:Dictionary,b:Dictionary)->bool:
			if int(a.lot_hash)!=int(b.lot_hash):return int(a.lot_hash)<int(b.lot_hash)
			var pa:Vector3=(a.pose as Transform3D).origin;var pb:Vector3=(b.pose as Transform3D).origin
			return pa.x<pb.x if pa.x!=pb.x else pa.z<pb.z)
		for j in floori(float(group.size())/3.):
			(group[j] as Dictionary)["service_fit"]=false
			installed-=1
	return installed

# Per-cell per-tier source buffers are fixed by the installed kits and actual
# lot mounts. Recreate the visibility nodes and their materials every visit.
func _surface_rows(items:Array,tier:String,center:Vector3)->Dictionary:
	var buffers:Dictionary={}
	for h:Dictionary in items:
		for family:String in ["wall","roof","equipment"]:
			if family=="equipment" and not h.service_fit:continue
			var xf:=Transform3D(Basis.IDENTITY,-center)*(h.pose as Transform3D)*_fit(h.id,h.body,family)
			for sl:Dictionary in assets[_key(family,h.id,h.body,tier)].slices:
				if sl.tag=="wall_static":continue
				if not buffers.has(sl.tag):buffers[sl.tag]=Village.Batch.new()
				_append_piece(buffers[sl.tag],sl,xf,h.paint if sl.tag=="wall" else {})
	var result:={}
	for tag:String in buffers:
		var b:Village.Batch=buffers[tag]
		var arr:=[];arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX]=b.vertices;arr[Mesh.ARRAY_NORMAL]=b.normals
		arr[Mesh.ARRAY_COLOR]=b.colors;arr[Mesh.ARRAY_TEX_UV]=b.uvs;arr[Mesh.ARRAY_INDEX]=b.indices
		result[tag]=arr
	return result

func _rows_valid(part:Variant,key:Array)->bool:
	if not part is Dictionary or part.get('key')!=key or not part.get('rows') is Dictionary or part.rows.is_empty():return false
	for tag in part.rows:
		if not tag in ['wall','paint862','metal862']:return false
		var arr:Variant=part.rows[tag]
		if not arr is Array or arr.size()!=Mesh.ARRAY_MAX:return false
		var vs:Variant=arr[Mesh.ARRAY_VERTEX]
		if not vs is PackedVector3Array or vs.is_empty():return false
		if not arr[Mesh.ARRAY_NORMAL] is PackedVector3Array or arr[Mesh.ARRAY_NORMAL].size()!=vs.size():return false
		if not arr[Mesh.ARRAY_COLOR] is PackedColorArray or arr[Mesh.ARRAY_COLOR].size()!=vs.size():return false
		if not arr[Mesh.ARRAY_TEX_UV] is PackedVector2Array or arr[Mesh.ARRAY_TEX_UV].size()!=vs.size():return false
		var ix:Variant=arr[Mesh.ARRAY_INDEX]
		if not ix is PackedInt32Array or ix.is_empty() or ix.size()%3!=0:return false
		for index:int in ix:
			if index<0 or index>=vs.size():return false
	return true

func seal(world:Node=null) -> Dictionary:
	if not ready or mounts.is_empty():return {}
	var installed:=_equipment_distribution()
	var cached:bool=preload('res://maps/photoreal/harbour/HarbourBake.gd').available(world)
	var source_key:=PackedByteArray()
	if cached:
		var h:=HashingContext.new()
		h.start(HashingContext.HASH_SHA256)
		h.update(var_to_bytes(mounts))
		for key:String in assets:
			h.update(var_to_bytes([key,assets[key]]))
		source_key=h.finish()
	var cells:Dictionary={}
	var static_wall:=Village.Batch.new()
	for h:Dictionary in mounts:
		var p:Vector3=(h.pose as Transform3D).origin
		var k:=Vector2i(floori(p.x/CELL),floori(p.z/CELL))
		if not cells.has(k):cells[k]=[]
		(cells[k] as Array).append(h)
		# The untouched shell occurs once, in the original fourth static batch.
		# Across all three tiers of one source body its triangles are identical;
		# altered panel fragments occur only in the range-switched meshes.
		for sl:Dictionary in assets[_key("wall",h.id,h.body,"near")].slices:
			if sl.tag=="wall_static":_append_piece(static_wall,sl,h.pose,h.paint)
	if static_wall.indices.is_empty():return {}
	var tree:=Node3D.new()
	tree.name="Facade862"
	var levels:Dictionary={"near":0,"mid":0,"far":0}
	var min_near:=INF;var max_near:=0.;var submits_peak_bound:=0;var nodes:=0
	for k:Vector2i in cells:
		var info:=_cell_info(cells[k])
		var center:Vector3=info.center
		var volume:AABB=info.volume
		var local_bounds:=AABB(volume.position-center,volume.size)
		# 10m of any actual part always picks the near authored kit. Hysteresis
		# margins are zero, because independent margins could yield a gap or two
		# coplanar walls. LOD silhouette checks bound the visual transition.
		var near_end:=ceilf(float(info.radius)+SAFE_NEAR+.25)
		var mid_end:=near_end+MID_SPAN
		min_near=minf(min_near,near_end);max_near=maxf(max_near,near_end)
		var cbound:=0
		for tier:String in TIERS:
			var rows:Dictionary
			if cached:
				var key:=[source_key,k,tier,center]
				var make:=func()->Dictionary:return {'key':key,'rows':_surface_rows(cells[k],tier,center)}
				var part:Variant=world.keep('harbour_facade_lod',make)
				rows=part.rows if _rows_valid(part,key) else _surface_rows(cells[k],tier,center)
			else:rows=_surface_rows(cells[k],tier,center)
			var mesh:=ArrayMesh.new()
			var ntri:=0
			for tag:String in ["wall","paint862","metal862"]:
				if not rows.has(tag):continue
				var arr:Array=rows[tag]
				var si:=mesh.get_surface_count()
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
				mesh.surface_set_name(si,tag)
				mesh.surface_set_material(si,materials[tag])
				ntri+=int(arr[Mesh.ARRAY_INDEX].size()/3)
			if mesh.get_surface_count()==0:
				tree.free()
				return {}
			cbound=maxi(cbound,mesh.get_surface_count())
			levels[tier]=int(levels[tier])+ntri
			var mi:=MeshInstance3D.new();mi.mesh=mesh
			mi.name="Facade_%s_%d_%d"%[tier,k.x,k.y]
			mi.position=center;mi.custom_aabb=local_bounds
			mi.visibility_range_begin=0. if tier=="near" else (near_end if tier=="mid" else mid_end)
			mi.visibility_range_end=near_end if tier=="near" else (mid_end if tier=="mid" else END)
			mi.visibility_range_begin_margin=0.;mi.visibility_range_end_margin=0.
			mi.gi_mode=GeometryInstance3D.GI_MODE_STATIC
			mi.set_meta("facade_tier",tier);mi.set_meta("facade_cell",k)
			mi.set_meta("facade_triangles",ntri)
			tree.add_child(mi);nodes+=1
		submits_peak_bound+=cbound
	# Runtime meshes now own the packed arrays; discard imported staging data.
	assets.clear()
	return {"static":static_wall,"detail":tree,"wall_material":materials.wall,"stats":{
		"houses":mounts.size(),"service_fits":installed,"cells":cells.size(),"range_nodes":nodes,
		"triangles_by_tier":levels,"static_wall_triangles":int(static_wall.indices.size()/3),
		"all_cells_active_draw_upper":submits_peak_bound,"near_min":min_near,"near_max":max_near,
		"mid_span":MID_SPAN,"end":END
	}}
