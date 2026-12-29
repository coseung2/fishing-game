extends RefCounted
## Density of an authored habitat at a proposed position. Map code supplies the
## physical samples and chooses the assets; this script never visits the scene tree,
## creates resources or uses the map/global RNG. No work on render/physics frames.
##
## rule: weight (probability in a perfect habitat); any AXES as [lo, hi, fade]
## in the axis's units; cluster_weight and parent_weight in [0,1].
## sample: values for constrained axes; cluster and parent_density in [0,1]
## when weighted. An absent constrained input rejects the candidate. height_m is
## stationary ground elevation, not the tide-displaced height, on the mudflat.
const AXES := ["shore_m", "height_m", "slope_deg", "trail_m", "tree_m"]


static func density(rule: Dictionary, sample: Dictionary) -> float:
	var result := clampf(rule.get("weight", 1.0), 0.0, 1.0)
	for axis in AXES:
		if not rule.has(axis):
			continue
		var band: Array = rule[axis]
		if band.size() != 3 or not sample.has(axis):
			return 0.0
		var value := float(sample[axis])
		var lo := float(band[0])
		var hi := float(band[1])
		var fade := float(band[2])
		if not is_finite(value) or lo > hi or fade < 0.0:
			return 0.0
		# The plateau includes both endpoints. Smooth falloff is *outside* it.
		var distance_out := maxf(maxf(lo - value, value - hi), 0.0)
		if distance_out > 0.0:
			if distance_out >= fade:
				return 0.0
			result *= 1.0 - smoothstep(0.0, fade, distance_out)
	var cluster_weight := clampf(rule.get("cluster_weight", 0.0), 0.0, 1.0)
	if cluster_weight > 0.0:
		if not sample.has("cluster"):
			return 0.0
		result *= lerpf(1.0, clampf(sample["cluster"], 0.0, 1.0), cluster_weight)
	var parent_weight := clampf(rule.get("parent_weight", 0.0), 0.0, 1.0)
	if parent_weight > 0.0:
		if not sample.has("parent_density"):
			return 0.0
		result *= lerpf(1.0, clampf(sample["parent_density"], 0.0, 1.0), parent_weight)
	return result


## Exactly one draw, even for certain acceptance or rejection. Pass a dedicated
## local placement RNG so changing a habitat does not perturb existing scenery.
static func accepts(rule: Dictionary, sample: Dictionary, rng: RandomNumberGenerator) -> bool:
	var draw := rng.randf()
	var p := density(rule, sample)
	return p >= 1.0 or draw < p


## Stateless, smoothly interpolated values from a metre-scale lattice. A negative
## cell uses floor too; adjoining positive/negative tiles agree along their seams.
static func cluster_at(xz: Vector2, salt: int, cell_m: float) -> float:
	if cell_m <= 0.0:
		return 0.0
	var cell := xz / cell_m
	var ix := floori(cell.x)
	var iz := floori(cell.y)
	var fx := smoothstep(0.0, 1.0, cell.x - ix)
	var fz := smoothstep(0.0, 1.0, cell.y - iz)
	var a := lerpf(_corner(ix, iz, salt), _corner(ix + 1, iz, salt), fx)
	var b := lerpf(_corner(ix, iz + 1, salt), _corner(ix + 1, iz + 1, salt), fx)
	return lerpf(a, b, fz)


static func _corner(ix: int, iz: int, salt: int) -> float:
	return float(hash(Vector3i(ix, iz, salt)) & 0x00ffffff) / 16777215.0
