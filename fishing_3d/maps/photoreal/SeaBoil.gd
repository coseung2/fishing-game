extends Node3D
## A boil as it looks and sounds from the boat (Boils.gd says when and where):
## the water seethes over the feeding fish (SeaWaterReal.gdshader draws that),
## they throw it up and leap clear of it, and the splashing and the birds over
## them are heard from there. It goes by what it is told and decides nothing.

const Boils := preload('res://scripts/fishing/Boils.gd')
const Splash := preload('res://maps/photoreal/Splash.gd')
const AUDIO := 'res://maps/audio/'
## Splashes and leaps a second at the height of it.
const SPLASHES := 7.0
const LEAPS := .55
## Sets of drops: more than one, for each keeps only its last eight.
const SETS := 3

var _place: Node3D
var _water: ShaderMaterial
var _sea := {'stage': Boils.CALM}
var _strength := 0.0
var _at := Vector2.ZERO
var _way := Vector2(0, 1)
var _wide := 6.0
var _drops: Array[Node3D] = []
var _turn := 0
var _due := 0.0
var _leap_due := 0.0
var _leapers: Array[MeshInstance3D] = []
var _leaps: Array[Dictionary] = []
var _dice := RandomNumberGenerator.new()
var _hiss: AudioStreamPlayer3D
var _cries: AudioStreamPlayer3D
var _plops: Array[AudioStreamPlayer3D] = []


func setup(place: Node3D, birds: Node3D) -> void:
	name = 'SeaBoil'
	_place = place
	# In the sea's own coordinates (it shifts past the boat, OpenSea).
	var side: Node3D = place.call('sea_parent') if place.has_method('sea_parent') else place
	side.add_child(self)
	_water = place.water.material_override
	_dice.seed = 51107
	for i in SETS:
		# They ride the place's swell, so they stand under it and not under this.
		var set_ := Splash.new(Callable(place,'later'))
		side.add_child(set_)
		_drops.append(set_)
	var weights: Array = place.species_weights().duplicate()
	for i in weights.size(): weights[i] = 1 if _is(i, 'busiri') else 0
	for i in 3:
		var body := SphereMesh.new()
		body.radius = .5
		body.height = 1.0
		var driver := MeshInstance3D.new()
		driver.mesh = body
		driver.visible = false
		driver.layers = 2
		add_child(driver)
		var fish := Splash.make_rise_fish()
		fish.weights = weights
		driver.add_child(fish)
		_leapers.append(driver)
		_leaps.append({})
	birds.struck.connect(func(at: Vector3, force: float) -> void:
		_splash(at, force)
		if force > .3: _plop(at, -13.0))
	_hiss = place.emitter(AUDIO + 'riffle_near.ogg', Vector3.ZERO, 7.0, -80.0, 120.0, side)
	_hiss.pitch_scale = 1.25
	# The brown birds' voice is lower than a gull's and hoarse.
	_cries = place.emitter(AUDIO + 'gulls.ogg', Vector3.ZERO, 9.0, -80.0, 140.0, side)
	_cries.pitch_scale = .72
	for i in 3:
		var plop := AudioStreamPlayer3D.new()
		plop.stream = preload('res://nature/cast.mp3')
		plop.unit_size = 6.0
		add_child(plop)
		_plops.append(plop)


static func _is(row: int, id: String) -> bool:
	return Splash.RiseFish.Catalog.model_for(row) == id


func watch(sea: Dictionary) -> void:
	_sea = sea


func _splash(at: Vector3, force: float, share := 1.0) -> void:
	_drops[_turn % SETS].burst(Vector3(at.x, 0, at.z), force, share)
	_turn += 1


func _plop(at: Vector3, loud: float) -> void:
	if not _place.audible: return
	for plop in _plops:
		if plop.playing: continue
		plop.position = at
		plop.volume_db = loud + _dice.randf_range(-4.0, 1.0)
		plop.pitch_scale = _dice.randf_range(.95, 1.7)
		plop.play()
		return


func _process(dt: float) -> void:
	var stage: int = _sea.stage
	var want: float = [0.0, .16, 1.0, .10][stage]
	if stage == Boils.SUNK: want = maxf(0.0, .30 - .30 * float(_sea.since) / 9.0)
	# A school comes up in a rush, and is some seconds going down.
	_strength = move_toward(_strength, want, dt * (.35 if want > _strength else .22))
	if stage != Boils.CALM:
		_at = _sea.at
		_way = _sea.way
		_wide = _sea.wide
	_water.set_shader_parameter('boil', Vector4(_at.x, _at.y, _wide, _strength))
	_water.set_shader_parameter('boil_way', _way)
	var middle := Vector3(_at.x, .5, _at.y)
	_hiss.position = middle
	_hiss.volume_db = lerpf(_hiss.volume_db, linear_to_db(maxf(_strength, .0001)) - 5.0, 1.0 - exp(-dt * 2.5))
	_cries.position = middle + Vector3.UP * (9.0 if stage == Boils.FOUND else 3.0)
	_cries.volume_db = lerpf(_cries.volume_db, [-60.0, -13.0, -7.0, -26.0][stage] + (2.0 if _sea.get('great', false) else 0.0), 1.0 - exp(-dt * .9))
	if _strength > .04:
		_due -= dt * _strength
		while _due <= 0.0:
			_due += -log(maxf(_dice.randf(), .001)) / SPLASHES
			var hard := pow(_dice.randf(), 3.0)
			var at := _somewhere(.95)
			_splash(at, .16 + .62 * hard, .35 + .65 * hard)
			if hard > .35: _plop(at, -19.0 + 9.0 * hard)
		_leap_due -= dt * _strength
		if _leap_due <= 0.0:
			_leap_due = _dice.randf_range(.4, 1.6) / LEAPS
			_leap()
	for i in _leapers.size(): _fly(i, dt)


## A point of the seething water, thicker toward the way they are going.
func _somewhere(share: float) -> Vector3:
	var a := _dice.randf() * TAU
	var p := _at + (Vector2.from_angle(a) * sqrt(_dice.randf()) * share + _way * .18) * _wide
	return Vector3(p.x, 0, p.y)


func _leap() -> void:
	for i in _leapers.size():
		if not _leaps[i].is_empty(): continue
		var from := _somewhere(.7)
		var way := Vector3(_way.x, 0, _way.y).rotated(Vector3.UP, _dice.randf_range(-.9, .9))
		var long := _dice.randf_range(.45, .72)
		_leaps[i] = {'from': from, 'way': way, 'run': _dice.randf_range(1.6, 3.0), 'up': _dice.randf_range(2.4, 3.7), 't': 0.0, 'long': long}
		_leapers[i].visible = true
		_fly(i, 0.0)
		_splash(from, .45)
		return


func _fly(i: int, dt: float) -> void:
	var leap: Dictionary = _leaps[i]
	if leap.is_empty(): return
	leap.t += dt
	var u: float = leap.t
	var p: Vector3 = leap.from + leap.way * u * leap.run
	var y: float = leap.up * u - 4.9 * u * u
	var at: Vector3 = to_global(Vector3(p.x, 0, p.z))
	_leapers[i].position = Vector3(p.x, y - .10 + _place.swell_at(at.x, at.z), p.z)
	_leapers[i].basis = Basis.looking_at(leap.way * leap.run + Vector3.UP * (leap.up - 9.8 * u)) * Basis.from_scale(Vector3(.32, .36, 1.0) * leap.long)
	if y < -.12 and u > .1:
		_splash(p, .72)
		_plop(p, -11.0)
		_leapers[i].visible = false
		_leaps[i] = {}
