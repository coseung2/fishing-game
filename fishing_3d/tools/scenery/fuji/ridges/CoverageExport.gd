extends SceneTree
## Geometry-only export for coverage.py. Actual glTF vertices + UV, raw
## catchment triangles and exact locked camera transform; no screenshot.
const R:=preload('res://assets/photoreal/fuji/ridges/FujiRidges.gd')
const T:=preload('res://maps/photoreal/ScanTrees.gd')
func _initialize():run.call_deferred()
func xyz(v:Vector3)->Array:return [v.x,v.y,v.z]
func pose(p:Transform3D)->Array:return [xyz(p.basis.x),xyz(p.basis.y),xyz(p.basis.z),xyz(p.origin)]
func run():
	var world=load('res://maps/FujiLake.gd').new()
	world.noise.seed=2236
	world.noise.frequency=.05
	var im:=Image.load_from_file(R.DIR+'kawaguchi_relief.png')
	var field:=R.shape(world,im)
	var base:=R._base_stand_poses(world,field)
	var added:=R.shore_layers(world,field,base)
	var result:={'terrain':[],'terrain_idx':[],'meshes':{},'base':[],'added':[],'layers':added.layers,'low_count':added.low_count,'views':{}}
	for p:Vector3 in field.points:result.terrain.append([p.x,p.y,p.z,world.shore(p.x,p.z)])
	for j in R.OFF.size()-1:
		for i in R.N:
			var a:=j*R.N+i
			var b:=j*R.N+(i+1)%R.N
			result.terrain_idx.append_array([a,a+R.N,b,b,a+R.N,b+R.N])
	for group:int in [0,1]:
		var src:Dictionary=base if group==0 else added.poses
		for key:String in src:
			var bits:=key.split(':')
			var id:=bits[0]
			var lod:=int(bits[1])
			var mesh_key:='%s:%d'%[id,lod]
			if not result.meshes.has(mesh_key):
				var node:Node=load(T.DIR+id+'.glb').instantiate()
				var top:Mesh=node.find_child('l0',true,false).mesh
				var m:Mesh=node.find_child('l%d'%lod,true,false).mesh
				var surfaces:=[]
				for s in m.get_surface_count():
					var a=m.surface_get_arrays(s)
					var mat=m.surface_get_material(s)
					var bark:bool=mat!=null and mat.resource_name.begins_with('bark')
					var vs:=[]
					for k in a[Mesh.ARRAY_VERTEX].size():
						var v:Vector3=a[Mesh.ARRAY_VERTEX][k]
						var uv:Vector2=a[Mesh.ARRAY_TEX_UV][k] if a[Mesh.ARRAY_TEX_UV]!=null else Vector2.ZERO
						vs.append([v.x,v.y,v.z,uv.x,uv.y])
					surfaces.append({'bark':bark,'v':vs,'i':Array(a[Mesh.ARRAY_INDEX])})
				result.meshes[mesh_key]={'height':top.get_aabb().end.y,'surfaces':surfaces}
				node.free()
			for p:Transform3D in src[key]:
				var layer:=0
				if group==1:
					layer=added.layer_at[p.origin]
				(result.base if group==0 else result.added).append({'mesh':mesh_key,'pose':pose(p),'layer':layer,'shore':world.shore(p.origin.x,p.origin.z)})
	var views:Dictionary=JSON.parse_string(FileAccess.get_file_as_string('res://tools/scenery/look/views/fuji_lake.json'))
	for k:String in views:
		var v:Array=views[k]
		var p:=Vector3(v[0][0],v[0][1],v[0][2])
		var b:=Basis.from_euler(Vector3(deg_to_rad(v[1][0]),deg_to_rad(v[1][1]),deg_to_rad(v[1][2])))
		result.views[k]=pose(Transform3D(b,p))
	var target:=OS.get_cmdline_user_args()[0]
	var f:=FileAccess.open(target,FileAccess.WRITE)
	f.store_string(JSON.stringify(result))
	f.close()
	print('FUJI COVERAGE EXPORT base=',result.base.size(),' extra=',result.added.size(),' layers=',result.layers)
	world.free()
	quit()
