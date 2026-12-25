extends SceneTree
const Wall=preload('res://maps/photoreal/DryWall.gd')
var failures:=0
var checks:=0
var sizes:=[]
var base_count:=0
var old_tri:=0
var new_tri:=0
var min_burial:=INF
var max_burial:=-INF
var through:=0
var blocked:=0
var fill_tri:=0
var world
func _initialize()->void: call_deferred('run')
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		if failures<20: printerr('DRYWALL_FAIL ',label)
func ground(x:float,z:float)->float:
	if is_instance_valid(world): return world.drawn_height(x,z)
	return 4.+.12*sin(x*.13)+.025*z
func run()->void:
	if "--actual-map" in OS.get_cmdline_user_args():
		world=load("res://maps/MapCatalog.gd").create("jeju_rocks")
		world.scanned=true
		root.add_child(world)
		await process_frame
		await physics_frame
		for seed in [11,23,37]: check(world.has_node("JejuOffshoreIsland_%d"%seed),"integrated island")
		check(world.has_node("JejuBaitBucket"),"integrated bucket")
		print("DRYWALL actual full scanned map built")
	for wall in 5:
		var line:=func(x:float)->float: return 28.+wall*9.+4.*sin(x*.05+wall)+2.*sin(x*.13+wall*2.)
		var open:=func(x:float)->bool:return fposmod(x+17.*wall,30.)<=2.6
		for part in 6:
			var begin:float=-75.+part*25.
			var arr:Array=world.get_node("JejuBatdam_%d_%d"%[wall,part]).mesh.surface_get_arrays(0) if is_instance_valid(world) else Wall.shape_jeju(begin,begin+25.,line,ground,open,300+wall)
			var old:Array=Wall.shape(begin,begin+25.,line,ground,open,300+wall)
			var p:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
			var n:PackedVector3Array=arr[Mesh.ARRAY_NORMAL]
			# Broken faces keep their own corners: a stone is welded back into one
			# shell by place before it is judged. COLOR.r is each stone's own;
			# negative is the dark inner fill behind the face.
			var src_ids:PackedInt32Array=arr[Mesh.ARRAY_INDEX]
			var src_col:PackedColorArray=arr[Mesh.ARRAY_COLOR]
			var stone_ids:=PackedInt32Array()
			for f in range(0,src_ids.size(),3):
				if src_col[src_ids[f]].r<0.:
					fill_tri+=1
					continue
				stone_ids.append_array([src_ids[f],src_ids[f+1],src_ids[f+2]])
			var welded:=weld(p,n,src_col,stone_ids)
			p=welded[0]
			n=welded[1]
			var ids:PackedInt32Array=welded[2]
			old_tri+=floori(old[Mesh.ARRAY_INDEX].size()/3.)
			new_tri+=floori(ids.size()/3.)
			var face_start:=0
			var last:=-1
			for f in range(0,ids.size(),3):
				var min_id:=mini(ids[f],mini(ids[f+1],ids[f+2]))
				if min_id>last and last>=0:
					check_shell(p,n,ids,face_start,f,open)
					face_start=f
				last=maxi(last,maxi(ids[f],maxi(ids[f+1],ids[f+2])))
			if ids.size()>0: check_shell(p,n,ids,face_start,ids.size(),open)
			if wall==0 and part==3:
				for i in 60:
					var x:=4.+i*.10
					var z:float=line.call(x)
					for j in 24:
						var y:=ground(x,z)+.15+j*.025
						var a:=Vector3(x,y,z-1.)
						var b:=Vector3(x,y,z+1.)
						var hit:=false
						for f in range(0,ids.size(),3):
							var v1:=p[ids[f]];var v2:=p[ids[f+1]];var v3:=p[ids[f+2]]
							if x<minf(v1.x,minf(v2.x,v3.x)) or x>maxf(v1.x,maxf(v2.x,v3.x)) or y<minf(v1.y,minf(v2.y,v3.y)) or y>maxf(v1.y,maxf(v2.y,v3.y)):continue
							if Geometry3D.segment_intersects_triangle(a,b,v1,v2,v3)!=null or Geometry3D.segment_intersects_triangle(b,a,v1,v2,v3)!=null:
								hit=true;break
						if hit:blocked+=1
						else:through+=1
	sizes.sort()
	var p5:float=sizes[int((sizes.size()-1)*.05)]
	var p95:float=sizes[int((sizes.size()-1)*.95)]
	# Rule r30: angular field stones 15-60 cm mixed together, bearing on each other.
	check(p5>=.15 and p95<=.60 and p95/p5>=2.0,'diameter P5-P95 15-60 cm mixed')
	check(base_count>0 and min_burial>=.199 and max_burial<=.301,'base burial fraction')
	check(through>0 and blocked>0,'real light gaps')
	check(fill_tri>0,'dark inner fill')
	print('DRYWALL stones=',sizes.size(),' p5=',p5,' p95=',p95,' ratio=',p95/p5,' basal=',base_count,' burial=',min_burial,'..',max_burial,' rays open/solid=',through,'/',blocked,' fill_tri=',fill_tri,' old/new tris=',old_tri,'/',new_tri,' checks=',checks,' errors=',failures)
	if is_instance_valid(world):
		world.queue_free()
		await process_frame
	quit(1 if failures else 0)
func weld(p:PackedVector3Array,n:PackedVector3Array,c:PackedColorArray,ids:PackedInt32Array)->Array:
	var points:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var out:=PackedInt32Array()
	var known:={}
	var stone:=-1.
	for i in ids:
		if c[i].r!=stone:
			stone=c[i].r
			known={}
		if not known.has(p[i]):
			known[p[i]]=points.size()
			points.append(p[i])
			normals.append(Vector3.ZERO)
		normals[known[p[i]]]+=n[i]
		out.append(known[p[i]])
	return [points,normals,out]
func check_shell(p:PackedVector3Array,n:PackedVector3Array,ids:PackedInt32Array,first:int,last:int,open:Callable)->void:
	var edges:={}
	var direction:={}
	var points:={}
	var origin:=p[ids[first]]
	var volume:=0.
	var min_y:=INF
	var max_y:=-INF
	var lo:=Vector3.INF
	var hi:=-Vector3.INF
	for f in range(first,last,3):
		var a:=ids[f];var b:=ids[f+1];var c:=ids[f+2]
		var normal:Vector3=(p[c]-p[a]).cross(p[b]-p[a])
		check(normal.length_squared()>1e-14,'degenerate')
		check(normal.dot(n[a]+n[b]+n[c])>0.,'normal/winding')
		volume+=(p[a]-origin).dot((p[c]-origin).cross(p[b]-origin))/6.
		for edge in [Vector2i(a,b),Vector2i(b,c),Vector2i(c,a)]:
			var key:=Vector2i(mini(edge.x,edge.y),maxi(edge.x,edge.y))
			edges[key]=edges.get(key,0)+1
			direction[key]=direction.get(key,0)+(1 if edge.x<edge.y else -1)
		points[a]=true;points[b]=true;points[c]=true
	check(volume>1e-8,'outward volume')
	for edge in edges:check(edges[edge]==2 and direction[edge]==0,'edge incidence/winding')
	for i in points:
		var v:=p[i]
		check(not open.call(v.x),'gate penetration')
		var rel:float=v.y-ground(v.x,v.z)
		min_y=minf(min_y,rel);max_y=maxf(max_y,rel)
		lo=lo.min(Vector3(v.x,rel,v.z));hi=hi.max(Vector3(v.x,rel,v.z))
	var size:=hi-lo
	sizes.append(maxf(size.x,maxf(size.y,size.z)))
	if min_y<-.01:
		var burial:float=-min_y/(max_y-min_y)
		base_count+=1;min_burial=minf(min_burial,burial);max_burial=maxf(max_burial,burial)
