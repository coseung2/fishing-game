extends SceneTree
## Tests the same imported PackedScenes that a placement consumer would instantiate.
## Isolated; does not create a world, read player saves, place props, or touch RNG.
const DIR := "res://assets/photoreal/cypress/loose_roots/"
const TREES := "res://assets/photoreal/cypress/trees/"
var checks := 0
var faults := 0

func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		faults += 1
		if faults < 12: push_error(detail)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var all_tris := 0
	for kind in ["arch", "knee"]:
		for i in range(1, 5):
			var pair_tris := 0
			var bounds: Array[AABB] = []
			for lod in range(2):
				var id := "%s_%02d_l%d" % [kind, i, lod]
				var src := DIR + id + ".glb"
				var pack := load(src) as PackedScene
				check(pack != null,id+" import")
				if not pack: continue
				var scene := pack.instantiate() as Node3D
				check(scene != null,id+" PackedScene")
				if not scene: continue
				var nodes := scene.find_children("*", "MeshInstance3D", true, false)
				if scene is MeshInstance3D: nodes.push_front(scene)
				check(nodes.size() == 1, id+" mesh node count")
				if nodes.is_empty(): scene.free(); continue
				check(scene.find_children("*","CollisionObject3D",true,false).is_empty(),id+" render-only")
				var mi := nodes[0] as MeshInstance3D
				check(mi.transform == Transform3D.IDENTITY,id+" local identity")
				var m := mi.mesh as ArrayMesh
				check(m != null and m.get_surface_count() == 1,id+" one surface")
				if not m: scene.free(); continue
				var a := m.surface_get_arrays(0)
				var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
				var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
				var tang: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
				var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
				var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
				check(tang.size() == v.size()*4 and n.size() == v.size() and uv.size() == v.size(),id+" tangent and UV")
				for j in v.size():
					check(v[j].is_finite() and n[j].is_finite() and absf(n[j].length()-1.0)<.015,id+" finite vertex/normal")
					check(uv[j].is_finite() and uv[j].x>=-.001 and uv[j].x<=1.001,id+" texture period")
					if tang.size() == v.size()*4:
						var tt := Vector3(tang[4*j],tang[4*j+1],tang[4*j+2])
						check(tt.is_finite() and absf(tt.length()-1.0)<.025 and absf(tt.dot(n[j]))<.06,id+" orthonormal tangent frame")
				var tris := ix.size()/3
				pair_tris += tris
				all_tris += tris
				check(tris > 0 and tris <= 1500,id+" triangle budget")
				var box := m.get_aabb()
				bounds.append(box)
				check(box.position.y<-.075,id+" buried support")
				check(box.end.y>.045,id+" above mud")
				if kind=="arch":
					check(box.size.x>=.60 and box.size.x<=1.80,id+" arch length")
				else:
					check(box.end.y>=.30 and box.end.y<=.9,id+" knee exposed height")
				var mat := mi.get_active_material(0) as ShaderMaterial
				check(mat!=null and mat.resource_path == DIR+"RootBark.tres",id+" default scanned bark shader binding")
				if mat:
					check(mat.shader.resource_path == TREES+"BayouTree.gdshader",id+" original shader")
					var paths := {"base_map":"bark_diff.webp","relief_map":"bark_nor.webp","orm_map":"bark_arm.webp"}
					for key in paths:
						var tex := mat.get_shader_parameter(key) as Texture2D
						check(tex!=null and tex.resource_path==TREES+str(paths[key]) and tex.get_width()>0,id+" imported original texture "+str(key))
					check(is_equal_approx(float(mat.get_shader_parameter("model_height")),4.0) and is_zero_approx(float(mat.get_shader_parameter("gust"))),id+" no double root deformation")
				scene.free()
			if bounds.size()==2:
				check((bounds[0].size - bounds[1].size).abs().length()<.05,kind+str(i)+" LOD size change")
			check(pair_tris<=1500,kind+str(i)+" combined LOD budget")
	print("LOOSE_ROOTS_IMPORT_TRIAL engine=%s checks=%d failed=%d total_tris=%d" % [Engine.get_version_info().string,checks,faults,all_tris])
	quit(1 if faults else 0)
