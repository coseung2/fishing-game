extends "res://tools/CheckedTree.gd"
## CI: (?m)^TIDAL_WORKS_GEOMETRY_TRIAL: [1-9]\d* checks, 0 failures$
## Exercise the production hull and walkway paths with current, omitted and
## partially present CPU parts; never write real bake files or keep Resources.
const Maps=preload("res://maps/MapCatalog.gd")
const Baked=preload("res://maps/Baked.gd")
const Works=preload("res://maps/photoreal/TidalWorks.gd")
const Mud=preload("res://maps/photoreal/TidalMud.gd")
const Shape=preload("res://maps/photoreal/TidalShape.gd")
var checks:=0
var failures:=0
func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",why)
func digest(value:Variant)->String:
	var h:=HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes(value))
	return h.finish().hex_encode()
func describe_mesh(mesh:Mesh)->Array:
	var out:Array=[]
	for i in mesh.get_surface_count():
		out.append([mesh.surface_get_arrays(i),mesh.surface_get_format(i) if mesh is ArrayMesh else 0])
	return out
func snap(n:Node,rows:Array)->void:
	var d:Array=[n.get_class()]
	if n is Node3D:d.append(n.transform)
	if n is GeometryInstance3D:d.append([n.cast_shadow,n.gi_mode,n.layers,n.visibility_range_begin,n.visibility_range_end])
	if n is MeshInstance3D:d.append(digest(describe_mesh(n.mesh)))
	if n is MultiMeshInstance3D:d.append([n.multimesh.instance_count,digest(describe_mesh(n.multimesh.mesh)),n.get_meta("laid",[])])
	if n is CollisionShape3D:d.append([n.disabled,n.shape.get_class(),n.shape.size if n.shape is BoxShape3D else Vector3.ZERO])
	rows.append(d)
	for child in n.get_children():snap(child,rows)
func build_with(parts:Dictionary,recording:bool)->Dictionary:
	Baked.recording=recording
	Mud._under=PackedByteArray()
	var w=Maps.create("tidal_flat")
	w.scanned=true
	w.bake=Baked.new()
	w.bake.parts=parts
	var mat:=StandardMaterial3D.new()
	Works._boat(w,Vector3(1,2,3),Vector3(0,.6,.11),7.4,2.25,1.02,mat,mat,mat,.042)
	Works._boat(w,Vector3(10,2,3),Vector3(-.03,2.9,-.10),5.2,1.65,.66,mat,mat,mat,.032)
	Works._walk(w)
	var rows:Array=[]
	snap(w,rows)
	var result:Dictionary={"structure":digest(rows),"mud":digest(Mud._under),"mud_marked": not Mud._under.is_empty() and Mud._under.count(0)<Mud._under.size(),"parts":w.bake.parts}
	# This scoped fixture does not call weather(), which normally owns these.
	for pending: Node in [w.mirror,w.reflection,w.sun]:
		if pending.get_parent()==null: pending.free()
	w.free()
	Baked.recording=false
	Mud._under=PackedByteArray()
	return result
func _initialize()->void:
	run.call_deferred()
func run()->void:
	# Existing shape data determines post height. Use the official per-map
	# part but do not require a new geometry part to exist in it yet.
	var old:=Baked.read("tidal_flat")
	check(old.has("runnels_0"),"installed tidal shape part")
	if not old.has("runnels_0"):
		quit(1);return
	Shape.lay(old.runnels_0)
	var fresh:=build_with({},true)
	var parts:Dictionary=bytes_to_var(var_to_bytes(fresh.parts))
	var names: Array=["works_boat_hull_0","works_boat_hull_1","works_boat_hull_2","works_boat_hull_3","works_walk_structure_0"]
	check(parts.size()==names.size(),"five geometry parts")
	for name in names:check(parts.has(name),"record "+name)
	check(fresh.mud_marked,"original mud contacts applied")
	var original_hash:=digest(parts)
	var cases:Array=[parts,{"works_boat_hull_0":parts.get(names[0]),"works_boat_hull_3":parts.get(names[3])},{"works_walk_structure_0":parts.get(names[4])},{}]
	for selection in cases:
		var got:=build_with(selection,false)
		check(got.structure==fresh.structure,"geometry/node/LOD/shape unchanged")
		check(got.mud_marked and got.mud==fresh.mud,"per-world mud mask rebuilt")
		check(digest(parts)==original_hash,"kept arrays unmodified")
	print("TIDAL_WORKS_GEOMETRY_TRIAL: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
