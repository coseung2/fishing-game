extends SceneTree
const Civil=preload("res://maps/photoreal/harbour/HarbourQuayCivil.gd")
const Marks=preload("res://maps/photoreal/harbour/HarbourQuayMarks.gd")
const F=preload("res://maps/Fidelity.gd")
var tests:=0
var errors:=0
func _initialize()->void:run.call_deferred()
func check(b:bool,s:String)->void:
	tests+=1
	if not b:
		errors+=1
		if errors<15:printerr(s)
func snapshot(w)->Array:
	var a:Array=[]
	for x in range(-2,43):
		for z in range(34,43):
			a.append([w.drawn_height(float(x),float(z)),w.cast_blocked(Vector3(x,0,z))])
	return a
func run()->void:
	var w=load("res://maps/MapCatalog.gd").create("estuary_breakwater")
	w._made=true
	w.scanned=false
	w.add_child(w.sun);w.add_child(w.reflection);w.reflection.add_child(w.mirror)
	root.add_child(w)
	w.process_mode=Node.PROCESS_MODE_DISABLED
	var baseline:=snapshot(w)
	var original_rng:Array=[w._construction_rng.state,w.motion_rng.state]
	var bodies:int=w.find_children("*","CollisionObject3D",true,false).size()
	var original:=Marks.raster()
	var oldhash:PackedByteArray=original.image.get_data()
	var mat:=Marks.material()
	var apron:MeshInstance3D=w.slab(Transform3D(Basis(),Vector3(20.,1.24,38.)),Vector3(44.,.12,8.),mat,false)
	var original_pose:=apron.transform
	var original_mesh:=var_to_bytes(apron.mesh.surface_get_arrays(0))
	var node:=Civil.add(apron)
	var ar:Array=node.mesh.surface_get_arrays(0)
	var verts:PackedVector3Array=ar[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=ar[Mesh.ARRAY_NORMAL]
	var ix:PackedInt32Array=ar[Mesh.ARRAY_INDEX]
	var volume:=0.
	var ymin:=INF
	var ymax:=-INF
	var counts:=[0,0,0,0]
	for t in range(0,ix.size(),3):
		var a:=verts[ix[t]]
		var b:=verts[ix[t+1]]
		var c:=verts[ix[t+2]]
		var n:=(c-a).cross(b-a)
		check(n.length_squared()>1e-14,"degenerate grate triangle")
		check(n.dot(normals[ix[t]]+normals[ix[t+1]]+normals[ix[t+2]])>0.,"inverted grate triangle")
		volume+=a.dot(c.cross(b))/6.
		for v:Vector3 in [a,b,c]:
			var p:=apron.transform*v
			ymin=minf(ymin,p.y);ymax=maxf(ymax,p.y)
			check(p.is_finite() and p.y>=1.288-1e-5 and p.y<=1.303+1e-5,"grate top or embed out of tolerance")
			check(p.x>-2. and p.x<42. and p.z>34. and p.z<42.,"outside actual apron")
			var inside:=false
			for i in 4:
				if absf(p.x-Civil.DRAIN_X[i])<Civil.SIZE.x*.5+.0001 and absf(p.z-Civil.DRAIN_Z)<Civil.SIZE.y*.5+.0001:
					inside=true;counts[i]+=1
			check(inside,"bar outside intended drain footprints")
	check(volume>0.,"closed components positive volume")
	check(ix.size()/3==4*(4+Civil.N_BARS+2*(Civil.N_BARS+1))*12,"triangle budget")
	for n:int in counts:check(n==counts[0] and n>0,"inconsistent drain geometry")
	check(apron.transform==original_pose and var_to_bytes(apron.mesh.surface_get_arrays(0))==original_mesh,"original slab edited")
	check(w.find_children("*","CollisionObject3D",true,false).size()==bodies,"new collider")
	check(original_rng==[w._construction_rng.state,w.motion_rng.state],"map rng changed")
	check(snapshot(w)==baseline,"height/cast grid changed")
	check(Marks.raster().image.get_data()==oldhash,"old washdown/foot/oil raster changed")
	check(node.material_override is StandardMaterial3D,"grate material absent")
	var iron:=node.material_override as StandardMaterial3D
	check(iron.albedo_texture!=null and iron.normal_texture!=null and iron.roughness_texture!=null and iron.ao_texture!=null,"CC0 metal scan missing")
	check(mat.shader!=null and mat.has_meta("civil_layout") and mat.has_meta("mark_records"),"civil metadata or wear shader missing")
	print("APRON original pose=",original_pose," box=",apron.mesh.size," ground/cast grid=",baseline.size()," colliders=",bodies," map RNG=",original_rng)
	print("DRAINS ",counts," world_y=[",ymin,",",ymax,"] max raised mm=",(ymax-1.30)*1000.," verts=",verts.size()," tris=",ix.size()/3," signed volume=",volume," texture=",iron.albedo_texture!=null)
	print("QuayCivil checks=",tests," errors=",errors," (actual MapBase slab, same exact height/cast functions and headless meshes; GPU unverified)")
	w.queue_free();await process_frame
	quit(1 if errors else 0)
