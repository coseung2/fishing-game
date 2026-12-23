extends RefCounted
## The rod: a handle of cork on a lacquered seat (tools/tackle/), a slim blank
## that tapers all the way to the tip, and six guides, each a ceramic ring in
## a steel frame, its feet bound on with thread under lacquer. The blank
## comes in twelve lengths, so that Tackle can bend it.

const Finish := preload("res://assets/TackleFinish.gd")
const Props := preload("res://assets/Props.gd")
const HANDLE := "res://assets/photoreal/tackle/rod_handle.glb"
const LENGTH := .18
const LENGTHS := 12
## By length: which carries a guide, the ring's bore radius and its stand (m).
const GUIDES := {3: [.0125, .0105], 5: [.0088, .0075], 7: [.0062, .0055], 9: [.0046, .0042], 10: [.0036, .0034], 11: [.0028, .0022]}
## The tip's own ring sits at the very end of the last length.
const TIP_AT := .086


## Radius of the blank at a distance from the handle's end (m).
static func radius(at: float) -> float:
	return lerpf(.0074, .00105, pow(clampf((at - .27) / 1.80, 0.0, 1.0), .82))


static func handle() -> Node3D:
	var one: Node3D = (load(HANDLE) as PackedScene).instantiate()
	one.name = "Handle"
	Finish.dress(one)
	return one


## One length of the blank along its own Y, centred on it.
static func blank(i: int) -> MeshInstance3D:
	var tube := CylinderMesh.new()
	# A hair longer than its place, so a bend opens no gap.
	tube.height = LENGTH + .0015
	tube.bottom_radius = radius(LENGTH * (i - .5))
	tube.top_radius = radius(LENGTH * (i + .5))
	tube.radial_segments = 40
	tube.rings = 1
	var one := MeshInstance3D.new()
	one.mesh = tube
	one.material_override = Finish.of("blank")
	return one


static func along(i: int) -> float:
	return TIP_AT if i == LENGTHS - 1 else 0.0


## Where the middle of a length's ring is, in that length's own frame.
static func eye(i: int) -> Vector3:
	return Vector3(0, along(i), -(radius(LENGTH * i + along(i)) + GUIDES[i][0] + GUIDES[i][1]))


## The room the line has inside a ring.
static func bore(i: int) -> float:
	return GUIDES[i][0]


## The ring and its frame about the bore's middle, the blank along Y behind it (+Z).
static func guide(i: int) -> Node3D:
	var made := Node3D.new()
	var bore_: float = GUIDES[i][0]
	var stand: float = GUIDES[i][1]
	var thick := .0006 + bore_ * .055
	for ring: Array in [[thick, 0.0, "ceramic"], [thick * .62, thick * 1.35, "steel"]]:
		var hoop := TorusMesh.new()
		hoop.inner_radius = bore_ + ring[1]
		hoop.outer_radius = bore_ + ring[1] + ring[0] * 2.0
		hoop.rings = 56
		hoop.ring_segments = 14
		var one := MeshInstance3D.new()
		one.mesh = hoop
		one.scale.y = 1.35
		one.material_override = Finish.of(ring[2])
		made.add_child(one)
	var out := bore_ + thick * 2.4
	var foot_z := bore_ + stand + .0002
	var wire := .00042 + bore_ * .030
	var steel: Material = Finish.of("steel")
	var last := i == LENGTHS - 1
	for side in [-1.0, 1.0]:
		# From the ring's shoulders the wire comes down, meets and lies along the blank.
		for way in ([1.0] if last or bore_ < .005 else [1.0, -1.0]):
			var reach: float = (-.010 if last else .011 + bore_ * .55) * way
			var bend := Curve3D.new()
			bend.bake_interval = .0012
			bend.add_point(Vector3(side * out * .88, 0, out * .42), Vector3.ZERO, Vector3(side * out * .10, reach * .10, stand * .55))
			bend.add_point(Vector3(side * wire * 1.05, reach * .62, foot_z - wire * .2), Vector3(side * out * .32, -reach * .20, -stand * .50), Vector3(0, reach * .12, 0))
			bend.add_point(Vector3(side * wire * .8, reach * 1.25, foot_z))
			Props.bar(made, Array(bend.get_baked_points()), wire, steel, 10)
	return made


## The thread that holds a guide's feet, in the length's own frame.
static func bindings(i: int) -> Array:
	var out := []
	var bore_ := bore(i)
	var here := along(i)
	var spots := [-.006] if i == LENGTHS - 1 else [.0185 + bore_ * .5] if bore_ < .005 else [.0195 + bore_ * .6, -.0195 - bore_ * .6]
	for at: float in spots:
		var r := radius(LENGTH * i + here + at)
		var wide := .0085 + bore_ * .35
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(0)
		var sides := 32
		var steps := 12
		for a in steps:
			for j in sides:
				for c in [[0, 0], [1, 0], [0, 1], [0, 1], [1, 0], [1, 1]]:
					var u: float = (a + c[0]) / float(steps)
					var t: float = TAU * (j + c[1]) / float(sides)
					# Lacquer swells over the foot and runs thin at both ends.
					var swell := r + .00008 + .00062 * pow(sin(PI * u), .45) * (1.0 + .45 * maxf(0.0, -cos(t)))
					st.add_vertex(Vector3(sin(t) * swell, (u - .5) * wide * 2.0, -cos(t) * swell * -1.0))
		st.index()
		st.generate_normals()
		var one := MeshInstance3D.new()
		one.mesh = st.commit()
		one.material_override = Finish.of("binding")
		one.position.y = here + at
		out.append(one)
		# A fine gold line where the thread begins and where it ends.
		for side in [-1.0, 1.0]:
			var y: float = here + at + side * (wide + .0006)
			var rim := radius(LENGTH * i + y)
			var trim := Node3D.new()
			Props.lathe(trim, Vector3(0, y, 0), [Vector2(rim, -.0009), Vector2(rim + .00032, -.0006), Vector2(rim + .00032, .0006), Vector2(rim, .0009)], Finish.of("gold"), 28)
			out.append(trim)
	return out


## The whole rod, straight, on its own: along -Z, the handle's axis at zero.
static func build() -> Node3D:
	var rod := Node3D.new()
	rod.name = "FishingRod"
	rod.add_child(handle())
	for i in range(1, LENGTHS):
		var piece := blank(i)
		rod.add_child(piece)
		piece.position.z = -LENGTH * i
		piece.rotation.x = -PI * .5
		if GUIDES.has(i): fit(piece, i)
	return rod


## A guide and its bindings on a length of blank; the ring's node.
static func fit(piece: Node3D, i: int) -> Node3D:
	var ring := guide(i)
	piece.add_child(ring)
	ring.position = eye(i)
	for thread: Node3D in bindings(i): piece.add_child(thread)
	return ring
