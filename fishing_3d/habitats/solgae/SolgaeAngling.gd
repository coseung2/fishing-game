extends "res://Angling.gd"
## Only the outside-pool local ecology differs. No new IDs, sizes, bite clocks,
## odds in Sanbit, equipment levels, journal data or extra RNG draws.
const Bend := preload("res://habitats/solgae/SolgaeReach.gd")
const EXPECTED := {1:"mid_latitude_carp",2:"mid_latitude_catfish",5:"crucian_carp"}
const EXPECTED_MODELS := {1:"common_carp",2:"catfish",5:"crucian_carp"}
const ROSTER := [1,2,5]

func catalogue_ok() -> bool:
	if not catalog is Array:
		return false
	for i: int in ROSTER:
		if i >= catalog.size() or not catalog[i] is Dictionary:
			return false
		var row: Dictionary = catalog[i]
		if row.get("species_id") != EXPECTED[i] or row.get("model") != EXPECTED_MODELS[i]:
			return false
		# Existing rigs only. No accidental fallback to an arbitrary fish asset.
		if not ResourceLoader.exists("res://catch/models/%s.glb" % EXPECTED_MODELS[i]):
			return false
	return true

func _species_pool(bait_name: String) -> Array:
	var pool: Array = []
	for i: int in ROSTER:
		pool.append(i)
		if bait_name in catalog[i].baits:
			pool.append(i)
	return pool

func click(pressed,player,world):
	if (pressed and phase == "idle") or (not pressed and phase == "charge"):
		# Guard both ends of the player gesture; moving/turning during charge
		# cannot silently move the launch out of the signed shoreline envelope.
		if not world is Bend or not Bend.stance_ok(player.global_position,-player.global_basis.z,player.is_on_floor()):
			cancel("밝은 띠 안에 서서 물굽이를 정면으로 바라보세요.")
			return
		if not catalogue_ok() or (not pressed and not Bend.target_ok(player.global_position,-player.global_basis.z,power)):
			cancel("깊은 소를 향한 투척 지점을 확인해 주세요.")
			return
	super.click(pressed,player,world)
