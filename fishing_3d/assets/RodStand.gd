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
	for hold in [[FORK_AT, .0125], [CUP_AT, .021]]:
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
	var brass = Props.finish('b98a3c', .28, .9)
	Props.lathe(n, Vector3(0, -.034, 0), [Vector2(.0135, 0), Vector2(.0128, .003), Vector2(.0098, .012), Vector2(.0085, .019), Vector2(.0045, .024), Vector2(0, .025)], brass, 20)
	Props.lathe(n, Vector3(0, -.040, 0), [Vector2(0, 0), Vector2(.0034, .002), Vector2(.0034, .005), Vector2(.0012, .008), Vector2(.0012, .020)], brass, 12)
	Props.bar(n, [Vector3(0, -.010, 0), Vector3(0, -.003, 0), Vector3(.003, .002, 0), Vector3(0, .005, 0), Vector3(-.003, .002, 0), Vector3(0, -.002, 0)], .0009, brass, 8)
	return n
