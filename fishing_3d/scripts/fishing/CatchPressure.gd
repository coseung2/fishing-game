extends Node
## Resolve the challenge once at hook-set, before the first fight tick.
const Size := preload('res://scripts/data/SizeClass.gd')

func _ready() -> void:
	get_parent().f.struck.connect(_on_strike)
	get_parent().f.notice.connect(_on_notice)

func _on_notice(_text: String) -> void:
	var lake = get_parent()
	var part: String = lake.f.state.get('broken_part', '')
	if part == '': return
	lake.f.state.erase('broken_part')
	var names := {'line':'원줄', 'leader':'목줄', 'hook':'바늘', 'rod':'낚싯대'}
	lake.notify.call_deferred('%s 파손 · 장력이 높아지면 감기를 멈추세요' % names[part])

func _on_strike(_distance: float) -> void:
	var lake = get_parent()
	var rod = lake.f
	if rod.get('tug_mode') == true or rod.tech == null:
		return
	# Snapshot the actual cast, not a later selection. Units are the existing tension scale.
	var limits := ratings(rod._cast_rig, float(rod._cast_loadout.line_strength))
	var part := weakest(limits)
	rod.state['weakest'] = part
	rod.state['break_limit'] = limits[part]
	if lake.needs_lesson():
		return
	var tier := Size.of(rod.index, rod.hooked_cm)
	var rare: bool = rod.catalog[rod.index].get('rarity', '') == 'rare'
	rod.tech.pressure = mini(3, maxi(0, tier - Size.ADULT) + int(rare))
	# A rare trophy over a metre has an extra endurance pool. Work, not a clock,
	# depletes it. Normal catches and the teaching fight keep their usual pace.
	if rare and tier == Size.TROPHY and rod.hooked_cm >= 100.0:
		rod.tech.endurance = clampf(rod.hooked_cm * 1.9, 190.0, 505.0)
		rod.tech.remaining = rod.tech.endurance
		rod.state['long_fight'] = true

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
