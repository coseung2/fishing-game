extends RefCounted
## The auctioneer's brass hand bell, shaken twice as a fish is called, and the
## scale's pan chinking as it settles. Made here in code (no recorded sample), so
## nothing needs a licence or an import. A mono 16-bit clip that plays once.

const RATE := 22050
const PcmClip := preload("res://scripts/audio/PcmClip.gd")
const LONG := 1.15
const PEAK := .5
## When the clapper strikes, and how hard.
const SHAKES := [[.0, 1.0], [.085, .62], [.24, .9], [.33, .5]]
## A hand bell's uneven partials: pitch (Hz), strength, how fast it dies.
const PARTIALS := [[1480.0, 1.0, 5.5], [2215.0, .55, 8.0], [3090.0, .42, 11.0], [4620.0, .22, 19.0]]
const CHINKS := [[.58, 5200.0], [.655, 6100.0], [.70, 4700.0], [.79, 5600.0]]


static func clip() -> AudioStreamWAV:
	var frames := int(LONG * RATE)
	var samples := PackedFloat32Array()
	samples.resize(frames)
	for i in frames:
		var t := float(i) / RATE
		var wave := 0.0
		for shake: Array in SHAKES:
			var since: float = t - shake[0]
			if since < 0.0: continue
			for one: Array in PARTIALS: wave += .5 * shake[1] * one[1] * minf(1.0, since * 900.0) * exp(-since * one[2]) * sin(TAU * one[0] * since)
		for chink: Array in CHINKS:
			var since: float = t - chink[0]
			if since < 0.0: continue
			wave += .34 * exp(-since * 38.0) * (sin(TAU * chink[1] * since) + .6 * sin(TAU * chink[1] * 1.53 * since))
		samples[i] = wave * minf(1.0, (frames - i - 1) / 400.0)
	return PcmClip.make(&"market", samples, PEAK, RATE)
