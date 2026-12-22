extends RefCounted
## A single rod's stand: two telescopic posts on a ground bar with splayed
## feet, a rubber fork in front and a cup behind. The rod lies along -Z.
## Built from Props' rounded parts and finishes, like the pier's rod pod.
const Props := preload('res://assets/Props.gd')
## How steeply the rod points up, the height of its origin over the ground,
## and where along the rod the fork and the cup hold it (rod's own z).
const PITCH := .27
const HEIGHT := .56
const FORK_AT := -.62
## Half the blank's thickness there.
const BLANK := .0062
const CUP_AT := .02


static func seat() -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, PITCH), Vector3(0, HEIGHT, 0))


static func build() -> Node3D:
	var n := Node3D.new()
	n.name = 'RodStand'
	var steel = Props.finish('2b2d2e', .4, .6)
	var bright = Props.finish('9aa0a2', .3, .8)
	var rubber = Props.finish('1d1f1f', .82)
	var ends := []
	for hold in [[FORK_AT, BLANK], [CUP_AT, .021]]:
		var on: Vector3 = seat() * Vector3(0, 0, hold[0])
		on.y -= hold[1] + .008
		ends.append(on)
	Props.bar(n, [Vector3(0, .022, ends[0].z - .05), Vector3(0, .022, ends[1].z + .05)], .009, steel, 12)
	for i in 2:
		var top: Vector3 = ends[i]
		var foot := Vector3(0, .022, top.z)
		Props.bar(n, [foot + Vector3(-.17, -.012, .02), foot + Vector3(-.06, .002, 0), foot + Vector3(.06, .002, 0), foot + Vector3(.17, -.012, .02)], .007, steel, 10)
		for side in [-1.0, 1.0]:
			Props.lathe(n, foot + Vector3(side * .172, -.021, .02), [Vector2(0, 0), Vector2(.012, .001), Vector2(.013, .008), Vector2(.010, .017), Vector2(0, .019)], rubber, 16)
		var split: float = top.y * .56
		Props.tube(n, Vector3(0, .022 + (split - .022) * .5, top.z), split - .022, .0085, .0085, steel)
		Props.tube(n, Vector3(0, (split + top.y - .03) * .5, top.z), top.y - .03 - split, .0055, .0055, bright)
		# The collar that clamps the two together, and its thumb screw.
		Props.lathe(n, Vector3(0, split - .016, top.z), [Vector2(.0086, 0), Vector2(.0125, .002), Vector2(.0125, .022), Vector2(.009, .027), Vector2(.0056, .027)], rubber, 20)
		Props.lathe(n, Vector3(.0115, split - .003, top.z), [Vector2(0, 0), Vector2(.003, 0), Vector2(.003, .010), Vector2(.0075, .011), Vector2(.0085, .017), Vector2(.006, .020), Vector2(0, .021)], bright, 14, Vector3(0, 0, -PI / 2))
		# Fork or cup: an open arc of rubber round the blank's underside.
		var r: float = [.0165, .026][i]
		var bend := []
		for k in 13:
			var a := lerpf(-.62, PI + .62, k / 12.0)
			bend.append(Vector3(cos(a) * -r, top.y + r - .004 - sin(a) * r, top.z))
		Props.bar(n, bend, .0045, rubber, 10)
		Props.lathe(n, Vector3(0, top.y - .034, top.z), [Vector2(.0056, 0), Vector2(.009, .004), Vector2(.0085, .024), Vector2(.0045, .031)], rubber, 16)
	return n


## A small brass bell clipped near the rod's tip.
static func bell() -> Node3D:
	var n := Node3D.new()
	n.name = 'TipBell'
	var brass = load('res://assets/TackleFinish.gd').of('gold')
	# Spun out of one sheet: a full shoulder, a waist, a rolled lip, hollow inside.
	Props.lathe(n, Vector3(0, -.034, 0), [Vector2(.0126, .0012), Vector2(.0133, .0003), Vector2(.0138, .0002), Vector2(.0139, .0010), Vector2(.0132, .0020), Vector2(.0122, .0040), Vector2(.0112, .0066),
		Vector2(.0104, .0096), Vector2(.0098, .0128), Vector2(.0092, .0158), Vector2(.0083, .0186), Vector2(.0068, .0210), Vector2(.0048, .0227), Vector2(.0024, .0236), Vector2(0, .0238)], brass, 56)
	Props.lathe(n, Vector3(0, -.034, 0), [Vector2(0, .0215), Vector2(.0060, .0192), Vector2(.0086, .0150), Vector2(.0100, .0090), Vector2(.0116, .0040), Vector2(.0126, .0012)], brass, 56)
	var steel = load('res://assets/TackleFinish.gd').of('steel')
	Props.lathe(n, Vector3(0, -.0385, 0), [Vector2(0, 0), Vector2(.0017, .0003), Vector2(.0029, .0014), Vector2(.0032, .0030), Vector2(.0027, .0046), Vector2(.0012, .0056), Vector2(.0007, .0070), Vector2(.0007, .0240)], steel, 28)
	var eye := []
	for i in 25: eye.append(Vector3(sin(TAU * i / 24.0) * .0026, -.0076 - cos(TAU * i / 24.0) * .0026, 0))
	Props.bar(n, eye, .0006, steel, 10)
	# The clip that bites on the rod.
	Props.bar(n, [Vector3(0, -.0052, .0004), Vector3(.0006, -.0030, .0016), Vector3(.0010, -.0008, .0026), Vector3(.0004, .0016, .0030), Vector3(-.0006, .0030, .0018), Vector3(-.0004, .0032, -.0008), Vector3(.0004, .0018, -.0022), Vector3(.0010, -.0002, -.0020)], .0006, steel, 10)
	return n
