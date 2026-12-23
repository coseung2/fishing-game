extends RefCounted
## What tells of a bite on a rod left on its stand. The game never says it in
## words: a rod only nods and its float only dips, and the rest is as good as
## the thing fitted to it.
## - none: nothing. Watch the tip.
## - bell: a brass bell on the tip. It rings when the fish shakes the rod, and
##   is heard only from near by.
## - alarm: an electric one on the front post, beeping for every bit of line
##   drawn over its wheel, with a lamp that stays lit a moment. It carries.
## - wireless: the same with an aerial and a receiver in the pocket, heard
##   however far one has walked.
const Props := preload('res://assets/Props.gd')
const Finish := preload('res://assets/TackleFinish.gd')
const MODEL := 'res://assets/photoreal/tackle/alarm.glb'
const NONE := 'none'
const BELL := 'bell'
const ALARM := 'alarm'
const WIRELESS := 'wireless'
const ORDER := [NONE, BELL, ALARM, WIRELESS]
const TITLES := {NONE: '맨 초릿대', BELL: '작은 방울', ALARM: '전자 경보기', WIRELESS: '무선 경보기'}
## Line over the wheel per beep (m), and how long the lamp stays lit (s).
const PER_BEEP := .055
const LIT := 2.4
## Each rod has its own note, so an ear knows which one it is.
const NOTES := [.89, 1.0, 1.19]
const LAMPS := ['ff3b22', '37d65a', '3aa0ff']


static func next(kind: String) -> String:
	return ORDER[(ORDER.find(kind) + 1) % ORDER.size()]


## The housing on the front post (tools/tackle/make_reel_rod.py): a wheel in
## the notch, a glossy face with slots and dials, and a lens in each ear.
static func build(slot: int) -> Node3D:
	var n := Node3D.new()
	n.name = 'BiteAlarm'
	var made: Node3D = (load(MODEL) as PackedScene).instantiate()
	Finish.dress(made)
	n.add_child(made)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(LAMPS[slot]).darkened(.35)
	glass.roughness = .18
	glass.emission_enabled = true
	glass.emission = Color(LAMPS[slot])
	glass.emission_energy_multiplier = 0.0
	# On both ears, where the rod lying between them does not hide it.
	(made.find_child('Lamp', true, false) as MeshInstance3D).material_override = glass
	var glow := OmniLight3D.new()
	glow.position = Vector3(0, -.01, .05)
	glow.light_color = Color(LAMPS[slot])
	glow.omni_range = 1.1
	glow.light_energy = 0.0
	glow.visible = false
	n.add_child(glow)
	var aerial: Node3D = made.find_child('Aerial', true, false)
	n.set_meta('glass', glass)
	n.set_meta('glow', glow)
	n.set_meta('aerial', aerial)
	return n


static func light(alarm: Node3D, much: float) -> void:
	alarm.get_meta('glass').emission_energy_multiplier = 3.2 * much
	var glow: OmniLight3D = alarm.get_meta('glow')
	glow.visible = much > .01
	glow.light_energy = .12 * much
