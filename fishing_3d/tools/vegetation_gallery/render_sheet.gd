extends SceneTree
## Vegetation candidates (TreeGen GLBs) on one comparison sheet, Forward+.
## Not part of the game: run.py copies this script and the GLBs into a
## throwaway project outside fishing_3d, imports it, then runs
##   godot --rendering-method forward_plus --path <tmp> --script res://render_sheet.gd ++ <treegen_meta.json> <out dir> <font.ttf>
## Every plant gets the same sky, ground, sun (35 degrees up, from the front
## left) and the same camera distance and angle, and is scaled to fill the
## same cell height (its real size is written under it). Each cell is
## labelled with its names, places, triangle count, Branch Cards mode and seed.
## Writes vegetation_sheet.png, manifest.json and manifest.csv to <out dir>.
## Fails when any imported material is alpha blended: leaves must import as
## alpha scissor (glTF alphaMode MASK) or alpha hash. Prints VEG_GALLERY OK.

const COLUMNS := 6
const SHOT := Vector2i(360, 360)
const LABEL_H := 128
const HEADER_H := 72
const GAP := 4
const FOV := 30.0
const DISTANCE := 7.5
const PITCH := 10.0
## The plant is scaled so its bounding box is at most this tall and wide (m)
## in front of the camera, which sees about 4 m at DISTANCE.
const FIT_HEIGHT := 3.0
const FIT_WIDTH := 3.2
const SUN_ELEVATION := 35.0
## Light from the front left: it travels to the right and away from the camera.
const SUN_YAW := -45.0
## A cell must differ from the same shot without its plant in at least this
## share of pixels, so an empty or black cell cannot pass unseen.
const LEAST_COVER := 0.005

var _font: FontFile
var _view: SubViewport
var _holder: Node3D
var _camera: Camera3D
var _label_view: SubViewport
var _lines: Array[Label] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3:
		printerr("Pass <treegen_meta.json> <out dir> <font.ttf>.")
		quit(2)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	if not parsed is Dictionary:
		printerr("VEG_FAIL cannot read ", args[0])
		quit(1)
		return
	var meta: Dictionary = parsed
	var plants: Array = meta["plants"]
	var out_dir: String = args[1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_font = FontFile.new()
	if _font.load_dynamic_font(args[2]) != OK:
		printerr("VEG_FAIL cannot load font ", args[2])
		quit(1)
		return
	root.size = Vector2i(640, 360)
	_build_stage()
	_build_label()
	var rows := ceili(float(plants.size()) / COLUMNS)
	var width := COLUMNS * (SHOT.x + GAP) + GAP
	var height := HEADER_H + rows * (SHOT.y + LABEL_H + GAP) + GAP
	var sheet := Image.create(width, height, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.11, 0.115, 0.12))
	var treegen: Dictionary = meta["treegen"]
	var header: Image = await _header_image(width, treegen)
	sheet.blit_rect(header, Rect2i(Vector2i.ZERO, header.get_size()), Vector2i.ZERO)

	var bad := 0
	var manifest: Array = []
	for k in plants.size():
		var row: Dictionary = plants[k]
		var file: String = row["file"]
		var packed := load("res://plants/" + file) as PackedScene
		if packed == null:
			printerr("VEG_FAIL ", file, " did not import as a scene")
			bad += 1
			continue
		var plant := packed.instantiate() as Node3D
		if plant == null:
			printerr("VEG_FAIL ", file, " has no 3D root")
			bad += 1
			continue
		_holder.add_child(plant)
		var check := _inspect(plant)
		var problems: Array = check["problems"]
		for problem: String in problems:
			printerr("VEG_FAIL ", file, " ", problem)
		bad += problems.size()
		var real := _fit(plant)
		_set_label(row, check, real)
		for i in 6:
			await RenderingServer.frame_post_draw
		var shot := _view.get_texture().get_image()
		shot.convert(Image.FORMAT_RGBA8)
		var label := _label_view.get_texture().get_image()
		label.convert(Image.FORMAT_RGBA8)
		plant.visible = false
		for i in 3:
			await RenderingServer.frame_post_draw
		var empty := _view.get_texture().get_image()
		empty.convert(Image.FORMAT_RGBA8)
		var cover := _changed_share(shot, empty)
		if cover < LEAST_COVER:
			printerr("VEG_FAIL %s is barely visible in its cell (%.4f of pixels)" % [file, cover])
			bad += 1
		var at := Vector2i(GAP + (k % COLUMNS) * (SHOT.x + GAP), HEADER_H + GAP + (k / COLUMNS) * (SHOT.y + LABEL_H + GAP))
		sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, SHOT), at)
		sheet.blit_rect(label, Rect2i(Vector2i.ZERO, label.get_size()), at + Vector2i(0, SHOT.y))
		var entry := row.duplicate(true)
		entry["godot_triangles"] = check["triangles"]
		entry["godot_vertices"] = check["vertices"]
		entry["godot_materials"] = check["materials"]
		entry["godot_material_modes"] = check["modes"]
		entry["leaf_alpha_godot"] = check["leaf"]
		entry["height_m"] = snappedf(real.y, 0.01)
		entry["cell_cover"] = snappedf(cover, 0.0001)
		entry["sheet_cell"] = [k % COLUMNS, k / COLUMNS]
		manifest.append(entry)
		var triangles := int(row["triangles"])
		var godot_triangles: int = check["triangles"]
		if godot_triangles != triangles:
			print("VEG_NOTE %s Godot counts %d triangles, TreeGen %d" % [file, godot_triangles, triangles])
		var places: Array = row["places_ko"]
		print("VEG_PLANT %s %s tris=%d card=%s seed=%s leaf_gltf=%s leaf_godot=%s height=%.2fm cover=%.3f places=%s" % [
			file, row["ko"], triangles, _card(row), _number(row["seed"]), row["leaf_alpha_gltf"], check["leaf"], real.y, cover,
			"·".join(PackedStringArray(places))])
		plant.queue_free()
		await process_frame

	var error := sheet.save_png(out_dir.path_join("vegetation_sheet.png"))
	if error != OK:
		printerr("VEG_FAIL cannot save the sheet: ", error_string(error))
		bad += 1
	_write_manifest(out_dir, meta, manifest)
	if bad or manifest.size() != plants.size():
		printerr("VEG_FAIL %d problem(s), %d of %d plants drawn" % [bad, manifest.size(), plants.size()])
		quit(1)
		return
	print("VEG_GALLERY %d plants OK" % manifest.size())
	quit(0)


func _build_stage() -> void:
	_view = SubViewport.new()
	_view.size = SHOT
	_view.own_world_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_view.msaa_3d = Viewport.MSAA_4X
	root.add_child(_view)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color("5a7fa8")
	sky.sky_horizon_color = Color("c2ccd2")
	sky.ground_horizon_color = Color("8d8f86")
	sky.ground_bottom_color = Color("3d3b33")
	env.sky.sky_material = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = env
	_view.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-SUN_ELEVATION, SUN_YAW, 0)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 30.0
	_view.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200, 200)
	ground.mesh = plane
	var soil := StandardMaterial3D.new()
	soil.albedo_color = Color("6b6650")
	soil.roughness = 1.0
	ground.material_override = soil
	_view.add_child(ground)
	_holder = Node3D.new()
	_view.add_child(_holder)
	_camera = Camera3D.new()
	_camera.fov = FOV
	_camera.near = 0.05
	_camera.far = 400.0
	_view.add_child(_camera)
	_camera.current = true


func _build_label() -> void:
	_label_view = SubViewport.new()
	_label_view.size = Vector2i(SHOT.x, LABEL_H)
	_label_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_label_view.disable_3d = true
	root.add_child(_label_view)
	var back := ColorRect.new()
	back.color = Color(0.16, 0.165, 0.17)
	back.size = Vector2(SHOT.x, LABEL_H)
	_label_view.add_child(back)
	var sizes := [21, 14, 14, 14, 13]
	for i in sizes.size():
		var line := Label.new()
		line.add_theme_font_override("font", _font)
		var size: int = sizes[i]
		line.add_theme_font_size_override("font_size", size)
		line.add_theme_color_override("font_color", Color(0.95, 0.95, 0.92) if i == 0 else Color(0.8, 0.82, 0.8))
		line.position = Vector2(10, 6 + (0 if i == 0 else 30 + (i - 1) * 22))
		line.size = Vector2(SHOT.x - 20, 26)
		line.clip_text = true
		_label_view.add_child(line)
		_lines.append(line)


func _header_image(width: int, treegen: Dictionary) -> Image:
	var view := SubViewport.new()
	view.size = Vector2i(width, HEADER_H)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.disable_3d = true
	root.add_child(view)
	var back := ColorRect.new()
	back.color = Color(0.11, 0.115, 0.12)
	back.size = Vector2(width, HEADER_H)
	view.add_child(back)
	var commit: String = treegen["commit"]
	var texts := [
		"식생 후보 비교 시트 (실험, 게임에 넣지 않음) — TreeGen %s @%s · Godot %s Forward+" % [
			treegen["version"], commit.substr(0, 7), Engine.get_version_info()["string"]],
		"모든 칸: 같은 하늘·땅, 태양 고도 %d°(왼쪽 앞), 같은 카메라 거리·각도(정면, %d° 내려봄). 칸 높이에 맞춰 크기를 맞췄고 실제 높이는 칸 아래에 적었다." % [
			int(SUN_ELEVATION), int(PITCH)],
	]
	for i in texts.size():
		var line := Label.new()
		line.add_theme_font_override("font", _font)
		line.add_theme_font_size_override("font_size", 22 if i == 0 else 16)
		line.add_theme_color_override("font_color", Color(0.95, 0.95, 0.92))
		line.position = Vector2(12, 8 + i * 32)
		line.text = texts[i]
		view.add_child(line)
	return await _grab(view)


func _grab(view: SubViewport) -> Image:
	for i in 3:
		await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	view.queue_free()
	return image


## Share of pixels where any channel changed by more than 0.08.
func _changed_share(a: Image, b: Image) -> float:
	var changed := 0
	for y in a.get_height():
		for x in a.get_width():
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			if maxf(maxf(absf(p.r - q.r), absf(p.g - q.g)), absf(p.b - q.b)) > 0.08:
				changed += 1
	return float(changed) / (a.get_width() * a.get_height())


## The plant's box in its own space, before scaling.
func _bounds(plant: Node3D) -> AABB:
	var box := AABB()
	var first := true
	var inverse := plant.global_transform.affine_inverse()
	for node: Node in plant.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		var part: AABB = (inverse * mesh_instance.global_transform) * mesh_instance.get_aabb()
		box = part if first else box.merge(part)
		first = false
	return box


## Scale the plant into the frame, stand it at the origin and aim the camera
## at its middle from the fixed distance. Returns its real size in metres.
func _fit(plant: Node3D) -> Vector3:
	var box := _bounds(plant)
	var size := box.size
	var wide := maxf(size.x, size.z)
	var s := minf(FIT_HEIGHT / maxf(size.y, 0.001), FIT_WIDTH / maxf(wide, 0.001))
	var center := box.get_center()
	plant.scale = Vector3.ONE * s
	plant.position = Vector3(-center.x * s, -box.position.y * s, -center.z * s)
	var target := Vector3(0, size.y * s * 0.5, 0)
	var back := Vector3(0, sin(deg_to_rad(PITCH)), cos(deg_to_rad(PITCH)))
	_camera.position = target + back * DISTANCE
	_camera.look_at(target)
	return size


func _set_label(row: Dictionary, check: Dictionary, real: Vector3) -> void:
	var places: Array = row["places_ko"]
	var triangles := int(row["triangles"])
	_lines[0].text = "%s · %s" % [row["ko"], row["en"]]
	_lines[1].text = "TreeGen: %s (%s)" % [row["species"], row["botanical"]]
	_lines[2].text = "장소: %s" % " · ".join(PackedStringArray(places))
	_lines[3].text = "삼각형 %s · 카드 %s · seed %s" % [_thousands(triangles), _card(row), _number(row["seed"])]
	_lines[4].text = "높이 %.2f m · 잎 %s · %s" % [real.y, check["leaf"], row["detail"]]


func _card(row: Dictionary) -> String:
	var mode: String = row["card_mode"]
	return mode.capitalize()


## JSON numbers arrive as floats; print whole ones without ".0".
func _number(value: Variant) -> String:
	if value is float and is_equal_approx(float(value), roundf(float(value))):
		return str(int(value))
	return str(value)


func _thousands(n: int) -> String:
	var digits := str(n)
	var grouped := ""
	for i in digits.length():
		if i and (digits.length() - i) % 3 == 0:
			grouped += ","
		grouped += digits[i]
	return grouped


## Triangles, vertices, materials and each material's transparency as
## imported. A blended material is a problem; so is a leaf that is not cut out.
func _inspect(plant: Node3D) -> Dictionary:
	var triangles := 0
	var vertices := 0
	var materials: Dictionary = {}
	var modes: Dictionary = {}
	var leaf_modes: Dictionary = {}
	var problems: Array = []
	for node: Node in plant.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		var mesh := mesh_instance.mesh as ArrayMesh
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var indices := mesh.surface_get_array_index_len(s)
			var length := mesh.surface_get_array_len(s)
			triangles += (indices if indices > 0 else length) / 3
			vertices += length
			var material := mesh_instance.get_active_material(s)
			if material == null:
				continue
			materials[material] = true
			var material_name := material.resource_name
			var mode := "not a StandardMaterial3D"
			if material is BaseMaterial3D:
				mode = _mode_name((material as BaseMaterial3D).transparency)
			modes[material_name] = mode
			if mode == "alpha_blend" or mode == "alpha_depth_pre_pass":
				problems.append("material \"%s\" imported as %s" % [material_name, mode])
			if material_name.to_lower().contains("leaf"):
				leaf_modes[mode] = true
				if mode != "alpha_scissor" and mode != "alpha_hash":
					problems.append("leaf material \"%s\" is %s, not alpha scissor or hash" % [material_name, mode])
	var leaf: String = "+".join(PackedStringArray(leaf_modes.keys())) if leaf_modes.size() else "no leaf material"
	return {"triangles": triangles, "vertices": vertices, "materials": materials.size(),
		"modes": modes, "leaf": leaf, "problems": problems}


func _mode_name(transparency: int) -> String:
	match transparency:
		BaseMaterial3D.TRANSPARENCY_DISABLED:
			return "opaque"
		BaseMaterial3D.TRANSPARENCY_ALPHA:
			return "alpha_blend"
		BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
			return "alpha_scissor"
		BaseMaterial3D.TRANSPARENCY_ALPHA_HASH:
			return "alpha_hash"
		BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS:
			return "alpha_depth_pre_pass"
	return "unknown"


func _write_manifest(out_dir: String, meta: Dictionary, rows: Array) -> void:
	var document := {
		"treegen": meta["treegen"],
		"godot": Engine.get_version_info()["string"],
		"renderer": RenderingServer.get_current_rendering_method(),
		"render": {"sun_elevation_deg": SUN_ELEVATION, "sun_yaw_deg": SUN_YAW, "camera_distance_m": DISTANCE,
			"camera_pitch_deg": PITCH, "fov_deg": FOV, "fit_height_m": FIT_HEIGHT, "fit_width_m": FIT_WIDTH},
		"places": meta["places"],
		"plants": rows,
	}
	var json := FileAccess.open(out_dir.path_join("manifest.json"), FileAccess.WRITE)
	json.store_string(JSON.stringify(document, "  "))
	json.close()
	var columns := ["id", "ko", "en", "species", "botanical", "places_ko", "treegen_version", "treegen_commit",
		"preset", "detail", "seed", "card_mode", "triangles", "vertices", "materials", "leaf_alpha_gltf", "leaf_alpha_godot",
		"godot_triangles", "height_m", "cell_cover", "glb_bytes", "glb_sha256", "file", "note"]
	var csv := FileAccess.open(out_dir.path_join("manifest.csv"), FileAccess.WRITE)
	csv.store_line(",".join(PackedStringArray(columns)))
	for entry: Dictionary in rows:
		var cells := PackedStringArray()
		for column: String in columns:
			var value: Variant = entry.get(column, "")
			var text: String = " ".join(PackedStringArray(value)) if value is Array else _number(value)
			cells.append("\"%s\"" % text.replace("\"", "\"\""))
		csv.store_line(",".join(cells))
	csv.close()
