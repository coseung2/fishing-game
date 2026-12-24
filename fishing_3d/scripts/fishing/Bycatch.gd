extends RefCounted
## What comes up on the hook that is no fish (docs/BYCATCH.md). Two ways: what
## lies on the bottom clings to a rig wound in with no fish on it, and what walks
## there finds the bait before the fish does. Neither is in the catalog, and
## neither touches the fish's own dice.

## lift: how hard it hangs (0 to 1, the rod's bend). pace: how fast it can be
## wound in against an empty rig. pull: seconds between two pulls of its own and
## how long each lasts, or zero. lets_go: how often it does on the way in.
## stays: how long it keeps at the bait. bait: what its meat is worth on the hook.
const KINDS := {
	"mussel": {"name": "홍합 덩어리", "model": "MusselClump", "every": 3, "seed": -1, "size": Vector2(.12, .20), "kg": Vector2(.3, 1.5),
		"lift": .62, "pace": .50, "pull": Vector2.ZERO, "lets_go": .10, "stays": 0.0, "bait": 3},
	"kelp": {"name": "미역", "model": "SeaweedClump", "every": 3, "seed": 0, "size": Vector2(.25, .45), "kg": Vector2(.15, .8),
		"lift": .46, "pace": .55, "pull": Vector2.ZERO, "lets_go": .22, "stays": 0.0, "bait": 0},
	"green_laver": {"name": "파래 뭉치", "model": "SeaweedClump", "every": 3, "seed": 1, "size": Vector2(.15, .32), "kg": Vector2(.08, .4),
		"lift": .36, "pace": .62, "pull": Vector2.ZERO, "lets_go": .28, "stays": 0.0, "bait": 0},
	"hornwort": {"name": "붕어마름", "model": "SeaweedClump", "every": 3, "seed": 2, "size": Vector2(.18, .40), "kg": Vector2(.06, .4),
		"lift": .34, "pace": .62, "pull": Vector2.ZERO, "lets_go": .28, "stays": 0.0, "bait": 0},
	"amur_starfish": {"name": "아무르불가사리", "model": "Starfish", "every": 2, "seed": 0, "size": Vector2(.12, .24), "kg": Vector2(.06, .35),
		"lift": .30, "pace": .70, "pull": Vector2.ZERO, "lets_go": 0.0, "stays": 0.0, "bait": 0},
	"bat_star": {"name": "별불가사리", "model": "Starfish", "every": 2, "seed": 1, "size": Vector2(.06, .12), "kg": Vector2(.03, .12),
		"lift": .22, "pace": .75, "pull": Vector2.ZERO, "lets_go": 0.0, "stays": 0.0, "bait": 0},
	"river_mussel": {"name": "말조개", "model": "FreshwaterMussel", "every": 3, "seed": -1, "size": Vector2(.06, .12), "kg": Vector2(.04, .22),
		"lift": .26, "pace": .72, "pull": Vector2.ZERO, "lets_go": .16, "stays": 0.0, "bait": 3},
	"mud_crab": {"name": "칠게", "model": "Crab", "every": 2, "seed": 0, "size": Vector2(.030, .042), "kg": Vector2(.02, .05),
		"lift": .20, "pace": .75, "pull": Vector2(1.0, .22), "lets_go": .30, "stays": 14.0, "bait": 1},
	"swimming_crab": {"name": "민꽃게", "model": "Crab", "every": 2, "seed": 1, "size": Vector2(.07, .11), "kg": Vector2(.08, .28),
		"lift": .30, "pace": .65, "pull": Vector2(.9, .25), "lets_go": .30, "stays": 14.0, "bait": 1},
	"snapping_turtle": {"name": "늑대거북", "model": "Turtle", "every": 3, "seed": 0, "size": Vector2(.24, .38), "kg": Vector2(3.0, 9.5),
		"lift": .78, "pace": .36, "pull": Vector2(4.6, 2.0), "lets_go": .08, "stays": 20.0, "bait": 0},
	"slider": {"name": "붉은귀거북", "model": "Turtle", "every": 3, "seed": 1, "size": Vector2(.20, .27), "kg": Vector2(1.1, 2.8),
		"lift": .60, "pace": .42, "pull": Vector2(4.6, 1.7), "lets_go": .10, "stays": 18.0, "bait": 0},
	"tracaja": {"name": "트라카자", "model": "Turtle", "every": 3, "seed": 2, "size": Vector2(.26, .40), "kg": Vector2(2.4, 7.5),
		"lift": .74, "pace": .38, "pull": Vector2(5.0, 2.1), "lets_go": .08, "stays": 20.0, "bait": 0},
}
## Per place: what clings, and what walks up, each with its share.
const CLINGS := {
	"estuary_breakwater": {"mussel": .40, "kelp": .20, "amur_starfish": .16, "bat_star": .12},
	"open_sea": {"amur_starfish": .25, "bat_star": .15},
	"jeju_rocks": {"kelp": .45, "bat_star": .12},
	"tidal_flat": {"green_laver": .60},
	"sanbit_reservoir": {"hornwort": .45, "river_mussel": .25},
	"cypress_bayou": {"hornwort": .55},
	"fuji_lake": {"hornwort": .55},
}
const WALKS := {
	"estuary_breakwater": {"swimming_crab": 1.0},
	"tidal_flat": {"mud_crab": 1.0},
	"cypress_bayou": {"snapping_turtle": .35, "slider": .30},
	"casimbu_riffle": {"tracaja": .5},
}
## The chance at a fitting spot with a bottom rig, for a cast wound in empty and
## for a cast laid out.
const CLING := .20
const WALK := .036
const RIGS := {"bottom": 1.0, "float_deep": .6, "float": .2, "float_shallow": .2}
const SPOTS := ["weedline", "sunken", "boulder", "edge"]
const OFF_SPOT := .5
## Animals come for meat; dough and corn hardly draw them.
const MEAT := ["worm", "shrimp", "minnow"]
const PLAIN_BAIT := .3
## Not before the bait has lain this long (s), and well before the fish.
const LIES := 15.0
const AHEAD := 5.0
const LONG_WAIT := 25.0
## Casts between two of them.
const APART := 8

var kind := ""
var size := 0.0
var kg := 0.0
var seed_ := 0
## Seconds it has been at the bait or on the hook.
var t := 0.0
## How far in it lets go (0 to 1), or 2 for never.
var goes := 2.0


static func of(id: String, dice: RandomNumberGenerator) -> RefCounted:
	var one: RefCounted = new()
	var row: Dictionary = KINDS[id]
	var how := dice.randf()
	one.kind = id
	one.size = lerpf(row.size.x, row.size.y, how)
	one.kg = lerpf(row.kg.x, row.kg.y, how * how)
	one.seed_ = dice.randi_range(0, 9999) * int(row.every) + (dice.randi_range(0, int(row.every) - 1) if row.seed < 0 else int(row.seed))
	one.goes = dice.randf_range(.55, .92) if dice.randf() < row.lets_go else 2.0
	return one


## How likely it is on this cast, before the place's own shares.
static func fits(rig: String, spot: String) -> float:
	return float(RIGS.get(rig, 0.0)) * (1.0 if spot in SPOTS else OFF_SPOT)


## What clings to a rig wound in empty, or null.
static func cling(place: String, rig: String, spot: String, dice: RandomNumberGenerator) -> RefCounted:
	return _drawn(CLINGS.get(place, {}), CLING * fits(rig, spot), dice)


## What finds the bait before a fish that is `wait` seconds off, or null.
static func walk(place: String, rig: String, bait: String, spot: String, wait: float, dice: RandomNumberGenerator) -> RefCounted:
	if wait < LIES + AHEAD: return null
	return _drawn(WALKS.get(place, {}), WALK * fits(rig, spot) * (1.0 if bait in MEAT else PLAIN_BAIT) * (1.5 if wait >= LONG_WAIT else 1.0), dice)


static func _drawn(shares: Dictionary, chance: float, dice: RandomNumberGenerator) -> RefCounted:
	var roll := dice.randf()
	for id: String in shares:
		roll -= chance * float(shares[id])
		if roll < 0.0: return of(id, dice)
	return null


func row() -> Dictionary:
	return KINDS[kind]


func alive() -> bool:
	return row().pull != Vector2.ZERO


func turtle() -> bool:
	return row().model == "Turtle"


## Its own pull just now, 0 to 1: a crab plucks, a turtle leans away and rests.
func pulls() -> float:
	var beat: Vector2 = row().pull
	if beat == Vector2.ZERO: return 0.0
	var at := fposmod(t + beat.x * .4, beat.x)
	return sin(PI * at / beat.y) if at < beat.y else 0.0


## What the rod's tip shows of it while it is at the bait, 0 to 1.
func tug() -> float:
	return pulls() * (.55 if turtle() else .22) + (.05 * absf(sin(t * 19.0)) if not turtle() else 0.0)


## What the float does then: a crab makes it shiver, a turtle walks off with it.
func moved() -> Vector3:
	if turtle(): return Vector3(minf(.35, t * .02) + .10 * pulls(), -.10 * pulls(), 0)
	return Vector3(.02 * sin(t * 3.1), -.025 * pulls() - .006 * sin(t * 21.0), 0)


## How the rod is bent while it is wound in.
func load_now() -> float:
	return row().lift * (1.0 + .30 * pulls() * (1.0 if turtle() else .8)) + (.03 * sin(t * 31.0) if alive() and not turtle() else 0.0)


## How far to one side of the line it is, in metres.
func aside() -> float:
	return .55 * sin(t * TAU / (2.0 * row().pull.x)) if turtle() else 0.0


func build() -> Node3D:
	return load("res://assets/bycatch/%s.gd" % row().model).build(seed_, size)


func weight_text() -> String:
	return "%.2f kg" % kg if kg >= 1.0 else "%d g" % roundi(kg * 1000.0)


## What can be done with it, as [key id, words]; the first is the one that
## leaves nothing behind.
func choices(baits: bool, keeps := true) -> Array:
	var out := [["go", "놓아주기" if alive() else "떼어 내기"]]
	if baits and int(row().bait) > 0: out.append(["bait", "미끼로 쓰기"])
	elif turtle() and keeps: out.append(["keep", "데려가기"])
	return out
