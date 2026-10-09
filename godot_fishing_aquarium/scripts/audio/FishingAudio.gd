extends Node
## One owner for music crossfades, continuous reel feedback and fishing cues.

const SFX := {
	"cast": preload("res://assets/audio/sfx/cast.wav"),
	"splash": preload("res://assets/audio/sfx/water_splash.wav"),
	"bite": preload("res://assets/audio/sfx/fish_bite.wav"),
	"caught": preload("res://assets/audio/sfx/fish_caught.wav"),
	"snap": preload("res://assets/audio/sfx/line_snap.wav"),
}
var calm: AudioStreamPlayer
var fight: AudioStreamPlayer
var water: AudioStreamPlayer
var reel: AudioStreamPlayer
var voices: Array[AudioStreamPlayer] = []
var muted := false
var previous_phase := -1
var cue_counts := {}


func _ready() -> void:
	calm = _loop_player("res://assets/audio/composed/harbor_dawn.wav", -22)
	fight = _loop_player("res://assets/audio/composed/fight_pulse.wav", -60)
	water = _loop_player("res://assets/audio/composed/shore_water.wav", -35)
	reel = _loop_player("res://assets/audio/sfx/reel_in.wav", -60)
	reel.stop()
	for index in 6:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		voices.append(voice)


func _loop_player(path: String, volume: float) -> AudioStreamPlayer:
	var stream := (load(path) as AudioStreamWAV).duplicate() as AudioStreamWAV
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = int(stream.get_length() * stream.mix_rate)
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume
	add_child(player)
	player.play()
	return player


func play_cue(key: String, pitch: float = 1.0) -> void:
	if muted or not SFX.has(key):
		return
	for voice in voices:
		if not voice.playing:
			voice.stream = SFX[key]
			voice.volume_db = -10.0
			voice.pitch_scale = pitch
			voice.play()
			cue_counts[key] = int(cue_counts.get(key, 0)) + 1
			return


func update_mix(delta: float, phase: int, menu: bool, aquarium: bool, reeling: bool, tension: float) -> void:
	# Main phase values: none, aiming, casting, waiting, hook, fight, landing.
	if phase != previous_phase and not menu:
		match phase:
			2: play_cue("cast")
			3: play_cue("splash", 0.9)
			4: play_cue("bite")
			5:
				if previous_phase == 4:
					play_cue("cast", 1.35)
	previous_phase = phase
	var battling := not menu and phase >= 4
	var blend := 1.0 - exp(-delta * 3.0)
	calm.volume_db = lerpf(calm.volume_db, -60.0 if muted or battling else -22.0, blend)
	fight.volume_db = lerpf(fight.volume_db, -23.0 if battling and not muted else -60.0, blend)
	water.volume_db = lerpf(water.volume_db, -60.0 if muted else (-38.0 if menu or aquarium else -30.0), blend)
	var winding := reeling and phase == 5 and not menu and not muted
	if winding:
		reel.volume_db = -20.0
		reel.pitch_scale = lerpf(0.75, 1.32, clampf(tension / 110.0, 0, 1))
		if not reel.playing:
			reel.play()
	else:
		reel.stop()


func toggle_mute() -> void:
	muted = not muted
	if muted:
		for player in [calm, fight, water, reel]:
			player.volume_db = -60
		for voice in voices:
			voice.stop()
