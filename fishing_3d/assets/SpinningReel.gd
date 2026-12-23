extends Node3D
## The spinning reel (tools/tackle/make_reel_rod.py), hung under the rod's
## seat: its body, and on their own axles the spool, the rotor with its bail
## and the crank. Rod-local, the rod along -Z.
const Finish := preload('res://assets/TackleFinish.gd')
const MODEL := 'res://assets/photoreal/tackle/reel.glb'

var crank: MeshInstance3D
var rotor: MeshInstance3D
var bail: MeshInstance3D
var bail_progress := 0.0
const ROLLER := Vector3(-46,-76,-309)

func set_bail(open: bool, dt: float) -> void:
	var goal := 1.0 if open else 0.0
	if bail_progress == goal: return
	bail_progress = move_toward(bail_progress, goal, dt / .15) if dt > 0 else goal
	bail.rotation.x = -1.48 * smoothstep(0.0, 1.0, bail_progress)

func line_exit() -> Vector3:
	var roller := rotor.transform * (bail.transform * (ROLLER*.001 - rotor.position + Vector3(0,0,-.003)))
	# With the wire flipped away, line peels from the spool lip instead.
	var lip := spool.position + Vector3(0,-.038,-.303)
	# A straight blend cuts through the spool when the roller is underneath it.
	var weight := smoothstep(0.0, .55, bail_progress)
	if weight == 0.0: return roller
	if weight == 1.0: return lip
	var radial := Vector2(roller.x, roller.y + .076)
	var angle := lerp_angle(radial.angle(), PI * .5, weight)
	var xy := Vector2.from_angle(angle) * lerpf(radial.length(), .038, weight)
	return Vector3(xy.x, xy.y - .076, lerpf(roller.z, lip.z, weight))

var spool: MeshInstance3D
var turns := 0.0

func wind(dt: float) -> void:
	turns = fposmod(turns + dt * 1.25, 5.0)
	crank.rotation.x = turns * TAU
	rotor.rotation.z = -turns * TAU * 5.2
	# One out-and-back stroke per 2.5 crank turns; no discontinuity at wrap.
	spool.position.z = -.003 * (1.0 - cos(turns * TAU / 2.5))

func build() -> void:
	var made: Node3D = (load(MODEL) as PackedScene).instantiate()
	Finish.dress(made)
	for id in ['Body', 'Spool', 'Rotor', 'Bail', 'Crank']:
		var part: MeshInstance3D = made.find_child(id, true, false)
		var at := part.transform
		part.owner = null
		part.get_parent().remove_child(part)
		add_child(part)
		part.transform = at
		part.layers = 2
		# Its own shadow falls on it in specks at arm's length.
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made.free()
	spool = get_node('Spool')
	rotor = get_node('Rotor')
	bail = get_node('Bail')
	crank = get_node('Crank')
	bail.reparent(rotor, false)
	bail.position = Vector3.ZERO
	var knob := _load_knob()
	if knob != null:
		crank.add_child(knob)
		knob.position = Vector3(-.071,-.042,.037)
		knob.rotation.z = PI/2

# Bob exports its +Z profile as glTF +Y. Rotate onto the port crank axle.
func _load_knob() -> Node3D:
	if not preload('res://maps/Fidelity.gd').photoreal(): return null
	var style := str(ProjectSettings.get_setting('tackle/reel/knob', 'river'))
	if not style.is_valid_identifier(): return null
	var path := 'res://assets/photoreal/reel/%s.glb' % style
	if not ResourceLoader.exists(path): return null
	var scene := load(path) as PackedScene
	if scene == null: return null
	var knob := scene.instantiate() as Node3D
	knob.name = 'BobKnob'
	for part in knob.find_children('*', 'MeshInstance3D', true, false):
		part.layers = 2
	return knob
