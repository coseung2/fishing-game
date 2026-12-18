extends RefCounted
## A short bell for the result card: three rising notes when a species is
## caught for the first time, two for a new personal best of a known one.
## Made here as plain sine bells (no recorded sample), so nothing needs a
## licence or an import. The clips are mono 16-bit and play once.

const RATE := 22050
const FIRST := &"first"
const RECORD := &"record"
## Note pitches (Hz) and their start times (s): a rising major arpeggio for a
## new species, a rising fourth for a personal best.
const NOTES := {
	FIRST: [[659.25, 0.0], [830.61, 0.11], [987.77, 0.22]],
	RECORD: [[783.99, 0.0], [1046.5, 0.12]],
}
## How long each note rings out, and the clip's length after its last note.
const RING := 0.55
## Every bell is scaled so its loudest sample is this part of full scale, so a
## three-note bell is as loud as a two-note one.
const PEAK := 0.75


## The clip for a kind of news, or null for anything else.
static func clip(kind: StringName) -> AudioStreamWAV:
	if not NOTES.has(kind):
		return null
	var notes: Array = NOTES[kind]
	var last_start := 0.0
	for note in notes:
		last_start = maxf(last_start, float(note[1]))
	var frames := int((last_start + RING) * RATE)
	var samples := PackedFloat32Array()
	samples.resize(frames)
	var top := 0.0
	for i in frames:
		var t := float(i) / RATE
		var wave := 0.0
		for note in notes:
			var since := t - float(note[1])
			if since < 0.0:
				continue
			var hz := float(note[0])
			var ring := minf(1.0, since * 400.0) * exp(-since * 7.0)
			wave += ring * (sin(TAU * hz * since) + 0.25 * sin(TAU * hz * 2.0 * since))
		var tail := minf(1.0, (frames - i - 1) / 220.0)
		samples[i] = wave * tail
		top = maxf(top, absf(samples[i]))
	var scale := PEAK / top if top > 0.0 else 0.0
	var pcm := PackedByteArray()
	pcm.resize(frames * 2)
	for i in frames:
		pcm.encode_s16(i * 2, roundi(clampf(samples[i] * scale, -1.0, 1.0) * 32767.0))
	var out := AudioStreamWAV.new()
	out.resource_name = String(kind)
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = RATE
	out.data = pcm
	return out
