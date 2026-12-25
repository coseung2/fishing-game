extends RefCounted
## Ground clutter within reach of the eye on the mudflat: crab burrow mouths
## (1-4 cm), pellets thrown round them, half-buried shells and low ripple
## bands (4-9 cm wavelength), gathered into 2-3 tight clusters per view. Real
## MultiMesh geometry, never shader dots.

const Shape := preload('res://maps/photoreal/TidalShape.gd')
## [x, z, view yaw degrees, min m, max m, spread, side centre, side half, count?]:
## clusters ahead of each stand view. The near, bank, birds and crabs views
## keep theirs inside the lower frame (their eyes differ): the near one tight
## and fine, the crabs one on the dry right-hand corner clear of the runnel.
const SPOTS := [[0.0, 17.0, 0.0], [-12.0, 3.0, 30.0, 0.56, 0.67, 0.20, 0.0, 30.0], [-10.5, 6.0, 24.0], [-17.0, 13.0, 70.0], [17.0, 12.0, -30.0],
	[26.0, 9.0, 118.0], [9.0, 2.0, 52.0, 1.10, 1.95, 1.0, 0.0, 30.0], [-24.0, -28.0, -20.0, 2.20, 3.20, 0.60, -12.0, 22.0], [-20.0, -26.0, 14.0], [-17.0, -9.5, 52.0], [13.0, -26.0, 40.0], [-8.4, 9.0, 48.0, 1.10, 1.78, 0.35, 44.0, 6.0, 2]]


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


static func _free(life, x: float, z: float) -> bool:
	if x < -75.0 or x > 75.0 or z < -55.0 or z > 21.8: return false
	if Shape.bed(x, z) < .072: return false
	if Shape.shore(x, z) < 0.8: return false
	if Shape.cut(x, z) > .035: return false # Not in a runnel, where they would hang over its bed.
	# Not under the filled water sheet of a pool: keep the clusters on dry mud.
	if not Shape.pool_field.is_empty() and not Shape.ground_field.is_empty():
		var w := 1040; var h := 780
		var i := clampi(int((x - Shape.RILL_AT.x) / .10), 0, w - 1)
		var j := clampi(int((z - Shape.RILL_AT.y) / .10), 0, h - 1)
		var k := j * w + i
		if Shape.pool_field[k] - Shape.ground_field[k] > -0.006: return false
	return true


static func _clear_of_cams(own: int, x: float, z: float) -> bool:
	for i in SPOTS.size():
		if i == own: continue
		var s: Array = SPOTS[i]
		if Vector2(float(s[0]) - x, float(s[1]) - z).length() < 1.2: return false
	return true


static func build(life) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 52193
	var holes := []
	var pellets := []
	var shells := []
	for si in SPOTS.size():
		var spot: Array = SPOTS[si]
		var yaw := deg_to_rad(float(spot[2]))
		var fwd := Vector2(-sin(yaw), -cos(yaw))
		var want := rng.randi_range(2, 3)
		if spot.size() > 8: want = int(spot[8])
		var dmin: float = float(spot[3]) if spot.size() > 3 else 1.15
		var dmax: float = float(spot[4]) if spot.size() > 4 else 3.65
		var ck: float = float(spot[5]) if spot.size() > 5 else 1.0
		var side_c: float = float(spot[6]) if spot.size() > 6 else 0.0
		var side_h: float = float(spot[7]) if spot.size() > 7 else 26.0
		var made := 0
		var tries := 0
		while made < want and tries < 600:
			tries += 1
			var dist := lerpf(dmin, dmax, float(made) / float(maxi(want - 1, 1))) + rng.randf_range(-.2, .2) * ck
			var across := 2.0 * float(made) / float(maxi(want - 1, 1)) - 1.0
			var side := deg_to_rad(side_c + side_h * across + rng.randf_range(-4.0, 4.0))
			var dir := fwd.rotated(side)
			var cx: float = float(spot[0]) + dir.x * dist
			var cz: float = float(spot[1]) + dir.y * dist
			if not _free(life, cx, cz): continue
			if not _clear_of_cams(si, cx, cz): continue
			made += 1
			var n := rng.randi_range(10, 16)
			for h in n:
				var ha := rng.randf() * TAU
				var hr := rng.randf_range(.05, .62) * ck
				var hx := cx + cos(ha) * hr
				var hz := cz + sin(ha) * hr
				if not _free(life, hx, hz): continue
				var rad := .0040 if h % 2 == 0 else .0090
				holes.append([Vector3(hx, Shape.height(hx, hz) + .0015, hz), rng.randf() * TAU, rad])
				var pn := rng.randi_range(50, 80)
				for p in pn:
					var pa := rng.randf() * TAU
					var pr := rng.randf_range(.05, .20) * ck
					var px := hx + cos(pa) * pr
					var pz := hz + sin(pa) * pr
					if not _free(life, px, pz): continue
					var ps := rng.randf_range(.0020, .0040)
					pellets.append([Vector3(px, Shape.height(px, pz) + ps * .55, pz), rng.randf() * TAU, ps])
			for sh in rng.randi_range(2, 3):
				for try_sh in 14:
					var sa := rng.randf() * TAU
					var sr := rng.randf_range(.12, .56) * ck
					var sx := cx + cos(sa) * sr
					var sz := cz + sin(sa) * sr
					if not _free(life, sx, sz): continue
					var hk := 0.42 if ck < 0.3 else 1.0
					shells.append([Vector3(sx, Shape.height(sx, sz) - .004, sz), rng.randf() * TAU, rng.randf_range(.015, .030) * hk])
					break
	var kinds := [[_hole(), holes, 'burrow', Color(.030, .028, .025), .45, .95], [_pellet(), pellets, 'pellet', Color(.27, .23, .19), .80, .90], [_shell(), shells, 'shell', Color(.58, .55, .49), 1.0, .10]]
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
