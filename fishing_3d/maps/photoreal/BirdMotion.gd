extends RefCounted
## One bird, in its flock node's coordinates. All destinations are world-derived
## by the caller (and transformed to this space), never chosen from a camera.
## The stream belongs to this bird; a flock cannot shift the map/catch RNG.
## Flight is in metres along timed, continuous paths, never a scale/visibility
## trick. Only decisions, not ordinary frame updates, draw random numbers.

enum State { REST, WALK, TAKEOFF, FLAP, GLIDE, HOVER, LAND, FLOAT, DEPART, AWAY, RETURN }

var pos: Vector3
var heading: float = 0.0 # -Z is forward.
var bank: float = 0.0
var pitch: float = 0.0
var flap: float = 0.0
var fold: float = 0.0
var head: float = 0.0
var preen: float = 0.0
var grounded: bool = false
var state: State = State.FLAP
## The flock staggers long trips to leave some birds in its habitat.
var allow_depart := true
## For fast low river birds, actual channel waypoints, not a circle.
var air_sites := PackedVector3Array()

# The profile is fixed on construction; no dictionaries/arrays in the hot loop.
var _rng := RandomNumberGenerator.new()
var _radius: float
var _air: float
var _speed: float = 11.0
var _glide_chance: float = .5
var _flap_power: float = .65
var _escape_radius: float = 8.0
var _walk_radius: float = .075
var _height_range: float = 3.0
var _perch_chance: float = .26
var _can_float: bool = false
var _can_hover: bool = false
var _initialized: bool = false
var _until_depart: int = 0
var _velocity := Vector3.ZERO
var _from := Vector3.ZERO
var _goal := Vector3.ZERO
var _tangent0 := Vector3.ZERO
var _tangent1 := Vector3.ZERO
var _time: float = 0.0
var _duration: float = 0.0
var _anchor := Vector3.ZERO
var _anchor_index: int = -1
var _takeoff_phase: int = 0
var _takeoff_dir := Vector3.ZERO
var _startled: bool = false
var _water_landing: bool = false
var _landing_phase: int = 0
var _departure_phase := 0
var _return_phase := 0
var _return_site := Vector3.ZERO
var _away_bearing: float = 0.0
var _away_distance: float = 0.0
var _hover_phase: int = 0
var _hover_base := Vector3.ZERO
var _rest_age: float = 0.0
var _rest_duration: float = 0.0
var _look_target: float = 0.0
var _preening: bool = false


func _init(seed: int, species: String, radius: float, initial: Vector3, air_height: float) -> void:
	_rng.seed = seed
	_radius = maxf(radius, 3.0)
	_air = air_height
	pos = initial
	heading = _rng.randf_range(-PI, PI)
	match species:
		'gull':
			_can_float = true
			_can_hover = true
			_perch_chance = .42
			_glide_chance = .62
		'kite':
			_speed = 12.0
			_glide_chance = .88
			_flap_power = .38
			_perch_chance = .16
			_escape_radius = 13.0
			_walk_radius = .025
			_height_range = 5.0
			_can_hover = true
		'vulture':
			_speed = 13.0
			_glide_chance = .92
			_flap_power = .43
			_perch_chance = .12
			_escape_radius = 15.0
			_walk_radius = .045
			_height_range = 7.0
		'swallow':
			_speed = 15.0
			_glide_chance = .20
			_flap_power = .93
			_escape_radius = 5.0
			_walk_radius = 0.0
			_height_range = .42
			_perch_chance = .1
		'egret':
			_speed = 8.5
			_glide_chance = .30
			_flap_power = .82
			_escape_radius = 14.0
			_walk_radius = .10
			_height_range = 1.7
			_perch_chance = .42
		'macaw':
			_speed = 10.0
			_glide_chance = .13
			_flap_power = .90
			_walk_radius = .045
			_height_range = 2.5
			_perch_chance = .40
		'crow':
			_speed = 10.5
			_glide_chance = .25
			_flap_power = .76
			_walk_radius = .10
			_perch_chance = .43
		'cormorant':
			_speed = 12.5
			_glide_chance = .18
			_flap_power = .88
			_escape_radius = 10.0
			_walk_radius = .04
			_perch_chance = .22
			_can_float = true
		'tern':
			_speed = 13.5
			_glide_chance = .50
			_flap_power = .80
			_escape_radius = 7.0
			_walk_radius = .055
			_perch_chance = .26
			_can_hover = true
	# The first decision is staggered by individual seed, not a common clock.
	_until_depart = _rng.randi_range(3, 9)


func _near_player(at: Vector3, player: Vector3) -> bool:
	return player.is_finite() and at.distance_squared_to(player) < _escape_radius * _escape_radius


func _pick_site(sites: PackedVector3Array, player: Vector3) -> int:
	if sites.is_empty(): return -1
	var first := _rng.randi_range(0, sites.size() - 1)
	for i in sites.size():
		var slot := (first + i) % sites.size()
		var at := sites[slot]
		if at.is_finite() and not _near_player(at, player): return slot
	return -1


func _route(next: State, at: Vector3, speed: float, end_speed: float = -1.0) -> void:
	state = next
	grounded = next == State.WALK
	_from = pos
	_goal = at
	_time = 0.0
	var d := at - pos
	var length := d.length()
	_duration = maxf(.35, length / maxf(.15, speed))
	# Cubic Hermite, with the incoming velocity preserved whenever the length
	# allows it. Endpoint tangents are limited so short landing steps cannot
	# overshoot or swing kilometres past a nearby goal after a fast flight.
	_tangent0 = (_velocity * _duration).limit_length(length * 1.0)
	var terminal := speed * .7 if end_speed < 0.0 else end_speed
	_tangent1 = (d.normalized() * terminal * _duration).limit_length(length * .8)


func _advance(dt: float) -> bool:
	_time = minf(_time + dt, _duration)
	var s := _time / _duration
	var s2 := s * s
	var s3 := s2 * s
	var previous := pos
	pos = _from * (2.0*s3 - 3.0*s2 + 1.0) + _tangent0 * (s3 - 2.0*s2 + s) + _goal * (-2.0*s3 + 3.0*s2) + _tangent1 * (s3 - s2)
	_velocity = (pos - previous) / dt
	return _time >= _duration


func _horizontal(bearing: float) -> Vector3:
	return Vector3(sin(bearing), 0.0, cos(bearing))


func _local_goal() -> Vector3:
	if not air_sites.is_empty():
		var first := _rng.randi_range(0,air_sites.size()-1)
		for i in air_sites.size():
			var p:=air_sites[(first+i)%air_sites.size()]
			if pos.distance_squared_to(p)>9.0: return p
		return air_sites[first]
	# A new destination each leg, not a perturbation of a perpetual orbit.
	# Swallows alternate short, low crossings at the supplied air height.
	var a := _rng.randf_range(-PI, PI)
	var reach := _radius * _rng.randf_range(.35, 1.18)
	var at := _horizontal(a) * reach
	at.y = _air + _rng.randf_range(-_height_range * .35, _height_range)
	# Do not repeat a waypoint a bird has only just reached.
	if pos.distance_squared_to(at) < 9.0:
		at.x = -at.x
		at.z = -at.z
	return at


func _flight(gust: float, player: Vector3, perches: PackedVector3Array, water_sites: PackedVector3Array) -> void:
	_until_depart -= 1
	if _until_depart <= 0 and allow_depart:
		_depart()
		return
	if _rng.randf() < _perch_chance:
		var water_first := _can_float and _rng.randf() < .42
		var sites := water_sites if water_first else perches
		var slot := _pick_site(sites, player)
		if slot >= 0:
			_land(sites[slot], water_first, slot)
			return
		if _can_float:
			sites = perches if water_first else water_sites
			slot = _pick_site(sites, player)
			if slot >= 0:
				_land(sites[slot], not water_first, slot)
				return
	if _can_hover and gust > .27 and _rng.randf() < .22:
		# A bird brakes before holding its head upwind. No sudden freeze.
		_hover_phase = 0
		var ahead := Vector3(_velocity.x, 0.0, _velocity.z).normalized()
		_route(State.HOVER, pos + ahead * 2.2, 2.6, 0.0)
		return
	var glide := _rng.randf() < _glide_chance
	var speed := _speed * _rng.randf_range(.74, 1.16)
	_route(State.GLIDE if glide else State.FLAP, _local_goal(), speed)


func _depart() -> void:
	_away_bearing = _rng.randf_range(-PI, PI)
	_away_distance = _rng.randf_range(1790.0, 1970.0)
	_departure_phase=0
	# Climb clear of the local canopy before committing to a distant bearing.
	var at:=pos+_horizontal(_away_bearing)*2.0
	at.y=maxf(pos.y+20.0,_air+30.0)
	_route(State.DEPART,at,_speed*.65)

func _depart_far()->void:
	_departure_phase=1
	var at := _horizontal(_away_bearing) * _away_distance
	at.y = _air + _rng.randf_range(85.0, 130.0)
	_route(State.DEPART, at, _speed * 1.55)


func _far_leg() -> void:
	# Physically fly round to another bearing while already in the distance.
	# No jump to a new spawn point; the chord remains well beyond the local map.
	_away_bearing += _rng.randf_range(.80, 1.06) * (1.0 if _rng.randf() < .5 else -1.0)
	var at := _horizontal(_away_bearing) * _away_distance
	at.y = _air + _rng.randf_range(85.0, 130.0)
	_route(State.AWAY, at, _speed * 1.55)


func _return() -> void:
	_return_phase=0
	var at := _horizontal(_away_bearing) * maxf(20.0,_radius * .9)
	at.y = _air + 30.0
	_route(State.RETURN, at, _speed * 1.35)

func _return_over()->void:
	_return_phase=1
	_return_site=_local_goal()
	var at:=_return_site
	at.y=maxf(pos.y,_air+30.0)
	_route(State.RETURN,at,_speed*.85,0.0)

func _return_low()->void:
	_return_phase=2
	_route(State.RETURN,_return_site,_speed*.55,0.0)


func _land(at: Vector3, water: bool, slot: int) -> void:
	_anchor = at
	_anchor_index = slot
	_water_landing = water
	_landing_phase = 0
	# Reach a point above the supplied landing site first. It is the caller's
	# responsibility to supply a site with overhead clearance.
	var approach:=at
	approach.y=maxf(maxf(pos.y,_air+4.0),at.y+(2.4 if water else 1.8))
	_route(State.LAND, approach, _speed * .68, 0.0)


func _touchdown() -> void:
	# Called only after the path has arrived exactly at its real destination.
	_velocity = Vector3.ZERO
	state = State.FLOAT if _water_landing else State.REST
	grounded = true
	_rest_age = 0.0
	_rest_duration = _rng.randf_range(12.0, 35.0)
	_time = 0.0
	_duration = _rng.randf_range(2.5, 6.5)
	_preen_target()


func _preen_target() -> void:
	_preening = _rng.randf() < .34
	_look_target = _rng.randf_range(1.18, 1.76) * (1.0 if _rng.randf() < .5 else -1.0) if _preening else _rng.randf_range(-.88, .88)


func _sync_anchor(perches: PackedVector3Array, water_sites: PackedVector3Array, player: Vector3) -> bool:
	if _anchor_index < 0: return true
	var sites := water_sites if _water_landing else perches
	if _anchor_index >= sites.size() or not sites[_anchor_index].is_finite():
		_takeoff(player, false)
		return false
	var at := sites[_anchor_index]
	var delta := at - _anchor
	if delta == Vector3.ZERO: return true
	_anchor = at
	if state == State.LAND:
		# The destination follows a moving boat while the bird keeps its own
		# continuous approach. Only the target, not the bird, is translated.
		_goal += delta
	elif grounded:
		pos += delta
		if state == State.WALK:
			_from += delta
			_goal += delta
	return true


func _takeoff(player: Vector3, startled: bool) -> void:
	_anchor_index = -1
	_startled = startled
	_takeoff_phase = 0
	var away := Vector3.ZERO
	if startled and player.is_finite():
		away = Vector3(pos.x - player.x, 0.0, pos.z - player.z).normalized()
	if away.length_squared() < .1:
		away = _horizontal(_rng.randf_range(-PI, PI))
	_takeoff_dir = away
	# Clear the rail/lamp/rock vertically before accelerating horizontally.
	_route(State.TAKEOFF, pos + Vector3.UP * 1.45 + away * .12, 3.2 if startled else 2.2, 0.0)


func _takeoff_clear() -> void:
	_takeoff_phase = 1
	var at := pos + _takeoff_dir * (7.0 if _startled else 5.0)
	at.y = maxf(_air - _height_range * .25, pos.y + 1.55)
	_route(State.TAKEOFF, at, _speed * (.9 if _startled else .65))


func _rest(dt: float, player: Vector3) -> void:
	_rest_age += dt
	if _near_player(pos, player):
		_takeoff(player, true)
		return
	if _rest_age >= _rest_duration:
		_takeoff(player, false)
		return
	if state == State.WALK:
		if _advance(dt):
			_velocity = Vector3.ZERO
			state = State.REST
			_time = 0.0
			_duration = _rng.randf_range(2.5, 6.5)
			_preen_target()
		return
	_time += dt
	if state == State.FLOAT:
		# A small drift/bob, not a random wandering point across the shoreline.
		pos = _anchor + Vector3(sin(_rest_age * .52) * .14, sin(_rest_age * 1.4) * .022, sin(_rest_age * .37) * .10)
	if _time < _duration: return
	_time = 0.0
	_duration = _rng.randf_range(2.5, 6.5)
	if state == State.REST and _walk_radius > 0.0 and _rng.randf() < .40:
		# Narrow rock/rail/lamp tops are deliberately given only a tiny step.
		var at := _anchor + _horizontal(_rng.randf_range(-PI, PI)) * _walk_radius * _rng.randf_range(.5, 1.0)
		_route(State.WALK, at, .13, 0.0)
		_preening = false
		_look_target = 0.0
	else:
		_preen_target()


func _pose(dt: float, wind: Vector3, gust: float) -> void:
	var target_flap := 0.0
	var target_fold := 1.0 if grounded else 0.0
	var target_head := 0.0
	var target_preen := 0.0
	var target_pitch := 0.0
	var target_bank := 0.0
	var v := _velocity
	match state:
		State.REST, State.FLOAT:
			target_head = _look_target
			if _preening:
				target_head += sin(_time * 4.1) * .15
				target_preen = .8 + sin(_time * 6.0) * .2
			else:
				target_head += sin(_time * 1.7) * .10
		State.WALK:
			target_pitch = sin(_time * 15.0) * .06
		State.TAKEOFF:
			target_flap = 1.0
		State.FLAP:
			target_flap = _flap_power
		State.GLIDE:
			target_flap = .04
		State.HOVER:
			target_flap = clampf(.22 + (1.0 - gust) * .5, .15, .8)
			if _hover_phase > 0 and wind.length_squared() > .01: v = -wind
		State.LAND:
			target_flap = .82 if _landing_phase > 0 else .30
			target_fold = .5 * smoothstep(.65, 1.0, _time / _duration) if _landing_phase > 1 else 0.0
		State.DEPART, State.AWAY, State.RETURN:
			# Long journeys still alternate a powered burst and gliding, with an
			# individual phase from the path clock, not a synchronized flock.
			var burst := smoothstep(-.2, .45, sin(_time * .72 + _away_bearing * 3.1))
			target_flap = lerpf(.07 if _glide_chance > .4 else .45, _flap_power, burst)
	if (not grounded or state == State.WALK) and v.length_squared() > .001:
		var horiz := Vector2(v.x, v.z).length()
		if horiz > .035:
			var desired := atan2(-v.x, -v.z)
			var turn := wrapf(desired - heading, -PI, PI)
			heading = lerp_angle(heading, desired, minf(1.0, dt * (4.8 if state == State.WALK else 3.7)))
			if not grounded:
				target_bank = clampf(turn * .7, -.65, .65)
		if not grounded:
			target_pitch = clampf(atan2(v.y, maxf(.15, horiz)), -.42, .56)
			if state == State.LAND and _landing_phase > 0:
				# Flare, don't make a vertically descending bird point bill-first.
				target_pitch = .12 * smoothstep(.2, 1.0, _time / _duration)
	bank = lerpf(bank, target_bank, minf(1.0, dt * 4.0))
	pitch = lerpf(pitch, target_pitch, minf(1.0, dt * 4.5))
	flap = lerpf(flap, target_flap, minf(1.0, dt * 6.0))
	fold = lerpf(fold, target_fold, minf(1.0, dt * 7.0))
	head = lerpf(head, target_head, minf(1.0, dt * 4.0))
	preen = lerpf(preen, target_preen, minf(1.0, dt * 4.0))


func step(dt: float, wind: Vector3, gust: float, player: Vector3, perches: PackedVector3Array, water_sites: PackedVector3Array) -> void:
	if dt <= 0.0: return
	# Ignore unusually large simulation catch-up jumps after a debugger pause.
	dt = minf(.25, dt)
	if not _initialized:
		_initialized = true
		# A caller can intentionally start some birds already seated on a
		# validated anchor. Never snap a merely nearby flying bird onto it.
		for slot in perches.size():
			if pos.distance_squared_to(perches[slot]) < .000001:
				_anchor = pos
				_anchor_index = slot
				_water_landing = false
				_touchdown()
				fold = 1.0
				break
		if not grounded and _can_float:
			for slot in water_sites.size():
				if pos.distance_squared_to(water_sites[slot]) < .000001:
					_anchor = pos
					_anchor_index = slot
					_water_landing = true
					_touchdown()
					fold = 1.0
					break
		if not grounded:
			_flight(gust, player, perches, water_sites)
	if (grounded or state == State.LAND) and not _sync_anchor(perches, water_sites, player):
		_pose(dt, wind, gust)
		return
	if grounded:
		_rest(dt, player)
	elif state == State.LAND and _near_player(_anchor, player):
		_takeoff(player, true)
	elif state == State.HOVER and _hover_phase > 0:
		_time += dt
		# Small continuous motion while holding against the wind. Turn the bill
		# upwind through _pose, not by turning the whole flock around a centre.
		pos = _hover_base + Vector3(sin(_time * 1.25) * .18, sin(_time * 1.8) * .22, sin(_time * .85) * .16)
		if _time >= _duration:
			_velocity = Vector3.ZERO
			_flight(gust, player, perches, water_sites)
	elif _advance(dt):
		match state:
			State.LAND:
				if _landing_phase == 0:
					_landing_phase = 1
					_velocity = Vector3.ZERO
					_route(State.LAND, _anchor+Vector3.UP*(2.4 if _water_landing else 1.8), 3.5, 0.0)
				elif _landing_phase == 1:
					_landing_phase = 2
					_velocity = Vector3.ZERO
					_route(State.LAND, _anchor, 1.8, 0.0)
				else:
					_touchdown()
			State.TAKEOFF:
				if _takeoff_phase == 0:
					_takeoff_clear()
				else:
					_flight(gust, player, perches, water_sites)
			State.HOVER:
				_hover_phase = 1
				_hover_base = pos
				_time = 0.0
				_duration = _rng.randf_range(2.2, 5.5)
				_velocity = Vector3.ZERO
			State.DEPART:
				if _departure_phase==0: _depart_far()
				else: _far_leg()
			State.AWAY:
				_return()
			State.RETURN:
				if _return_phase==0: _return_over()
				elif _return_phase==1: _return_low()
				else:
					_until_depart = _rng.randi_range(4, 10)
					_flight(gust, player, perches, water_sites)
			_:
				_flight(gust, player, perches, water_sites)
	_pose(dt, wind, gust)
