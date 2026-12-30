extends RefCounted
## Columnar basalt: lava that shrank as it cooled into close-set prisms of four
## to seven sides, their tops worn into a floor of polygons and their seaward
## faces standing as organ pipes. Every prism is its own: the cells of a
## shaken hexagonal grid (Voronoi), each broken off at its own height.

const JOINT := .011 # Half the open crack between two prisms, m.


## A field of prisms over `area` (x, z, width, depth), `cell` metres from one to
## the next. top: Callable(x, z) -> the height a prism there is broken off at,
## or -INF for none. foot: Callable(x, z) -> how far down it has to reach.
## Returns the arrays of one mesh.
static func shape(area: Rect2, cell: float, top: Callable, foot: Callable, seed_value: int) -> Array:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	var wide := int(area.size.x / cell) + 1
	var deep := int(area.size.y / (cell * .866)) + 1
	var sites := {}
	# The lava cooled faster in some places than in others: prisms crowd here
	# and swell there, from half the usual width to half as much again.
	var pace := FastNoiseLite.new()
	pace.seed = seed_value
	pace.frequency = .24 / cell
	pace.fractal_octaves = 2
	for j in range(-2, deep + 2):
		for i in range(-2, wide + 2):
			var off := Vector2(_chance(i, j, 1, seed_value) - .5, _chance(i, j, 2, seed_value) - .5) * cell * .60
			var p := area.position + Vector2((i + .5 * (j & 1)) * cell, j * cell * .866)
			sites[Vector2i(i, j)] = p + off + Vector2(pace.get_noise_2d(p.x, p.y), pace.get_noise_2d(p.x + 71.0, p.y - 33.0)) * cell * 1.5
	for j in deep:
		for i in wide:
			var at: Vector2 = sites[Vector2i(i, j)]
			var high: float = top.call(at.x, at.y)
			if high == -INF: continue
			var poly := PackedVector2Array()
			for k in 8: poly.append(Vector2.from_angle(k * TAU / 8.0) * cell * 1.15)
			for dj in range(-2, 3):
				for di in range(-2, 3):
					var other := Vector2i(i + di, j + dj)
					if (di == 0 and dj == 0) or not sites.has(other): continue
					var to: Vector2 = sites[other] - at
					var way := to.normalized()
					poly = _cut(poly, way, to.length() * .5 - JOINT)
			if poly.size() < 3: continue
			var own := _chance(i, j, 3, seed_value)
			var tilt := Vector2(_chance(i, j, 4, seed_value) - .5, _chance(i, j, 5, seed_value) - .5) * .13
			var down: float = minf(foot.call(at.x, at.y), high - .3)
			# Two in five have lost a corner or half their head to the sea.
			if _chance(i, j, 6, seed_value) < .4:
				var way := Vector2.from_angle(_chance(i, j, 7, seed_value) * TAU)
				var far := cell * (.02 + .30 * _chance(i, j, 8, seed_value))
				var kept := _cut(poly, way, far)
				var broken := _cut(poly, -way, -far)
				if kept.size() >= 3 and broken.size() >= 3 and _broad(broken) > cell * .16:
					var drop := .03 + .30 * pow(_chance(i, j, 9, seed_value), 2.0)
					_centred(points, normals, colours, indices, at, broken, maxf(high - drop, down + .1), down, tilt * -1.6, own * .9)
					poly = kept
			_centred(points, normals, colours, indices, at, poly, high, down, tilt, own)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


static func _broad(poly: PackedVector2Array) -> float:
	var box := Rect2(poly[0], Vector2.ZERO)
	for p in poly: box = box.expand(p)
	return minf(box.size.x, box.size.y)


static func _centred(points: PackedVector3Array, normals: PackedVector3Array, colours: PackedColorArray, indices: PackedInt32Array, at: Vector2, poly: PackedVector2Array, high: float, down: float, tilt: Vector2, own: float) -> void:
	var middle := Vector2.ZERO
	for p in poly: middle += p / poly.size()
	var moved := PackedVector2Array()
	for p in poly: moved.append(p - middle)
	_prism(points, normals, colours, indices, at + middle, moved, high, down, tilt, own)


static func _prism(points: PackedVector3Array, normals: PackedVector3Array, colours: PackedColorArray, indices: PackedInt32Array, at: Vector2, poly: PackedVector2Array, high: float, down: float, tilt: Vector2, own: float) -> void:
	var n := poly.size()
	var shade := Color(own, 1, 1)
	# The worn top: a shallow dish inside a rounded rim.
	var first := points.size()
	points.append(Vector3(at.x, high - .012, at.y))
	normals.append(Vector3(-tilt.x, 1, -tilt.y).normalized())
	colours.append(shade)
	for ring in 2:
		for p in poly:
			var q := p * (.90 if ring == 0 else 1.0)
			points.append(Vector3(at.x + q.x, high + q.dot(tilt) - (0.0 if ring == 0 else .028), at.y + q.y))
			var out := p.normalized() * (.16 if ring == 0 else .85)
			normals.append(Vector3(out.x - tilt.x, 1, out.y - tilt.y).normalized())
			colours.append(shade)
	for k in n:
		var l := (k + 1) % n
		indices.append_array([first, first + 1 + k, first + 1 + l])
		indices.append_array([first + 1 + k, first + 1 + n + k, first + 1 + n + l, first + 1 + k, first + 1 + n + l, first + 1 + l])
	# The sides, crossed every so often by a joint where a drum has shifted.
	var levels := [0.0]
	var y := high - .028
	while y > down:
		var drum := .42 + .75 * fposmod(own * 7.3 + levels.size() * .618, 1.0)
		y -= drum
		levels.append(maxf(y, down))
	for k in n:
		var a := poly[k]
		var b := poly[(k + 1) % n]
		var way := Vector2(b.y - a.y, a.x - b.x).normalized()
		if way.dot(a + b) < 0.0: way = -way
		var face := Vector3(way.x, .04, way.y).normalized()
		var from := points.size()
		for m in levels.size():
			for e in 2:
				# Each drum bulges a little between its joints.
				var slip := 1.0 - .035 * fposmod(own * 13.7 + m * .37, 1.0) * float(m > 0)
				var p := (a if e == 0 else b) * slip
				var h: float = high - .028 + p.dot(tilt) if m == 0 else levels[m]
				points.append(Vector3(at.x + p.x, h, at.y + p.y))
				normals.append((face + Vector3((a if e == 0 else b).normalized().x, 0, (a if e == 0 else b).normalized().y) * .35).normalized())
				colours.append(Color(own, .82 if m > 0 else 1.0, 1))
		for m in levels.size() - 1:
			var c := from + m * 2
			if (points[c + 1] - points[c]).cross(points[c + 2] - points[c]).dot(face) < 0.0: indices.append_array([c, c + 1, c + 2, c + 1, c + 3, c + 2])
			else: indices.append_array([c, c + 2, c + 1, c + 1, c + 2, c + 3])


static func _cut(poly: PackedVector2Array, way: Vector2, far: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in poly.size():
		var a := poly[k]
		var b := poly[(k + 1) % poly.size()]
		var da := a.dot(way) - far
		var db := b.dot(way) - far
		if da <= 0.0: out.append(a)
		if (da < 0.0) != (db < 0.0) and absf(da - db) > 1e-9: out.append(a.lerp(b, da / (da - db)))
	return out


static func _chance(i: int, j: int, salt: int, seed_value: int) -> float:
	return fposmod(sin(float(i * 127 + j * 311 + salt * 74 + seed_value * 13)) * 43758.5453, 1.0)


static func put(world: Node3D, arrays: Array, mat: Material) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var o := MeshInstance3D.new()
	o.mesh = mesh
	o.material_override = mat
	o.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	world.add_child(o)
	return o


## Its surface alone, the same each time: a place that bakes keeps it.
static func _island_surface(radius: float, high: float, seed_value: int, sheer: float) -> Array:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 1.0
	noise.fractal_octaves = 5
	const ROUND := 160
	const RINGS := 44
	var rows := []
	for j in RINGS + 1:
		var row := []
		var s := pow(j / float(RINGS), .62) * 1.06
		for i in ROUND + 1:
			var a := TAU * (i % ROUND) / ROUND
			var way := Vector2(cos(a), sin(a))
			var reach := radius * (1.0 + .55 * noise.get_noise_2dv(way * 1.1) + .16 * noise.get_noise_2dv(way * 4.0))
			var p := way * reach * s * Vector2(1.25, .85)
			var crown := .46 + .50 * cos(minf(s, 1.0) * PI * .5) + .55 * noise.get_noise_2dv(p / radius * .9 + Vector2(30, 0)) + .10 * noise.get_noise_2dv(p / radius * 6.0)
			var cliff := 1.0 - smoothstep(.70 + .34 * noise.get_noise_2dv(way * 2.6 + Vector2(9, 9)), 1.0, s)
			if sheer < 1.0: crown = pow(maxf(0.0, 1.0 - minf(s, 1.0) * minf(s, 1.0)), 1.7) * (.86 + .34 * noise.get_noise_2dv(p / radius * 1.6 + Vector2(17, 4))) * (1.0 + .22 * noise.get_noise_2dv(way * 2.2)) + .05 * noise.get_noise_2dv(p / radius * 5.0) * (1.0 - minf(s, 1.0))
			if sheer < 1.0: cliff = 1.0 - smoothstep(.96, 1.0, s)
			var leaf := noise.get_noise_2dv(p / radius * 22.0) * high * .030 * cliff
			row.append(Vector3(p.x, high * crown * cliff + leaf - 3.0 * float(s > .99), p.y))
		rows.append(row)
	var mesh: ArrayMesh = load('res://maps/photoreal/Timber.gd').skin(rows, true)
	var arrays := mesh.surface_get_arrays(0)
	var tint := PackedColorArray()
	for k in arrays[Mesh.ARRAY_VERTEX].size():
		var up: float = arrays[Mesh.ARRAY_NORMAL][k].y
		var v: Vector3 = arrays[Mesh.ARRAY_VERTEX][k]
		var green := smoothstep(.42 * sheer, .72 * sheer + .001, up + .12 * noise.get_noise_2d(v.x * .03, v.z * .03))
		var strata := .85 + .22 * noise.get_noise_2d(v.y * .10, v.x * .01 + v.z * .01)
		var cloth := (Color(.165, .165, .17) * strata).lerp(Color(.10, .150, .07) * (.85 + .5 * noise.get_noise_2d(v.x * .05, v.z * .05)), green)
		tint.append(cloth.lerp(Color(.20, .26, .31), .10))
	arrays[Mesh.ARRAY_COLOR] = tint
	return arrays


## An island far out: sheer rock to the sea, a green crown above. `sheer` 0 is
## a grassy cone (oreum) or a mountain's long slope instead.
static func island(world: Node3D, at: Vector3, radius: float, high: float, seed_value: int, sheer := 1.0) -> MeshInstance3D:
	var make := _island_surface.bind(radius, high, seed_value, sheer)
	var arrays: Array = world.keep('columns_island', make) if world.has_method('keep') else make.call()
	var coloured := ArrayMesh.new()
	coloured.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var o := MeshInstance3D.new()
	o.mesh = coloured
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	if sheer < 1.0: # Wooded: the crowns' light and dark, from above.
		m.albedo_texture = load('res://assets/photoreal/forest_leaves_03_diff.webp')
		m.albedo_color = Color(2.6, 2.9, 2.3)
		m.normal_enabled = true
		m.normal_texture = load('res://assets/photoreal/mossy_rock_nor.webp')
		m.normal_scale = 1.6
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * .035
	m.roughness = 1.0
	m.metallic_specular = .1
	o.material_override = m
	o.position = at
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(o)
	return o
