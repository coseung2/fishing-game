extends SceneTree
## CI: (?m)^CYPRESS_TREE_CACHE: [1-9]\d* checks, 0 failures$
## A map owns every mutable mesh and material; only identical state inside
## that map is shared. The cached imported model must remain unchanged.
const TREE := preload("res://maps/photoreal/CypressTrees.gd")
var checks := 0
var failures := 0

class World extends Node3D:
	var registered: Array[ShaderMaterial] = []
	func windy(mat: ShaderMaterial) -> ShaderMaterial:
		mat.set_shader_parameter("gust", 0.28)
		mat.set_shader_parameter("wind_dir", Vector2(0.9, -0.3).normalized())
		registered.append(mat)
		return mat

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("CYPRESS_TREE_CACHE_FAIL ", label)

func _initialize() -> void:
	run.call_deferred()

func mesh_fingerprint(mesh: ArrayMesh) -> PackedByteArray:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes([mesh.get_aabb(), mesh.get_surface_count()]))
	for i in mesh.get_surface_count():
		h.update(var_to_bytes([mesh.surface_get_name(i), mesh.surface_get_format(i), mesh.surface_get_arrays(i)]))
	return h.finish()

func mat_fingerprint(mat: ShaderMaterial) -> Array:
	var out: Array = [mat.shader.resource_path]
	# Explicit input names rather than querying the renderer for uniforms.
	for key in ["tissue","base_map","relief_map","keep","model_height","mirror_only","ranges","share","tint_a","tint_b","gain","through","waxy","water_stem","modeled_bole","foot_wrap","tone","orm_map","gust","wind_dir"]:
		var v: Variant = mat.get_shader_parameter(key)
		out.append(v.resource_path if v is Resource else v)
	return out

func compare_pass(a: ArrayMesh, b: ArrayMesh, label: String) -> void:
	check(mesh_fingerprint(a) == mesh_fingerprint(b), label + " mesh arrays, format, names and AABB")
	check(a.get_surface_count() == b.get_surface_count(), label + " surface count")
	for s in mini(a.get_surface_count(), b.get_surface_count()):
		check(mat_fingerprint(a.surface_get_material(s)) == mat_fingerprint(b.surface_get_material(s)), label + " material " + str(s))

func run() -> void:
	var first := World.new()
	var second := World.new()
	var r := TREE.LEVELS[2]
	var leaf := TREE._leaf(first,"bald_fluted",false,2,20.0,r,false,1.0)
	check(leaf == TREE._leaf(first,"bald_fluted",false,2,20.0,r,false,1.0),"identical leaf inputs share")
	check(leaf == TREE._leaf(first,"bald_fork",false,2,20.0,r,false,1.0),"same cypress foliage uniforms share")
	check(leaf != TREE._leaf(first,"bald_fluted",false,2,20.0,r,true,1.0),"mirror separated")
	check(leaf != TREE._leaf(first,"bald_fluted",false,2,20.0,r,false,0.80),"tone separated")
	check(leaf != TREE._leaf(first,"bald_fluted",false,2,21.0,r,false,1.0),"height separated")
	check(leaf != TREE._leaf(first,"bald_fluted",false,2,20.0,TREE.LEVELS[3],false,1.0),"range separated")
	check(leaf != TREE._leaf(first,"water_oak",false,2,20.0,r,false,1.0),"plant separated")
	check(leaf != TREE._leaf(second,"bald_fluted",false,2,20.0,r,false,1.0),"world separated")
	var moss := TREE._leaf(first,"bald_fluted",true,2,20.0,r,false,1.0)
	check(moss == TREE._leaf(first,"bald_fluted",true,2,20.0,r,false,0.80),"moss ignores tone as its shader always did")
	check(moss != leaf,"moss and leaves separated")
	var bark := TREE._bark(first,"bald_fluted",20.0,r,false,1.0,false)
	check(bark == TREE._bark(first,"bald_fork",20.0,r,false,1.0,false),"identical bark inputs share")
	check(bark != TREE._bark(first,"bald_fluted",20.0,r,false,1.0,true),"modeled bark separated")
	check(bark != TREE._bark(first,"water_oak",20.0,r,false,1.0,false),"oak bark separated")
	var prior_registrations := first.registered.size()
	TREE._leaf(first,"bald_fluted",false,2,20.0,r,false,1.0)
	TREE._bark(first,"bald_fluted",20.0,r,false,1.0,false)
	check(first.registered.size()==prior_registrations,"no duplicate wind registration")
	# Water and modeled inland routes. The imported originals and the eye/mirror
	# passes must remain independent; compare with the old copying entry point.
	for pair in [["bald_fluted",-1,1.0],["water_oak",0,0.58],["bald_fork",0,0.80]]:
		var id: String = pair[0]
		var form: int = pair[1]
		var tone: float = pair[2]
		var key := id if form < 0 else id + "_root" + str(form)
		var scene := (load(TREE.DIR+key+".glb") as PackedScene).instantiate()
		var source := (scene.find_child("l2",true,false) as MeshInstance3D).mesh as ArrayMesh
		var original_mat := source.surface_get_material(0)
		var original_hash := mesh_fingerprint(source)
		var passes := TREE._dressed(first,id,form,tone,{})
		check(passes.size()==6, key+" six passes")
		if passes.size()!=6:
			scene.free()
			continue
		check(TREE._dressed(first,id,form,tone,{})==passes,key+" map-local mesh reuse")
		check(passes[2]!=passes[4],key+" eye/mirror independent")
		check(passes[2].surface_get_material(0)!=passes[4].surface_get_material(0),key+" eye/mirror material independent")
		check(not passes[2].surface_get_material(0).get_shader_parameter("mirror_only") and passes[4].surface_get_material(0).get_shader_parameter("mirror_only"),key+" mirror uniform exact")
		var other_world := TREE._dressed(second,id,form,tone,{})
		check(other_world.size()==6 and other_world[2]!=passes[2] and other_world[2].surface_get_material(0)!=passes[2].surface_get_material(0),key+" independent world meshes and materials")
		var changed_tone := TREE._dressed(first,id,form,tone*0.9,{})
		check(changed_tone.size()==6 and changed_tone[2]!=passes[2],key+" different tone mesh separated")
		check(changed_tone.size()==6 and changed_tone[2].surface_get_material(0).get_shader_parameter("tone")!=passes[2].surface_get_material(0).get_shader_parameter("tone"),key+" different tone uniform preserved")
		var high := (scene.find_child("l0",true,false) as MeshInstance3D).mesh.get_aabb().end.y
		var raw := TREE._geometry(source,id,form)
		var mirror_range := Vector4(-1,1,r.x,r.y)
		var eye_ref := TREE._finish(second,raw,id,2,high,r,false,tone,form>=0)
		var mirror_ref := TREE._finish(second,raw,id,2,high,mirror_range,true,tone,form>=0)
		compare_pass(passes[2],eye_ref,key+" eye")
		compare_pass(passes[4],mirror_ref,key+" mirror")
		var shade_raw := TREE._geometry((scene.find_child("shade",true,false) as MeshInstance3D).mesh,id,form)
		check(mesh_fingerprint(passes[5])==mesh_fingerprint(TREE._open(shade_raw)),key+" open caster geometry")
		check(source.surface_get_material(0)==original_mat and mesh_fingerprint(source)==original_hash,key+" cached GLB untouched")
		scene.free()
	first.free()
	second.free()
	print("CYPRESS_TREE_CACHE: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
