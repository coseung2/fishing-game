class_name InterestAreaVisualState
extends RefCounted
##
# Phase 7: Interest Area 시각 상태 관리
#
# 서버 snapshot의 _hotspots + _interest를 합성해 per-zone visual state 보유
# - appearing(0.3s fade in) → active → fading(0.6s fade out) → dead
# - tier(0/1/2/3) 기반 색 (gray/green/yellow/red) — player_count 0/1~2/3~5/6+
# - tier 변경 시 pulse(0.3s) 시각 신호
# - 마지막 snapshot이 STALE_TIMEOUT_MS 이상 없으면 전부 fading으로 전환
##

const APPEAR_FADE_TIME := 0.3
const FADE_OUT_TIME := 0.6
const PULSE_TIME := 0.3
const STALE_TIMEOUT_MS := 5000
const SOUND_COOLDOWN := 0.35

const COLOR_TIER_0 := Color(0.60, 0.60, 0.62)  # gray, count=0
const COLOR_TIER_1 := Color(0.36, 0.84, 0.42)  # green, count=1~2
const COLOR_TIER_2 := Color(0.94, 0.78, 0.23)  # yellow, count=3~5
const COLOR_TIER_3 := Color(0.93, 0.35, 0.29)  # red, count=6+

signal interest_sound_cue(type: String, hid: int)  # Phase 7.5: tier 변화 사운드

# hid -> {
#   pos, radius, active, remaining, count, mult, zone_id,
#   spawn_time, state, fade_start_time, alpha, current_tier, tier_change_time
# }
var _zones: Dictionary = {}
var _last_snapshot_ms: int = 0
var _last_sound_at: Dictionary = {}  # "hid:type" -> last emit time (Phase 7.5 cooldown)


# hotspots: Dict[hid_str -> {p, a, r, m, ra, z}]  (서버 _hotspots packed)
# interest: Dict[hid_str -> {c, m}]  (서버 _interest packed)
func apply_snapshot(hotspots: Dictionary, interest: Dictionary) -> void:
	_last_snapshot_ms = Time.get_ticks_msec()
	var now := _last_snapshot_ms / 1000.0
	var seen := {}
	for hid_str in hotspots.keys():
		var h: Dictionary = hotspots[hid_str]
		var hid := int(hid_str)
		var pos_arr: Array = h.get("p", [0, 0])
		if pos_arr.size() < 2:
			continue
		var pos := Vector2(float(pos_arr[0]), float(pos_arr[1]))
		var radius := float(h.get("ra", 0.0))
		var active: bool = bool(h.get("a", false))
		var remaining := float(h.get("r", 0.0))
		var inter: Dictionary = interest.get(hid_str, {})
		var count := int(inter.get("c", 0))
		var mult := float(inter.get("m", 1.0))
		var zone_id := String(h.get("z", ""))
		seen[hid] = true
		if _zones.has(hid):
			var z: Dictionary = _zones[hid]
			var old_tier := int(z.get("current_tier", -1))
			z["pos"] = pos
			z["radius"] = radius
			z["active"] = active
			z["remaining"] = remaining
			z["count"] = count
			z["mult"] = mult
			z["zone_id"] = zone_id
			z["spawn_time"] = now
			if not active:
				if z["state"] != "fading":
					z["state"] = "fading"
					z["fade_start_time"] = now
			else:
				if z["state"] == "fading":
					z["state"] = "appearing"
					z["fade_start_time"] = now
				var new_tier := _tier_for_count(count)
				if new_tier != int(z.get("current_tier", -1)):
					z["current_tier"] = new_tier
					z["tier_change_time"] = now
					# Phase 7.5: 사운드 큐 emit
					_emit_sound_cue(new_tier, old_tier, hid, now)
		else:
			_zones[hid] = {
				"pos": pos,
				"radius": radius,
				"active": active,
				"remaining": remaining,
				"count": count,
				"mult": mult,
				"zone_id": zone_id,
				"spawn_time": now,
				"state": "appearing" if active else "fading",
				"fade_start_time": now,
				"alpha": 0.0 if active else 1.0,
				"current_tier": _tier_for_count(count),
				"tier_change_time": now,
			}
	# 사라진 zone: fading 시작 + gone sound
	for hid in _zones.keys():
		if not seen.has(hid):
			var z: Dictionary = _zones[hid]
			if z["state"] != "fading":
				z["state"] = "fading"
				z["fade_start_time"] = now
				# Phase 7.5: zone 제거 → gone 사운드.
				# 이미 count 1→0으로 gone이 난 tier 0 zone은 제거 시 중복 재생하지 않음.
				if int(z.get("current_tier", 0)) > 0:
					_emit_gone_sound_cue(hid, now)


func update(delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var stale := _last_snapshot_ms > 0 and (Time.get_ticks_msec() - _last_snapshot_ms) > STALE_TIMEOUT_MS
	for hid in _zones.keys():
		var z: Dictionary = _zones[hid]
		var state: String = z["state"]
		var fade_start: float = float(z.get("fade_start_time", now))
		var elapsed := now - fade_start
		match state:
			"appearing":
				z["alpha"] = clampf(elapsed / APPEAR_FADE_TIME, 0.0, 1.0)
				if z["alpha"] >= 1.0:
					z["state"] = "active"
			"fading":
				z["alpha"] = clampf(1.0 - elapsed / FADE_OUT_TIME, 0.0, 1.0)
				if z["alpha"] <= 0.0:
					z["state"] = "dead"
			"active":
				z["alpha"] = 1.0
		if stale and state != "fading" and state != "dead":
			z["state"] = "fading"
			z["fade_start_time"] = now
	# dead zone 정리
	var to_remove := []
	for hid in _zones.keys():
		if _zones[hid].get("state", "") == "dead":
			to_remove.append(hid)
	for hid in to_remove:
		_zones.erase(hid)
		_last_sound_at.erase(hid)
		_last_sound_at.erase(hid + "_gone")
		_erase_sound_cooldowns(hid)


# 그릴 아이템 반환 (Main.gd가 카메라 컬링 + draw_arc/draw_circle 호출)
func get_draw_items() -> Array:
	var now := Time.get_ticks_msec() / 1000.0
	var result := []
	for hid in _zones.keys():
		var z: Dictionary = _zones[hid]
		if float(z.get("alpha", 0.0)) <= 0.0:
			continue
		if float(z.get("radius", 0.0)) <= 0.0:
			continue
		if not bool(z.get("active", false)) and String(z.get("state", "")) != "fading":
			continue
		var pulse := 0.0
		var tct: float = float(z.get("tier_change_time", now))
		var pe := now - tct
		if pe >= 0.0 and pe <= PULSE_TIME:
			pulse = 1.0 - (pe / PULSE_TIME)
		result.append({
			"hid": hid,
			"pos": z["pos"],
			"radius": z["radius"],
			"alpha": float(z["alpha"]),
			"tier": int(z.get("current_tier", 0)),
			"zone_id": String(z.get("zone_id", "")),
			"remaining": float(z.get("remaining", 0.0)),
			"pulse": pulse,
		})
	return result


func zone_count() -> int:
	return _zones.size()


func has_zone(hid: int) -> bool:
	return _zones.has(hid)


# Phase 7.5: tier 변화 → 사운드 cue (attention/decline/gone). cooldown으로 반복 방지.
func _emit_sound_cue(new_tier: int, old_tier: int, hid: int, now: float) -> void:
	if new_tier > old_tier:
		_emit_sound_cue_type("attention", hid, now)
	elif new_tier < old_tier:
		if new_tier == 0:
			_emit_sound_cue_type("gone", hid, now)
		else:
			_emit_sound_cue_type("decline", hid, now)


func _emit_gone_sound_cue(hid: int, now: float) -> void:
	_emit_sound_cue_type("gone", hid, now)


func _emit_sound_cue_type(type: String, hid: int, now: float) -> void:
	var key := "%d:%s" % [hid, type]
	if _last_sound_at.has(key):
		var last_time: float = float(_last_sound_at[key])
		if now - last_time < SOUND_COOLDOWN:
			return
	_last_sound_at[key] = now
	interest_sound_cue.emit(type, hid)


func _erase_sound_cooldowns(hid: int) -> void:
	var prefix := "%d:" % hid
	var keys_to_remove := []
	for key in _last_sound_at.keys():
		if String(key).begins_with(prefix):
			keys_to_remove.append(key)
	for key in keys_to_remove:
		_last_sound_at.erase(key)


static func color_for_tier(tier: int) -> Color:
	match tier:
		0: return COLOR_TIER_0
		1: return COLOR_TIER_1
		2: return COLOR_TIER_2
		3: return COLOR_TIER_3
		_: return COLOR_TIER_0


static func _tier_for_count(count: int) -> int:
	if count <= 0:
		return 0
	if count <= 2:
		return 1
	if count <= 5:
		return 2
	return 3
