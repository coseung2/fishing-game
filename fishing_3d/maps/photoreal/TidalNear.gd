extends RefCounted
## Ground clutter within reach of the eye on the mudflat: crab burrow mouths
## (1-4 cm), pellets thrown round them, half-buried shells and low ripple
## bands (4-9 cm wavelength), gathered into clusters 1.5-14 m from where one
## stands. Real MultiMesh geometry, never shader dots.

const Shape := preload('res://maps/photoreal/TidalShape.gd')
## [x, z, view yaw degrees]: every stand view gets clusters 1.6-9 m ahead.
const SPOTS := [[0.0, 17.0, 0.0], [-12.0, 3.0, 30.0], [-10.5, 6.0, 24.0], [-17.0, 13.0, 70.0], [17.0, 12.0, -30.0],
	[26.0, 9.0, 118.0], [9.0, 2.0, 52.0], [-24.0, -28.0, -20.0], [-20.0, -26.0, 14.0], [-17.0, -9.5, 52.0], [13.0, -26.0, 40.0], [-8.4, 9.0, 48.0]]


static func _mat(tint: Color, wet := .05) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load('res://maps/photoreal/TidalNear.gdshader')
	m.set_shader_parameter('wet', wet)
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
		# A pushed-up spoil lip, 5-10 mm high once scaled.
		var r0 := Vector3(cos(a0), .10, sin(a0))
		var r1 := Vector3(cos(a1), .10, sin(a1))
		var t0 := Vector3(cos(a0) * 1.38, 1.15, sin(a0) * 1.38)
		var t1 := Vector3(cos(a1) * 1.38, 1.15, sin(a1) * 1.38)
		for tri in [[r0, t0, r1], [r1, t0, t1]]:
			for q in tri:
				st.set_color(rim)
				st.add_vertex(q)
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


static func _track() -> ArrayMesh:
	# Three-toed wader print: a small dark mark with three lines fanning forward.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ink := Color(.075, .062, .050)
	for toe in 3:
		var ang := (toe - 1) * .50
		var dir := Vector3(sin(ang), 0, -cos(ang))
		var side := Vector3(dir.z, 0, -dir.x)
		var base := Vector3.ZERO
		var tip := dir * (1.0 if toe == 1 else .80)
		var w := .16
		for tri in [[base - side * w, base + side * w, tip], [base - side * w, tip, base + side * w]]:
			for q: Vector3 in tri:
				st.set_color(ink)
				st.add_vertex(q)
	st.generate_normals()
	return st.commit()


static func _strand() -> ArrayMesh:
	# A thread of washed-up weed: a thin wandering ribbon, half buried.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tint := Color(.15, .17, .085)
	var seg := 9
	var w := .055
	var pts := []
	for i in seg + 1:
		var t := float(i) / seg
		var z := (t - .5) * 1.0
		var x := sin(t * 4.4) * .18 + sin(t * 9.0) * .05
		var y := .015 + .012 * sin(t * PI) + sin(t * 7.0) * .006
		pts.append(Vector3(x, y, z))
	for i in seg:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var taper := sin((float(i) + .5) / seg * PI)
		var half := Vector3(w * taper, 0, 0)
		for tri in [[a - half, b - half, a + half], [b - half, b + half, a + half]]:
			for q: Vector3 in tri:
				st.set_color(tint)
				st.add_vertex(q)
	st.generate_normals()
	return st.commit()


static func _clod() -> ArrayMesh:
	# A slumped clod of mud, 10-30 cm across once scaled: a lumpy low dome.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := Color(.24, .20, .16)
	var rng := RandomNumberGenerator.new(); rng.seed = 4411
	var rings := 4
	var seg := 9
	var pts := []
	for j in rings + 1:
		var th := float(j) / rings * PI * .55
		for i in seg:
			var ph := TAU * i / seg
			var r := 1.0 + (rng.randf() - .5) * .34
			pts.append(Vector3(sin(th) * cos(ph) * r, cos(th) * .62 * r - .1, sin(th) * sin(ph) * r))
	for j in rings:
		for i in seg:
			var a: Vector3 = pts[j * seg + i]
			var b: Vector3 = pts[j * seg + (i + 1) % seg]
			var c0: Vector3 = pts[(j + 1) * seg + i]
			var d: Vector3 = pts[(j + 1) * seg + (i + 1) % seg]
			for tri in [[a, c0, b], [b, c0, d]]:
				for q in tri:
					st.set_color(c * (.86 + .22 * rng.randf()))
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


static func plus_minus(step: int) -> float:
	return .045 if step % 2 == 0 else -.045


static func _water_depth(x: float, z: float) -> float:
	if Shape.pool_field.is_empty() or Shape.ground_field.is_empty(): return -1.0
	var w := 1040; var h := 780
	var i := clampi(int((x - Shape.RILL_AT.x) / .10), 0, w - 1)
	var j := clampi(int((z - Shape.RILL_AT.y) / .10), 0, h - 1)
	var k := j * w + i
	return Shape.pool_field[k] - Shape.ground_field[k]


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
	var strands := []
	var clods := []
	for spot: Array in SPOTS:
		var yaw := deg_to_rad(float(spot[2]))
		var fwd := Vector2(-sin(yaw), -cos(yaw))
		var want := rng.randi_range(9, 12)
		var made := 0
		var tries := 0
		var is_birds := float(spot[0]) < -23.0 and float(spot[1]) < -27.0
		while made < want and tries < 220:
			tries += 1
			var dist := lerpf(1.4, 6.0, (made + rng.randf()) / float(want))
			var side := deg_to_rad(rng.randf_range(-36.0, 36.0))
			var dir := fwd.rotated(side)
			var cx: float = float(spot[0]) + dir.x * dist
			var cz: float = float(spot[1]) + dir.y * dist
			if not _free(life, cx, cz): continue
			# Clear the cluster of stray dots that stood out on the birds view.
			if is_birds and Vector2(cx + 24.5, cz + 32.3).length() < 2.7: continue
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
				var pn := rng.randi_range(45, 95)
				for p in pn:
					var pa := rng.randf() * TAU
					var pr := rng.randf_range(.125, .25)
					var px := hx + cos(pa) * pr
					var pz := hz + sin(pa) * pr
					if not _free(life, px, pz): continue
					var ps := rng.randf_range(.0030, .0050)
					pellets.append([Vector3(px, Shape.bed(px, pz) + ps * .55, pz), rng.randf() * TAU, ps])
			for sh in rng.randi_range(0, 2):
				var sa := rng.randf() * TAU
				var sr := rng.randf_range(.3, 2.4)
				var sx := cx + cos(sa) * sr
				var sz := cz + sin(sa) * sr
				if not _free(life, sx, sz): continue
				shells.append([Vector3(sx, Shape.height(sx, sz) - .004, sz), rng.randf() * TAU, rng.randf_range(.015, .030)])
	# A few strands of weed washed up near the clusters, lying flat.
	for st in 8:
		var si2: int = [2, 7, 8, 8, 2, 7, 6, 3][st]
		var sp2: Array = SPOTS[si2]
		var syaw := deg_to_rad(float(sp2[2]))
		var sfwd := Vector2(-sin(syaw), -cos(syaw))
		var at2 := Vector2(float(sp2[0]), float(sp2[1])) + sfwd.rotated(deg_to_rad(rng.randf_range(-35.0, 35.0))) * rng.randf_range(1.8, 5.5)
		if not _free(life, at2.x, at2.y): continue
		strands.append([Vector3(at2.x, Shape.height(at2.x, at2.y) + .0005, at2.y), rng.randf() * TAU, rng.randf_range(.16, .34)])
	# Slumped clods along the water's rim: 10-30 cm lumps where depth crosses 0.
	for si in SPOTS.size():
		var sp3: Array = SPOTS[si]
		var cy3 := deg_to_rad(float(sp3[2]))
		var fw3 := Vector2(-sin(cy3), -cos(cy3))
		var put := 0
		var att := 0
		while put < 3 and att < 90:
			att += 1
			var at3 := Vector2(float(sp3[0]), float(sp3[1])) + fw3.rotated(deg_to_rad(rng.randf_range(-45.0, 45.0))) * rng.randf_range(1.6, 8.0)
			if not _free(life, at3.x, at3.y): continue
			var dep := _water_depth(at3.x, at3.y)
			if absf(dep) > .018: continue
			if Shape.height(at3.x, at3.y) < .06: continue
			clods.append([Vector3(at3.x, Shape.height(at3.x, at3.y) + .001, at3.y), rng.randf() * TAU, rng.randf_range(.05, .15)])
			put += 1
	var kinds := [[_hole(), holes, 'burrow', Color(.025, .022, .020), .45, .95], [_pellet(), pellets, 'pellet', Color(.22, .18, .14), .80, .35], [_shell(), shells, 'shell', Color(.58, .55, .49), 1.0, .10], [_strand(), strands, 'strand', Color(.085, .10, .05), .30, .20], [_clod(), clods, 'clod', Color(.20, .17, .14), 1.0, .60]]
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
		var near_mat := _mat(spec[3], spec[5])
		(spec[0] as ArrayMesh).surface_set_material(0, near_mat)
		node.material_override = near_mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
