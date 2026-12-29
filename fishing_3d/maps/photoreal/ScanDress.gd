extends RefCounted
## Dresses a place in scans: its soil, its wood, everything that grows and lies
## under it, and the ground heaped round whatever stands in it. The place
## itself says only where things are, by the questions at the end of
## MapBase.gd's kit section (shore, trail, yard, doorway, paved, walls, feet,
## ...), and how thick and in what season by the "dress" rows of its look
## (maps/photoreal/<place>.json).
##
## In the order a place calls them:
##   dress = ScanDress.new(self)          before its ground
##   dress.lay(cells, main, alt, ...)     the soil; ground_color() may return dress.colour(x, z)
##   dress.wood(groups)                   trees on the spots given, growth between them, the hills
##   dress.cover()                        grass, weeds, leaves, stones, deadwood, boulders
##   dress.turn(share)                    water plants gone to straw
##
## "dress" rows, each with what it is when left out:
##   seed 20261222, stand 77      the cover's two random streams
##   middle [0, 0]                the middle of the water, which bushes lean toward
##   span 150, stones 56          metres across that are covered; half the width with loose stones
##   green 0                      how far grass and herbs are green yet rather than straw
##   soil ffffff                  the bare soil's own colour over the scan's
##   gravel_tint ffffff           the same for the pebble bank and its bars
##   stony false                  the second scan is pebbles, for banks and bars alone
##   flat 1                       how much the fallen leaves still curl
##   shade 1                      how dark the ground is under the wood on the slopes
##   soaked 1                     how light the ground is where the water has just been
##   hill_look {uniform: value}   the hills' own (ForestHill.gdshader)
##   under 0                      young growth between the hills' nearer trees
##   thick 0                      more grass and fern on the wood's floor, up to about .4
##   inland 34                    how far from the water things grow, m
##   ferns true                   false where turf takes the ferns' place
##   deadwood true, boulders true whether stumps and loose rocks lie about
##   moss 1                       how many of the moss pads on the ground stay
##   leaves 1                     how much of the wood's leaf is down: 1 late October
##   gravel 130                   tries at a loose stone per square metre of waterline
##   wood {seed 404, young 7719, reach 62, slope [x0, z0, x1, z1], turning {id: share}}
##   hills [name, edge, sink, trees to]   none
##   far_turning {id: share}      which of the hills' trees have turned

const GroundPatch := preload('res://maps/photoreal/GroundPatch.gd')
const Trees := preload('res://maps/photoreal/ScanTrees.gd')
const Cover := preload('res://maps/photoreal/ScanCover.gd')
const Hills := preload('res://maps/photoreal/ScanHills.gd')
const WEEDS := ['weed_plantain', 'weed_nettle', 'weed_sorrel', 'weed_dandelion', 'weed_sedge', 'weed_stems', 'weed_clover', 'weed_nettle']
const STONES := ['86827a', '736f69', '958c7c', '645e55', '857460', 'a39a88', '524e49', '8a765f', '6f665c', 'b0a896']
## Which trees may stand on a spot of each of the four kinds.
const KINDS := [['pine_a', 'pine_b'], ['broad_a', 'broad_a'], ['fir_a', 'fir_b'], ['broad_b', 'broad_a']]

var place
var rows := {}
## The relief ground, null where its height scans are missing.
var soil = null
## Posts and trunks near enough to walk up to, in plan; feet() adds posts.
var posts: Array[Vector2] = []
var trunks: Array[Vector2] = []
var middle := Vector2.ZERO
var _rng := RandomNumberGenerator.new()
var _sets := {}


func _init(world) -> void:
	place = world
	rows = world.look.get('dress', {})
	var m: Array = rows.get('middle', [0.0, 0.0])
	middle = Vector2(m[0], m[1])


static func ready() -> bool:
	return Trees.ready() and Cover.ready()


# --- The soil -----------------------------------------------------------------

## The terrain in two scans with the fine relief over it. calm: see
## GroundPatch.lay(). sheen: how much dry ground shines (Ground.gdshader).
func lay(cells: int, main_id: String, alt_id: String, uv: float, alt_uv: float, relief := Vector2(.075, .085), calm := [], sheen := .12) -> bool:
	var land = place.scan_ground(cells, 1.0, main_id, alt_id, uv, alt_uv, .55)
	if land == null: return false
	var worn: ShaderMaterial = land.material_override
	worn.set_shader_parameter('steep', .25)
	worn.set_shader_parameter('sheen', sheen)
	if GroundPatch.ready_for(main_id, alt_id):
		soil = GroundPatch.lay(place, land, 1.0, cells * .5, main_id, alt_id, relief, calm)
		place._soil = soil
	for child in land.get_children():
		if child is StaticBody3D: child.set_meta(&'footstep_surface', &'soil')
	return true


## The ground's tint and main/alt mask at a point: leaf litter under the wood,
## a pebble bank that darkens wet toward the water, the bed under it, and the
## trodden path.
func colour(x: float, z: float) -> Color:
	var noise: FastNoiseLite = place.noise
	var d: float = place.shore(x, z)
	var n := noise.get_noise_2d(x * 2.3 + 17.0, z * 2.3 - 9.0)
	var wob := noise.get_noise_2d(x * 1.1 - 5.0, z * 1.1 + 23.0)
	var mottle := .86 + .16 * n
	# Forest floor: leaf litter with mossier patches, darkening up the slope
	# into the shaded wooded rim.
	var forest := Color(.98, .86, .62) * mottle
	var moss := smoothstep(.15, .85, noise.get_noise_2d(x * .7 + 50.0, z * .7 + 8.0))
	forest = forest.lerp(Color(.72, .80, .46), moss * .5)
	if rows.has('soil'): forest *= Color(rows.soil)
	var up := smoothstep(20.0, 34.0, d + wob * 3.0)
	forest = forest.lerp(Color(.55, .43, .27) * mottle, up * .95 * float(rows.get('shade', 1.0)))
	# Under the wood on the far slopes hardly any sun reaches the ground.
	forest = forest.lerp(Color(.21, .20, .11) * mottle, smoothstep(25.0, 38.0, d + wob * 4.0) * .95 * float(rows.get('shade', 1.0)))
	var path := 1.0 - smoothstep(.7, 1.9, absf(float(place.trail(x, z, d)) + wob * .7))
	# Litter creeps over its sides in tongues and lies about on it.
	var strewn := noise.get_noise_2d(x * 5.3 + 11.0, z * 5.3 - 47.0) * .75 + noise.get_noise_2d(x * 11.0 - 7.0, z * 11.0 + 5.0) * .45
	path = clampf(path * (.86 + strewn * .9) - (1.0 - path) * maxf(-strewn, 0.0) * .8, 0.0, 1.0)
	var trail := Color(.80, .80, .78) * mottle
	if rows.get('stony', false): trail *= Color(rows.get('soil', 'ffffff'))
	# Pebble bank: dry at the top, damp dark, a saturated wet film at the
	# waterline and a darker bed below it.
	var bank := maxf(1.0 - smoothstep(1.1, 2.7, d + wob * 1.0), place.open_gravel(x, z))
	var dry := Color(.84, .80, .72) * mottle
	if rows.has('gravel_tint'): dry *= Color(rows.gravel_tint)
	var damp := 1.0 - smoothstep(.6, 2.2, d)
	var wet := 1.0 - smoothstep(-.15, .42, d)
	var k := lerpf(1.25, 1.18, damp) * lerpf(1.0, .80, wet)
	# Darkens only with depth: one vertex to the metre, a steep bank would
	# carry the bed's colour up out of the water.
	k *= lerpf(1.0, float(rows.get('soaked', 1.0)), smoothstep(-1.6, -.2, d) * (1.0 - smoothstep(.15, 1.3, d + wob * .8)))
	if d < 0.0: k *= lerpf(.34, 1.0, smoothstep(-5.0, -.4, d))
	var pebble := dry * k
	# The bed: brown silt between the stones, and leaves that have sunk and
	# lie in the hollows, the more the deeper.
	var under := smoothstep(-.4, -1.8, d)
	pebble = pebble.lerp(Color(.62, .54, .40) * mottle * k, under * .75)
	var sunk := under * smoothstep(-.12, .30, noise.get_noise_2d(x * 1.9 + 70.0, z * 1.9 - 31.0) + .10)
	pebble = pebble.lerp(Color(.62, .45, .24) * mottle * k, sunk)
	# Late October: the leaves have only begun to come down, and lie in drifts
	# with bare soil between them.
	var laid := float(rows.get('leaves', 1.0)) * lerpf(.38, 1.0, smoothstep(-.32, .30, noise.get_noise_2d(x * 3.1 - 20.0, z * 3.1 + 64.0) + .10 * n))
	var tint := forest.lerp(pebble, clampf(bank, 0.0, 1.0))
	tint = tint.lerp(trail, path * (1.0 - clampf(bank, 0.0, 1.0)))
	# Two scans only: where the second is pebbles, the first is the wood's soil
	# and its paths alike.
	if rows.get('stony', false): return Color(tint.r, tint.g, tint.b, clampf(1.0 - bank + sunk * .5, 0.0, 1.0))
	return Color(tint.r, tint.g, tint.b, clampf(maxf((1.0 - maxf(bank, path)) * laid, sunk * .9), 0.0, 1.0))


# --- The wood -----------------------------------------------------------------

## Scanned trees on the spots given, so trunks stand where the place put their
## solids; young growth between and below them; and the hills beyond. groups:
## for each of KINDS, transforms whose y scale is the height wanted (m).
func wood(groups: Array) -> void:
	var own_rows: Dictionary = rows.get('wood', {})
	var poses := {'pine_a': [], 'pine_b': [], 'fir_a': [], 'fir_b': [], 'broad_a': [], 'broad_b': []}
	var stand := FastNoiseLite.new()
	stand.seed = int(own_rows.get('seed', 404))
	stand.frequency = .05
	for k in 4:
		for t: Transform3D in groups[k]:
			var h := t.basis.y.length()
			var own := fposmod(sin(t.origin.x * 12.9898 + t.origin.z * 78.233) * 43758.5453, 1.0)
			var id: String = KINDS[k][int(own * 2.0)]
			# Stands of tall old trees, middling wood and gaps grown up in
			# saplings, so the far shore is a skyline and not a hedge.
			var age := stand.get_noise_2d(t.origin.x, t.origin.z) + (own - .5) * .5
			var grown := lerpf(.58, 1.62, smoothstep(-.42, .5, age))
			# Here and there an old one stands clear over all the rest.
			if fposmod(own * 31.7, 1.0) > .93 and not id.begins_with('broad'): grown *= 1.32
			if age < -.24: grown = lerpf(.2, .42, fposmod(own * 5.77, 1.0))
			# The bank's own birch and maple, among its pines.
			if k != 1 and k != 3 and stand.get_noise_2d(t.origin.x * 2.2 + 90.0, t.origin.z * 2.2) > -.02: id = 'broad_a' if own < .7 else 'broad_b'
			# No pine hangs its needles in the face of whoever walks the path.
			if id.begins_with('pine') and place.shore(t.origin.x, t.origin.z) < 9.5: id = 'broad_a'
			var leafy := id.begins_with('broad')
			var tall := (h * (.82 if leafy else 1.2) + (1.0 if leafy else 1.6)) * grown
			# The front rank is young: the slope behind shows over it.
			if place.across(t.origin.x, t.origin.z): tall *= lerpf(.62, 1.0, smoothstep(9.0, 26.0, place.shore(t.origin.x, t.origin.z)))
			# The low forked scan is an old tree already at seven metres.
			if id == 'broad_b': tall = minf(tall, 6.8)
			var wide := lerpf(.9, 1.18, fposmod(own * 7.31, 1.0))
			poses[id].append(Transform3D(Basis(t.basis.get_rotation_quaternion()).scaled(Vector3(wide, 1, wide) * tall), t.origin + Vector3.UP * (.22 - place.sunk_foot(t.origin.x, t.origin.z) * place.sunk_by(tall))))
	_grow(poses, stand, own_rows)
	if soil != null:
		for id in poses:
			for t: Transform3D in poses[id]:
				var d: float = place.shore(t.origin.x, t.origin.z)
				if d > 22.0: continue
				var at := Vector2(t.origin.x, t.origin.z)
				var girth := clampf(t.basis.y.length() * .017, .08, .3)
				soil.foot(at, Vector2.ZERO, 0.0, girth, .3 + girth * 1.6, .75, .95)
				if d < 14.0: trunks.append(at)
		place.feet()
	Trees.plant(place, poses, own_rows.get('turning', {}))
	var hills: Array = rows.get('hills', [])
	if not hills.is_empty() and Hills.ready(hills[0]): Hills.build(place, hills[0], hills[1], hills[2], hills[3])


## Bushes along the water and leaning out over it, and saplings and brush up
## the slope across it.
func _grow(poses: Dictionary, stand: FastNoiseLite, own_rows: Dictionary) -> void:
	var young := RandomNumberGenerator.new()
	young.seed = int(own_rows.get('young', 7719))
	var reach := float(own_rows.get('reach', 62.0))
	# Broadleaf bushes and small firs in clumps, with open bank between them.
	for i in 2600:
		var x := young.randf_range(-reach, reach) + middle.x
		var z := young.randf_range(-reach, reach) + middle.y
		var d: float = place.shore(x, z)
		var roll := young.randf()
		var spun := young.randf() * TAU
		var pick := young.randf()
		if d < 1.3 or d > 13.0 or place.kit_path(x, z) or not place.kit_clear(x, z, 3.0): continue
		if place.keeps_view(x, z, d): continue
		# Close along the inner side of the path, thinner toward the water.
		var beside := d > 6.8 and d < 9.6
		if stand.get_noise_2d(x * 2.6 - 40.0, z * 2.6) < (-.16 if beside else .06 + (.16 if d < 3.5 else 0.0)): continue
		var tall := lerpf(.9, 3.1, roll * roll) * (1.0 if d > 3.5 else .7)
		var id := 'broad_a' if pick < .62 or beside else ('broad_b' if pick < .72 or d < 7.0 else ('fir_b' if pick < .88 else 'pine_b'))
		var broad := lerpf(1.15, 1.9, fposmod(pick * 7.0, 1.0)) if id.begins_with('broad') else 1.1
		poses[id].append(Transform3D(Basis(Vector3.UP, spun).scaled(Vector3(broad, 1, broad) * tall), Vector3(x, place.height(x, z) - .05 - place.sunk_foot(x, z) * place.sunk_by(tall), z)))
	# Round the far water they lean out over it, so the bank is leaves down to
	# the waterline, with gaps to stand and cast from.
	for i in 5200:
		var x := young.randf_range(-reach, reach) + middle.x
		var z := young.randf_range(-reach, reach) + middle.y
		var d: float = place.shore(x, z)
		var roll := young.randf()
		var spun := young.randf() * TAU
		var pick := young.randf()
		if place.near_stance(x, z) or not place.kit_clear(x, z, 4.0): continue
		var wet := d > .25 and d < 2.6
		if not wet and (d < 6.9 or d > 13.0): continue
		if stand.get_noise_2d(x * 2.1 + 200.0, z * 2.1) < (-.24 if wet else -.36): continue
		if young.randf() > (.85 if wet else .55): continue
		var tall := lerpf(1.1, 2.7, roll) if wet else lerpf(1.3, 4.2, roll * roll)
		var id := 'broad_a' if pick < .8 else ('broad_b' if pick < .92 or wet else 'fir_b')
		var broad := lerpf(1.3, 2.0, fposmod(pick * 7.0, 1.0)) if id != 'fir_b' else 1.1
		# Toward the light over the water.
		var out: Vector3 = place.toward_water(x, z)
		var lean := Basis(out.cross(Vector3.UP).normalized(), -.28 if wet else -.06)
		poses[id].append(Transform3D(lean * Basis(Vector3.UP, spun).scaled(Vector3(broad, 1, broad) * tall), Vector3(x, place.height(x, z) - .12 - place.sunk_foot(x, z) * place.sunk_by(tall), z)))
	# Saplings and brush all up the far slope, over what was bare ground.
	var slope: Array = own_rows.get('slope', [])
	if slope.is_empty(): return
	for i in 5200:
		var x := young.randf_range(slope[0], slope[2])
		var z := young.randf_range(slope[1], slope[3])
		var roll := young.randf()
		var spun := young.randf() * TAU
		var pick := young.randf()
		var d: float = place.shore(x, z)
		if d < 11.0 or d > 46.0 or roll > .30: continue
		var id := 'broad_a' if pick < .66 else ('broad_b' if pick < .80 else 'fir_b')
		var wide := lerpf(1.2, 1.9, fposmod(pick * 9.0, 1.0)) if id != 'fir_b' else 1.15
		poses[id].append(Transform3D(Basis(Vector3.UP, spun).scaled(Vector3(wide, 1, wide) * lerpf(1.6, 4.6, roll * 3.3)), Vector3(x, place.height(x, z) - .15 - place.sunk_foot(x, z), z)))


# --- What grows and lies under it ----------------------------------------------

func _put(list: String, x: float, z: float, s: float, sink := .03) -> void:
	var h: float = place.drawn_height(x, z) + (soil.heaped(x, z) if soil != null else 0.0)
	var up := Vector3(place.drawn_height(x - .5, z) - place.drawn_height(x + .5, z), 1.6, place.drawn_height(x, z - .5) - place.drawn_height(x, z + .5)).normalized()
	var b := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, _rng.randf() * TAU)
	_sets[list].append(Transform3D(b.scaled_local(Vector3.ONE * s), Vector3(x, h - sink, z)))


func _spread(id: String, poses: Array, near: float, far: float, shade := false, hard := 0.0) -> void:
	Cover.spread(place, id, poses, near, far, shade, hard)


## A weed of the kinds that come up against a wall or a post.
func _weed() -> String: return WEEDS[_rng.randi() % 8]


## Meadow on the bank, ferns, herbs and brush along the wood's edge thinning
## into litter under the trees, and stumps, roots, fallen branches and mossy
## boulders where the ground would carry them. Whatever kit_clear() keeps free
## gets only blown leaves and twigs, and paved() nothing.
func cover() -> void:
	_rng.seed = int(rows.get('seed', 20261222))
	var stand := FastNoiseLite.new()
	stand.seed = int(rows.get('stand', 77))
	stand.frequency = .085
	for id in ['weed_plantain', 'weed_clover', 'weed_dandelion', 'weed_sorrel', 'weed_nettle', 'weed_sedge', 'weed_stems', 'weed_moss',
			'bank', 'grass', 'meadow', 'fern', 'shrub', 'herb', 'dock', 'branch', 'litter']: _sets[id] = []
	_green(float(rows.get('green', 0.0)))
	# Every spot is asked for its height five times over, seconds on a big
	# place, and always comes out the same; so does the chance left after it.
	var sown: Array = place.keep('sown', func() -> Array:
		_sow(stand)
		return [_sets.duplicate(true), _rng.state])
	_sets = sown[0].duplicate(true)
	_rng.state = sown[1]
	if soil != null: _plant_feet()
	for id in rows.get('without', []): _sets[id] = []
	for row in [['grass', 'bank', 17.0, 115.0], ['grass', 'grass', 15.0, 105.0], ['meadow', 'meadow', 17.0, 90.0], ['fern', 'fern', 20.0, 85.0],
			['herb', 'herb', 13.0, 46.0], ['dock', 'dock', 12.0, 34.0], ['shrub', 'shrub', 20.0, 130.0, true], ['branch', 'branch', 14.0, 42.0]]:
		_spread(row[0], _sets[row[1]], row[2], row[3], row.size() > 4)
	# Leaves and weeds take their height from the relief ground's own map;
	# without it they would hang in the air, so they are left out.
	var pads := float(rows.get('moss', 1.0))
	if pads < 1.0: _sets.weed_moss = _sets.weed_moss.slice(0, int(_sets.weed_moss.size() * pads))
	var down := float(rows.get('leaves', 1.0))
	if down < 1.0: _sets.litter = range(int(_sets.litter.size() * down)).map(func(i: int) -> Transform3D: return _sets.litter[int(i / down)])
	if rows.has('flat'): _sets.litter = _sets.litter.map(func(t: Transform3D) -> Transform3D: return t.scaled_local(Vector3(1, float(rows.flat), 1) * lerpf(.5, 1.12, fposmod(sin(t.origin.x * 41.3 + t.origin.z * 17.9) * 4375.5, 1.0))))
	if soil != null:
		_spread('litter', _sets.litter, 9.0, 30.0, true)
		soil.dress(Cover.skin(place, 'litter'))
		place.leaf_shade = Cover.skin(place, 'litter').next_pass
		soil.dress(place.leaf_shade)
		for id: String in _sets:
			if id.begins_with('weed'):
				soil.dress(Cover.skin(place, id))
				_spread(id, _sets[id], 7.0, 26.0 if id != 'weed_moss' else 20.0, id != 'weed_moss')
		_scatter_stones(stand)
	if rows.get('deadwood', true): _deadwood()
	if rows.get('boulders', true): _boulders()
	_sets.clear()


## Sets how green the standing growth is. The skins outlive a place, so one
## without the row puts them back to what they were.
func _green(share: float) -> void:
	for id in ['grass', 'meadow', 'fern', 'shrub', 'herb', 'dock']:
		var skin: ShaderMaterial = Cover.skin(place, id)
		var piece: Dictionary = Cover.PIECES[id]
		skin.set_shader_parameter('season', float(piece.get('season', .45)) * (1.0 - share))
		skin.set_shader_parameter('tint_a', Color(piece.tint[0]).lerp(Color('b9cf86'), share))
		skin.set_shader_parameter('tint_b', Color(piece.tint[1]).lerp(Color('8fae62'), share))


func _sow(stand: FastNoiseLite) -> void:
	var step := .92
	var n := int(float(rows.get('span', 150.0)) / step)
	for j in n:
		for i in n:
			var x := (i - n * .5 + _rng.randf()) * step + middle.x
			var z := (j - n * .5 + _rng.randf()) * step + middle.y
			var roll := _rng.randf()
			var size := _rng.randf()
			var d: float = place.shore(x, z)
			# The waterline: leaves the ripples have carried in, and sedge
			# leaning out over them from the last of the soil.
			if d > -.35 and d < .75 and place.kit_clear(x, z, .3):
				if _rng.randf() < .62: _put('litter', x, z, _rng.randf_range(.45, .85), -.012 if d > 0.0 else .0)
				if d > -.1 and stand.get_noise_2d(x * 1.3 + 55.0, z * 1.3) > -.08 and _rng.randf() < .42:
					for k in _rng.randi_range(2, 4): _put('weed_sedge', x + _rng.randfn(0.0, .16), z + _rng.randfn(0.0, .16), _rng.randf_range(1.2, 2.1), .02)
				if d > .05 and _rng.randf() < .22: _put('weed_moss', x, z, _rng.randf_range(.7, 1.5), .0)
			if d < .35 or d > float(rows.get('inland', 34.0)): continue
			if not place.kit_clear(x, z, .3):
				# The yard round a building: no beds of plants, but the same
				# leaves and twigs blow over it as everywhere.
				if place.paved(x, z) or place.yard(x, z) < .15: continue
				if _rng.randf() < .42: _put('litter', x, z, lerpf(.7, 1.15, _rng.randf()), .0)
				if _rng.randf() < .34 and not place.doorway(x, z, 1.7): _put(_weed() if _rng.randf() < .35 else WEED_LOW[_rng.randi() % 3], x, z, _rng.randf_range(.7, 1.2), .0)
				if _rng.randf() < .16: _put('branch', x, z, _rng.randf_range(.12, .36), -.045)
				if _rng.randf() < .10 and place.yard(x, z) > .8 and not place.doorway(x, z, 2.2): _put('grass', x, z, _rng.randf_range(.35, .7))
				continue
			var trail := absf(float(place.trail(x, z, d)))
			# Feet and wind keep the trail's middle nearly clear; its sides gather.
			if d > .9 and _rng.randf() < (.16 if trail < 1.0 else (.6 if trail < 1.5 else 1.0)) - smoothstep(14.0, 30.0, d) * .7:
				_put('litter', x, z, lerpf(.8, 1.2, _rng.randf()), .0)
				if trail > 1.8 and _rng.randf() < .45: _put('litter', x + _rng.randf_range(-.5, .5), z + _rng.randf_range(-.5, .5), lerpf(.6, 1.0, _rng.randf()), .0)
			# Twigs shed by the trees over them.
			if d > 1.6 and _rng.randf() < (.10 if trail < 1.4 else .34): _put('branch', x + _rng.randf_range(-.4, .4), z, _rng.randf_range(.12, .42), -.045)
			if trail < 1.0 + size * .5: continue
			# Floods keep a gravel bar nearly bare.
			var bare: float = place.open_gravel(x, z)
			if bare > 0.0 and _rng.randf() < bare * .9: continue
			var lush := stand.get_noise_2d(x, z)
			# Low weeds between the grasses, in drifts of their own kind, and
			# moss where the wood keeps the ground damp.
			var kin := stand.get_noise_2d(x * 1.7 + 300.0, z * 1.7)
			if _rng.randf() < .30 - smoothstep(10.0, 24.0, d) * .18:
				_put('weed_clover' if kin > .18 else ('weed_plantain' if kin > -.08 else ('weed_dandelion' if kin > -.26 else 'weed_sorrel')), x + _rng.randf_range(-.3, .3), z, _rng.randf_range(.75, 1.3), .0)
			if _rng.randf() < .07 + smoothstep(4.0, 14.0, d) * .12: _put('weed_moss', x + _rng.randf_range(-.4, .4), z + _rng.randf_range(-.4, .4), _rng.randf_range(.6, 1.6), .0)
			if d < 8.0:
				if roll < .74 + lush * .3: _put('bank', x, z, lerpf(.62, 1.12, size))
				elif roll < .80 and d > 1.2: _put('meadow', x, z, lerpf(.6, 1.0, size))
				elif roll < .835 and trail < 2.6: _put('dock', x, z, lerpf(.7, 1.2, size))
				elif roll < .87: _put('herb', x, z, lerpf(.6, 1.0, size))
				if d > 1.3 and _rng.randf() < .022 + maxf(lush, 0.0) * .06: _put('shrub', x, z, lerpf(.5, .95, size), .08)
			else:
				var shade := smoothstep(9.0, 26.0, d)
				var thick := float(rows.get('thick', 0.0))
				if roll < lerpf(.5, .17, shade) + lush * .35 + thick * .4: _put('grass', x, z, lerpf(.5, 1.0, size))
				elif roll < lerpf(.56, .27, shade) + maxf(-lush, 0.0) * .5 + thick: _put('fern' if rows.get('ferns', true) else ('meadow' if size < .3 else 'grass'), x, z, lerpf(.75, 1.45, size) * (1.0 if rows.get('ferns', true) else .62))
				elif roll < .62: _put('herb', x, z, lerpf(.6, 1.1, size))
				if _rng.randf() < lerpf(.05, .016, shade) + maxf(lush, 0.0) * .05: _put('shrub', x, z, lerpf(.65, 1.15, size), .08)
				elif _rng.randf() < .02: _put('branch', x, z, lerpf(.7, 1.4, size), -.02)

const WEED_LOW := ['weed_plantain', 'weed_clover', 'weed_dandelion']


## Grass, weeds and blown leaves gather where a foot or a mower does not reach:
## along the walls and round posts, trunks and boulders.
func _plant_feet() -> void:
	for side in place.walls():
		var along: Vector2 = side[1] - side[0]
		for i in int(along.length() * 5.0):
			var p: Vector2 = side[0] + along * _rng.randf() + side[2] * (.36 + absf(_rng.randfn(0.0, .18)))
			var pick := _rng.randf()
			if place.shore(p.x, p.y) < 1.2 or place.doorway(p.x, p.y, 1.6): continue
			_put('grass' if pick < .30 else ('meadow' if pick < .38 else _weed()), p.x, p.y, _rng.randf_range(.4, .85) if pick < .38 else _rng.randf_range(.75, 1.25))
			if _rng.randf() < .55:
				var m: Vector2 = p + side[2] * _rng.randf_range(-.16, .1)
				_put('weed_moss', m.x, m.y, _rng.randf_range(.5, 1.1), .0)
		for i in int(along.length() * 1.6):
			var p: Vector2 = side[0] + along * _rng.randf() + side[2] * _rng.randf_range(.3, .75)
			_put('litter', p.x, p.y, _rng.randf_range(.45, .8), .0)
	for p in posts:
		for i in 4:
			var q: Vector2 = p + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(.1, .3)
			_put('grass' if i < 1 else _weed(), q.x, q.y, _rng.randf_range(.6, 1.0))
	for t in trunks:
		if _rng.randf() < .25: continue
		for i in _rng.randi_range(2, 4):
			var q: Vector2 = t + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(.24, .55)
			_put(['grass', 'fern', _weed(), 'weed_moss'][_rng.randi() % 4], q.x, q.y, _rng.randf_range(.45, .95))
		_put('litter', t.x + _rng.randf_range(-.3, .3), t.y + _rng.randf_range(-.3, .3), _rng.randf_range(.6, .9), .0)


## Loose stones, each its own: thick along the waterline, where the water has
## washed the soil out from between them, thinning up the bank, with small
## ones trodden into the path.
func _scatter_stones(stand: FastNoiseLite) -> void:
	var laid: Dictionary = place.keep('stones', func() -> Dictionary:
		var spots: Array = soil.bed_stones(_stone_spots(stand), _rng)
		return {'rows': spots, 'rng': _rng.state})
	_rng.state = laid.rng # Whatever is placed next goes on from there.
	soil.stones(place, laid.rows)


func _stone(darker := .25) -> Color:
	return Color(STONES[_rng.randi() % STONES.size()]).darkened(_rng.randf() * darker)


func _stone_spots(stand: FastNoiseLite) -> Array:
	var spots := []
	var half := int(rows.get('stones', 56))
	var gravel := float(rows.get('gravel', 130.0))
	for j in range(-half, half):
		for i in range(-half, half):
			var d0: float = place.shore(i + .5 + middle.x, j + .5 + middle.y)
			if d0 < -4.5 or d0 > 13.0: continue
			var patchy := clampf(1.0 + stand.get_noise_2d(i * 3.1 + 40.0, j * 3.1) * 2.2, .35, 1.9)
			# Only as many tries as the likeliest spot in this square needs.
			var bar: float = place.open_gravel(i + .5 + middle.x, j + .5 + middle.y) * .10
			var most := maxf(1.0 if d0 < 3.9 else (.11 if d0 < 8.9 else .013), bar)
			for k in int(ceilf(gravel * patchy * most)):
				var x := i + _rng.randf() + middle.x
				var z := j + _rng.randf() + middle.y
				var d := d0 if d0 > 8.0 or d0 < -3.0 else float(place.shore(x, z))
				var trail := absf(float(place.trail(x, z, d)))
				var bank := maxf(smoothstep(-3.6, -.4, d) * (1.0 - smoothstep(.9, 2.3, d)), bar)
				var chance := maxf(maxf(bank, .10 * (1.0 - smoothstep(.9, 1.6, trail))), .012)
				if _rng.randf() * most > chance or place.yard(x, z) < .12: continue
				var size := minf(.036 * pow(maxf(_rng.randf(), .002), -.5), lerpf(.12, .32, bank))
				spots.append([x, z, size, _stone(), _rng.randf_range(.08, .4) + .14 * smoothstep(1.0, 2.0, d)])
	# A building's footing: fieldstones set shoulder to shoulder under the
	# walls, chinked with small ones.
	for side in place.walls():
		var along: Vector2 = side[1] - side[0]
		var n := int(along.length() / .235)
		for i in n:
			var p: Vector2 = side[0] + along * ((i + _rng.randf_range(.3, .7)) / n) + side[2] * _rng.randf_range(-.02, .07)
			spots.append([p.x, p.y, _rng.randf_range(.27, .44), _stone(.2), _rng.randf_range(.30, .5)])
			for k in 3:
				var q: Vector2 = side[0] + along * _rng.randf() + side[2] * (.12 + absf(_rng.randfn(0.0, .16)))
				spots.append([q.x, q.y, _rng.randf_range(.05, .15), _stone(), _rng.randf_range(.2, .5)])
	spots.append_array(place.set_stones())
	return spots.filter(func(s: Array) -> bool: return place.stone_ok(s[0], s[1], s[2]))


## Stumps and roots at the wood's edge.
func _deadwood() -> void:
	var dead := {'stump_a': [], 'stump_b': [], 'roots': []}
	var ids := ['stump_a', 'stump_b', 'roots', 'stump_b', 'stump_a']
	for i in 26:
		for t in 40:
			var at: Vector3 = place.round_shore(_rng.randf() * TAU, _rng.randf_range(7.4, 20.0))
			if not place.kit_clear(at.x, at.z, 2.0) or place.kit_path(at.x, at.z) or not place.kit_tree_ok(Vector2(at.x, at.z)): continue
			var id: String = ids[i % ids.size()]
			var s := _rng.randf_range(.75, 1.2)
			dead[id].append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(at.x, place.drawn_height(at.x, at.z) - .12 * s, at.z)))
			break
	for id in dead: _spread(id, dead[id], 24.0, 120.0, true, .3)


## Boulders in groups at the place's landmarks, a big one with smaller ones
## round its foot, most of them half in the water; some lone ones in the wood;
## and loose stones washed along the waterline.
func _boulders() -> void:
	var stones := {'moss_a': [], 'moss_b': [], 'grey_a': [], 'grey_b': []}
	for a: float in place.landmarks():
		var at: Vector3 = place.round_shore(a, _rng.randf_range(-.6, .5))
		if not place.kit_clear(at.x, at.z, 2.2): continue
		var big := _rng.randf_range(.55, 1.05)
		_bed(stones, 'moss_a' if _rng.randf() < .7 else 'grey_a', at.x, at.z, big, .34)
		for k in _rng.randi_range(2, 5):
			var q := at + Vector3(_rng.randfn(0.0, 1.0), 0, _rng.randfn(0.0, 1.0)).normalized() * _rng.randf_range(1.1, 2.6)
			if not place.kit_clear(q.x, q.z, 1.0): continue
			_bed(stones, ['moss_b', 'grey_b', 'moss_b'][k % 3], q.x, q.z, _rng.randf_range(.28, .7), .22)
	for s: Array in place.set_boulders(): _bed(stones, s[0], s[1], s[2], s[3], s[4])
	for i in 34:
		var at: Vector3 = place.round_shore(_rng.randf() * TAU, _rng.randf_range(8.0, 26.0))
		if place.kit_clear(at.x, at.z, 2.0) and not place.kit_path(at.x, at.z): _bed(stones, ['moss_a', 'moss_b', 'grey_b'][i % 3], at.x, at.z, _rng.randf_range(.35, .8), .3)
	for id in stones: _spread(id, stones[id], 30.0, 170.0, true, .45)
	stones = {'moss_a': [], 'moss_b': [], 'grey_a': [], 'grey_b': []}
	for i in 260:
		var at: Vector3 = place.round_shore(_rng.randf() * TAU, _rng.randf_range(-1.3, 3.4))
		if place.kit_clear(at.x, at.z, .2): _bed(stones, ['grey_b', 'moss_b', 'grey_a'][i % 3], at.x, at.z, _rng.randf_range(.12, .2) + pow(_rng.randf(), 2.4) * .2, .2)
	for id in stones: _spread(id, stones[id], 9.0, 60.0)


func _bed(stones: Dictionary, id: String, x: float, z: float, s: float, drop: float) -> void:
	var b := Basis(Vector3.UP, _rng.randf() * TAU) * Basis(Vector3.RIGHT, _rng.randf_range(-.18, .18))
	# Soil and shade close round it (its scan is about 1.3 times s across).
	if soil != null and s > .2: soil.foot(Vector2(x, z), Vector2.ZERO, 0.0, s * .62, .16 + s * .22, .7, .8)
	stones[id].append(Transform3D(b.scaled_local(Vector3.ONE * s), Vector3(x, place.drawn_height(x, z) - drop * s, z)))


## Late in the year in the shallows: reeds, sedge and lily pads going to straw.
## share: how far, 0 to 1.
func turn(share: float) -> void:
	for node: GeometryInstance3D in place.find_children('*', 'GeometryInstance3D', true, false):
		var mesh: Mesh = node.multimesh.mesh if node is MultiMeshInstance3D and node.multimesh != null else (node.mesh if node is MeshInstance3D else null)
		if mesh == null or mesh.get_surface_count() == 0: continue
		var worn: Material = node.material_override
		if worn == null: worn = node.get_active_material(0) if node is MeshInstance3D else mesh.surface_get_material(0)
		if worn is ShaderMaterial and worn.shader != null and worn.shader.resource_path == place.FOLIAGE: node.set_instance_shader_parameter('season', share)
