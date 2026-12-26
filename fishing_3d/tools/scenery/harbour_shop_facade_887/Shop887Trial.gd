extends SceneTree
const Fit:=preload("res://assets/photoreal/harbour_shop_facade_887/ShopFit887.gd")
const WALK_SPOTS := [
	Vector3(-44.2,8.97,63.4), Vector3(-4.2,2.82,37.8), Vector3(38.0,3.62,-14.8),
	Vector3(41.0,2.82,44.9), Vector3(-17.6,11.18,68.0), Vector3(-21.3,2.26,39.0),
	Vector3(-15.3,2.21,37.7), Vector3(-25.6,3.55,45.6), Vector3(2.3,3.62,-53.3),
	Vector3(-11.4,7.00,62.0), Vector3(0.4,3.62,-32.5), Vector3(32.8,5.74,60.8),
	Vector3(40.7,3.62,24.7), Vector3(-25.1,15.70,76.4), Vector3(-36.8,1.95,38.0),
	Vector3(-32.4,2.50,41.5), Vector3(-15.3,2.94,43.5), Vector3(-9.0,3.07,49.7),
	Vector3(-39.7,7.80,60.1), Vector3(32.5,2.82,39.2), Vector3(0.2,3.62,-9.6),
	Vector3(-13.6,4.62,55.5), Vector3(5.3,2.82,37.9), Vector3(25.8,2.82,52.2),
	Vector3(-8.6,2.86,44.3), Vector3(-23.0,5.62,53.8), Vector3(35.5,2.82,47.8),
	Vector3(-45.9,5.27,53.7), Vector3(37.9,3.62,-8.3), Vector3(12.3,12.17,75.8),
]


var checks:=0
var failures:=0
func ck(v:bool,m:String)->void:
	checks+=1
	if not v:
		failures+=1
		if failures<12:push_error(m)
func _initialize()->void:call_deferred("run")
func v(a:Array)->Vector3:return Vector3(a[0],a[1],a[2])
func run()->void:
	var fallback:=OS.get_cmdline_user_args().has("--fallback")
	var world:=Node3D.new();root.add_child(world)
	var kit:=Fit.new();var ok:=kit.prepare()
	ck(ok!=fallback,"full/partial activation")
	var rows:Array=JSON.parse_string(FileAccess.get_file_as_string("res://tools/scenery/harbour_shop_facade_887/lot-fixture.json"))
	var n:=0;var poses:Array=[];var openings:=0;var proposals:=0
	var room_counts:Dictionary={}
	for lot:Dictionary in rows:
		var id:=int(lot.seed);var pose:=Transform3D(Basis(Vector3.UP,float(lot.yaw)),v(lot.origin))
		var size:=Vector2(float(lot.width),float(lot.depth))
		var accepted:=kit.matches_lot(id,size,int(lot.storeys),lot.gable)
		ck(accepted==(not fallback and id in [201,202,203]),"scope exact")
		if id==200:continue
		n+=1;poses.append([id,pose,size,int(lot.storeys),lot.gable])
		var boxes:Array[AABB]=[];var lights: Array[int]=[0,0,0]
		if accepted:
			ck(kit.fits(id,size,int(lot.storeys),lot.gable,float(lot.storey)),"exact fixture")
			ck(not kit.matches_lot(id,size+Vector2(.03,0),int(lot.storeys),lot.gable),"changed lot fallback")
			kit.record(id,pose)
		for r:Dictionary in lot.apertures:
			if float(r.wide)<=0:continue
			openings+=1
			var turn:=pose*Transform3D(Basis(Vector3.UP,float(r.side)*PI*.5),Vector3.ZERO)
			var t:=turn*Transform3D(Basis.IDENTITY,Vector3(r.x,float(r.floor)*float(lot.storey)+float(r.sill),r.deep))
			if r.shop:
				if accepted:kit.entry(id,t)
				continue
			if r.door:continue
			proposals+=1
			# Exact AABB/room suppression copied from pinned map math, no room geometry.
			var w:=float(r.wide);var h:=float(r.head)-float(r.sill);var x:=w*.537+.02
			var b:=AABB(t*Vector3(-x,-.02,-1.04),Vector3.ZERO)
			for xx:float in [-x,x]:
				for yy:float in [-.02,h+.02]:
					for z:float in [-1.04,-.02]:b=b.expand(t*Vector3(xx,yy,z))
			var overlap:=false
			for q:AABB in boxes:
				if b.intersects(q):overlap=true;break
			if overlap:continue
			boxes.append(b)
			var hsh:=posmod(id*31+int(r.side)*17+int(r.floor)*13+int(r.bay_index)*7,10)
			lights[1 if hsh<2 else (2 if hsh==2 else 0)]+=1
		room_counts[id]=lights
	ck(n==3 and proposals==29 and openings==35,"scope and all source openings")
	ck(room_counts[201]==[5,0,1] and room_counts[202]==[8,2,2] and room_counts[203]==[2,3,0],"existing room proposal order/lights")
	var expected:Dictionary={"near":0,"mid":0,"far":0}
	if not fallback:
		for k:String in kit.assets:
			var lod:=k.get_slice("_",2)
			for part:Dictionary in kit.assets[k]:expected[lod]+=int(part.tri)
	var st:=kit.finish(world)
	if not fallback:ck(st.triangles==expected,"no dropped or doubled imported triangles")
	ck(bool(st.active)!=fallback,"finish gate")
	var groups:Dictionary={}
	if not fallback:
		ck(int(st.shops)==3 and int(st.range_nodes)==9 and int(st.submit_bound)<=13,"3 shop x 3 tier + <=13 surfaces")
		var container:=world.get_node_or_null("FrontShop887")
		ck(container!=null and container.get_child_count()==9,"scene nodes")
		if container!=null:
			for node:MeshInstance3D in container.get_children():
				var id:=int(node.get_meta("shop887_id"));var lod:=String(node.get_meta("shop887_lod"))
				if not groups.has(id):groups[id]={}
				groups[id][lod]=node
				for source:Array in poses:
					if id!=source[0]:continue
					ck(node.transform==source[1],"no lot movement")
				ck(node.get_child_count()==0 and node.custom_aabb.size.length()>3.,"actual mesh and no added physics")
				var m:=node.mesh
				for k:int in m.get_surface_count():
					var a:=m.surface_get_arrays(k);var vs:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
					ck(m.surface_get_material(k)!=null and ix.size()>0 and ix.size()%3==0,"surface material and triangle cardinality")
					var normals:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
					var pass_v:=true
					for j:int in vs.size():
						if not node.custom_aabb.grow(.0005).has_point(vs[j]) or not normals[j].is_finite() or absf(normals[j].length()-1.)>.02:pass_v=false;break
					ck(pass_v,"bounded vertices/normal")
					var pass_i:=true
					for j:int in ix:
						if j<0 or j>=vs.size():pass_i=false;break
					ck(pass_i,"valid imported indices")
		var visited:Dictionary={"near":0,"mid":0,"far":0};var totals:Dictionary={};var safe:=0;var edges:Array=[]
		for groupset:Dictionary in groups.values():
			var a:MeshInstance3D=groupset.near;var b:MeshInstance3D=groupset.mid;var c:MeshInstance3D=groupset.far
			ck(a.custom_aabb==b.custom_aabb and b.custom_aabb==c.custom_aabb,"stable ranges")
			ck(a.visibility_range_end==b.visibility_range_begin and b.visibility_range_end==c.visibility_range_begin,"shared boundaries")
			for x:float in [float(a.visibility_range_end)-.0001,float(a.visibility_range_end),float(a.visibility_range_end)+.0001,float(b.visibility_range_end)-.0001,float(b.visibility_range_end),float(b.visibility_range_end)+.0001]:
				var hits:=0
				for z:MeshInstance3D in groupset.values():
					if x>=z.visibility_range_begin and x<z.visibility_range_end:hits+=1
				ck(hits==1,"exact boundary")
			var center:Vector3=a.transform*a.custom_aabb.get_center()
			edges.append([a.get_meta("shop887_id"),a.visibility_range_end,b.visibility_range_end])
			for j in WALK_SPOTS.size():
				var eye:Vector3=WALK_SPOTS[j];var d:=eye.distance_to(center)
				var chosen:=a if d<a.visibility_range_end else (b if d<b.visibility_range_end else c)
				if d<c.visibility_range_end:
					var tag:String=chosen.get_meta("shop887_lod");visited[tag]+=1
					var ntri:=0
					for k:int in chosen.mesh.get_surface_count():ntri+=int(chosen.mesh.surface_get_array_index_len(k)/3)
					totals[j]=int(totals.get(j,0))+ntri
				# Use local box: avoids enlargement by rotating an enclosing world AABB.
				var pe:Vector3=a.transform.affine_inverse()*eye
				var df:=pe.distance_to(pe.clamp(a.custom_aabb.position,a.custom_aabb.end))
				if df<=10.:
					safe+=1;ck(chosen==a,"near body guarantee")
			for j in range(2401):
				var x:=j*.125;var hits:=0
				for z:MeshInstance3D in groupset.values():
					if x>=z.visibility_range_begin and x<z.visibility_range_end:hits+=1
				ck(hits==int(x<260.),"range gap/overlap")
		ck(visited.near>0 and visited.mid>0 and visited.far>0,"actual sampled cameras cover all tiers")
		print("SHOP887_VIEW "+JSON.stringify({"walk_cameras":WALK_SPOTS.size(),"triples":visited,"near_guarantee":safe,"selected_geometry_min":totals.values().min(),"selected_geometry_max":totals.values().max(),"ranges":edges}))
	else:ck(not world.has_node("FrontShop887"),"fallback empty")
	print("SHOP887_ROOMS "+JSON.stringify(room_counts))
	print("SHOP887_STATS "+JSON.stringify(st))
	print("SHOP887_TRIAL checks=",checks," failures=",failures)
	world.free();quit(0 if failures==0 else 1)
