extends SceneTree
const Base=preload('res://maps/MapBase.gd')
const EYE:=Vector3(-14.,2.6,43.)
const ROI:=Rect2i(1080,518,110,32)
const STEP:=2
var w
var checks:=0
var fail:=0
var closest:Dictionary={}
var camera:=Basis.from_euler(Vector3(deg_to_rad(-3.),deg_to_rad(96.),0.))
func _initialize():run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		fail+=1
		if fail<30:printerr(msg)
func digest(v:Variant)->String:
	var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);h.update(var_to_bytes(v));return h.finish().hex_encode()
func meshes(prefix:String)->Array[MeshInstance3D]:
	var out:Array[MeshInstance3D]=[]
	for n in w.get_children():
		if n is MeshInstance3D and str(n.name).begins_with(prefix):out.append(n)
	out.sort_custom(func(a,b):return str(a.name)<str(b.name));return out
func snapshot()->Dictionary:
	var land:Array=w._land.mesh.surface_get_arrays(0)
	var old:Array=[]
	for n:MeshInstance3D in meshes('SolbaramBeachBoulder_'):
		old.append([str(n.name),n.transform,n.get_meta('source_seed'),n.get_meta('source_size'),n.get_meta('source_anchor'),digest(n.mesh.surface_get_arrays(0))])
	var grid:Array=[];var dry:Array=[];var wet:Array=[]
	for x in range(-105,-44):
		for z in range(30,45):grid.append([w.height(x,z),w.drawn_height(x,z),w.cast_blocked(Vector3(x,0,z))])
		for d:float in [3.4,5.,8.,12.]:dry.append(w.ground_color(x,w.zs(x)+d))
		for d:float in [.4,1.,1.6]:wet.append(w.ground_color(x,w.zs(x)+d))
	return {'geometry':digest([land[Mesh.ARRAY_VERTEX],land[Mesh.ARRAY_NORMAL],land[Mesh.ARRAY_TEX_UV],land[Mesh.ARRAY_INDEX]]),'colors':digest(land[Mesh.ARRAY_COLOR]),'old_count':old.size(),'old_rocks':digest(old),'grid':digest(grid),'dry':digest(dry),'wet':digest(wet),'colliders':w.find_children('*','CollisionObject3D',true,false).size(),'rng':str(w._construction_rng.state),'motion':str(w.motion_rng.state)}
func point(p:Vector3)->Vector3:
	var r:=camera.inverse()*(p-EYE)
	if r.z>=-.05:return Vector3(0.,0.,r.z)
	var f:=540./tan(deg_to_rad(35.));return Vector3(960.+f*r.x/-r.z,540.-f*r.y/-r.z,-r.z)
func ray(p:Vector2)->Vector3:
	var f:=540./tan(deg_to_rad(35.));return (camera*Vector3((p.x-960.)/f,(540.-p.y)/f,-1.)).normalized()
func raster(n:MeshInstance3D,group:int)->void:
	var tf:=Base.within(n,w);var m:=n.mesh
	var nx:=ceili(float(ROI.size.x)/STEP);var ny:=ceili(float(ROI.size.y)/STEP)
	for si in m.get_surface_count():
		var a:=m.surface_get_arrays(si)
		var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
		var ct:=ix.size() if not ix.is_empty() else v.size()
		for i in range(0,ct-2,3):
			var p:=tf*v[ix[i] if not ix.is_empty() else i]
			var q:=tf*v[ix[i+1] if not ix.is_empty() else i+1]
			var r:=tf*v[ix[i+2] if not ix.is_empty() else i+2]
			var s:=point(p);var t:=point(q);var u:=point(r)
			if maxf(s.z,maxf(t.z,u.z))<=0.:continue
			var x0:=0;var x1:=nx-1;var y0:=0;var y1:=ny-1
			if minf(s.z,minf(t.z,u.z))>0.:
				var lo:=Vector2(minf(s.x,minf(t.x,u.x)),minf(s.y,minf(t.y,u.y)))
				var hi:=Vector2(maxf(s.x,maxf(t.x,u.x)),maxf(s.y,maxf(t.y,u.y)))
				if not Rect2(lo,(hi-lo).max(Vector2(.001,.001))).intersects(Rect2(ROI)):continue
				x0=clampi(floori((lo.x-ROI.position.x)/STEP),0,nx-1);x1=clampi(ceili((hi.x-ROI.position.x)/STEP),0,nx-1)
				y0=clampi(floori((lo.y-ROI.position.y)/STEP),0,ny-1);y1=clampi(ceili((hi.y-ROI.position.y)/STEP),0,ny-1)
			for yy in range(y0,y1+1):
				for xx in range(x0,x1+1):
					var at:=Vector2(ROI.position)+Vector2(xx,yy)*STEP+Vector2.ONE
					var dir:=ray(at)
					var hit=Geometry3D.ray_intersects_triangle(EYE,dir,p,q,r)
					if hit==null:continue
					var h:Vector3=hit;var depth:float=(h-EYE).dot(dir);var key:=Vector2i(xx,yy)
					if depth<0.:continue
					if not closest.has(key) or depth<float(closest[key][0]):closest[key]=[depth,group,h]
func verify(n:MeshInstance3D,major:=true)->void:
	var a:=n.mesh.surface_get_arrays(0)
	var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var ns:PackedVector3Array=a[Mesh.ARRAY_NORMAL];var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var edges:Dictionary={};var volume:=0.;var hi:=-INF;var buried:=INF
	for p:Vector3 in v:
		var wp:=n.transform*p;var bed:float=w.drawn_height(wp.x,wp.z)
		hi=maxf(hi,wp.y);buried=minf(buried,wp.y-bed)
		check(bed<=-float(w.wade)-.06 and wp.z<=w.zs(wp.x)-.30,'crest footprint inaccessible wet side')
	for i in range(0,ix.size(),3):
		var p:=v[ix[i]];var q:=v[ix[i+1]];var r:=v[ix[i+2]];var normal:=(r-p).cross(q-p)
		check(normal.length_squared()>1e-15 and normal.dot(ns[ix[i]]+ns[ix[i+1]]+ns[ix[i+2]])>0.,'crest winding/area')
		volume+=p.dot(r.cross(q))/6.
		for pair:Array in [[p,q],[q,r],[r,p]]:
			var lo:=str(Vector3i((pair[0]*100000.).round()));var up:=str(Vector3i((pair[1]*100000.).round()));var forward:=lo<up
			var k:=lo+'|'+up if forward else up+'|'+lo;edges[k]=edges.get(k,Vector2i.ZERO)+Vector2i(1,1 if forward else -1)
	for e:Vector2i in edges.values():check(e==Vector2i(2,0),'crest open/nonmanifold')
	check(volume>0. and buried<=-.05,'crest actual bed-buried volume')
	var swell_bound:float=w.swell*1.35
	if major:check(hi>=1.-.002 and hi<=2.4+.002,'crest top in requested range')
	check(absf(hi-float(n.get_meta('crest_y')))<.002,'actual peak metadata mismatch')
func run()->void:
	var args:=OS.get_cmdline_user_args();var mode:=args[0] if args.size()>0 else 'candidate'
	# Existing TetraStrataTrial uses actual sequence through beach before
	# downstream weather/woods rendering; preserve exact construction input.
	w=load('res://maps/MapCatalog.gd').create('estuary_breakwater')
	w.add_child(w.sun);w.add_child(w.reflection);w.reflection.add_child(w.mirror)
	w.scanned=true;w._learn_look();w._made=true;w.enable_private_construction_rng();w._seed_construction(31337)
	preload('res://assets/Props.gd').bind_place(w)
	w.set_wind(Vector2(-.6,.8),.75)
	w.terrain();root.add_child(w)
	await physics_frame;await physics_frame
	w.process_mode=Node.PROCESS_MODE_DISABLED
	w.breakwater();w.tetrapods();w.lighthouse(Vector3(0,w.DECK,w.HEAD_Z),Color('c8352d'))
	w.east_breakwater();w.quay();w.village();w.beach()
	w.swell=.13 # exact following weather specification; only used for crest bound
	preload('res://assets/Props.gd').release()
	var snap:=snapshot();print('BEACH_SNAPSHOT ',snap)
	if mode=='baseline':
		var f:=FileAccess.open(args[1],FileAccess.WRITE);f.store_string(JSON.stringify(snap))
		w.queue_free();await process_frame;quit();return
	var old:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	for k:String in ['geometry','old_count','old_rocks','grid','dry','colliders','rng','motion']:check(snap[k]==old[k],'baseline invariant '+k)
	check(snap.colors!=old.colors and snap.wet!=old.wet,'wet stripe actually applied')
	var fresh:=meshes('SolbaramBeachCrest_');var report:Dictionary=w.get_meta('solbaram_beach_crests',{})
	print('BEACH_GROUPS ',report)
	check(fresh.size()>=6 and report.count==fresh.size(),'missing irregular groups')
	var cell_counts:Dictionary={}
	for n in fresh:
		verify(n)
		var gi:int=n.get_meta('crest_group')
		var lo:=lerpf(-100.,-14.,float(gi)/3.)
		var hi:=lerpf(-100.,-14.,float(gi+1)/3.)
		check(gi>=0 and gi<3 and n.position.x>=lo and n.position.x<=hi,'world alongshore cell')
		check(not n.has_meta('crest_pixel'),'no camera-dependent placement metadata')
		cell_counts[gi]=cell_counts.get(gi,0)+1
	check(cell_counts.size()>=2,'world shoreline coverage across cells')
	for gi in cell_counts:
		var bounds:=AABB()
		var first:=true
		for n in fresh:
			if n.get_meta('crest_group')!=gi:continue
			for v:Vector3 in n.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				var pt:=n.transform*v
				if first:bounds=AABB(pt,Vector3.ZERO);first=false
				else:bounds=bounds.expand(pt)
		check(bounds.size.x>=4. and bounds.size.x<=9.,'group width 4–9m')
		print('GROUP_BOUNDS ',gi,' ',bounds)
	var chips:=meshes('SolbaramBeachChip_')
	check(chips.size()==report.chips and chips.size()>=4,'chip apron')
	for n in chips:verify(n,false)
	print('BEACH_WORLD cells=',cell_counts)
	raster(w._land,-1)
	for n in meshes('SolbaramBeachBoulder_'):raster(n,-2)
	for n in fresh:raster(n,int(n.get_meta('crest_group')))
	var seen:Dictionary={}
	for h:Array in closest.values():
		if int(h[1])>=0 and h[2].y>w.swell*1.35:seen[h[1]]=seen.get(h[1],0)+1
	# ROI is diagnostic only, not a placement or acceptance criterion.
	print('BEACH_RAYS visible_group_pixels_2px=',seen,' crest_nodes=',fresh.size(),' checks=',checks,' fail=',fail,' (CPU geometry only; RTX pending)')
	w.queue_free();await process_frame;quit(1 if fail else 0)
