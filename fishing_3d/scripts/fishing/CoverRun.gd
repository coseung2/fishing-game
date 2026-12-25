extends RefCounted
## The drowned forest rule of the blackwater (docs/place-purpose/
## amazon_blackwater.md 4.4): a big fish of three species hooked by a tree
## within 6 m of the cast pulls into it for a 3 s window. After the first
## 1.2 s, a slack line (tension under 60) adds up to 1.0 s and then the
## leader parts. The window is off unless the map offers cover_near; no
## other place changes. Pure state and numbers, no nodes or saving.

const SizeClass := preload("res://scripts/data/SizeClass.gd")

## The species that dive into the drowned trees, and the smallest size that
## does: big and trophy (SizeClass.BIG, SizeClass.TROPHY).
const SPECIES := ["peacock_bass", "redtail_catfish", "aimara"]
const COVER_M := 6.0
const WINDOW := 3.0
const GRACE := 1.2
const LOOSE_BELOW := 60.0
const LOCK_S := 1.0
const ASSIST_CEILING := 78.0
## The visible line-end lean toward the tree (metres sideways from the cast
## line), growing from 35% to full over the 1.2 s grace. A cue value, not a
## rule number from the spec.
const LEAN_M := .85
## Inclusive edges survive float rounding, like SightFish's.
const EDGE := .0001

## Whether the window is running or snapping now.
var active := false
var snapped := false
var elapsed := 0.0
## Seconds of slack (tension < 60) counted after the grace period.
var loose := 0.0
## The distance that armed it, and the horizontal direction toward the tree.
var distance := INF
var pull := Vector3.ZERO


func reset() -> void:
	active = false
	snapped = false
	elapsed = 0.0
	loose = 0.0
	distance = INF
	pull = Vector3.ZERO


## Decides once, at hook-set. enabled is false on maps without cover_near.
## toward is the horizontal direction from the cast to the nearest tree.
func begin(enabled: bool, species_id: String, size_class: int, cover_distance: float, toward: Vector3 = Vector3.ZERO) -> bool:
	reset()
	distance = cover_distance
	pull = Vector3(toward.x, 0.0, toward.z)
	if pull.length_squared() > 0.0:
		pull = pull.normalized()
	active = enabled and species_id in SPECIES and size_class >= SizeClass.BIG and cover_distance <= COVER_M + EDGE
	return active


func in_grace() -> bool:
	return active and elapsed < GRACE - EDGE


func window_left() -> float:
	return maxf(0.0, WINDOW - elapsed) if active else 0.0


func survived() -> bool:
	return not active and not snapped and elapsed >= WINDOW - EDGE


## The auto tension assist's ceiling while the fish is in the trees: 78
## instead of the strain-raised one, and the strain does not build.
func assist(tension: float, assisted: bool) -> float:
	if active and assisted and tension > ASSIST_CEILING:
		return ASSIST_CEILING
	return tension


func freezes_strain(assisted: bool) -> bool:
	return active and assisted


## How far and which way the line end leans into the trees while the window
## runs: the horizontal pull direction times LEAN_M, rising over the grace
## so the player can see the fish turn for cover before slack costs anything.
func lean() -> Vector3:
	if not active:
		return Vector3.ZERO
	return pull * (LEAN_M * lerpf(.35, 1.0, clampf(elapsed / GRACE, 0.0, 1.0)))


## Advances the window by dt at the tension now on the line. Returns true on
## the tick the leader parts (1.0 s of slack after the 1.2 s grace); clears
## active on its own when the 3 s window has been endured.
func tick(dt: float, tension: float) -> bool:
	if not active or dt <= 0.0:
		return false
	var was := elapsed
	elapsed = minf(WINDOW, elapsed + dt)
	var from := maxf(was, GRACE)
	var to := minf(elapsed, WINDOW)
	if to > from and tension < LOOSE_BELOW:
		loose += to - from
	if loose >= LOCK_S - EDGE:
		snapped = true
		active = false
		return true
	if elapsed >= WINDOW - EDGE:
		active = false
	return false
