extends RefCounted
## The shared last step of the game's made-in-code sounds: scale the samples so
## the loudest one is `peak` of full scale, then store them as a mono 16-bit
## clip that plays once. CatchChime and TackleSounds both end here, so the
## scaling and clamping rules live in one place.


static func make(kind: StringName, samples: PackedFloat32Array, peak: float, rate: int) -> AudioStreamWAV:
	var top := 0.0
	for sample in samples:
		top = maxf(top, absf(sample))
	var scale := peak / top if top > 0.0 else 0.0
	var pcm := PackedByteArray()
	pcm.resize(samples.size() * 2)
	for i in samples.size():
		pcm.encode_s16(i * 2, roundi(clampf(samples[i] * scale, -1.0, 1.0) * 32767.0))
	var out := AudioStreamWAV.new()
	out.resource_name = String(kind)
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = rate
	out.data = pcm
	return out
