extends SceneTree
const F=preload('res://maps/photoreal/harbour/HarbourFacade.gd')
const H=preload('res://maps/photoreal/Harbour.gd')
const M=preload('res://assets/AquariumMeshes.gd')
var checks:=0
var errors:=0
func _initialize():run.call_deferred()
func ck(ok:bool,msg:String):
	checks+=1
	if not ok:
		errors+=1
		printerr(msg)
func verify(mesh:Mesh)->void:
	var faces:PackedVector3Array=mesh.get_faces()
	ck(faces.size()>0 and faces.size()%3==0,'faces')
	for k in range(0,faces.size(),3):
		var a:=faces[k];var b:=faces[k+1];var c:=faces[k+2]
		ck(a.is_finite() and b.is_finite() and c.is_finite() and (b-a).cross(c-a).length()>1e-10,'valid triangles')
func closed_panes(mesh:Mesh,count:int)->void:
	var f:=mesh.get_faces()
	ck(f.size()==count*36,'exact separate pane solids')
	for i in count:
		var edges:Dictionary={}
		var center:=Vector3.ZERO
		for j in 36:center+=f[i*36+j]/36.
		var volume:=0.
		for j in range(0,36,3):
			var a:=f[i*36+j];var b:=f[i*36+j+1];var c:=f[i*36+j+2]
			volume-=(a-center).dot((b-center).cross(c-center))/6.
			for pair:Array in [[a,b],[b,c],[c,a]]:
				var x:=str(Vector3i((pair[0]*1000000.).round()))
				var y:=str(Vector3i((pair[1]*1000000.).round()))
				var key:=x+'|'+y if x<y else y+'|'+x
				edges[key]=edges.get(key,Vector2i.ZERO)+Vector2i(1,1 if x<y else -1)
		ck(volume>0.,'positive solid pane volume')
		for paired in edges.values():ck(paired==Vector2i(2,0),'closed opposed pane edges')
func run():
	var t:Dictionary={}
	for id:String in ['glass','frame','seal','wall','trim','steel','shutter','pipe','oxide']:t[id]=M.surface()
	F.window(t,Transform3D.IDENTITY,0.,0.,.95,2.25,1.5,2.5,3.5,360,0,0,0,true)
	var pane:=M.finish(t.glass)
	var bounds:=pane.get_aabb()
	ck(bounds.position.z>3.29 and bounds.end.z<3.32,'window actual recess')
	ck(pane.get_faces().size()==72,'two separate thick panes')
	verify(pane)
	closed_panes(pane,2)
	var mat:=F.glazing()
	ck(mat.vertex_color_use_as_albedo and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and mat.roughness<.3,'opaque reflective glazing')
	var colors:PackedColorArray=pane.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var seen:Dictionary={}
	for c in colors:seen[c]=true
	ck(seen.size()==2,'distinct pane tints')
	var frame:=M.finish(t.frame)
	ck(frame.get_aabb().end.z>3.5,'actual front drip trim')
	verify(frame)
	var parent:=Node3D.new()
	root.add_child(parent)
	H._boat_windows(parent,1.8,2.82,71,F.frame_material())
	ck(parent.get_child_count()==3,'three separated mesh/material groups')
	var glass:=parent.get_node('WheelhouseGlazing') as MeshInstance3D
	ck(glass.mesh.get_faces().size()==360,'ten real wheelhouse pane solids')
	closed_panes(glass.mesh,10)
	for n:MeshInstance3D in parent.get_children():verify(n.mesh)
	ck(glass.material_override.vertex_color_use_as_albedo,'boat glass tint')
	ck(parent.get_node('WheelhouseGaskets').material_override.roughness>.8,'matte gaskets')
	print('FACADE_TRIAL checks=',checks,' errors=',errors,' windowBounds=',bounds,' boatGlassFaces=',glass.mesh.get_faces().size(),' boatBounds=',glass.mesh.get_aabb())
	parent.queue_free()
	quit(1 if errors else 0)
