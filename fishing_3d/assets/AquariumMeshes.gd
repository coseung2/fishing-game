extends RefCounted
## Procedural meshes for the tank room: rounded-edge joinery, turned brass,
## the gravel bed, ribbon plants and the small stones. Everything is seeded
## by hand-written numbers, never by engine randomness, so the decoration
## cannot change bites or loot.

const Presentation := preload("res://assets/AquariumPresentation.gd")

## The tank's inside, in the same tank-local frame the old stage used.
const IN_X := 2.25
const IN_BACK := -1.10
const IN_FRONT := 1.22
const BOTTOM := -1.86
const WATER := 1.16
const TOP := 1.40
const GLASS := 0.055


static func salt(n: float) -> float:
	return fposmod(sin(n * 91.347 + 3.77) * 43758.5453, 1.0)


static func surface() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool


static func finish(tool: SurfaceTool) -> ArrayMesh:
	tool.index()
	tool.generate_tangents()
	return tool.commit()


static func _vert(tool: SurfaceTool, p: Vector3, n: Vector3, uv: Vector2, tint := Color.WHITE) -> void:
	tool.set_color(tint)
	tool.set_normal(n)
	tool.set_uv(uv)
	tool.add_vertex(p)


## Coordinates across one face, packed into the two rounded edges.
static func _line(core: float, bevel: float, steps: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for k: int in range(steps, -1, -1):
		out.append(-core - bevel * tan(PI * 0.25 * k / steps))
	for k: int in range(0, steps + 1):
		out.append(core + bevel * tan(PI * 0.25 * k / steps))
	return out


## A box whose every edge is rounded by `bevel`, appended to `tool`. UVs are
## metres times `uv_scale`; U follows the longer side of each face, so plank
## grain runs the long way.
static func box(tool: SurfaceTool, center: Vector3, size: Vector3, bevel: float,
		uv_scale := 1.0, steps := 3) -> void:
	var half := size * 0.5
	bevel = minf(bevel, minf(half.x, minf(half.y, half.z)) * 0.98)
	var core := half - Vector3.ONE * bevel
	var shift := Vector2(center.x * 0.37 + center.z * 0.71, center.y * 0.53 + center.z * 0.19)
	for n: int in 3:
		var a := (n + 1) % 3
		var b := (n + 2) % 3
		var along := a if size[a] >= size[b] else b
		var across := b if along == a else a
		var us := _line(core[a], bevel, steps)
		var vs := _line(core[b], bevel, steps)
		var stride := vs.size()
		for side: float in [-1.0, 1.0]:
			# A rounded corner is shared by up to four quads on this face.
			# Do not share across faces: their grain UV and normal can differ.
			var samples := []
			for u: float in us:
				for v: float in vs:
					var p := Vector3.ZERO
					p[n] = side * half[n]
					p[a] = u
					p[b] = v
					var inner := p.clamp(-core, core)
					var normal := (p - inner).normalized()
					var at := inner + normal * bevel
					samples.append([at + center, normal, (Vector2(at[along], at[across]) + shift) * uv_scale])
			var order := [0, stride + 1, stride, 0, 1, stride + 1] if side > 0.0 \
				else [0, stride, stride + 1, 0, stride + 1, 1]
			for i: int in us.size() - 1:
				for j: int in stride - 1:
					var first := i * stride + j
					for offset: int in order:
						var vertex: Array = samples[first + offset]
						_vert(tool, vertex[0], vertex[1], vertex[2])


static func boxes(list: Array, uv_scale := 1.0) -> ArrayMesh:
	var tool := surface()
	for item: Array in list: # [center, size, bevel]
		box(tool, item[0], item[1], item[2], uv_scale)
	return finish(tool)


## A turned part around +Y; profile is (radius, height) from bottom to top.
static func lathe(tool: SurfaceTool, at: Vector3, profile: PackedVector2Array, sides := 20,
		axis := Basis.IDENTITY) -> void:
	for i: int in profile.size() - 1:
		var low := profile[i]
		var high := profile[i + 1]
		var slope := Vector2(high.y - low.y, low.x - high.x).normalized()
		for s: int in sides:
			var quad := []
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var angle := TAU * (s + corner.x) / sides
				var ring := Vector3(cos(angle), 0, sin(angle))
				var point := high if corner.y == 1 else low
				var p := at + axis * (ring * point.x + Vector3.UP * point.y)
				var normal := (axis * (ring * slope.x + Vector3.UP * slope.y)).normalized()
				quad.append([p, normal, Vector2(float(s + corner.x) / sides * 2.0, point.y * 3.0)])
			for k: int in [0, 1, 2, 0, 2, 3]:
				_vert(tool, quad[k][0], quad[k][1], quad[k][2])


## A round bar through `path`, `radius` thick.
static func rod(tool: SurfaceTool, path: PackedVector3Array, radius: float, sides := 10) -> void:
	var rings := []
	for i: int in path.size():
		var tangent := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var up := Vector3.UP if absf(tangent.y) < 0.92 else Vector3.BACK
		var u := tangent.cross(up).normalized()
		var v := tangent.cross(u).normalized()
		var ring := []
		for s: int in sides:
			var angle := TAU * s / sides
			var normal := u * cos(angle) + v * sin(angle)
			ring.append([path[i] + normal * radius, normal, Vector2(float(s) / sides, i * 0.2)])
		rings.append(ring)
	for i: int in rings.size() - 1:
		for s: int in sides:
			var t := (s + 1) % sides
			var quad := [rings[i][s], rings[i][t], rings[i + 1][t], rings[i + 1][s]]
			for k: int in [0, 2, 1, 0, 3, 2]:
				_vert(tool, quad[k][0], quad[k][1], quad[k][2])


## Gravel height inside the tank: the same slope the decor journal's ornaments
## stand on, with a little grain on top.
static func bed_height(x: float, z: float) -> float:
	var grain := sin(x * 23.1 + z * 17.3) * sin(x * 11.7 - z * 29.9)
	return Presentation._sand_y(x, z) + grain * 0.007


## The substrate: a sloping bed plus the cut face seen through the glass.
static func bed() -> ArrayMesh:
	var tool := surface()
	const NX := 72
	const NZ := 40
	var x_step := IN_X * 2.0 / NX
	var z_step := (IN_FRONT - IN_BACK) / NZ
	var point := func(i: int, j: int) -> Array:
		var x := -IN_X + i * x_step
		var z := IN_BACK + j * z_step
		var y := bed_height(x, z)
		var normal := Vector3(bed_height(x - 0.03, z) - bed_height(x + 0.03, z), 0.06,
			bed_height(x, z - 0.03) - bed_height(x, z + 0.03)).normalized()
		return [Vector3(x, y, z), normal, Vector2(x, z), Color(1, 0, 0)]
	# Evaluate each grid point once. Two columns are enough to emit exactly
	# the original triangle/UV/normal stream in its original order.
	var previous := []
	for j: int in NZ + 1:
		previous.append(point.call(0, j))
	for i: int in NX:
		var following := []
		for j: int in NZ + 1:
			following.append(point.call(i + 1, j))
		for j: int in NZ:
			var quad := [previous[j], following[j], following[j + 1], previous[j + 1]]
			for k: int in [0, 1, 2, 0, 2, 3]:
				_vert(tool, quad[k][0], quad[k][1], quad[k][2], quad[k][3])
		previous = following
	# Cut faces: front, left and right. Red = 0 marks them as cross-section.
	var front := IN_FRONT - 0.003
	for i: int in NX:
		var x := -IN_X + i * x_step
		var next := x + x_step
		_wall(tool, Vector3(x, BOTTOM, front), Vector3(next, BOTTOM, front),
			Vector3(next, bed_height(next, IN_FRONT), front), Vector3(x, bed_height(x, IN_FRONT), front), Vector3.BACK)
	for side: float in [-1.0, 1.0]:
		var x := side * (IN_X - 0.003)
		for j: int in NZ:
			var z := IN_BACK + j * z_step
			var next := z + z_step
			var a := z if side < 0.0 else next
			var b := next if side < 0.0 else z
			_wall(tool, Vector3(x, BOTTOM, a), Vector3(x, BOTTOM, b),
				Vector3(x, bed_height(x, b), b), Vector3(x, bed_height(x, a), a), Vector3(side, 0, 0))
	return finish(tool)


## Corners go bottom-left, bottom-right, top-right, top-left as seen from outside.
static func _wall(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	var quad := [a, b, c, d]
	for k: int in [0, 2, 1, 0, 3, 2]:
		var p: Vector3 = quad[k]
		var u := p.x if absf(normal.z) > 0.5 else p.z
		_vert(tool, p, normal, Vector2(u, p.y), Color(0, 0, 0))


## A round, slightly irregular stone, its lower third buried.
static func pebble(tool: SurfaceTool, at: Vector3, size: Vector3, seed_value: float, tint: Color) -> void:
	const RINGS := 7
	const SIDES := 10
	var points := []
	for r: int in RINGS + 1:
		var lat := PI * r / RINGS - PI * 0.5
		var ring := []
		for s: int in SIDES:
			var lon := TAU * s / SIDES
			var dir := Vector3(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon))
			var bump := 0.82 + 0.3 * salt(seed_value + r * 13.1 + s * 3.7)
			if r == 0 or r == RINGS:
				bump = 0.95
			ring.append(at + dir * size * bump)
		points.append(ring)
	for r: int in RINGS:
		for s: int in SIDES:
			var t := (s + 1) % SIDES
			var quad := [points[r][s], points[r][t], points[r + 1][t], points[r + 1][s]]
			for k: int in [0, 1, 2, 0, 2, 3]:
				var p: Vector3 = quad[k]
				var normal := ((p - at) / (size * size)).normalized()
				_vert(tool, p, normal, Vector2(p.x + p.z * 0.6, p.y + p.z * 0.4) * 1.6, tint)


## Build one indexed gravel surface. The incoming rows retain the original
## per-stone inputs; vertices are appended in the original first-use order.
static func gravel(stones: Array) -> ArrayMesh:
	const RINGS := 7
	const SIDES := 10
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var seen := {}
	# Both the triangle stream and the order each grid corner first appears
	# are invariant across gravel stones, regardless of size/seed.
	var stream := PackedInt32Array()
	var order := PackedInt32Array()
	var known := PackedByteArray()
	known.resize((RINGS + 1) * SIDES)
	for r: int in RINGS:
		for s: int in SIDES:
			var t := (s + 1) % SIDES
			var a := r * SIDES + s
			var b := r * SIDES + t
			var c := (r + 1) * SIDES + t
			var d := (r + 1) * SIDES + s
			for corner: int in [a, b, c, a, c, d]:
				stream.append(corner)
				if not known[corner]:
					known[corner] = 1
					order.append(corner)
	for stone: Array in stones:
		var at: Vector3 = stone[0]
		var size: Vector3 = stone[1]
		var seed_value: float = stone[2]
		var tint: Color = stone[3]
		var size_sq := size * size
		var points := PackedVector3Array()
		for r: int in RINGS + 1:
			var lat := PI * r / RINGS - PI * 0.5
			var latitude_cos := cos(lat)
			var latitude_sin := sin(lat)
			for s: int in SIDES:
				var lon := TAU * s / SIDES
				var dir := Vector3(latitude_cos * cos(lon), latitude_sin, latitude_cos * sin(lon))
				var bump := 0.95 if r == 0 or r == RINGS else 0.82 + 0.3 * salt(seed_value + r * 13.1 + s * 3.7)
				points.append(at + dir * size * bump)
		var emitted := PackedInt32Array()
		emitted.resize(points.size())
		for corner: int in order:
			var p := points[corner]
			var n := ((p - at) / size_sq).normalized()
			var uv := Vector2(p.x + p.z * 0.6, p.y + p.z * 0.4) * 1.6
			var index := -1
			var bucket: Array = seen.get(p, [])
			for other: int in bucket:
				if normals[other] == n and uvs[other] == uv and colors[other] == tint:
					index = other
					break
			if index < 0:
				index = vertices.size()
				vertices.append(p)
				normals.append(n)
				uvs.append(uv)
				colors.append(tint)
				bucket.append(index)
				seen[p] = bucket
			emitted[corner] = index
		for corner: int in stream:
			indices.append(emitted[corner])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays, Mesh.PRIMITIVE_TRIANGLES)
	tool.generate_tangents()
	return tool.commit()


## Long ribbon leaves rising from the bed. Vertex colour: red = height along
## the blade (for sway), green = the blade's own shade.
static func ribbons(tool: SurfaceTool, at: Vector2, count: int, height: float, width: float,
		seed_value: float) -> void:
	const STEPS := 16
	for i: int in count:
		var s := seed_value + i * 2.618
		var x := clampf(at.x + (salt(s) - 0.5) * 0.42, -IN_X + 0.09, IN_X - 0.09)
		var z := clampf(at.y + (salt(s + 1.0) - 0.5) * 0.22, IN_BACK + 0.07, IN_FRONT - 0.07)
		var base := Vector3(x, bed_height(x, z) - 0.03, z)
		var tall := minf(height * (0.55 + 0.45 * salt(s + 2.0)), WATER - base.y - 0.08)
		var lean := Vector3((salt(s + 3.0) - 0.5) * 0.55, 0, (salt(s + 4.0) - 0.5) * 0.22)
		var turn := salt(s + 5.0) * PI
		var wide := width * (0.65 + 0.7 * salt(s + 6.0))
		var shade := salt(s + 7.0)
		var rows := []
		for step: int in STEPS + 1:
			var t := float(step) / STEPS
			var center := base + Vector3.UP * tall * t + lean * t * t \
				+ Vector3(sin(t * 5.0 + s) * 0.035 * t, 0, cos(t * 4.0 + s) * 0.02 * t)
			var twist := turn + t * 1.7 * (salt(s + 8.0) - 0.5)
			var side := Vector3(cos(twist), 0, sin(twist) * 0.6).normalized()
			var half := wide * sqrt(maxf(0.0, 1.0 - pow(t, 3.0))) * (0.55 + 0.45 * minf(1.0, t * 5.0))
			var normal := side.cross(Vector3.UP).normalized()
			if normal.z < 0.0:
				normal = -normal
			var color := Color(t, shade, 0.0)
			rows.append([
				[center - side * half, (normal - side * 0.45).normalized(), Vector2(0.0, t), color],
				[center - normal * half * 0.35, normal, Vector2(0.5, t), color],
				[center + side * half, (normal + side * 0.45).normalized(), Vector2(1.0, t), color]])
		for step: int in STEPS:
			for lane: int in 2:
				var quad := [rows[step][lane], rows[step][lane + 1], rows[step + 1][lane + 1], rows[step + 1][lane]]
				for k: int in [0, 1, 2, 0, 2, 3]:
					_vert(tool, quad[k][0], quad[k][1], quad[k][2], quad[k][3])


## Unit spheres the bubble shader sizes and lifts; `count` of them in one
## MultiMesh. Custom data: phase, speed, wobble, radius.
static func bubbles(count: int, seed_value: float) -> MultiMesh:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 12
	sphere.rings = 6
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = true
	multi.mesh = sphere
	multi.instance_count = count
	for i: int in count:
		var s := seed_value + i * 1.37
		var radius := 0.007 + 0.017 * pow(salt(s), 2.0)
		var at := Vector3((salt(s + 1.0) - 0.5) * 0.12, 0, (salt(s + 2.0) - 0.5) * 0.08)
		multi.set_instance_transform(i, Transform3D(Basis.IDENTITY, at))
		multi.set_instance_custom_data(i, Color(float(i) / count, salt(s + 3.0), salt(s + 4.0), radius))
	return multi
