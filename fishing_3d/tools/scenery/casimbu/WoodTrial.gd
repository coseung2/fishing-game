extends SceneTree
func _initialize():
	var t=load("res://maps/photoreal/CasimbuTrees.gd")
	if t==null: quit(1); return
	var total=0
	var palm=t._palm_mesh()
	if palm.get_surface_count()!=1: quit(3); return
	for tall in [false,true]:
		for variant in 4:
			var sockets=t.attachments(variant,tall)
			for lod in 4:
				var m=t._wood(variant,tall,lod)
				var d=m.surface_get_arrays(0)
				var verts:PackedVector3Array=d[Mesh.ARRAY_VERTEX]
				var idx:PackedInt32Array=d[Mesh.ARRAY_INDEX]
				var volume=0.0
				var deg=0
				var edges := {}
				for i in range(0,idx.size(),3):
					var a=verts[idx[i]]
					var b=verts[idx[i+1]]
					var c=verts[idx[i+2]]
					volume-=a.dot(b.cross(c))/6
					if (b-a).cross(c-a).length_squared()<1e-18: deg+=1
					for edge in [[a,b],[b,c],[c,a]]:
						var p:=str(Vector3i((edge[0]*1e8).round()))
						var q:=str(Vector3i((edge[1]*1e8).round()))
						var key:=p+"|"+q if p<q else q+"|"+p
						edges[key]=edges.get(key,0)+1
				var irregular:=0
				for e in edges:
					if edges[e]!=2: irregular+=1
				if volume<=0 or deg!=0 or irregular!=0: push_error("BAD volume=%s deg=%s edges=%s"%[volume,deg,irregular]); quit(2);return
				total+=1
				print(tall," ",variant," ",lod,": tri ",idx.size()/3," volume ",volume," sockets ",sockets.size())
	print("PASS ",total)
	quit()
