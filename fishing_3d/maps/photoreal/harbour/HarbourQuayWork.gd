extends RefCounted
## Solbaram's unloading apron only. Existing cart, floatlines, heap nets,
## crate towers, washbasin and anglers' pitches stay where they already are.
const MODEL=preload("res://assets/photoreal/angler/solbaram_work.glb")
const SURFACE=preload("res://maps/photoreal/harbour/HarbourWorkFinish.gdshader")
const Fidelity=preload("res://maps/Fidelity.gd")
## Visual pilot only: disable this individual vehicle if its unblocked footprint
## is not accepted; never add or enlarge a physics obstacle in this patch.
const PREVIEW_LORRY:=false
const HEIGHT:=1.30
const POT_HEIGHT:=[.133,.156,.183] # packed spring centres + both wire radii
# tint, scan, tile/metre, relief, roughness, metallic, scan mix, specular, class
const LOOK:={
	"powder":["abb6af","green_metal_rust",1.6,.09,.40,.16,.14,.43,0],
	"spruce":["57756f","green_metal_rust",1.4,.16,.54,.24,.31,.41,0],
	"steel":["9b9f99","rusty_metal_02",2.3,.17,.53,.75,.30,.45,0],
	"iron":["565a55","rusty_metal_02",2.1,.28,.71,.58,.44,.39,0],
	"rubber":["343631","concrete_wall_006",4.1,.12,.80,.0,.10,.22,0],
	"cord":["536455","concrete_wall_006",6.0,.23,.89,.0,.25,.17,0],
	"twine":["717861","concrete_wall_006",7.2,.26,.88,.0,.26,.17,0],
	"vinyl":["557770","concrete_wall_006",3.0,.07,.49,.0,.12,.36,0],
	"brass":["a49364","rusty_metal_02",3.7,.12,.44,.72,.19,.43,0],
	"foam":["dcd6c4","concrete_wall_006",3.1,.17,.93,.0,.17,.15,1],
	"amber":["d39446","concrete_wall_006",5.1,.13,.23,.03,.11,.49,0],
	"lens":["d1d1ba","concrete_wall_006",4.5,.15,.20,.06,.11,.51,0],
	"crimson":["9c4942","green_metal_rust",2.7,.18,.47,.17,.29,.39,0],
	"canvas":["59604b","concrete_wall_006",7.1,.25,.95,.0,.30,.19,0],
	"bait":["77533f","concrete_wall_006",6.5,.62,.78,.0,.52,.19,0]
}
static func _finish(id:String,scans:Dictionary)->Material:
	if id=="glass":
		var glass:=StandardMaterial3D.new()
		glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		glass.albedo_color=Color(.27,.36,.355,.26)
		glass.roughness=.16
		glass.metallic_specular=.78
		glass.refraction_enabled=true
		glass.refraction_scale=.015
		return glass
	var p:Array=LOOK[id]
	var m:=ShaderMaterial.new();m.shader=SURFACE
	var scan_id:String=p[1]
	if not scans.has(scan_id):scans[scan_id]=Fidelity.scan(scan_id)
	var scan:Dictionary=scans[scan_id]
	if not scan.is_empty():
		for pair in [["scan_color","albedo"],["scan_normal","normal"],["scan_arm","arm"]]:
			m.set_shader_parameter(pair[0],scan[pair[1]])
	m.set_shader_parameter("pigment",Color(p[0]))
	var keys:=["tile","relief","rough","metal","figure","gloss","finish"]
	for j in keys.size():m.set_shader_parameter(keys[j],p[j+2])
	return m
static func _place(by:Dictionary,part:String,x:float,h:float,z:float,yaw:=0.)->void:
	if not by.has(part):by[part]=[]
	by[part].append(Transform3D(Basis(Vector3.UP,yaw),Vector3(x,HEIGHT+h,z)))
static func layout()->Dictionary:
	var a:={}
	# East loading bay, clear of both longitudinal paths and every drain.
	if PREVIEW_LORRY:_place(a,"LightLorry",36.60,0.,40.71,1.535)
	# Four compact piles (5+4+4+3), hard lower hoops supporting the next hoop.
	var stacks:=[[5.39,40.29,5],[6.13,40.44,4],[6.81,40.19,4],[5.88,41.11,3]]
	for i in stacks.size():
		var p:Array=stacks[i];var y:=0.
		for k in int(p[2]):
			var v:=(i+k*2)%3
			_place(a,"Pot%d"%v,p[0]+.013*sin(i+k),y,p[1]+.011*cos(k+.6*i),.71*k+.39*i)
			y+=POT_HEIGHT[v]
	for p in [[31.38,40.58,3,.10],[32.04,40.76,2,-.11],[31.65,41.28,1,-.28]]:
		for j in int(p[2]):
			_place(a,"FoamCrate",p[0],j*.244,p[1],p[3])
			if p[2]!=1:_place(a,"FoamLid",p[0],.196+j*.244,p[1],p[3])
	# A lid on the ground, not a second closed crate hidden inside a stack.
	_place(a,"FoamLid",32.26,0.,41.34,.22)
	_place(a,"WashStand",22.81,0.,40.85,-.17)
	# Spare replacement fenders on the end bay; the originals still hang from ropes.
	for q in [[37.45,36.14,3],[38.09,36.40,2]]:
		for j in int(q[2]):
			_place(a,"SpareFender",q[0]+.015*j,j*.186,q[1]-.010*j,j*.47)
	# Tucked beside the quay approach, not in the ramp or on the casting rail.
	_place(a,"BaitPail",4.04,0.,35.15,.27)
	_place(a,"PackedChair",4.19,.003,35.55,.24)
	_place(a,"BaitScatter",4.32,0.,34.97)
	return a
## These finishes contain only fixed scan/LOOK parameters, with no map state.
## Retain the dressed geometry (not any of its scene nodes or placements).
static var _dressed: Dictionary={}

static func _complete(meshes:Dictionary,groups:Dictionary)->bool:
	if meshes.size()!=groups.size():return false
	for part:String in groups:
		if not meshes.has(part):return false
	return true

static func _dressed_meshes(groups:Dictionary)->Dictionary:
	if _complete(_dressed,groups):return _dressed
	# The normal imported scene is also used by tools. Read a private scene
	# instead of duplicating its surfaces (which reads them back from the GPU).
	# Check the actual source identities and subresource paths before dressing.
	var original:=MODEL.instantiate() as Node3D
	var normal:Dictionary={}
	for node:MeshInstance3D in original.find_children("*","MeshInstance3D",true,false):
		if groups.has(String(node.name)):normal[node.mesh]=true
	var owned:=ResourceLoader.load(MODEL.resource_path,"",ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	var catalog:=owned.instantiate() as Node3D if owned!=null else original
	var uses:Dictionary={}
	for node:MeshInstance3D in catalog.find_children("*","MeshInstance3D",true,false):
		if groups.has(String(node.name)):uses[node.mesh]=int(uses.get(node.mesh,0))+1
	var meshes:Dictionary={};var materials:Dictionary={};var scans:Dictionary={}
	var all_private:=owned!=null
	for node:MeshInstance3D in catalog.find_children("*","MeshInstance3D",true,false):
		var shape_name:=String(node.name)
		if not groups.has(shape_name):continue
		var src:=node.mesh as ArrayMesh
		# An external/shared/aliased mesh must keep the old isolated-copy path.
		var private_mesh:bool=owned!=null and src!=null and not normal.has(src) and uses.get(src,0)==1 and src.resource_path.begins_with(MODEL.resource_path+"::")
		all_private=all_private and private_mesh
		var mesh:=src if private_mesh else node.mesh.duplicate(false) as ArrayMesh
		for k in mesh.get_surface_count():
			var source:=mesh.surface_get_material(k)
			var id:=String(source.resource_name)
			if not materials.has(id):materials[id]=_finish(id,scans)
			mesh.surface_set_material(k,materials[id])
		meshes[shape_name]=mesh
	if catalog!=original:catalog.free()
	original.free()
	# Partial/missing models still take the old error path on every call.
	if all_private and _complete(meshes,groups):_dressed=meshes
	return meshes

static func add(apron:MeshInstance3D)->Node3D:
	var root:=Node3D.new();root.name="QuayWorkPockets"
	apron.add_child(root)
	var groups:=layout()
	var meshes:=_dressed_meshes(groups)
	for part:String in groups:
		if not meshes.has(part):
			push_error("QuayWork: imported profile missing: "+part)
			continue
		var poses:Array=groups[part]
		var origin:Vector3=poses[0].origin
		var node:GeometryInstance3D
		if poses.size()==1:
			var one:=MeshInstance3D.new();one.mesh=meshes[part];node=one
			node.transform=apron.transform.affine_inverse()*poses[0]
		else:
			var multi:=MultiMesh.new();multi.transform_format=MultiMesh.TRANSFORM_3D
			multi.mesh=meshes[part];multi.instance_count=poses.size()
			for j in poses.size():
				var local:Transform3D=poses[j];local.origin-=origin;multi.set_instance_transform(j,local)
			var many:=MultiMeshInstance3D.new();many.multimesh=multi;node=many
			node.transform=apron.transform.affine_inverse()*Transform3D(Basis.IDENTITY,origin)
		node.name=part;node.visibility_range_end=110. if part=="LightLorry" else 65.
		node.visibility_range_end_margin=8.;node.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		if part=="BaitScatter":node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(node)
	return root
