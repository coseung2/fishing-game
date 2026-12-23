extends RefCounted
## A landing net at true size: an alloy hoop, a carbon handle with a rubber
## grip, and a knotted bag. The hoop lies flat round the origin, the handle runs
## out along +Z to the hand, and the bag hangs below.

const Props := preload("res://assets/Props.gd")
const Finish := preload("res://assets/TackleFinish.gd")
const WIDE := .27
const LONG := .32
const DEEP := .36
const HANDLE := 1.05
## Where the hand holds it, along +Z.
const GRIP_AT := LONG + .82
const AROUND := 34
const DOWN := 13


static func build() -> Node3D:
	var made := Node3D.new()
	made.name = "LandingNet"
	var hoop := []
	for i in 65:
		var a := TAU * i / 64.0
		hoop.append(_rim(a))
	Props.bar(made, hoop, .0058, Finish.of("titan"), 12)
	# The yoke where both ends of the hoop go into the handle.
	Props.bar(made, [Vector3(0, 0, LONG - .012), Vector3(0, 0, LONG + .03), Vector3(0, 0, LONG + .085)], .0135, Finish.of("body"), 16)
	# The pole draws out in lengths (reach), the grip stays on its end.
	var pole := Node3D.new()
	made.add_child(pole)
	Props.bar(pole, [Vector3(0, 0, .08), Vector3(0, 0, .5), Vector3(0, 0, HANDLE)], .0098, Finish.of("carbon"), 16)
	pole.position.z = LONG
	var grip := Node3D.new()
	made.add_child(grip)
	Props.bar(grip, [Vector3(0, 0, -.09), Vector3(0, 0, 0), Vector3(0, 0, .075)], .0150, Finish.of("rubber"), 18)
	for end: float in [-.09, .075]:
		var cap := MeshInstance3D.new()
		var round_ := SphereMesh.new()
		round_.radius = .0152
		round_.height = .0304
		cap.mesh = round_
		cap.material_override = Finish.of("rubber")
		grip.add_child(cap)
		cap.position.z = end
	grip.position.z = GRIP_AT
	made.set_meta("pole", pole)
	made.set_meta("grip", grip)
	made.add_child(_bag())
	for part in made.find_children("*", "MeshInstance3D", true, false):
		part.layers = 2
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return made


## Draws the pole out so that the grip is this far from the middle of the hoop.
static func reach(net: Node3D, far: float) -> void:
	var at := clampf(far, LONG + .22, 6.0)
	net.get_meta("pole").scale.z = (at - LONG) / HANDLE
	net.get_meta("grip").position.z = at


static func _rim(a: float) -> Vector3:
	# Rounder ahead, drawn in to the handle.
	var narrow := 1.0 - .22 * smoothstep(-.2, 1.0, cos(a))
	return Vector3(sin(a) * WIDE * narrow, 0, cos(a) * LONG)


static func _knot(i: float, j: int) -> Vector3:
	var u := float(j) / DOWN
	var rim := _rim(TAU * i / AROUND)
	return rim * sqrt(maxf(0.0, 1.0 - pow(u, 2.4))) + Vector3.DOWN * DEEP * u


static func _bag() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for way: float in [-.5, .5]:
		for i in AROUND:
			for j in DOWN:
				# Every other row stands half a mesh aside, so the threads cross at knots.
				var at := i + .5 * (j % 2)
				_thread(st, _knot(at, j), _knot(at + way, j + 1))
	st.generate_normals()
	var bag := MeshInstance3D.new()
	bag.mesh = st.commit()
	bag.material_override = Props.finish("2c3a34", .62)
	return bag


static func _thread(st: SurfaceTool, a: Vector3, b: Vector3) -> void:
	if a.distance_to(b) < .001: return
	var way := (b - a).normalized()
	var side := way.cross(Vector3.UP if absf(way.y) < .9 else Vector3.RIGHT).normalized()
	var up := side.cross(way)
	var ends := [[], []]
	for s in 4:
		var out := (side * cos(TAU * s / 4.0) + up * sin(TAU * s / 4.0)) * .0011
		ends[0].append(a + out)
		ends[1].append(b + out)
	for s in 4:
		var n := (s + 1) % 4
		for v: Vector3 in [ends[0][s], ends[1][n], ends[1][s], ends[0][s], ends[0][n], ends[1][n]]: st.add_vertex(v)
