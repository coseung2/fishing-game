extends RefCounted
## What there is to look forward to: the next piece of tackle and how much is
## still wanting, and one request that is open. Told only while the game rests
## (Chrome), never over the water.

const Purse := preload("res://scripts/shop/Purse.gd")
const Requests := preload("res://scripts/records/Requests.gd")
const ROUTE := [[&"line", 2], [&"rod", 2], [&"hook", 7], [&"line", 3], [&"reel", 2], [&"hook", 9], [&"line", 4],
	[&"rod", 3], [&"hook", 12], [&"line", 5], [&"reel", 3], [&"rod", 4], [&"hook", 16]]


## The next purchase as the shop names it: a hook's size, "gear:<kind>:<grade>",
## or null when all is owned.
static func gear(purse: Purse) -> Variant:
	for step: Array in ROUTE:
		var kind: StringName = step[0]
		var grade: int = step[1]
		if kind == &"hook":
			if not purse.hooks.any(func(h: int) -> bool: return h >= grade): return grade
		elif not range(grade, Purse.GEAR_PRICES[kind].size() + 1).any(func(tier: int) -> bool: return purse.has_gear(kind, tier)):
			return "gear:%s:%d" % [kind, grade]
	return null


## [name, price] of what gear() names.
static func offer(id: Variant) -> Array:
	if id is int: return ["%d호 바늘" % id, int(Purse.HOOK_PRICES[id])]
	var part: PackedStringArray = str(id).split(":")
	var kind := StringName(part[1])
	var at := int(part[2]) - 1
	return [str(Purse.GEAR_NAMES[kind][at]), int(Purse.GEAR_PRICES[kind][at])]


## "3호 원줄까지 2,800원 남았어요", or that it can be bought. in_net: what the keepnet
## would bring today.
static func gear_words(purse: Purse, in_net: int) -> String:
	if purse == null or not purse.gear_enabled or purse.locked: return ""
	var id: Variant = gear(purse)
	if id == null: return ""
	var one := offer(id)
	var short := int(one[1]) - purse.points
	if short <= 0: return "%s, 이제 살 수 있어요" % one[0]
	if short <= in_net: return "%s, 어망을 팔면 살 수 있어요" % one[0]
	return "%s까지 %s 남았어요" % [one[0], Purse.won(short - in_net)]


## The first open request that can be done at this place, else the first open one.
static func request(book, catalog: Array, place: String) -> Dictionary:
	var any := {}
	for one: Dictionary in Requests.LIST:
		if Requests.done(book, catalog, one): continue
		if str(one.get("place", place)) == place: return one
		if any.is_empty(): any = one
	return any


static func request_words(book, catalog: Array, place: String) -> String:
	if book == null: return ""
	var one := request(book, catalog, place)
	if one.is_empty(): return ""
	return "%s, 보상 %s" % [Requests.title(catalog, one).replace("중위도 ", ""), Purse.won(int(Purse.REQUESTS.get(one.id, 0)))]
