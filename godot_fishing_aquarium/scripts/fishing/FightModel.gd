class_name FightModel
extends RefCounted

const DEFAULT_LINE_STRENGTH := 104.0
const DEFAULT_LINE_CONTROL := 1.0
const DEFAULT_MIN_FLOAT_DEPTH := 0.5
const DEFAULT_MAX_FLOAT_DEPTH := 8.0


func update_fight_state(state: Dictionary, input: Dictionary, data: Dictionary, delta: float) -> Dictionary:
	var next := state.duplicate(true)
	var fish: Dictionary = next.get("fish", {})
	var rod_tier := int(data.get("rod_tier", 1))
	var rod_aim := float(input.get("rod_aim", next.get("rod_aim", 0.0)))
	var rod_pitch := float(input.get("rod_pitch", next.get("rod_pitch", 0.0)))
	var is_reeling := bool(input.get("reeling", false)) or float(input.get("reel_burst", 0.0)) > 0.0
	var time := float(input.get("time", Time.get_ticks_msec() * 0.001))

	next["impact"] = max(0.0, float(next.get("impact", 0.0)) - delta * 1.8)
	next["strike_window"] = max(0.0, float(next.get("strike_window", 0.0)) - delta)
	next = _update_fish_motion(next, fish, delta, time)

	if bool(input.get("strike", false)):
		next = _apply_strike(next, data, rod_tier)

	var rod_control := (1.0 + float(rod_tier) * 0.085) * float(data.get("line_control", DEFAULT_LINE_CONTROL))
	var max_tension: float = min(132.0, float(data.get("line_strength", DEFAULT_LINE_STRENGTH)) + float(rod_tier) * 2.2)
	var fish_pull := _fish_pattern_pull(fish, time) * 0.16
	var fish_side := float(next.get("fish_side", 0.0))
	var direction_match: float = 1.0 - clampf(abs(rod_aim - fish_side), 0.0, 1.5) / 1.5
	var depth_match := _rod_depth_match(next, rod_pitch)
	var burst_pressure := 1.0 if float(next.get("burst_timer", 0.0)) > 0.0 else 0.0
	var reel_tension := (18.0 + float(fish.get("difficulty", 24.0)) * 0.07) if is_reeling else 0.0
	var line_relax := 0.0 if is_reeling else 5.2
	var mismatch_tension := ((1.0 - direction_match) + (1.0 - depth_match) * 0.65) * (12.0 + float(fish.get("difficulty", 24.0)) * 0.18) * burst_pressure
	var dive_tension := max(0.0, float(next.get("fish_depth", 0.5)) - float(next.get("bait_depth", 0.5))) * 1.1
	var relief := max(0.0, float(next.get("tension", 42.0)) - 72.0) * 0.18 * rod_control * (0.62 + direction_match * 0.36 + depth_match * 0.22)

	next["tension"] = clampf(float(next.get("tension", 42.0)) + (fish_pull + reel_tension + mismatch_tension + dive_tension - line_relax - relief) * delta, 0.0, 125.0)
	var tension := float(next["tension"])
	var reel_gain := 0.45 + direction_match * 0.58 + depth_match * 0.32

	if tension > 92.0:
		next["stamina"] = clampf(float(next.get("stamina", 100.0)) - (9.0 + float(rod_tier) * 0.35) * delta, 0.0, 100.0)
		next["distance"] = float(next.get("distance", 120.0)) - ((12.0 * reel_gain) if is_reeling else 2.0) * delta
	elif tension > 45.0:
		next["stamina"] = clampf(float(next.get("stamina", 100.0)) - (5.0 + float(rod_tier) * 0.25) * delta, 0.0, 100.0)
		next["distance"] = float(next.get("distance", 120.0)) - ((7.0 * reel_gain) if is_reeling else 0.5) * delta
	elif is_reeling:
		next["distance"] = float(next.get("distance", 120.0)) - 3.8 * reel_gain * delta
	else:
		next["distance"] = float(next.get("distance", 120.0)) + float(fish.get("speed", 1.0)) * 1.2 * delta

	if burst_pressure > 0.0 and direction_match < 0.45:
		next["distance"] = float(next.get("distance", 120.0)) + (8.0 + float(fish.get("speed", 1.0)) * 4.0) * delta

	next = _update_bait_depth(next, fish, data, delta, is_reeling)
	if is_reeling:
		next["fish_depth"] = move_toward(float(next.get("fish_depth", 0.5)), 0.35, delta * (0.22 + max(0.0, rod_pitch) * 0.45 + depth_match * 0.3))

	next["distance"] = clampf(float(next.get("distance", 120.0)), 0.0, 260.0)
	if tension < 8.0 and not is_reeling:
		next["slack"] = float(next.get("slack", 0.0)) + delta
	else:
		next["slack"] = max(0.0, float(next.get("slack", 0.0)) - delta * 2.6)

	next["direction_match"] = direction_match
	next["depth_match"] = depth_match
	next["result"] = ""
	if tension >= max_tension:
		next["result"] = "line_break"
	elif float(next["slack"]) > 4.0:
		next["result"] = "slack_lost"
	elif float(next["distance"]) <= 0.0:
		next["result"] = "caught"
	return next


func _update_fish_motion(state: Dictionary, fish: Dictionary, delta: float, time: float) -> Dictionary:
	var side := float(state.get("fish_side", 0.0))
	var burst_timer: float = max(0.0, float(state.get("burst_timer", 0.0)) - delta)
	var cooldown: float = max(0.0, float(state.get("burst_cooldown", 0.0)) - delta)
	if cooldown <= 0.0 and burst_timer <= 0.0:
		burst_timer = randf_range(0.75, 1.2)
		cooldown = randf_range(1.3, 2.6) / max(0.1, float(fish.get("speed", 1.0)))
		state["burst_side"] = -1.0 if randf() < 0.5 else 1.0
		state["strike_window"] = 0.46
		state["burst_started"] = true
	else:
		state["burst_started"] = false

	var target_side := float(state.get("burst_side", 0.0)) if burst_timer > 0.0 else sin(time * 1.7 * float(fish.get("speed", 1.0)) + float(fish.get("difficulty", 24.0))) * 0.45
	side = move_toward(side, target_side, delta * (1.8 + float(fish.get("speed", 1.0)) * (2.1 if burst_timer > 0.0 else 0.8)))

	var bottom_depth := float(state.get("bottom_depth", 1.0))
	var target_depth := _preferred_depth_center(fish, bottom_depth)
	if burst_timer > 0.0 and String(fish.get("pattern", "steady")) == "dive":
		target_depth = min(bottom_depth, target_depth + 1.9)
	elif burst_timer > 0.0:
		target_depth = clampf(target_depth + randf_range(-0.55, 0.85), 0.25, bottom_depth)

	state["fish_depth"] = move_toward(float(state.get("fish_depth", target_depth)), target_depth, delta * (0.45 + float(fish.get("speed", 1.0)) * 0.4))
	state["fish_side"] = clampf(side, -1.0, 1.0)
	state["burst_timer"] = burst_timer
	state["burst_cooldown"] = cooldown
	return state


func _apply_strike(state: Dictionary, data: Dictionary, rod_tier: int) -> Dictionary:
	if float(state.get("strike_window", 0.0)) > 0.0:
		var hit_power := 11.0 + float(rod_tier) * 1.8 + float(data.get("hook_hold", 1.0)) * 4.0
		state["stamina"] = clampf(float(state.get("stamina", 100.0)) - hit_power, 0.0, 100.0)
		state["distance"] = max(0.0, float(state.get("distance", 120.0)) - (10.0 + float(rod_tier) * 1.2))
		state["tension"] = clampf(float(state.get("tension", 42.0)) + 7.0, 0.0, 125.0)
		state["strike_window"] = 0.0
		state["impact"] = 1.0
		state["perfect_hits"] = int(state.get("perfect_hits", 0)) + 1
		state["strike_result"] = "hit"
	else:
		state["tension"] = clampf(float(state.get("tension", 42.0)) + 9.5, 0.0, 125.0)
		state["distance"] = min(260.0, float(state.get("distance", 120.0)) + 5.0)
		state["strike_result"] = "miss"
	return state


func _update_bait_depth(state: Dictionary, fish: Dictionary, data: Dictionary, delta: float, is_reeling: bool) -> Dictionary:
	var bottom_depth := float(state.get("bottom_depth", 1.0))
	if String(data.get("bait_key", state.get("bait", ""))) == "lure":
		var target: float = 0.65 if is_reeling else min(bottom_depth, float(state.get("bait_depth", 0.5)) + 1.4)
		state["bait_depth"] = move_toward(float(state.get("bait_depth", target)), target, delta * (0.7 + float(fish.get("speed", 1.0)) * 0.35))
	else:
		state["bait_depth"] = _rig_depth(bottom_depth, data)
	return state


func _rod_depth_match(state: Dictionary, rod_pitch: float) -> float:
	var bottom_depth: float = max(0.8, float(state.get("bottom_depth", 1.0)))
	var fish_depth := float(state.get("fish_depth", 0.5))
	var desired_pitch := 1.0 - (fish_depth / bottom_depth) * 2.0
	return 1.0 - clampf(abs(rod_pitch - desired_pitch), 0.0, 2.0) / 2.0


func _rig_depth(bottom_depth: float, data: Dictionary) -> float:
	var float_depth := float(data.get("float_depth", data.get("bait_depth", DEFAULT_MIN_FLOAT_DEPTH)))
	var min_depth := float(data.get("min_float_depth", DEFAULT_MIN_FLOAT_DEPTH))
	var max_depth := float(data.get("max_float_depth", DEFAULT_MAX_FLOAT_DEPTH))
	return clampf(float_depth, min_depth, min(max_depth, bottom_depth - 0.08))


func _preferred_depth_center(fish: Dictionary, bottom_depth: float) -> float:
	return clampf((float(fish.get("depth_min", 0.3)) + float(fish.get("depth_max", bottom_depth))) * 0.5, 0.25, bottom_depth)


func _fish_pattern_pull(fish: Dictionary, time: float) -> float:
	var difficulty := float(fish.get("difficulty", 24.0))
	match String(fish.get("pattern", "steady")):
		"dash":
			return difficulty * (1.45 if sin(time * 3.4 + difficulty) > 0.62 else 0.42)
		"dive":
			return difficulty * (1.08 if sin(time * 1.8 + difficulty) > 0.15 else 0.24)
		"erratic":
			return difficulty * (0.25 + abs(sin(time * 5.2 + difficulty) * cos(time * 2.7)) * 1.25)
		_:
			return difficulty * (0.35 + max(0.0, sin(time * 2.0 + difficulty)) * 0.65)
