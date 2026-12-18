extends RefCounted
## Young, adult, big and trophy fish of one species.
## The class follows from the saved length, so the journal format is unchanged.
const Catalog := preload("res://scripts/data/SanbitCatchProfile.gd")
enum { YOUNG, ADULT, BIG, TROPHY }
const NAMES := ["치어", "성어", "대물", "트로피"]
const KEYS := ["young", "adult", "big", "trophy"]
## Shortest length of each class, as a share of the species' usual length.
const FROM := [0.0, .80, 1.12, 1.35]
## Share of catches below each length: 12% young, 64% adult, 19% big, 5% trophy.
const CHANCE := [[0.0, .55], [.12, .80], [.76, 1.12], [.95, 1.35], [1.0, 1.70]]
## How any fish ages: the young are pale and slim with large eyes, the old are
## deep-bodied and strongly coloured. Catalog "looks" adjusts this by species.
const LOOKS := [
	{"light": 1.16, "saturation": .78, "contrast": .95, "depth": .91, "eye": 1.24},
	{"light": 1.0, "saturation": 1.0, "contrast": 1.0, "depth": 1.0, "eye": 1.0},
	{"light": .94, "saturation": 1.1, "contrast": 1.08, "depth": 1.05, "eye": .93},
	{"light": .86, "saturation": 1.22, "contrast": 1.18, "depth": 1.11, "eye": .85},
]


static func of(id: int, cm: float) -> int:
	var usual := Catalog.nominal_cm_for(id)
	if usual <= 0 or cm <= 0.0:
		return ADULT
	# Fight models see raw lengths; the card and aquarium see the recorded tenth.
	var recorded_cm := snappedf(cm, .1)
	for size in [TROPHY, BIG, ADULT]:
		if recorded_cm >= snappedf(FROM[size] * usual, .1):
			return size
	return YOUNG


## Length for one uniform roll in 0..1.
static func length_for(id: int, roll: float) -> float:
	for i in range(1, CHANCE.size()):
		if roll <= CHANCE[i][0]:
			var usual := Catalog.nominal_cm_for(id)
			var cm := usual * remap(roll, CHANCE[i - 1][0], CHANCE[i][0], CHANCE[i - 1][1], CHANCE[i][1])
			# Do not let 0.1 cm storage rounding promote the last few rolls of a tier.
			if usual < 9 and i < FROM.size() and roll < CHANCE[i][0]:
				cm = minf(cm, snappedf(usual * FROM[i], .1) - .050001)
			return cm
	return Catalog.nominal_cm_for(id) * CHANCE[-1][1]


static func look(id: int, size: int) -> Dictionary:
	var result: Dictionary = LOOKS[size].duplicate()
	if size == YOUNG and Catalog.young_model_for(id) != "":
		result.merge(LOOKS[ADULT], true) # Already modelled from a young fish.
	result.merge(Catalog.looks_for(id).get(KEYS[size], {}), true)
	return result


const ANCHORS := [.65, 1., 1.22, 1.55]
const MARK_GAIN := [.88, 1., 1.04, 1.08]


static func growth(id: int, cm: float) -> Dictionary:
	var usual := Catalog.nominal_cm_for(id)
	if usual <= 0 or cm <= 0.:
		return look(id, ADULT)
	var ratio := snappedf(cm, .1) / float(usual)
	var lo := YOUNG if ratio < 1. else (ADULT if ratio < 1.22 else BIG)
	var hi := lo + 1
	var t := smoothstep(ANCHORS[lo], ANCHORS[hi], ratio)
	var a := look(id, lo)
	var b := look(id, hi)
	var result := {}
	for key in ["light", "saturation", "contrast", "depth", "eye", "spot_opacity"]:
		result[key] = lerpf(a.get(key, 1.), b.get(key, 1.), t)
	result.mark_gain = lerpf(a.get("mark_gain", MARK_GAIN[lo]), b.get("mark_gain", MARK_GAIN[hi]), t)
	var ca: Array = a.get("tint", [1., 1., 1.])
	var cb: Array = b.get("tint", [1., 1., 1.])
	result.tint = [lerpf(ca[0], cb[0], t), lerpf(ca[1], cb[1], t), lerpf(ca[2], cb[2], t)]
	# Fade fixed bars instead of sliding them along the flank.
	result.bars = maxf(a.get("bars", 0.), b.get("bars", 0.))
	result.bar_opacity = lerpf(a.get("bar_opacity", 1.) if a.get("bars", 0.) > 0 else 0.,
		b.get("bar_opacity", 1.) if b.get("bars", 0.) > 0 else 0., t)
	return result
