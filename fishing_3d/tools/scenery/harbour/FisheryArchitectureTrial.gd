extends SceneTree
const F=preload('res://maps/photoreal/harbour/HarbourFacade.gd')
const M=preload('res://assets/AquariumMeshes.gd')
var checks:=0
var fail:=0
func _initialize():run.call_deferred()
func ck(ok:bool,msg:String):
	checks+=1
	if not ok:
		fail+=1
		if fail<30:printerr(msg)
func dh(v:Variant)->String:
	var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);h.update(var_to_bytes(v));return h.finish().hex_encode()
func first(faces:PackedVector3Array,pos:Vector3,dir:Vector3)->float:
	var low:=INF
	for i in range(0,faces.size(),3):
		var p=Geometry3D.ray_intersects_triangle(pos,dir,faces[i],faces[i+1],faces[i+2])
		if p!=null:low=minf(low,(p-pos).dot(dir))
	return low
func faces(w:Node,key:String)->PackedVector3Array:
	if not w.has_node(key):return PackedVector3Array()
	return w.get_node(key).mesh.get_faces()
func inspect(w:Node,kind:String,openings:Array)->void:
	var prefix:='Fishery_'+kind+'_'
	var wall:=faces(w,prefix+'wall')+faces(w,prefix+'tile')
	var seal:=faces(w,prefix+'seal')
	var glass:=faces(w,prefix+'glass')
	var frame:=faces(w,prefix+'frame')
	var lit:=faces(w,prefix+'lit');var interior:=faces(w,prefix+'interior')
	# Authored models group actual geometry in five finishes. Do not manufacture
	# old procedural faces or weaken window-depth probes.
	var new_model:=w.has_meta("fishery_model_"+kind)
	var extra_opaque:=PackedVector3Array()
	if new_model:
		frame=faces(w,prefix+'metal')
		seal=frame
		interior=faces(w,prefix+'finish')
		extra_opaque=interior+lit
		var stats:Dictionary=w.get_meta("fishery_model_"+kind)
		ck(stats.triangles<=25000 and stats.materials<=5,"authored architecture budget "+kind)
	var lit_count:=0;var recess_min:=INF;var recess_max:=-INF;var depth_min:=INF
	for d:Dictionary in openings:
		var tf:Transform3D=d.turn;var deep:float=d.deep
		var o:Vector3=tf*Vector3(d.probe_x,d.mid,deep+.08)
		var dir:Vector3=-tf.basis.z.normalized()
		var wg:=first(wall,o,dir)
		var sg:=first(seal,o,dir)
		var fg:=first(frame,o,dir)
		var gg:=first(glass,o,dir)
		var rg:=gg-.08
		recess_min=minf(recess_min,rg);recess_max=maxf(recess_max,rg)
		ck(rg>.137 and rg<.16,'glass physical recess '+kind)
		ck(wg>.32 and sg>.30 and fg>.30,'true clear masonry opening and no backing seal '+kind)
		if new_model: ck(first(extra_opaque,o,dir)>.32,'authored finish also leaves opening clear '+kind)
		var inside:=first(lit if d.lit else interior,o,dir)
		ck(inside>.67 and inside<.80,'interior panel genuinely behind pane '+kind)
		depth_min=minf(depth_min,inside)
		if d.lit:lit_count+=1
		# A ray through side frame hits front element at ~14 cm behind wall face.
		var frame_o:Vector3=tf*Vector3(d.x+d.width*.5-.027,d.mid,deep+.08)
		var f_depth:=first(frame,frame_o,dir)-.08
		ck(f_depth>.12 and f_depth<.16,'actual frame depth '+kind)
	ck(lit_count>0,'selected room lights visible '+kind)
	print('FISHERY_OPENINGS ',kind,' count=',openings.size(),' lit=',lit_count,' recess=',recess_min,'..',recess_max,' interior_ray_min=',depth_min)
func generic_glazing():
	var t:Dictionary={}
	for id:String in ['glass','frame','seal','wall','trim','steel','shutter','pipe','oxide','arch_band','arch_glass','arch_curtain','arch_lit','arch_stain','arch_tank']:t[id]=M.surface()
	F.window(t,Transform3D.IDENTITY,0.,0.,.95,2.25,1.5,2.5,3.5,0,0,0,0,false)
	var g:=M.finish(t.arch_glass).get_faces()
	var s:=M.finish(t.seal).get_faces()
	var sh:=M.finish(t.arch_lit).get_faces()
	var cu:=M.finish(t.arch_curtain).get_faces()
	var to:=Vector3(0,0,-1)
	var o:=Vector3(.065,1.60,3.58)
	var opaque:=PackedVector3Array()
	for id:String in ['frame','shutter','wall','steel','trim']:
		var ar:Array=t[id].commit_to_arrays()
		if not ar.is_empty() and ar[Mesh.ARRAY_VERTEX]!=null and not ar[Mesh.ARRAY_VERTEX].is_empty():opaque.append_array(M.finish(t[id]).get_faces())
	var a:=first(g,o,to);var b:=first(sh,o,to);var c:=first(s,o,to)
	ck(is_finite(a) and is_finite(b) and a<b and c>b and first(opaque,o,to)>b and first(cu,o,to)>b,'generic lit panel visible through curtain gap')
	var q:=Vector3(-.375,1.60,3.58)
	ck(is_finite(first(cu,q,to)) and first(g,q,to)<first(cu,q,to) and first(s,q,to)>first(cu,q,to) and first(opaque,q,to)>first(cu,q,to),'generic curtain visible behind glass')
	print('FISHERY_GENERIC pane=',a,' lit=',b,' seal=',c)
func run():
	var args:=OS.get_cmdline_user_args()
	var w=load('res://maps/MapCatalog.gd').create('estuary_breakwater')
	w.add_child(w.sun);w.add_child(w.reflection);w.reflection.add_child(w.mirror)
	w.scanned=true;w._learn_look();w._made=true;w.enable_private_construction_rng();w._seed_construction(31337)
	root.add_child(w);w.process_mode=Node.PROCESS_MODE_DISABLED
	w._hall();w._village_scan()
	var coll:Array=[]
	for n in w.find_children('*','CollisionShape3D',true,false):coll.append([n.global_transform,n.shape.size if n.shape is BoxShape3D else n.shape.get_class()])
	var grid:Array=[]
	for x in range(-10,45):
		for z in range(34,75):grid.append([w.height(x,z),w.cast_blocked(Vector3(x,0,z))])
	var snap:Dictionary={'colliders':coll.size(),'physics':dh(coll),'grid':dh(grid),'rng':str(w._construction_rng.state),'motion':str(w.motion_rng.state)}
	print('FISHERY_SNAPSHOT ',snap)
	if args[0]=='base':
		var file:=FileAccess.open(args[1],FileAccess.WRITE);file.store_string(JSON.stringify(snap));file.close()
	else:
		var old:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[1]))
		for key:String in snap:ck(snap[key]==old[key],'baseline invariant '+key)
		ck(w.has_meta('fishery_hall_openings') and w.has_meta('fishery_cooperative_openings'),'two actual dedicated buildings')
		inspect(w,'AuctionHall',w.get_meta('fishery_hall_openings',[]))
		inspect(w,'Cooperative',w.get_meta('fishery_cooperative_openings',[]))
		generic_glazing()
		for row:Dictionary in w.get_meta('fishery_piloti',[]):
			var p:Vector3=row.center;var size:Vector3=row.size
			ck(absf(p.y-1.30)<.0001 and p.z-size.z*.5>43.3 and p.z+size.z*.5<44.65,'rear-only service equipment leaves central piloti corridor')
			for x:float in [9.,13.2,17.4,21.6,25.8]:ck(absf(p.x-x)>size.x*.5+.25,'equipment must clear rear columns')
		var tris:=0;var groups:=0
		for n in w.get_children():
			if not n is MeshInstance3D or not str(n.name).begins_with('Fishery_'):continue
			groups+=1
			var f:PackedVector3Array=n.mesh.get_faces();tris+=f.size()/3
			for i in range(0,f.size(),3):
				var a:=f[i];var b:=f[i+1];var c:=f[i+2]
				ck(a.is_finite() and b.is_finite() and c.is_finite() and (b-a).cross(c-a).length_squared()>1e-15,'finite nondegenerate model tri')
		ck(tris<150000,'architecture budget')
		print('FISHERY_MODEL checks=',checks,' fail=',fail,' groups=',groups,' tris=',tris)
	w.queue_free();await process_frame;quit(1 if fail else 0)
