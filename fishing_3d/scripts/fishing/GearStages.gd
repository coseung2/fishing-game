extends RefCounted
## Native rated grades only; no shop, purchase, inventory or save ownership.
## The three independent indexes are main line 1..5, rod 1..4, reel 1..3.
const Hooks := preload('res://scripts/fishing/Hooks.gd')
const LINE_KGF := [3.8, 5.6, 8.1, 11.3, 37.5]
const ROD_NM := [75.0, 155.0, 215.0, 700.0]
const HANDLE_NM := [8.0, 16.0, 60.0]
const G := 9.80665
const SMALL_BRAKE_NM := G * 6.1 * .025
const BRAKE_NM := [SMALL_BRAKE_NM, 2.25, 6.0]
## Metres on the spool. The first two hold what the shop's loadout says; the
## big reel holds a long run of a tuna's.
const SPOOL_M := [0.0, 0.0, 250.0]
const DIAMETER := .0003
const DEFAULT := Vector3i.ONE

static func valid(stages: Vector3i) -> bool:
	return stages.x >= 1 and stages.x <= LINE_KGF.size() and stages.y >= 1 and stages.y <= ROD_NM.size() and stages.z >= 1 and stages.z <= HANDLE_NM.size()

## Temporary pre-inventory migration: already equipped larger hooks get
## their corresponding rod/reel/line. No ownership or save fields change.
static func from_hook(size: int) -> Vector3i:
	match size:
		7: return Vector3i(2, 2, 1)
		9: return Vector3i(3, 2, 2)
		12: return Vector3i(4, 3, 2)
		16: return Vector3i(5, 4, 3)
		_: return DEFAULT

static func line_kgf(stages: Vector3i) -> float:
	return float(LINE_KGF[stages.x-1]) if valid(stages) else 0.0

static func brake_scale(stages: Vector3i) -> float:
	return BRAKE_NM[stages.z-1] / SMALL_BRAKE_NM if stages.z >= 2 and stages.z <= BRAKE_NM.size() else 1.0

static func capacity_m(stages: Vector3i, loaded: float) -> float:
	return maxf(loaded, SPOOL_M[stages.z-1]) if valid(stages) and loaded > 0.0 else loaded

static func spool_radius(capacity: float, length: float) -> float:
	var wound := clampf(capacity - length, 0.0, maxf(0.0, capacity))
	return sqrt(.022 * .022 + DIAMETER * DIAMETER * wound / (4.0 * .018 * .8))

## Nominal cold drag on the actual wound radius; heat and breakaway are
## applied by the native physics, not shown as a different click number.
static func drag_kgf(step: int, stages: Vector3i, capacity: float, length: float) -> float:
	return brake_scale(stages) * (.1 + .3 * clampi(step,0,20)) * .025 / spool_radius(capacity,length)

static func safe_step(stages: Vector3i, leader_kgf: float, capacity: float, length: float, fraction: float) -> int:
	var limit := maxf(0.0, minf(line_kgf(stages),leader_kgf)) * clampf(fraction,0.0,1.0)
	for click in range(20,-1,-1):
		if drag_kgf(click,stages,capacity,length) <= limit + 1e-9: return click
	return 0

## On a new setting use the largest <=50% click at nominal 15m cast.
## The original starter's 6 clicks are preserved; strike-time safety uses
## the actual radius. The user can still move the wheel during a fight.
static func initial_step(stages: Vector3i, hook: int, leader_kgf: float) -> int:
	if hook == Hooks.DEFAULT and stages == DEFAULT:
		return 6
	return safe_step(stages,leader_kgf,capacity_m(stages,100.0),15.0,.5)

static func strain_kgf(mass: float) -> float:
	var raw := 1.3 + .9 * mass
	return 5.0 + .5 * (raw - 5.0) if raw > 5.0 else raw
