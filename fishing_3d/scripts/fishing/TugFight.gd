extends RefCounted
## A continuous tug of war with a hooked fish (opt-in experiment, see
## Angling.tug_mode). Pure and deterministic: the same seed and the same
## inputs give the same fight. Nothing here rewards timing; the load on the
## line follows from where the fish is, how hard it swims, how much line is
## out, the rod and the drag, every physics step.
##
## Loads are in kilograms force (kgf), lengths in metres. tools/fight/
## tug_model.py is the reference this file follows line by line.

const DRAG_STEPS := 20
const DRAG_MIN := 0.1
const DRAG_PER_STEP := 0.3
const DRAG_DEFAULT := 6
const REEL_SPEED := 0.9
const LIFT_REACH := 2.2
const SPOOL := 100.0
const SLACK_LIMIT := 4.0
const SLACK_TAUT := 0.02
const LAND_REACH := 2.8
const LAND_STAMINA := 0.22
## Metres the pull moves sideways when the rod points a full step aside.
const ROD_SWEEP := 3.0
const MODES := ["run", "turn", "rest", "dive"]

var weight := 0.0
var pattern := ""
var line_limit := 0.0
var hook_limit := 0.0
var force := 0.0
var top_speed := 0.0
var water := 0.0
var endurance := 0.0
var depth_max := 3.0
var drag_step := DRAG_DEFAULT
var heat := 0.0
var rod := 0.3
## Accepted foot position (right, forward), in fixed cast-space metres.
var stance := Vector2.ZERO
var side := 0.0
var fx := 0.0
var fy := 0.0
var fz := 0.0
var heading := 0.0
var aim := 0.0
var stamina := 1.0
var mode := "run"
var mode_left := 0.0
var line := 0.0
var tension := 0.0
var line_wear := 0.0
var hook_wear := 0.0
var slack_time := 0.0
var slip := 0.0
var reel_rate := 0.0
## "" while the fish is on, then landed, line_break, hook_pulled,
## slack_off or spool_out.
var result := ""
var time := 0.0
var peak := 0.0
var _s := 1


func setup(seed_value: int, weight_kg: float, speed: float, difficulty: float, kind: String,
		line_strength: float, cast_m: float, water_depth: float = 3.0, drag: int = DRAG_DEFAULT) -> void:
	_s = (((seed_value & 0x7FFFFFFF) * 2654435761) + 1) & 0xFFFFFFFF
	if _s == 0:
		_s = 1
	var w := maxf(0.02, weight_kg)
	weight = w
	pattern = kind
	line_limit = line_strength * 0.03
	hook_limit = minf(5.0, 1.3 + 0.9 * w)
	force = 0.15 + 1.1 * pow(w, 0.85) * (0.8 + 0.4 * speed)
	top_speed = 0.9 + 0.9 * speed + 0.5 * pow(w, 0.3)
	water = force / top_speed
	endurance = 1.5 * (0.7 + difficulty / 60.0) * pow(w, 0.39)
	depth_max = clampf(water_depth, 0.6, 12.0)
	drag_step = drag
	heat = 0.0
	rod = 0.3
	stance = Vector2.ZERO
	side = 0.0
	fx = 0.0
	fy = maxf(4.0, cast_m)
	fz = minf(0.8, depth_max)
	heading = _range(-0.6, 0.6)
	aim = heading
	stamina = 1.0
	mode = "run"
	mode_left = _range(2.5, 4.5)
	line = _path() - 0.15
	tension = 0.0
	line_wear = 0.0
	hook_wear = 0.0
	slack_time = 0.0
	slip = 0.0
	reel_rate = 0.0
	result = ""
	time = 0.0
	peak = 0.0


## xorshift32, the same numbers as tug_model.py's Rng.
func _rand() -> float:
	var s := _s
	s ^= (s << 13) & 0xFFFFFFFF
	s ^= s >> 17
	s ^= (s << 5) & 0xFFFFFFFF
	_s = s & 0xFFFFFFFF
	return float(_s) / 4294967296.0


func _range(a: float, b: float) -> float:
	return a + (b - a) * _rand()


static func _wrap(a: float) -> float:
	return fposmod(a + PI, TAU) - PI


func drag() -> float:
	return DRAG_MIN + DRAG_PER_STEP * drag_step


## A hot drag grabs: it holds more than it is set to.
func drag_now() -> float:
	return drag() * (1.0 + 0.6 * smoothstep(0.55, 1.0, heat))


## The load the weakest link of the tackle can take.
func limit() -> float:
	return minf(line_limit, hook_limit)


func weakest() -> String:
	return "line" if line_limit <= hook_limit else "hook"


func overload() -> float:
	return maxf(line_wear, hook_wear)


func _tip_height() -> float:
	return 1.2 + 1.5 * rod


func _distance() -> float:
	var dx := fx - side
	var dy := fy - stance.y
	var dz := fz + _tip_height()
	return sqrt(dx * dx + dy * dy + dz * dz)


func _path() -> float:
	return _distance() + LIFT_REACH * rod


func _stiffness() -> float:
	var of_line := line_limit / (0.25 * maxf(line, 1.0))
	var of_rod := line_limit / (0.3 + 1.1 * rod)
	return 1.0 / (1.0 / of_line + 1.0 / of_rod)


## Landing is measured from the angler, not the virtually swept rod.
func reach() -> float:
	var dx := fx - stance.x
	var dy := fy - stance.y
	return sqrt(dx * dx + dy * dy)


func _next_mode() -> void:
	var a := _rand()
	var b := _rand()
	var c := _rand()
	var s := stamina
	var weights := [0.05 + 0.5 * s, 0.3, 0.15 + 0.7 * (1.0 - s), 0.2 * s]
	if pattern == "dash":
		weights[0] *= 1.6
	elif pattern == "dive":
		weights[3] *= 2.5
	elif pattern == "erratic" or pattern == "pattern_shift":
		weights[1] *= 1.7
	if reach() < 8.0 and s > 0.35:
		weights[0] *= 2.5
	var current := MODES.find(mode)
	if current >= 0:
		weights[current] *= 0.35
	var total := 0.0
	for weight_of in weights:
		total += float(weight_of)
	var pick := a * total
	var chosen: String = MODES[MODES.size() - 1]
	for i in MODES.size():
		pick -= float(weights[i])
		if pick <= 0.0:
			chosen = MODES[i]
			break
	mode = chosen
	var quick := 0.6 if pattern == "erratic" or pattern == "pattern_shift" else 1.0
	if mode == "run":
		mode_left = (3.0 + 6.0 * b) * (0.5 + s) * quick
		aim = atan2(fx - stance.x, fy - stance.y) + (c - 0.5) * 1.8
	elif mode == "turn":
		mode_left = (1.5 + 2.5 * b) * quick
		aim = heading + (1.0 if c > 0.5 else -1.0) * (1.2 + 1.2 * b)
	elif mode == "rest":
		mode_left = 1.5 + 3.5 * b
		aim = heading
	else:
		mode_left = (2.0 + 3.0 * b) * quick
		aim = atan2(fx - stance.x, fy - stance.y) + (c - 0.5) * 1.2


func _effort() -> float:
	var share := 1.0
	match mode:
		"turn": share = 0.7
		"rest": share = 0.12
		"dive": share = 0.85
	return share * (0.25 + 0.75 * stamina)


## One physics step. reel: left button held. lift: right button held.
## drag_delta: wheel notches. sweep: rod steering relative to the feet.
## feet: actual collision-resolved walk displacement (right, forward).
## free_spool: the bail is open, so the spool gives line at almost no load.
func step(dt: float, reel: bool, lift: bool, drag_delta: int, sweep: float, free_spool: bool = false,
		feet: Vector2 = Vector2.ZERO, wind_scale := 1.0) -> void:
	if not result.is_empty():
		return
	time += dt
	drag_step = clampi(drag_step + drag_delta, 0, DRAG_STEPS)
	side = feet.x + move_toward(side - stance.x, clampf(sweep, -6.0, 6.0), 6.0 * dt)
	stance = feet
	var goal := 1.0 if lift else (0.55 if reel else 0.12)
	rod = move_toward(rod, goal, (1.6 if goal > rod else 2.2) * dt)

	mode_left -= dt
	if mode_left <= 0.0:
		_next_mode()

	# The pull of the line at the fish, from the fish toward the rod tip.
	var dist := maxf(_distance(), 0.05)
	var ux := (side - fx) / dist
	var uy := (stance.y - fy) / dist
	var uz := -(fz + _tip_height()) / dist
	# Heading: the fish steers toward its aim; a tight line turns its head
	# toward the rod, more so when it pulls from the side.
	var hx := sin(heading)
	var hy := cos(heading)
	var steer := _wrap(aim - heading) * (0.8 + 1.2 * stamina)
	var flat := maxf(sqrt(ux * ux + uy * uy), 0.001)
	var side_pull := (hx * uy - hy * ux) / flat
	var turn := -0.9 * clampf(tension / force, 0.0, 2.0) * side_pull
	heading = _wrap(heading + (steer + turn) * dt)
	if mode != "rest":
		aim = _wrap(aim + turn * dt * 0.6)

	var effort := _effort()
	var thrust := force * effort
	hx = sin(heading)
	hy = cos(heading)
	var down := 0.6 if mode == "dive" else (0.0 if fz > 0.6 else -0.25)
	var vx := (thrust * hx + tension * ux) / water
	var vy := (thrust * hy + tension * uy) / water
	var vz := (thrust * down + tension * uz) / water
	fx += vx * dt
	fy = maxf(0.5, fy + vy * dt)
	fz = clampf(fz + vz * dt, 0.0, depth_max)

	# The line: stretch over line and rod, the drag gives, the reel winds.
	var k := _stiffness()
	var path := _path()
	var held := 0.02 if free_spool else drag_now()
	var pull := k * maxf(0.0, path - line)
	slip = 0.0
	if pull > held:
		slip = (pull - held) / (k * 0.06)
		line += slip * dt
	pull = k * maxf(0.0, path - line)
	reel_rate = 0.0
	if reel and not free_spool:
		reel_rate = REEL_SPEED * wind_scale * clampf((held - pull) / (0.3 * held + 0.05), 0.0, 1.0)
		line = maxf(0.5, line - reel_rate * dt)
	tension = k * maxf(0.0, path - line)
	peak = maxf(peak, tension)
	heat = maxf(0.0, heat + (slip * held * 0.05 - heat * 0.18) * dt)

	# The fish tires against the line and gets its breath back when it rests.
	var strain := clampf(tension / force, 0.0, 1.6)
	var drain := 0.003 + 0.010 * effort + 0.030 * strain * (0.35 + 0.65 * effort)
	var rest := 0.0
	if tension < 0.15 * force:
		rest = 0.025 * (1.0 - tension / (0.15 * force)) * (1.0 if mode == "rest" else 0.4)
	stamina = clampf(stamina + (rest - drain / endurance) * dt, 0.0, 1.0)

	# Each link wears while it is held near or over what it can take.
	line_wear = _wear(line_wear, tension / line_limit, dt)
	hook_wear = _wear(hook_wear, tension / hook_limit, dt)
	if tension < SLACK_TAUT:
		slack_time += dt * (1.0 + 0.5 * clampf(line - path, 0.0, 4.0))
	else:
		slack_time = maxf(0.0, slack_time - 2.0 * dt)

	if line_wear >= 1.0 or tension >= 1.3 * line_limit:
		result = "line_break" if line_limit <= hook_limit or line_wear >= hook_wear else "hook_pulled"
	elif hook_wear >= 1.0 or tension >= 1.3 * hook_limit:
		result = "hook_pulled"
	elif line >= SPOOL:
		result = "spool_out"
	elif slack_time >= SLACK_LIMIT:
		result = "slack_off"
	elif reach() <= LAND_REACH and stamina <= LAND_STAMINA:
		result = "landed"


static func _wear(wear: float, share: float, dt: float) -> float:
	if share > 0.9:
		return wear + (share - 0.9) / 0.1 * dt
	return maxf(0.0, wear - 0.25 * dt)
