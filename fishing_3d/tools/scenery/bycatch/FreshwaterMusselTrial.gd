extends SceneTree
const Mussel=preload("res://assets/bycatch/FreshwaterMussel.gd")
var checks:=0
var failures:=0
func ck(ok:bool,msg:String):
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",msg)
func _initialize():run.call_deferred()
func run():
	var reports=[]
	for k in 3:
		for size in [.05,.08,.12]:
			var rig=Mussel.build(k,size)
			ck(rig!=null,"valid");if rig==null:continue
			ck(rig.get_meta("variant")==k and rig.get_meta("size")==size,"metadata")
			var hook:Marker3D=rig.get_node("Hook")
			ck(hook.position==Vector3.ZERO,"root hook")
			var visual:Node3D=rig.get_node("ClosedPairedValves")
			ck(visual.get_child_count()==2,"exact 2 paired valves")
			var tris:=0;var total_vol:=0.;var bounds:=AABB();var nmesh:=0
			var per=[]
			for child:MeshInstance3D in visual.get_children():
				var a:=child.mesh.surface_get_arrays(0)
				var ps:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
				var ns:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
				var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
				var colors:PackedColorArray=a[Mesh.ARRAY_COLOR]
				var edges:={}
				var directed:={}
				var rev:=0;var deg:=0;var volume:=0.
				var side:=1. if child.name=="RightValve" else -1.
				ck(ps.has(Vector3.ZERO),"actual hooked vertex in each valve")
				ck(ps.size()==colors.size(),"actual vertex color")
				for p in ps:
					ck(p.z*side>=-1.e-7,"paired valve doesn't cross seam")
				for i in range(0,ix.size(),3):
					var p:=ps[ix[i]];var q:=ps[ix[i+1]];var r:=ps[ix[i+2]]
					var g:Vector3=(r-p).cross(q-p)
					volume-=p.dot(q.cross(r))/6.
					if g.length_squared()<1.e-20:deg+=1
					if g.dot(ns[ix[i]]+ns[ix[i+1]]+ns[ix[i+2]])<-.0000000001:rev+=1
					for e in [[p,q],[q,r],[r,p]]:
						var x:=str(Vector3i((e[0]*1.e8).round()));var y:=str(Vector3i((e[1]*1.e8).round()))
						var key:=x+"|"+y if x<y else y+"|"+x
						edges[key]=edges.get(key,0)+1
						directed[key]=directed.get(key,0)+(1 if x<y else -1)
				var bad:=0;var inconsistent:=0
				for e in edges:
					if edges[e]!=2:bad+=1
					if directed[e]!=0:inconsistent+=1
				ck(volume>0.,"positive valve")
				ck(deg==0,"degenerate "+str(deg))
				ck(bad==0,"manifold "+str(bad))
				ck(inconsistent==0,"opposite edge direction "+str(inconsistent))
				ck(rev==0,"normals "+str(rev))
				var bb:=child.mesh.get_aabb()
				bounds=bb if nmesh==0 else bounds.merge(bb)
				nmesh+=1;tris+=ix.size()/3;total_vol+=volume
				per.append({"name":str(child.name),"tri":ix.size()/3,"volume":volume,"degenerate":deg,"open":bad,"reverse":rev,"inconsistent":inconsistent})
			ck(tris>=8000 and tris<=25000,"triangle budget")
			ck(absf(bounds.size.x-size)<.00001,"actual shell x "+str(bounds.size.x))
			ck(absf(bounds.end.x)<1.e-7,"all shell behind hook +X")
			ck(bounds.size.y/size>.35 and bounds.size.y/size<.60,"elongate height")
			ck(bounds.size.z/size>.28 and bounds.size.z/size<.42,"paired thickness")
			root.add_child(rig)
			for t in [0.,.1,.4,1.,8.0]:
				for v in [0.,.5,1.]:
					rig.pose(t,v)
					ck(rig.transform==Transform3D.IDENTITY,"root fixed")
					ck(hook.global_position.distance_to(visual.global_transform*Vector3.ZERO)<1.e-8,"hook contact fixed")
			reports.append({"seed":k,"size":size,"triangles":tris,"aabb":str(bounds.size),"volume":total_vol,"valves":per})
			rig.free()
	print("FRESHWATER_MUSSEL_TRIAL ",JSON.stringify({"checks":checks,"failures":failures,"results":reports}))
	quit(1 if failures else 0)
