extends Node
## Resolve the challenge once at hook-set, before the first fight tick.
const Size := preload('res://scripts/data/SizeClass.gd')
const Teeth := preload('res://scripts/fishing/Teeth.gd')
## HUD tension units the leader loses in a second at full load, for each time
## the fish doubles what it is made for.
const FRAY := 2.0
## How much work such a fish takes to tire for each doubling (Technique).
const STAY := 13.0

func _ready() -> void:
	get_parent().f.struck.connect(_on_strike)
	get_parent().f.notice.connect(_on_notice)

func _on_notice(_text: String) -> void:
	var lake = get_parent()
	var part: String = lake.f.state.get('broken_part', '')
	if part == '': return
	lake.f.state.erase('broken_part')
	var names := {'line':'원줄', 'leader':'목줄', 'hook':'바늘', 'rod':'낚싯대'}
	# Only a fish past the hook's leader is too much for this hook.
	if part == 'leader' and lake.f.state.get('scars', false):
		lake.notify.call_deferred(lake.f.FRAYED)
		return
	lake.notify.call_deferred('%s 파손 · 장력이 높아지면 감기를 멈추세요' % names[part])

func _on_strike(_distance: float) -> void:
	var lake = get_parent()
	var rod = lake.f
	if rod.get('tug') != null or rod.tech == null:
		return
	# Snapshot the actual cast, not a later selection. Units are the existing tension scale.
	var limits := ratings(rod._cast_rig, float(rod._cast_loadout.line_strength))
	var part := weakest(limits)
	rod.state['weakest'] = part
	rod.state['break_limit'] = limits[part]
	rod.cover.reset()
	var row: Dictionary = rod.catalog[rod.index] if rod.catalog is Array and rod.index >= 0 and rod.index < rod.catalog.size() and rod.catalog[rod.index] is Dictionary else {}
	var tier := Size.of(rod.index, rod.hooked_cm)
	# The drowned-forest window is decided once, on the hook-set: a map with
	# cover_near, a big/trophy peacock bass, redtail catfish or aimara, and
	# the cast within 6 m of a trunk. Other maps have no cover_near, so it is
	# off there by default. The broken leader is written to the wear slot.
	var map: Variant = lake.get('w')
	var has_cover: bool = map != null and map.has_method('cover_near')
	var cover_distance := INF
	var toward := Vector3.ZERO
	if has_cover:
		cover_distance = float(map.call('cover_near', rod.target))
		if map.has_method('cover_dir'):
			toward = map.call('cover_dir', rod.target)
	var teaching: bool = lake.needs_lesson()
	if not teaching and rod.cover.begin(has_cover, str(row.get('species_id', '')), tier, cover_distance, toward):
		rod.wear_slot = rod.hand_slot()
	if teaching:
		return
	var rare: bool = rod.catalog[rod.index].get('rarity', '') == 'rare'
	rod.tech.pressure = mini(3, maxi(0, tier - Size.ADULT) + int(rare))
	# A rare trophy over a metre has an extra endurance pool. Work, not a clock,
	# depletes it. Normal catches and the teaching fight keep their usual pace.
	if rare and tier == Size.TROPHY and rod.hooked_cm >= 100.0:
		rod.tech.endurance = clampf(rod.hooked_cm * 1.9, 190.0, 505.0)
		rod.tech.remaining = rod.tech.endurance
		rod.state['long_fight'] = true
	# Where hooks are told apart, a fish heavier than the leader is made for
	# holds out for its weight and frays it (Angling._fray), and its size and
	# spirit wear the leader too in place of a snap in the first seconds. A lure
	# is tied on as strong a leader as it needs.
	var kg := weight_kg(row, rod.hooked_cm)
	if not row.is_empty() and rod.Schools.stations_at(rod._spot_place) and rod._cast_rig != 'lure':
		var over := minf(3.4, rod.Hooks.outmatched(rod.hook_size, kg))
		rod.state['fray'] = FRAY * minf(3.4, over + .3 * rod.tech.pressure)
		rod.state['leader_new'] = limits.leader
		# Only a fish too heavy for it leaves its mark on the leader afterwards.
		rod.state['scars'] = over > 0.0
		rod.wear_slot = rod.hand_slot()
		var worn: float = rod.equipment.rows[rod.wear_slot][2] if rod.wear_slot >= 0 else 0.0
		rod.state['leader'] = limits.leader - worn * rod.LEADER_UNITS
		rod.state['whole'] = limits[part]
		if rod.state.leader < float(rod.state.break_limit):
			rod.state['break_limit'] = rod.state.leader
			rod.state['weakest'] = 'leader'
		rod.tech.pressure = 0
		if over > 0.0 and rod.tech.endurance <= 0.0:
			rod.tech.endurance = STAY * over
			rod.tech.remaining = rod.tech.endurance
			rod.state['long_fight'] = true
	# Toothed fish of the blackwater wear the leader on the teeth; a fitted
	# wire stops that. Both ordinary and lure rigs follow the same rule, and
	# maps without the rule never enter this branch.
	if not row.is_empty() and Teeth.enabled_place(rod._spot_place):
		var rate: float = Teeth.fray_rate(true, str(row.get('species_id', '')),
			rod.hook_size, kg, rod.wire_fitted())
		if rate > 0.0:
			rod.state[Teeth.FRAY_FIELD] = rate
			rod.state[Teeth.CAUSE_FIELD] = Teeth.FRAY_FROM
			rod.state['leader_new'] = limits.leader
			rod.state['scars'] = true
			rod.wear_slot = rod.hand_slot()
			var worn: float = rod.equipment.rows[rod.wear_slot][2] if rod.wear_slot >= 0 else 0.0
			rod.state['leader'] = limits.leader - worn * rod.LEADER_UNITS
			rod.state[Teeth.START_FIELD] = rod.state['leader']
			rod.state[Teeth.WORN_FIELD] = clampf(worn, 0.0, .95)
			rod.state['whole'] = limits[part]
			if rod.state.leader < float(rod.state.break_limit):
				rod.state['break_limit'] = rod.state.leader
				rod.state['weakest'] = 'leader'

## The hooked fish's weight in kg, from its catalog density and length.
static func weight_kg(row: Dictionary, cm: float) -> float:
	return float(row.get('grams_per_cm3', 0.0)) * pow(cm, 3) * .001

# Effective capacities in HUD units, including the standard rod's 4.4 cushion.
# Ties prefer the replaceable terminal item. Equipment is not deleted on loss.
static func ratings(rig: String, line: float) -> Dictionary:
	var leader := 104.0 if rig == 'float_shallow' else 111.0
	var hook := 105.0 if rig == 'lure' else 109.0
	if rig == 'bottom':
		leader = 116.0
		hook = 115.0
	return {'leader':leader, 'hook':hook, 'line':line+4.4, 'rod':112.0}

static func weakest(limits: Dictionary) -> String:
	var part := 'leader'
	for key in ['hook','line','rod']:
		if limits[key] < limits[part]: part = key
	return part
