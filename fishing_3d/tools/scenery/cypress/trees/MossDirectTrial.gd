extends SceneTree
const MOSS:=preload("res://maps/photoreal/CypressMossCurtain.gd")
const SHADER:=preload("res://maps/photoreal/CypressSprayLeaf.gdshader")
func _initialize()->void:
	var b:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/photoreal/cypress/trees/sprays.json"))
	var design:Dictionary=b.moss_curtain
	var mat:=ShaderMaterial.new()
	mat.shader=SHADER
	mat.set_shader_parameter("tissue",2)
	var img:=Image.load_from_file("res://assets/photoreal/cypress/trees/moss_curtain_color.webp")
	img.generate_mipmaps()
	mat.set_shader_parameter("base_map",ImageTexture.create_from_image(img))
	var n:=Image.load_from_file("res://assets/photoreal/cypress/trees/moss_curtain_nt.webp")
	n.generate_mipmaps()
	mat.set_shader_parameter("relief_map",ImageTexture.create_from_image(n))
	mat.set_shader_parameter("keep",PackedFloat32Array(design.near.keep))
	var errors:=0;var checks:=0
	for id:String in design.hosts:
		var g:Dictionary=design.hosts[id]
		var gltf:=GLTFDocument.new();var state:=GLTFState.new()
		var err:=gltf.append_from_file("res://assets/photoreal/cypress/trees/"+id+".glb",state)
		if err!=OK:printerr("actual GLB load failed ",id);quit(1);return
		var root:=gltf.generate_scene(state)
		for l in 4:
			var mesh: ArrayMesh=(root.find_child("l%d"%l,true,false) as MeshInstance3D).mesh
			var m:=mesh.duplicate(false) as ArrayMesh
			m.surface_remove(2)
			MOSS.append(m,g.groups,design.near.cells,l,mat)
			var ar:=m.surface_get_arrays(2);var v:PackedVector3Array=ar[Mesh.ARRAY_VERTEX];var idx:PackedInt32Array=ar[Mesh.ARRAY_INDEX]
			var pmin:=INF;var pmax:=0.
			for a in 12:
				var e:=Vector3(cos(a*TAU/12),0,sin(a*TAU/12))
				var total:=0.
				for j in range(0,idx.size(),3):
					var cr:Vector3=(v[idx[j+1]]-v[idx[j]]).cross(v[idx[j+2]]-v[idx[j]])
					checks+=1
					if cr.length_squared()<1e-12:errors+=1
					total+=absf(cr.dot(e))*.5
				pmin=minf(pmin,total);pmax=maxf(pmax,total)
			checks+=1
			if pmin/pmax<.85:errors+=1
			var rows:int=[5,3,2,2][l];var cards:int=[14,10,4,3][l]
			var ngroups:int=g.groups.size() if l<2 else (g.groups.size()+1)/2
			for k in ngroups:
				var q:Dictionary=g.groups[k*2] if l>=2 else g.groups[k];var c:=Vector3(q.centre[0],q.centre[1],q.centre[2]);var axis:=Vector3(q.axis[0],q.axis[1],q.axis[2])
				for i in cards:
					var first:int=(k*cards+i)*(rows+1)*3
					for j in 3:
						var d:Vector3=v[first+j]-c
						d-=axis*d.dot(axis)
						checks+=1
						if d.length()>float(q.radius)*.97+.095:errors+=1
					checks+=1
					var drop:=v[first+1].y-v[first+rows*3+1].y
					if drop<.44 or drop>2.44:errors+=1
			for s in 2:
				checks+=1
				if mesh.surface_get_arrays(s)!=m.surface_get_arrays(s):errors+=1
			print("MOSS_DIRECT ",id," L",l," triangles ",idx.size()/3," old ",mesh.surface_get_array_index_len(2)/3," azimuth ",pmin/pmax," area ",pmin,"..",pmax)
		root.free()
	print("MOSS_DIRECT checks=",checks," errors=",errors," actual Godot GLTF file decode, atlas mips=",img.get_mipmap_count())
	quit(0 if errors==0 else 1)
