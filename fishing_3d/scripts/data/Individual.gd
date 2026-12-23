extends RefCounted
## What sets one fish apart from others of its species and size.
## New catches keep a positive seed. Zero preserves the exact legacy sequence.

## Depth and width along the body, shoulder to tail root. Each trait adds its
## curve times a personal amount.
const Catalog := preload("res://scripts/data/SanbitCatchProfile.gd")
const SizeClass := preload("res://scripts/data/SizeClass.gd")
# Relative section volumes, shoulder to tail. Fins do not add body mass.
const SECTIONS := [14., 21., 23., 19., 13., 7., 3.]
## Fish of one kind and length differ in depth by about one part in twenty
## (bitterlings measured by the Korean Journal of Ichthyology 26:249), so the
## traits below reach the depth at this share.
const DEPTH_SHARE := .6
const BUILD := {
	"hump": {"depth": [.05, .11, .06, .00, -.01, .0, .0], "width": [.02, .03, .02, .0, .0, .0, .0]},
	"belly": {"depth": [.01, .05, .09, .07, .02, .0, .0], "width": [.03, .10, .14, .10, .03, .0, .0]},
	"frame": {"depth": [.05, .06, .06, .06, .06, .05, .03], "width": [.05, .06, .06, .06, .06, .05, .03]},
	"tail": {"depth": [.0, .0, -.01, .02, .07, .11, .12], "width": [.0, .0, .0, .02, .05, .06, .04]},
}


static func weight_grams(id: int, cm: float, appearance_seed: int) -> int:
	var length_cm := snappedf(cm, .1)
	var coefficient := Catalog.grams_per_cm3_for(id)
	if coefficient <= 0. or not is_finite(length_cm) or length_cm <= 0.:
		return 0
	var own := of(id, length_cm, Catalog.vary_for(id), appearance_seed)
	var look := SizeClass.growth(id, length_cm) if appearance_seed > 0 else SizeClass.look(id, SizeClass.of(id, length_cm))
	var volume := 0.
	for i in SECTIONS.size():
		volume += SECTIONS[i] * own.depth[i] * own.width[i]
	var condition := clampf(volume * .01 * float(look.depth), .70, 1.35)
	return maxi(1, roundi(pow(length_cm, 3) * coefficient * condition))


static func new_seed() -> int:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return rng.randi_range(1, 2147483647)


static func of(id: int, cm: float, vary := {}, appearance_seed := 0) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([id, appearance_seed]) if appearance_seed > 0 else hash([id, roundi(snappedf(cm, .1) * 10.)])
	var build: float = vary.get("build", 1.)
	var depth := [1., 1., 1., 1., 1., 1., 1.]
	var width := [1., 1., 1., 1., 1., 1., 1.]
	for part in BUILD:
		var amount := clampf(rng.randfn(0., .85), -1.6, 1.6) * build
		for i in 7:
			depth[i] += BUILD[part].depth[i] * amount * DEPTH_SHARE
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
