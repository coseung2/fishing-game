extends 'res://tools/scenery/casimbu/RapidsBedTrial.gd'
const Shrubs=preload("res://maps/photoreal/CasimbuIslandShrubs.gd")
func triangle_count(m:Mesh)->int:
	var sum:=0
	for i in m.get_surface_count():
		var a:=m.surface_get_arrays(i)
		sum+=(a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX]!=null else a[Mesh.ARRAY_VERTEX].size())/3
	return sum
func run():
	var args:=OS.get_cmdline_user_args()
	var w=load("res://maps/MapCatalog.gd").create("casimbu_riffle")
	w.scanned=true
	var start:=Time.get_ticks_msec();w.make()
	var snap:=snapshot(w)
	var total:=0;var shrub_tri:=0;var old_groups:=[]
	var drawn:=0;var shared:={};var poses:=[]
	for node in w.get_children():
		if not node.has_meta("casimbu_forest_layer"):continue
		var count:int=triangle_count(node.multimesh.mesh)*node.multimesh.instance_count if node is MultiMeshInstance3D else triangle_count(node.mesh)
		total+=count
		if str(node.name).begins_with("CasimbuCreviceShrub"):
			shrub_tri+=count
			old_groups.append([str(node.name),count])
			var mesh:Mesh=node.multimesh.mesh if node is MultiMeshInstance3D else node.mesh
			var size:int=mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()
			shared[mesh]=size
			if node is MultiMeshInstance3D:
				drawn+=size*node.multimesh.instance_count
				# A headless renderer gives no instance transform back.
				check(node.get_meta("new_poses").size()==node.multimesh.instance_count,"every pose is drawn")
				for xf:Transform3D in node.get_meta("new_poses"):
					xf.origin+=node.position
					poses.append(xf)
			else:drawn+=size
		check(node.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"original forest caster policy")
	var roots:Array=w.get_meta("casimbu_crevice_roots",[])
	var source:String=""
	# Diagnostic fixture records exact raw original island arrays; never
	# required by gameplay. When running the dedicated fixture directly,
	# fallback to candidate metadata for shape tests.
	var raw:Array=w.get_meta("_audit_island_source",w.get_meta("casimbu_island_inputs",[]))
	if raw.size()==2:
		source=digest(raw)
		if args.size()>2:
			var raw_file:=FileAccess.open(args[2]+".raw",FileAccess.WRITE);raw_file.store_var(raw);raw_file.close()
	var report:={"snapshot":snap,"source":source,"total":total,"shrubs":shrub_tri,"groups":old_groups,"roots":roots,"build_ms":Time.get_ticks_msec()-start}
	if args.size()>0 and args[0]=="baseline":
		print("ISLAND_BASELINE ",JSON.stringify(report))
		if args.size()>1:
			var f:=FileAccess.open(args[1],FileAccess.WRITE);f.store_string(JSON.stringify(report));f.close()
		w.free();quit();return
	var metadata:Array=w.get_meta("casimbu_island_shrubs",[])
	check(metadata.size()==27 and roots.size()==27,"all 27 shrubs stand")
	var baked:=0
	for size:int in shared.values():baked+=size
	check(drawn<=185000,"about 181,000 vertices drawn at most "+str(drawn))
	check(poses.size()==metadata.size()*Shrubs.CLUMP.size(),"every bough of every shrub")
	if args.size()>1:
		var old:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[1]))
		for key in old.snapshot:check(old.snapshot[key]==snap[key],"original physics/RNG snapshot "+key)
		if not source.is_empty():check(old.source==source,"identical original rock/shrub inputs")
	var plan:={}
	if raw.size()==2:
		plan=Shrubs.placements(w,raw[0],raw[1])
		check(plan.records.size()==metadata.size(),"deterministic real support placement count")
	var max_root_gap:=0.;var min_h:=INF;var max_h:=0.;var species:={}
	for i in metadata.size():
		var rec:Dictionary=metadata[i].recipe
		var origin:Vector3=rec.origin
		species[metadata[i].species]=int(species.get(metadata[i].species,0))+1
		min_h=minf(min_h,metadata[i].height);max_h=maxf(max_h,metadata[i].height)
		check(metadata[i].height>=.9 and metadata[i].height<=2.05,"flood-bent height "+str(metadata[i].height))
		check(metadata[i].vertices<=6500,"6,434 bough vertices a shrub "+str(metadata[i].vertices))
		check(metadata[i].roots>=3,"real supporting roots")
		var own:=poses.filter(func(t):return t.origin.distance_to(origin)<.03)
		check(own.size()==Shrubs.CLUMP.size(),"boughs stand at their own root")
		check(own.all(func(t):return t.basis.y.z>0.),"every bough leans downstream")
		if plan.is_empty():continue
		var grid:Dictionary=plan.grids[rec.island]
		check(absf(Shrubs._height(grid,origin.x,origin.z)-origin.y)<.0001,"root collar actual stone contact")
		check(plan.records[i].origin==origin,"deterministic exact same root")
		for root in rec.root_paths:
			var path:PackedVector3Array=root.path
			for j in path.size():
				var p:=path[j]
				check(p.y>.055,"root never in water")
				var gap:=absf(Shrubs._height(grid,p.x,p.z)-p.y)
				max_root_gap=maxf(max_root_gap,gap)
				check(gap<.025,"actual root centreline on stone surface")
	check(species.size()==3,"three documented species")
	report.merge({"checks":checks,"failures":failures,"species":species,"drawn_vertices":drawn,"mesh_vertices":baked,"max_root_gap_m":max_root_gap,"min_height":min_h,"max_height":max_h})
	print("ISLAND_SHRUB_TRIAL ",JSON.stringify(report))
	if args.size()>2:
		var f:=FileAccess.open(args[2],FileAccess.WRITE);f.store_string(JSON.stringify(report));f.close()
	w.free();quit(1 if failures else 0)
