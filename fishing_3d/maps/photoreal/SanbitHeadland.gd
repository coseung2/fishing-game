extends 'res://maps/photoreal/ScanDress.gd'
## The wooded headland on the reservoir's west shore: one broad back that comes
## down from the hill to the lake and cuts the walk along the water. The way goes
## round behind it over its low neck, where the lake is out of sight, and comes
## out facing the north bay.
##
## The reservoir's own scatter is left to roll exactly as it did: what stands on
## the new way or on the rock is taken out only where it is set down, so the rest
## of the shore is unchanged.

## The ridge line as (x, z, height of the top above the water).
const RIDGE := [Vector3(-36, -1, 3.6), Vector3(-41, -1, 5.6), Vector3(-46, -1.5, 4.8), Vector3(-52, -2, 2.4), Vector3(-60, -3, 5.6), Vector3(-70, -4, 8.5)]
## The way round behind it, meeting the lake path again at both ends.
const WAY := [Vector2(-38.5, 16.5), Vector2(-46, 11.5), Vector2(-51, 4), Vector2(-52, -3), Vector2(-50, -10), Vector2(-39.5, -17)]
## A short lane off the first bend to the sitting rock at its foot.
const LANE := [Vector2(-46, 11.5), Vector2(-41, 9.2), Vector2(-37.4, 8.2)]
const ROCK := Vector2(-36.6, 8.0)
## A tall old pine on the north bank: the far mark from the arrival spot.
const OLD_PINE := Vector2(-13.5, -38.5)
## A rock away from the back whose underside showed (tests/FloatingRockTrial.gd):
## (x, z) of its middle, and how far it is let down.
const SUNK := Vector3(15.3, -45.2, .5)


static func near(x: float, z: float) -> bool:
	return x < -26.0 and absf(z) < 26.0


static func _off(line: Array, x: float, z: float) -> float:
	var p := Vector2(x, z)
	var best := INF
	for i in line.size() - 1: best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])))
	return best


## Metres from the middle of the way round, or of the lane.
static func way_off(x: float, z: float) -> float:
	return minf(_off(WAY, x, z), _off(LANE, x, z))


## Whether (x, z) is kept clear: within `wide` metres of the way, narrower on
## the lane, or on the sitting rock.
static func on_way(x: float, z: float, wide: float) -> bool:
	if not near(x, z): return false
	return _off(WAY, x, z) < wide or _off(LANE, x, z) < wide * .7 or ROCK.distance_to(Vector2(x, z)) < 2.4


## How high the back stands at (x, z), d metres from the water; -INF out of reach.
static func ridge(x: float, z: float, d: float, noise: FastNoiseLite) -> float:
	if not near(x, z): return -INF
	var p := Vector2(x, z)
	var off := INF
	var top := 0.0
	for i in RIDGE.size() - 1:
		var a := Vector2(RIDGE[i].x, RIDGE[i].y)
		var b := Vector2(RIDGE[i + 1].x, RIDGE[i + 1].y)
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		if p.distance_to(q) < off:
			off = p.distance_to(q)
			top = lerpf(RIDGE[i].z, RIDGE[i + 1].z, a.distance_to(q) / a.distance_to(b))
	# A rock face toward the water, easy flanks from the neck inland.
	var fall := lerpf(1.9, .36, smoothstep(8.0, 13.0, d))
	return top - maxf(0.0, off - 2.2) * fall + noise.get_noise_2d(x * 2.4, z * 2.4) * .55


func colour(x: float, z: float) -> Color:
	if not near(x, z): return super(x, z)
	place.painting = true
	var c: Color = super(x, z)
	place.painting = false
	# Bare granite where the back breaks off.
	var steep: float = place.steepness(x, z)
	if steep > .6: c = c.lerp(Color(.6, .61, .58, 0.0), smoothstep(.6, 1.2, steep))
	return c


func _grow(poses: Dictionary, stand: FastNoiseLite, own_rows: Dictionary) -> void:
	super(poses, stand, own_rows)
	for id: String in poses:
		poses[id] = poses[id].filter(func(t: Transform3D) -> bool:
			return not on_way(t.origin.x, t.origin.z, 1.9) and OLD_PINE.distance_to(Vector2(t.origin.x, t.origin.z)) > 6.0)


func _spread(id: String, poses: Array, from: float, to: float, shade := false, hard := 0.0) -> void:
	if id != 'litter':
		# Worked out once and kept with the place's bake.
		var given := poses
		poses = place.keep('headland_spread', func() -> Array: return _cleared(id, given))
	if not poses.is_empty(): super(id, poses, from, to, shade, hard)


## The scatter with the way and the steep face left clear, the rocks bedded.
func _cleared(id: String, poses: Array) -> Array:
	var stone: bool = Cover.PIECES.get(id, {}).get('stone', false)
	var tall := not (id.begins_with('weed') or id == 'branch')
	var out := func(t: Transform3D) -> bool:
		var x := t.origin.x
		var z := t.origin.z
		return on_way(x, z, 1.1) or (tall and near(x, z) and place.steepness(x, z) > 1.15)
	# A rock is shrunk to nothing rather than taken out of the list: its
	# place in the list picks its shape, and so every other rock's.
	if stone: return settle(id, poses.map(func(t: Transform3D) -> Transform3D: return t.scaled_local(Vector3.ONE * .001) if out.call(t) else t))
	return poses.filter(func(t: Transform3D) -> bool: return not out.call(t))


## How far the underside of a rock stands above the ground at its worst.
func _gap(t: Transform3D, box: AABB) -> float:
	var worst := -INF
	for u in [.14, .5, .86]:
		for v in [.14, .5, .86]:
			var p := t * (box.position + box.size * Vector3(u, .1, v))
			worst = maxf(worst, p.y - float(place.drawn_height(p.x, p.z)))
	return worst


## Beds every rock near the back so that no underside shows: it is lowered
## into the ground, first laid over to the slope where that would bury most of
## it, then made smaller. Rocks elsewhere are left as they were.
func settle(id: String, poses: Array) -> Array:
	var kinds: Array = Cover.forms(place, id)
	if kinds.is_empty(): return poses
	var out := []
	for i in poses.size():
		var t: Transform3D = poses[i]
		var box: AABB = kinds[i % kinds.size()][0].get_aabb()
		var tall := box.size.y * t.basis.get_scale().y
		var middle := t * box.get_center()
		if Vector2(middle.x, middle.z).distance_to(Vector2(SUNK.x, SUNK.y)) < .4: t.origin.y -= SUNK.z
		if not near(t.origin.x, t.origin.z) or tall < .2:
			out.append(t)
			continue
		var laid := false
		for step in 5:
			var over := _gap(t, box) + .12
			if over <= 0.0 or (over <= tall * .5 and laid): break
			if not laid:
				var x := t.origin.x
				var z := t.origin.z
				var up := Vector3(place.drawn_height(x - .6, z) - place.drawn_height(x + .6, z), 1.2,
					place.drawn_height(x, z - .6) - place.drawn_height(x, z + .6)).normalized()
				var axis := Vector3.UP.cross(up)
				if axis.length() > .01: t.basis = Basis(axis.normalized(), Vector3.UP.angle_to(up) * .85) * t.basis
				laid = true
			elif step >= 3:
				break
			else:
				t.basis = t.basis.scaled(Vector3.ONE * .8)
				tall *= .8
		t.origin.y -= maxf(_gap(t, box) + .12, 0.0)
		out.append(t)
	return out


## The reservoir's own wood, then the pines along the back and the old pine.
func wood(groups: Array) -> void:
	super(groups)
	var stand: Dictionary = place.keep('headland_wood', _pines)
	for root: Vector3 in stand.roots: place.solid(root + Vector3.UP * 2, Vector3(.34, 5, .34))
	place.solid((stand.foot as Vector3) + Vector3.UP * 2, Vector3(.6, 5, .6))
	Trees.plant(place, stand.poses, {})


func _pines() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5120
	var poses := {'pine_a': [], 'pine_b': []}
	var stood: Array[Vector2] = []
	var roots: Array[Vector3] = []
	for i in 600:
		if stood.size() >= 34: break
		var along := rng.randi_range(0, RIDGE.size() - 3)
		var at := Vector2(RIDGE[along].x, RIDGE[along].y).lerp(Vector2(RIDGE[along + 1].x, RIDGE[along + 1].y), rng.randf())
		at += Vector2(rng.randf_range(-1.5, 1.5), rng.randf_range(-6.0, 6.0))
		var tall := rng.randf_range(5.0, 8.5)
		var turn := rng.randf() * TAU
		if on_way(at.x, at.y, 2.3) or place.steepness(at.x, at.y) > 1.2 or float(place.height(at.x, at.y)) < .7: continue
		if stood.any(func(q: Vector2) -> bool: return q.distance_to(at) < 2.1): continue
		var root := Vector3(at.x, place.drawn_height(at.x, at.y) - .2, at.y)
		poses['pine_a' if stood.size() % 3 != 0 else 'pine_b'].append(Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * tall), root))
		stood.append(at)
		roots.append(root)
	var foot := Vector3(OLD_PINE.x, place.drawn_height(OLD_PINE.x, OLD_PINE.y) - .15, OLD_PINE.y)
	# It has grown out toward the light over the water.
	var lean := Basis(Vector3.RIGHT, .09)
	poses.pine_a.append(Transform3D(lean * Basis(Vector3.UP, 2.1).scaled(Vector3(1.15, 1, 1.15) * 17.5), foot))
	return {'poses': poses, 'roots': roots, 'foot': foot}


## Undergrowth on the back, granite set into its face, the sitting rock and the
## stones at the old pine's foot, all of them the reservoir's own.
func cover() -> void:
	super()
	var made: Dictionary = place.keep('headland_cover', _bedding)
	_spread('grass', made.green.grass, 15.0, 105.0)
	_spread('fern', made.green.fern, 20.0, 85.0)
	_spread('shrub', made.green.shrub, 20.0, 130.0, true)
	for id: String in made.stones: Cover.spread(place, id, made.stones[id], 30.0, 170.0, true, .45)
	for id: String in made.foot: Cover.spread(place, id, made.foot[id], 30.0, 170.0, true, .45)
	if not made.roots.is_empty(): Cover.spread(place, 'roots', made.roots, 24.0, 120.0, true, .3)


## Where everything on and under the back goes.
func _bedding() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5121
	var green := {'grass': [], 'fern': [], 'shrub': []}
	for i in 1500:
		var along := rng.randi_range(0, RIDGE.size() - 2)
		var x := lerpf(RIDGE[along].x, RIDGE[along + 1].x, rng.randf()) + rng.randf_range(-1.0, 1.0)
		var z := lerpf(RIDGE[along].y, RIDGE[along + 1].y, rng.randf()) + rng.randf_range(-7.0, 7.0)
		var roll := rng.randf()
		var size := rng.randf_range(.6, 1.1)
		var turn := rng.randf() * TAU
		if on_way(x, z, 1.2) or place.steepness(x, z) > 1.1 or float(place.height(x, z)) < .25: continue
		var id := 'grass' if roll < .55 else ('fern' if roll < .9 else 'shrub')
		green[id].append(Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * size), Vector3(x, place.drawn_height(x, z) - .04, z)))
	var stones := {'grey_a': [], 'grey_b': [], 'moss_a': []}
	var kinds := ['grey_a', 'grey_b', 'grey_a', 'moss_a', 'grey_b']
	var laid: Array[Vector2] = []
	for i in 2600:
		var x := rng.randf_range(-56.0, -33.0)
		var z := rng.randf_range(-13.0, 11.0)
		var size := rng.randf_range(.8, 2.1)
		var turn := rng.randf() * TAU
		var tip := rng.randf_range(-.3, .3)
		if on_way(x, z, 1.6 + size * .5) or place.steepness(x, z) < 1.1 or float(place.height(x, z)) < -.35: continue
		var at := Vector2(x, z)
		if laid.any(func(q: Vector2) -> bool: return q.distance_to(at) < .75 + size * .3): continue
		laid.append(at)
		var up := Vector2(place.height(x + .5, z) - place.height(x - .5, z), place.height(x, z + .5) - place.height(x, z - .5)).normalized()
		var bed := at + up * size * .22
		stones[kinds[laid.size() % kinds.size()]].append(Transform3D(
			(Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, tip)).scaled_local(Vector3(1, rng.randf_range(.75, 1.25), 1) * size),
			Vector3(bed.x, place.drawn_height(bed.x, bed.y) - .42 * size, bed.y)))
	# The sitting rock: broad and flat, its top just over the ledge.
	stones.grey_a.append(Transform3D(Basis(Vector3.UP, .4).scaled_local(Vector3(2.6, .55, 2.2)), Vector3(ROCK.x, .02, ROCK.y)))
	for spot: Array in [[.9, .5, 1.5], [-1.0, .2, 1.2], [.2, -.9, 1.0]]:
		var x: float = OLD_PINE.x + spot[0]
		var z: float = OLD_PINE.y + spot[1]
		stones.grey_b.append(Transform3D(Basis(Vector3.UP, spot[0] * 3.0).scaled_local(Vector3.ONE * float(spot[2])),
			Vector3(x, place.drawn_height(x, z) - .4 * float(spot[2]), z)))
	# The foot of the rock at the water: broken stone, gravel and old roots,
	# so no smooth earth meets the lake.
	var foot := {'grey_b': [], 'moss_b': [], 'grey_a': []}
	var roots := []
	var z := -14.0
	while z < 12.0:
		var x := -26.0
		while x > -50.0 and float(place.height(x, z)) < .02: x -= .2
		if ridge(x - 1.0, z, float(place.shore(x - 1.0, z)), place.noise) > .9 and ROCK.distance_to(Vector2(x, z)) > 2.6:
			for k in 7:
				var q := Vector2(x + rng.randf_range(-1.6, .5), z + rng.randf_range(-.45, .45))
				var s := rng.randf_range(.7, 1.3) if k < 2 else (rng.randf_range(.35, .65) if k < 4 else rng.randf_range(.14, .28))
				if on_way(q.x, q.y, 1.6): continue
				var id: String = ['grey_b', 'moss_b', 'grey_a'][k % 3]
				foot[id].append(Transform3D((Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-.3, .3))).scaled_local(Vector3.ONE * s),
					Vector3(q.x, place.drawn_height(q.x, q.y) - .25 * s, q.y)))
			if rng.randf() < .3:
				var q := Vector2(x - rng.randf_range(.5, 1.4), z)
				roots.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(.6, .95)),
					Vector3(q.x, place.drawn_height(q.x, q.y) - .25, q.y)))
		z += .6
	var bedded := {}
	for id: String in stones:
		if stones[id].is_empty(): continue
		# The sitting rock, last of grey_a, keeps the place it was given.
		var sat: Array = stones[id].slice(stones[id].size() - 1) if id == 'grey_a' else []
		var rest: Array = stones[id].slice(0, stones[id].size() - sat.size())
		bedded[id] = settle(id, rest) + sat
	var shore := {}
	for id: String in foot:
		if not foot[id].is_empty(): shore[id] = settle(id, foot[id])
	return {'green': green, 'stones': bedded, 'foot': shore, 'roots': roots}
