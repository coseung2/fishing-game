extends RefCounted
## A gull's body for MapBase.flock(), 1.6 across the wings: a round breast and
## tail, a head with its bill, and wings with an elbow, a thick leading edge and
## long dark-tipped hands. COLOR shades the back and the underside; its alpha is
## how far a wing's point takes the flock's tip colour.

static var _made: ArrayMesh


static func mesh() -> ArrayMesh:
	if _made != null: return _made
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	tool.set_uv2(Vector2.ZERO)
	# The body along -z: [z, half width, half height, middle's height].
	var rings := [[-.385, .002, .002, .012], [-.345, .010, .010, .014], [-.318, .022, .022, .020], [-.285, .036, .036, .026], [-.245, .038, .038, .024], [-.205, .040, .042, .014], [-.13, .066, .064, .002], [-.03, .076, .070, -.004], [.08, .062, .054, .0], [.18, .036, .030, .008], [.26, .026, .014, .012]]
	const SIDES := 12
	for j in rings.size() - 1:
		for i in SIDES:
			for q: Vector2i in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0)]:
				var r: Array = rings[j + q.y]
				var a := TAU * (i + q.x) / SIDES
				var up := sin(a)
				var bill := 1.0 if j + q.y < 2 else 0.0
				var shade := lerpf(1.0, .62, smoothstep(.1, .7, up) * smoothstep(-.20, -.10, float(r[0])))
				tool.set_uv(Vector2.ZERO)
				tool.set_color(Color(1.0, .72, .22, 0) if bill > 0.0 else Color(shade, shade, shade * 1.03, 0))
				tool.set_smooth_group(0)
				tool.add_vertex(Vector3(cos(a) * r[1], r[3] + up * r[2], r[0]))
	# The tail, a shallow fan.
	for i in 6:
		var a := lerpf(-.42, .42, i / 6.0)
		var b := lerpf(-.42, .42, (i + 1) / 6.0)
		for p: Vector3 in [Vector3(0, .012, .20), Vector3(sin(b) * .20, .008, .20 + cos(b) * .19), Vector3(sin(a) * .20, .008, .20 + cos(a) * .19)]:
			tool.set_uv(Vector2.ZERO)
			tool.set_color(Color(1, 1, 1, 0))
			tool.set_smooth_group(1)
			tool.add_vertex(p)
	# Wings: [across, leading z, trailing z, height, thickness].
	var ribs := [[.045, -.150, .085, .020, .026], [.16, -.190, .072, .046, .024], [.30, -.222, .040, .062, .018], [.42, -.205, .020, .058, .013], [.54, -.160, .035, .046, .009], [.66, -.095, .062, .034, .006], [.76, -.020, .085, .026, .004], [.835, .058, .100, .020, .002]]
	for side: float in [-1.0, 1.0]:
		for face: float in [1.0, -1.0]:
			for j in ribs.size() - 1:
				for k in 5:
					var quad := [Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)]
					if side * face < 0.0: quad = [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0)]
					for q: Vector2i in quad:
						var r: Array = ribs[j + q.x]
						var u := (k + q.y) / 5.0
						# An aerofoil: thickest a quarter back, cambered down behind.
						var thick := float(r[4]) * sqrt(u) * (1.0 - u) * 2.6
						var y := float(r[3]) + face * thick - .022 * u * u
						# Trailing feathers in steps along the hand.
						var ragged := .012 * float((j + q.x) % 2) * smoothstep(.8, 1.0, u)
						var back := lerpf(1.0, .60, 1.0 if face > 0.0 else 0.0)
						if u > .85: back = 1.0 # White trailing edge.
						tool.set_uv(Vector2(float(r[0]) / .835, 1.0))
						# Chord and face identify the plumage that wraps over the flank.
						tool.set_uv2(Vector2(u, (face + 1.0) * .5))
						tool.set_color(Color(back, back, back * 1.03, smoothstep(.60, .74, float(r[0]) + .05 * u)))
						tool.set_smooth_group(2 if face > 0.0 else 3)
						tool.add_vertex(Vector3(side * float(r[0]), y, lerpf(r[1], r[2], u) + ragged))
	append_legs(tool)
	tool.generate_normals()
	tool.index()
	_made = tool.commit()
	return _made


## Two actual webbed tarsi, feet and toes. Lowest point -.173 m (times scale);
## flight poses fold them under the breast in Gull.gdshader. UV.y=2 marks
## each closed leg surface. This helper is also used by the small sea gull.
static func append_legs(tool: SurfaceTool, s := 1.0) -> void:
	for side: float in [-1.0, 1.0]:
		var hip := Vector3(side * .038, -.043, .014) * s
		var hock := Vector3(side * .045, -.100, .040) * s
		var ankle := Vector3(side * .047, -.158, .020) * s
		_leg_segment(tool, hip, hock, .010 * s, .008 * s)
		_leg_segment(tool, hock, ankle, .008 * s, .009 * s)
		# A rounded web of skin between the toes; no zero-thickness planes.
		var palm := Vector3(side * .047, -.159, -.010) * s
		_leg_segment(tool, ankle, palm, .011 * s, .011 * s)
		for k: int in 3:
			var toe := Vector3(side * .047 + (k - 1) * .018, -.163, -.062 + absf(k - 1) * .012) * s
			_leg_segment(tool, palm, toe, .014 * s, .0035 * s)
		_leg_segment(tool, ankle, Vector3(side * .048, -.161, .042) * s, .005 * s, .002 * s)


static func _leg_vert(tool: SurfaceTool, v: Vector3, n: Vector3) -> void:
	tool.set_uv(Vector2(0, 2))
	tool.set_uv2(Vector2.ZERO)
	tool.set_color(Color(.80, .55, .27, 0.0))
	tool.set_normal(n)
	tool.add_vertex(v)


static func _leg_segment(tool: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float) -> void:
	# A tapered six-sided tube with capped ends, no extra draw call.
	var axis := (b - a).normalized()
	var u := axis.cross(Vector3.RIGHT).normalized()
	if u.length_squared() < .01: u = axis.cross(Vector3.UP).normalized()
	var v := axis.cross(u).normalized()
	tool.set_smooth_group(4)
	for i: int in 6:
		var aa := TAU * i / 6.0
		var ab := TAU * (i + 1) / 6.0
		var n := u * cos(aa) + v * sin(aa)
		var m := u * cos(ab) + v * sin(ab)
		var p := a + n * ra
		var q := a + m * ra
		var r := b + n * rb
		var t := b + m * rb
		# Clockwise looking from outside.
		_leg_vert(tool, p, n); _leg_vert(tool, q, m); _leg_vert(tool, r, n)
		_leg_vert(tool, r, n); _leg_vert(tool, q, m); _leg_vert(tool, t, m)
		_leg_vert(tool, a, -axis); _leg_vert(tool, q, -axis); _leg_vert(tool, p, -axis)
		_leg_vert(tool, b, axis); _leg_vert(tool, r, axis); _leg_vert(tool, t, axis)
