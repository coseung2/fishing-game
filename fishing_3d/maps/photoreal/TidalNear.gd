extends RefCounted
## Ground clutter within reach of the eye on the mudflat: crab burrow mouths
## (1-4 cm), pellets thrown round them, half-buried shells and low ripple
## bands (4-9 cm wavelength), gathered into clusters 1.5-14 m from where one
## stands. Real MultiMesh geometry, never shader dots.

const Shape := preload('res://maps/photoreal/TidalShape.gd')
## [x, z, view yaw degrees]: every stand view gets clusters 1.6-9 m ahead.
const SPOTS := [[0.0, 17.0, 0.0], [-12.0, 3.0, 30.0], [-10.5, 6.0, 24.0], [-17.0, 13.0, 70.0], [17.0, 12.0, -30.0],
	[26.0, 9.0, 118.0], [9.0, 2.0, 52.0], [-24.0, -28.0, -20.0], [-20.0, -26.0, 14.0], [-17.0, -9.5, 52.0], [13.0, -26.0, 40.0], [-8.4, 9.0, 48.0]]


static func _mat(tint: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load('res://maps/photoreal/TidalNear.gdshader')
	m.set_shader_parameter('wet', .05)
	m.set_shader_parameter('tint', Vector3(tint.r, tint.g, tint.b))
	return m


static func _hole() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim := Color(.30, .25, .21)
	var dark := Color(.055, .045, .036)
	var seg := 12
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var o0 := Vector3(cos(a0), 0, sin(a0))
		var o1 := Vector3(cos(a1), 0, sin(a1))
		var i0 := Vector3(cos(a0) * .56, -.22, sin(a0) * .56)
		var i1 := Vector3(cos(a1) * .56, -.22, sin(a1) * .56)
		for tri in [[o0, i0, o1, rim, dark], [o1, i0, i1, rim, dark]]:
			for q in 3:
				st.set_color(tri[3 + int(q == 2)])
				st.add_vertex(tri[q])
		st.set_color(dark)
		st.add_vertex(Vector3(0, -.38, 0))
		st.set_color(dark)
		st.add_vertex(i1)
		st.set_color(dark)
		st.add_vertex(i0)
	st.generate_normals()
	return st.commit()


static func _pellet() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := Color(.40, .34, .27)
	var seg := 6
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		for tri in [[Vector3(0, .9, 0), Vector3(cos(a0), 0, sin(a0)), Vector3(cos(a1), 0, sin(a1))],
				[Vector3(0, -.7, 0), Vector3(cos(a1), 0, sin(a1)), Vector3(cos(a0), 0, sin(a0))]]:
			for q in tri:
				st.set_color(c * (1.0 if q.y > -0.1 else .8))
				st.add_vertex(q)
	st.generate_normals()
	return st.commit()


static func _shell() -> ArrayMesh:
	# A convex scallop fan: 16 segments round its rim, ribs radiating from the
	# hinge, top rising to a dome. Lies half buried, never a square plate.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pale := Color(.62, .59, .53)
	var seg := 16
	var rings := [.16, .40, .68, .90, 1.0]
	var hinge := Vector3(0, .03, 0)
	var pt := func(a: float, r: float) -> Vector3:
		var wob := 1.0 + .045 * sin(a * 11.0)
		var y := .40 * sin(r * PI * .5) * (.82 + .18 * cos(a * 2.5)) + .050 * sin(a * 10.0) * r
		return Vector3(sin(a) * r * wob, y, cos(a) * r * wob)
	for i in seg:
		var a0 := lerpf(-1.22, 1.22, float(i) / seg)
		var a1 := lerpf(-1.22, 1.22, float(i + 1) / seg)
		var q0: Vector3 = pt.call(a0, rings[0])
		var q1: Vector3 = pt.call(a1, rings[0])
		for tri in [[hinge, q0, q1]]:
			for q: Vector3 in tri:
				st.set_color(pale * (.90 + .10 * cos(a0 * 8.0)))
				st.add_vertex(q)
		for j in rings.size() - 1:
			var p00: Vector3 = pt.call(a0, rings[j])
			var p01: Vector3 = pt.call(a1, rings[j])
			var p10: Vector3 = pt.call(a0, rings[j + 1])
			var p11: Vector3 = pt.call(a1, rings[j + 1])
			var tone := .86 + .14 * cos(a0 * 8.0 + j * .7)
			for q: Vector3 in [p00, p10, p01, p10, p11, p01]:
				st.set_color(pale * tone)
				st.add_vertex(q)
	st.generate_normals()
	return st.commit()


static func _ripple() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wet := Color(.22, .19, .16)
	var nx := 3
	var nz := 20
	var pts := []
	for j in nz + 1:
		var u := float(j) / nz
		for i in nx + 1:
			var v := float(i) / nx
			var x := (v - .5) * .40
			var z := u * .72
			var env := sin(u * PI)
			var y := .55 + .45 * cos(TAU * z / .06)
			pts.append([Vector3(x, (y - .5) * env, z), wet * (0.72 + .28 * y)])
	for j in nz:
		for i in nx:
			var a: Array = pts[j * (nx + 1) + i]
			var b: Array = pts[j * (nx + 1) + i + 1]
			var c: Array = pts[(j + 1) * (nx + 1) + i]
			var d: Array = pts[(j + 1) * (nx + 1) + i + 1]
			for tri in [[a, c, b], [b, c, d]]:
				for q in tri:
					st.set_color(q[1])
					st.add_vertex(q[0])
	st.generate_normals()
	return st.commit()


static func _free(life, x: float, z: float) -> bool:
	if x < -75.0 or x > 75.0 or z < -55.0 or z > 21.8: return false
	if Shape.bed(x, z) < .072: return false
	if Shape.shore(x, z) < 0.8: return false
	return true


static func build(life) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 52193
	var holes := []
	var pellets := []
	var shells := []
	for spot: Array in SPOTS:
		var yaw := deg_to_rad(float(spot[2]))
		var fwd := Vector2(-sin(yaw), -cos(yaw))
		var want := rng.randi_range(7, 10)
		var made := 0
		var tries := 0
		while made < want and tries < 120:
			tries += 1
			var dist := lerpf(1.7, 8.4, (made + rng.randf()) / float(want))
			var side := deg_to_rad(rng.randf_range(-36.0, 36.0))
			var dir := fwd.rotated(side)
			var cx: float = float(spot[0]) + dir.x * dist
			var cz: float = float(spot[1]) + dir.y * dist
			if not _free(life, cx, cz): continue
			made += 1
			var n := rng.randi_range(5, 9)
			for h in n:
				var ha := rng.randf() * TAU
				var hr := rng.randf_range(.12, 1.35)
				var hx := cx + cos(ha) * hr
				var hz := cz + sin(ha) * hr
				if not _free(life, hx, hz): continue
				var rad := rng.randf_range(.0045, .0195)
				holes.append([Vector3(hx, Shape.height(hx, hz) + .0015, hz), rng.randf() * TAU, rad])
				var pn := rng.randi_range(40, 90)
				for p in pn:
					var pa := rng.randf() * TAU
					var pr := rng.randf_range(.045, .25)
					var px := hx + cos(pa) * pr
					var pz := hz + sin(pa) * pr
					if not _free(life, px, pz): continue
					var ps := rng.randf_range(.0015, .0040)
					pellets.append([Vector3(px, Shape.bed(px, pz) + ps * .55, pz), rng.randf() * TAU, ps])
			for sh in rng.randi_range(0, 2):
				var sa := rng.randf() * TAU
				var sr := rng.randf_range(.3, 2.4)
				var sx := cx + cos(sa) * sr
				var sz := cz + sin(sa) * sr
				if not _free(life, sx, sz): continue
				shells.append([Vector3(sx, Shape.height(sx, sz) - .004, sz), rng.randf() * TAU, rng.randf_range(.015, .030)])
	var kinds := [[_hole(), holes, 'burrow', Color(.060, .047, .038), .45], [_pellet(), pellets, 'pellet', Color(.34, .28, .22), .80], [_shell(), shells, 'shell', Color(.58, .55, .49), 1.0]]
	for spec: Array in kinds:
		var poses: Array = spec[1]
		if poses.is_empty(): continue
		var node: MultiMeshInstance3D = life._many(spec[0], poses.size(), 80.0, 2)
		node.name = 'TidalNear_' + str(spec[2])
		var mm: MultiMesh = node.multimesh
		var flat: float = spec[4]
		for i in poses.size():
			var p: Array = poses[i]
			var s = p[2]
			var sc: Vector3 = s if s is Vector3 else Vector3(s, s * flat, s)
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, p[1]).scaled(sc), p[0]))
			mm.set_instance_custom_data(i, Color(fposmod(i * .173, 1.0), 0, 0, 0))
		var near_mat := _mat(spec[3])
		(spec[0] as ArrayMesh).surface_set_material(0, near_mat)
		node.material_override = near_mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
