extends RefCounted
## 요요 릴의 소리. 녹음이나 외부 샘플 없이 이 코드가 파형을 만든다
## (TackleSounds와 같은 PcmClip 경로).
## - spring: 물고기가 물어 용수철이 튀는 소리. 짧은 금속성 튕김과 진동이
##   잦아든다. 가지마다 높이를 조금씩 달리해 소리로도 자리를 가른다.
## - set: 가지에 고리를 걸 때의 고리와 노끈 딸깍.
## - snap: 큰 가아가 줄을 끊을 때의 날카로운 끊김과 되튀는 줄.
## - empty: 릴을 걷거나 빈 바늘을 확인할 때의 마른 딸깍.

const RATE := 22050
const PcmClip := preload("res://scripts/audio/PcmClip.gd")
const SPRING := &"spring"
const SET := &"set"
const SNAP := &"snap"
const EMPTY := &"empty"
## kind -> [가장 큰 샘플(전체 크기 대비), 길이(초)]
const SHAPE := {
	SPRING: [0.56, 0.8],
	SET: [0.34, 0.16],
	SNAP: [0.62, 0.42],
	EMPTY: [0.3, 0.14],
}
static var _clips := {}


## 소리의 파형. 없는 종류는 null.
static func clip(kind: StringName) -> AudioStreamWAV:
	if not SHAPE.has(kind):
		return null
	if not _clips.has(kind):
		_clips[kind] = _make(kind)
	return _clips[kind]


static func _make(kind: StringName) -> AudioStreamWAV:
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
			SPRING:
				# 튀는 첫 소리: 짧은 쇠 부딪힘.
				var click := noise * exp(-t * 520.0)
				# 이어지는 용수철: 진동수가 흔들리며 잦아드는 고른음과 그 부분음,
				# 그리고 코일이 떨리는 듯한 빠른 흔들림.
				var wob := sin(TAU * 5.5 * t + 1.3 * sin(TAU * 21.0 * t)) * exp(-t * 2.6)
				var hz := 360.0 + 115.0 * wob + 32.0 * sin(TAU * 3.8 * t)
				var ring := exp(-t * 5.2) * minf(1.0, t * 260.0)
				var rattle := 0.55 + 0.45 * sin(TAU * (34.0 + 18.0 * u) * t)
				low = lerpf(low, noise, 0.32)
				wave = click * 0.9 + ring * (
					sin(TAU * hz * t)
					+ 0.42 * sin(TAU * hz * 2.74 * t) * exp(-t * 2.8)
					+ 0.22 * sin(TAU * hz * 5.31 * t) * exp(-t * 7.0)
					+ 0.3 * low * rattle * exp(-t * 2.0)
				)
			SET:
				# 고리가 가지에 닿는 딸깍과 노끈이 당겨지는 짧은 마찰.
				low = lerpf(low, noise, 0.45)
				wave = (sin(TAU * 1680.0 * t) * exp(-t * 190.0) + 0.7 * low * exp(-t * 150.0)
					+ 0.35 * sin(TAU * (520.0 + 180.0 * u) * t) * exp(-t * 70.0))
			SNAP:
				# 날카롭게 끊긴 뒤 떨리는 줄이 내려앉는다.
				var after := maxf(0.0, t)
				var hz := lerpf(980.0, 390.0, u)
				low = lerpf(low, noise, 0.55)
				wave = noise * exp(-t * 760.0) * 1.2 + exp(-t * 11.0) * (
					sin(TAU * hz * t) + 0.36 * sin(TAU * hz * 2.03 * t) * exp(-t * 5.0))
				wave += 0.4 * low * exp(-after * 36.0) * (.5 + .5 * sin(TAU * 46.0 * after))
			EMPTY:
				# 마른 나무와 노끈에 닿는 작은 소리.
				low = lerpf(low, noise, 0.38)
				wave = sin(TAU * 760.0 * t) * exp(-t * 130.0) * 0.7 + low * exp(-t * 90.0) * 0.8
		var edge := minf(1.0, t * 2000.0) * minf(1.0, (frames - i - 1) / 60.0)
		samples[i] = wave * edge
	return PcmClip.make(kind, samples, peak, RATE)
