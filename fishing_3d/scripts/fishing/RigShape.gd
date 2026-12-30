extends RefCounted
## What hangs on the line of each rig and how far it is thrown. A float is on
## float rigs only: a bottom rig is a weight, a lure is itself. The weight and
## the float are true to life in size; seeing them far off is the zoom's work.
## Where the numbers come from: docs/RIG_SHAPES.md.
const FLOAT := &"float"
const WEIGHT := &"weight"
const LURE := &"lure"

## Places where rigs are told apart like this. Elsewhere every rig still flies
## as far as the next and hangs under the old float, until the place is measured.
const PLACES := ["sanbit_reservoir"]

## near: a touch of the button, far: the full swing, past: what a power cast of
## 130% adds to it, all in metres. model: which float (assets/floats) or how
## heavy a weight in grams.
const RIGS := {
	"float": {"kind": FLOAT, "model": &"slim", "near": 3.0, "far": 15.0, "past": 3.0},
	"float_shallow": {"kind": FLOAT, "model": &"short", "near": 3.0, "far": 15.0, "past": 3.0},
	"float_deep": {"kind": FLOAT, "model": &"long", "near": 3.0, "far": 15.0, "past": 3.0},
	"bottom": {"kind": WEIGHT, "model": 75.0, "near": 5.0, "far": 40.0, "past": 10.0},
	"lure": {"kind": LURE, "model": &"", "near": 3.0, "far": 30.0, "past": 6.0},
	"wakasagi": {"kind": FLOAT, "model": &"short", "near": 2.0, "far": 6.0, "past": 0.0},
}
const FULL := 1.0
const POWER := 1.3
## The shape of the swing: the last of the power counts for a little more.
const CURVE := 1.15
## How fast a weight goes down on its line, metres a second.
const SINKS := 2.2


static func told_apart(place: String) -> bool: return place in PLACES


static func of(rig: String) -> Dictionary: return RIGS.get(rig, RIGS.float)


static func kind(rig: String, place: String) -> StringName:
	if not told_apart(place): return LURE if rig == "lure" else FLOAT
	return of(rig).kind


## Metres a cast of this power carries. Only for places told apart.
static func reach(rig: String, power: float) -> float:
	var row := of(rig)
	var over := clampf((power - FULL) / (POWER - FULL), 0.0, 1.0)
	return row.near + (row.far - row.near) * pow(clampf(power, 0.0, FULL), CURVE) + row.past * over
