extends Node3D
var reel := preload('res://assets/SpinningReel.gd').new()
var pieces=[]
var rod=Node3D.new()
var bob=Node3D.new()
var float_finish: ShaderMaterial
var tip: Marker3D = Marker3D.new()
var line=MeshInstance3D.new()
var straight_line:=CylinderMesh.new()
var cast_line:=ImmediateMesh.new()
var _guide_thread := ImmediateMesh.new()
var _guide_eyes: Array[MeshInstance3D] = []
var _last_thread_bend := INF
var _guide_frames: Array[Transform3D] = []
var _guide_limits := PackedFloat32Array()
var _thread_path := PackedVector3Array()
const GUIDE_WIDTH := .0022
var world
var casting_hand: MeshInstance3D
var _throw_source: WeakRef
# Back load and forward extension, independent of the actual float physics.
var _throw_pose := Vector2.ZERO
var _launch_pose := Vector2.ZERO
var _throw_clock := 0.0
var _throw_phase := ''
const ROD_HOME := Vector3(.29, -.33, -.39)
const CAST_LINE_SECTIONS:=6
const CAST_LINE_SIDES:=5
var _last_exit := Vector3.INF
const THREAD_RADIUS := .00065
# The blank runs along local Y. Both stays terminate inside the winding.
func _guide_frame(radius: float) -> ArrayMesh:
	var frame := SurfaceTool.new()
	frame.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hoop := TorusMesh.new()
	hoop.rings = 24
	hoop.ring_segments = 8
	hoop.outer_radius = radius
	hoop.inner_radius = radius - GUIDE_WIDTH
	frame.append_from(hoop, 0, Transform3D.IDENTITY)
	for side in [-1.0, 1.0]:
		var foot := Vector3(0, -.008, radius+.004)
		var joint := Vector3(side*.6, 0, .8) * (radius-.0011)
		var stay := CylinderMesh.new()
		stay.radial_segments = 8
		stay.rings = 0
		stay.bottom_radius = .0014
		stay.top_radius = .00085
		stay.height = foot.distance_to(joint)
		var axis := Basis(Quaternion(Vector3.UP, (joint-foot).normalized()))
		frame.append_from(stay, 0, Transform3D(axis, (foot+joint)*.5))
	return frame.commit()

func setup(w,cam):
	world=w
	cam.add_child(rod)
	rod.position=ROD_HOME
	var blank_finish: Material = w.material('252f34')
	var wrap_finish: Material = w.material('a37a45')
	if preload('res://maps/Fidelity.gd').photoreal():
		var carbon := ShaderMaterial.new()
		carbon.shader = load('res://maps/photoreal/RodFinish.gdshader')
		var binding := ShaderMaterial.new()
		binding.shader = carbon.shader
		binding.set_shader_parameter('binding', true)
		blank_finish = carbon
		wrap_finish = binding
	for i in 12:
		var g=CylinderMesh.new()
		g.height=.182
		g.bottom_radius=.016-i*.001
		g.top_radius=g.bottom_radius-.001
		var o=w.draw_mesh(rod,g,Vector3(0,0,-.18*i),blank_finish)
		o.rotation.x=-PI/2
		pieces.append(o)
		if i in [2,4,6,8,10,11]:
			var wrap := CylinderMesh.new()
			wrap.height = .022
			wrap.radial_segments = 16
			wrap.top_radius = g.bottom_radius + .0004
			wrap.bottom_radius = wrap.top_radius
			w.draw_mesh(o,wrap,Vector3.ZERO,wrap_finish).layers = 2
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color('889196')
	steel.metallic = .83
	steel.roughness = .23
	for i in [2,4,6,8,10,11]:
		var radius := .021 - float(i)*.001
		var blank := .016 - float(i)*.001
		var eye := Vector3(0,0,-blank-radius-.004)
		var ring: MeshInstance3D = w.draw_mesh(pieces[i], _guide_frame(radius), eye, steel)
		ring.layers = 2
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_guide_eyes.append(ring)
		_guide_limits.append(radius - GUIDE_WIDTH - THREAD_RADIUS)
	reel.name = 'SpinningReel'
	rod.add_child(reel)
	reel.build()
	tip.position.z=-2.08
	rod.add_child(tip)
	casting_hand = _build_casting_hand(w)
	rod.visibility_changed.connect(_drop_hidden_charge)
	add_child(bob)
	bob.hide()
	var float_body := preload('res://assets/StrikeFloat.gd').build()
	bob.add_child(float_body)
	float_finish = float_body.material_override
	straight_line.radial_segments=CAST_LINE_SIDES
	straight_line.rings=0
	line.mesh=straight_line
	line.material_override=w.material('e5d2a6')
	add_child(line)
	line.hide()
	for child in rod.get_children():
		if child is MeshInstance3D: child.layers=2
	line.layers=2
	var thread := MeshInstance3D.new()
	thread.name = 'GuideThread'
	thread.mesh = _guide_thread
	thread.material_override = line.material_override
	thread.layers = 2
	thread.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rod.add_child(thread)

# One untextured mesh for the sleeve, glove and wrapped fingers. They never
# parent the guides or physical tip. Cross-sections authored in metres.
func _grip_loft(builder: SurfaceTool, centres: Array, radii: Array, width_axis: Vector3, tint: Color, sides: int, digit := false, palm := false) -> void:
	if digit or palm:
		var spine := []
		var sizes := []
		for k in centres.size()-1:
			for step in 3:
				var t := float(step)/3.0
				spine.append(centres[k].cubic_interpolate(centres[k+1], centres[maxi(0,k-1)], centres[mini(k+2,centres.size()-1)], t))
				sizes.append(radii[k].lerp(radii[k+1], t))
		spine.append(centres.back())
		sizes.append(radii.back())
		centres = spine
		radii = sizes
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var panels := PackedVector2Array()
	for i in centres.size():
		var centre: Vector3 = centres[i]
		var tangent: Vector3 = (centres[mini(i + 1, centres.size() - 1)] - centres[maxi(i - 1, 0)]).normalized()
		var across := width_axis.slide(tangent).normalized()
		var other := tangent.cross(across)
		var radius: Vector2 = radii[i]
		for j in sides:
			var a := TAU * j / sides
			var u := cos(a)
			var v := sin(a)
			var depth := float(i) / (centres.size()-1)
			var fullness := 1.0
			if digit:
				var groove := minf(absf(depth-.333), absf(depth-.667))
				fullness += .07 * absf(2*u*v) - .095 * exp(-groove*groove*720.0)
			panels.append(Vector2(depth, u) if digit else Vector2(depth-2.0, v) if palm else Vector2(-.5,0))
			points.append(centre + (across * u * radius.x + other * v * radius.y)*fullness)
			normals.append((across * u / radius.x + other * v / radius.y).normalized())
			colours.append(tint.lerp(Color.BLACK, .065 * (1.0 - u)))
	for i in centres.size() - 1:
		for j in sides:
			var a := i * sides + j
			var b := i * sides + (j + 1) % sides
			for v in [a, b + sides, b, a, a + sides, b + sides]:
				builder.set_normal(normals[v])
				builder.set_uv(panels[v])
				builder.set_color(colours[v])
				builder.add_vertex(points[v])
	for cap in [0, centres.size() - 1]:
		var cap_normal: Vector3 = (centres[0] - centres[1] if cap == 0 else centres[cap] - centres[cap - 1]).normalized()
		for j in sides:
			var a := int(cap) * sides + j
			var b := int(cap) * sides + (j + 1) % sides
			builder.set_uv(panels[a])
			builder.set_normal(cap_normal)
			builder.set_color(tint)
			builder.add_vertex(centres[cap])
			builder.add_vertex(points[a if cap == 0 else b])
			builder.add_vertex(points[b if cap == 0 else a])

func _build_casting_hand(w) -> MeshInstance3D:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var jacket := Color('536863')
	var cuff := Color('373f3b')
	var leather := Color('3d423c')
	var fingers := Color('51584d')
	_grip_loft(builder, [Vector3(.081,-.042,.055), Vector3(.114,-.070,.086),
		Vector3(.164,-.117,.130), Vector3(.218,-.175,.197)],
		[Vector2(.033,.029), Vector2(.040,.035), Vector2(.043,.039), Vector2(.051,.045)],
		Vector3.RIGHT, jacket, 12)
	_grip_loft(builder, [Vector3(.067,-.033,.043), Vector3(.082,-.043,.057),
		Vector3(.094,-.052,.068)],
		[Vector2(.026,.023), Vector2(.034,.027), Vector2(.036,.030)],
		Vector3.RIGHT, cuff, 12)
	# Taper the knuckle pad into the thumb saddle rather than ending in a flat cap.
	_grip_loft(builder, [Vector3(.078,-.039,.052), Vector3(.061,-.022,.034),
		Vector3(.046,-.006,.014), Vector3(.039,.000,-.008), Vector3(.035,.001,-.029),
		Vector3(.031,-.001,-.042), Vector3(.028,-.003,-.048)],
		[Vector2(.024,.022),Vector2(.029,.028),Vector2(.029,.031), Vector2(.024,.030),
		Vector2(.019,.026),Vector2(.015,.019),Vector2(.008,.009)],
		Vector3.RIGHT, leather, 24, false, true)
	# Palm on the right of the blank. The index leads, little finger trails.
	for finger in 4:
		var z: float = [-.039,-.018,.002,.021][finger]
		var r: float = [.0107,.0114,.0107,.0092][finger]
		var lead: float = [.029,.027,.025,.023][finger]
		var reach: float = [1.0,1.05,.97,.86][finger]
		_grip_loft(builder, [Vector3(.033,-.009,z+.012), Vector3(.019,-.023,z+.004),
			Vector3(-.003,-.028,z-lead*.2), Vector3(-.021,-.018,z-lead*.5),
			Vector3(-.026,.002,z-lead*.78), Vector3(-.020,.015*reach,z-lead*.95),
			Vector3(-.013,.018*reach,z-lead)],
			[Vector2(r,r), Vector2(r,r*.91), Vector2(r*.96,r*.9),
				Vector2(r*.91,r*.86), Vector2(r*.96,r*.85), Vector2(r*.87,r*.75),
				Vector2(r*.23,r*.24)], Vector3.FORWARD, fingers, 20, true)
	# Opposed thumb runs forward along the top, rather than under the grip.
	_grip_loft(builder, [Vector3(.048,-.008,.017), Vector3(.036,.012,.002),
		Vector3(.017,.026,-.015), Vector3(.003,.029,-.043), Vector3(-.002,.026,-.063),
		Vector3(-.004,.024,-.073), Vector3(-.004,.022,-.076)],
		[Vector2(.012,.010),Vector2(.020,.016),Vector2(.018,.014),Vector2(.014,.012),
		Vector2(.012,.010),Vector2(.008,.007),Vector2(.003,.003)],Vector3.RIGHT,leather,20,true)
	builder.index()
	var finish := StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo = true
	finish.vertex_color_is_srgb = true
	finish.roughness = .91
	var hand: MeshInstance3D = w.draw_mesh(rod, builder.commit(), Vector3(0, 0, -.136), finish)
	hand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if preload('res://maps/Fidelity.gd').photoreal():
		var fabric := ShaderMaterial.new()
		fabric.shader = load('res://maps/photoreal/GripFabric.gdshader')
		hand.material_override = fabric
	hand.name = 'CastingHand'
	return hand

func _drop_hidden_charge() -> void:
	# Lake cancels a held charge before hiding the rod on pause/focus loss.
	# Rest the hidden view model now rather than exposing one stale loaded frame
	# on the next menu click. An already accepted flight only pauses.
	if rod.visible or _throw_phase != 'charge' or _throw_source == null: return
	var f = _throw_source.get_ref()
	if f == null or f.phase != 'idle': return
	_throw_phase = 'idle'
	_throw_pose = Vector2.ZERO
	_launch_pose = Vector2.ZERO
	rod.position = ROD_HOME
	rod.rotation = Vector3(.18, .096, 0)

func _sample_throw(f, travel: float) -> void:
	var phase: String = f.phase
	var time: float = f.timer
	# The charge timer resets on a fresh press; an idle abort retains its clock.
	var previous := 0.0 if phase == 'charge' and _throw_phase != phase else _throw_clock
	var elapsed := clampf(time - previous, 0.0, .04)
	const RETURN_SPEED := 5.7
	match phase:
		'charge':
			if _throw_phase != phase:
				_throw_source = weakref(f)
			_throw_pose.x = maxf(f.power, move_toward(_throw_pose.x, 0.0, RETURN_SPEED * elapsed))
			_throw_pose.y = move_toward(_throw_pose.y, 0.0, RETURN_SPEED * elapsed)
		'flight':
			if _throw_phase != phase:
				_launch_pose = Vector2(maxf(f.power, _throw_pose.x), _throw_pose.y)
			# Start at the exact loaded pose. Drive as the real float departs,
			# then settle before splash. A true short tap still gets a stroke.
			_throw_pose.x = _launch_pose.x * (1.0 - smoothstep(0.0, .345, travel))
			var push := lerpf(_launch_pose.y, .60 + .40 * f.power, smoothstep(.06, .345, travel))
			_throw_pose.y = push * (1.0 - smoothstep(.37, .87, travel))
		'idle':
			# Rejected release, drag or Q: retract, never drive or start a throw.
			_throw_pose = _throw_pose.move_toward(Vector2.ZERO, RETURN_SPEED * elapsed)
		_:
			_throw_pose = Vector2.ZERO
	_throw_phase = phase
	_throw_clock = time

# Render-only damped tip response. Keep the original segment lengths and
# guide contacts; a short surge loads the blank before the hand recovers.
var _flex := 0.0
var _flex_velocity := 0.0
var _last_distance := NAN

func _loaded_bend(state: Dictionary, dt: float) -> float:
	var distance := float(state.get('distance', 0.0))
	var run := 0.0 if is_nan(_last_distance) or dt <= 0 else clampf((distance - _last_distance) / (dt * 3.0), 0.0, 1.0)
	_last_distance = distance
	var load_ratio := clampf(float(state.tension) / 100.0, 0.0, 1.0)
	var target := 1.12 * pow(load_ratio, .78) + .23 * run * smoothstep(.04, .35, load_ratio)
	if dt <= 0.0:
		_flex = target
		_flex_velocity = 0.0
	# Small bounded substeps also keep a long render hitch stable.
	var remaining := minf(dt, .1)
	while remaining > 0.0:
		var h := minf(remaining, 1.0 / 120.0)
		_flex_velocity += (400.0 * (target - _flex) - 23.0 * _flex_velocity) * h
		_flex += _flex_velocity * h
		remaining -= h
	return clampf(_flex, 0.0, 1.32)

func update_gear(f, dt := 0.0):
	reel.set_bail(f.bail_open, dt)
	if dt > 0 and f.phase == 'fight' and f.tech.winding and not f.bail_open:
		reel.wind(dt)
	var bend=0.0
	var cast_heading:=Vector3.ZERO
	var travel:=0.0
	if f.phase=='flight':
		# Follow the actual float, not a second flight clock or a fight input.
		var run: Vector3=(f.target-f.start)*Vector3(1,0,1)
		cast_heading=run.normalized()
		travel=clampf((f.bob-f.start).dot(cast_heading)/maxf(run.length(),.001),0,1)
		var take_up:=smoothstep(.46,.96,travel)
		bend=.18*4.0*take_up*(1.0-take_up)
	_sample_throw(f, travel)
	var back := _throw_pose.x
	var follow := _throw_pose.y
	rod.position = ROD_HOME + Vector3(.027*back-.022*follow, -.016*back+.098*follow, .023*back-.093*follow)
	var pitch := .18 + .91*back - .25*follow
	var yaw := .096
	if f.phase=='fight':
		pitch+=.24*f.tech.grip
		yaw-=f.tech.side*.48
		pitch+=f.tech.lift*.52-(.21 if f.tech.brake else 0.)
		bend=_loaded_bend(f.state, dt)
		pitch+=.12*bend
		yaw-=.09*bend*float(f.state.get('fish_side',0.0))
	else:
		_flex=0.0
		_flex_velocity=0.0
		_last_distance=NAN
	rod.rotation = Vector3(pitch, yaw, .17*back-.24*follow)
	var cursor=Vector3(0,0,.09)
	for i in pieces.size():
		var angle=-bend*pow(i/11.,1.85)
		var segment=Vector3(0,sin(angle),-cos(angle))*.18
		pieces[i].position=cursor+segment*.5
		pieces[i].rotation.x=-PI/2+angle
		cursor+=segment
	tip.position=cursor
	_update_guide_thread(bend)
	bob.visible=f.phase in ['fight','wait','bite','flight']
	line.visible=bob.visible
	if bob.visible:
		bob.position=f.bob
		var surface: float = world.swell_at(f.bob.x, f.bob.z)
		# Only the render anchor rides the swell; bite timing stays in Angling.
		if f.phase == 'flight': surface *= smoothstep(.88, 1.0, travel)
		bob.position.y += surface
		float_finish.set_shader_parameter('water_height', surface)
		if f.phase=='flight': _connect_cast_line(bob.position,cast_heading,travel,f.power)
		else: connect_line(bob.position)
	elif line.mesh==cast_line:
		line.mesh=straight_line
# Only the tiny line on the rod; the existing free span/physical tip are
# unchanged. Camera movement and the whole-rod swing inherit the parent
# transform, so straight charge/rest frames never rebuild these vertices.
func _update_guide_thread(bend: float) -> void:
	var exit := reel.line_exit()
	if bend == _last_thread_bend and exit == _last_exit: return
	_last_exit = exit
	if bend != _last_thread_bend:
		_last_thread_bend = bend
		_guide_frames.clear()
		for eye in _guide_eyes:
			var segment := eye.get_parent() as Node3D
			_guide_frames.append(segment.transform * eye.transform)
		_thread_path.resize(_guide_frames.size() + 2)
	_thread_path[0] = exit
	_thread_path[-1] = tip.position
	for i in _guide_frames.size():
		_thread_path[i+1] = _guide_frames[i].origin
	# Project adjacent spans onto each eye plane, then clamp to its clear bore.
	# A return sweep lets the tip bend affect earlier contacts as well.
	for direction in [1, -1]:
		for j in _guide_frames.size():
			var i: int = j if direction == 1 else _guide_frames.size()-1-j
			var frame := _guide_frames[i]
			var a := frame.inverse() * _thread_path[i]
			var b := frame.inverse() * _thread_path[i+2]
			var cross_point := a.lerp(b, clampf(a.y / (a.y - b.y), 0.0, 1.0)) if not is_equal_approx(a.y, b.y) else Vector3.ZERO
			cross_point.y = 0.0
			_thread_path[i+1] = frame * cross_point.limit_length(_guide_limits[i])
	var knots := _thread_path
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	for i in knots.size():
		var tangent := (knots[mini(i + 1, knots.size() - 1)] - knots[maxi(i - 1, 0)]).normalized()
		var right := Vector3.RIGHT.slide(tangent).normalized()
		var across := tangent.cross(right)
		for j in CAST_LINE_SIDES:
			var a := TAU * j / CAST_LINE_SIDES
			var normal := right * cos(a) + across * sin(a)
			positions.append(knots[i] + normal * THREAD_RADIUS)
			normals.append(normal)
	_guide_thread.clear_surfaces()
	_guide_thread.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in knots.size() - 1:
		for j in CAST_LINE_SIDES:
			var a := i * CAST_LINE_SIDES + j
			var b := i * CAST_LINE_SIDES + (j + 1) % CAST_LINE_SIDES
			for v in [a, b + CAST_LINE_SIDES, b, a, a + CAST_LINE_SIDES, b + CAST_LINE_SIDES]:
				_guide_thread.surface_set_normal(normals[v])
				_guide_thread.surface_add_vertex(positions[v])
	_guide_thread.surface_end()

func _connect_cast_line(end: Vector3, heading: Vector3, travel: float, power: float) -> void:
	var start:=tip.global_position
	var chord:=end-start
	# The stock float starts at the eye, behind the tip. Let the line emerge
	# at zero width just beyond the tip instead of drawing it backward.
	var forward:=chord.dot(heading)
	if forward<=.02:
		line.hide()
		return
	var opening:=smoothstep(.02,.85,forward)
	var give:=smoothstep(.06,.33,travel)*(1.0-smoothstep(.46,.96,travel))
	var sag:=minf((.32+.58*power)*give*opening,.8*maxf(0.0,minf(start.y,end.y)))
	if sag==0.0 and opening==1.0:
		connect_line(end)
		return
	# Both ends stay on the real tip/float. World-down bow does not move
	# the line backward in plan view or take an above-water chord below the water surface.
	var side:=chord.cross(Vector3.UP).normalized()
	var positions:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var world_to_local:=global_transform.affine_inverse()
	var normal_to_local:=global_basis.transposed()
	for i in (CAST_LINE_SECTIONS+1):
		var u:=float(i)/CAST_LINE_SECTIONS
		var centre:=start+chord*u+Vector3.DOWN*(4.0*sag*u*(1.0-u))
		var tangent:=(chord+Vector3.DOWN*(4.0*sag*(1.0-2.0*u))).normalized()
		var across:=tangent.cross(side)
		for j in CAST_LINE_SIDES:
			var a:=TAU*j/CAST_LINE_SIDES
			var normal:=side*cos(a)+across*sin(a)
			positions.append(world_to_local*(centre+normal*(.0015*opening)))
			normals.append((normal_to_local*normal).normalized())
	cast_line.clear_surfaces()
	cast_line.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in CAST_LINE_SECTIONS:
		for j in CAST_LINE_SIDES:
			var a:=i*CAST_LINE_SIDES+j
			var b:=i*CAST_LINE_SIDES+(j+1)%CAST_LINE_SIDES
			for v in [a,b+CAST_LINE_SIDES,b,a,a+CAST_LINE_SIDES,b+CAST_LINE_SIDES]:
				cast_line.surface_set_normal(normals[v])
				cast_line.surface_add_vertex(positions[v])
	cast_line.surface_end()
	if line.mesh!=cast_line:
		line.transform=Transform3D.IDENTITY
		line.mesh=cast_line
	line.show()
func connect_line(end):
	if line.mesh!=straight_line: line.mesh=straight_line
	line.show()
	var delta=tip.global_position-end
	line.position=end+delta*.5
	line.basis=Basis(Quaternion(Vector3.UP,delta.normalized())).scaled_local(Vector3(.003,delta.length()*.5,.003))
func fish(parent,i,cm:=0.0,appearance_seed:=0):
	var o=preload('res://Specimen.gd').new()
	parent.add_child(o)
	o.setup(i,cm,appearance_seed)
	return o
