extends "res://tools/CheckedTree.gd"
## Source Worktree proof, not a substitute for Windows/RTX review.
## --script res://tests/TidalWoodenSkiffTrial.gd -- baseline|candidate /absolute/output.json
const Catalog = preload("res://maps/MapCatalog.gd")
const Shape = preload("res://maps/photoreal/TidalShape.gd")
const Works = preload("res://maps/photoreal/TidalWorks.gd")
var errors: Array[String] = []
var count := 0
func check(ok: bool, what: String):
	count += 1
	if not ok: errors.append(what)

func digest(data: Variant) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes(data))
	return h.finish().hex_encode()

func walk(o: Node, xform: Transform3D, col: Array):
	var acc: Transform3D = xform * o.transform if o is Node3D else xform
	if o is CollisionShape3D:
		var s: Shape3D = o.shape
		var d: Variant = null
		if s is BoxShape3D: d=s.size
		elif s is SphereShape3D: d=s.radius
		elif s is CapsuleShape3D or s is CylinderShape3D: d=[s.radius,s.height]
		elif s is ConcavePolygonShape3D: d=digest(s.get_faces())
		elif s is ConvexPolygonShape3D: d=digest(s.points)
		elif s is HeightMapShape3D: d=[s.map_width,s.map_depth,digest(s.map_data)]
		var par = o.get_parent()
		col.append([s.get_class(),acc,d,o.disabled,par.collision_layer,par.collision_mask])
	for it in o.get_children(): walk(it,acc,col)

func hull_geometry(o:Node, parent_xf: Transform3D, content:Array):
	var xf:Transform3D=parent_xf*o.transform if o is Node3D else parent_xf
	if o is MeshInstance3D:
		var parts: Array=[]
		if o.mesh:
			for i in o.mesh.get_surface_count():
				parts.append(digest(o.mesh.surface_get_arrays(i)))
		content.append([xf,parts])
	for it in o.get_children(): hull_geometry(it,xf,content)

func _initialize(): run.call_deferred()
func run():
	var a:=OS.get_cmdline_user_args()
	if a.size()!=2:
		printerr("expected baseline|candidate and output.json"); quit(2); return
	var candidate:bool=a[0]=="candidate"
	var start:=Time.get_ticks_msec()
	var m=Catalog.create("tidal_flat")
	# Make the exact scanned branch of the real map even on the headless driver.
	m.scanned=true
	m.make()
	root.add_child(m)
	await physics_frame
	print("TIDAL_SKIFF real map built ",Time.get_ticks_msec()-start,"ms")
	var poses=[]; var boats=[]; var other_hashes=[]
	var expected_rot=[Vector3(0,.6,.11),Vector3(.03,1.2,.14),Vector3(-.03,2.9,-.10)]
	var lengths=[7.4,4.6,5.2]
	for k in 3:
		var b:=Shape.berth(k);var ang:Vector3=expected_rot[k]
		var p:=Works._aground(b.x,b.y,ang.y,lengths[k],.20 if k==0 else .13)
		var matches=[]
		for ch in m.get_children():
			if ch is Node3D and ch.position.distance_to(p)<.00005 and ch.rotation.distance_to(ang)<.00005:matches.append(ch)
		check(matches.size()==1,"exactly one boat at berth "+str(k))
		if matches.size()!=1: quit(3); return
		poses.append(matches[0].transform)
		boats.append(matches[0])
		if k!=1:
			var geometry=[];hull_geometry(matches[0],Transform3D.IDENTITY,geometry)
			other_hashes.append(digest(geometry))
	var root_boat:Node3D = boats[1]; var lods=[]
	if candidate:
		check(root_boat.name=="TidalOldWoodenSkiff","berth 1 owns candidate")
		for k in 3:
			var node:=root_boat.get_node_or_null("TidalWoodenSkiff/BoatLOD%d"%k) as MeshInstance3D
			check(node!=null,"imported LOD%d"%k)
			if node==null: continue
			var mesh:=node.mesh;check(mesh.get_surface_count()==1,"single draw per tier")
			var ar:=mesh.surface_get_arrays(0);var tris:int=ar[Mesh.ARRAY_INDEX].size()/3
			check(tris==[13126,8416,4196][k],"triangle budget LOD%d"%k)
			var bounds:=mesh.get_aabb()
			check(bounds.size.distance_to(Vector3(1.45,.56,4.60))<.002,"metric envelope")
			check((bounds.position+Vector3(.725,0,2.30)).length()<.002,"local datum")
			check(node.visibility_range_begin==[0.,17.,40.][k] and node.visibility_range_end==[17.,40.,0.][k],"assigned HLOD")
			var mat:=mesh.surface_get_material(0) as BaseMaterial3D
			check(mat!=null and mat.albedo_texture!=null and mat.normal_enabled and mat.normal_texture!=null and mat.ao_enabled and mat.ao_texture!=null,"imported opaque scanned PBR")
			check(mat!=null and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and not mat.emission_enabled,"opaque, no emission")
			if mat!=null:check(mat.roughness_texture!=null or mat is ORMMaterial3D,"material has independent roughness")
			lods.append([tris,str(bounds),node.visibility_range_begin,node.visibility_range_end])
	# The entire map footprint including both shores, every berth, apron and cast grid.
	var cells=[];var heights:=PackedFloat32Array();var cast:=PackedByteArray()
	for zi in range(-154,43,2):
		for xi in range(-60,61,2):
			heights.append(m.height(xi,zi)); cast.append(1 if m.cast_blocked(Vector3(xi,0,zi)) else 0)
	var cols=[];walk(m,Transform3D.IDENTITY,cols)
	var col_in_boat=[];walk(root_boat,Transform3D.IDENTITY,col_in_boat)
	check(col_in_boat.is_empty(),"existing non-solid berth 1")
	var result={"mode":a[0],"engine":Engine.get_version_info().string,"map":"MapCatalog.create(tidal_flat).make + enter tree, scanned source branch on headless","construction_rng":str(m._construction_rng.state),"motion_rng":str(m.motion_rng.state),"height_n":heights.size(),"cast_n":cast.size(),"height_hash":digest(heights),"cast_hash":digest(cast),"col_count":cols.size(),"col_hash":digest(cols),"boat_transforms":str(poses),"boat_pose_hash":digest(poses),"other_boat_surface_hashes":other_hashes,"new_boat_colliders":col_in_boat.size(),"spawn":str(m.spawn()),"lods":lods,"checks":count,"errors":errors,"elapsed_ms":Time.get_ticks_msec()-start}
	var f:=FileAccess.open(a[1],FileAccess.WRITE); f.store_line(JSON.stringify(result,"  "));f.close()
	print("TIDAL_SKIFF ",a[0]," ",count," checks / ",errors.size()," errors ",errors)
	m.free();quit(0 if errors.is_empty() else 1)
