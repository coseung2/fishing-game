extends 'res://tools/scenery/mist/GraniteLandformTrial.gd'
const Plates=preload('res://maps/photoreal/MistWaterPlates.gd')
const Cover=preload('res://maps/photoreal/ScanCover.gd')
class CaptureDress extends 'res://maps/photoreal/ScanDress.gd':
	var source:Array=[]
	func _spread(id:String,poses:Array,near:float,far:float,shade:=false,hard:=0.)->void:
		if hard==.45:source.append([id,poses.duplicate()])
		super._spread(id,poses,near,far,shade,hard)
func _triangles(mesh:Mesh)->int:
	return mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()/3
func run()->void:
	var w=load('res://maps/MapCatalog.gd').create('mist_valley')
	w.add_child(w.sun);w.add_child(w.reflection);w.reflection.add_child(w.mirror)
	w.scanned=false;w.terrain();w._made=true;root.add_child(w)
	await physics_frame;await physics_frame
	w.scanned=true;w._learn_look()
	var soil=preload('res://maps/photoreal/GroundPatch.gd').new()
	soil._half=100.;soil._step=1.;soil._row=201
	var actual:PackedVector3Array=w._land.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	soil._heights.resize(actual.size())
	for i in actual.size():soil._heights[i]=actual[i].y
	w._soil=soil
	w.dress=CaptureDress.new(w);w.dress.soil=soil
	w.dress._rng.seed=int(w.dress.rows.get('seed',20261222))
	w.dress._boulders()
	var bodies:Array=[];var states:Array=[]
	for n in w.get_children():
		if n is StaticBody3D:
			bodies.append(n)
			var c=n.get_child(0)
			if c is CollisionShape3D and c.shape is BoxShape3D:states.append([n,n.transform,c.shape.size])
	var rng:int=w._construction_rng.state;var drng:int=w.dress._rng.state
	var old:Array=[];var candidate:Array=[];var n:=0;var changed:=0;var delta_tris:=0
	for row:Array in w.dress.source:
		var forms:=Cover.forms(w,row[0])
		for i in row[1].size():
			var pose:Transform3D=row[1][i]
			var bounds:AABB=forms[i%forms.size()][1].get_aabb()
			var a:=Plates.candidate(w,bodies,pose,bounds,old,false)
			var b:=Plates.candidate(w,bodies,pose,bounds,candidate,true)
			n+=1;check(a.status==b.status,'existing replacement decision changed')
			if a.status!='replaced' or b.status!='replaced':continue
			old.append(a.row);candidate.append(b.row)
			check(a.row.size==b.row.size and a.row.x==b.row.x and a.row.z==b.row.z and a.transform==b.transform,'source pose/extent changed')
			if b.row.artifact==0:
				check(var_to_bytes(a.mesh.surface_get_arrays(0))==var_to_bytes(b.mesh.surface_get_arrays(0)),'unrelated rock mesh changed')
				continue
			check(b.row.fractured,'target failed existing collision support gate')
			if not b.row.fractured:continue
			changed+=1;delta_tris+=_triangles(b.mesh)-_triangles(a.mesh)
			var st:=SurfaceTool.new();st.create_from(b.mesh,0);st.index()
			var m:=st.commit()
			var closed:=_closure(m,changed)
			check(closed[0].size()>0 and closed[1]>0.,'invalid target fracture shell')
			var box:AABB=b.mesh.get_aabb();var old_box:AABB=a.mesh.get_aabb()
			check(box.end.y<=old_box.end.y+.081,'target crown rose too far')
			check(box.size.x<=b.row.size.x+.005 and box.size.z<=b.row.size.z+.005,'target footprint expanded')
			print('PLATE_ARTIFACT source=',b.row,' old_AABB=',old_box,' new_AABB=',box,' closed_volume=',closed[1])
	for row:Array in states:check(row[0].transform==row[1] and row[0].get_child(0).shape.size==row[2],'original collider changed')
	check(rng==w._construction_rng.state and drng==w.dress._rng.state,'RNG changed')
	check(changed==2,'exact two source artifacts not corrected')
	print('ArtifactPlateTrial source_count=',n,' original_replaced=',old.size(),' candidate_replaced=',candidate.size(),' corrected=',changed,' added_triangles=',delta_tris,' checks=',checks,' errors=',failures)
	w.dress=null;w._soil=null;soil.free();w.queue_free();await process_frame;quit(1 if failures else 0)
