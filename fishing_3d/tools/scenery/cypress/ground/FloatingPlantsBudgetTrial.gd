extends SceneTree
## Original exact map plan and actual MultiMeshes; no GPU performance claim.
const G:=preload("res://maps/photoreal/CypressGround.gd")
const P:=preload("res://maps/photoreal/CypressFloatingPlants.gd")
func _initialize()->void:run.call_deferred()
func run()->void:
	var w=load("res://maps/MapCatalog.gd").create("cypress_bayou")
	w.add_child(w.sun)
	w.add_child(w.reflection)
	w.reflection.add_child(w.mirror)
	w.scanned=true
	w._seed_construction(1849)
	w.noise.seed=4417
	w.noise.frequency=.05
	w.look=JSON.parse_string(FileAccess.get_file_as_string("res://maps/photoreal/cypress_bayou.json"))
	# Match the authoritative original GroundTrial's terrain initialization;
	# drawn_height depends on its actual ground mesh and this changes planning.
	w.ground(200,1.,preload("res://nature/forest_floorDiffuse.webp"),preload("res://nature/forest_floornor_gl.webp"),.25,.6,
		[preload("res://assets/materials/brown_mud_leaves_01_diff.webp"),preload("res://assets/materials/brown_mud_leaves_01_nor.webp"),.3,1.25])
	var z:=34.
	while z > -1.:
		for _i in 2:w._build_randf_range(-.03,.03)
		z-=2.4
	w.cypresses()
	var d:=G.plan(w)
	assert(d.lily.size()==368 and d.duckweed.size()==600,'dense margin and tree-ring plan')
	var sh:Shader=preload('res://assets/photoreal/cypress/ground/CypressDuckweed.gdshader')
	var names:=[]
	for u in sh.get_shader_uniform_list(false):names.append(str(u.name))
	assert('gust' in names and 'wind_dir' in names and 'fronds' in names,'duck-specific shader bindings')
	var group:=Node3D.new();w.add_child(group)
	var forms:=G.forms();var floating:=P.forms()
	for id:String in ['lily','duckweed']:
		G._batch(group,id,d[id],floating[id],ShaderMaterial.new(),G.RANGES[0 if id=='lily' else 1],id=='lily')
	print('FLOATING_BUDGET actual plan lily=',d.lily.size(),' duck=',d.duckweed.size())
	# Conservative distance-only estimate includes overlapping .65m LOD fades,
	# ignores frustum/occlusion, and separately counts mirrored lily submission.
	# Old mesh shapes matched by unchanged tile variant and authored LOD.
	var views:Dictionary=JSON.parse_string(FileAccess.get_file_as_string('res://tools/scenery/look/views/cypress_bayou.json'))
	for title:String in views:
		var v:Array=views[title][0];var cam:=Vector3(v[0],v[1],v[2])
		var total:=0;var old_total:=0;var mirror_lily:=0;var mirror_old:=0
		var counts:={"lily":[0,0,0],"duckweed":[0,0,0]}
		for id:String in ['lily','duckweed']:
			for node:MultiMeshInstance3D in group.find_children(id+"_*","MultiMeshInstance3D",false,false):
				var a:PackedStringArray=String(node.name).split('_')
				var variant:=int(a[2]);var lod:=int(a[4].trim_prefix('l'))
				var dist:=cam.distance_to(node.position)
				if dist<maxf(0.,node.visibility_range_begin-.65) or dist>node.visibility_range_end+.65:continue
				var m:Mesh=node.multimesh.mesh;var n:=node.multimesh.instance_count
				counts[id][lod]+=n
				var new_tris:=int(m.surface_get_array_index_len(0)/3.)*n
				var old_mesh:Mesh=forms[id][variant][lod]
				var old_tris:=int(old_mesh.surface_get_array_index_len(0)/3.)*n
				total+=new_tris;old_total+=old_tris
				if id=='lily':mirror_lily+=new_tris;mirror_old+=old_tris
		print('FLOATING_BUDGET ',title,' counts=',counts,' new=',total,' old=',old_total,' mirror_lily_extra<=',mirror_lily,' old_mirror_lily_extra<=',mirror_old)
		assert(total<300000 and total+mirror_lily<500000,'conservative floating budget '+title)
	w.free()
	quit(0)
