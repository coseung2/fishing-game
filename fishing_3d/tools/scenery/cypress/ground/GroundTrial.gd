extends SceneTree
## Bare terrain + baseline cypress positions + our helper. No rendering claim.
const G:=preload("res://maps/photoreal/CypressGround.gd")
var tested:=0
var failed:=0

func check(value:bool,why:String) -> void:
	tested+=1
	if not value:
		if failed<12:push_error(why)
		failed+=1

func _initialize() -> void:
	call_deferred("_trial")

func _finger(w,p:Array) -> Array:
	var out=[w.spawn(),w.reset_point(),w._construction_rng.state,var_to_bytes(w._trunks)]
	for pt:Vector2 in p:out.append([w.height(pt.x,pt.y),w.drawn_height(pt.x,pt.y),w.shore(pt.x,pt.y),w.cast_blocked(Vector3(pt.x,0,pt.y))])
	return out

func _trial() -> void:
	var w=load("res://maps/MapCatalog.gd").create("cypress_bayou")
	w.add_child(w.sun)
	w.add_child(w.reflection)
	w.reflection.add_child(w.mirror)
	w.scanned=true
	w._seed_construction(1849)
	w.noise.seed=4417
	w.noise.frequency=.05
	w.look=JSON.parse_string(FileAccess.get_file_as_string("res://maps/photoreal/cypress_bayou.json"))
	# Reduce test setup to existing Caddo PBRs + the actual deterministic trunk map.
	w.ground(200,1.,preload("res://nature/forest_floorDiffuse.webp"),preload("res://nature/forest_floornor_gl.webp"),.25,.6,
		[preload("res://assets/materials/brown_mud_leaves_01_diff.webp"),preload("res://assets/materials/brown_mud_leaves_01_nor.webp"),.3,1.25])
	# build() consumes two small random tilts per pier piling prior to cypresses.
	# boathouse/shop may draw their own randomness: this is the map RNG guard,
	# not a claim to have frozen every version of the map's prop builder.
	var z:=34.
	while z > -1.:
		for _i in 2:w._build_randf_range(-.03,.03)
		z-=2.4
	w.cypresses()
	var colliders:int=w.find_children("*","CollisionObject3D",true,false).size()
	var mesh:=var_to_bytes(w._land.mesh.surface_get_arrays(0))
	var probes:=[Vector2(.4,-1.6),Vector2(3.2,-.8),Vector2(-29,31),Vector2(10,24),Vector2(4,37),Vector2(-20,37),Vector2(0,-12),Vector2(7,-31),Vector2(11,38)]
	var before:=_finger(w,probes)
	w.scanned=false
	check(G.apply(w,w._land)==null,"disabled tier unexpectedly rendered vegetation")
	w.scanned=true
	var d:=G.plan(w)
	check(var_to_bytes(d)==var_to_bytes(G.plan(w)),"nondeterministic private scatter")
	check(d.feet.size()>8 and d.feet.size()<=150,"root and stilt grounding map")
	var wet:=0
	for stone:Array in d.stones:
		var p:=Vector2(stone[0],stone[1])
		check(not G._hard(p,.15) and stone[2]<=.133 and stone[4]>=.53,"unbedded or misplaced stone")
		if w.drawn_height(p.x,p.y)<-.05:wet+=1
	check(wet>10 and d.stones.size()<=390,"submerged pebble count/budget")
	var near_lily:=0
	var near_duck:=0
	for id:String in G.KINDS:
		# Duckweed now scatters as many 10-60 cm clumps along the edges.
		check(d[id].size()>24 and d[id].size()<(700 if id=="duckweed" else 370),id+" density target")
		for pose:Transform3D in d[id]:
			var o:=pose.origin
			var p:=Vector2(o.x,o.z)
			var sc:=pose.basis.x.length()
			if id=="duckweed" or id=="lily":
				check(not G._channel(p,sc*.68) and G._clear_trunks(w,p,sc*.68),"pad intersects cast lane, pier or trees")
				check(o.y>=.005 and o.y<.009 and w.drawn_height(o.x,o.z)<-.22,"raft hanging over bank or underwater")
				var offset:=p-Vector2(10.,24.)
				if offset.length()<13. and offset.normalized().dot(Vector2(-.369,-.929))>.84:
					if id=="lily":near_lily+=1
					else:near_duck+=1
			else:
				check(not G._hard(p,sc*.57) and absf(o.y-w.drawn_height(o.x,o.z))<.016,"wetland not actually rooted")
	check(near_lily>=3 and near_duck>=1,"no aquatic cover at fixed lily_margin composition")
	var skin=G.apply(w,w._land)
	check(skin!=null and skin.get_child_count()==2,"scan-displaced rings not instantiated")
	if skin==null:
		w.free()
		quit(1)
		return
	var spacing:float=skin.get_child(0).mesh.size.x/(skin.get_child(0).mesh.subdivide_width+1.)
	check(absf(spacing-.02083333)<.000001,"fine grid no longer 2 cm")
	for channel in ["main_height","alt_height"]:
		var tx:Texture2D=w._land.material_override.get_shader_parameter(channel)
		check(tx!=null and tx.get_width()==1024,"real height map missing")
	check(w._land.material_override.get_shader_parameter("lift")==Vector2(.052,.038),"incorrect scan amplitude")
	check(mesh==var_to_bytes(w._land.mesh.surface_get_arrays(0)) and colliders==w.find_children("*","CollisionObject3D",true,false).size(),"physics mesh or count changed")
	check(before==_finger(w,probes),"changed logical heights, cast, spawn, trunks or build RNG")
	var group:Node=w.get_node("CypressShoreDressing")
	var gate=group.get_node("NearBankBudget")
	check(gate.needed(Vector2(.4,-1.6)).x==0,"pier sends 460800 unnecessary grid tris")
	check(gate.needed(G._point(w,PI*.5,2.0))==Vector2i(1,1),"shore missing scan relief")
	# Uniform reflection verifies Godot accepts both shaders, not actual rendering.
	for stem:String in ["CypressAquatics","CypressMarsh"]:
		var sh:Shader=load(G.HERE+stem+".gdshader")
		var known:=[]
		for item in sh.get_shader_uniform_list(false):known.append(str(item.name))
		check("gust" in known and "wind_dir" in known,stem+" missing graphics/wind contract")
		if stem=="CypressAquatics":check("fronds" in known,"missing scalar micro-frond sampler")
	var forms:=G.forms()
	var eye:=Vector3(.4,2.52,-1.6)
	var draw_est:=0
	var tris_est:=0
	var lodnodes:=0
	for id:String in G.KINDS:
		check(forms[id].size()==3,"missing imported "+id+" form")
		for chain:Array in forms[id]:
			var prev:=999999
			for mesh_:Mesh in chain:
				var arr:=mesh_.surface_get_arrays(0)
				var tris:=int(arr[Mesh.ARRAY_INDEX].size()/3.)
				check(tris<prev and tris>100 and mesh_.get_aabb().size.y>.002,"bad 3D shell/LOD in "+id)
				prev=tris
		for node:MultiMeshInstance3D in group.find_children(id+"_*","MultiMeshInstance3D",false,false):
			lodnodes+=1
			var dst:=eye.distance_to(node.position)
			if dst>=node.visibility_range_begin and dst<=node.visibility_range_end:
				draw_est+=1
				var m:Mesh=node.multimesh.mesh
				tris_est+=node.multimesh.instance_count*int(m.surface_get_array_index_len(0)/3.)
	check(tris_est<310000 and draw_est<150,"spawn plant geometry budget")
	# Leaf litter cards: laid to the ground normal (<=12 deg), lifted 0-6 mm,
	# four corners following drawn_height, and a counted set of cards over 45 deg.
	var leaf_cards:=0;var leaf_over45:=0;var leaf_over12:=0;var leaf_lift:=0;var leaf_corner:=0;var leaf_max_tilt:=0.;var leaf_max_lift:=-9.;var leaf_max_corner:=-9.
	# The placed relative transforms live in the "laid" metadata (the same array
	# WaterBlocks reads); node.transform * laid[i] is the actual leaf pose.
	for node:MultiMeshInstance3D in w.find_children("ScanCover_litter_*_0","MultiMeshInstance3D",false,false):
		if not node.has_meta("laid"): continue
		var there:Array=node.get_meta("laid")
		var ab:=node.multimesh.mesh.get_aabb()
		for i in there.size():
			var xf:=node.transform*(there[i] as Transform3D)
			var p:=Vector2(xf.origin.x,xf.origin.z)
			var n:=xf.basis.y.normalized()
			var gn:=G._ground_normal(w,p)
			var ang:=rad_to_deg(acos(clampf(n.dot(gn),-1.,1.)))
			leaf_cards+=1;leaf_max_tilt=maxf(leaf_max_tilt,ang)
			if ang>45.:leaf_over45+=1
			if ang>12.5:leaf_over12+=1
			var lift:=xf.origin.y-float(w.drawn_height(p.x,p.y))
			leaf_max_lift=maxf(leaf_max_lift,lift)
			if lift<0. or lift>.006:leaf_lift+=1
			for sx in [-1.,1.]:
				for sz in [-1.,1.]:
					var cp:=xf*Vector3(ab.position.x+(0. if sx<0. else ab.size.x),0.,ab.position.z+(0. if sz<0. else ab.size.z))
					var dh:=cp.y-float(w.drawn_height(cp.x,cp.z))
					leaf_max_corner=maxf(leaf_max_corner,dh)
					if dh>.007 or dh<-.001:leaf_corner+=1
	check(leaf_cards>100,"leaf litter cards missing")
	check(leaf_over45==0,"leaf litter over 45 deg: %d of %d"%[leaf_over45,leaf_cards])
	check(leaf_over12==0,"leaf litter over 12 deg from ground normal: %d"%leaf_over12)
	check(leaf_lift==0,"leaf litter floating/sunk: %d"%leaf_lift)
	check(leaf_corner==0,"leaf litter corner off ground: %d"%leaf_corner)
	print("CYPRESS_GROUND checks=%d failed=%d root_posts=%d pebbles=%d wet=%d lily=%d duck=%d cattail=%d sedge=%d grass=%d lily_view_near=%d/%d imported_meshes=%d lod_nodes=%d spawn_distance_only_batches=%d tris=%d spacing_mm=%.3f leaves=%d leaf_over45=%d leaf_max_tilt=%.1f leaf_max_lift=%.4f leaf_max_corner=%.4f"%( [tested,failed,d.feet.size(),d.stones.size(),wet,d.lily.size(),d.duckweed.size(),d.cattail.size(),d.sedge.size(),d.grass.size(),near_lily,near_duck,45,lodnodes,draw_est,tris_est,spacing*1000.,leaf_cards,leaf_over45,leaf_max_tilt,leaf_max_lift,leaf_max_corner]))
	w.free()
	quit(1 if failed else 0)
