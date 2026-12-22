extends RefCounted
## A bait hook tied to its leader, at true size: a forged spade-end hook, its
## barb and the whipping of line that holds it. Lies in the XZ plane, the shank
## along Z with the line leaving it towards -Z at the origin.

const Props := preload("res://assets/Props.gd")
## Length of the shank, width of the gape and thickness of the wire (mm).
const SHAPE := {3: [8.5, 4.6, .42], 5: [11.5, 6.4, .55], 7: [15.0, 8.6, .70], 9: [19.5, 11.5, .90], 12: [26.0, 15.5, 1.15]}


static func build(size: int) -> Node3D:
	var made := Node3D.new()
	made.name = "HookRig"
	var shape: Array = SHAPE[size]
	var long: float = shape[0] * .001
	var gape: float = shape[1] * .001
	var wire: float = shape[2] * .0005
	var steel = Props.finish("5d6469", .24, .92)
	var bend := gape * .5
	var path := [Vector3(0, 0, .0004), Vector3(0, 0, long * .5), Vector3(0, 0, long)]
	for i in range(1, 15):
		var a := PI * i / 14.0
		# Round at the back, drawn in a little towards the point.
		path.append(Vector3(bend - cos(a) * bend, 0, long + sin(a) * bend * 1.12))
	path.append(Vector3(gape * .985, 0, long - gape * .28))
	Props.bar(made, path, wire, steel, 12)
	# The point, ground long, and the barb raised inside it.
	Props.bar(made, [path[-1], Vector3(gape * .955, 0, long - gape * .46)], wire * .80, steel, 12)
	Props.bar(made, [Vector3(gape * .955, 0, long - gape * .46), Vector3(gape * .93, 0, long - gape * .62)], wire * .52, steel, 12)
	Props.bar(made, [Vector3(gape * .93, 0, long - gape * .62), Vector3(gape * .915, 0, long - gape * .74)], wire * .22, steel, 10)
	Props.bar(made, [Vector3(gape * .965, 0, long - gape * .52), Vector3(gape * .86, 0, long - gape * .30)], wire * .34, steel, 8)
	# The spade end, beaten flat, and the leader whipped below it.
	var spade := MeshInstance3D.new()
	var flat := SphereMesh.new()
	flat.radius = wire * 2.1
	flat.height = wire * 4.2
	flat.radial_segments = 20
	flat.rings = 10
	spade.mesh = flat
	spade.scale = Vector3(1, .34, 1)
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
