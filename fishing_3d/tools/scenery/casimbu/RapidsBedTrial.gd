extends SceneTree
## Pinned source/mesh/physical regression. Baseline mode uses exact original
## c2a7 source; candidate mode uses the scoped rapids patch. For real material
## inspection run both with diagnostic forced photoreal, then restore Fidelity.
const Bed=preload("res://maps/photoreal/CasimbuRapidsBed.gd")
var checks:=0
var failures:=0
func _initialize():run.call_deferred()
func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		if failures<=25:printerr("RAPIDS_FAIL ",why)
func digest(v)->String:
	var h:=HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes(v))
	return h.finish().hex_encode()
func colliders(n:Node,xf:Transform3D,out:Array)->void:
	var t:=xf
	if n is Node3D:t=xf*n.transform
	if n is CollisionShape3D and n.shape!=null:
		var sh:Shape3D=n.shape
		var val
		if sh is BoxShape3D:val=sh.size
		elif sh is SphereShape3D:val=sh.radius
		elif sh is CylinderShape3D or sh is CapsuleShape3D:val=[sh.radius,sh.height]
		elif sh is ConcavePolygonShape3D:val=digest(sh.get_faces())
		elif sh is ConvexPolygonShape3D:val=digest(sh.points)
		else:val=sh.get_class()
		out.append(digest([str(sh.get_class()),t,val,n.disabled]))
	for ch in n.get_children():colliders(ch,t,out)
func snapshot(w)->Dictionary:
	var co:Array=[]
	colliders(w,Transform3D.IDENTITY,co)
	co.sort()
	var field:Array=[]
	for z in range(-110,111,2):
		for x in range(-110,111,2):
			field.append([w.height(x,z),w.drawn_height(x,z),w.cast_blocked(Vector3(x,0,z))])
	return {"collision_count":co.size(),"collision_sha":digest(co),"field_sha":digest(field),"field_count":field.size(),"rng":str(w._construction_rng.state),"turtles":digest(w._turtle_support),"snags":digest(w._snags),"walk_radius":w.walk_radius,"wade":w.wade,"spawn":digest(w.spawn())}
func top_at(d:Dictionary,x:float,z:float)->float:
	var u:=clampf((x-float(d.x0))/float(d.dx),0.,float(d.nx)-1.00001)
	var v:=clampf((z-Bed.Z0)/float(d.dz),0.,float(d.nz)-1.00001)
	var i:=floori(u)
	var j:=floori(v)
	var a:float=d.top[j*d.nx+i].y
	var b:float=d.top[j*d.nx+i+1].y
	var c:float=d.top[(j+1)*d.nx+i].y
	var e:float=d.top[(j+1)*d.nx+i+1].y
	var fx:=u-i
	var fz:=v-j
	if fx+fz<=1.:return a*(1.-fx-fz)+b*fx+c*fz
	return e*(fx+fz-1.)+b*(1.-fz)+c*(1.-fx)
func flood(mask:PackedByteArray,nx:int,nz:int,starts:Array,downstream:bool)->int:
	var seen:=PackedByteArray()
	seen.resize(nx*nz)
	var q:=PackedInt32Array()
	for at:int in starts:
		if mask[at]==0 or seen[at]!=0:continue
		q.append(at);seen[at]=1
	var pos:=0
	var count:=0
	while pos<q.size():
		var at:=q[pos];pos+=1
		var i:=at%nx
		var j:=int(at/nx)
		if (j==nz-1 if downstream else i==nx-1):count+=1
		for off:Vector2i in [Vector2i(-1,0),Vector2i(1,0),Vector2i(0,-1),Vector2i(0,1)]:
			var x:=i+off.x
			var y:=j+off.y
			if x<0 or x>=nx or y<0 or y>=nz:continue
			var n:=y*nx+x
			if mask[n]==0 or seen[n]!=0:continue
			seen[n]=1;q.append(n)
	return count
func mesh_checks(w,node:MeshInstance3D,d:Dictionary)->void:
	var actual:Array=node.mesh.surface_get_arrays(0)
	var pts:PackedVector3Array=actual[Mesh.ARRAY_VERTEX]
	var idx:PackedInt32Array=actual[Mesh.ARRAY_INDEX]
	check(pts==d.verts and idx==d.faces,"actual indexed render mesh matches source")
	var volume:=0.
	var edge:={}
	var flat:=0
	for f in range(0,idx.size(),3):
		var a:=idx[f];var b:=idx[f+1];var c:=idx[f+2]
		var p:=pts[a];var q:=pts[b];var r:=pts[c]
		var n:=(r-p).cross(q-p)
		if n.length_squared()<.00000000001:flat+=1
		volume+=p.dot(r.cross(q))/6.
		for e in [Vector2i(a,b),Vector2i(b,c),Vector2i(c,a)]:
			var k:=Vector2i(mini(e.x,e.y),maxi(e.x,e.y))
			edge[k]=int(edge.get(k,0))+1
	check(flat==0,"actual triangles nondegenerate")
	check(volume>0.0,"Godot outward positive closed volume")
	for n in edge.values():check(n==2,"closed indexed edge")
	var max_y:=-999.
	var visible_crest:=-999.
	var exposed:=0
	for p:Vector3 in d.top:
		max_y=maxf(max_y,p.y)
		if p.y>.02 and p.y>w.drawn_height(p.x,p.z)+.025:
			exposed+=1
			visible_crest=maxf(visible_crest,p.y)
			check(maxf(w.height(p.x,p.z),w.drawn_height(p.x,p.z))<-w.wade-.075,"no exposed ledge above reachable original footing")
	check(max_y<=.500001,"max exposed crest .5m")
	check(exposed>1300,"coherent broad exposed shelves, not sparse stepping stones")
	if node.material_override is ShaderMaterial:
		var mat:ShaderMaterial=node.material_override
		check(mat.shader.resource_path.ends_with("WetStone.gdshader"),"actual WornStone river shader")
		for k in ["albedo_scan","normal_scan","arm_scan"]:check(mat.get_shader_parameter(k)!=null,"actual scan "+k)
		check(mat.get_shader_parameter("water_y")==0.0,"still actual water level")
		check(mat.shader.code.contains("tri_normal"),"actual world triplanar")
	else:check(not load("res://maps/Fidelity.gd").photoreal(),"headless material fallback only")
	print("MESH ",pts.size()," vertices ",idx.size()/3," tris volume ",volume," exposed ",exposed," actual visible crest ",visible_crest," all top max ",max_y," closed edges ",edge.size())
func routes(w,d:Dictionary)->void:
	# Four times finer than planning; every top height is interpolated from
	# actual rendered triangles, and original/moved rock top is rastered from
	# their actual transformed triangles at this same fine grid.
	var nx:int=(d.nx-1)*4+1
	var nz:int=(d.nz-1)*4+1
	var dx:float=d.dx/4.
	var dz:float=d.dz/4.
	var x0:float=d.x0
	var rocks:=Bed._rocks(d.transforms,x0,dx,dz,nx,nz)
	var water:=PackedFloat32Array()
	water.resize(nx*nz)
	var dry:=PackedByteArray()
	dry.resize(nx*nz)
	var unsafe:=0
	var exposed_samples:=0
	for j in nz:
		var z:=Bed.Z0+j*dz
		for i in nx:
			var x:=x0+i*dx
			var y:=top_at(d,x,z)
			var base:float=w.drawn_height(x,z)
			var at:=j*nx+i
			water[at]=maxf(maxf(y,base),rocks[at])
			if water[at]>=0.:dry[at]=1
			if y>.02 and y>base+.025:
				exposed_samples+=1
				if maxf(base,w.height(x,z))>=-w.wade-.075:unsafe+=1
	check(unsafe==0,"fine interpolated no visible above-foot geometry on reachable terrain")
	print("FINE exposed above existing ground ",exposed_samples," unsafe ",unsafe)
	var starts:Array=[]
	for j in nz:starts.append(j*nx)
	check(flood(dry,nx,nz,starts,false)==0,"actual dry bank-to-bank flood fill zero")
	for lane in d.routes.size():
		var route:PackedInt32Array=d.routes[lane]
		var mask:=PackedByteArray()
		mask.resize(nx*nz)
		var min_depth:=INF
		var max_depth:=-INF
		var min_width:=INF
		var max_width:=0.
		for at in route:
			var qx:int=(at%int(d.nx))*4
			var qz:int=int(at/int(d.nx))*4
			min_depth=minf(min_depth,-water[qz*nx+qx])
			max_depth=maxf(max_depth,-water[qz*nx+qx])
			var lo:=qx
			var hi:=qx
			while lo>0 and water[qz*nx+lo-1]<-.035:lo-=1
			while hi<nx-1 and water[qz*nx+hi+1]<-.035:hi+=1
			# Sample-centre span, not rounded cell-count area.
			min_width=minf(min_width,(hi-lo)*dx)
			max_width=maxf(max_width,(hi-lo)*dx)
			for oz in range(-5,6):
				for ox in range(-12,13):
					var x:=qx+ox;var z:=qz+oz
					if x<0 or x>=nx or z<0 or z>=nz:continue
					if water[z*nx+x]<-.035:mask[z*nx+x]=1
		starts=[]
		for i in nx:starts.append(i)
		var ends:=flood(mask,nx,nz,starts,true)
		check(ends>0,"actual continuous wet lane %d"%lane)
		check(min_width>=.8-.0001,"actual minimum wet route width %d %.4f"%[lane,min_width])
		check(min_depth>=.145,"actual original-bed water depth >=.15 minus 5mm guard %d %.4f"%[lane,min_depth])
		print("ROUTE ",lane," connected end cells ",ends," wet connected pool width ",min_width,"..",max_width," original water depth ",min_depth,"..",max_depth)
	var foam_vertices:=0
	var foam_dry:=0
	for child in w.get_children():
		if not str(child.name).begins_with("CasimbuRapidsGrooveFoam_"):continue
		var n:MeshInstance3D=child
		var points:PackedVector3Array=n.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for p in points:
			var q:Vector3=n.transform*p
			var ix:=clampi(roundi((q.x-x0)/dx),0,nx-1)
			var iz:=clampi(roundi((q.z-Bed.Z0)/dz),0,nz-1)
			foam_vertices+=1
			if water[iz*nx+ix]>=0.0:foam_dry+=1
	check(foam_dry==0,"actual foam ribbon vertices remain over wet lanes")
	print("FOAM mesh vertices ",foam_vertices," dry ",foam_dry)
	for row:Dictionary in d.foam:
		check(row.width<=.8 and row.width>0.,"groove foam width only")
		check(row.drop or row.lee,"foam actual drop or lee")
		check(row.z>=Bed.Z0 and row.z<=Bed.Z1,"foam scope")
	print("FINE actual raster ",nx,"x",nz," dry crossings 0 expected, foam ",d.foam.size()," movement ",d.movement)
func movement_scope(w,d:Dictionary)->void:
	var meshes:Array=[]
	for k in 6:meshes.append(load("res://maps/photoreal/WornStone.gd").of(k,false))
	var moved_only:Array=[]
	moved_only.resize(d.original.size())
	var unchanged:=0
	var moved:=0
	var omitted:=0
	var outside:=0
	var straddle:=0
	for i in d.original.size():
		if d.transforms[i]==d.original[i]:
			unchanged+=1
			continue
		var old_box:AABB=d.original[i]*meshes[i%6].get_aabb()
		if old_box.position.z<Bed.Z0 or old_box.end.z>Bed.Z1:straddle+=1
		if d.transforms[i]==null:
			omitted+=1
			continue
		moved+=1
		moved_only[i]=d.transforms[i]
		var new_box:AABB=d.transforms[i]*meshes[i%6].get_aabb()
		if new_box.position.z<minf(Bed.Z0,old_box.position.z)-.001 or new_box.end.z>maxf(Bed.Z1,old_box.end.z)+.001:outside+=1
	var nx:int=(d.nx-1)*2+1
	var nz:int=(d.nz-1)*2+1
	var dx:float=d.dx/2.
	var dz:float=d.dz/2.
	var raster:=Bed._rocks(moved_only,d.x0,dx,dz,nx,nz)
	var foot:=0
	for j in nz:
		for i in nx:
			var at:=j*nx+i
			if not is_finite(raster[at]):continue
			var x:float=d.x0+i*dx
			var z:float=Bed.Z0+j*dz
			var base:float=w.height(x,z)
			if base>=-w.wade and raster[at]>base+.02:foot+=1
	check(unchanged+moved+omitted==230,"exact source rock count")
	check(unchanged==d.movement.kept and moved==d.movement.moved and omitted==d.movement.omitted,"exact changed transforms")
	check(outside==0,"no moved rock expands original z footprint beyond approved range")
	check(foot==0,"no moved original piece above reachable terrain")
	print("MOVEMENT unchanged ",unchanged," moved ",moved," omitted ",omitted," outside expansion ",outside," original affected straddling source bounds ",straddle," foot samples ",foot)
func run():
	var args:=OS.get_cmdline_user_args()
	var mode: String=args[0] if args.size()>0 else "candidate"
	var w=load("res://maps/MapCatalog.gd").create("casimbu_riffle")
	w.scanned=true
	var began:=Time.get_ticks_msec()
	w.make()
	var snap:=snapshot(w)
	print("SNAPSHOT ",snap)
	if args.size()>1:
		var f:=FileAccess.open(args[1],FileAccess.WRITE)
		f.store_string(JSON.stringify(snap))
	if mode=="candidate":
		if args.size()>2:
			var old:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[2]))
			for k in old:check(old[k]==snap[k],"baseline unchanged "+k)
		var node:=w.get_node_or_null("CasimbuRapidsRockBed") as MeshInstance3D
		check(node!=null,"actual map rapids candidate present")
		if node!=null:
			var d:Dictionary=node.get_meta("rapids_bed_geometry")
			mesh_checks(w,node,d)
			movement_scope(w,d)
			routes(w,d)
	else:check(w.get_node_or_null("CasimbuRapidsRockBed")==null,"exact original baseline")
	w.free()
	print("RAPIDS CHECKS ",checks," FAIL ",failures," ms ",Time.get_ticks_msec()-began)
	quit(1 if failures else 0)
