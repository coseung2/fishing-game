extends SceneTree
## Model-only QA. No Lake, catalog, score, or fishing RNG changes.
## Run actual pinned Godot 4.6.1 --headless --script this file -- [asset filename...].
var checks:=0
var failures:=0
func _initialize():run.call_deferred()
func ck(ok:bool,msg:String):
	checks+=1
	if not ok:
		failures+=1
		if failures<40:printerr('BYCATCH_FAIL ',msg)
func _walk(n:Node3D,parent:Transform3D,meshes:Array,hooks:Array,rows:Array)->void:
	var xf:=parent*n.transform
	rows.append([String(n.name),xf,n.transform])
	if n is MeshInstance3D and n.mesh!=null:meshes.append({'node':n,'xf':xf})
	if n is Marker3D and String(n.name)=='Hook':hooks.append(xf.origin)
	for c in n.get_children():
		if c is Node3D:_walk(c,xf,meshes,hooks,rows)
func _gather(n:Node3D)->Dictionary:
	var ms:Array=[];var hooks:Array=[];var rows:Array=[]
	_walk(n,Transform3D.IDENTITY,ms,hooks,rows)
	return {'meshes':ms,'hooks':hooks,'rows':rows}
func _digest(n:Node3D)->String:
	var g:=_gather(n)
	var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes(g.rows))
	for e in g.meshes:
		var m:Mesh=e.node.mesh
		for s in m.get_surface_count():h.update(var_to_bytes(m.surface_get_arrays(s)))
	return h.finish().hex_encode()
func _bounds(g:Dictionary)->AABB:
	var box:=AABB();var first:=true
	for e in g.meshes:
		var m:Mesh=e.node.mesh;var xf:Transform3D=e.xf
		for s in m.get_surface_count():
			for v:Vector3 in m.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				var p:=xf*v
				if first:box=AABB(p,Vector3.ZERO);first=false
				else:box=box.expand(p)
	return box
func _vertex_key(p:Vector3)->String:return str(Vector3i((p*1.e7).round()))
func _mesh_check(e:Dictionary,label:String)->int:
	var m:Mesh=e.node.mesh;var tris:=0
	for s in m.get_surface_count():
		var a=m.surface_get_arrays(s)
		var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
		var normals:PackedVector3Array=a[Mesh.ARRAY_NORMAL] if a[Mesh.ARRAY_NORMAL] is PackedVector3Array else PackedVector3Array()
		ck(normals.size()==p.size(),label+' missing normals')
		for v in p:ck(v.is_finite(),label+' nonfinite vertex')
		for n in normals:ck(n.is_finite() and n.length_squared()>.01,label+' invalid normal')
		var ct:=p.size() if ix.is_empty() else ix.size()
		var edges:={}
		var volume:=0.
		ck(ct%3==0,label+' incomplete face')
		for j in range(0,ct,3):
			var aa:=p[j if ix.is_empty() else ix[j]];var b:=p[j+1 if ix.is_empty() else ix[j+1]];var c:=p[j+2 if ix.is_empty() else ix[j+2]]
			# Evaluate actual local-coordinate mesh, not the scale of world metres.
			var face:=(c-aa).cross(b-aa)
			ck(face.length_squared()>1.e-21,label+' degenerate triangle')
			volume-=aa.dot(b.cross(c))/6.
			var i0:=j if ix.is_empty() else ix[j]
			var i1:=j+1 if ix.is_empty() else ix[j+1]
			var i2:=j+2 if ix.is_empty() else ix[j+2]
			if normals.size()==p.size():ck(face.dot(normals[i0]+normals[i1]+normals[i2])>=-1.e-10,label+' reversed vertex normals')
			for pair:Array in [[aa,b],[b,c],[c,aa]]:
				var x:=_vertex_key(pair[0]);var y:=_vertex_key(pair[1]);var k:=x+'|'+y if x<y else y+'|'+x
				edges[k]=edges.get(k,Vector2i.ZERO)+Vector2i(1,1 if x<y else -1)
			tris+=1
		for edge in edges.values():ck(edge==Vector2i(2,0),label+' non-manifold or reversed edge')
		ck(volume>0.,label+' nonpositive volume')
	return tris
func _hook(g:Dictionary,size:float,label:String)->void:
	ck(g.hooks.size()==1,label+' expected one Hook Marker3D')
	if g.hooks.size()==1:
		ck((g.hooks[0] as Vector3).length()<maxf(.00005,size*.0005),label+' hook moved off origin')
		var nearest:=INF
		for e in g.meshes:
			var m:Mesh=e.node.mesh;var xf:Transform3D=e.xf
			for s in m.get_surface_count():
				for v:Vector3 in m.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:nearest=minf(nearest,(xf*v).length())
		ck(nearest<maxf(.00002,size*.0003),label+' hook not on actual geometry')
func _pick_part(g:Dictionary,words:Array)->Dictionary:
	for e in g.meshes:
		var name_:String=String(e.node.name).to_lower()
		if words.any(func(w):return name_.contains(w)):return e
	return {}
func _run_one(asset:String,seed_value:int,size:float,motion:bool)->Dictionary:
	var script=load('res://assets/bycatch/'+asset+'.gd')
	ck(script!=null and script.has_method('build'),asset+' missing or invalid build source')
	if script==null or not script.has_method('build'):return {}
	seed(73651);var ref:=randi();var after:=randi()
	seed(73651);ck(randi()==ref,asset+' global RNG baseline')
	var node:Node3D=script.build(seed_value,size)
	ck(node!=null,asset+' build returned null')
	if node==null:return {}
	ck(randi()==after,asset+' consumed global RNG')
	var g:=_gather(node)
	ck(not g.meshes.is_empty(),asset+' no actual meshes')
	_hook(g,size,asset+' rest')
	var b:=_bounds(g);var mtri:=0
	for e in g.meshes:mtri+=_mesh_check(e,asset+'/'+String(e.node.name))
	ck(mtri>=8000 and mtri<=25000,asset+' triangle budget '+str(mtri))
	ck(b.size.is_finite() and b.size.length()>.02 and b.size.length()<2.,asset+' invalid model bounds')
	ck(b.position.x<-.03*size,asset+' body does not extend behind hook')
	ck(node.find_children('*','CollisionObject3D',true,false).is_empty(),asset+' added model collision')
	var digest:=_digest(node)
	var again:Node3D=script.build(seed_value,size)
	ck(digest==_digest(again),asset+' same seed/size nondeterministic')
	again.free()
	var max_moved:=0;var max_local:=0;var last:Array=g.rows
	ck(node.has_method('pose'),asset+' missing unified pose(t,vigor)')
	if node.has_method('pose'):
		for sample:Array in [[.0,0.],[.43,1.],[.91,.6],[1.73,1.],[3.1,0.]]:
			node.call('pose',sample[0],sample[1])
			var q:=_gather(node);_hook(q,size,asset+' posed')
			ck(q.meshes.size()==g.meshes.size(),asset+' pose changed mesh count')
			var changed:=0;var local_changed:=0
			for i in mini(last.size(),q.rows.size()):
				var xf:Transform3D=q.rows[i][1];var old:Transform3D=last[i][1]
				ck(xf.is_finite(),asset+' invalid joint transform')
				if not xf.is_equal_approx(old):changed+=1
				var local_xf:Transform3D=q.rows[i][2];var old_local:Transform3D=last[i][2]
				if not local_xf.is_equal_approx(old_local):local_changed+=1
			max_moved=maxi(max_moved,changed)
			max_local=maxi(max_local,local_changed)
			last=q.rows
		if motion:ck(max_local>=4,asset+' articulated pose not moving actual local hinges')
	# The input size is maximum span for a clump, shell length for turtle,
	# and carapace width for crab. Specific morphology metrics are reported.
	var body_rect:=Vector3.ZERO
	var part:=_pick_part(g,['carapace','shell'])
	if not part.is_empty():
		body_rect=_bounds({'meshes':[part]}).size
	if asset=='MusselClump':ck(absf(maxf(maxf(b.size.x,b.size.y),b.size.z)-size)<size*.07,asset+' clump max span differs')
	elif asset=='Crab':ck(absf(body_rect.z-size)<size*.01,asset+' carapace width differs')
	elif asset=='Turtle':ck(absf(body_rect.x-size)<size*.015,asset+' shell length differs')
	elif asset in ['SeaweedClump','Starfish','FreshwaterMussel']:ck(absf(maxf(maxf(b.size.x,b.size.y),b.size.z)-size)<size*.075,asset+' declared span differs')
	var info:={'asset':asset,'seed':seed_value,'size_m':size,'variant':str(node.get_meta('variant','unknown')),'meshes':g.meshes.size(),'tris':mtri,'bbox':str(b),'body_part_bbox':str(body_rect),'hook':str(g.hooks),'max_joint_changes':max_moved,'max_local_hinges':max_local,'sha256':digest}
	print('BYCATCH_MODEL ',JSON.stringify(info))
	node.free()
	return info
func run():
	var args:=OS.get_cmdline_user_args()
	var wanted:Array=['MusselClump','Crab','Turtle','SeaweedClump','Starfish','FreshwaterMussel'] if args.is_empty() else Array(args)
	var result:Array=[];var expected_count:=0
	for asset:String in wanted:
		var specs:Array=[]
		match asset:
			'MusselClump':specs=[[60,.12,false],[61,.16,false],[62,.20,false]]
			'Crab':specs=[[60,.04,true],[61,.12,true]]
			'Turtle':specs=[[60,.20,true],[61,.30,true],[62,.40,true]]
			'SeaweedClump':specs=[[60,.18,true],[61,.24,true],[62,.32,true]]
			'Starfish':specs=[[60,.20,false],[61,.16,false]]
			'FreshwaterMussel':specs=[[60,.06,false],[61,.09,false],[62,.12,false]]
		expected_count+=specs.size()
		var hashes:={}
		for spec in specs:
			var r:=_run_one(asset,spec[0],spec[1],spec[2])
			if r.is_empty():continue
			ck(not hashes.has(r.sha256),asset+' same variant geometry')
			hashes[r.sha256]=true;result.append(r)
	ck(result.size()==expected_count and expected_count>0,'missing requested models')
	print('BYCATCH_TRIAL checks=',checks,' failures=',failures,' models=',result.size(),' (geometry, articulation and seed only; no RTX)')
	quit(1 if failures else 0)
