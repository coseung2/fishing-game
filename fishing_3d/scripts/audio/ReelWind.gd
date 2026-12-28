extends AudioStreamPlayer
## A spinning reel being wound: one recording that runs on for as long as line
## keeps coming in, quicker and higher the faster it comes, and dies away when
## the hand stops. The spool counter tells it each stretch of line wound in.

const SOUND := preload("res://assets/audio/reel_wind.ogg")
## How loud it is in the hand (dB), and unheard.
const LOUD := -13.0
const GONE := -60.0
## The line speed (m/s) at which the recording plays as it was made.
const NATURAL := .8

## Seconds it still runs without more line coming in.
var hold := 0.0
var _since := 9.0


func _ready() -> void:
	stream = SOUND
	stream.loop = true
	volume_db = GONE
	set_process(false)


## `metres` of line have just been wound in.
func wound(metres: float) -> void:
	var fresh := _since > 1.2
	var speed := NATURAL if fresh else metres / maxf(_since, .02)
	var want := clampf(sqrt(speed / NATURAL), .72, 1.5)
	pitch_scale = want if fresh or not playing else lerpf(pitch_scale, want, .4)
	hold = .8 if fresh else clampf(_since * 1.5, .3, .9)
	_since = 0.0
	if not playing: play(randf() * SOUND.get_length())
	set_process(true)


func hush() -> void:
	stop()
	hold = 0.0
	_since = 9.0
	volume_db = GONE
	set_process(false)


func _process(dt: float) -> void:
	_since += dt
	hold -= dt
	if hold > 0.0: volume_db = move_toward(maxf(volume_db, -34.0), LOUD, dt * 260.0)
	else: volume_db = move_toward(volume_db, GONE, dt * 190.0)
	if volume_db > GONE or hold > 0.0: return
	stop()
	if _since > 1.2: set_process(false)
