extends SceneTree
## Real imported assets, actual Harbour.cast report and old recessed joints.
## Does not render Forward+ or launch the complete game; full map invariants
## are verified locally with existing ConcreteWear/WalkDeck/Rail trials.
const Model:=preload("res://maps/photoreal/harbour/HarbourParapet.gd")
const Harbour:=preload("res://maps/photoreal/Harbour.gd")
const Wear:=preload("res://maps/photoreal/harbour/HarbourConcreteWear.gd")
const Mesher:=preload("res://assets/AquariumMeshes.gd")
const AT:=Vector3(-2.25,1.7,0.)
var checks:=0
var failures:=0


func _initialize()->void:
	call_deferred("_run")


func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		failures+=1
		if failures<60:printerr(msg)


func first(faces:PackedVector3Array,pos:Vector3,dir:Vector3)->float:
	var low:=INF
	for i in range(0,faces.size(),3):
		var h=Geometry3D.ray_intersects_triangle(pos,dir,faces[i],faces[i+1],faces[i+2])
		if h!=null:low=minf(low,(h-pos).dot(dir))
	return low


func _world_faces(mesh:Mesh,pose:Transform3D)->PackedVector3Array:
	var a:=mesh.get_faces()
	for i in a.size():a[i]=pose*a[i]
	return a


func _asset_faces(asset:Dictionary,tag_filter:String="")->PackedVector3Array:
	var result:=PackedVector3Array()
	var parts:Dictionary=asset.parts
	for tag:String in parts:
		if tag_filter!="" and tag!=tag_filter:continue
		var p=parts[tag]
		var vs:PackedVector3Array=p.vertices
		for i:int in p.indices:result.append(vs[i])
	return result


func _assets()->bool:
	var ready:=true
	var saw_oxide:=false
	var saw_bio:=false
	for id:String in Model.IDS:
		var near:=Model.geometry(id,"near")
		var far:=Model.geometry(id,"far")
		if near.is_empty() or far.is_empty():
			ck(false,"invalid asset "+id)
			ready=false
			continue
		ck(int(near.triangles)<=6000 and int(far.triangles)<int(near.triangles),id+" actual LOD budget")
		print("PARAPET_ASSET ",id," near=",near.triangles," far=",far.triangles," near_materials=",near.parts.size()," far_materials=",far.parts.size()," AABB=",near.bounds)
		for asset:Dictionary in [near,far]:
			ck(asset.parts.size()<=3 and asset.parts.has("concrete"),id+" material limit")
			var concrete=asset.parts.concrete
			var cs:PackedColorArray=concrete.colors
			var lo:=Vector3.INF
			var hi:=-Vector3.INF
			for c in cs:
				var rgb:=Vector3(c.r,c.g,c.b)
				lo=lo.min(rgb)
				hi=hi.max(rgb)
			ck((hi-lo).length()>.02,id+" real varied vertex colors")
			if asset.parts.has("oxide"):
				saw_oxide=true
				ck(asset.parts.oxide.indices.size()>0,id+" physical oxide geometry")
			if asset.parts.has("bio"):
				saw_bio=true
				ck(asset.parts.bio.indices.size()>0,id+" physical marine growth geometry")
				var bio_vertices:PackedVector3Array=asset.parts.bio.vertices
				var max_h:=0.
				for v in bio_vertices:max_h=maxf(max_h,v.y)
				ck(max_h<.40,id+" marine growth belongs to lower splash-side band")
				for v in bio_vertices:ck(v.x<-.20,id+" physical growth stays on sea-facing side")
			# Genuine through-bores, not black circles on opaque concrete: a ray
			# at each provided throat centre must pass all the way across.
			var holes:Array=[]
			if id=="drain_stain":holes=[Vector3(0,.245,-.72),Vector3(0,.255,2.04)]
			elif id=="mixed_weather":holes=[Vector3(0,.255,-1.92)]
			for h:Vector3 in holes:
				var beam:=_asset_faces(asset)
				ck(not is_finite(first(beam,Vector3(-.70,h.y,h.z),Vector3.RIGHT)),id+" real dry through-drain sleeve centre")
				ck(is_finite(first(beam,Vector3(-.70,h.y+.11,h.z),Vector3.RIGHT)),id+" concrete surrounds drain opening")
			if id=="spall_rebar" or id=="mixed_weather":
				var chip_z:float=-.68 if id=="spall_rebar" else 1.50
				var concrete_faces:=_asset_faces(asset,"concrete")
				var deepest:=0.
				for dz:float in [-.20,0.,.20]:
					for h:float in [1.33,1.39,1.44]:
						var d:=first(concrete_faces,Vector3(-.70,h,chip_z+dz),Vector3.RIGHT)
						if is_finite(d):deepest=maxf(deepest,d-.24)
				ck(deepest>.025,id+" actual recessed spall shape, not only pigment")
				ck(asset.parts.has("oxide"),id+" rebar/oxide has distinct real geometry")
				print("PARAPET_SPALL ",id," actual_recess_mm=",deepest*1000.)
			# An inner-face mounting strip remains a physical surface at lamp and
			# buoy heights for any variant; avoid nominal end-joint bevels.
			var faces:=_asset_faces(asset)
			for z:float in [-3.2,-1.5,0.,1.5,3.2]:
				for y:float in [1.11,1.16,1.21,1.40]:
					var d:=first(faces,Vector3(.70,y,z),Vector3.LEFT)
					ck(d>.215 and d<.265,id+" landward face support depth %.4f"%d)
	ck(saw_oxide and saw_bio,"kit includes actual oxide and marine detail triangles")
	return ready


func _original()->Dictionary:
	var t:=Mesher.surface()
	var report:Dictionary={"blocks":[],"fillers":[]}
	Harbour.cast(t,AT,.92,1.52,-58.,34.6,7.5,13,.06,true,report)
	return {"mesh":Mesher.finish(t),"report":report}


func _end_z(block:Dictionary,side:float,x:float,y:float)->float:
	var tf:Transform3D=block.pose
	var size:Vector3=block.size
	var n:=tf.basis.z
	var d:=n.dot(tf.origin)+side*size.z*.5
	return (d-n.x*x-n.y*y)/n.z


func _rebuild_fillers(blocks:Array,old_fillers:Array)->ArrayMesh:
	var tool:=Mesher.surface()
	var min_gap:=INF
	var max_gap:=-INF
	var min_margin:=INF
	var center_y:=AT.y+1.52*.5
	for i in range(1,blocks.size()):
		var old:Dictionary=blocks[i-1]
		var now:Dictionary=blocks[i]
		var rebuilt:=Wear.joint_fill(tool,Vector3(AT.x,center_y,float(now.start)),.92,1.52,old.pose,now.pose)
		ck(rebuilt==old_fillers[i-1],"actual original joint backing changed")
		ck(rebuilt.ok,"original recessed joint exists")
		var margin:Vector2=rebuilt.margin
		min_margin=minf(min_margin,minf(margin.x,margin.y))
		ck(margin.x>=.008-.00001 and margin.y>=.008-.00001,"joint backer protrudes")
		for x:float in [AT.x-.46,AT.x,AT.x+.46]:
			var gap:=_end_z(now,-1.,x,center_y)-_end_z(old,1.,x,center_y)
			min_gap=minf(min_gap,gap)
			max_gap=maxf(max_gap,gap)
			ck(gap>=.010-.0002 and gap<=.020+.0002,"original gap outside 10–20mm")
	print("PARAPET_JOINTS ",blocks.size()-1," gap_mm=",min_gap*1000.,"..",max_gap*1000.," filler_margin_mm=",min_margin*1000.)
	return Mesher.finish(tool)


func _check_mounts(old:PackedVector3Array,near:PackedVector3Array,far:PackedVector3Array)->void:
	# Directly compare actual meshes along all existing lamp mounting strips
	# and lifebuoy fixings. No camera/projected-screen coordinates.
	var tested:=0
	var max_near:=0.
	var max_far:=0.
	for z:float in [24.,8.,-8.,-24.,-40.,-9.]:
		var y:=3.10 if z==-9. else 2.86
		for dz:float in [-.10,0.,.10]:
			for dy:float in [-.045,0.,.045]:
				var p:=Vector3(-1.40,y+dy,z+dz)
				var baseline:=first(old,p,Vector3.LEFT)
				var hi:=first(near,p,Vector3.LEFT)
				var lo:=first(far,p,Vector3.LEFT)
				if not is_finite(baseline):
					ck(not is_finite(hi) or hi>.35,"new obstruction in original mounting gap")
					ck(not is_finite(lo) or lo>.35,"far obstruction in original mounting gap")
					continue
				tested+=1
				var dn:=absf(hi-baseline)
				var df:=absf(lo-baseline)
				max_near=maxf(max_near,dn)
				max_far=maxf(max_far,df)
				ck(is_finite(hi) and dn<.025,"near changed actual lamp/buoy wall contact z %.2f depth %.6f"%[z+dz,dn])
				ck(is_finite(lo) and df<.025,"far changed actual lamp/buoy wall contact z %.2f depth %.6f"%[z+dz,df])
	ck(tested>=45,"existing lamp/buoy rays actually sampled wall")
	print("PARAPET_FIXTURES ",tested," near_delta_mm=",max_near*1000.," far_delta_mm=",max_far*1000.)


func _run()->void:
	if not _assets():
		quit(1);return
	var baseline:=_original()
	var report:Dictionary=baseline.report
	var blocks:Array=report.blocks
	var fills:Array=report.fillers
	ck(blocks.size()>=10 and fills.size()==blocks.size()-1,"baseline reports real blocks/joints")
	ck(is_equal_approx(float(blocks[0].start),-58.) and absf(float(blocks[-1].start)+float(blocks[-1].nominal)-34.6)<.00001,"original run endpoints")
	var ids:=Model.variants(blocks)
	ck(ids==Model.variants(blocks),"structural hash reproducible")
	var seen:Dictionary={}
	for i in ids.size():
		seen[ids[i]]=true
		if i>0:ck(ids[i]!=ids[i-1],"adjacent repeat")
	ck(seen.size()==6,"all six variants represented")
	_rebuild_fillers(blocks,fills) # verify the original cast report is unmodified
	var fill_tool:=Mesher.surface()
	for i in range(1,blocks.size()):
		var before:Dictionary=blocks[i-1]
		var next:Dictionary=blocks[i]
		var back:=Wear.joint_fill(fill_tool,Vector3(AT.x,AT.y+.76,float(next.start)),Model.BACKER_WIDTH,Model.BACKER_HEIGHT,Model.render_pose(before),Model.render_pose(next))
		ck(back.ok,"rendered groove has recessed backing")
	var fillers:=Mesher.finish(fill_tool)
	var old_faces:PackedVector3Array=baseline.mesh.get_faces()
	var cap:=Harbour.cast_concrete(Color("6a6862"),.38)
	var world:=Node3D.new()
	root.add_child(world)
	if not Model.place(world,blocks,cap):
		printerr("PARAPET_MODEL_TRIAL placement failed")
		world.queue_free();quit(1);return
	ck(world.get_child_count()==blocks.size()*2,"exact one near/far pair per original block")
	var near_faces:=fillers.get_faces()
	var far_faces:=fillers.get_faces()
	var near_triangles:=0
	var far_triangles:=0
	var near_surfaces:=0
	var far_surfaces:=0
	var min_length:=INF
	var max_length:=0.
	for i in blocks.size():
		var b:Dictionary=blocks[i]
		var pose:=Model.render_pose(b)
		var size:=Model.render_size(b)
		ck(is_equal_approx(pose.origin.z,(b.pose as Transform3D).origin.z),"structural z centre changed")
		min_length=minf(min_length,size.z)
		max_length=maxf(max_length,size.z)
		var base:=pose*Transform3D(Basis.IDENTITY,Vector3(0.,-size.y*.5,0.))
		var id:String=Model.IDS[ids[i]]
		var near:=world.get_node_or_null("HarbourParapet_%02d_%s_near"%[i,id]) as MeshInstance3D
		var far:=world.get_node_or_null("HarbourParapet_%02d_%s_far"%[i,id]) as MeshInstance3D
		ck(near!=null and far!=null,"expected actual near/far nodes")
		if near==null or far==null:continue
		ck(near.transform==base and far.transform==base,"exact levelled visual block bottom transform")
		var fade_boundary:=Model.NEAR_DISTANCE+Model.LOD_CLEAR
		ck(near.visibility_range_begin==0. and near.visibility_range_end==fade_boundary and far.visibility_range_begin==fade_boundary and far.visibility_range_end==0.,"overlapping normal runtime distance LOD")
		ck(near.visibility_range_begin_margin==0. and near.visibility_range_end_margin==Model.LOD_FADE and far.visibility_range_begin_margin==Model.LOD_FADE and far.visibility_range_end_margin==0.,"zero fade margins")
		ck(near.visibility_range_fade_mode==GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF and far.visibility_range_fade_mode==GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF,"LOD fade mode")
		ck(fade_boundary-Model.LOD_FADE>=19.0,"fade stipple inside 19 m")
		ck(near.mesh.get_surface_count()<=3 and far.mesh.get_surface_count()<=3,"three rendered surfaces max")
		for node:MeshInstance3D in [near,far]:
			var tris:=floori(float(node.mesh.get_faces().size())/3.)
			ck(tris<=6000,"single placed segment triangle budget")
			var inv:=pose.affine_inverse()
			var all:=_world_faces(node.mesh,node.transform)
			var within:=true
			for v in all:
				var q:Vector3=inv*v
				if absf(q.x)>size.x*.5+.002 or absf(q.y)>size.y*.5+.002 or absf(q.z)>size.z*.5+.002:
					within=false
					break
			ck(within,"placed actual geometry beyond aligned nominal visual OBB")
			var aabb:=node.mesh.get_aabb()
			ck(absf(aabb.size.x-size.x)<.004 and absf(aabb.size.y-size.y)<.004 and absf(aabb.size.z-size.z)<.004,"scaled exact aligned nominal envelope")
			if node==near:
				near_faces.append_array(all)
				near_triangles+=tris
				near_surfaces+=node.mesh.get_surface_count()
			else:
				far_faces.append_array(all)
				far_triangles+=tris
				far_surfaces+=node.mesh.get_surface_count()
		ck(far.mesh.get_faces().size()<near.mesh.get_faces().size(),"far actually reduced")
	_check_mounts(old_faces,near_faces,far_faces)
	ck(world.find_children("*","CollisionObject3D",true,false).is_empty(),"new nodes cannot change collision")
	var stats:Dictionary=world.get_meta("solbaram_parapet_models")
	for i in blocks.size():
		ck(stats.blocks[i].pose==blocks[i].pose and stats.blocks[i].size==blocks[i].size and stats.blocks[i].gap==blocks[i].gap,"raw structural report changed")
	ck(stats.all_near_triangles==near_triangles and stats.all_far_triangles==far_triangles,"actual drawn triangles agree with report")
	var old_count:=world.get_child_count()
	var incompatible:=blocks.duplicate(true)
	incompatible[0]["size"]=Vector3(.98,1.52,5.)
	ck(not Model.place(world,incompatible,cap) and world.get_child_count()==old_count,"incompatible placement fallback atomic")
	print("PARAPET_MODEL_TRIAL blocks=",blocks.size()," variants=",ids," allnear=",near_triangles," allfar=",far_triangles," near_surfaces=",near_surfaces," far_surfaces=",far_surfaces," block_lengths_m=",min_length,"..",max_length," old_parapet=",old_faces.size()/3," checks=",checks," failures=",failures)
	world.queue_free()
	quit(1 if failures else 0)
