extends AudioStreamPlayer3D
## A brass wind bell under the lodge's eave. It stirs now and then with the
## wind, so the shut door behind the first casting spot can be found by ear,
## and rings out once when the angler has a first fish to show the keeper.
## Made here as struck-bar sines, so nothing needs a licence or an import.

const PcmClip := preload("res://scripts/audio/PcmClip.gd")
const RATE := 22050
const LENGTH := 2.6
const PEAK := .7
## A tube's partials against its first, how loud each is and how fast it dies.
const PARTIALS := [[1.0, 1.0, 1.5], [2.756, .42, 3.2], [5.404, .16, 6.5]]
## The five tubes (Hz), a pentatonic set as such bells are cut.
const TUBES := [1046.5, 1174.7, 1318.5, 1568.0, 1760.0]
## Strikes: [tube, seconds in, how hard]. STIR is wind, CALL a door just shut.
const STIR := [[2, 0.0, .5], [0, .34, .3], [3, .95, .22]]
const CALL := [[0, 0.0, .8], [2, .13, .9], [3, .27, 1.0], [4, .52, .7], [2, .9, .4]]
## Seconds between stirs.
const QUIET := Vector2(16.0, 38.0)
const STIR_DB := -20.0
const CALL_DB := -7.0

var called := false
var enabled := false
var _wait := 8.0
var _clips := {}
var _dice := RandomNumberGenerator.new()


func _init() -> void:
	name = "DoorChime"
	unit_size = 7.0
	max_distance = 70.0
	attenuation_filter_cutoff_hz = 7000.0
	_dice.seed = 4210


static func strikes(kind: StringName) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(int(LENGTH * RATE))
	for strike: Array in (CALL if kind == &"call" else STIR):
		var from := int(float(strike[1]) * RATE)
		var hz: float = TUBES[strike[0]]
		for i in range(from, samples.size()):
			var t := float(i - from) / RATE
			var wave := 0.0
			for part: Array in PARTIALS:
				if hz * float(part[0]) < RATE * .45:
					wave += float(part[1]) * exp(-t * float(part[2])) * sin(TAU * hz * float(part[0]) * t)
			samples[i] += wave * float(strike[2]) * minf(1.0, t * 900.0) * minf(1.0, float(samples.size() - i) / 2200.0)
	return PcmClip.make(kind, samples, PEAK, RATE)


## The wind goes on; dt only while the place is being played.
func tick(dt: float) -> void:
	_wait -= dt
	if _wait > 0.0: return
	_wait = _dice.randf_range(QUIET.x, QUIET.y)
	_ring(&"stir", STIR_DB)


## Once: the first fish of this angler has been kept.
func call_out() -> void:
	if called: return
	called = true
	_wait = QUIET.y
	_ring(&"call", CALL_DB)


func hush(on: bool) -> void:
	enabled = on
	if not on: stop()


func _ring(kind: StringName, level: float) -> void:
	if not _clips.has(kind): _clips[kind] = strikes(kind)
	stream = _clips[kind]
	volume_db = level
	if enabled and is_inside_tree(): play()
