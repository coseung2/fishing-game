extends SceneTree
## Independent queries against the *render mesh*, not production collision.
## Ray-test staggered joints and above/below-water contact, from fixed world
## coordinates. This is not GPU mirror/RTX/pixel approval.
const G=preload('res://assets/photoreal/fuji/ground/FujiGround.gd')
const Bank=preload('res://assets/photoreal/fuji/ground/FujiBank.gd')
const Margin=preload('res://assets/photoreal/fuji/ground/FujiForestMargin.gd')
const Apron=preload('res://assets/photoreal/fuji/ground/FujiBankApron.gd')
var checks:=0
var failures:=0
func check(ok:bool,why:String) -> void:
	checks+=1
	if not ok:
		if failures<10:push_error(why)
		failures+=1
func _initialize()->void:call_deferred("_trial")
func _before(w)->Array:
	var out=[w.spawn(),w.reset_point(),w._construction_rng.state,w.find_children("*","CollisionObject3D",true,false).size(),var_to_bytes(w._land.mesh.surface_get_arrays(0))]
	for p:Vector2 in [Vector2(-38,8.6),Vector2(-3,12.5),Vector2(-29,17.75),Vector2(28,12),Vector2(-17.5,20.2)]:
		out.append([w.height(p.x,p.y),w.drawn_height(p.x,p.y),w.shore(p.x,p.y),w.cast_blocked(Vector3(p.x,0,p.y)),w.ground_color(p.x,p.y)])
	return out
func _hits(cells:Array,ray:Vector3,dir:Vector3) -> bool:
	var key:=clampi(floori(ray.x-Bank.LO),0,cells.size()-1)
	for face:Array in cells[key]:
		var hit=Geometry3D.ray_intersects_triangle(ray,dir,face[0],face[1],face[2])
		if hit is Vector3 and hit.distance_squared_to(ray)<12.:return true
	return false
# Weld by POSITION: tangent and face-UV splits legitimately duplicate
# render indices. Each undirected edge must have exactly two *opposing*
# uses; a positive signed volume alone misses one reversed tiny triangle.
func _closed_outward(a:Array,flip_one:=false,reverse_all:=false,drop_one:=false) -> bool:
	var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var order:=PackedInt32Array()
	if a[Mesh.ARRAY_INDEX] is PackedInt32Array:order=a[Mesh.ARRAY_INDEX]
	if order.is_empty():
		order.resize(p.size())
		for i in p.size():order[i]=i
	var unique:={}
	var weld:=PackedInt32Array()
	for pt:Vector3 in p:
		if not unique.has(pt):unique[pt]=unique.size()
		weld.append(unique[pt])
	var edge:={}
	var volume:=0.
	var origin:=p[0]
	for i in range(0,order.size(),3):
		if drop_one and i==0:continue
		var ia:=order[i]
		var ib:=order[i+1]
		var ic:=order[i+2]
		if reverse_all or (i==0 and flip_one):
			var old:=ib
			ib=ic
			ic=old
		var x:=p[ia]-origin;var y:=p[ib]-origin;var z:=p[ic]-origin
		if (y-x).cross(z-x).length_squared()<1e-16:return false
		volume-=x.dot(y.cross(z))/6.0 # Godot clockwise, not glTF CCW.
		var three:=[weld[ia],weld[ib],weld[ic]]
		for j in 3:
			var u:int=three[j];var v:int=three[(j+1)%3]
			var key:=Vector2i(mini(u,v),maxi(u,v))
			var uses:Vector2i=edge.get(key,Vector2i.ZERO)
			edge[key]=uses+Vector2i(1,1 if u<v else -1)
	for uses:Vector2i in edge.values():
		if uses!=Vector2i(2,0):return false
	return volume>1e-10

func _trial()->void:
	var w=load('res://maps/MapCatalog.gd').create('fuji_lake')
	w.add_child(w.sun);w.add_child(w.reflection);w.reflection.add_child(w.mirror)
	w.scanned=false
	w.terrain()
	check(G.embankment(w)==null,'constructed photoreal bank on disabled tier')
	w.scanned=true
	var before:=_before(w)
	var start:=Time.get_ticks_msec()
	var design:=Bank.design(w)
	var closed:=0
	for item:Array in design.blocks+design.chips+design.end_chips+design.back_chips:
		var solid:=SurfaceTool.new()
		solid.begin(Mesh.PRIMITIVE_TRIANGLES)
		if item[0] is Vector3: Bank._chip(solid,item)
		else: Bank._block(solid,design.edge,item)
		solid.index()
		var shell:=solid.commit_to_arrays()
		check(_closed_outward(shell),"open/inward granite component at %s"%str(item))
		if closed==0:
			check(not _closed_outward(shell,true),"gate missed one flipped triangle")
			check(not _closed_outward(shell,false,true),"gate missed mirrored shell")
			check(not _closed_outward(shell,false,false,true),"gate missed open shell")
		closed+=1
	var bank:=G.embankment(w)
	var ms:=Time.get_ticks_msec()-start
	check(bank!=null and bank.get_child_count()==8,'missing granite reaches')
	check(var_to_bytes(design)==var_to_bytes(Bank.design(w)),'unstable seed')
	var cells:=[]
	for i in 72:cells.append([])
	var total:=0
	var facing:=0
	var bad:=0
	for n:MeshInstance3D in bank.get_children():
		var a:=n.mesh.surface_get_arrays(0)
		var pts:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var ids:PackedInt32Array=a[Mesh.ARRAY_INDEX];var norms:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
		total+=int(ids.size()/3.)
		check(n.layers==1 and n.get_aabb().position.y<-.50 and n.get_aabb().end.y>1.,"wall doesn't intersect water plane")
		for j in range(0,ids.size(),3):
			var v:Vector3=pts[ids[j]];var q:Vector3=pts[ids[j+1]];var t:Vector3=pts[ids[j+2]]
			var cross:Vector3=(q-v).cross(t-v)
			var wanted:Vector3=norms[ids[j]]+norms[ids[j+1]]+norms[ids[j+2]]
			if cross.dot(wanted)>1e-7:bad+=1
			var lo:=clampi(floori(minf(v.x,minf(q.x,t.x))-Bank.LO),0,71)
			var hi:=clampi(floori(maxf(v.x,maxf(q.x,t.x))-Bank.LO),0,71)
			for ix in range(lo,hi+1):cells[ix].append([v,q,t])
		if facing==0:
			var shader:=n.material_override as ShaderMaterial
			for key in ["grain","pores","micro"]:
				var tex:=shader.get_shader_parameter(key) as Texture2D
				check(tex!=null and tex.get_width()==512,"missing actual granite "+key)
			var spec:float=shader.get_shader_parameter("dry_specular")
			check(spec>=.05 and spec<=.1,"dry specular outside measured target")
			facing=1
	check(bad==0 and total<110000,"winding/batch geometry budget")
	var rays:=0
	# The visibly landward-facing gravel/grain must not remain in front
	# of the masonry on the above-water face at the authored shoreline.
	var max_intrusion:=-INF
	for i in 288:
		var x:=Bank.LO+.125+i*.25
		var toe:=Bank.edge(design.edge,x)
		var h:float=w.drawn_height(x,toe-.49)
		max_intrusion=maxf(max_intrusion,h)
		check(h<-.10,"drawn gravel extends in front of bank at x=%f height=%f"%[x,h])
	print("FUJI_BANK_FACE max_ground_height_at_front=",max_intrusion)
	for i in 288:
		var x:=Bank.LO+.125+i*.25
		var z:=Bank.edge(design.edge,x)
		for h:float in [-.52,-.020,.020,.29,.666,.890]:
			check(_hits(cells,Vector3(x,h,z-2.10),Vector3.BACK),"hole through bank near x=%f h=%f"%[x,h])
			rays+=1
		for loc:float in [-.35,.02,.36]:
			check(_hits(cells,Vector3(x,1.48,z+loc),Vector3.DOWN),"hole in pitching/coping at x=%f"%x)
			rays+=1
	var skin=G.apply(w,w._land)
	check(skin!=null and before==_before(w),"physical mesh, physics bodies, source colour, cast/spawn or construction RNG changed")
	# Grade is a bounded, indexed, collision-free rendered replacement.
	var replacement:Node3D=w.get_node_or_null("FujiShoreDressing/FujiBankGradedApron")
	check(replacement!=null and replacement.get_child_count()==8,"missing graded apron")
	var mat:=w._land.material_override as ShaderMaterial
	check(mat.shader.resource_path.ends_with("FujiTerrain.gdshader") and mat.get_shader_parameter("fuji_trim"),"old render not trimmed")
	check(mat.get_shader_parameter("fuji_bank_edge").get_width()==145,"wrong bank geometry mask")
	check(w.get_node_or_null("FujiShoreDressing/FujiForestTread")==null,"duplicate terrain overlay remains")
	var area:=0.
	var tris:=0
	var edge_profile_max:=0.
	for i in 8:
		var arr:=Apron.segment_arrays(w,design.edge,i)
		var v:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
		var order:PackedInt32Array=arr[Mesh.ARRAY_INDEX]
		tris+=order.size()/3
		for j in range(0,order.size(),3):
			var cross:Vector3=(v[order[j+1]]-v[order[j]]).cross(v[order[j+2]]-v[order[j]])
			check(cross.y<0.,"apron triangle degenerate or upward winding wrong")
			area-=cross.y*.5
		check(v.size()==93*37 and order.size()==92*36*6,"apron cell count")
		if i<7:
			var next:PackedVector3Array=Apron.segment_arrays(w,design.edge,i+1)[Mesh.ARRAY_VERTEX]
			for j in 37:
				check(v[v.size()-37+j].distance_to(next[j])<.0001,"apron segment seam")
	for i in 288:
		var x:=Bank.LO+.125+i*.25
		for d:float in [-1.4,-.5,.7,1.3,2.2]:
			var z:=Bank.edge(design.edge,x)+d
			var natural:=float(w.drawn_height(x,z))
			var y:=Apron.grade(natural,x,d)
			check(y<=natural+.00001,"grade raises collision surface")
			if d==-1.4 or d==2.2:
				edge_profile_max=maxf(edge_profile_max,absf(y-natural))
				check(absf(y-natural)<.00001,"apron boundary fails exact base match")
	check(absf(area-73.6*3.6)<.03 and tris==52992,"apron coverage missing")
	check(Apron.contains(design.edge,Vector2(-24.,Bank.edge(design.edge,-24.))),"saddle not covered")
	check(not Apron.contains(design.edge,Vector2(36.,-21.)),"island clipped")
	check(Bank._level(6,-24.)<1.00,"jetty coping saddle above deck")
	# No old ground is rendered inside the exact mask. Test every
	# upward-facing coping face and its corners against conservative
	# natural ground + 6cm relief using the new visual polynomial.
	var covered:=0
	var upper_samples:=0
	var min_clearance:=INF
	for block:Array in design.blocks:
		if block[2]!=5:continue
		var st:=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		Bank._block(st,design.edge,block)
		st.index()
		var arr:=st.commit_to_arrays()
		var points:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
		var ids:PackedInt32Array=arr[Mesh.ARRAY_INDEX]
		for j in range(0,ids.size(),3):
			var p:Vector3=points[ids[j]]
			var q:Vector3=points[ids[j+1]]
			var r:Vector3=points[ids[j+2]]
			var cp:Vector3=(q-p).cross(r-p)
			if cp.normalized().y>-.35 or minf(p.y,minf(q.y,r.y))<Bank._level(6,(p.x+q.x+r.x)/3.)-.09:continue
			for sample:Vector3 in [p,q,r,(p+q+r)/3.]:
				var offset:=sample.z-Bank.edge(design.edge,sample.x)
				var y:=Bank.grade(float(w.drawn_height(sample.x,sample.z))+.06,sample.x,offset)
				var clear:=sample.y-y
				min_clearance=minf(min_clearance,clear)
				upper_samples+=1
				if clear<=0.:covered+=1
	check(covered==0 and upper_samples>1000,"ground overlaps coping top")
	print("FUJI_COPING samples=",upper_samples," covered=",covered," min_gap_mm=",min_clearance*1000.)
	var infill_max:=-INF
	for chip:Array in design.back_chips:
		var p:Vector3=chip[0]
		infill_max=maxf(infill_max,p.y+float(chip[1])*.56)
		check(absf(p.x+24.)>1.45,"infill on relocated deck")
	check(design.back_chips.size()>50,"missing real small backfill stones")
	print("FUJI_APRON area=",area," tris=",tris," edge_error=",edge_profile_max," infill=",design.back_chips.size()," max_top=",infill_max)
	var forms:=G._forms(G.HERE+'foot_nature.glb','moss_%d_l%d',3)
	# Each masonry moss tuft must actually touch the uppermost visible
	# stone or backing at its root rather than float on a rough average.
	var joint_poses:=Bank.joint_moss(design)
	var max_abs_gap:=0.
	var embedded:=0
	for i in joint_poses.size():
		var pose:Transform3D=joint_poses[i]
		var pos:=pose.origin
		var ray:=Vector3(pos.x,1.6,pos.z)
		var key:=clampi(floori(pos.x-Bank.LO),0,cells.size()-1)
		var hit_y:=-INF
		for face:Array in cells[key]:
			var hit=Geometry3D.ray_intersects_triangle(ray,Vector3.DOWN,face[0],face[1],face[2])
			if hit is Vector3:hit_y=maxf(hit_y,hit.y)
		var mesh:Mesh=forms[i%forms.size()][0]
		var bottom:=pos.y+mesh.get_aabb().position.y*pose.basis.y.length()
		var gap:=bottom-hit_y
		max_abs_gap=maxf(max_abs_gap,absf(gap))
		if gap<0.:embedded+=1
		check(absf(gap)<=.01,"masonry moss root gap exceeds 1cm")
	check(joint_poses.size()>10,"missing masonry moss anchor count")
	print("FUJI_JOINT_MOSS count=",joint_poses.size()," max_abs_gap_mm=",max_abs_gap*1000.," embedded=",embedded)
	var leaves:=G._forms(G.HERE+'foot_nature.glb','single_%d_l%d',2)
	check(forms.size()==3 and leaves.size()==6,"ground close models absent")
	for group:Array in forms:
		for mesh:Mesh in group:
			check(mesh.get_aabb().size.y>.09 and mesh.get_aabb().size.x>.28,'moss flattened into a stain')
	for group:Array in leaves:
		for mesh:Mesh in group:check(mesh.get_aabb().size.y>.003 and mesh.get_aabb().size.x<.14,'leaf not curled or world scale wrong')
	var plan:=G.plan(w)
	var near:=[0,0]
	for t:Transform3D in plan.single:
		var p:=Vector2(t.origin.x,t.origin.z)
		check(not G._hard(p,.099),'leaf on bridge/deck')
		if p.distance_to(Vector2(-29,17.75))<6.0:near[0]+=1
		if p.distance_to(Vector2(28,12))<7.0:near[1]+=1
	check(near[0]>4 and near[1]>4,'missing loose leaves near reported seam cameras')
	check(Margin.amount(9.5,-25,12)!=Margin.amount(9.5,-13,12),'forest edge is uniform')
	print('FUJI_BANK checks=%d failed=%d blocks=%d joint_chips=%d toe_chips=%d tris=%d inward=%d closed_shells=%d rays=%d single_leaves=%d camera_near=%s moss_groups=%d generate_ms=%d (CPU, no RTX)'%[checks,failures,design.blocks.size(),design.chips.size(),design.end_chips.size(),total,bad,closed,rays,plan.single.size(),str(near),forms.size(),ms])
	w.free()
	quit(1 if failures else 0)
