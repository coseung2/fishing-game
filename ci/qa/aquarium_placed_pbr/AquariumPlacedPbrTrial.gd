extends SceneTree
## Stock AquariumDecor over a tiny disposable tank. Run through run.py.
## Tests actual post-import PackedScene resources, not rendered pixels or a release PCK.
const DECOR := preload("res://scripts/aquarium/AquariumDecor.gd")
const JOURNAL := preload("res://scripts/aquarium/AquariumDecorJournal.gd")
const FLOOR := preload("res://assets/AquariumPresentation.gd")
const ROOT := "res://assets/aquarium/ornaments/"
const KINDS := ["plant", "stone", "wood"]
const ASSETS := {
	"plant": ["sanbit-creek-rosette.glb", "d4366b5bbc6657ba3ba480cbf1389c96dcbed6013a1e1164d4d82067f54da57c", 5852, 512],
	"stone": ["sanbit-waterworn-cobble.glb", "c2d4125e75ccbddddf35330dd346a5a8830ce0f2552cb4be9a3388f487110a14", 2200, 512],
	"wood": ["sanbit-submerged-root.glb", "588a9d925bef2d72651785512e2bd5ac5ca7ef7ac8664c58625c6d23aa403782", 6400, 768],
}
const CASES := {
	"all": ["plant","stone","wood"],
	"missing-plant": ["","wood","wood"],
	"missing-stone": ["plant","","plant"],
	"missing-wood": ["stone","stone",""],
}
const ROWS := {
	"plant": [Vector2i(0,-1),0],
	"stone": [Vector2i(-1,-1),3],
	"wood": [Vector2i(1,-1),1],
}
var imported: Dictionary = {}
var selected: Array
var checks := 0
var faults := 0


func _initialize() -> void:
	call_deferred("_run")


func ck(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		faults += 1
		printerr("PLACED_PBR_FAIL ",label)
	return ok


func _get_only_source_mesh(scene: PackedScene) -> ArrayMesh:
	var found: Array[ArrayMesh] = []
	if scene == null:
		return null
	var state := scene.get_state()
	for i in range(state.get_node_count()):
		if state.get_node_type(i)!=&"MeshInstance3D":
			continue
		for p in range(state.get_node_property_count(i)):
			if state.get_node_property_name(i,p)==&"mesh":
				var mesh := state.get_node_property_value(i,p) as ArrayMesh
				if mesh!=null:
					found.append(mesh)
	return found[0] if found.size()==1 else null


func _read_actual_import(kind: String, source_kind: String) -> void:
	var path: String = ROOT+String(ASSETS[kind][0])
	if source_kind.is_empty():
		ck(not FileAccess.file_exists(path) and not ResourceLoader.exists(path,"PackedScene"),
			"missing control genuinely absent, no stale import for "+kind)
		return
	if not ck(FileAccess.get_sha256(path)==ASSETS[source_kind][1] and ResourceLoader.exists(path,"PackedScene"),
		"raw exact authored source and materialized scene at "+path):
		return
	var scene := ResourceLoader.load(path,"PackedScene") as PackedScene
	var mesh := _get_only_source_mesh(scene)
	if not ck(scene!=null and scene.resource_path==path and mesh!=null and mesh.get_surface_count()==1,
		"real editor import, one actual mesh surface at "+path):
		return
	var mat := mesh.surface_get_material(0) as StandardMaterial3D
	ck(mesh.surface_get_primitive_type(0)==Mesh.PRIMITIVE_TRIANGLES \
		and mesh.surface_get_array_index_len(0)==int(ASSETS[source_kind][2])*3,
		"exact independent authored primitive/geometry "+kind+"<-"+source_kind)
	if source_kind!=kind:
		ck(mesh.surface_get_array_index_len(0)!=int(ASSETS[kind][2])*3 and mat!=null,
			"invalid control is a real other species of prop, not a failed importer "+kind)
	imported[kind]={"scene":scene,"mesh":mesh,"material":mat}


func _texture_size(texture: Texture2D, side: int) -> bool:
	return texture!=null and texture.get_width()==side and texture.get_height()==side


func _placed(dec: Node3D, row: Dictionary, mark: String) -> void:
	var kind: String = row.kind
	var index := KINDS.find(kind)
	var wanted: String = selected[index]
	var prop := dec.get_node_or_null("Ornament_%d" % int(row.id)) as MeshInstance3D
	if not ck(prop!=null and prop.mesh!=null and prop.mesh.get_surface_count()==1,
		mark+" real committed prop "+kind):
		return
	var x := float(row.x)*JOURNAL.GRID
	var z := float(row.z)*JOURNAL.GRID
	var wanted_position := Vector3(x,FLOOR._sand_y(x,z)-.025,z)
	ck(prop.get_parent()==dec and prop.get_child_count()==0 and prop.layers==1<<18 \
		and prop.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF \
		and prop.position.is_equal_approx(wanted_position) and is_equal_approx(prop.rotation.y,float(row.turn)*PI*.5),
		mark+" stock parent/layer and exact saved placement "+kind)
	var shape: Dictionary = dec.get("_v_shape")
	var pbr_cache: Dictionary = dec.get("_placed_pbr")
	if wanted==kind:
		if not ck(imported.has(kind),mark+" true positive must load imported input "+kind):
			return
		var data: Dictionary = imported[kind]
		var mat := data.material as StandardMaterial3D
		ck(pbr_cache.has(kind) and pbr_cache[kind]==data.mesh \
			and prop.mesh==data.mesh and prop.mesh!=shape[kind],mark+" original imported object chosen, not fallback "+kind)
		ck(prop.material_override==null and prop.get_surface_override_material(0)==null \
			and mat!=null and prop.get_active_material(0)==mat and mat==prop.mesh.surface_get_material(0),
			mark+" exact native surface material object active with no tint/overrides "+kind)
		if mat!=null:
			var side: int = ASSETS[kind][3]
			ck(mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED \
				and _texture_size(mat.albedo_texture,side) and _texture_size(mat.roughness_texture,side) \
				and mat.roughness_texture_channel==BaseMaterial3D.TEXTURE_CHANNEL_GREEN \
				and (mat.cull_mode==BaseMaterial3D.CULL_DISABLED if kind=="plant" else mat.cull_mode==BaseMaterial3D.CULL_BACK) \
				and (not mat.normal_enabled and mat.normal_texture==null if kind=="plant" else mat.normal_enabled and _texture_size(mat.normal_texture,side)),
				mark+" linked original albedo/roughness and exact per-kind normal map policy "+kind)
		print("PLACED_PBR_INPUT ",mark," ",kind," expected=original ready=",pbr_cache.get(kind)!=null)
	else:
		ck(pbr_cache.has(kind) and pbr_cache[kind]==null and prop.mesh==shape[kind] \
			and prop.material_override==dec.get("_underwater") and prop.get_active_material(0)==dec.get("_underwater") \
			and prop.material_override is ShaderMaterial,mark+" exact explicit procedural + caustic fallback "+kind)
		if not wanted.is_empty():
			ck(imported.has(kind) and prop.mesh!=imported[kind].mesh,
				mark+" mismatched successfully imported model NOT displayed "+kind)
		print("PLACED_PBR_INPUT ",mark," ",kind," expected=","missing" if wanted.is_empty() else "incompatible"," ready=",pbr_cache.get(kind)!=null)


func _fixture(label: String, kinds: Array) -> void:
	var file := "user://qa-only-%s.json" % label
	var j := JOURNAL.new(file)
	for kind: String in kinds:
		ck(j.place(kind,ROWS[kind][0],ROWS[kind][1])==OK,label+" actual unchanged journal commit "+kind)
	var save_sha := FileAccess.get_sha256(file)
	var tank := Node3D.new()
	root.add_child(tank)
	tank.position.y = 220.0
	var camera := Camera3D.new()
	tank.add_child(camera)
	camera.position.z = 3.6
	camera.fov = 48.0
	camera.make_current()
	var back := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(20,12,.12)
	back.mesh = box
	tank.add_child(back)
	back.position.z = -2.0
	var light := OmniLight3D.new()
	tank.add_child(light)
	var lake_eye := Camera3D.new()
	root.add_child(lake_eye)
	FLOOR.install(back,lake_eye)
	var before := tank.get_children()
	for stage in range(2):
		var decor := DECOR.new()
		back.add_child(decor)
		decor.configure(camera,file,Callable(FLOOR,"_sand_y"))
		decor.set_active(true)
		var tag := label+"-"+str(stage)
		var rows := decor.snapshot()
		ck(rows==JOURNAL.new(file).snapshot() and rows.size()==kinds.size(),tag+" unchanged journal identity after fresh controller attach")
		for row: Dictionary in rows:
			_placed(decor,row,tag)
		ck(tank.get_children()==before and decor.position==Vector3(0,0,2) \
			and camera.get_cull_mask_value(19) and not lake_eye.get_cull_mask_value(19),
			tag+" actual backdrop ownership and original three direct child roles")
		decor.set_active(false)
		decor.free()
	ck(FileAccess.get_sha256(file)==save_sha,label+" display/reinstantiate never rewrites journal")
	lake_eye.free()
	tank.free()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var version := Engine.get_version_info()
	if not ck(args.size()==2 and CASES.has(args[0]) and version.hash=="14d19694e0c88a3f9e82d899a0400f27a24c176e" \
		and DisplayServer.get_name()=="headless","exact supported headless version and known test mode"):
		quit(3)
		return
	if not ck(args[1]==OS.get_user_data_dir() and args[1].ends_with("/Sanbit isolated placed PBR QA") \
		and DirAccess.get_files_at("user://").is_empty() and DirAccess.get_directories_at("user://").is_empty(),
		"refuse non-fixture profile or any existing fixture data"):
		quit(4)
		return
	var genuine_font := load("res://Gowun.ttf") as FontFile
	if not ck(genuine_font!=null and genuine_font.has_char(0xc218) and genuine_font.has_char(0xb0b0),
		"real original font, no placeholder"):
		quit(5)
		return
	selected=CASES[args[0]]
	for i in range(KINDS.size()):
		_read_actual_import(KINDS[i],selected[i])
	if args[0]=="all":
		for kind: String in KINDS:
			_fixture("single-"+kind,[kind])
	_fixture("mixed-or-all",KINDS)
	print("AQUARIUM_PLACED_PBR ",args[0],": ",checks," checks, ",faults," failures")
	quit(0 if faults==0 else 1)
