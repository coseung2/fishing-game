extends Node3D
## An inline spinner, about 6 cm of it: a wire shaft with brass beads and a
## body, a hammered blade that turns about it, and a dressed treble hook. It
## swims nose first along -Z, tied to the line at the origin.

const BLADE_LONG := .027
const BLADE_WIDE := .0076

var blade: Node3D


static func _metal(colour: Color, rough: float, hammered := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.metallic = .95
	m.roughness = rough
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if hammered:
		var bumps := FastNoiseLite.new()
		bumps.noise_type = FastNoiseLite.TYPE_CELLULAR
		bumps.frequency = .05
		var picture := NoiseTexture2D.new()
		picture.width = 128
		picture.height = 128
		picture.as_normal_map = true
		picture.bump_strength = 5.0
		picture.noise = bumps
		m.normal_enabled = true
		m.normal_texture = picture
		m.normal_scale = .8
	return m


## A body turned about Z from (z, radius) pairs in millimetres.
static func _turned(profile: Array, sides := 14) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in profile.size() - 1:
		for j in sides:
			for corner in [0, 1, 2, 2, 1, 3]:
				var p: Array = profile[i + (corner >> 1)]
				var a: float = TAU * (j + (corner & 1)) / sides
				st.set_smooth_group(0)
				st.add_vertex(Vector3(cos(a) * p[1], sin(a) * p[1], p[0]) * .001)
	st.generate_normals()
	return st.commit()


## The blade: a dished willow leaf, hung by its narrow end.
static func _leaf() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var long := 14
	var wide := 8
	var at := func(i: int, j: int) -> Vector3:
		var u := i / float(long)
		var v := j / float(wide) * 2.0 - 1.0
		var half := BLADE_WIDE * pow(sin(PI * pow(u, .72)), .75) if i > 0 and i < long else .0006
		return Vector3(v * half, .0042 * sin(PI * u) * (1.0 - v * v) + .010 * u, u * BLADE_LONG)
	for i in long:
		for j in wide:
			for c in [[0, 0], [1, 0], [0, 1], [0, 1], [1, 0], [1, 1]]:
				st.set_uv(Vector2((j + c[1]) / float(wide), (i + c[0]) / float(long)))
				st.set_smooth_group(0)
				st.add_vertex(at.call(i + c[0], j + c[1]))
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


## A round wire bent through points (metres).
static func _wire(points: Array, thick: float, st: SurfaceTool) -> void:
	for i in points.size() - 1:
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var along := (b - a).normalized()
		var side := along.cross(Vector3.UP if absf(along.y) < .9 else Vector3.RIGHT).normalized()
		var up := along.cross(side)
		for j in 6:
			for c in [0, 1, 2, 2, 1, 3]:
				var ang: float = TAU * (j + (c & 1)) / 6.0
				var out := side * cos(ang) + up * sin(ang)
				st.set_normal(out)
				st.add_vertex((a if c < 2 else b) + out * thick * (.35 if i == points.size() - 2 and c >= 2 else 1.0))


func _init() -> void:
	name = 'SpinnerLure'
	scale = Vector3.ONE * 1.25
	var brass := _metal(Color('c9a14e'), .2, true)
	var steel := _metal(Color('9aa0a4'), .25)
	var shaft := SurfaceTool.new()
	shaft.begin(Mesh.PRIMITIVE_TRIANGLES)
	var eye := []
	for k in 9: eye.append(Vector3(sin(TAU * k / 8.0) * .0022, 0, .0022 - cos(TAU * k / 8.0) * .0022))
	_wire(eye + [Vector3(0, 0, .046)], .00045, shaft)
	# The treble: three bends round the shank.
	for k in 3:
		var turn := Basis(Vector3.BACK, TAU * k / 3.0)
		var hook := [Vector3(0, .0004, .046), Vector3(0, .0006, .060)]
		for s in 8:
			var a := PI * s / 7.0
			hook.append(Vector3(0, .0046 - cos(a) * .0040, .060 + sin(a) * .0042))
		hook.append(Vector3(0, .0080, .0545))
		_wire(hook.map(func(p: Vector3) -> Vector3: return turn * p), .00042, shaft)
	_add(shaft.commit(), steel)
	_add(_turned([[8, .4], [8.4, 1.6], [10, 2.0], [11.6, 1.6], [12, .4]]), brass)
	_add(_turned([[22, .5], [22.6, 2.0], [26, 2.9], [33, 2.7], [39, 1.6], [40, .5]]), brass)
	blade = Node3D.new()
	blade.position.z = .0125
	add_child(blade)
	var leaf := MeshInstance3D.new()
	leaf.mesh = _leaf()
	leaf.material_override = brass
	blade.add_child(leaf)
	# Red wool and a few dark hairs whipped round the shank.
	var wool := StandardMaterial3D.new()
	wool.roughness = .95
	wool.vertex_color_use_as_albedo = true
	wool.cull_mode = BaseMaterial3D.CULL_DISABLED
	var tuft := SurfaceTool.new()
	tuft.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	for k in 90:
		var a := rng.randf() * TAU
		var out := Vector3(cos(a), sin(a), 0)
		var side := out.cross(Vector3.BACK) * .00028
		var from := out * .0011 + Vector3(0, 0, .046 + rng.randf() * .004)
		var to := out * rng.randf_range(.0018, .0046) + Vector3(0, 0, .058 + rng.randf() * .010)
		tuft.set_color(Color('a5202a').darkened(rng.randf() * .3) if k % 4 else Color('2c2320'))
		tuft.set_normal(out)
		for p: Vector3 in [from - side, from + side, to]: tuft.add_vertex(p)
	_add(tuft.commit(), wool)


func _add(mesh: Mesh, finish: Material) -> void:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = finish
	add_child(piece)


## heading: which way it goes; turned: the blade's turning (radians); lively:
## 0 to 1, how far the turning blade stands off and shakes the body.
func swim(heading: Vector3, turned: float, lively: float) -> void:
	if heading.length() > .01 and absf(heading.normalized().y) < .98: basis = Basis.looking_at(heading) * Basis(Vector3.BACK, sin(turned * .5) * .22 * lively)
	scale = Vector3.ONE * 1.25
	blade.rotation = Vector3(-.10 - .55 * lively, 0, turned)
