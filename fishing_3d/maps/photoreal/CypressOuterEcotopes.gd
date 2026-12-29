extends RefCounted
## 한 번의 장소 생성 동안 물가와 숲이 군락 사이 여백과 밑동 색인을 공유한다.
const Eco := preload("res://maps/photoreal/Ecotope.gd")
const Kit := preload("res://maps/photoreal/NatureKit.gd")
const SEED := 49136087
const MIN_R := 73.0
const MAX_R := 97.0
const RIM := 1.5
const GAP := 1.25
const RULES := {
	"wet_lip": {
		"beds": 8, "step": .52, "main": "sedge", "side": "cattail",
		"shore_m": [-1.2, 1.4, .9], "height_m": [-.14, .16, .07], "cluster_weight": 1.,
	},
	"marsh": {
		"beds": 9, "step": .55, "main": "grass", "side": "sedge",
		"shore_m": [2., 6., 1.], "height_m": [.12, .55, .12], "cluster_weight": 1.,
	},
	"wood_floor": {
		"beds": 32, "step": .57, "main": "fern", "side": "herb",
		"shore_m": [7., 29., 3.], "height_m": [.45, 4., .4], "cluster_weight": 1.,
		"tree_m": [2.5, 5., 2.],
	},
	"edge": {
		"beds": 28, "step": .59, "main": "herb", "side": "grass",
		"shore_m": [8., 55., 4.], "height_m": [.7, 14., 1.], "cluster_weight": 1.,
		"tree_m": [3.6, 10000., 1.25],
	},
}

var beds: Array[Dictionary] = []
var wood := {"stump": [], "log": []}
var occupied := {}
var auditing := false


func dress(world, by: Dictionary, feet: Dictionary, wet: bool, channel: Callable, leaf_pose: Callable) -> void:
	# Audits still run the original planner; ordinary construction reuses the
	# private-RNG plan, preserving shared list identities and wet->dry state.
	if world._construction_rng == null or world.has_meta(&"cypress_outer_audit"):
		_dress_live(world,by,feet,wet,channel,leaf_pose)
		return
	var ran := [false]
	var make := func()->Dictionary:
		ran[0]=true
		var sizes:Dictionary={}
		for key in by: sizes[key]=by[key].size()
		_dress_live(world,by,feet,wet,channel,leaf_pose)
		var delta:Dictionary={}
		for key in by:
			var first:int=sizes.get(key,0)
			if not sizes.has(key) or by[key].size()!=first: delta[key]=by[key].slice(first)
		return {"delta":delta,"feet":feet,"beds":beds,"wood":wood,"occupied":occupied}
	var saved:Dictionary=world.keep("cypress_outer_%s"%("wet" if wet else "dry"),make)
	if ran[0]: return
	for key in saved.delta:
		if not by.has(key): by[key]=[]
		by[key].append_array(saved.delta[key])
	var saved_feet:Dictionary=saved.feet.duplicate(true)
	feet.clear()
	feet.merge(saved_feet)
	beds.assign(saved.beds.duplicate(true))
	wood=saved.wood.duplicate(true)
	occupied=saved.occupied.duplicate(true)

func _dress_live(world, by: Dictionary, feet: Dictionary, wet: bool, channel: Callable, leaf_pose: Callable) -> void:
	auditing = world.has_meta(&"cypress_outer_audit")
	var before := by.duplicate(true) if auditing else {}
	var state: int = world._construction_rng.state if auditing else 0
	for group: Array in by.values():
		for item: Variant in group:
			if item is Transform3D:
				var p := Vector2(item.origin.x, item.origin.z)
				if p.length() >= MIN_R - 1. and p.length() <= MAX_R + 1.:
					_mark(p)
	if wet:
		for trunk: Vector3 in world._trunks:
			_put(feet, Vector3(trunk.x, trunk.z, trunk.y + .45))
	for zone: String in (["wet_lip", "marsh"] if wet else ["wood_floor", "edge"]):
		var rule: Dictionary = RULES[zone]
		var rng := RandomNumberGenerator.new()
		rng.seed = SEED + zone.hash()
		var count := 0
		for attempt in 2000:
			if count >= rule.beds: break
			var angle := rng.randf() * TAU
			var center := Vector2.from_angle(angle) * rng.randf_range(MIN_R + 3., MAX_R - 3.)
			if wet:
				var bank := rng.randf_range(-.3, .6) if zone == "wet_lip" else rng.randf_range(3., 5.)
				center = Vector2(world.CENTER.x, world.CENTER.z) + Vector2.from_angle(angle) * (world.radius_at(angle) + bank)
			var radius := rng.randf_range(3., 5.8)
			if center.length() < MIN_R + 1. or center.length() > MAX_R - 1.: continue
			if not _room(center, radius) or channel.call(center, radius) or world.kit_path(center.x, center.y): continue
			var sample := _sample(world, center, feet)
			if sample.clearance < .5 or Eco.density(rule, sample) < .85: continue
			var bed := {"zone": zone, "center": center, "radius": radius, "plants": {}}
			if zone == "wood_floor":
				_deadwood(world, bed, feet, rng)
			_fill(world, bed, by, feet, rng, leaf_pose)
			beds.append(bed)
			count += 1
	if auditing:
		world.get_meta(&"cypress_outer_audit")[wet] = {
			"before": before, "after": by.duplicate(true), "beds": beds, "wood": wood,
			"rng_clean": state == world._construction_rng.state, "feet": feet,
		}


func _room(center: Vector2, radius: float) -> bool:
	for bed in beds:
		if center.distance_to(bed.center) < radius + bed.radius + GAP: return false
	return true


## CypressLooseRoots의 4m 색인. x, z, 밑동 반지름 순이다.
func _put(index: Dictionary, stem: Vector3) -> void:
	var cell := Vector2i(floori(stem.x / 4.), floori(stem.y / 4.))
	if not index.has(cell): index[cell] = []
	index[cell].append(stem)


func _sample(world, p: Vector2, feet: Dictionary) -> Dictionary:
	var tree := 10000.
	var clearance := 10000.
	var cell := Vector2i((p / 4.).floor())
	for x in range(cell.x - 2, cell.x + 3):
		for z in range(cell.y - 2, cell.y + 3):
			for foot: Vector3 in feet.get(Vector2i(x, z), []):
				var distance := p.distance_to(Vector2(foot.x, foot.y))
				tree = minf(tree, distance)
				clearance = minf(clearance, distance - foot.z)
	return {"shore_m": world.shore(p.x, p.y), "height_m": world.drawn_height(p.x, p.y),
		"tree_m": tree, "clearance": clearance, "cluster": 1.}


func _mark(p: Vector2) -> void:
	var cell := Vector2i(p.floor())
	if not occupied.has(cell): occupied[cell] = []
	occupied[cell].append(p)


func _free(p: Vector2, spacing: float) -> bool:
	var cell := Vector2i(p.floor())
	for x in range(cell.x - 1, cell.x + 2):
		for z in range(cell.y - 1, cell.y + 2):
			for other: Vector2 in occupied.get(Vector2i(x, z), []):
				if p.distance_squared_to(other) < spacing * spacing: return false
	return true


func _deadwood(world, bed: Dictionary, feet: Dictionary, rng: RandomNumberGenerator) -> void:
	var p: Vector2 = bed.center
	if not _free(p, .46) or not Kit.has("stump") or not Kit.has("log"): return
	var node := Node3D.new()
	node.position = Vector3(p.x, 0., p.y)
	node.rotation.y = rng.randf() * TAU
	node.scale = Vector3.ONE * rng.randf_range(.72, 1.)
	var kind := "stump"
	var half: float = Kit.kit().pieces.log.max[0]
	var offset := Vector2.ZERO
	if rng.randf() < .6 and p.length() > MIN_R + 2.5 and p.length() < MAX_R - 2.5:
		# 줄기의 양끝과 중간이 모두 비는 방향을 찾는다.
		for turn in 8:
			offset = Vector2(node.basis.x.x, node.basis.x.z) * half
			if _log_fits(world, p, offset, feet):
				kind = "log"
				break
			node.rotate_y(PI / 8.)
	if kind == "log":
		world._lay_log(node, half)
	else:
		world._seat_stump(node, Kit.kit().pieces.stump.max[0])
	bed["wood"] = kind
	bed["axis"] = offset if kind == "log" else Vector2.ZERO
	wood[kind].append(node.transform)
	node.free()


func _log_fits(world, p: Vector2, offset: Vector2, feet: Dictionary) -> bool:
	for t in [-1., -.5, .5, 1.]:
		var q: Vector2 = p + offset * t
		if _sample(world, q, feet).clearance < .35 or not _free(q, .25): return false
	return true


## 매 군락마다 격자를 돌리고 각 칸 안에서 흔든 뒤 바깥 1.5m의 채택률을 낮춘다.
func _fill(world, bed: Dictionary, by: Dictionary, feet: Dictionary, rng: RandomNumberGenerator, leaf_pose: Callable) -> void:
	var rule: Dictionary = RULES[bed.zone]
	var radius: float = bed.radius
	var step: float = rule.step
	var extent := ceili(radius / step)
	var turn := rng.randf() * TAU
	for x in range(-extent, extent + 1):
		for z in range(-extent, extent + 1):
			var delta := Vector2(x + rng.randf_range(-.39, .39), z + rng.randf_range(-.39, .39)).rotated(turn) * step
			var p: Vector2 = bed.center + delta
			if delta.length() >= radius or p.length() < MIN_R or p.length() > MAX_R: continue
			if world.kit_path(p.x, p.y) or not _free(p, step * .64): continue
			var sample := _sample(world, p, feet)
			if sample.clearance < .25: continue
			sample.cluster = smoothstep(0., RIM, radius - delta.length())
			if not Eco.accepts(rule, sample, rng): continue
			var kind: String = rule.main if rng.randf() < .74 else rule.side
			if bed.zone == "marsh" and sample.height_m < .075: kind = "sedge"
			if bed.has("wood"):
				var gap := delta.length()
				if bed.wood == "log":
					gap = delta.distance_to(Geometry2D.get_closest_point_to_segment(delta, -bed.axis, bed.axis))
				if gap < .6: continue
				if gap < 2.2:
					kind = "fern"
					var leaf: Transform3D = leaf_pose.call(world, p, rng.randf_range(.13, .28), rng.randf() * TAU)
					if leaf.is_finite(): _append(bed, by, "litter", leaf)
			var scale := rng.randf_range(.64, 1.04)
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * scale)
			_append(bed, by, kind, Transform3D(basis, Vector3(p.x, sample.height_m - .024, p.y)))
			_mark(p)


func _append(bed: Dictionary, by: Dictionary, kind: String, pose: Transform3D) -> void:
	by[kind].append(pose)
	if not auditing: return
	if not bed.plants.has(kind): bed.plants[kind] = []
	bed.plants[kind].append(pose)


func draw_wood(world) -> void:
	for kind: String in wood:
		if wood[kind].is_empty(): continue
		var model := Kit.mesh(kind)
		if model.is_empty(): continue
		var poses := []
		for tr: Transform3D in wood[kind]: poses.append(tr * model[1])
		var skin: ShaderMaterial = null
		if kind == "log":
			# 구운 이끼가 윗면 전체를 덮어, 낙우송 통나무만 젖은 껍질과 얼룩 이끼로 바꾼다.
			var own := (model[0] as Mesh).surface_get_material(0) as ShaderMaterial
			if own != null:
				skin = own.duplicate() as ShaderMaterial
				skin.set_shader_parameter("moss_patches", 1.0)
		var node: MultiMeshInstance3D = world.batch(model[0], poses, skin)
		node.name = "CypressOuter_" + kind
		node.visibility_range_end = 110.
