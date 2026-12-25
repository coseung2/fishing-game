extends SceneTree
const TREE:=preload("res://maps/photoreal/CypressTrees.gd")
var checks:=0
var errors:=0
func require(ok:bool, item:String)->void:
	checks+=1
	if not ok:
		errors+=1
		printerr("FAIL ",item)
class World extends Node3D:
	func windy(mat:ShaderMaterial)->ShaderMaterial:
		return mat
func _initialize()->void:
	call_deferred("_test")
func _test()->void:
	var book:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(TREE.DIR+"sprays.json"))
	var design:Dictionary=book.moss_curtain
	var world:=World.new()
	var rng:=RandomNumberGenerator.new();rng.seed=2719;var before:=rng.state
	var start:=Time.get_ticks_usec()
	for id:String in design.hosts:
		var info:Dictionary=design.hosts[id]
		var ratio:=float(info.chosen)/float(info.eligible)
		require(ratio>=.40 and ratio<=.55,"host ratio "+id)
		require(info.groups.size()>=55 and info.groups.size()<=150,"group count "+id)
		var scene:Node=load(TREE.DIR+id+".glb").instantiate()
		var height:float=(scene.find_child("l0",true,false) as MeshInstance3D).mesh.get_aabb().end.y
		for lod in 4:
			var raw:ArrayMesh=(scene.find_child("l%d"%lod,true,false) as MeshInstance3D).mesh
			raw=TREE.ROOTS.tree(raw,id)
			var old_counts:=[raw.surface_get_array_index_len(0),raw.surface_get_array_index_len(1)]
			var m:=TREE._finish(world,raw,id,lod,height,TREE.LEVELS[lod],false)
			for s in 2:
				require(m.surface_get_arrays(s)==raw.surface_get_arrays(s),"original nonmoss geometry "+id+str(s))
				require(m.surface_get_array_index_len(s)==old_counts[s],"original triangle count")
			require(m.get_surface_count()==3,"beard replaced not appended")
			var arrays:=m.surface_get_arrays(2)
			var verts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
			var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
			var colors:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
			var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
			var rows:int=[5,3,2,2][lod];var cards:int=[14,10,4,3][lod]
			var ngroups:int=info.groups.size() if lod<2 else (info.groups.size()+1)/2
			require(verts.size()==ngroups*cards*(rows+1)*3,"card inventory")
			var minproj:=INF
			var maxproj:=0.
			for a in 12:
				var eye:=Vector3(cos(a*TAU/12.),0,sin(a*TAU/12.))
				var projected:=0.
				for j in range(0,indices.size(),3):
					var x:=verts[indices[j]];var y:=verts[indices[j+1]];var z:=verts[indices[j+2]]
					var cross:Vector3=(y-x).cross(z-x)
					require(cross.length_squared()>1e-12,"degenerate")
					projected+=absf(cross.dot(eye))*.5
				minproj=minf(minproj,projected);maxproj=maxf(maxproj,projected)
			require(minproj/maxproj>=.85,"azimuth projected coverage "+id+str(lod))
			for k in ngroups:
				var g:Dictionary=info.groups[k*2] if lod>=2 else info.groups[k]
				var c:=Vector3(g.centre[0],g.centre[1],g.centre[2])
				var axis:=Vector3(g.axis[0],g.axis[1],g.axis[2])
				for card in cards:
					var first:int=(k*cards+card)*(rows+1)*3
					for i in 3:
						var radial:Vector3=verts[first+i]-c
						radial-=axis*radial.dot(axis)
						require(radial.length()<=float(g.radius)*.97+.095,"top attached inside real skeleton bough")
					var drop:float=verts[first+1].y-verts[first+rows*3+1].y
					require(drop>=.44 and drop<=2.44,"hanging length")
					for j in range(first,first+(rows+1)*3):
						require(absf(normals[j].length()-1.)<.001,"normalized")
						require(uv[j].x>=0 and uv[j].x<=1 and uv[j].y>=0 and uv[j].y<=1,"atlas bounds")
						require(absf(colors[j].b-float(g.own))<.006,"stable group key")
			print("MOSS ",id," L",lod," triangles ",indices.size()/3," old ",raw.surface_get_array_index_len(2)/3," azimuth ",minproj/maxproj," projected ",minproj," .. ",maxproj)
		scene.free()
	require(rng.state==before,"independent RNG unchanged")
	world.free()
	print("MOSS_CURTAIN_TRIAL checks=",checks," failures=",errors," CPU us=",Time.get_ticks_usec()-start)
	quit(0 if errors==0 else 1)
