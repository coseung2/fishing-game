extends RefCounted
## Each piece of tackle on its own, a model to itself at true size: what the
## tackle page shows large and what its list is pictured from.

const Props := preload("res://assets/Props.gd")
const Finish := preload("res://assets/TackleFinish.gd")
const Rod := preload("res://assets/FishingRod.gd")
const Reel := preload("res://assets/SpinningReel.gd")
const HookRig := preload("res://assets/HookRig.gd")
const HookBait := preload("res://assets/HookBait.gd")
const RodStand := preload("res://assets/RodStand.gd")
const BiteAlarm := preload("res://assets/BiteAlarm.gd")
const StrikeFloat := preload("res://assets/StrikeFloat.gd")
const Lure := preload("res://assets/SpinnerLure.gd")
## By piece: where the eye stands from its middle, and its lean (rad).
const LOOKS := {
	&"all": [Vector3(3, .25, .12), -.80],
	&"rod": [Vector3(3, .25, .12), -.80],
	&"reel": [Vector3(-1.9, .55, -1.35), 0.0],
	&"line": [Vector3(1.9, .55, 1.0), 0.0],
	&"leader": [Vector3(0, 1.7, 1.0), 0.0],
	&"hook": [Vector3(.10, 1.5, .45), -.5],
	&"rig": [Vector3(1.0, .22, 2.0), -.30],
	&"bait": [Vector3(.10, 1.5, .6), -.5],
	&"alarm": [Vector3(.9, .42, 2.0), 0.0],
}


## state: rig, hook size, alarm, the leader's wear, bait and whether the line
## is the stronger one. fish makes the bait fish (Tackle.fish and its row).
static func build(id: StringName, state: Dictionary, fish: Callable) -> Node3D:
	var one := Node3D.new()
	one.name = String(id).capitalize()
	match id:
		&"rod": one.add_child(_apart())
		&"all":
			one.add_child(_rod())
			one.add_child(_reel())
		&"reel": one.add_child(_reel())
		&"line": 
			var spool := _spool(state.strong)
			spool.rotation.y = -.12
			one.add_child(spool)
		&"leader": one.add_child(_wire_leader() if state.get("wire", false) else _hank(state.worn))
		&"hook": one.add_child(HookRig.build(state.hook))
		&"rig":
			if state.rig == "lure":
				var spoon := Lure.new()
				one.add_child(spoon)
				spoon.rotation = Vector3(0, -PI * .5, 0)
			elif state.rig == "wakasagi": one.add_child(_string(state.get("bold", 1.0)))
			elif state.rig == "gyeonji":
				var gj: Node3D = load("res://assets/photoreal/gyeonji/GyeonjiRod.tscn").instantiate()
				one.add_child(gj)
			else:
				var body := StrikeFloat.build()
				(body.material_override as ShaderMaterial).set_shader_parameter(&"water_height", -1000.0)
				one.add_child(body)
		&"bait": one.add_child(HookBait.build("lure" if state.rig == "lure" else state.bait, state.hook, fish))
		&"alarm":
			if state.alarm in [BiteAlarm.ALARM, BiteAlarm.WIRELESS]:
				var alarm := BiteAlarm.build(0)
				alarm.get_meta("aerial").visible = state.alarm == BiteAlarm.WIRELESS
				BiteAlarm.light(alarm, .25)
				(alarm.get_meta("glow") as Light3D).visible = false
				one.add_child(alarm)
			else: one.add_child(RodStand.bell())
	for part: GeometryInstance3D in one.find_children("*", "GeometryInstance3D", true, false): part.layers = 1
	# It turns about its own middle.
	var box := bounds(one, Basis.IDENTITY)
	for child: Node3D in one.get_children(): child.position -= box.get_center()
	return one


## The box round a piece, as seen by an eye whose inverse turn is given.
static func bounds(item: Node3D, base: Basis) -> AABB:
	var least := Vector3.INF
	var most := -Vector3.INF
	for part: MeshInstance3D in item.find_children("*", "MeshInstance3D", true, false):
		if not part.visible or part.mesh == null: continue
		var way := part.transform
		var up: Node = part.get_parent()
		while up != item and up is Node3D:
			if not up.visible: break
			way = up.transform * way
			up = up.get_parent()
		if up != item: continue
		var box := part.mesh.get_aabb()
		for i in 8:
			var at: Vector3 = base * (way * box.get_endpoint(i))
			least = least.min(at)
			most = most.max(at)
	return AABB(least, most - least) if is_finite(least.x) else AABB()


## A two-metre rod drawn whole is a hair; its blank is shown a third thicker.
static func _rod() -> Node3D:
	var rod := Rod.build()
	for piece in rod.get_children():
		if piece is MeshInstance3D: piece.scale = Vector3(1.35, 1, 1.35)
	return rod


## The rod as it is carried: its two halves side by side, so that the grip,
## the guides and the lacquer can be seen at twice the size.
static func _apart() -> Node3D:
	var rod := _rod()
	for piece in rod.get_children():
		if not piece is MeshInstance3D: continue
		var along: int = roundi(-piece.position.z / Rod.LENGTH)
		if along >= 6: piece.position += Vector3(0, .085, .93)
		if along == 5 or along == 6:
			var r := Rod.radius(.99)
			var sleeve = Props.lathe(piece, Vector3.ZERO, [Vector2(r, 0), Vector2(r + .0009, .0006), Vector2(r + .0009, .0174), Vector2(r, .018)], Finish.of("gold"), 32)
			sleeve.position.y = .072 if along == 5 else -.090
	return rod


static func _reel() -> Node3D:
	var reel := Reel.new()
	reel.build()
	return reel


## Sets an orthogonal eye so that the whole of a piece is in the picture:
## room is the part of the width and height it may fill, low how far below
## the picture's middle its own middle comes (as part of the height).
static func frame(eye: Camera3D, item: Node3D, id: StringName, aspect: float, room: Vector2, low := 0.0) -> void:
	var look: Array = LOOKS[id]
	eye.look_at_from_position(look[0], Vector3.ZERO)
	eye.rotate_object_local(Vector3.BACK, look[1])
	var box := bounds(item, eye.basis.inverse())
	if box.size == Vector3.ZERO: return
	var wide := box.size
	var most := box.end
	var middle := box.get_center()
	eye.size = maxf(maxf(wide.y / room.y, wide.x / (room.x * aspect)), .004)
	middle.y += low * eye.size
	eye.position = eye.basis * Vector3(middle.x, middle.y, most.z + 1.0)
	eye.near = .01
	eye.far = 1.5 + wide.z


## The light a piece is shown in, and the sky it mirrors.
static func studio(view: SubViewport) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	var dome := Sky.new()
	var scan := PanoramaSkyMaterial.new()
	scan.panorama = load("res://assets/photoreal/sky_kloofendal_38d_partly_cloudy_puresky.hdr")
	dome.sky_material = scan
	dome.radiance_size = Sky.RADIANCE_SIZE_512
	env.sky = dome
	env.sky_rotation = Vector3(0, 2.2, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = .55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.15
	var world := WorldEnvironment.new()
	world.environment = env
	view.add_child(world)
	for lamp: Array in [[Vector3(-46, 62, 0), 2.1, "fff1dc"], [Vector3(-14, -118, 0), 1.0, "cfe0ff"], [Vector3(28, 172, 0), .5, "ffffff"]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = lamp[0]
		sun.light_energy = lamp[1]
		sun.light_color = Color(lamp[2])
		sun.light_angular_distance = 1.2
		view.add_child(sun)


## A filled spool of line as it comes from the shop.
static func _spool(strong: bool) -> Node3D:
	var made := Node3D.new()
	var shell: Material = Finish.of("body")
	var rim: Material = Finish.of("gold" if strong else "metal")
	var turned := Vector3(PI * .5, 0, 0)
	for side in [-1.0, 1.0]:
		# Flange, its rolled edge, and the hub's step.
		var face := Node3D.new()
		made.add_child(face)
		face.rotation = turned if side > 0.0 else -turned
		Props.lathe(face, Vector3(0, .0105, 0), [Vector2(.0240, 0), Vector2(.0288, 0), Vector2(.0296, .0008), Vector2(.0294, .0020), Vector2(.0284, .0030), Vector2(.0262, .0026), Vector2(.0136, .0026), Vector2(.0128, .0034), Vector2(.0120, .0044), Vector2(.0095, .0042)], shell, 80)
		Props.lathe(face, Vector3(0, .0105, 0), [Vector2(.0241, .0024), Vector2(.0238, .0030), Vector2(.0228, .0030), Vector2(.0225, .0024)], rim, 80)
		Props.lathe(face, Vector3(0, .0105, 0), [Vector2(.0095, .0042), Vector2(.0078, .0046), Vector2(.0070, .0040), Vector2(.0070, -.0106)], rim, 64)
	var wound := []
	var lays := 22
	for i in lays * 8 + 1:
		var u := i / float(lays * 8)
		wound.append(Vector2(.0252 - .0011 * pow(absf(u * 2.0 - 1.0), 3.0) + .00062 * absf(sin(PI * u * lays)), lerpf(-.0104, .0104, u)))
	var pack := Node3D.new()
	made.add_child(pack)
	pack.rotation = turned
	var thread := StandardMaterial3D.new()
	thread.albedo_color = Color("5f7d4c") if strong else Color("a9b795")
	thread.roughness = .30
	thread.clearcoat_enabled = true
	thread.clearcoat = .7
	thread.clearcoat_roughness = .15
	Props.lathe(pack, Vector3.ZERO, wound, thread, 96)
	return made


## The branched rig: three small hooks on short arms off one line, a bead at
## each knot, a swivel's eye above and a lead at the foot. Its arms are drawn
## together as they lie in the packet. At true size its line would be a hair in
## the picture, so line and hooks are half as thick and large again, and the
## line thicker still (bold) in the small picture of the list.
const STRING_LARGER := 1.5
static func _string(bold := 1.0) -> Node3D:
	var made := Node3D.new()
	var clear: StandardMaterial3D = Props.finish("f1ead2", .20, 0.0).duplicate()
	clear.clearcoat_enabled = true
	clear.clearcoat = .8
	clear.clearcoat_roughness = .06
	clear.rim_enabled = true
	clear.rim = .5
	var main := []
	for i in 41:
		var u := i / 40.0
		main.append(Vector3(.0011 * sin(u * 9.0), lerpf(.024, -.024, u), .0006 * sin(u * 5.0)))
	Props.bar(made, main, .00028 * STRING_LARGER * bold, clear, 10)
	var metal: Material = Finish.of("metal")
	var eye := Node3D.new()
	made.add_child(eye)
	eye.position = Vector3(main[0].x, .0254, main[0].z)
	var round_eye := []
	for i in 25: round_eye.append(Vector3(cos(TAU * i / 24.0), sin(TAU * i / 24.0), 0) * .0014)
	Props.bar(eye, round_eye, .00034, metal, 10)
	# The lead: a drop, its loop drawn into the neck.
	Props.lathe(made, Vector3(main[-1].x, -.0338, main[-1].z), [Vector2(0, 0), Vector2(.0013, .0003), Vector2(.0024, .0014), Vector2(.0028, .0030),
		Vector2(.0024, .0050), Vector2(.0014, .0074), Vector2(.0008, .0088), Vector2(.0006, .0098), Vector2(0, .0100)], metal, 40)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color("c8341f")
	glass.roughness = .12
	glass.clearcoat_enabled = true
	glass.clearcoat = 1.0
	glass.clearcoat_roughness = .04
	for k in 3:
		var side := 1.0 if k % 2 == 0 else -1.0
		var knot: Vector3 = main[8 + k * 12]
		Props.lathe(made, knot - Vector3(0, .0008, 0), [Vector2(.00026, 0), Vector2(.0007, .0001), Vector2(.0010, .0005), Vector2(.0010, .0011), Vector2(.0007, .0015), Vector2(.00026, .0016)], glass, 32)
		var hook := HookRig.build(3)
		made.add_child(hook)
		# It hangs from the end of its arm, point outward.
		hook.basis = Basis(Vector3(side, 0, 0), Vector3(0, 0, side), Vector3(0, -1, 0)).rotated(Vector3.BACK, side * .20).scaled(Vector3.ONE * STRING_LARGER)
		hook.position = knot + Vector3(side * .0078, -.0030, .0004)
		var arm := []
		for i in 17:
			var u := i / 16.0
			arm.append(knot.lerp(hook.position, u) + Vector3(0, .0016 * sin(PI * u), 0))
		Props.bar(made, arm, .00022 * STRING_LARGER * bold, clear, 8)
	return made


## A hank of leader, wound by hand and tied with its own end.
static func _hank(worn: float) -> Node3D:
	var made := Node3D.new()
	var clear: StandardMaterial3D = Props.finish("d9dfd8", .16, 0.0).duplicate()
	clear.albedo_color = Color("d9dfd8").lerp(Color("9c7f58"), smoothstep(.1, 1.0, worn))
	clear.clearcoat_enabled = true
	clear.clearcoat = .8
	clear.clearcoat_roughness = .06
	clear.rim_enabled = true
	clear.rim = .5
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var coil := []
	var from := Vector2(.032, .029)
	var to := from
	for i in 12 * 48 + 1:
		if i % 48 == 0:
			from = to
			to = Vector2(.032, .029) + Vector2(rng.randf_range(-.0016, .0016), rng.randf_range(-.0016, .0016))
		var wide := from.lerp(to, (i % 48) / 48.0)
		var a := TAU * i / 48.0
		coil.append(Vector3(cos(a) * wide.x, i * .000009 + .0009 * sin(a * 2.3 + i * .004), sin(a) * wide.y))
	Props.bar(made, coil, .00026, clear, 8)
	var tied := []
	for i in 9 * 20 + 1:
		var a := TAU * i / 20.0
		# Nine close turns round the strands.
		tied.append(Vector3(.032 + cos(a) * .0024, .0026 + sin(a) * .0031, (i / 20.0 - 4.5) * .00056))
	Props.bar(made, tied, .00026, clear, 8)
	return made


## The wire leader: the same small coil, but thin bright steel rather than
## nylon, and it never takes tooth wear.
static func _wire_leader() -> Node3D:
	var made := _hank(0.0)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color("c4ced4")
	steel.metallic = .82
	steel.roughness = .24
	for part: MeshInstance3D in made.find_children("*", "MeshInstance3D", true, false):
		part.material_override = steel
	return made
