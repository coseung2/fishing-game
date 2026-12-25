extends SceneTree
const Marks=preload('res://maps/photoreal/harbour/HarbourQuayMarks.gd')
const Gear=preload('res://maps/photoreal/harbour/HarbourDockGear.gd')
var checks:=0
var errors:=0
func _initialize():run.call_deferred()
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		errors+=1
		if errors<15:printerr(msg)
func run():
	var args:=OS.get_cmdline_user_args()
	if args.is_empty():quit(2);return
	var old:=GDScript.new();old.source_code=FileAccess.get_file_as_string(args[0])
	if old.reload()!=OK:quit(2);return
	var prior:Dictionary=old.call('raster')
	var after:=Marks.raster()
	var a:Image=prior.image;var b:Image=after.image
	ck(a.get_size()==b.get_size(),'original raster size')
	ck(after.oil_anchor==prior.oil_anchor and after.oil_anchor==Vector2(20.34,38.15),'actual grease anchor')
	for row in prior.records:ck(after.records.has(row),'original mark record retained')
	ck(after.records.size()==prior.records.size()+6,'only six localized additions')
	var r_changed:=0;var g_changed:=0;var other:=0
	var changed_outside:=0
	var water:Array[Vector3]=[Vector3(16.04,34.65,.56),Vector3(16.46,35.08,.33),Vector3(17.06,38.45,.36),Vector3(17.37,37.99,.24)]
	var oil:Array[Vector3]=[Vector3(20.08,37.97,.080),Vector3(20.52,37.93,.045)]
	var ap:=a.get_data();var bp:=b.get_data()
	for i in range(0,ap.size(),3):
		if ap[i]==bp[i] and ap[i+1]==bp[i+1] and ap[i+2]==bp[i+2]:continue
		var px:=i/3
		var world:=Marks.ORIGIN+(Vector2(px%Marks.PIXELS.x,px/Marks.PIXELS.x)+Vector2.ONE*.5)*Marks.CELL
		if ap[i+2]!=bp[i+2] or ap[i]>bp[i] or ap[i+1]>bp[i+1]:other+=1
		if ap[i]!=bp[i]:
			r_changed+=1
			var near:=false
			for p in water:
				if world.distance_to(Vector2(p.x,p.y))<=p.z*1.41:near=true
			if not near:changed_outside+=1
		if ap[i+1]!=bp[i+1]:
			g_changed+=1
			var near:=false
			for p in oil:
				if world.distance_to(Vector2(p.x,p.y))<=p.z*1.41:near=true
			if not near:changed_outside+=1
		ck(world.x>=-2. and world.x<=42. and world.y>=34. and world.y<=42.,'changed raster off work apron')
	ck(r_changed>0 and g_changed>0 and other==0 and changed_outside==0,'localized non-destructive mark pixels')
	ck(bp==Marks.raster().image.get_data(),'deterministic generated mark image')
	var parent:=Node3D.new()
	root.add_child(parent)
	var post:=Vector3(17.4,1.28,38.5)
	var rope:=Gear.post_coil(parent,post)
	var path:PackedVector3Array=rope.get_meta('rope_path')
	ck(path.size()==113,'wrap and coil sample count')
	for i in 49:
		ck(absf(Vector2(path[i].x-post.x,path[i].z-post.z).length()-.248)<.00001 and path[i].y>=1.308-.000001,'wrap actual post radius/contact')
	for i in range(49,path.size()):ck(absf(path[i].y-1.308)<.00001,'coil ground contact')
	var arrays:=rope.mesh.surface_get_arrays(0)
	var verts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX];var ix:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	var edges:Dictionary={};var volume:=0.;var min_y:=INF;var wrong:=0
	for p in verts:min_y=minf(min_y,p.y)
	for i in range(0,ix.size(),3):
		var p:=verts[ix[i]];var q:=verts[ix[i+1]];var r:=verts[ix[i+2]]
		if (r-p).cross(q-p).length_squared()<=1e-15:wrong+=1
		volume+=p.dot(r.cross(q))/6.
		for pair:Array in [[p,q],[q,r],[r,p]]:
			var x:=str(Vector3i((pair[0]*1e6).round()));var y:=str(Vector3i((pair[1]*1e6).round()))
			var k:=x+'|'+y if x<y else y+'|'+x;edges[k]=edges.get(k,Vector2i.ZERO)+Vector2i(1,1 if x<y else -1)
	for e:Vector2i in edges.values():ck(e==Vector2i(2,0),'rope tube open/reversed edge')
	ck(min_y>=1.30-.0001 and volume>0. and wrong==0,'grounded positive closed rope geometry')
	ck(parent.find_children('*','CollisionObject3D',true,false).is_empty(),'rope adds no collision')
	print('DOCK_APRON R_changed=',r_changed,' G_changed=',g_changed,' outside=',changed_outside,' other=',other,' rope_tris=',ix.size()/3,' min_y=',min_y,' volume=',volume,' checks=',checks,' errors=',errors)
	parent.free();quit(1 if errors else 0)
