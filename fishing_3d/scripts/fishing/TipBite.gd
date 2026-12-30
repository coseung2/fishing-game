extends RefCounted
## FloatBite's existing clock and story, translated to a floatless rod tip.
## Negative means a drop-back/slack line, positive means pull. No random draw.
const FloatBite := preload("res://scripts/fishing/FloatBite.gd")
# With the present 12 x .18 m rod segments and .34 rad/full pull, the peak
# existing .36 knock becomes roughly 1.8 cm at the tip (.22 becomes 1.1 cm).
# Actual rendered motion must be checked with the integrated Tackle drawing.
const NIBBLE_SCALE := .18
const NIBBLE_MAX := .36 * NIBBLE_SCALE

static func pull(story, at: float, dropping := false) -> float:
	if story == null: return 0.0
	if at < 0.0:
		return clampf(story.tug(at) * NIBBLE_SCALE, 0.0, NIBBLE_MAX)
	if story.ends != FloatBite.TAKE: return 0.0
	# Keep the individual's existing timing and rhythmic differences.
	var tug := clampf(float(story.tug(at)), 0.0, 1.0)
	var take := 0.0
	match story.style:
		FloatBite.LIFT:
			take = smoothstep(0.0, .45, at) * (.52 + .42 * tug)
		FloatBite.DRAG:
			take = smoothstep(0.0, .35, at) * (.58 + .42 * tug)
		FloatBite.SNATCH:
			take = .66 + .34 * tug
		FloatBite.PECK:
			take = .40 + .80 * tug
	if dropping:
		# Load briefly, then lose tension as the fish comes towards the rod.
		take = lerpf(take, -.80 + .12 * tug, smoothstep(.15, .50, at))
	return clampf(take, -1.0, 1.0)


## Only the additional bottom-bite gate. Angling still owns its strike
## window, grace and bail rules. A drop-back needs the reeled-out slack.
static func can_strike(story, at: float, dropping: bool, line_taut: bool) -> bool:
	return story != null and story.ends == FloatBite.TAKE and at >= 0.0 and (not dropping or line_taut)


## Regular, view-only wind/wave cue; caller scales to local weather.
## Never feed this into bell, fish selection or strike logic.
static func sway(at: float) -> float:
	return .015 * sin(at * TAU / 2.4)


## One occasional knock bell (first, then every third existing scheduled
## knock). A frame crossing several knocks still emits at most one.
static func knock_bell(story, before: float, now: float) -> bool:
	if story == null or now <= before: return false
	for i in range(0, story.knocks.size(), 3):
		var at: float = story.knocks[i].from
		if at < 0.0 and before < at and now >= at: return true
	return false
