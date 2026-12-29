extends RefCounted
## A bait hook tied to its leader, at true size: a forged spade-end hook, its
## barb and the whipping of line that holds it. Lies in the XZ plane, the shank
## along Z with the line leaving it towards -Z at the origin.

const Props := preload("res://assets/Props.gd")
## Length of the shank, width of the gape and thickness of the wire (mm).
const SHAPE := {3: [8.5, 4.6, .42], 5: [11.5, 6.4, .55], 7: [15.0, 8.6, .70], 9: [19.5, 11.5, .90], 12: [26.0, 15.5, 1.15], 16: [38.0, 23.0, 1.80]}


static func build(size: int) -> Node3D:
	var made := Node3D.new()
	made.name = "HookRig"
	var shape: Array = SHAPE[size]
	var long: float = shape[0] * .001
	var gape: float = shape[1] * .001
	var wire: float = shape[2] * .0005
	var steel = load("res://assets/TackleFinish.gd").of("steel")
	var bend := gape * .5
	var path := [Vector3(0, 0, .0004), Vector3(0, 0, long * .5), Vector3(0, 0, long)]
	for i in range(1, 49):
		var a := PI * i / 48.0
		# Round at the back, drawn in a little towards the point.
		path.append(Vector3(bend - cos(a) * bend, 0, long + sin(a) * bend * 1.12))
	Props.bar(made, path, wire, steel, 14)
	# The point, ground to nothing, and the barb cut up out of its inside.
	var from: Vector3 = path[-1]
	_spike(made, [from, from + Vector3(-gape * .02, 0, -gape * .30), from + Vector3(-gape * .055, 0, -gape * .78)], wire, .34, steel)
	var root := from + Vector3(-gape * .035, 0, -gape * .50)
	_spike(made, [root + Vector3(wire * .2, 0, -wire * .6), root + Vector3(-gape * .055, 0, gape * .09), root + Vector3(-gape * .125, 0, gape * .24)], wire * .62, .0, steel)
	# The spade end, beaten flat, and the leader whipped below it.
	var spade := MeshInstance3D.new()
	var flat := SphereMesh.new()
	flat.radius = wire * 1.75
	flat.height = wire * 3.5
	flat.radial_segments = 20
	flat.rings = 10
	spade.mesh = flat
	spade.scale = Vector3(1, .32, 1.7)
	spade.position.z = wire * 1.2
	spade.material_override = steel
	made.add_child(spade)
	var line = Props.finish("d9cda6", .30, 0.0)
	var thin := wire * .42
	var whip := []
	for i in 9 * 12 + 1:
		var a := TAU * i / 12.0
		whip.append(Vector3(cos(a) * (wire + thin), sin(a) * (wire + thin), wire * 3.6 + thin * 2.0 * i / 12.0))
	Props.bar(made, whip, thin, line, 6)
	made.set_meta("line", line)
	made.set_meta("long", long)
	return made


## A round spike through points, full thickness for the first part of its
## length and then drawn out to a point.
static func _spike(parent: Node3D, points: Array, thick: float, whole: float, skin: Material) -> void:
	var curve := Curve3D.new()
	curve.bake_interval = .00012
	for at: Vector3 in points: curve.add_point(at)
	var line := curve.get_baked_points()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var rings := []
	for i in line.size():
		var u := i / float(line.size() - 1)
		var along := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
		var side := along.cross(Vector3.UP).normalized()
		var up := side.cross(along)
		var r := thick * maxf(.03, sqrt(clampf((1.0 - u) / (1.0 - whole), 0.0, 1.0)))
		var ring := []
		for j in 14: ring.append(line[i] + (side * cos(TAU * j / 14.0) + up * sin(TAU * j / 14.0)) * r)
		rings.append(ring)
	for i in rings.size() - 1:
		for j in 14:
			for c in [[0, 0], [1, 1], [1, 0], [0, 0], [0, 1], [1, 1]]: st.add_vertex(rings[i + c[0]][(j + c[1]) % 14])
	st.index()
	st.generate_normals()
	var one := MeshInstance3D.new()
	one.mesh = st.commit()
	one.material_override = skin
	parent.add_child(one)
