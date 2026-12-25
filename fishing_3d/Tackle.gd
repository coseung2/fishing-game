extends Node3D
const Teeth := preload('res://scripts/fishing/Teeth.gd')
var reel := preload('res://assets/SpinningReel.gd').new()
var pieces=[]
var rod=Node3D.new()
var bob=Node3D.new()
var _lying:=0.0
const Chemlight := preload('res://assets/Chemlight.gd')
const FLOAT_TOP := 0.203 + .017
var _tip_light: Node3D
var _float_light: Node3D
var _dark := 0.0
var float_finish: ShaderMaterial
var _float: MeshInstance3D
var lure := preload('res://assets/SpinnerLure.gd').new()
var tip: Marker3D = Marker3D.new()
var line=MeshInstance3D.new()
var straight_line:=CylinderMesh.new()
var cast_line:=ImmediateMesh.new()
var _guide_thread := ImmediateMesh.new()
var _guide_eyes: Array[Node3D] = []
var _last_thread_bend := INF
var _guide_frames: Array[Transform3D] = []
var _guide_limits := PackedFloat32Array()
var _thread_path := PackedVector3Array()
const Rod := preload('res://assets/FishingRod.gd')
## The first length of the blank that casts a shadow.
const CASTS := 3
var world
const Hands := preload('res://assets/AnglerHands.gd')
const Cast := preload('res://Angling.gd')
var hands: Hands
var _on_crank := 1.0
var _throw_source: WeakRef
# How far the rod is drawn back: 0 at rest, 1 over the shoulder.
var _throw_pose := 0.0
var _launch_pose := 0.0
var _arm_back := 0.0
var _arm_out := 0.0
var _throw_clock := 0.0
var _throw_phase := ''
const ROD_HOME := Vector3(.275, -.295, -.42)
const HOME_TURN := Vector3(.18, .096, 0)
## A cast is drawn by the hand, in the eye's space: up past the face, over the
## shoulder and back beside the ear, then forward at the arm's full reach.
const HAND_ON_ROD := Vector3(0, 0, Hands.GRIP_AT)
const HAND_UP := Vector3(.300, .070, -.52)
const HAND_BACK := Vector3(.310, .060, .030)
const BACK_TURN := Vector3(2.38, .02, .12)
const HAND_LET_GO := Vector3(.265, .035, -.50)
const HAND_OUT := Vector3(.200, -.135, -.665)
const OUT_TURN := Vector3(-.06, .10, -.12)
## The rod's pitch as the float leaves it.
const RELEASE_PITCH := .80
const CAST_LINE_SECTIONS:=6
const CAST_LINE_SIDES:=5
var _last_exit := Vector3.INF
const THREAD_RADIUS := .00065
## The tackle tells the fishing: a waiting line hangs slack to the water, a
## fish at the bait knocks the tip and draws the line up, a hooked one bends
## the rod as hard as it pulls, and a line about to part shivers.
const LaidCast := preload('res://scripts/fishing/LaidCast.gd')
const FightModel := preload('res://scripts/fishing/FightModel.gd')
## The bow a resting line puts in the tip; a dropping bite takes it out.
const AT_REST := .085
## How far the tip is drawn down by what is at the bait.
var nod := 0.0
## 0 drawn tight, 1 hanging loose; and how near the line is to parting.
var slack := 1.0
var strain := 0.0
var _shiver := 0.0
## How much of the tooth-frayed line end is drawn, 0 when none (Teeth).
var _frayed := 0.0
## The slack line's lowest hang, by its length and at most (m).
const HANG := Vector2(.085, 1.5)
const LINE_SECTIONS := 18
## Which way this rod's line goes round what is between (WaterBlocks.bends).
var _bending := {}
var _bending_of := -1
## The points the slack line was last drawn through, in the world.
var hung_line := PackedVector3Array()

## `bare`: a rod with nobody holding it (Camp).
func setup(w,cam,bare:=false):
	world=w
	cam.add_child(rod)
	rod.position=ROD_HOME
	rod.add_child(Rod.handle())
	for i in Rod.LENGTHS:
		var o:=Rod.blank(i)
		rod.add_child(o)
		o.position=Vector3(0,0,-Rod.LENGTH*i)
		o.rotation.x=-PI/2
		pieces.append(o)
		# The handle stands where the first two would be.
		if i<2: o.hide()
		if not Rod.GUIDES.has(i): continue
		_guide_eyes.append(Rod.fit(o,i))
		_guide_limits.append(Rod.bore(i)-THREAD_RADIUS)
	for part in rod.find_children('*','GeometryInstance3D',true,false):
		part.layers=2
		# In the hand the shadow breaks into specks on the fingers just below, so
		# only the blank ahead of them casts one.
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if pieces.find(part)>=CASTS else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	reel.name = 'SpinningReel'
	rod.add_child(reel)
	reel.build()
	tip.position.z=-2.08
	rod.add_child(tip)
	if not bare:
		hands = Hands.new()
		hands.name = 'Hands'
		rod.add_child(hands)
		hands.setup(rod, reel)
	rod.visibility_changed.connect(_drop_hidden_charge)
	add_child(bob)
	bob.hide()
	var float_body := preload('res://assets/StrikeFloat.gd').build()
	bob.add_child(float_body)
	float_finish = float_body.material_override
	_float = float_body
	bob.add_child(lure)
	lure.hide()
	# For the dark: one on the rod's last hand's breadth, one on the float.
	_tip_light = Chemlight.build(true)
	pieces[11].add_child(_tip_light)
	_tip_light.position = Vector3(0, .058, .0034)
	_float_light = Chemlight.build(false)
	float_body.add_child(_float_light)
	_float_light.position = Vector3(0, FLOAT_TOP, 0)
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

## How dark it is, 0 by day to 1 at night: the chemical lights go on with it.
func light_up(dark: float) -> void:
	if dark == _dark: return
	_dark = dark
	_tip_light.shine(dark)
	_float_light.shine(dark)

func _drop_hidden_charge() -> void:
	# Lake cancels a held charge before hiding the rod on pause/focus loss.
	# Rest the hidden view model now rather than exposing one stale loaded frame
	# on the next menu click. An already accepted flight only pauses.
	if rod.visible or _throw_phase != 'charge' or _throw_source == null: return
	var f = _throw_source.get_ref()
	if f == null or f.phase != 'idle': return
	_throw_phase = 'idle'
	_throw_pose = 0.0
	_launch_pose = 0.0
	rod.position = ROD_HOME
	rod.rotation = HOME_TURN

func _sample_throw(f) -> void:
	var phase: String = f.phase
	var time: float = f.timer
	# The charge timer resets on a fresh press; an idle abort retains its clock.
	var previous := 0.0 if phase == 'charge' and _throw_phase != phase else _throw_clock
	var elapsed := clampf(time - previous, 0.0, .04)
	const RETURN_SPEED := 3.4
	match phase:
		'charge':
			if _throw_phase != phase: _throw_source = weakref(f)
			# Quickly up at first, then slowly the last way over the shoulder.
			_throw_pose = maxf(drawn_back(f.power), move_toward(_throw_pose, 0.0, RETURN_SPEED * elapsed))
		'flight':
			if _throw_phase != phase: _launch_pose = maxf(drawn_back(f.power), _throw_pose)
			_throw_pose = _launch_pose
		'idle':
			# Rejected release, drag or Q: let down, never drive or start a throw.
			_throw_pose = move_toward(_throw_pose, 0.0, RETURN_SPEED * elapsed)
		_:
			_throw_pose = 0.0
	_throw_phase = phase
	_throw_clock = time

static func drawn_back(power: float) -> float:
	return 1.0 - pow(1.0 - clampf(power, 0.0, 1.0), 1.5)

func _hold(hand: Vector3, turn: Vector3) -> void:
	rod.rotation = turn
	rod.position = hand - rod.basis * HAND_ON_ROD

static func _drawn_hand(back: float) -> Vector3:
	var home := ROD_HOME + Basis.from_euler(HOME_TURN) * HAND_ON_ROD
	return home.lerp(HAND_UP, back).lerp(HAND_UP.lerp(HAND_BACK, back), back)

## Place the rod for the cast and return its bend; negative bows the tip back.
func _swing(f) -> float:
	var back := _throw_pose
	var from := _drawn_hand(back)
	var turned := HOME_TURN.lerp(BACK_TURN, back)
	var lag: float = 3.0 * f.power * exp(-7.0 * f.power) if f.phase != 'idle' else 0.0
	_arm_back = back
	_arm_out = 0.0
	if f.phase != 'flight':
		if back == 0.0:
			rod.position = ROD_HOME
			rod.rotation = HOME_TURN
		else: _hold(from, turned)
		# On the way up the tip lags towards the water, and is still at the top.
		return lag if f.phase == 'charge' else 0.0
	var might: float = .22 + .78 * minf(f.power, 1.15)
	var time: float = f.timer
	# A short cast is a flick from where the rod is held; only a hard one
	# brings the whole arm over.
	var whole := smoothstep(-.12, .62, f.power)
	var let_go := _drawn_hand(0.0).lerp(HAND_LET_GO, whole)
	var out := _drawn_hand(0.0).lerp(HAND_OUT, whole)
	var out_turn := HOME_TURN.lerp(OUT_TURN, whole)
	var release := HOME_TURN.lerp(Vector3(RELEASE_PITCH, .098, -.07), whole)
	if time <= Cast.RELEASE_S:
		# Shoulder, elbow, then wrist: the hand comes over the shoulder first and
		# the rod turns late, its tip left behind so the whole blank loads.
		var u := time / Cast.RELEASE_S
		var arm := lerpf(u, smoothstep(0.0, 1.0, u), .55)
		var wrist := lerpf(u * u, smoothstep(.12, 1.0, u), .45)
		var over := from.lerp(HAND_UP + Vector3(-.02, .03, .10), .85 * back)
		_hold(from.lerp(over, arm).lerp(over.lerp(let_go, arm), arm), turned.lerp(release, wrist))
		_arm_back = back * (1.0 - smoothstep(.1, .9, u))
		_arm_out = .7 * smoothstep(.2, 1.0, u)
		return lag * (1.0 - smoothstep(0.0, .3, u)) - 1.12 * might * smoothstep(0.0, .62, u) * (1.0 - .42 * smoothstep(.72, 1.0, u))
	# Released: the arm follows through, the tip springs past straight and rings
	# out, and everything is home again before the float is down.
	var after := time - Cast.RELEASE_S
	var through := 1.0 - pow(1.0 - clampf(after / .17, 0.0, 1.0), 2.0)
	var home := smoothstep(.20, .66, after)
	_arm_back = 0.0
	_arm_out = lerpf(.7, 1.0, through) * (1.0 - home)
	if home >= 1.0:
		rod.position = ROD_HOME
		rod.rotation = HOME_TURN
	else: _hold(let_go.lerp(out, through).lerp(_drawn_hand(0.0), home), release.lerp(out_turn, through).lerp(HOME_TURN, home))
	var ring := (-.65 * cos(26.0 * after) + 1.05 * sin(26.0 * after)) * exp(-after / .13)
	return ring * might * (1.0 - smoothstep(.40, .68, after))

func update_gear(f, dt := 0.0):
	_frayed = _fray_amount(f)
	reel.set_bail(f.bail_open, dt)
	var crank_dt:float=dt*float(f.get('wind_scale') if f.get('wind_scale')!=null else 1.0)
	if dt > 0 and f.phase in ['fight','land'] and f.tech.winding and not f.bail_open:
		reel.wind(crank_dt)
	var bend=0.0
	var cast_heading:=Vector3.ZERO
	var travel:=0.0
	_sample_throw(f)
	if f.phase in ['idle','charge','flight']: bend=_swing(f)
	else:
		rod.position=ROD_HOME
		rod.rotation=HOME_TURN
		_arm_back=0.0
		_arm_out=0.0
		var dropping:=_dropping(f)
		var tug: float=_pull(f)
		if dt>0.0: nod=lerpf(nod,(-.02 if dropping else AT_REST)+tug*.34,1.0-exp(-dt*28.0))
		var spin = f.get('spin')
		if spin != null and f.phase == 'wait':
			# The water's pull on a lure being wound, its blade's throb, a twitch.
			var pull_: float = (.13 + .012 * sin(spin.turned * 1.3)) if spin.winding else .03
			# The rod swept up and back with the lure on it.
			rod.rotation.x += spin.drawn * .62
			pull_ += spin.drawn * .30 + spin.tapped() * .38
			if spin.stuck: pull_ = spin.load
			nod = lerpf(nod, pull_, 1.0 - exp(-dt * (40.0 if spin.knocked < .4 else 16.0))) if dt > 0.0 else pull_
			if dt > 0.0 and spin.winding and not spin.stuck: reel.wind(crank_dt)
		elif spin != null and f.phase == 'bite':
			# It has it: the tip is hauled down and the crank all but stops.
			rod.rotation.x += spin.drawn * .62
			var hauled := .56 + .07 * sin(f.timer * 37.0)
			nod = lerpf(nod, hauled, 1.0 - exp(-dt * 34.0)) if dt > 0.0 else hauled
			if dt > 0.0 and f.held: reel.wind(dt * .22)
		if f.phase=='retrieve':
			# The rod is thrown up, meets nothing but the float's own weight, and is
			# let down again as the rig is wound in.
			var up_:=smoothstep(0.0,.13,f.timer)*(1.0-smoothstep(.55,1.25,f.timer))
			rod.rotation.x+=.50*up_+.07*(1.0-f.brought_in())
			nod=.10+.55*exp(-f.timer*7.0)*smoothstep(0.0,.05,f.timer)
			var on = f.get('clung')
			if on != null:
				# Something is on it: the rod stays bent, and leans back against it.
				var heavy: float = on.load_now() * smoothstep(0.0, .5, f.timer) * (1.0 - .45 * smoothstep(.85, 1.0, f.brought_in()))
				rod.rotation.x += .16 * heavy
				nod = maxf(nod, heavy * .95)
			if dt>0.0 and f.timer>.25 and f.timer<f.in_s: reel.wind(dt*(1.7 if on == null else 1.7 * float(on.row().pace) * (1.0 - .7 * on.pulls())))
		bend=_no_further(nod,f.bob)
	if f.phase=='flight':
		cast_heading=((f.target-f.start)*Vector3(1,0,1)).normalized()
		travel=f.flown()
		var take_up:=smoothstep(.46,.96,travel)
		bend+=.18*4.0*take_up*(1.0-take_up)
	elif f.phase in ['fight','land']:
		var load_:=pow(clampf(f.state.tension/_limit(f),0,1),.8)
		# Leaning back against the fish, as far as it pulls.
		rod.rotation=Vector3(HOME_TURN.x+.34*load_+.24*f.tech.grip+f.tech.lift*.52-(.21 if f.tech.brake else 0.),HOME_TURN.y-f.tech.side*.48,0)
		# A rod gives most at first; near the line's limit it is bent right over.
		bend=load_*1.05*(1.0+.06*sin(f.timer*9.0)*(1.0 if f.tech.get('move')=='run' else .3))
		bend=_no_further(bend,f.bob)
		if f.phase=='land': rod.rotation.x+=.30*smoothstep(0.0,1.0,f.raised)
	_on_crank=move_toward(_on_crank,0.0 if f.phase in ['charge','flight'] or _reaching>0.0 else 1.0,dt*(5.0 if f.phase=='charge' else 2.6))
	if hands!=null:
		hands.pose(_arm_back,_arm_out,_on_crank,reel.turns)
		if _reaching>0.0: hands.reach(_reach_to,_reaching,_reach_axis,_reach_thick)
		else: hands.let_go()
	var cursor=Vector3(0,0,.09)
	# Map the native blank's pitch changes onto the twelve visible sections.
	# Keep the hand and the bail attached to the existing first-person rig.
	var curve:PackedVector3Array=f.state.get('rod_curve',PackedVector3Array()) if f.phase=='fight' else PackedVector3Array()
	var root_pitch:=0.0
	if curve.size()==17:
		root_pitch=_native_pitch(curve,0)
		rod.rotation=Vector3(HOME_TURN.x+root_pitch-.18+.24*f.tech.grip,HOME_TURN.y,0)
		_last_thread_bend=INF
	for i in pieces.size():
		var angle=-bend*pow(i/11.,1.85)
		if curve.size()==17: angle=_native_pitch(curve,roundi(i*15.0/11.0))-root_pitch
		# About to part, the tip shivers with the line; a tooth-frayed leader
		# keeps its own smaller tremble even short of that limit.
		if strain>0.0 and i>5: angle+=strain*.022*(i-5)/6.0*sin(_shiver*88.0+i*.7)
		if _frayed>0.0 and i>5:
			angle+=_frayed*.028*(i-5)/6.0*(sin(_shiver*71.0+i*1.1)+.45*sin(_shiver*113.0+i*.4))
		var segment=Vector3(0,sin(angle),-cos(angle))*.18
		pieces[i].position=cursor+segment*.5
		pieces[i].rotation.x=-PI/2+angle
		cursor+=segment
	tip.position=cursor
	if strain>0.0: _last_thread_bend=INF
	_update_guide_thread(bend)
	_draw_up(f,dt)
	bob.visible=f.phase in ['fight','land','wait','bite','flight'] or f.phase=='retrieve'
	line.visible=bob.visible
	if bob.visible:
		# Until it is let go the float swings at the end of the line.
		var held: bool=f.phase=='flight' and f.timer<=Cast.RELEASE_S
		# Out in the world, whatever this rod hangs from: a stand on the bank is
		# turned and leans, and its float must not go with it.
		var out: Vector3=tip.global_position if held else f.bob
		var surface: float = world.swell_at(f.bob.x, f.bob.z)
		# Only the render anchor rides the swell; bite timing stays in Angling.
		if f.phase == 'flight': surface *= smoothstep(.88, 1.0, travel)
		elif f.phase == 'retrieve': surface *= 1.0 - f.brought_in()
		# A float lifts on each ring that goes under it.
		elif f.phase in ['wait', 'bite'] and world.has_method('ripple_at'): surface += clampf(world.ripple_at(f.bob), -.04, .04)
		var spin = f.get('spin')
		var dragged: bool = f.get('dragged') == true
		var spun: bool = spin != null or dragged or (f.phase in ['flight', 'fight', 'land'] and f.get('rig') == 'lure' and f.casts_lure())
		_float.visible = not spun
		lure.visible = spun and f.phase not in ['fight', 'land']
		if spun: lure.swim(spin.heading if spin != null else (f.target - f.start), spin.turned if spin != null else f.timer * 30.0, spin.life if spin != null else .3)
		out.y += surface
		bob.global_position = out
		float_finish.set_shader_parameter('water_height', surface)
		# Lifted from below, it has no weight under it and lies over.
		var lying: float = 1.25 * smoothstep(.05, .5, f.timer) if _dropping(f) else 0.0
		var told = f.get('story')
		if told != null and f is Node and f.phase in ['wait', 'bite']: lying = 1.25 * smoothstep(1.0, 1.7, f.timer) if _dropping(f) else told.moved(f.told()).z
		_lying = move_toward(_lying, lying, dt * 5.0) if dt > 0.0 else lying
		bob.global_rotation = Vector3(_lying, 0, 0)
		if f.phase=='flight': _connect_cast_line(out,cast_heading,travel,f.power)
		else: connect_hanging_line(out,surface)
	elif line.mesh==cast_line:
		line.mesh=straight_line
# Only the tiny line on the rod; the existing free span/physical tip are
# unchanged. Camera movement and the whole-rod swing inherit the parent
# transform, so straight charge/rest frames never rebuild these vertices.
static func _native_pitch(points:PackedVector3Array,i:int)->float:
	var v:=points[i+1]-points[i]
	return atan2(v.y,Vector2(v.x,v.z).length())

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
## The left hand's errand away from the crank: out for a small fish on the line.
var _reach_to:=Vector3.ZERO
var _reaching:=0.0
var _reach_axis:=Vector3.UP
var _reach_thick:=.019
func reach(to: Vector3, amount: float, axis:=Vector3.UP, thick:=.019) -> void:
	_reach_to=to
	_reaching=amount
	_reach_axis=axis
	_reach_thick=clampf(thick,.012,.040)

## What the line holds; a bare dictionary standing in for Angling has none.
static func _limit(f) -> float: return f.line_limit() if f is Object else 106.0

static func _dropping(f) -> bool: return f.phase == 'bite' and f.get('drops') == true

## A tip bends toward the line and never past it.
func _no_further(bend: float, end: Vector3) -> float:
	var way: Vector3 = rod.global_basis.inverse() * (end - tip.global_position)
	return minf(bend, maxf(0.0, atan2(-way.y, -way.z)) + .10)

## How hard what is at the bait pulls: the fish's own story in the hand, the
## stand's clock for a rod that lies there.
static func _pull(f) -> float:
	if f is LaidCast: return f.tug()
	var guest = f.get('visitor') if f is Node else null
	if guest != null and guest.t > 0.0: return guest.tug()
	var story = f.get('story') if f is Node else null
	return story.tug(f.told()) if story != null else LaidCast.tug_at(f.phase, f.timer, _dropping(f))

## How the line hangs now, from what pulls at it.
func _draw_up(f, dt: float) -> void:
	var loose := 1.0
	# Another cast finds its own way.
	var cast_now: Variant = f.get('casts_made') if f is Object else null
	if cast_now is int and cast_now != _bending_of:
		_bending_of = cast_now
		_bending.clear()
	strain = 0.0
	if f.phase in ['fight', 'land']:
		var limit: float = _limit(f)
		loose = 1.0 - smoothstep(FightModel.SLACK_THRESHOLD * .6, FightModel.SLACK_THRESHOLD * 1.9, f.state.tension)
		strain = smoothstep(.80, 1.0, f.state.tension / limit)
	elif f.get('spin') != null and f.phase == 'wait': loose = .06 + .50 * f.spin.loose
	elif f.phase in ['wait', 'bite']:
		# A fish going away draws it tight; one coming in lets it all fall.
		if _dropping(f): loose = 1.5
		else: loose = (.30 if f.phase == 'bite' else .62) * (1.0 - smoothstep(.0, .45, _pull(f)))
	elif f.phase == 'flight': loose = 0.0
	elif f.phase == 'retrieve': loose = .18 if f.get('clung') == null else 0.0
	# Drawn up at once, let down slowly.
	slack = move_toward(slack, loose, dt * (9.0 if loose < slack else 1.6)) if dt > 0.0 else loose
	_shiver += dt

## The line from tip to float as it hangs: its slack bellies down, and what
## would hang under the water lies along it.
func connect_hanging_line(end: Vector3, surface: float) -> void:
	var start := tip.global_position
	var chord := end - start
	var stones = world.get('blocks') if world != null else null
	if chord.length() < .3 or chord.cross(Vector3.UP).length() < .05:
		var met: Vector3 = stones.meets(start, end) if stones != null else Vector3.INF
		connect_line(end if met == Vector3.INF else met)
		return
	# It goes into the water once, and from there straight to what is on it.
	var into := 1.0
	if end.y < surface - .02 and start.y > surface + .05: into = (start.y - surface) / (start.y - end.y)
	var entry := start + chord * into
	var hang := slack * minf(HANG.x * chord.length() * into, HANG.y)
	# No lower than meets the water without a corner.
	if entry.y <= surface + .1: hang = minf(hang, maxf(0.0, start.y - entry.y) * .25)
	var above := LINE_SECTIONS if into >= 1.0 else LINE_SECTIONS - 2
	var side := chord.cross(Vector3.UP).normalized()
	var local := global_transform.affine_inverse()
	var turn := global_basis.transposed()
	var hung := func(low: float) -> PackedVector3Array:
		var out := PackedVector3Array()
		for i in LINE_SECTIONS + 1:
			var part := minf(1.0, float(i) / above)
			var at := start.lerp(entry, part) + Vector3.DOWN * (4.0 * low * part * (1.0 - part))
			if i > above: at = entry.lerp(end, float(i - above) / (LINE_SECTIONS - above))
			var u := float(i) / LINE_SECTIONS
			if strain > 0.0: at += side * (.010 * strain * sin(PI * u) * sin(_shiver * 95.0 + u * 5.0))
			out.append(at)
		return out
	var centres: PackedVector3Array = hung.call(hang)
	if stones != null:
		var bent: PackedVector3Array = stones.bends(start, end, _bending)
		if not bent.is_empty():
			if _bending.has('stops'):
				end = bent[-1]
				bent.resize(bent.size() - 1)
			centres = _laid(start, bent, end)
		elif not stones.clears(centres):
			# Its belly rests on a rock: it hangs as low as that lets it.
			var low := 0.0
			var high := hang
			for i in 5:
				var mid := (low + high) * .5
				if stones.clears(hung.call(mid)): low = mid
				else: high = mid
			centres = hung.call(low)
			# Humming it may still touch: then drawn straight, which is clear.
			if not stones.clears(centres): centres = _laid(start, PackedVector3Array(), end)
	hung_line = centres
	var last := centres.size() - 1
	# Never finer than a thread one can follow by eye out to the float.
	var eye := get_viewport().get_camera_3d()
	var thick := PackedFloat32Array()
	for at in centres: thick.append(.0015 if eye == null else maxf(.0015, eye.global_position.distance_to(at) * .00040))
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	for i in last + 1:
		var tangent := (centres[mini(i + 1, last)] - centres[maxi(i - 1, 0)]).normalized()
		var across := tangent.cross(side)
		for j in CAST_LINE_SIDES:
			var a := TAU * j / CAST_LINE_SIDES
			var normal := side * cos(a) + across * sin(a)
			positions.append(local * (centres[i] + normal * thick[i]))
			normals.append(turn * normal)
	cast_line.clear_surfaces()
	cast_line.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in last:
		for j in CAST_LINE_SIDES:
			var a := i * CAST_LINE_SIDES + j
			var b := i * CAST_LINE_SIDES + (j + 1) % CAST_LINE_SIDES
			for v in [a, b + CAST_LINE_SIDES, b, a, a + CAST_LINE_SIDES, b + CAST_LINE_SIDES]:
				cast_line.surface_set_normal(normals[v])
				cast_line.surface_add_vertex(positions[v])
	if _frayed > 0.0:
		_append_fray(cast_line, local, turn, centres, side, thick)
	cast_line.surface_end()
	if line.mesh != cast_line:
		line.transform = Transform3D.IDENTITY
		line.mesh = cast_line
	line.show()


## A fan of strands at the line's end near what is on: the visible fray of a
## leader bitten by teeth, growing with the loss and never a hint sentence or
## a hand close-up. Strands fan sideways and up from just above the waterline
## so they read in the ordinary first-person view, not hidden under the float.
func _append_fray(im: ImmediateMesh, local: Transform3D, turn: Basis, centres: PackedVector3Array, side: Vector3, thick: PackedFloat32Array) -> void:
	var last := centres.size() - 1
	if last < 1 or thick.size() <= last:
		return
	var tail := centres[last]
	var back := centres[last] - centres[last - 1]
	if back.length_squared() < 1e-8:
		return
	back = back.normalized()
	var flat := Vector3(back.x, 0.0, back.z)
	var lateral := side
	if flat.length_squared() > 0.0025:
		lateral = flat.normalized().cross(Vector3.UP).normalized()
	if lateral.length_squared() < 1e-8:
		lateral = side
	var amount := clampf(_frayed, 0.0, 1.0)
	var count := 5 + roundi(amount * 3.0)
	var reach := lerpf(.14, .24, amount)
	var half_width := maxf(.0040, float(thick[last]) * 1.5)
	var span := lerpf(.16, .50, amount)
	for k in count:
		var frac := (float(k) + .35) / float(count)
		var a := (frac - .5) * 1.7
		var wob := .78 + .22 * sin(_shiver * 7.0 + float(k) * 2.1)
		var curl := sin(_shiver * 5.0 + float(k) * 1.9)
		# Strands split off along the last stretch of leader and stream forward
		# and up from it, like the frayed end of a rope pulled through water,
		# not a starburst round the float. Longer roots give the fuller damage.
		var root := tail - back * (.015 + span * frac)
		var dir := (back * .62 + Vector3.UP * (.32 + .18 * cos(a * 1.3)) + lateral * (sin(a) * (.55 + .25 * amount)))
		if dir.length_squared() < 1e-6:
			dir = Vector3.UP
		dir = dir.normalized()
		var length := reach * wob * (1.0 - .20 * frac)
		var mid := root + dir * (length * .55)
		var bend := (dir + lateral * (.30 * curl * cos(a)) + Vector3.UP * (.10 * sin(a * 2.0 + .7))).normalized()
		var tip := mid + bend * (length * .45)
		var wdir := dir.cross(back)
		if wdir.length_squared() < 0.0025:
			wdir = lateral
		wdir = wdir.normalized()
		var width0 := wdir * (half_width * (.65 + .35 * wob))
		var width1 := wdir * (half_width * .58)
		var normal_world := (Vector3.UP * .65 + lateral * (cos(a) * .35) - back * .22).normalized()
		var normal := turn * normal_world
		var rl := root - width0
		var rr := root + width0
		var ml := mid - width1
		var mr := mid + width1
		for tri in [[rl, rr, mr], [rl, mr, ml], [ml, mr, tip]]:
			for wind in [0, 1]:
				var order: Array = tri if wind == 0 else [tri[0], tri[2], tri[1]]
				for p: Vector3 in order:
					im.surface_set_normal(normal)
					im.surface_add_vertex(local * p)


func _fray_amount(f) -> float:
	if f == null:
		return 0.0
	var phase: String = str(f.get('phase') if f.get('phase') != null else '')
	if phase not in ['fight', 'land']:
		return 0.0
	var st: Variant = f.get('state')
	return Teeth.fray_amount(st) if st is Dictionary else 0.0

## The line's sections laid from one end to the other over the points it bends
## at, each of them kept, however many they are.
static func _laid(from: Vector3, over: PackedVector3Array, to: Vector3) -> PackedVector3Array:
	var path := PackedVector3Array([from]) + over + PackedVector3Array([to])
	while path.size() < LINE_SECTIONS + 1:
		var longest := 0
		for i in path.size() - 1:
			if path[i].distance_squared_to(path[i + 1]) > path[longest].distance_squared_to(path[longest + 1]): longest = i
		path.insert(longest + 1, (path[longest] + path[longest + 1]) * .5)
	return path


func connect_line(end):
	if line.mesh!=straight_line: line.mesh=straight_line
	line.show()
	var delta=tip.global_position-end
	line.global_transform=Transform3D(Basis(Quaternion(Vector3.UP,delta.normalized())).scaled_local(Vector3(.003,delta.length()*.5,.003)),end+delta*.5)
func fish(parent,i,cm:=0.0,appearance_seed:=0):
	var o=preload('res://Specimen.gd').new()
	parent.add_child(o)
	o.setup(i,cm,appearance_seed)
	return o
