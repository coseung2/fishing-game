extends Node
## Resolve the challenge once at hook-set, before the first fight tick.
const Size := preload('res://scripts/data/SizeClass.gd')

func _ready() -> void:
	get_parent().f.struck.connect(_on_strike)

func _on_strike(_distance: float) -> void:
	var lake = get_parent()
	var rod = lake.f
	if lake.needs_lesson() or rod.get('tug_mode') == true or rod.tech == null:
		return
	var tier := Size.of(rod.index, rod.hooked_cm)
	var rare: bool = rod.catalog[rod.index].get('rarity', '') == 'rare'
	rod.tech.pressure = mini(3, maxi(0, tier - Size.ADULT) + int(rare))
