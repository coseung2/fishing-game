extends RefCounted
## What hangs on the line of each rig and how far it is thrown. A float is on
## float rigs only: a bottom rig is a weight, a lure is itself. The weight and
## the float are true to life in size; seeing them far off is the zoom's work.
## Where the numbers come from: docs/RIG_SHAPES.md.
const FLOAT := &"float"
const WEIGHT := &"weight"
const LURE := &"lure"

## Places where rigs are told apart like this: all of them. A place not named
## here (a trial's own water) keeps one reach and the old float for every rig.
const PLACES := ["sanbit_reservoir", "mist_valley", "solgae_bend", "estuary_breakwater", "cypress_bayou",
	"fuji_lake", "amazon_blackwater", "casimbu_riffle", "tidal_flat", "open_sea", "jeju_rocks"]
## Where the float is the sea's: a stout one with a hole down the middle that
## carries its own lead, so it is thrown farther.
const SALT := ["estuary_breakwater", "tidal_flat", "open_sea", "jeju_rocks"]

## near: a touch of the button, far: the full swing, past: what a power cast of
## 130% adds to it, all in metres. model: which float (assets/floats) or how
## heavy a weight in grams.
const RIGS := {
	"float": {"kind": FLOAT, "model": &"slim", "near": 3.0, "far": 15.0, "past": 3.0},
	"float_shallow": {"kind": FLOAT, "model": &"short", "near": 3.0, "far": 15.0, "past": 3.0},
	"float_deep": {"kind": FLOAT, "model": &"long", "near": 3.0, "far": 15.0, "past": 3.0},
	"bottom": {"kind": WEIGHT, "model": 75.0, "near": 5.0, "far": 40.0, "past": 10.0},
	"lure": {"kind": LURE, "model": &"", "near": 3.0, "far": 30.0, "past": 6.0},
	"wakasagi": {"kind": FLOAT, "model": &"short", "near": 2.0, "far": 12.0, "past": 0.0},
}
const SEA_FLOAT := {"kind": FLOAT, "model": &"hole", "near": 3.0, "far": 20.0, "past": 5.0}
const FULL := 1.0
const POWER := 1.3
## The shape of the swing: the last of the power counts for a little more.
const CURVE := 1.15
## How fast a weight goes down on its line, metres a second.
const SINKS := 2.2


static func told_apart(place: String) -> bool: return place in PLACES


static func of(rig: String, place := "") -> Dictionary:
	var row: Dictionary = RIGS.get(rig, RIGS.float)
	return SEA_FLOAT if row.kind == FLOAT and rig != "wakasagi" and place in SALT else row


static func kind(rig: String, place: String) -> StringName:
	if not told_apart(place): return LURE if rig == "lure" else FLOAT
	return of(rig, place).kind


## How a float sits when nothing touches it: how high over its own water line,
## and how far it nods (m). The sea's shows a centimetre and has to lie on it.
static func sits(rig: String, place: String) -> Vector2:
	return Vector2(0.0, .006) if of(rig, place).get("model") is StringName and of(rig, place).model == &"hole" else Vector2(.03, .033)


## No fish lifts it higher over its water line than this: a stout float whose
## lead is taken up rolls and rides a little higher, it does not leave the water.
static func highest(rig: String, place: String) -> float:
	return .014 if sits(rig, place).x == 0.0 else INF


## Metres a cast of this power carries. Only for places told apart.
static func reach(rig: String, power: float, place := "") -> float:
	var row := of(rig, place)
	var over := clampf((power - FULL) / (POWER - FULL), 0.0, 1.0)
	return row.near + (row.far - row.near) * pow(clampf(power, 0.0, FULL), CURVE) + row.past * over
