extends Node
const HarborTrace := preload('res://tools/HarborArrivalTrace.gd') # HARBOR_TRACE_ONLY
## One weather for everything a place shows (photoreal tier). The idea is
## AllWeatherJS's (MIT, github.com/maxliebscher/AllWeatherJS): a single state,
## eased from one weather and hour to the next, that the sky, the sun, the
## air, the wind, the water, the wet ground and the rain all read, so they
## always agree. No code of it is used.
##
## The game's own clock and weather (Lake, through hear) pick the state. Clear
## day is the place exactly as its spec lights it: every number here is a
## change from that.

const EASE := 5.0 # Seconds to come two thirds of the way over.
## By part of the day. sun, sky: strength; warm, tint: colour; glow: the
## horizon under the low sun; fog: times the clear day's; yaw: degrees the
## light has come round; dome: how bright the sky itself looks for the light it
## gives (a night eye sees by a sky far darker than it feels); colour: how much
## of its colour the ground keeps.
const HOURS := {
	'dawn': {'sun': .42, 'warm': Color(1.0, .70, .50), 'sky': .50, 'tint': Color(.96, .84, .86), 'glow': Color(.62, .30, .17), 'fog': 5.0, 'air': Color(.80, .74, .74), 'yaw': 62.0, 'stars': 0.0, 'exposure': 1.0, 'dome': .92, 'colour': .92},
	'day': {'sun': 1.0, 'warm': Color(1, 1, 1), 'sky': 1.0, 'tint': Color(1, 1, 1), 'glow': Color(0, 0, 0), 'fog': 1.0, 'air': Color(1, 1, 1), 'yaw': 0.0, 'stars': 0.0, 'exposure': 1.0, 'dome': 1.0, 'colour': 1.0},
	'dusk': {'sun': .50, 'warm': Color(1.0, .79, .60), 'sky': .50, 'tint': Color(1.0, .81, .72), 'glow': Color(.92, .42, .17), 'fog': 2.2, 'air': Color(.80, .68, .62), 'yaw': -96.0, 'stars': 0.0, 'exposure': 1.0, 'dome': .80, 'colour': .86},
	'night': {'sun': .22, 'warm': Color(.62, .76, 1.0), 'sky': .125, 'tint': Color(.52, .66, .92), 'glow': Color(0, 0, 0), 'fog': 2.2, 'air': Color(.10, .14, .21), 'yaw': 38.0, 'stars': 1.0, 'exposure': 1.6, 'dome': .34, 'colour': .55},
}
## By weather, on top of the hour. deck: how far low cloud has closed; wind:
## the gusts' strength; wet, rain: 0..1.
const SKIES := {
	'clear': {'sun': 1.0, 'sky': 1.0, 'deck': 0.0, 'fog': 1.0, 'haze_sky': 0.0, 'wind': .40, 'wet': 0.0, 'rain': 0.0, 'glow': 1.0},
	'overcast': {'sun': .20, 'sky': .92, 'deck': .94, 'fog': 2.6, 'haze_sky': .05, 'wind': .58, 'wet': 0.0, 'rain': 0.0, 'glow': .25},
	'rain': {'sun': .07, 'sky': .70, 'deck': 1.0, 'fog': 11.0, 'haze_sky': .22, 'wind': .72, 'wet': 1.0, 'rain': 1.0, 'glow': .08},
	'fog': {'sun': .22, 'sky': .95, 'deck': .90, 'fog': 38.0, 'haze_sky': .86, 'wind': .14, 'wet': .25, 'rain': 0.0, 'glow': .35},
}
const DROPS := 1500
## The clear air of the Korean hills, the measure for haze anywhere.
const AIR := .00018

var world
var env: Environment
var now := {}
var goal := {}
var _sky: ShaderMaterial
var _photo: PanoramaSkyMaterial
var _clear := state('day', 'clear')
var _base := {}
var _made_at := 'day'
var _rain: MultiMeshInstance3D
var _rain_mat: ShaderMaterial
var _stars: MeshInstance3D
var _key := ''
var _sky_wait := 0.0


func setup(place, environment: Environment) -> void:
	name = 'WeatherLook'
	world = place
	env = environment
	world.add_child(self)
	_stars = MeshInstance3D.new()
	var card := QuadMesh.new()
	card.size = Vector2(2, 2)
	_stars.mesh = card
	var twinkle := ShaderMaterial.new()
	twinkle.shader = load('res://maps/photoreal/StarField.gdshader')
	twinkle.render_priority = -128
	_stars.material_override = twinkle
	_stars.custom_aabb = AABB(Vector3.ONE * -9000, Vector3.ONE * 18000)
	_stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The mirror's camera sees the first layer only.
	_stars.layers = 2
	_stars.visible = false
	add_child(_stars)
	var was := env.sky.sky_material as PanoramaSkyMaterial
	var painted := env.sky.sky_material as ShaderMaterial
	_photo = was
	if was != null:
		_sky = ShaderMaterial.new()
		_sky.shader = load('res://maps/photoreal/WeatherSky.gdshader')
		_sky.set_shader_parameter('pano', was.panorama)
	else: _sky = painted
	_rain = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var streak := QuadMesh.new()
	streak.size = Vector2(2, 1)
	mm.mesh = streak
	mm.instance_count = DROPS
	for i in DROPS: mm.set_instance_transform(i, Transform3D())
	_rain.multimesh = mm
	_rain_mat = ShaderMaterial.new()
	_rain_mat.shader = load('res://maps/photoreal/Rain.gdshader')
	_rain_mat.render_priority = 2
	world.windy(_rain_mat)
	_rain.material_override = _rain_mat
	_rain.layers = 2
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain.custom_aabb = AABB(Vector3.ONE * -300.0, Vector3.ONE * 600.0)
	_rain.visible = false
	world.add_child(_rain)
	_made_at = str(world.look.get('air', {}).get('base_period', 'day'))
	_clear = state(_made_at, 'clear', _made_at)
	goal = _clear.duplicate()
	now = goal.duplicate()


## How bright a painted sky is on the whole, for the cloud that closes it.
static func _light_of(painted: ShaderMaterial) -> float:
	if painted == null: return .60
	var c: Variant = painted.get_shader_parameter('cloud_dark')
	return clampf((c as Vector3).dot(Vector3(.3, .5, .2)) * 1.05, .25, .75) if c is Vector3 else .52


## The place's own light, read when the first hour is heard: a place has to be
## done with its sun, fog and fill by then.
func _learn() -> void:
	_base = {'sun': world.sun.light_energy, 'warm': world.sun.light_color, 'turn': world.sun.rotation_degrees, 'fog': env.fog_density,
		'air': env.fog_light_color, 'haze_sky': env.fog_sky_affect, 'exposure': env.tonemap_exposure, 'colour': env.adjustment_saturation, 'bounce': env.ambient_light_energy, 'energy': _photo.energy_multiplier if _photo != null else 1.0,
		'night': float(world.look.get('air', {}).get('night', 1.0)), 'night_sun': float(world.look.get('air', {}).get('night_sun', 1.0)), 'night_exposure': float(world.look.get('air', {}).get('night_exposure', 1.0)), 'noon_elevation': float(world.look.get('air', {}).get('noon_elevation', 0.0)), 'noon_sun': float(world.look.get('air', {}).get('noon_sun', 1.0)), 'night_sky': float(world.look.get('air', {}).get('night_sky', 1.0)), 'moon': world.look.get('air', {}).get('moon'), 'fill': env.ambient_light_color, 'gust': world.gust, 'deck': .60 if _photo != null else _light_of(_sky)}


## The colour the place keeps at noon, whatever the hour has taken from it now.
func colour_by_day() -> float:
	return _base.colour if not _base.is_empty() else env.adjustment_saturation


## The settings page has written the place's own colour over the hour's (Graphics).
func recolour(by_day: float) -> void:
	if _base.is_empty(): return
	_base.colour = by_day
	env.adjustment_saturation = by_day * now.colour


## The whole state for an hour and a weather, as a change from the light the
## place is built in: a clear day, or the hour its air names as "base_period"
## (a place made at sunset is already in its evening light).
static func state(period: String, weather: String, base_period := 'day') -> Dictionary:
	var h: Dictionary = _since(HOURS.get(period, HOURS.day), HOURS.get(base_period, HOURS.day), period == 'night')
	var s: Dictionary = SKIES.get(weather, SKIES.clear)
	var out := {'sun': h.sun * s.sun, 'sky': h.sky * s.sky, 'warm': h.warm, 'tint': h.tint, 'glow': h.glow * s.glow, 'air': h.air, 'yaw': h.yaw,
		'exposure': h.exposure, 'dome': h.dome, 'colour': h.colour, 'moon': 1.0 if period == 'night' else 0.0,
		# A place built in the evening's thick air has less of it at noon.
		'thin': minf(h.get('thin', 1.0), 1.0),
		# And its sun, low as it was built, climbs.
		'noon': 1.0 if period == 'day' and base_period in ['dusk', 'dawn'] else 0.0,
		# Fog and low cloud hide them all: the card they are on is not in the fog.
		'stars': h.stars * (1.0 - smoothstep(0.0, .5, s.deck)), 'fog': maxf(h.fog, 1.0) * s.fog if s.fog < 30.0 else s.fog * (1.0 + .08 * h.fog)}
	for k in ['deck', 'haze_sky', 'wind', 'wet', 'rain']: out[k] = s[k]
	return out


## How much of the way back from its own hour a place goes: its spec is seldom
## as deep in the evening as HOURS has it.
const AWAY := .6
static func _since(h: Dictionary, b: Dictionary, deep := false) -> Dictionary:
	if b == HOURS.day: return h
	var out := h.duplicate()
	for k in ['sun', 'sky', 'exposure', 'fog', 'dome', 'colour']: out[k] = pow(h[k] / b[k], AWAY)
	# Night is as dark there as anywhere. Such a place is exposed for its evening
	# as others are for noon, and going only part of the way left a day with stars.
	if deep:
		for k in ['sun', 'sky', 'exposure', 'dome']: out[k] = h[k] / b[k]
	for k in ['warm', 'tint', 'air']: out[k] = Color(pow(h[k].r / b[k].r, AWAY), pow(h[k].g / b[k].g, AWAY), pow(h[k].b / b[k].b, AWAY))
	out.glow = Color(maxf(0.0, h.glow.r - b.glow.r), maxf(0.0, h.glow.g - b.glow.g), maxf(0.0, h.glow.b - b.glow.b))
	out.yaw = h.yaw - b.yaw
	out.thin = h.fog / b.fog
	return out


## The game's hour and weather. The first word is taken at once; later ones
## come over slowly.
func want(period: String, weather: String) -> void:
	var key := period + weather
	if key == _key: return
	var first := _key.is_empty()
	_key = key
	goal = state(period, weather, _made_at)
	if first:
		_learn()
		now = goal.duplicate()
		_sky_wait = 0.0
		_apply(true)


func settled() -> bool:
	for k in goal:
		if goal[k] is Color:
			if absf(goal[k].r - now[k].r) + absf(goal[k].g - now[k].g) + absf(goal[k].b - now[k].b) > .004: return false
		elif absf(goal[k] - now[k]) > .002 * maxf(1.0, absf(goal[k])): return false
	return true


func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam != null and _rain.visible: _rain_mat.set_shader_parameter('eye', cam.global_position)
	if now == goal: return
	var k1 := 1.0 - exp(-minf(dt, .1) / EASE)
	for k in goal:
		# Ground dries far more slowly than it wets.
		var pace := k1 * (.22 if k == 'wet' and goal[k] < now[k] else 1.0)
		now[k] = now[k].lerp(goal[k], pace) if goal[k] is Color else lerpf(now[k], goal[k], pace)
	if settled(): now = goal.duplicate()
	_sky_wait -= dt
	_apply(_sky_wait <= 0.0 or now == goal)


## Where the light comes from now. A place open enough for it names, in its air's
## "moon", how far to the side of the angler's own view the moon stands (degrees)
## and how high: over the water before them, it lays its path on it.
func _light_turn() -> Vector3:
	var turn: Vector3 = _base.turn + Vector3(0, now.yaw, 0)
	# How high the midday sun stands over a place built in a low one is the
	# place's own to say (air.noon_elevation, degrees): it may draw a sun itself.
	turn.x = lerpf(turn.x, minf(turn.x, -float(_base.get('noon_elevation', 0.0))), smoothstep(0.0, 1.0, now.noon))
	if _base.moon == null or now.moon <= 0.0: return turn
	var facing := rad_to_deg(float(world.spawn().get('yaw', 0.0)))
	var over := Vector3(-float(_base.moon[1]), facing + 180.0 + float(_base.moon[0]), 0)
	var k := smoothstep(0.0, 1.0, now.moon)
	return Vector3(lerpf(turn.x, over.x, k), turn.y + rad_to_deg(angle_difference(deg_to_rad(turn.y), deg_to_rad(over.y))) * k, turn.z * (1.0 - k))


## Taking the evening's red out of a place built at sunset leaves its noon blue
## wherever its own sun was never as red as HOURS has it, and paler than the
## place was made. So by day its light is no bluer than sunlight (its air than
## cool: a share of the red), nor brighter in any colour than white.
func _noon(light: Color, dark: float, blue := .95) -> Color:
	if _made_at == 'day': return light
	var was := light
	var free := lerpf(1.0, 4.0, dark)
	light.b = minf(light.b, light.r * blue * free)
	light.g = minf(light.g, light.r * lerpf(blue, 1.0, .5) * free)
	var most := maxf(light.r, maxf(light.g, light.b))
	# (Only as far as it is noon: the evening keeps its own colours untouched.)
	return was.lerp(Color(light.r, light.g, light.b) / maxf(most, 1.0), clampf(now.noon, 0.0, 1.0))


## sky: also redraw the sky, whose light on everything has to be gathered
## again; a few times a second is plenty while it changes.
func _apply(sky: bool) -> void:
	var sun: DirectionalLight3D = world.sun
	var dark_n := 1.0 - smoothstep(.10, .45, now.sky)
	sun.light_energy = _base.sun * now.sun * lerpf(1.0, _base.get('night_sun', 1.0), dark_n) * lerpf(1.0, _base.get('noon_sun', 1.0), now.noon)
	sun.light_color = _noon(_base.warm * now.warm, dark_n)
	sun.rotation_degrees = _light_turn()
	# So much air more than a clear day's, the same in every place.
	env.fog_density = _base.fog * now.thin + minf(_base.fog, AIR) * (now.fog - 1.0)
	env.fog_light_color = _noon(_base.air * now.air, dark_n, 1.08) * lerpf(1.0, .72, now.rain)
	env.fog_sky_affect = lerpf(_base.haze_sky, 1.0, now.haze_sky)
	env.tonemap_exposure = _base.exposure * now.exposure * lerpf(1.0, _base.get('night_exposure', 1.0), dark_n)
	env.ambient_light_energy = _base.bounce * now.sky * lerpf(.55, 1.0, minf(1.0, now.sun))
	# A valley shut in by trees gets so little sky that its night would be black:
	# "night" in the place's air says how much more it is given then.
	var dark := 1.0 - smoothstep(.10, .45, now.sky)
	env.ambient_light_energy *= lerpf(1.0, _base.night * 2.2, dark)
	# With the moon before them all they see is its shaded side.
	if _base.moon != null: env.ambient_light_energy *= lerpf(1.0, 1.35, now.moon)
	# The darkened dome still gives the light it did.
	if env.ambient_light_source == Environment.AMBIENT_SOURCE_SKY: env.ambient_light_energy *= lerpf(1.0, 1.0 / maxf(now.dome, .1), env.ambient_light_sky_contribution)
	env.adjustment_saturation = _base.colour * now.colour
	# (Leaf-green light thrown back by a wood is as blue as the rest by night.)
	env.ambient_light_color = _base.fill * now.tint if env.ambient_light_source == Environment.AMBIENT_SOURCE_COLOR else _base.fill.lerp(Color.WHITE * _base.fill.get_luminance() * now.tint, dark)
	# Each place's own breeze, freshened or stilled.
	world.set_wind(world.wind_dir, _base.gust * now.wind / float(SKIES.clear.wind))
	if world.get('leaf_shade') != null:
		world.leaf_shade.set_shader_parameter('to_sun', Basis.from_euler(sun.rotation).z)
		world.leaf_shade.set_shader_parameter('sunlit', clampf(now.sun, 0.0, 1.0))
	RenderingServer.global_shader_parameter_set('rain_wet', now.wet)
	var lit := clampf(.35 * now.sun + .65 * now.sky, .02, 1.0)
	var haze: Color = env.fog_light_color.srgb_to_linear() * lit
	RenderingServer.global_shader_parameter_set('far_air', Vector4(haze.r, haze.g, haze.b, clampf(now.haze_sky * 1.13 + .45 * now.rain, 0.0, .97)))
	RenderingServer.global_shader_parameter_set('day_light', Vector3(now.tint.r, now.tint.g, now.tint.b) * lit)
	for m: StandardMaterial3D in world.unlit: m.albedo_color = Color(now.tint.r * lit, now.tint.g * lit, now.tint.b * lit, m.albedo_color.a)
	var water: ShaderMaterial = world.water.material_override
	water.set_shader_parameter('rain', now.rain)
	water.set_shader_parameter('sunlight', _base.sun / 1.45 * now.sun)
	# The lake's own colour is lit like everything else.
	# (Never quite black: the eye finds water by night from what sky it holds.)
	water.set_shader_parameter('daylight', clampf(.12 * now.sun + .88 * now.sky + .08 * dark, .02, 1.0))
	# (The mirror's picture was exposed for the hour already, and is again on screen;
	# but taking all of that back left the water a black hole with no far shore.)
	# Dark water, tuned down against a bright day, gives the night sky back whole.
	for part in ['reflect_far', 'reflect_near']:
		if not _base.has(part): _base[part] = water.get_shader_parameter(part)
		if _base[part] is Vector3: water.set_shader_parameter(part, (_base[part] as Vector3).lerp((_base[part] as Vector3).max(Vector3(1.1, 1.12, 1.15)), dark) / lerpf(1.0, maxf(1.0, now.exposure), .25))
	# Day birds go to roost.
	for flight: Dictionary in world._flocks: flight.node.visible = now.sky > .22
	_rain.visible = now.rain > .02
	_rain_mat.set_shader_parameter('amount', now.rain)
	_rain_mat.set_shader_parameter('light', Vector3(.62, .68, .72) * lerpf(.10, 1.0, clampf(now.sky, 0.0, 1.0)))
	_stars.visible = now.stars > .01
	var heaven := _stars.material_override as ShaderMaterial
	heaven.set_shader_parameter('stars', now.stars)
	heaven.set_shader_parameter('moon', now.moon * now.stars if _base.moon != null else 0.0)
	heaven.set_shader_parameter('to_moon', sun.global_basis.z)
	if not sky or _sky == null: return
	_sky_wait = .25
	# Clear day keeps the photograph's own material, untouched.
	if now == _clear and _photo != null:
		if env.sky.sky_material != _photo: env.sky.sky_material = _photo
		return
	_sky.set_shader_parameter('energy', _base.energy * now.sky * now.dome * lerpf(1.0, _base.get('night_sky', 1.0), 1.0 - smoothstep(.10, .45, now.sky)))
	_sky.set_shader_parameter('tint', Vector3(now.tint.r, now.tint.g, now.tint.b))
	_sky.set_shader_parameter('deck', now.deck)
	_sky.set_shader_parameter('deck_colour', Vector3(.60, .64, .68) / .60 * _base.deck * _base.energy * now.sky * now.dome)
	_sky.set_shader_parameter('glow', Vector3(now.glow.r, now.glow.g, now.glow.b))
	var to: Vector3 = sun.global_basis.z
	_sky.set_shader_parameter('glow_to', Vector3(to.x, .10, to.z).normalized())
	if env.sky.sky_material != _sky: env.sky.sky_material = _sky


func _exit_tree() -> void:
	HarborTrace.mark("weather.exit.begin") # HARBOR_TRACE_ONLY
	RenderingServer.global_shader_parameter_set('rain_wet', 0.0)
	RenderingServer.global_shader_parameter_set('day_light', Vector3.ONE)
	RenderingServer.global_shader_parameter_set('far_air', Vector4.ZERO)
	HarborTrace.mark("weather.exit.end") # HARBOR_TRACE_ONLY
