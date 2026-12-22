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


## The housing round the front fork: a rounded body with a wheel in the
## notch, a dial, rows of sound holes and a domed lamp.
static func build(slot: int) -> Node3D:
	var n := Node3D.new()
	n.name = 'BiteAlarm'
	var shell = Props.finish('24282a', .62)
	var trim = Props.finish('8d9497', .32, .8)
	var dark = Props.finish('0c0d0d', .9)
	Props.rounded(n, Vector3(0, -.030, 0), Vector3(.050, .058, .024), .008, shell)
	for side in [-1.0, 1.0]:
		Props.rounded(n, Vector3(side * .0205, .008, 0), Vector3(.0145, .034, .022), .005, shell)
	Props.lathe(n, Vector3(-.0135, .0005, 0), [Vector2(0, 0), Vector2(.0052, 0), Vector2(.0040, .0135), Vector2(.0052, .027), Vector2(0, .027)], trim, 18, Vector3(0, 0, -PI / 2))
	for row in 3:
		for hole in 4:
			Props.lathe(n, Vector3(-.0105 + hole * .007, -.030 - row * .0065, .0118), [Vector2(0, 0), Vector2(.0016, 0), Vector2(.0016, .0006), Vector2(0, .0006)], dark, 10, Vector3(PI / 2, 0, 0))
	Props.lathe(n, Vector3(.0245, -.036, 0), [Vector2(0, 0), Vector2(.0075, 0), Vector2(.0080, .004), Vector2(.0066, .007), Vector2(0, .0074)], trim, 22, Vector3(0, 0, -PI / 2))
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(LAMPS[slot]).darkened(.35)
	glass.roughness = .18
	glass.emission_enabled = true
	glass.emission = Color(LAMPS[slot])
	glass.emission_energy_multiplier = 0.0
	# On both ears, where the rod lying between them does not hide it.
	for side in [-1.0, 1.0]:
		Props.lathe(n, Vector3(side * .0205, .013, .0100), [Vector2(.0050, 0), Vector2(.0048, .0020), Vector2(.0034, .0042), Vector2(0, .0052)], glass, 20, Vector3(PI / 2, 0, 0))
	var glow := OmniLight3D.new()
	glow.position = Vector3(0, -.01, .05)
	glow.light_color = Color(LAMPS[slot])
	glow.omni_range = 1.1
	glow.light_energy = 0.0
	glow.visible = false
	n.add_child(glow)
	var aerial := Node3D.new()
	n.add_child(aerial)
	Props.bar(aerial, [Vector3(.019, .020, -.004), Vector3(.0195, .06, -.004), Vector3(.021, .105, -.004)], .0014, dark, 8)
	Props.lathe(aerial, Vector3(.021, .103, -.004), [Vector2(0, 0), Vector2(.0026, .001), Vector2(.0026, .006), Vector2(0, .008)], dark, 12)
	n.set_meta('glass', glass)
	n.set_meta('glow', glow)
	n.set_meta('aerial', aerial)
	return n


static func light(alarm: Node3D, much: float) -> void:
	alarm.get_meta('glass').emission_energy_multiplier = 9.0 * much
	var glow: OmniLight3D = alarm.get_meta('glow')
	glow.visible = much > .01
	glow.light_energy = .12 * much
