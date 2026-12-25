extends SceneTree
const Sea=preload("res://maps/photoreal/JejuSeaStacks.gd")
var errors: Array[String]=[]
func check(ok: bool, label: String) -> void:
	if not ok: errors.append(label)
func _initialize() -> void:
	var total:=0
	for i in 6:
		var r: float=[3.7,3.7,3.7,3.7,7.2,5.52][i]
		var h: float=[2.7,2.4,2.1,1.8,19.0,12.0][i]
		var sockets: Array = Sea.sockets(i-4) if i>=4 else []
		var got:=Sea._make(Vector2.ZERO,r,h,-4.0 if i>=4 else -3.0,.66 if i>=4 else .35,120+i-4 if i>=4 else 90+i,sockets)
		var verts: PackedVector3Array=got.arrays[Mesh.ARRAY_VERTEX]
		var inds: PackedInt32Array=got.arrays[Mesh.ARRAY_INDEX]
		check(verts.size()==inds.size() and verts.size()>0,"mesh nonempty %d"%i)
		var water_radius:=0.0
		var max_top:=-INF
		var above_radius:=0.0
		var minvol:=INF
		var fragments:=0
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,got.arrays)
		check(mesh.get_surface_count()==1,"ArrayMesh accepted")
		var tri:=inds.size()/3
		total+=tri
		for shell in got.shells:
			if shell.get("fragment",false): fragments+=1
			var points: PackedVector3Array=shell.verts
			var faces: PackedInt32Array=shell.faces
			var edges:={}
			var volume:=0.0
			for p in points:
				max_top=maxf(max_top,p.y)
				if p.y>=0.0: above_radius=maxf(above_radius,Vector2(p.x,p.z).length())
			for k in range(0,faces.size(),3):
				var a:=points[faces[k]]
				var b:=points[faces[k+1]]
				var c:=points[faces[k+2]]
				volume+=a.dot(c.cross(b))/6.0
				check((c-a).cross(b-a).length_squared()>1e-12,"zero triangle")
				for m in 3:
					var u:=faces[k+m]
					var v:=faces[k+(m+1)%3]
					var key:=Vector2i(mini(u,v),maxi(u,v))
					var edge: Vector2i=edges.get(key,Vector2i.ZERO)
					edges[key]=edge+Vector2i(1,1 if u<v else -1)
					var aa:=points[u]
					var bb:=points[v]
					if aa.y==0.0: water_radius=maxf(water_radius,Vector2(aa.x,aa.z).length())
					elif aa.y*bb.y<0.0:
						var p:=aa.lerp(bb,aa.y/(aa.y-bb.y))
						water_radius=maxf(water_radius,Vector2(p.x,p.z).length())
			check(volume>1e-5,"inward or zero volume")
			minvol=minf(minvol,volume)
			for edge in edges.values(): check(edge==Vector2i(2,0),"nonmanifold edge")
		check(absf(max_top-h)<.015,"summit preserved")
		check(fragments>0,"seated fallen fragments")
		check(absf(water_radius-r)<.015,"water radius %d: %.4f/%.4f"%[i,water_radius,r])
		if i<4: check(above_radius<4.6,"visible rock outside cast blocked")
		var worst_socket:=0.0
		for pos: Vector2 in sockets:
			var top:=-INF
			var ray:=Vector3(pos.x,h+4.0,pos.y)
			for shell in got.shells:
				var points: PackedVector3Array=shell.verts
				var faces: PackedInt32Array=shell.faces
				for j in range(0,faces.size(),3):
					var hit=Geometry3D.ray_intersects_triangle(ray,Vector3.DOWN,points[faces[j]],points[faces[j+1]],points[faces[j+2]])
					if hit!=null: top=maxf(top,hit.y)
			worst_socket=maxf(worst_socket,absf(top-h*.9))
			check(absf(top-h*.9)<.035,"pine socket %.4f expected %.4f"%[top,h*.9])
		print("cluster ",i," shells=",got.shells.size()," tris=",tri," radius=",water_radius," above_radius=",above_radius," top=",max_top," volume_min=",minvol," pine_error=",worst_socket," fragments=",fragments)
	check(total<100000,"total triangle budget")
	print("TOTAL ",total," errors ",errors.size())
	for e in errors.slice(0,25): printerr(e)
	quit(0 if errors.is_empty() else 1)
