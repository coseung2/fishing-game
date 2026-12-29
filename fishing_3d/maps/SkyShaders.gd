extends RefCounted
## The skies' shaders, made ready on the main thread and kept.
## Godot 4.8 breaks its heap, and the game closes without a word, when a place
## built on another thread is the first to compile WeatherSky while frames are
## drawn: on a computer that has never run the game, nearly every start.
## Boot calls ready() before it builds; no place builds on a thread before that.

const ALL := [
	'res://Clouds.gdshader', # Every place's first, before its own.
	'res://maps/photoreal/WeatherSky.gdshader',
	'res://maps/photoreal/SeaSky.gdshader',
	'res://maps/photoreal/TidalSky.gdshader',
]
static var _held: Array[Material] = []


## The caller lets a frame pass before it starts a builder.
static func ready() -> void:
	if not _held.is_empty(): return
	# The engine's own photographed sky: MapBase asks for it on the frames' side
	# just as WeatherLook asks for WeatherSky on the builder's.
	var photo := PanoramaSkyMaterial.new()
	photo.get_rid()
	_held.append(photo)
	for path: String in ALL:
		var sky := ShaderMaterial.new()
		sky.shader = load(path)
		_held.append(sky)
