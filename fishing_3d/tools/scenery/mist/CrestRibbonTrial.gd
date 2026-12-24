extends 'res://tools/scenery/mist/GraniteLandformTrial.gd'
const Cliff=preload('res://maps/photoreal/mist/MistWaterfallCliff.gd')
func _geometry(node:MeshInstance3D)->Array:
	var ar:Array=node.mesh.surface_get_arrays(0)
	var v:PackedVector3Array=ar[Mesh.ARRAY_VERTEX]
	var uv:PackedVector2Array=ar[Mesh.ARRAY_TEX_UV]
	var ix:PackedInt32Array=ar[Mesh.ARRAY_INDEX]
	var out:Array=[]
	for i in ix.size():out.append([v[ix[i]],uv[ix[i]]])
	return out
func _hits(nodes:Array,eye:Vector3)->int:
	var basis:=Basis.from_euler(Vector3(deg_to_rad(4.),deg_to_rad(24.),0.))
	var f:=tan(deg_to_rad(70.)*.5)
	var count:=0
	var rows:Array=[]
	for n in nodes:rows.append(_geometry(n))
	for y in range(492,511,3):
		for x in range(400,576,8):
			var dir:=basis*Vector3((x-960.)/540.*f,(540.-y)/540.*f,-1.).normalized()
			for row:Array in rows:
				var found:=false
				for i in range(0,row.size(),3):
					if Geometry3D.ray_intersects_triangle(eye,dir,row[i][0],row[i+1][0],row[i+2][0])!=null:
						found=true;break
				count+=int(found)
	return count
func run()->void:
	var w=load('res://maps/MapCatalog.gd').create('mist_valley')
	w.add_child(w.sun);w.add_child(w.reflection);w.reflection.add_child(w.mirror)
	w.scanned=false;w.terrain();w._made=true;root.add_child(w)
	await physics_frame;await physics_frame
	w.scanned=true;w._learn_look();w.dress=preload('res://maps/photoreal/MistWaterPlates.gd').Dress.new(w)
	w._cascade()
	var grid:={}
	Cliff._front_grid(w.get_node('BankFace_falls').mesh,grid)
	Cliff._front_grid(w.get_node('MistGraniteMass').mesh,grid)
	var bodies:int=w.find_children('*','CollisionObject3D',true,false).size()
	var rng:int=w._construction_rng.state
	var land:=var_to_bytes(w._land.mesh.surface_get_arrays(0))
	var start:int=w.get_child_count()
	var before:=Cliff.water(w,grid,w.cx(-35.),-35.,7.,false)
	var old:Array=[]
	for i in range(start,w.get_child_count()):old.append(w.get_child(i))
	start=w.get_child_count()
	var after:=Cliff.water(w,grid,w.cx(-35.),-35.,7.,true)
	var candidate:Array=[]
	for i in range(start,w.get_child_count()):candidate.append(w.get_child(i))
	check(before==after and before.size()==3,'water trajectory feet changed')
	check(old.size()==4 and candidate.size()==4,'cascade count changed')
	var unchanged:=0;var altered:=0
	for k in old.size():
		var a:=_geometry(old[k]);var b:=_geometry(candidate[k])
		check(a.size()==b.size(),'triangle count changed')
		for i in range(0,b.size(),3):
			var p:Vector3=b[i][0];var q:Vector3=b[i+1][0];var r:Vector3=b[i+2][0]
			check(p.is_finite() and q.is_finite() and r.is_finite() and (q-p).cross(r-p).length_squared()>1e-10,'degenerate crest face')
			if a[i]==b[i] and a[i+1]==b[i+1] and a[i+2]==b[i+2]:unchanged+=1
			else:
				altered+=1
				check(minf(p.y,minf(q.y,r.y))>=6.0,'changed lower cascade')
		for i in a.size():
			# Below row five, exact positions/UV even along the new seam.
			if a[i][0].y<6.0:check(a[i]==b[i],'downstream position/UV changed')
	check(unchanged>0 and altered>0,'crest split missing')
	check(rng==w._construction_rng.state and bodies==w.find_children('*','CollisionObject3D',true,false).size() and land==var_to_bytes(w._land.mesh.surface_get_arrays(0)),'physics/RNG/terrain changed')
	var eye:=Vector3(8.5,w.drawn_height(8.5,-22.5)+1.62,-22.5)
	var old_hit:=_hits(old,eye);var new_hit:=_hits(candidate,eye)
	print('CREST_RIBBON unchanged_triangles=',unchanged,' altered_triangles=',altered,' flagged_roi_mesh_ray_hits=',old_hit,'->',new_hit,' feet=',after,' eye=',eye)
	check(new_hit>0 and new_hit<old_hit,'no reduction in broad transparent crest geometric overlap')
	print('CrestRibbonTrial checks=',checks,' errors=',failures)
	w.queue_free();await process_frame;quit(1 if failures else 0)
