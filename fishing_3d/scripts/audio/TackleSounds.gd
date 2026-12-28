extends RefCounted
## The rod's and reel's own sounds, made here in code like the catch bell
## (no recorded sample, nothing to licence or import):
## - STRIKE: the rod's swish when a bite is struck.
## - SNAP: the twang of a line that breaks.
## - CUT: the quiet rasp and snip of scissors cutting the line by choice.
## - REEL: one click of a ratchet for each REEL_STEP of line wound in; the reel
##   in the hand is a recording instead (ReelWind).
## - DRAG: the drag's buzz, one click for each DRAG_STEP of line a fish takes.
## - SWITCH: the hand torch's button, and a rod or stool set down.
## - BELL: one shake of the brass bell on the tip of a rod left on its stand.
## - BEEP: one note of an electric bite alarm.
## - TAP: a fish's knock on a lure, come up the line and the rod to the hand.
## - RUN: line pouring off the open spool after a cast, slower and slower.
## - CREAK: line and leader singing near what they can take.
## - FRAY: a dry, gritty chatter as toothed fish catch and let go of the leader.
## - SCRAPE: a taut line dragging over wet bark as a fish turns for the trees.
## - TAKE: the same when it has it, and its weight comes on.
## - WELL: the taut line humming once, for a strike in time, a turned fish or a
##   pump that brought its line in.
## A spool counter (begin/feed) turns the fight's line length into those
## clicks, so the ratchet speeds up with the winding and the drag with the run.

const RATE := 22050
const PcmClip := preload("res://scripts/audio/PcmClip.gd")
const STRIKE := &"strike"
const SNAP := &"snap"
const CUT := &"cut"
const REEL := &"reel"
const DRAG := &"drag"
const SWITCH := &"switch"
const BELL := &"bell"
const BEEP := &"beep"
const TAP := &"tap"
const TAKE := &"take"
const RUN := &"run"
const CREAK := &"creak"
const FRAY := &"fray"
const SCRAPE := &"scrape"
const WELL := &"well"
## Metres of line per ratchet click while winding, and per drag click while
## a fish takes line.
const REEL_STEP := 0.35
const DRAG_STEP := 0.2
## Each clip's loudest sample as a part of full scale, and its length (s).
const SHAPE := {
	STRIKE: [0.6, 0.24],
	SNAP: [0.72, 0.42],
	CUT: [0.28, 0.10],
	REEL: [0.32, 0.035],
	DRAG: [0.4, 0.028],
	SWITCH: [0.3, 0.07],
	BELL: [0.42, 0.7],
	BEEP: [0.3, 0.085],
	TAP: [0.34, 0.24],
	TAKE: [0.6, 0.30],
	RUN: [0.34, 2.53],
	CREAK: [0.36, 0.34],
	FRAY: [0.34, 0.26],
	SCRAPE: [0.30, 0.32],
	WELL: [0.3, 0.26],
}

var _last := NAN
var _wound := 0.0
var _given := 0.0


## Starts counting a new fight from its line length.
func begin(distance: float) -> void:
	_last = distance
	_wound = 0.0
	_given = 0.0


## The click the spool makes for this length of line: REEL, DRAG or nothing.
## One click at most per call, so a long jump never makes a burst.
func feed(distance: float) -> StringName:
	if not is_finite(distance):
		return StringName()
	if is_nan(_last):
		begin(distance)
		return StringName()
	var moved := distance - _last
	_last = distance
	# Line that comes back cancels line that went out, so only the net run each
	# way clicks: a shaky hand still hears the ratchet for what it really wound
	# in, and a rod rocking in place makes no sound at all.
	if moved < 0.0:
		_wound += -moved
		_given = maxf(0.0, _given + moved)
	elif moved > 0.0:
		_given += moved
		_wound = maxf(0.0, _wound - moved)
	if _given >= DRAG_STEP:
		_given = fmod(_given, DRAG_STEP)
		return DRAG
	if _wound >= REEL_STEP:
		_wound = fmod(_wound, REEL_STEP)
		return REEL
	return StringName()


## The clip for a sound, or null for anything else.
static func clip(kind: StringName) -> AudioStreamWAV:
	if not SHAPE.has(kind):
		return null
	var peak := float(SHAPE[kind][0])
	var frames := int(float(SHAPE[kind][1]) * RATE)
	var samples := PackedFloat32Array()
	samples.resize(frames)
	var state := 48271
	var low := 0.0
	for i in frames:
		state = (state * 16807) % 2147483647
		var noise := state / 1073741824.0 - 1.0
		var t := float(i) / RATE
		var u := float(i) / frames
		var wave := 0.0
		match kind:
			STRIKE:
				# Air past the rod: noise whose brightness rises and falls.
				low = lerpf(low, noise, lerpf(0.04, 0.35, sin(PI * u)))
				wave = low * pow(sin(PI * u), 2.0)
			SNAP:
				# A sharp crack, then the freed line ringing down in pitch.
				var hz := lerpf(1400.0, 650.0, u)
				wave = noise * exp(-t * 900.0) + exp(-t * 11.0) * (sin(TAU * hz * t) + 0.3 * sin(TAU * hz * 2.01 * t))
			CUT:
				# A brief sliding blade rasp, then the dry metallic close. No taut
				# line twang or long ringing tail as in an accidental SNAP.
				low = lerpf(low, noise, 0.30)
				var rasp := smoothstep(0.001, 0.012, t) * (1.0 - smoothstep(0.028, 0.039, t))
				wave = 0.5 * (noise - low) * rasp
				var shut := t - 0.038
				if shut > 0.0:
					wave += minf(1.0, shut * 1400.0) * exp(-shut * 150.0) * ((noise - low) * 0.9 + 0.24 * sin(TAU * 2900.0 * shut) + 0.12 * sin(TAU * 4780.0 * shut))
			REEL:
				low = lerpf(low, noise, 0.5)
				wave = exp(-t * 260.0) * ((noise - low) + 0.6 * sin(TAU * 3200.0 * t))
			DRAG:
				low = lerpf(low, noise, 0.5)
				wave = exp(-t * 320.0) * ((noise - low) + 0.5 * sin(TAU * 4600.0 * t))
			SWITCH:
				# The button going down, then its spring catching.
				low = lerpf(low, noise, 0.4)
				var after := maxf(0.0, t - 0.034)
				wave = (low + 0.7 * sin(TAU * 2100.0 * t)) * exp(-t * 420.0)
				if after > 0.0: wave += 0.7 * (low + 0.6 * sin(TAU * 2900.0 * t)) * exp(-after * 520.0)
			BELL:
				# The clapper strikes twice, each a small bell's uneven partials.
				for shake: float in [0.0, 0.075]:
					var since := t - shake
					if since <= 0.0: continue
					wave += exp(-since * 9.0) * (sin(TAU * 2790.0 * since) + 0.55 * sin(TAU * 4410.0 * since) * exp(-since * 6.0) + 0.3 * sin(TAU * 7130.0 * since) * exp(-since * 18.0)) * (1.0 if shake == 0.0 else 0.7)
			TAP:
				# Two light knocks on the cork, the second softer.
				low = lerpf(low, noise, 0.22)
				for tap: float in [0.0, 0.15]:
					var past := t - tap
					if past <= 0.0: continue
					wave += (sin(TAU * 310.0 * past) * exp(-past * 70.0) + 0.5 * sin(TAU * 720.0 * past) * exp(-past * 120.0) + 0.8 * low * exp(-past * 160.0)) * (1.0 if tap == 0.0 else 0.65)
			TAKE:
				# A thud through the blank, its spring creaking under the weight.
				low = lerpf(low, noise, 0.16)
				wave = sin(TAU * lerpf(150.0, 105.0, u) * t) * exp(-t * 20.0) + 0.55 * sin(TAU * 330.0 * t) * exp(-t * 46.0) + 0.9 * low * exp(-t * 75.0) + 0.10 * sin(TAU * (520.0 + 60.0 * sin(TAU * 21.0 * t)) * t) * sin(PI * u)
			RUN:
				# Coils slapping the first ring, ninety a second and slowing, over
				# the hiss of the line through the others.
				var coil := fmod(t * 92.0 - 13.5 * t * t, 1.0)
				low = lerpf(low, noise, lerpf(0.62, 0.22, u))
				wave = (low * (0.42 + 0.9 * exp(-coil * 5.0)) + 0.10 * sin(TAU * lerpf(1900.0, 1100.0, u) * t) * exp(-coil * 7.0)) * pow(1.0 - u, 0.75)
			CREAK:
				# A strand drawn tight: a thin note climbing, catching as it stretches.
				var rise := 560.0 * t + 420.0 * t * t
				var catching := .55 + .45 * signf(sin(TAU * 31.0 * t + 2.0 * sin(TAU * 7.0 * t)))
				low = lerpf(low, noise, .30)
				wave = (sin(TAU * rise) + .45 * sin(TAU * rise * 2.02) + .22 * sin(TAU * rise * 3.05) + .5 * low) * catching * pow(sin(PI * u), .7)
			FRAY:
				# Teeth catching and letting a dry leader: a gritty quick chatter
				# that dies away with the strand.
				var chatter := .45 + .55 * signf(sin(TAU * 24.0 * t + 1.4 * sin(TAU * 5.0 * t)))
				low = lerpf(low, noise, .55)
				wave = (.28 * sin(TAU * (1680.0 + 240.0 * sin(TAU * 29.0 * t)) * t) + .72 * low * chatter) * exp(-t * 4.5) * pow(1.0 - u, .55)
			SCRAPE:
				# Wet bark under a drawn line: a low gritty drag that catches
				# and slips across splinters.
				var slip := .35 + .65 * absf(sin(TAU * 9.5 * t + .8 * sin(TAU * 3.1 * t)))
				low = lerpf(low, noise, .42)
				wave = (low * slip + .16 * sin(TAU * (310.0 + 45.0 * sin(TAU * 7.0 * t)) * t)) * pow(sin(PI * u), .5)
			WELL:
				# Plucked once: a soft note and the fifth over it, gone at once.
				wave = minf(1.0, t * 140.0) * exp(-t * 15.0) * (sin(TAU * 587.0 * t) + 0.45 * sin(TAU * 880.5 * t) * exp(-t * 9.0) + 0.15 * sin(TAU * 1174.0 * t) * exp(-t * 30.0))
			BEEP:
				wave = (sin(TAU * 1720.0 * t) + 0.22 * sin(TAU * 5160.0 * t)) * minf(1.0, t * 400.0) * minf(1.0, (0.085 - t) * 200.0)
		var edge := minf(1.0, t * 2000.0) * minf(1.0, (frames - i - 1) / 60.0)
		samples[i] = wave * edge
	return PcmClip.make(kind, samples, peak, RATE)
