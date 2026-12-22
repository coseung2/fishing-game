extends Node3D
## The angler's hand torch (F). The beam is a real one's: a hot middle, the
## ring its reflector throws and a dim spill, off a little to the right where
## a hand would hold it, trailing the eye as a hand does. In mist or rain its
## light shows in the air.

const TRAIL := 11.0 # How fast the hand catches up with the eye.
var on := false
var beam := SpotLight3D.new()
var spill := SpotLight3D.new()
var _aim := Quaternion.IDENTITY
var _warm := 0.0


func _ready() -> void:
	name = 'Torch'
	position = Vector3(.24, -.22, -.12)
	beam.light_projector = _pattern()
	beam.light_color = Color(1.0, .93, .80)
	beam.spot_range = 46.0
	beam.spot_angle = 20.0
	beam.spot_attenuation = 1.1
	beam.spot_angle_attenuation = .45
	beam.shadow_enabled = true
	beam.shadow_bias = .03
	beam.light_volumetric_fog_energy = 1.6
	beam.light_specular = .6
	spill.light_color = Color(1.0, .90, .76)
	spill.spot_range = 13.0
	spill.spot_angle = 47.0
	spill.spot_attenuation = 1.3
	spill.spot_angle_attenuation = 1.6
	spill.light_volumetric_fog_energy = .15
	spill.light_specular = .2
	for light in [beam, spill]:
		light.top_level = true
		light.visible = false
		add_child(light)


func toggle() -> void:
	on = not on
	if on:
		_aim = global_basis.get_rotation_quaternion()
		_place()
	for light in [beam, spill]: light.visible = on


func _process(dt: float) -> void:
	_warm = move_toward(_warm, 1.0 if on else 0.0, dt * 7.0)
	if not on: return
	_aim = _aim.slerp(global_basis.get_rotation_quaternion(), 1.0 - exp(-dt * TRAIL))
	_place()


func _place() -> void:
	# Toed in a little, so the middle of the beam meets the middle of the view.
	var toe := Quaternion(Vector3.UP, .018) * Quaternion(Vector3.RIGHT, -.035)
	for light in [beam, spill]: light.global_transform = Transform3D(Basis(_aim * toe), global_position)
	beam.light_energy = 110.0 * _warm
	spill.light_energy = 3.4 * _warm


## What the lens and reflector throw on a wall, from the middle out.
static func _pattern() -> Texture2D:
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	var grain := FastNoiseLite.new()
	grain.seed = 5
	grain.frequency = .03
	for j in 256:
		for i in 256:
			var r := Vector2(i - 127.5, j - 127.5).length() / 127.5
			var hot := exp(-pow(r / .20, 2.0))
			var halo := .48 * exp(-pow(r / .52, 2.0))
			var ring := .11 * exp(-pow((r - .66) / .055, 2.0)) + .05 * exp(-pow((r - .43) / .04, 2.0))
			var v := (hot + halo + ring + .05) * (1.0 - smoothstep(.86, 1.0, r)) * (1.0 + .10 * grain.get_noise_2d(i, j))
			img.set_pixel(i, j, Color(v, v * lerpf(.93, 1.0, hot), v * lerpf(.82, 1.0, hot)))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
