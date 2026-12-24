extends SceneTree
const Turtle=preload("res://assets/bycatch/Turtle.gd")
var failures:=0
var checks:=0
func ck(ok:bool,msg:String):
	checks+=1
	if not ok: failures+=1;printerr("FAIL ",msg)
func collect(n:Node,out:Array[MeshInstance3D]):
	for c in n.get_children():
		if c is MeshInstance3D:out.append(c)
		collect(c,out)
func _initialize():run.call_deferred()
func run():
	var reports=[]
	var species=["snapping_turtle","red_eared_slider","tracaja"]
	for k in 3:
		for l in [.20,.30,.40]:
			var rig=Turtle.build(k,l)
			ck(rig!=null,"valid build");if rig==null:continue
			root.add_child(rig)
			ck(rig.species==species[k],"species")
			var list:Array[MeshInstance3D]=[];collect(rig,list)
			var tris:=0;var verts:=0;var volumes:=0.;var max_reverse:=0;var bad_edges:=0
			for n in list:
				var a:=n.mesh.surface_get_arrays(0)
				var ps:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
				var ns:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
				var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
				var edges={}
				var vol:=0.;var rev:=0;var deg:=0
				tris+=ix.size()/3;verts+=ps.size()
				for i in range(0,ix.size(),3):
					var p:=ps[ix[i]];var q:=ps[ix[i+1]];var r:=ps[ix[i+2]]
					var g:Vector3=(r-p).cross(q-p)
					vol-=p.dot(q.cross(r))/6.
					if g.length_squared()<1.e-17:deg+=1
					if g.dot(ns[ix[i]]+ns[ix[i+1]]+ns[ix[i+2]])<-.000000001:rev+=1
					for e in [[p,q],[q,r],[r,p]]:
						var a0:=str(Vector3i((e[0]*1.e7).round()));var a1:=str(Vector3i((e[1]*1.e7).round()))
						var s:=a0+"|"+a1 if a0<a1 else a1+"|"+a0
						edges[s]=edges.get(s,0)+1
				var bad:=0
				for e in edges:
					if edges[e]!=2:bad+=1
				ck(vol>0.,str(k)+" "+str(n.name)+" positive")
				ck(deg==0,str(k)+" "+str(n.name)+" degenerate "+str(deg))
				ck(bad==0,str(k)+" "+str(n.name)+" open "+str(bad))
				# At hard fold stations generated smooth frame normals can
				# be oblique, but should never invert actual render faces.
				ck(rev==0,str(k)+" "+str(n.name)+" reverse "+str(rev))
				volumes+=vol;max_reverse=maxi(max_reverse,rev);bad_edges+=bad
			var shell:MeshInstance3D=rig.body_joint.get_node("Carapace")
			var shell_bounds:=shell.mesh.get_aabb()
			ck(absf(shell_bounds.size.x-l)<.0002,"measured shell length")
			ck(tris>=8000 and tris<=25000,"tri budget "+str(tris))
			ck(rig.legs.size()==4 and rig.feet.size()==4,"limbs")
			ck(rig.tail_joint.has_node("Tail"),"tail")
			ck(rig.head_joint.position==Vector3.ZERO,"mouth anchor")
			var hook:Marker3D=rig.get_node("Hook")
			ck(rig.get_meta("variant")==k and absf(float(rig.get_meta("size"))-l)<1.e-8,"variant and size metadata")
			var previous:Transform3D=rig.body_joint.transform
			for lifted in [false,true]:
				rig.set_lifted(lifted)
				for t in [0.,.33,1.,2.9]:
					rig.pose(t,.85)
					ck(rig.position==Vector3.ZERO and rig.head_joint.position==Vector3.ZERO,"pose mouth anchor")
					ck(rig.transform.basis==Basis.IDENTITY,"hook +X unchanged")
					ck(hook.global_position.distance_to(rig.head_joint.global_position)<1.e-7,"hook world position actual mouth")
					for joint in rig.legs:ck(joint.transform.is_finite(),"leg transform")
			ck(rig.body_joint.transform!=previous,"body articulation")
			var pl:MeshInstance3D=rig.body_joint.get_node("Plastron")
			ck((pl.global_transform*pl.mesh.get_aabb().get_center()).y<-.03,"lifted shell below mouth")
			# head geometry starts exactly at the anchor cap centre.
			var head:MeshInstance3D=rig.head_joint.get_node("Head")
			var h:PackedVector3Array=head.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			ck(h.has(Vector3.ZERO),"mouth tip actual vertices")
			reports.append({"species":species[k],"size":l,"triangles":tris,"vertices":verts,"meshes":list.size(),"shell_x":shell_bounds.size.x,"shell_y":shell_bounds.size.y,"shell_z":shell_bounds.size.z,"volume":volumes,"bad_edges":bad_edges,"max_reverse":max_reverse})
			rig.free()
	print("TURTLE_TRIAL ",JSON.stringify({"checks":checks,"failures":failures,"results":reports}))
	quit(1 if failures else 0)
