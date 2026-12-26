extends RefCounted
## The toothed fish of the blackwater and the wire-leader choice, kept pure so
## both the rule and a test can read the numbers without a fight or a scene.
## Based on docs/place-purpose/amazon_blackwater.md 4.2 and 4.3, and
## docs/TACKLE_GROWTH.md ("이빨 고기와 와이어 목줄").
##
## A toothed fish that is hooked wears the leader as long as it is worked,
## whether it is heavy enough for the leader or not. With a wire leader it
## cannot fray the leader with its teeth, but every other kind bites less
## often (and the wait grows by the lost share). The rule is off unless the
## place enables it, so no other map's odds or fight changes by default.

const Hooks := preload("res://scripts/fishing/Hooks.gd")

## Species that cut a leader with their teeth (spec 4.2: Amazon four, plus
## samchi for the future sea rule; only the enabled places use the rule).
const TOOTHED := ["red_piranha", "black_piranha", "payara", "aimara", "samchi"]
## Places where the rule is on in this first step. Other maps keep their
## old bite and fight judgements.
const PLACES := ["amazon_blackwater"]
## CatchPressure's old leader-wear unit: a leader's full load in HUD units.
const FRAY := 2.0
## A toothed fish frays the leader as though it were at least this many
## doublings over the leader's weight (spec 4.2's starting value).
const LEAST_OVER := 1.4
const MOST_OVER := 3.4
## Non-toothed fish bite at eight tenths when the wire is fitted.
const WIRE_BITE := 0.8
## Price of the wire leader in the lodge's points (TACKLE_GROWTH).
const WIRE_PRICE := 300
## Why the leader is wearing in the fight state; Tackle and the sound use it
## to show frayed strands and the tip's tremor without a hint sentence.
const FRAY_FROM := "teeth"
## The state key of a worn leader's new strength and the first bite's mark.
const FRAY_FIELD := "fray"
const CAUSE_FIELD := "fray_from"
## The leader strength when the fish took it, and the saved wear (0..1) it
## already had then; they let the fight's fray start where the cast's mark was.
const START_FIELD := "leader_start"
const WORN_FIELD := "leader_wear"


static func enabled_place(place: String) -> bool:
	return place in PLACES


## A map may also opt in explicitly; places without the method stay off.
static func enabled_map(world: Object) -> bool:
	return world != null and world.has_method("teeth_enabled") and bool(world.call("teeth_enabled"))


static func toothed(species_id: String) -> bool:
	return species_id in TOOTHED


## How far past the leader's weight a fish is, in doublings, but never less
## than the toothed minimum. Hooks.made_for is Hooks' weight table.
static func over(hook_size: int, kg: float) -> float:
	if not Hooks.MADE_FOR.has(hook_size):
		return LEAST_OVER
	return maxf(LEAST_OVER, Hooks.outmatched(hook_size, kg))


## The leader's loss of strength in a second at full load, in CatchPressure's
## units; 0 for a fish without teeth, a wire leader, or a place where the
## rule is off.
static func fray_rate(enabled: bool, species_id: String, hook_size: int, kg: float, wire: bool) -> float:
	if not enabled or wire or not toothed(species_id):
		return 0.0
	return FRAY * minf(MOST_OVER, over(hook_size, kg))


## The bite weight of one species with the wire fitted: toothed fish keep
## their share, the rest bite at WIRE_BITE. Without the rule or wire: 1.
static func bite_scale(enabled: bool, species_id: String, wire: bool) -> float:
	if not enabled or not wire:
		return 1.0
	return 1.0 if toothed(species_id) else WIRE_BITE


## BiteModel traits: species_id -> {"wire": {"on": scale}}. The wire
## condition is only put on a cast where Teeth is enabled and the wire is on.
static func bite_traits(catalog: Array) -> Dictionary:
	var out := {}
	for row: Dictionary in catalog:
		var id := str(row.get("species_id", ""))
		if id.is_empty():
			continue
		out[id] = {"wire": {"on": 1.0 if toothed(id) else WIRE_BITE}}
	return out


## The wait multiplier the spec gives for the lost share: the sum before the
## wire's reduction divided by the sum after it. Arrays are per catalog row.
static func wait_factor(before: Array, after: Array) -> float:
	var was := 0.0
	var now := 0.0
	for i in mini(before.size(), after.size()):
		was += float(before[i])
		now += float(after[i])
	return was / now if now > 0.0 else 1.0


## How much of the world's frayed line end to show, 0 when no tooth has worn
## this leader and up to 1 as more of it is lost. Pure so Tackle can read it
## without reaching into a fight.
static func fray_amount(state: Dictionary) -> float:
	if str(state.get(CAUSE_FIELD, "")) != FRAY_FROM:
		return 0.0
	var whole := float(state.get("leader_new", 0.0))
	if whole <= 0.0:
		return 0.0
	var left := float(state.get("leader", whole))
	if not state.has(START_FIELD):
		return clampf(.35 + (whole - left) / maxf(whole * .25, 1.0) * .65, .35, 1.0)
	var start := maxf(float(state.get(START_FIELD, whole)), 1.0)
	var base := clampf(maxf(.35, float(state.get(WORN_FIELD, 0.0))), .35, .95)
	var span := maxf(start * .25, 1.0)
	var progress := (start - left) / span
	return clampf(base + progress * (1.0 - base), base, 1.0)
