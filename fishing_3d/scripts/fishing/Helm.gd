extends RefCounted
## The helm of the open-sea charter boat: throttle, rudder, the way she
## carries between the two, the rudder that answers late, the turn she makes,
## and how her bow lifts and she leans. Rules only, worked out by dt; nothing
## here knows a node or the sea around her. The boat turns at the origin and
## the sea shifts past her (OpenSea.gd), so pos is where she lies in the sea's
## own coordinates, from her berth at (0, 0).

## One knot in metres a second.
const KNOT := 1852.0 / 3600.0
const AHEAD_KN := 14.0
const ASTERN_KN := 4.5
const AHEAD := AHEAD_KN * KNOT
const ASTERN := ASTERN_KN * KNOT
## Lever travel under W/S (share a second): stop to full ahead in 1.1 s.
const LEVER_SPEED := .9
## Her way: metres a second gained a second opening up, and lost easing down
## when the lever is brought back (she carries between the two).
const GAIN := .7
const EASE := 1.2
## Rudder: share of full a second coming over under A/D, and centring again
## on its own; the turn builds at TURN_ACCEL (rad/s per s) and lets go at
## TURN_RELAX.
const RUDDER_SPEED := .9
const RUDDER_CENTER := .55
const TURN_ACCEL := .45
const TURN_RELAX := .8
## Full rudder turns her on a circle this many metres across at any way on,
## up to TURN_MAX rad/s.
const TURN_RADIUS := 26.0
const TURN_MAX := .30
## Bow lift (m) and heel into a turn (rad): small, and slow to follow.
const LIFT_MAX := .16
const HEEL_MAX := .055
const LIFT_SPEED := .22
const HEEL_SPEED := .40
## Engine revs (0..1) follow the lever this much a second.
const REV_SPEED := 1.4
## She stops this far short of what stands in the sea (m of open water
## between hulls), brakes over SLOW_M before it, and is held within the sea:
## from EDGE_SLOW metres inside the edge her way out is cut smoothly to
## nothing, so she can turn or back away but never drive past it.
const STOP_M := 1.0
## The lever left when a trolling rod is taken up: a slow way (Troll, OpenSea.helm_calm).
const LOW_LEVER := .12
const SLOW_M := 45.0
const BOAT_R := 8.0
const EDGE_SLOW := 80.0

## Throttle lever: -1 full astern .. 0 stop .. 1 full ahead.
var throttle := 0.0
## Where the rudder stands (-1 port .. 1 starboard) and the helm's command.
var rudder := 0.0
var steer := 0.0
## Way through the water (m/s): + ahead, - astern.
var speed := 0.0
## Yaw rate now (rad/s), and heading (rad; 0 has the bow toward -z).
var turn_rate := 0.0
var yaw := 0.0
## Where she lies in the sea's own coordinates (x, z).
var pos := Vector2.ZERO
## Bow lift in metres, heel in radians, engine revs 0..1.
var bow_lift := 0.0
var heel := 0.0
var rev := 0.0


func speed_knots() -> float:
	return speed / KNOT


func forward() -> Vector2:
	return Vector2(-sin(yaw), -cos(yaw))


func velocity() -> Vector2:
	return forward() * speed


## One step of dt. throttle_in: +1 W (push the lever ahead), -1 S (astern),
## 0 lets it stand. steer_in: +1 D (starboard), -1 A (port), 0 centres the
## helm. obstacles: [centre: Vector2 in the sea's own coordinates, radius:
## float]; edge: radius of the sea round the berth (0 for none).
func step(dt: float, throttle_in := 0.0, steer_in := 0.0, obstacles: Array = [], edge := 0.0) -> void:
	if dt <= 0.0:
		return
	# The lever is pushed by W/S and stays where it is let go.
	if throttle_in != 0.0:
		throttle = clampf(throttle + signf(throttle_in) * LEVER_SPEED * dt, -1.0, 1.0)
	# The rudder comes over late, and centres later still.
	steer = clampf(steer_in, -1.0, 1.0)
	rudder = move_toward(rudder, steer, dt * (RUDDER_SPEED if steer != 0.0 else RUDDER_CENTER))
	# Way follows the propeller with her own inertia.
	var want := throttle * (AHEAD if throttle >= 0.0 else ASTERN)
	var rate := GAIN if absf(want) > absf(speed) and (speed == 0.0 or signf(want) == signf(speed)) else EASE
	speed = move_toward(speed, want, rate * dt)
	# What the sea's edge and what stands in it leave her: way toward it is
	# held down to a limit that falls to nothing at STOP_M short of it.
	var fwd := forward()
	var limit := AHEAD
	if edge > 0.0 and speed != 0.0 and pos.length() > .001:
		if fwd.dot(pos.normalized()) * signf(speed) > 0.0:
			limit = minf(limit, maxf(0.0, edge - pos.length()) / EDGE_SLOW * AHEAD)
	if speed != 0.0:
		var going := fwd * signf(speed)
		for item in obstacles:
			var to: Vector2 = item[0] - pos
			var far := to.length()
			if far < .001 or going.dot(to / far) <= 0.0:
				continue
			var clear := far - (float(item[1]) + BOAT_R + STOP_M)
			limit = minf(limit, maxf(0.0, clear) / SLOW_M * AHEAD)
	if absf(speed) > limit:
		speed = move_toward(speed, signf(speed) * limit, dt * EASE * 2.0)
		if absf(speed) > limit:
			speed = signf(speed) * limit
	# She goes her way; the sea shifts past her.
	pos += fwd * speed * dt
	if edge > 0.0 and pos.length() > edge:
		var out := pos.normalized()
		pos = out * edge
		if fwd.dot(out) * speed > 0.0:
			speed = 0.0
	if speed != 0.0:
		for item in obstacles:
			var to: Vector2 = pos - item[0]
			var far := to.length()
			var stop := float(item[1]) + BOAT_R + STOP_M
			if far < stop and far > .0001:
				pos = item[0] + to / far * stop
				if fwd.dot(to / far) * speed < 0.0:
					speed = 0.0
	# The turn: her rudder bites as she has way, astern the other way.
	var want_rate := clampf(-rudder * speed / TURN_RADIUS, -TURN_MAX, TURN_MAX)
	var closing := absf(want_rate) < absf(turn_rate) or signf(want_rate) != signf(turn_rate)
	turn_rate = move_toward(turn_rate, want_rate, dt * (TURN_RELAX if closing else TURN_ACCEL))
	yaw = wrapf(yaw + turn_rate * dt, -PI, PI)
	# Bow lift and heel, small and slow; revs follow the lever.
	var share := clampf(absf(speed) / AHEAD, 0.0, 1.0)
	bow_lift = move_toward(bow_lift, LIFT_MAX * share * share if speed >= 0.0 else 0.0, dt * LIFT_SPEED)
	heel = move_toward(heel, -HEEL_MAX * rudder * share, dt * HEEL_SPEED)
	rev = move_toward(rev, clampf(absf(throttle) * .85 + share * .15, 0.0, 1.0), dt * REV_SPEED)
