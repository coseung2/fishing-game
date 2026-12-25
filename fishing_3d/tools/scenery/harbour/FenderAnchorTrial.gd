extends SceneTree
const H=preload('res://maps/photoreal/Harbour.gd')
var checks:=0
var fail:=0
func _initialize():run.call_deferred()
func ck(ok:bool,msg:String):
	checks+=1
	if not ok:
		fail+=1
		if fail<20:printerr(msg)
func run():
	var obj:=Node3D.new();root.add_child(obj)
	var cases:Array=[Transform3D(Basis(Vector3.UP,PI*.5),Vector3(2.72,2.0,-17.0)),Transform3D(Basis(Vector3.UP,PI),Vector3(13.0,1.24,33.97))]
	var mat:=StandardMaterial3D.new()
	for tf:Transform3D in cases:
		var holder:=Node3D.new();obj.add_child(holder)
		H.tyres(holder,[tf],mat)
		var tyres:MultiMeshInstance3D
		var rope:MeshInstance3D
		for node in holder.get_children():
			if node is MultiMeshInstance3D:tyres=node
			elif node is MeshInstance3D:rope=node
		ck(tyres!=null and rope!=null,'actual geometry')
		var rng:=RandomNumberGenerator.new();rng.seed=311
		var drop:=rng.randf_range(.45,.85)
		var hang:=Transform3D(tf.basis*Basis(Vector3.FORWARD,rng.randf_range(-.12,.12)),tf.origin-Vector3.UP*drop+tf.basis.z*.13)
		print("FENDER expected=",hang," actual=",tyres.multimesh.get_instance_transform(0))
		ck(tyres.multimesh.instance_count==1 and tyres.get_meta('fender_source_transforms')[0].is_equal_approx(hang),'tyre original source transform')
		# Dummy renderer returns identity for set_instance_transform, so source
		# pose is checked separately from RTX instance readback.
		if DisplayServer.get_name()!='headless':ck(tyres.multimesh.get_instance_transform(0).is_equal_approx(hang),'actual rendered tyre transform')
		var faces:=rope.mesh.get_faces()
		var top:=-INF;var lowest:=INF;var min_local_z:=INF
		var root_hits:=0;var exterior_hits:=0
		for i in range(0,faces.size(),3):
			ck((faces[i+2]-faces[i]).cross(faces[i+1]-faces[i]).length_squared()>1e-14,'degenerate rope triangles')
		for p in faces:
			var local:=tf.affine_inverse()*p
			top=maxf(top,local.y);lowest=minf(lowest,local.y);min_local_z=minf(min_local_z,local.z)
			if local.z<-.04 and local.y<-.02:root_hits+=1
			if local.z>.04 and local.y<-.02:exterior_hits+=1
		ck(top<-.015 and lowest<-.15,'rope must remain below walk-plane anchor and descend')
		ck(root_hits>0 and exterior_hits>0,'actual embedded and exterior rope vertices')
		print('FENDER_ANCHOR top=',top,' low=',lowest,' embed=',min_local_z,' root=',root_hits,' ext=',exterior_hits,' tris=',faces.size()/3)
	print('FENDER_ANCHOR checks=',checks,' fail=',fail)
	obj.queue_free();await process_frame;quit(1 if fail else 0)
