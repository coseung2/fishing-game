extends "res://tools/CheckedTree.gd"
## CI: (?m)^WATER_BLOCKS_SCAN: [1-9]\d* checks, 0 failures$
## Synthetic deliberately interrupted scan plus optional real baked Mist
## graph (when Forward+ construction is active). No renderer pose reads.
const Blocks=preload("res://maps/WaterBlocks.gd")
const Catalog=preload("res://maps/MapCatalog.gd")
const Fidelity=preload("res://maps/Fidelity.gd")
const ROCK=preload("res://assets/photoreal/mossy_rock_diff.webp")
const WORLD="""extends Node3D
var slow:=false
func height(_x,_z):
	if slow: OS.delay_usec(80)
	return -3.0
func spawn(): return {"position":Vector3(0,1,12)}
"""
# Dummy renderer's old get_aabb can be empty even when actual authored
# custom bounds exist. Supply those exact CPU bounds in the baseline
# only, so the cursor test reaches its actual far-off requeue path.
# The corrected scan uses its own CPU _near_task, so this hook is unused.
class CpuNearScan:
	extends "res://maps/WaterBlocks.gd"
	func _near(n:MultiMeshInstance3D)->bool:
		var here:=n.global_transform*n.multimesh.custom_aabb
		var far:=Vector2(_from.x-clampf(_from.x,here.position.x,here.end.x),_from.z-clampf(_from.z,here.position.z,here.end.z)).length()
		return far<=REACH and here.end.y>=DEEPEST and here.position.y<=(_from.y+ON_BANK if far<CLOSE else HIGHEST)

var checks:=0
var failures:=0

func _initialize()->void: run.call_deferred()

func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("WATER_BLOCKS_SCAN_FAIL ",label)
	return ok

func batch(field:Node3D,poses:Array)->MultiMeshInstance3D:
	var mesh:=SphereMesh.new()
	mesh.radius=.5
	mesh.height=1.
	var mat:=StandardMaterial3D.new()
	mat.albedo_texture=ROCK
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=mesh
	mm.instance_count=poses.size()
	var bounds:=AABB()
	for i in poses.size():
		var pose:Transform3D=poses[i]
		mm.set_instance_transform(i,pose)
		var box:=pose*mesh.get_aabb()
		bounds=box if i==0 else bounds.merge(box)
	mm.custom_aabb=bounds
	var node:=MultiMeshInstance3D.new()
	node.multimesh=mm
	node.material_override=mat
	Blocks.laid(node,poses)
	field.add_child(node)
	return node

func poses_at(x:float,n:int)->Array:
	var out:Array=[]
	for i in n:out.append(Transform3D(Basis.IDENTITY,Vector3(x+float(i%8)*.5,-1.0,10.+float(i/8)*.5)))
	return out

func cursor_case(script:GDScript)->void:
	var field=script.new()
	root.add_child(field)
	var aa:=poses_at(65.,128)
	var bb:=poses_at(110.,12)
	batch(field,aa)
	batch(field,bb)
	var doomed:=batch(field,poses_at(185.,12))
	var scan=CpuNearScan.new()
	field.add_child(scan)
	scan.gather(field)
	scan.set_process(false)
	scan.finish()
	check(scan.count==0 and scan.ready_all,"all initially distant groups deferred")
	field.slow=true
	scan.near(Vector3(25,1,12))
	scan.set_process(false)
	for i in 100:
		scan._read_on(Time.get_ticks_usec()+1000)
		if scan._queue.size()>0 and scan._queue.size()<aa.size():break
	var partial:int=scan._queue.size()
	check(partial>0 and partial<aa.size() and scan.count==0 and not scan.ready_all,"partial discovery has no fabricated/early colliders")
	check(scan.top(65,10)==-INF and not scan.stands(65,10),"unbuilt ray queries use existing colliders only")
	scan.near(Vector3(95,1,12)) # New closer B must never inherit A's cursor.
	scan.set_process(false)
	field.slow=false
	scan._read_on(Blocks.FOREVER)
	var expected:Dictionary={}
	for t:Transform3D in aa+bb:expected[t.origin]=true
	var actual:Dictionary={}
	for row:Array in scan._queue:
		var at:Vector3=row[1].origin
		actual[at]=int(actual.get(at,0))+1
	var exact:bool=scan._queue.size()==aa.size()+bb.size() and actual.size()==expected.size()
	for at:Vector3 in expected:exact=exact and actual.get(at,0)==1
	print("CURSOR_RECENTER ",JSON.stringify({"partial":partial,"queue":scan._queue.size(),"unique":actual.size(),"expected":expected.size(),"exact":exact}))
	check(exact,"recenter while partially reading gives every A/B pose exactly once")
	scan.finish()
	for i in 3:await physics_frame
	check(scan.count==expected.size() and scan.ready_all and scan.top(110,10)>-INF,"all known nearest solids exist")
	scan.near(Vector3(150,1,12))
	scan.set_process(false)
	doomed.free()
	# Keep the baseline failure bounded too: old finish loops forever at
	# a freed deferred object, whereas corrected work drains normally.
	for i in 8:
		scan._process(1.0/60.0)
		if scan.ready_all:break
	check(scan.count==expected.size() and scan.ready_all,"destroyed deferred group is never made")
	field.free()

func cap_case(script:GDScript)->void:
	var field=script.new()
	root.add_child(field)
	var poses:Array=[]
	for i in Blocks.MOST+5:
		poses.append(Transform3D(Basis.IDENTITY,Vector3(10.+i*.02,-1.,12.)))
	batch(field,poses)
	var scan=CpuNearScan.new()
	field.add_child(scan)
	scan.gather(field)
	scan.set_process(false)
	scan._read_on(Blocks.FOREVER)
	var actual:Dictionary={}
	for row:Array in scan._queue:actual[row[1].origin]=true
	var exact:bool=scan._queue.size()==Blocks.MOST and actual.size()==Blocks.MOST
	for i in Blocks.MOST:exact=exact and actual.has(poses[i].origin)
	check(exact and scan.count==0,"nearest MOST candidates only, no early collider phase")
	field.free()

func actual_mist()->void:
	if not Fidelity.photoreal():return
	var w=Catalog.create("mist_valley")
	root.add_child(w)
	await process_frame
	var rows:Array=w.get_meta("mist_water_plate_report").rows
	var corrected:=0
	var exact:=true
	for n:MultiMeshInstance3D in w.find_children("*","MultiMeshInstance3D",true,false):
		if not String(n.name).begins_with("ScanCover_") or not String(n.name).ends_with("_0"):continue
		var key:=String(n.name).trim_suffix("_0")
		var source:Array=w.dress.plate_sources.get(key,[])
		if source.is_empty() or source.size()==n.multimesh.instance_count:continue
		var expected:Array=[]
		for pose:Transform3D in source:
			var removed:=false
			for row:Dictionary in rows:
				if Vector2(pose.origin.x-row.x,pose.origin.z-row.z).length()<.001:removed=true;break
			if not removed:expected.append(n.transform.affine_inverse()*pose)
		var laid:Variant=n.get_meta(&"laid") if n.has_meta(&"laid") else null
		var match_:bool=laid is Array and laid.size()==expected.size() and expected.size()==n.multimesh.instance_count
		if match_:
			for i in expected.size():match_=match_ and (laid[i] as Transform3D).is_equal_approx(expected[i])
		print("MIST_RETAINED ",JSON.stringify({"group":key,"original":source.size(),"active":n.multimesh.instance_count,"laid":laid.size() if laid is Array else -1,"expected":expected.size(),"match":match_}))
		exact=exact and match_
		corrected+=1
	check(corrected==2 and exact,"actual two Mist replacement groups retain exactly surviving upload transforms")
	w.free()

func run()->void:
	var script:=GDScript.new()
	script.source_code=WORLD
	script.reload()
	await cursor_case(script)
	cap_case(script)
	await actual_mist()
	var src:=FileAccess.get_file_as_string("res://maps/WaterBlocks.gd")
	check(not src.contains("get_instance_transform") and not src.contains(".buffer") and not src.contains("n.get_aabb()"),"no renderer transform, buffer or MultiMesh AABB readback in WaterBlocks")
	print("WATER_BLOCKS_SCAN: %d checks, %d failures"%[checks,failures])
	quit(0 if failures==0 else 1)
