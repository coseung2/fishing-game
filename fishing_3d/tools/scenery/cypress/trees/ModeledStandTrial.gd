extends SceneTree
## Forced scanned CPU integration (not a Forward+ frame or a GPU measurement).
## Test-only in-memory instrumentation: headless RenderingServerDummy returns
## identity from MultiMesh.get_instance_transform(). Inspect the actual poses
## passed to the shipping MultiMesh implementation instead. No scene edits.
const CATALOG:=preload('res://maps/MapCatalog.gd')
const SOURCE:='res://maps/photoreal/CypressTrees.gd'
const FAMILIES:=['bald_fluted','bald_fork','water_oak']
var checks:=0
var bad:=0
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		bad+=1
		if bad<=15:printerr('FAILED ',label)
func digest(data:Variant)->String:
	var c:=HashingContext.new()
	c.start(HashingContext.HASH_SHA256);c.update(var_to_bytes(data));return c.finish().hex_encode()
func arg(k:String)->String:
	for item:String in OS.get_cmdline_user_args():
		if item.begins_with(k+'='):return item.trim_prefix(k+'=')
	return ''
func as_xyz(v:Vector3)->Array:return [v.x,v.y,v.z]
func seat_report(t:Transform3D,v:int,w:Node3D)->Dictionary:
	var ring:=[]
	for r:float in [0.0,.35,.65,.9,1.05,1.15,1.3]:
		var h:=[]
		for ai in (1 if r==0.0 else 24):
			var phase:=TAU*float(ai)/24.
			var local:=Vector3(r*cos(phase),0,r*sin(phase));var pt:=t*local
			h.append(float(w.call('drawn_height',pt.x,pt.z)))
		ring.append([r,h])
	return {'origin':as_xyz(t.origin),'basis':[as_xyz(t.basis.x),as_xyz(t.basis.y),as_xyz(t.basis.z)],'variant':v,'drawn_height_local_rings':ring}
func mesh_stamp(m:ArrayMesh,s:int)->String:
	var a:=m.surface_get_arrays(s)
	return digest([a[Mesh.ARRAY_VERTEX],a[Mesh.ARRAY_INDEX]])
func authored()->Dictionary:
	var book:={}
	for id:String in FAMILIES:
		for v in 3:
			var stem:=id+'_root'+str(v);var res:=load('res://assets/photoreal/cypress/trees/'+stem+'.glb') as PackedScene
			if res==null:ck(false,'missing '+stem);continue
			var scene:=res.instantiate()
			for lv:String in ['l0','l1','l2','l3','shade']:
				var mi:=scene.find_child(lv,true,false) as MeshInstance3D
				if mi==null:ck(false,stem+' '+lv);continue
				var mesh:=mi.mesh as ArrayMesh
				book[stem+'_'+lv]=[mesh_stamp(mesh,0)] if lv=='shade' else [mesh_stamp(mesh,0),mesh_stamp(mesh,1)]
			scene.free()
	return book
func _initialize()->void:call_deferred('go')
func go()->void:
	var script:=load(SOURCE) as GDScript
	var path:=arg('--loader')
	var src:=FileAccess.get_file_as_string(SOURCE if path.is_empty() else path)
	var partial:=arg('--missing-form')
	if not partial.is_empty():
		ck(partial in FAMILIES and path.is_empty(),'valid fail-open fixture')
		var seam:="return DIR+id+'_root'+str(form)+'.glb'"
		ck(src.count(seam)==1,'unique resource lookup seam')
		# Redirect precisely the middle file for one family to an absent URI.
		# Tests ResourceLoader.exists + fallback without deleting user assets.
		src=src.replace(seam,"if id=='"+partial+"' && form==1:return DIR+'__absent_trial_file__.glb'\n\t"+seam)
	var anchor:="n.set_meta(&'cypress_pass',label)"
	ck(src.count(anchor)==1,'unique batch seam')
	if bad:quit(1);return
	script.source_code=src.replace(anchor,anchor+";n.set_meta(&'trial_input_poses',pos)")
	ck(script.reload()==OK,'instrument source in memory')
	if bad:quit(1);return
	var w:Node3D=CATALOG.create('cypress_bayou')
	ck(w!=null,'catalog create');w.set('scanned',true);w.call('make')
	var ids:Dictionary={};var solid:=[];var roots:Dictionary={};var dims:Dictionary={};var stored=0
	var triangles:Dictionary={};var allocation:Dictionary={};var layers:Dictionary={};var all_passes:Dictionary={}
	var low_cache:Dictionary={};var mats:Dictionary={}
	var compare:=arg('--compare');var book:Dictionary={} if compare.is_empty() else authored()
	var assignment:Dictionary={};var geometry_seen:Dictionary={};var seats:=[];var seat_path:=arg('--seats')
	var bounds:=[];var bounds_path:=arg('--bounds')
	for node:Node in w.find_children('*','',true,false):
		if node is CollisionShape3D:
			var c:=node as CollisionShape3D
			if c.shape!=null:
				var shape:=c.shape;var key:=[]
				for prop:Dictionary in shape.get_property_list():
					var pname:String=prop.name
					if pname in ['size','radius','height','points','data','faces','map_width','map_depth','map_data','plane']:key.append([pname,shape.get(pname)])
				solid.append(digest([w.call('within',c,w),shape.get_class(),key,c.disabled,c.get_parent().get('collision_layer'),c.get_parent().get('collision_mask')]))
		if not node is MultiMeshInstance3D or not node.has_meta('cypress_pass'):continue
		var n:=node as MultiMeshInstance3D;var original:=str(n.get_meta('cypress_pass'));var tag:=original
		for i in 3:tag=tag.replace('_root'+str(i),'')
		var species:='';for id:String in FAMILIES:
			if tag.begins_with(id+'_'):species=id;break
		if species.is_empty():continue
		var inland:=n.has_meta('cypress_inland');var group:=('in:' if inland else 'wet:')+tag
		var pass_name:=tag.trim_prefix(species+'_');var mesh:=n.multimesh.mesh as ArrayMesh
		var poses:Array=n.get_meta('trial_input_poses');var form:=-1
		for v in 3:
			if original.begins_with(species+'_root'+str(v)+'_'):form=v;break
		var form_id:=species+':'+str(form)
		if not book.is_empty() and form>=0:
			var book_key:=species+'_root'+str(form)+'_'+('l2' if pass_name=='mirror' else pass_name)
			var cache_key:=[mesh.get_instance_id(),book_key]
			if not geometry_seen.has(cache_key):
				geometry_seen[cache_key]=true
				for ss in book[book_key].size():ck(mesh_stamp(mesh,ss)==book[book_key][ss],'unedited imported vertex/index buffers '+original+' #'+str(ss))
				if pass_name=='shade':
					var shader:=mesh.surface_get_material(0) as ShaderMaterial
					ck(shader.shader.resource_path=='res://maps/photoreal/SprayShade.gdshader','original wind-only shadow shader')
				else:
					var bark:=mesh.surface_get_material(0) as ShaderMaterial
					ck(bark.shader.resource_path=='res://assets/photoreal/cypress/trees/BayouTree.gdshader','authored bark')
					ck(bark.get_shader_parameter('mirror_only')==(pass_name=='mirror'),'mirror-only gate')
					ck(bark.get_shader_parameter('water_stem')==(species!='water_oak'),'original wetness switch')
		if not ids.has(group):ids[group]=[]
		ck(poses.size()==n.multimesh.instance_count,'pose allocation')
		ck(n.multimesh.use_custom_data,'bark tint data')
		ck(n.layers==(4 if pass_name in ['l0','l1','shade'] else 1),'mirror / eye layer')
		ck((n.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)==(pass_name=='shade'),'shade only')
		ck(mesh.get_surface_count()==(1 if pass_name=='shade' else 3),'preserve bark, crown and curtain ordering')
		if pass_name!='shade' and not path.length():
			var bark:=mesh.surface_get_material(0) as ShaderMaterial
			ck(bool(bark.get_shader_parameter('modeled_bole'))==(form>=0),'no secondary GPU bole deformation')
		var nt:=0
		for i in mesh.get_surface_count():nt+=int(mesh.surface_get_array_index_len(i)/3)
		triangles[pass_name]=int(triangles.get(pass_name,0))+nt*n.multimesh.instance_count
		all_passes[pass_name]=int(all_passes.get(pass_name,0))+1
		if not bounds_path.is_empty():
			var b:=Transform3D(Basis(),n.position)*n.custom_aabb
			bounds.append([as_xyz(b.get_center()),as_xyz(b.size*.5),nt*poses.size(),n.visibility_range_begin,n.visibility_range_end,n.layers,pass_name,mesh.get_surface_count()])
		mats[mesh.surface_get_material(0).get_instance_id()]=true
		for t:Transform3D in poses:
			ids[group].append(digest(t))
			if form>=0:
				var mark:=species+':'+digest(t)
				ck(assignment.get(mark,form)==form,'same physical pose has the same form in every visible, mirror and shadow pass');assignment[mark]=form
				ck((int(script.call('_allowed',t,species))&(1<<form))!=0,'form fits real planting scale')
			if pass_name!='l0':continue
			allocation[form_id]=int(allocation.get(form_id,0))+1
			var key:=form_id+':'+digest(t);ck(not roots.has(key),'unique tree seat');roots[key]=true
			if species=='water_oak':
				if not seat_path.is_empty():seats.append(seat_report(t,form,w))
				continue
			if not low_cache.has(form_id):
				var verts:PackedVector3Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				var low:=PackedVector3Array()
				for p:Vector3 in verts:
					if p.y<=.5:low.append(p)
				low_cache[form_id]=low
			var projected:=PackedVector2Array()
			for p:Vector3 in low_cache[form_id]:
				var q:=t.basis*p;projected.append(Vector2(q.x,q.z))
			var hull:=Geometry2D.convex_hull(projected);var d2:=0.0
			for i in hull.size():
				for j in range(i):d2=maxf(d2,hull[i].distance_squared_to(hull[j]))
			var d:=sqrt(d2);dims[form_id]=maxf(d,dims.get(form_id,0.0))
			if form>=0:ck(d>0 and d<=2.972,'placed wet/dry Taxodium footprint '+form_id+': '+str(d))
			stored+=1
	if not bounds_path.is_empty():FileAccess.open(bounds_path,FileAccess.WRITE).store_string(JSON.stringify(bounds))
	if not seat_path.is_empty():FileAccess.open(seat_path,FileAccess.WRITE).store_string(JSON.stringify(seats))
	var ridge_count:=0
	if not book.is_empty():
		for id:String in FAMILIES:
			for near:bool in [true,false]:
				var far_:Array=script.call('far',w,id,near)
				if far_.size()!=2:ck(false,'far ridge asset load '+id);continue
				var far_mesh:ArrayMesh=far_[0];var lv:='l2' if near else 'l3'
				ck(far_mesh.get_surface_count()==2,'far intentionally omits curtain')
				if id!=partial:
					for ss in 2:ck(mesh_stamp(far_mesh,ss)==book[id+'_root0_'+lv][ss],'far direct imported vertex/index '+id+' '+lv)
				var bark:=far_mesh.surface_get_material(0) as ShaderMaterial
				ck(bool(bark.get_shader_parameter('modeled_bole'))==(id!=partial),'ridge toggled only with complete form family')
				ck(bark.get_shader_parameter('ranges')==Vector4(-1,1,-1,1),'ridge has no extra LOD rejection');ridge_count+=1
	var per_group:={};solid.sort()
	for group:String in ids:
		ids[group].sort();per_group[group]=[ids[group].size(),digest(ids[group])]
	var graph:=[]
	for family:String in FAMILIES:
		for prefix:String in ['wet:','in:']:
			var start:=prefix+family+'_';if not per_group.has(start+'l0'):continue
			for pass_name:String in ['l1','l2','l3','mirror','shade']:ck(per_group[start+'l0']==per_group[start+pass_name],'complete all six passes: '+start+pass_name)
	for z in range(-90,91,2):
		for x in range(-90,91,2):
			graph.append([w.call('height',x,z),w.call('drawn_height',x,z),w.call('shore',x,z),w.call('cast_blocked',Vector3(x,0,z))])
	var inv:Dictionary={'placements':per_group,'collisions':[solid.size(),digest(solid)],'ground_cast':[graph.size(),digest(graph)],'trunk_cast_mask':digest(w.get('_trunks')),'spawn':digest(w.call('spawn')),'rng':[str(w.get('_construction_rng').state),str(w.get('motion_rng').state)]}
	var candidates:=arg('--compare');var report:={'invariants':inv,'trees':roots.size(),'variant_allocations':allocation,'world_basal_diameter_m':dims,'placed_cypress_measured':stored,'shader_material_count_bark':mats.size(),'batches':all_passes,'all_instances_tris':triangles,'checks':checks,'failures':bad}
	ck(stored>110 and roots.size()>500,'tested actual flooded and inland population')
	if not candidates.is_empty():
		var before:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(candidates));var parsed:Dictionary=JSON.parse_string(JSON.stringify(inv))
		for k in inv:ck(JSON.stringify(before.invariants[k],'',true)==JSON.stringify(parsed[k],'',true),'baseline signature '+str(k))
		for id:String in FAMILIES:
			if id==partial:
				ck(allocation.get(id+':-1',0)>0,'incomplete family uses legacy')
				for v in 3:ck(not allocation.has(id+':'+str(v)),'no mixed old/new within incomplete species')
			else:
				for v in 3:ck(allocation.get(id+':'+str(v),0)>0,'all three forms in game: '+id)
	report.validated_import_mesh_roles=geometry_seen.size();report.validated_ridge_roles=ridge_count;report.checks=checks;report.failures=bad
	var out:=arg('--out');if not out.is_empty():FileAccess.open(out,FileAccess.WRITE).store_string(JSON.stringify(report,'\t',true)+'\n')
	print('CYPRESS_MODELED_STAND ',JSON.stringify(report));w.free();quit(1 if bad else 0)
