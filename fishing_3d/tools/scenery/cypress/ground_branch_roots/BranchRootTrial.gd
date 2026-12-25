extends SceneTree
# Geometry-only fixture using actual imported resource materials.
const DIR := "res://assets/photoreal/cypress/ground_branch_roots/"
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
	for i in range(1,5):
		var pair_tris := 0
		var bounds: Array[AABB] = []
		for lod in range(2):
			var id := "branch_%02d_l%d" % [i,lod]
			var pack := load(DIR+id+".glb") as PackedScene
			check(pack != null,id+" import")
			if not pack: continue
			var scene := pack.instantiate() as Node3D
			check(scene != null,id+" scene")
			if not scene: continue
			var nodes := scene.find_children("*","MeshInstance3D",true,false)
			if scene is MeshInstance3D: nodes.push_front(scene)
			check(nodes.size()==1,id+" one mesh")
			check(scene.find_children("*","CollisionObject3D",true,false).is_empty(),id+" render-only")
			if nodes.is_empty(): scene.free(); continue
			var mi := nodes[0] as MeshInstance3D
			check(mi.transform==Transform3D.IDENTITY,id+" identity")
			var m := mi.mesh as ArrayMesh
			check(m!=null and m.get_surface_count()==1,id+" one surface")
			if not m: scene.free();continue
			var a := m.surface_get_arrays(0)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var tang: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
			var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
			var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			check(n.size()==v.size() and uv.size()==v.size() and tang.size()==v.size()*4,id+" complete arrays")
			for j in v.size():
				check(v[j].is_finite() and n[j].is_finite() and absf(n[j].length()-1)<.015,id+" finite normal")
				check(uv[j].is_finite() and uv[j].x>=-.25 and uv[j].x<=1.75,id+" cylindrical UV")
				if tang.size()==v.size()*4:
					var tt := Vector3(tang[4*j],tang[4*j+1],tang[4*j+2])
					check(tt.is_finite() and absf(tt.length()-1)<.025 and absf(tt.dot(n[j]))<.06,id+" tangent frame")
			var tris := ix.size()/3
			pair_tris+=tris;all_tris+=tris
			check(tris>0 and tris<=1800,id+" budget")
			var box := m.get_aabb();bounds.append(box)
			check(box.size.x>=1.5 and box.size.x<=3,id+" length")
			check(box.position.x<-.23 and box.position.y<-.12,id+" heel buried")
			check(box.end.y>=.04 and box.end.y<=.15,id+" dorsal low")
			var mat := mi.get_active_material(0) as ShaderMaterial
			check(mat!=null and mat.resource_path==DIR+"BranchRootBark.tres",id+" real material")
			if mat:
				check(mat.shader.resource_path==TREES+"BayouTree.gdshader",id+" original shader")
				for key in ["base_map","relief_map","orm_map"]:
					var basename: String = {"base_map":"bark_diff.webp","relief_map":"bark_nor.webp","orm_map":"bark_arm.webp"}[key]
					var tex := mat.get_shader_parameter(key) as Texture2D
					check(tex!=null and tex.resource_path==TREES+basename and tex.get_width()>0,id+" original texture "+key)
				check(is_equal_approx(float(mat.get_shader_parameter("model_height")),4.0) and is_zero_approx(float(mat.get_shader_parameter("gust"))),id+" no shader deformation")
			scene.free()
		if bounds.size()==2: check((bounds[1].size-bounds[0].size).length()<.035,"LOD size")
		check(pair_tris<=1800,"combined LOD budget")
	print("BRANCH_ROOTS_IMPORT_TRIAL engine=%s checks=%d failed=%d triangles=%d" % [Engine.get_version_info().string,checks,faults,all_tris])
	quit(1 if faults else 0)
