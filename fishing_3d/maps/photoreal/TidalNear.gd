extends RefCounted
## Ground clutter within reach of the eye on the mudflat: crab burrow mouths
## (1-4 cm), pellets thrown round them, half-buried shells and low ripple
## bands (4-9 cm wavelength), gathered into clusters 1.5-14 m from where one
## stands. Real MultiMesh geometry, never shader dots.

const Shape := preload('res://maps/photoreal/TidalShape.gd')
const SPOTS := [[0.0, 17.0], [-12.0, 3.0], [-10.5, 6.0], [-17.0, 13.0], [17.0, 12.0], [26.0, 9.0],
	[9.0, 2.0], [-24.0, -28.0], [-20.0, -26.0], [-17.0, -9.5], [13.0, -26.0], [-8.4, 9.0]]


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
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pale := Color(.66, .59, .47)
	var hinge := Vector3(0, .02, 0)
	var seg := 9
	var pts := []
	for i in seg + 1:
		var u := float(i) / seg
		var a := lerpf(-1.05, 1.05, u)
		var wob := 1.0 + .10 * sin(u * PI * 5.0)
		pts.append(Vector3(sin(a) * wob, .16 + .34 * cos(a) * wob, -cos(a) * wob))
	for i in seg:
		var p0: Vector3 = pts[i]
		var p1: Vector3 = pts[i + 1]
		for tri in [[hinge, p0, p1], [hinge, p1, p0]]:
			for q in tri:
				st.set_color(pale * (.86 + .18 * absf(sin(q.x * 9.0))))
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
	if Shape.height(x, z) < .085 or Shape.cut(x, z) > .035: return false
	if Shape.shore(x, z) < 1.2: return false
	return true


static func build(life) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 52193
	var holes := []
	var pellets := []
	var shells := []
	var ripples := []
	for spot: Array in SPOTS:
		for k in 2:
			var a := rng.randf() * TAU
			var rr := rng.randf_range(2.2, 7.5)
			var cx: float = spot[0] + cos(a) * rr
			var cz: float = spot[1] + sin(a) * rr
			if rng.randf() < .5: continue
			# A cluster of burrows and their pellet rings.
			var n := rng.randi_range(7, 14)
			for h in n:
				var ha := rng.randf() * TAU
				var hr := rng.randf_range(.15, 1.5)
				var hx := cx + cos(ha) * hr
				var hz := cz + sin(ha) * hr
				if not _free(life, hx, hz): continue
				var rad := rng.randf_range(.006, .019)
				var hy := Shape.height(hx, hz)
				holes.append([Vector3(hx, hy + .0015, hz), rng.randf() * TAU, rad])
				var pn := rng.randi_range(6, 11)
				for p in pn:
					var pa := rng.randf() * TAU
					var pr := rad * rng.randf_range(1.7, 3.2)
					var px := hx + cos(pa) * pr
					var pz := hz + sin(pa) * pr
					if not _free(life, px, pz): continue
					pellets.append([Vector3(px, Shape.height(px, pz) + rng.randf_range(.001, .003), pz), rng.randf() * TAU, rng.randf_range(.0016, .0038)])
			# Ripple bands in a patch beside the burrows.
			for w in rng.randi_range(2, 5):
				var wa := rng.randf() * TAU
				var wr := rng.randf_range(.6, 3.2)
				var wx := cx + cos(wa) * wr
				var wz := cz + sin(wa) * wr
				if not _free(life, wx, wz): continue
				var yaw := rng.randf_range(-.5, .5) + (rng.randf() * PI if rng.randf() < .3 else 0.0)
				ripples.append([Vector3(wx, Shape.height(wx, wz) + .002, wz), yaw, Vector3(rng.randf_range(.7, 1.25), rng.randf_range(.002, .0045), rng.randf_range(.7, 1.5))])
			# A few half-buried shells near the patch.
			for sh in rng.randi_range(1, 4):
				var sa := rng.randf() * TAU
				var sr := rng.randf_range(.4, 2.8)
				var sx := cx + cos(sa) * sr
				var sz := cz + sin(sa) * sr
				if not _free(life, sx, sz): continue
				shells.append([Vector3(sx, Shape.height(sx, sz) - .002, sz), rng.randf() * TAU, rng.randf_range(.010, .021)])
	var kinds := [[_hole(), holes, 'burrow', Color(.075, .058, .046)], [_pellet(), pellets, 'pellet', Color(.30, .25, .20)], [_shell(), shells, 'shell', Color(.66, .59, .47)]]
	for spec: Array in kinds:
		var poses: Array = spec[1]
		if poses.is_empty(): continue
		var node: MultiMeshInstance3D = life._many(spec[0], poses.size(), 80.0, 2)
		node.name = 'TidalNear_' + str(spec[2])
		var mm: MultiMesh = node.multimesh
		for i in poses.size():
			var p: Array = poses[i]
			var s = p[2]
			var sc: Vector3 = s if s is Vector3 else Vector3(s, s * .45, s)
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, p[1]).scaled(sc), p[0]))
			mm.set_instance_custom_data(i, Color(fposmod(i * .173, 1.0), 0, 0, 0))
		var near_mat := _mat(spec[3])
		(spec[0] as ArrayMesh).surface_set_material(0, near_mat)
		node.material_override = near_mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
