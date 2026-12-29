extends "res://tools/CheckedTree.gd"
## CI: (?m)^MIST_FALLS_COLLISION: [1-9]\d* checks, 0 failures$
## 실제 지도의 절벽 메시와 물리 껍질을 같은 광선으로 검사한다. 렌더 없는 시험에서도
## 플레이어가 보는 스캔 배치를 만들되, 충돌과 무관한 먼 산만 생략한다.

const Catalog := preload("res://maps/MapCatalog.gd")
const Valley := preload("res://maps/MistValley.gd")
const Collision := preload("res://maps/photoreal/mist/MistFallsCollision.gd")
const WALK := 1
const WATER_BLOCKS := 1 << 9
# 미세한 절리 홈을 물리에서 메우되, 그보다 큰 보이지 않는 벽은 허용하지 않는다.
const WALL_TOLERANCE := 0.4

var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("MIST_FALLS_COLLISION_FAIL: ", label)


func run() -> void:
	var valley: Node3D = Catalog.create("mist_valley")
	var look: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://maps/photoreal/mist_valley.json"))
	(look["dress"] as Dictionary).erase("hills")
	valley.look = look
	valley.scanned = true
	root.add_child(valley)
	await physics_frame
	await physics_frame
	var rock := valley.get_node_or_null("MistFallsBatholith") as MeshInstance3D
	var solid := valley.get_node_or_null(NodePath(Collision.SHELL_NAME)) as StaticBody3D
	check(rock != null and solid != null, "the live falls build both visible rock and a physics body")
	if rock != null and solid != null:
		check_face(valley, rock, solid)
		check_foot_stones(valley, solid)
	valley.free()
	print("MIST_FALLS_COLLISION: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func check_face(valley: Node3D, rock: MeshInstance3D, solid: StaticBody3D) -> void:
	var mesh := rock.mesh.generate_triangle_mesh()
	check(mesh != null, "the visible rock has triangles")
	if mesh == null:
		return
	var space := valley.get_world_3d().direct_space_state
	var center: float = valley.cx(Valley.FALL_Z)
	for dx: float in [-18.0, -12.0, -6.0, 0.0, 6.0, 12.0, 18.0]:
		for y: float in [2.35, 3.73]:
			var from := valley.to_global(Vector3(center + dx, y, Valley.FALL_Z + 9.0))
			var to := valley.to_global(Vector3(center + dx, y, Valley.FALL_Z - 7.0))
			var face := mesh.intersect_segment(rock.to_local(from), rock.to_local(to))
			var label := "x %+.2f y %.2f" % [dx, y]
			check(not face.is_empty(), "visible cliff at " + label)
			if face.is_empty():
				continue
			for layer: int in [WALK, WATER_BLOCKS]:
				var hit := hit_massif(space, from, to, layer, solid)
				var name_ := "%s layer %d" % [label, layer]
				check(not hit.is_empty(), "physical cliff at " + name_)
				if not hit.is_empty():
					var gap: float = hit.position.distance_to(rock.to_global(face.position))
					check(gap <= WALL_TOLERANCE, "visual/physical gap %.3f m at %s" % [gap, name_])


func hit_massif(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, layer: int, solid: StaticBody3D) -> Dictionary:
	# 둔덕과 기슭 돌이 광선을 먼저 맞아도, 검사 대상 절벽이 그 뒤에 있는지 확인한다.
	var skip: Array[RID] = []
	var query := PhysicsRayQueryParameters3D.create(from, to, layer)
	for _i in 32:
		query.exclude = skip
		var hit := space.intersect_ray(query)
		if hit.is_empty() or hit.get("collider") == solid:
			return hit
		skip.append(hit.rid)
	return {}


func check_foot_stones(valley: Node3D, solid: StaticBody3D) -> void:
	var footprints: Array = solid.get_meta(&"sites", [])
	check(footprints.size() == 7, "all seven foot stones reserve fishing-site footprints")
	check(solid.get_child_count() == footprints.size() + 1, "each foot stone has its own collision shape")
	for child: Node in solid.get_children():
		if child is CollisionShape3D and String(child.name).begins_with("Talus"):
			check(child.shape is ConvexPolygonShape3D, "closed convex shape for " + String(child.name))
	var blocks: Array = valley._site_blocks
	for p: Vector3 in footprints:
		check(blocks.has(p), "the live map's fishing sites respect the foot stone at %s" % str(p))
