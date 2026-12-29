extends "res://tools/CheckedTree.gd"
## maps/photoreal/ScanDress.gd on a place that is not the reservoir: a pond off
## to one side with a jetty, a path and a hut. What it lays has to keep off the
## water and out of whatever the place says is kept clear, stand on the ground,
## and come out the same twice.
## CI: (?m)^scan dress checks: 0 failures$

const PLACE := """extends 'res://maps/MapBase.gd'
const POND := Vector2(14, -10)
func shore(x, z): return Vector2(x, z).distance_to(POND) - 17.0
func height(x, z): return clampf(shore(x, z) * .16, -2.0, 3.0)
func ground_color(x, z) -> Color: return dress.colour(x, z)
# Headless runs have no scans (Fidelity.scan); the terrain then wears plain cloth.
func scan_ground(cells: int, step: float, main_id: String, alt_id: String, uv := .25, alt_uv := .3, ao := .55):
	var land = super(cells, step, main_id, alt_id, uv, alt_uv, ao)
	var a := load('res://nature/forest_floorDiffuse.webp')
	var b := load('res://nature/forest_floornor_gl.webp')
	return land if land != null else ground(cells, step, a, b, uv, ao, [a, b, alt_uv, 1.0])
func trail(_x: float, _z: float, d: float) -> float: return d - 6.0
func kit_path(x: float, z: float) -> bool: return absf(shore(x, z) - 6.0) < 1.2
func kit_clear(x: float, z: float, margin: float) -> bool:
	return maxf(absf(x), absf(z)) < 46.0 - margin and not (absf(x - 14.0) < 2.0 + margin and z > 0.0 - margin and z < 14.0 + margin) and yard(x, z) > margin
func paved(x: float, z: float) -> bool: return absf(x - 14.0) < 2.0 and z > 0.0 and z < 14.0
func yard(x: float, z: float) -> float: return maxf(absf(x + 20.0) - 3.0, absf(z + 10.0) - 3.0)
func walls() -> Array: return [[Vector2(-17, -13), Vector2(-17, -7), Vector2(1, 0)]]
func landmarks() -> Array: return [.4, 2.0, -1.6]
var told := 0
func feet() -> void:
	told += 1
	dress.posts.append(Vector2(16.4, 13))
	_soil.foot(Vector2(16.4, 13), Vector2.ZERO, 0.0, .08, .34, .8, .9)
func build() -> void:
	look = {'dress': {'middle': [POND.x, POND.y], 'span': 84.0, 'stones': 30, 'wood': {'reach': 30.0}}}
	dress = load('user://scan_dress_kept.gd').new(self)
	dress.lay(100, 'forest_leaves_03', 'forest_ground_04', .43, .32)
	var groups := [[], [], [], []]
	for i in 160:
		var at := Vector2.from_angle(i * 2.4) * (14.0 + i * .18)
		if shore(at.x, at.y) > 3.0 and kit_clear(at.x, at.y, 1.0): groups[i % 4].append(Transform3D(Basis().scaled(Vector3.ONE * 9.0), Vector3(at.x, height(at.x, at.y) - .35, at.y)))
	dress.wood(groups)
	dress.cover()
	dress.turn(.5)
"""
## Keeps what it lays: a headless run's flocks do not remember where they stand.
const KEPT := """extends 'res://maps/photoreal/ScanDress.gd'
var kept := {}
func _spread(id: String, poses: Array, near: float, far: float, shade := false, hard := 0.0) -> void:
	super(id, poses, near, far, shade, hard)
	if not kept.has(id): kept[id] = PackedVector3Array()
	for t: Transform3D in poses: kept[id].append(t.origin)
"""
var failures := 0


func check(ok: bool, what: String) -> void:
	if ok: print('PASS: ', what)
	else:
		failures += 1
		printerr('FAIL: ', what)


func _initialize() -> void: run.call_deferred()


func build() -> Node3D:
	var place = load('user://scan_dress_place.gd').new()
	place.place_id = 'scan_dress_trial'
	place.scanned = true
	place.make()
	return place


func run() -> void:
	FileAccess.open('user://scan_dress_place.gd', FileAccess.WRITE).store_string(PLACE)
	FileAccess.open('user://scan_dress_kept.gd', FileAccess.WRITE).store_string(KEPT)
	var place = build()
	check(place._soil != null and place.dress.soil == place._soil, 'the place gets its fine ground')
	check(place.told == 1 and place.dress.posts.size() == 1, 'the place is asked once what stands in the ground')
	var all: Dictionary = place.dress.kept
	var count := 0
	var wet := 0
	var shut := 0
	var off := 0
	for id: String in all:
		for at: Vector3 in all[id]:
			count += 1
			var d: float = place.shore(at.x, at.z)
			var stone := id.begins_with('moss_') or id.begins_with('grey_')
			if d < (-3.4 if stone else -.8): wet += 1
			if place.paved(at.x, at.z) or place.yard(at.x, at.z) < 0.0: shut += 1
			if absf(at.y - place.drawn_height(at.x, at.z)) > .75: off += 1
	print('laid ', count, ' of ', all.keys())
	for id in ['grass', 'fern', 'litter', 'branch', 'weed_moss', 'stump_a', 'moss_a']: check(all.has(id), id + ' grows or lies here')
	check(place.find_children('ScanCover_*', 'MultiMeshInstance3D', true, false).size() > 50, 'and is drawn')
	check(count > 3000, 'the ground is covered')
	check(wet == 0, 'nothing is planted out in the water (%d)' % wet)
	check(shut == 0, 'nothing on the boards or inside the hut (%d)' % shut)
	check(off == 0, 'all of it stands on the ground (%d off)' % off)
	for a in 12:
		var at: Vector3 = place.round_shore(a * TAU / 12.0, 1.5)
		if absf(place.shore(at.x, at.z) - 1.5) > .02: failures += 1; printerr('FAIL: round_shore at ', a)
	var again = build()
	check(var_to_bytes(again.dress.kept) == var_to_bytes(all), 'it comes out the same twice')
	for built in [place, again]:
		# A place without weather() never takes these in.
		for loose: Node in [built.sun, built.reflection, built.mirror]: if loose.get_parent() == null: loose.free()
		built.free()
	for name in ['place', 'kept']: DirAccess.remove_absolute(ProjectSettings.globalize_path('user://scan_dress_%s.gd' % name))
	print('scan dress checks: ', failures, ' failures')
	quit(1 if failures > 0 else 0)
