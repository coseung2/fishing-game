extends SceneTree
## Isolated native geometry/material gate; full map collision and visual
## checks are separate. Godot 4.6.1 --headless --audio-driver Dummy --script ...
const Sluice := preload('res://maps/photoreal/TidalSluice.gd')
func _initialize() -> void:
	var parent:=Node3D.new()
	var root:=Sluice.build(parent)
	var fails:=0
	var tris:=0
	var wrong:=0
	var degenerate:=0
	var groups:=0
	var edges:= {}
	var multi_edges:= {}
	for child in root.get_children():
		if not child is MeshInstance3D: continue
		groups+=1
		var mesh: Mesh=child.mesh
		var arr: Array=mesh.surface_get_arrays(0)
		var v: PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array=arr[Mesh.ARRAY_NORMAL]
		var ix: PackedInt32Array=arr[Mesh.ARRAY_INDEX]
		var closed_edges:= {}
		for j in range(0,ix.size(),3):
			var a:=ix[j]
			var b:=ix[j+1]
			var c:=ix[j+2]
			var cross: Vector3=(v[b]-v[a]).cross(v[c]-v[a])
			if cross.length_squared()<1e-16: degenerate+=1
			elif cross.dot(n[a]+n[b]+n[c])>1e-9: wrong+=1
			tris+=1
			for pair in [[a,b],[b,c],[c,a]]:
				var p:=str(Vector3i((v[pair[0]]*1e5).round()))
				var q:=str(Vector3i((v[pair[1]]*1e5).round()))
				var key: String=p+'|'+q if p<q else q+'|'+p
				closed_edges[key]=closed_edges.get(key,0)+1
		var open:=0
		var nonmanifold:=0
		for key in closed_edges:
			if closed_edges[key]==1: open+=1
			if closed_edges[key]>2: nonmanifold+=1
		edges[child.name]=open
		multi_edges[child.name]=nonmanifold
		if open!=0 or nonmanifold!=0: fails+=1
		var mat: ShaderMaterial=child.material_override
		if mat==null or mat.get_shader_parameter('scan')==null or mat.get_shader_parameter('scan_normal')==null or mat.get_shader_parameter('scan_arm')==null: fails+=1
		print(child.name,' triangles=',ix.size()/3,' open_edges=',open,' nonmanifold_edges=',nonmanifold,' bounds=',mesh.get_aabb())
	var leaf: MeshInstance3D=root.get_node('RibbedLeaf')
	var box:=leaf.mesh.get_aabb()
	if absf(box.size.x-5.5)>.001 or absf(box.position.y-1.1)>.001 or absf(box.end.y-3.49)>.04: fails+=1
	if groups!=4 or tris<1000 or wrong!=0 or degenerate!=0: fails+=1
	if not root.find_children('*','CollisionObject3D',true,false).is_empty(): fails+=1
	var concrete:=Sluice.concrete()
	if not concrete.get_shader_parameter('gate_concrete'): fails+=1
	print('TIDAL_SLUICE groups=',groups,' tris=',tris,' wrong=',wrong,' degenerate=',degenerate,' open_edges=',edges,' nonmanifold_edges=',multi_edges,' failures=',fails)
	parent.free()
	quit(0 if fails==0 else 1)
