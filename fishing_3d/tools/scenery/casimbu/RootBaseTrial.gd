extends SceneTree
## Actual indexed mesh validation, not just declared profile numbers.
const Trees=preload("res://maps/photoreal/CasimbuTrees.gd")
const Roots=preload("res://maps/photoreal/CasimbuRootBase.gd")
var checks:=0
var failed:=0
func ck(ok:bool,label:String) -> void:
	checks+=1
	if not ok:
		failed+=1
		printerr("ROOT_FAIL ",label)

func section(verts:PackedVector3Array,idx:PackedInt32Array,faces:int,y:float) -> PackedVector2Array:
	var out:=PackedVector2Array()
	for t in faces:
		var a:=verts[idx[t*3]]
		var b:=verts[idx[t*3+1]]
		var c:=verts[idx[t*3+2]]
		for e in [[a,b],[b,c],[c,a]]:
			var p:Vector3=e[0]
			var q:Vector3=e[1]
			if (p.y-y)*(q.y-y)<0.0:
				var at:=p.lerp(q,(y-p.y)/(q.y-p.y))
				out.append(Vector2(at.x,at.z))
	return out

func widths(points:PackedVector2Array)->Array:
	var values:Array[float]=[]
	for i in 8:
		var d:=Vector2(cos(PI*i/8),sin(PI*i/8))
		var low:=INF
		var high:=-INF
		for p in points:
			var v:=p.dot(d)
			low=minf(low,v)
			high=maxf(high,v)
		values.append(high-low)
	return values

func _initialize() -> void:
	var summary:=[]
	var min_ratio:=INF
	var max_ratio:=0.0
	var min_tip:=INF
	var max_tip:=0.0
	var min_socket_margin:=INF
	for tall:bool in [false,true]:
		for variant in 4:
			var sockets:=Trees.attachments(variant,tall)
			for lod in 4:
				var mesh:=Trees._wood(variant,tall,lod)
				ck(mesh!=null and mesh.get_surface_count()==1,"actual mesh")
				if mesh==null:continue
				var data:=mesh.surface_get_arrays(0)
				var verts:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
				var idx:PackedInt32Array=data[Mesh.ARRAY_INDEX]
				var sides:int=[16,12,8,6][lod]
				var trunk_faces:=sides*30
				var root_sides:int=[10,8,6,6][lod]
				var root_rings:=5 if lod<2 else 3
				var root_faces:=2*root_sides*root_rings
				var nroots:=Roots.count(variant,tall)
				var original_faces:=trunk_faces
				for b in Trees._pattern(variant,tall).branches:
					if b.detail==1 and lod>=2:continue
					original_faces+=maxi(4,floori(sides*.5))*6
				ck(idx.size()/3==original_faces,"original trunk/branch face count exact")
				var root_mesh:=Roots.mesh(variant,tall,lod)
				var root_verts:=PackedVector3Array()
				var root_idx:=PackedInt32Array()
				if nroots>0:
					ck(root_mesh!=null,"actual root separate mesh")
					var rd:=root_mesh.surface_get_arrays(0)
					root_verts=rd[Mesh.ARRAY_VERTEX]
					root_idx=rd[Mesh.ARRAY_INDEX]
					ck(root_idx.size()/3==nroots*root_faces,"root triangle count exact")
				var ratios:Array[float]=[]
				for h:float in ([22.,24.5,27.] if tall else [10.,14.,18.]):
					var at_ground:=section(verts,idx,trunk_faces,.4/h)
					var dbh:=section(verts,idx,trunk_faces,1.7/h)
					ck(not at_ground.is_empty() and not dbh.is_empty(),"actual sections")
					if at_ground.is_empty() or dbh.is_empty():continue
					var ground_w:=widths(at_ground)
					var dbh_w:=widths(dbh)
					var ratio:=0.0
					for a in 8:
						ratio+=ground_w[a]/dbh_w[a]
					ratio/=8.
					ratios.append(ratio)
					min_ratio=minf(min_ratio,ratio);max_ratio=maxf(max_ratio,ratio)
					ck(ratio>=1.5 and ratio<=2.0,"diameter ratio %.3f h%.1f variant %d tall %s lod %d"%[ratio,h,variant,tall,lod])
				for k in nroots:
					var f0:=k*root_faces
					var f1:=f0+root_faces
					var root_volume:=0.0
					var edges:Dictionary={}
					var bad_normals:=0
					var low_y:=INF
					var high_y:=-INF
					for f in range(f0,f1):
						var a:=root_verts[root_idx[f*3]]
						var b:=root_verts[root_idx[f*3+1]]
						var c:=root_verts[root_idx[f*3+2]]
						root_volume-=a.dot(b.cross(c))/6.
						ck((b-a).cross(c-a).length_squared()>1.e-18,"root nondegenerate")
						for edge in [[a,b],[b,c],[c,a]]:
							var ka:=str(Vector3i((Vector3(edge[0])*1.e8).round()))
							var kb:=str(Vector3i((Vector3(edge[1])*1.e8).round()))
							var ek:=ka+"|"+kb if ka<kb else kb+"|"+ka
							edges[ek]=edges.get(ek,0)+1
						low_y=minf(low_y,minf(a.y,minf(b.y,c.y)))
						high_y=maxf(high_y,maxf(a.y,maxf(b.y,c.y)))
					ck(root_volume>0.,"actual closed root positive volume")
					for e in edges:ck(edges[e]==2,"actual root manifold edge")
					# End-cap center is the first vertex of last cap; cap is
					# lower than the buried trunk origin in all LODs.
					var end:=root_verts[root_idx[(f1-root_sides)*3]]
					var attach:=root_verts[root_idx[(f1-2*root_sides)*3]]
					ck(end.y<-.04,"root actual tip sunk")
					min_tip=minf(min_tip,-end.y)
					max_tip=maxf(max_tip,-end.y)
					var section_pts:=section(verts,idx,trunk_faces,attach.y)
					var minimum:=INF
					for q in section_pts:minimum=minf(minimum,q.length())
					var margin:=minimum-Vector2(attach.x,attach.z).length()
					min_socket_margin=minf(min_socket_margin,margin)
					ck(margin>.001,"root attachment overlaps trunk core")
				summary.append({"variant":variant,"tall":tall,"lod":lod,"trunk_faces":trunk_faces,"added_root_faces":nroots*root_faces,"root_count":nroots,"total_faces":idx.size()/3,"diameter_ratios":ratios,"leaf_sockets":sockets.size()})
	print("ROOT_BASE_TRIAL checks=",checks," failures=",failed," visible ground/DBH ratio=",min_ratio,"..",max_ratio," root tip normalized depth=",min_tip,"..",max_tip," min socket margin=",min_socket_margin)
	print("ROOT_BASE_JSON ",JSON.stringify({"checks":checks,"failures":failed,"min_ratio":min_ratio,"max_ratio":max_ratio,"min_tip_depth":min_tip,"max_tip_depth":max_tip,"min_socket_margin":min_socket_margin,"variants":summary}))
	quit(1 if failed else 0)
