extends "res://tools/CheckedTree.gd"
## CI: (?m)^CYPRESS_OUTER_TRIAL: [1-9]\d* checks, 0 failures$
## 실제 스캔 지형을 두 번 지어 군락, 원래 배열, 전용 난수의 경계를 확인한다.
const Map := preload("res://maps/CypressBayou.gd")
const Outer := preload("res://maps/photoreal/CypressOuterEcotopes.gd")
const Ground := preload("res://maps/photoreal/CypressGround.gd")
const Eco := preload("res://maps/photoreal/Ecotope.gd")

var checked := 0
var failed := 0


func yes(ok: bool, label: String) -> void:
	checked += 1
	if not ok:
		failed += 1
		printerr("CYPRESS_OUTER_FAIL ", label)


func _initialize() -> void:
	run.call_deferred()


func build_map():
	var world := Map.new()
	world.place_id = "cypress_bayou"
	world.scanned = true
	world.enable_private_construction_rng()
	world.set_meta(&"cypress_outer_audit", {})
	world.make()
	yes(world.has_node("CypressShoreDressing/OuterMarsh") and world.has_node("Boles_bank"), "스캔 장면")
	yes(not world.has_meta(&"_cypress_outer_feet"), "밑동 색인 해제")
	yes(world.walk_radius == 71. and world._trunks.size() == 110, "보행 경계와 침수 나무")
	yes(world.bake != null and world.bake.parts.has("ground_0"), "기존 지형 재사용")
	return world


func check_pass(data: Dictionary, wet: bool) -> void:
	yes(data.rng_clean, "장소 난수 보존")
	for kind: String in data.before:
		var original: Array = data.before[kind]
		var poses: Array = data.after[kind]
		yes(poses.slice(0, original.size()) == original, "기존 순서와 변환 보존 " + kind)
		var added := []
		for bed: Dictionary in data.beds:
			if wet == (bed.zone in ["wet_lip", "marsh"]):
				added.append_array(bed.plants.get(kind, []))
		yes(poses.slice(original.size()) == added, "군락 밖에 추가 없음 " + kind)


func check_batches(world, data: Dictionary, wet: bool) -> void:
	var parent: Node = world.get_node("CypressShoreDressing/OuterMarsh") if wet else world
	for kind: String in data.after:
		var added: int = data.after[kind].size() - data.before[kind].size()
		if added == 0: continue
		var pattern := kind + "_*_l0" if wet else "ScanCover_" + kind + "_*_0"
		var count := 0
		for node: MultiMeshInstance3D in parent.find_children(pattern, "MultiMeshInstance3D", false, false):
			yes(node.visibility_range_end > 0., "거리 제한 " + kind)
			count += node.multimesh.instance_count
		var expected: int = added if wet else data.after[kind].size()
		yes(count == expected, "가까운 단계의 실제 식물 수 " + kind)


func check_wood(world, wood: Dictionary) -> void:
	for kind: String in wood:
		var node := world.get_node_or_null("CypressOuter_" + kind) as MultiMeshInstance3D
		yes(node != null and node.multimesh.instance_count == wood[kind].size() and node.visibility_range_end > 0., "고사목 묶음 " + kind)
		for pose: Transform3D in wood[kind]:
			var p := pose.origin
			yes(not Ground._channel(Vector2(p.x, p.z), 2.5), "고사목과 수로")
			if kind == "log":
				for t in [-2.25, 0., 2.25]:
					var at: Vector3 = pose * Vector3(t, 0., 0.)
					yes(at.y <= world.drawn_height(at.x, at.z) + .01, "쓰러진 나무 접지")
			else:
				var low: float = world.drawn_height(p.x, p.z)
				for i in 6:
					var at := Vector2(p.x, p.z) + Vector2.from_angle(i * TAU / 6.) * .48 * pose.basis.x.length()
					low = minf(low, world.drawn_height(at.x, at.y))
				yes(absf(p.y - low + .04 * pose.basis.x.length()) < .001, "그루터기 접지")


func check_beds(world, data: Dictionary) -> void:
	var stats := {}
	var total := 0
	var sampler := Outer.new()
	for zone: String in Outer.RULES:
		stats[zone] = {"beds": 0, "counts": {}, "core": 0, "rim": 0, "core_area": 0., "rim_area": 0.}
	for i in data.beds.size():
		var bed: Dictionary = data.beds[i]
		var rule: Dictionary = Outer.RULES[bed.zone]
		var stat: Dictionary = stats[bed.zone]
		var center: Vector2 = bed.center
		var radius: float = bed.radius
		yes(not bed.plants.is_empty(), "비어 있지 않은 군락")
		yes(radius >= 2. and radius <= 6., "지름 4~12m")
		for j in i:
			var other: Dictionary = data.beds[j]
			yes(center.distance_to(other.center) >= radius + other.radius + 1., "군락 사이 여백")
		stat.beds += 1
		stat.core_area += PI * (radius - 1.5) ** 2
		stat.rim_area += PI * (radius ** 2 - (radius - 1.5) ** 2)
		var near_wood := {"fern": 0, "litter": 0}
		for kind: String in bed.plants:
			yes(kind in [rule.main, rule.side] or (kind == "litter" and bed.has("wood")), "구역별 식물")
			stat.counts[kind] = stat.counts.get(kind, 0) + bed.plants[kind].size()
			for tr: Transform3D in bed.plants[kind]:
				var p := Vector2(tr.origin.x, tr.origin.z)
				var distance := p.distance_to(center)
				yes(distance <= radius and p.length() >= 73. and p.length() <= 97., "외곽 군락 안")
				yes(not Ground._channel(p, .8) and not world.kit_path(p.x, p.y), "길, 수로, 잔교, 낚시 자리")
				var sample := sampler._sample(world, p, data.feet)
				yes(sample.clearance >= .25 and Eco.density(rule, sample) > 0., "밑동 간격과 구역 조건")
				if bed.has("wood") and near_wood.has(kind):
					var gap := distance
					if bed.wood == "log":
						gap = p.distance_to(Geometry2D.get_closest_point_to_segment(p, center - bed.axis, center + bed.axis))
					if gap < 2.21: near_wood[kind] += 1
				var lift: float = tr.origin.y - world.drawn_height(p.x, p.y)
				if kind == "litter":
					yes(lift >= 0. and lift < .006, "낙엽 접지")
				else:
					yes(absf(lift + .024) < .0005, "풀 접지")
					total += 1
					if distance < radius - 1.5: stat.core += 1
					else: stat.rim += 1
		if bed.has("wood"):
			yes(near_wood.fern > 0 and near_wood.litter > 0, "고사목 곁 고사리와 낙엽 " + str(center))
		if "--views" in OS.get_cmdline_user_args():
			print("VIEW ", bed.zone, " ", bed.get("wood", ""), " ", center, " y=", world.drawn_height(center.x, center.y), " r=", radius)
	for zone: String in stats:
		var stat: Dictionary = stats[zone]
		var rule: Dictionary = Outer.RULES[zone]
		yes(stat.beds > 0 and stat.counts.get(rule.main, 0) > stat.counts.get(rule.side, 0) and stat.counts.has(rule.side), "우점종과 동반종 " + zone)
		yes(stat.rim > 0 and stat.core / stat.core_area > 1.5 * stat.rim / stat.rim_area, "가장자리 밀도 " + zone)
		print("CYPRESS_OUTER ", zone, " ", stat)
	yes(total >= 1500 and total <= 4000, "식물 총수 " + str(total))
	print("CYPRESS_OUTER total=", total, " stump=", data.wood.stump.size(), " log=", data.wood.log.size())


func run() -> void:
	var world = build_map()
	var audit: Dictionary = world.get_meta(&"cypress_outer_audit")
	yes(audit.has(true) and audit.has(false), "물가와 숲 배치 실행")
	if audit.has(true) and audit.has(false):
		for wet in [true, false]:
			check_pass(audit[wet], wet)
			check_batches(world, audit[wet], wet)
		check_beds(world, audit[false])
		check_wood(world, audit[false].wood)
		world.free()
		world = build_map()
		var again: Dictionary = world.get_meta(&"cypress_outer_audit")
		yes(audit == again, "두 번 지은 장소의 전체 배치 일치")
	world.free()
	print("CYPRESS_OUTER_TRIAL: %d checks, %d failures" % [checked, failed])
	quit(int(failed > 0))
