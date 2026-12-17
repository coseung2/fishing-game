extends RefCounted
## What sets one fish apart from others of its species and size.
## Drawn from the species and the recorded length, so a fish looks the same on
## the hook, on the card, in the aquarium and after a restart, with nothing extra
## to save. Uses its own generator: gameplay randomness is untouched.

## Depth and width along the body, shoulder to tail root. Each trait adds its
## curve times a personal amount.
const BUILD := {
	"hump": {"depth": [.05, .11, .06, .00, -.01, .0, .0], "width": [.02, .03, .02, .0, .0, .0, .0]},
	"belly": {"depth": [.01, .05, .09, .07, .02, .0, .0], "width": [.03, .10, .14, .10, .03, .0, .0]},
	"frame": {"depth": [.05, .06, .06, .06, .06, .05, .03], "width": [.05, .06, .06, .06, .06, .05, .03]},
	"tail": {"depth": [.0, .0, -.01, .02, .07, .11, .12], "width": [.0, .0, .0, .02, .05, .06, .04]},
}


static func of(id: int, cm: float, vary := {}) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([id, roundi(snappedf(cm, .1) * 10.)])
	var build: float = vary.get("build", 1.)
	var depth := [1., 1., 1., 1., 1., 1., 1.]
	var width := [1., 1., 1., 1., 1., 1., 1.]
	for part in BUILD:
		var amount := clampf(rng.randfn(0., .85), -1.6, 1.6) * build
		for i in 7:
			depth[i] += BUILD[part].depth[i] * amount
			width[i] += BUILD[part].width[i] * amount
	return {
		"depth": depth,
		"width": width,
		"tail_fin": 1. + rng.randf_range(-.13, .15) * build,
		"head": 1. + rng.randf_range(-.045, .045) * build,
		"eye": rng.randf_range(.94, 1.06),
		"pectoral": rng.randf_range(.88, 1.14),
		"pattern": Vector2(rng.randf_range(0., 40.), rng.randf_range(0., 40.)),
		"shift": float(vary.get("shift", .5)) * rng.randf_range(.75, 1.25),
		"blotch": float(vary.get("blotch", .12)) * rng.randf_range(.45, 1.45),
		"depth_of_mark": float(vary.get("marks", .5)) * rng.randf_range(.7, 1.3),
		"freckle": float(vary.get("freckle", 0.)) * rng.randf_range(.0, 1.3),
		"light": rng.randf_range(.86, 1.12),
		"saturation": rng.randf_range(.74, 1.28),
		"contrast": rng.randf_range(.90, 1.18),
		"warmth": rng.randf_range(-1., 1.) * float(vary.get("warmth", 1.)),
	}
