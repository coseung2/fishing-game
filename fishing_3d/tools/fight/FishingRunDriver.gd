extends SceneTree
## Shared headless diagnostic controls for FirstTenMinutes and SurpriseHour.
## No game tuning, save injection, or direct landing. Special cases live in the callers.
const LAKE := preload("res://Lake.tscn")
const Purse := preload("res://scripts/shop/Purse.gd")
const DT := 1.0 / 60.0
var limit_ticks := 36000
var charge_ticks := 52
var g
var f
var ticks := 0
var keys: Array[Key] = []
var first_cast := -1
var first_splash := -1
var casts := 0
var failures := {}
var appearance_dice := RandomNumberGenerator.new()

func move_keys(want: Array[Key]) -> void:
	for code: Key in [KEY_W, KEY_A, KEY_S, KEY_D]:
		if (code in keys) == (code in want): continue
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = code in want
		Input.parse_input_event(event)
	Input.flush_buffered_events()
	keys = want

## Use the normal Walker controller for movement. Stationary time uses real
## Angling.tick, ground, clock and weather; no extra presentation frames.
func walking(goal: Vector3, radius: float, max_ticks: int, planted := false) -> bool:
	var steps := 0
	move_keys([])
	for j in 2:
		if ticks>=limit_ticks: break
		await physics_frame
		g.p.step(DT,not planted,g.p.global_position if planted else null,planted)
		if planted: step()
		else: step_clock()
	while ticks < limit_ticks and steps < max_ticks:
		var delta: Vector3 = (goal - g.p.position) * Vector3(1,0,1)
		if delta.length() <= radius: break
		# A deterministic mouse turn faces the next visible waypoint; then W
		# uses Walker's normal collision/speed, not a teleport.
		g.p.rotation.y=atan2(-delta.x,-delta.z)
		var want: Array[Key] = [KEY_W]
		move_keys(want)
		await physics_frame
		g.p.step(DT, not planted, g.p.global_position if planted else null, planted)
		if planted: step()
		else: step_clock()
		steps += 1
		if planted and f.phase!="land": break
	move_keys([])
	# Settle acceleration at a real supported foot, no position assignment.
	for j in 12:
		if ticks >= limit_ticks: break
		await physics_frame
		g.p.step(DT, not planted, g.p.global_position if planted else null, planted)
		if planted: step()
		else: step_clock()
	return Vector2(goal.x-g.p.position.x,goal.z-g.p.position.z).length() <= radius + .35 and g.p.is_on_floor()

func step_clock():
	ticks += 1
	g._tick_conditions(DT)

func step():
	f.ground.tick(DT)
	f.tick(DT, g.p, g.gear.tip.global_position, g.w)
	if f.phase=="fight" and not f.native_fight(): g.gear.update_gear(f,DT)
	step_clock()

func delay(n: int, play := true):
	for j in n:
		if ticks >= limit_ticks: break
		if play:
			f.ground.tick(DT)
			step_clock()
		else: ticks += 1

func count_failure(reason: String):
	failures[reason] = int(failures.get(reason,0))+1

func cast_one() -> bool:
	if not f.equipment.broken(f.hand_slot()).is_empty():
		# Existing free service action, not a stat override. Count menu time.
		f.equipment.renew(f.hand_slot())
		delay(180, false)
	if not f.bail_open: f.toggle_bail()
	f.click(true,g.p,g.w)
	for j in charge_ticks:
		if ticks >= limit_ticks: return false
		step()
	f.click(false,g.p,g.w)
	if f.phase != "flight":
		count_failure("cast_refused")
		return false
	casts += 1
	if first_cast<0: first_cast=ticks
	while f.phase=="flight" and ticks<limit_ticks: step()
	if f.phase=="wait":
		if first_splash<0: first_splash=ticks
		if f.bail_open: f.toggle_bail()
	return f.phase=="wait"

func fight(cap_ticks := 0) -> void:
	var turn := 0
	var until:=mini(limit_ticks,ticks+cap_ticks) if cap_ticks>0 else limit_ticks
	while f.phase=="fight" and ticks<until:
		var ratio: float = float(f.state.get("tension",0.0))/maxf(f.line_limit(),1.0)
		if f.native_fight(): ratio=f.tug.ratio
		# Fixed visible-load controller: keep winding at moderate load,
		# release under high load, resume once relaxed. Lift briefly.
		if ratio>.85 and f.held: f.click(false,g.p,g.w)
		elif ratio<.65 and not f.held: f.click(true,g.p,g.w)
		f.pull(turn%240<30 and ratio<.80,g.p,g.w)
		step()
		turn+=1
		if turn%600==0: await process_frame
	f.click(false,g.p,g.w)
	f.pull(false,g.p,g.w)
	if f.phase=="idle": count_failure("fight_"+str(f.state.get("result","lost")))
	# Natural bank stage: no forced reachable flags, fish position or net.
	while f.phase=="land" and ticks<until:
		if not f.in_reach:
			var target: Vector3 = f.bank_at
			await walking(target,1.2,30,true)
			if ticks>=limit_ticks or f.phase!="land": break
		var within: bool = f._within_hand(f.needs_net())
		var winding: bool = not within and f.in_reach and f.net_in<0.0
		if winding!=f.held: f.click(winding,g.p,g.w)
		var lift: bool = within and not f.needs_net()
		f.pull(lift,g.p,g.w)
		if within and f.needs_net() and not f.kicking:
			f.use_net()
		step()
		if ticks%300==0: await process_frame
	f.click(false,g.p,g.w)
	f.pull(false,g.p,g.w)
	if cap_ticks>0 and ticks<limit_ticks and ticks>=until and f.phase in ["fight","land"] and f.can_cut_line():
		delay(48)
		if ticks<limit_ticks and f.cut_line(): count_failure("policy_line_cut")
