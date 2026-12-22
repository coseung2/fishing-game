extends MeshInstance3D
## A brief surface-only cue for the opt-in tug fight. It reads the real
## horizontal motion, but starts at the rendered lip (far runs are compressed).
## A traveling V for a fast run; a single soft crescent
## where a fish begins to go under. No spray, audio, model or global water state.

const RUN := &"run"
const DIVE := &"dive"
const MIN_REACH := 10.0
const RUN_SPEED := 0.55
const RUN_LIFE := 0.60
const RUN_INTERVAL := 1.85
const DIVE_LIFE := 0.52
const DIVE_DROP := 0.15
const DIVE_START_DEPTH := 1.55
const LIFT := 0.042

var kind: StringName = &""
var _motion := Vector3.ZERO
var _previous := Vector3.ZERO
var _tracked := false
var _mode: StringName = &""
var _dive_depth := 0.0
var _previous_depth := 0.0
var _dive_seen := false
var _wait_run := 0.0
var _age := 0.0
var _site := Vector3.ZERO
var _direction := Vector3.FORWARD
var _run_look := _create_mesh(false)
var _dive_look := _create_mesh(true)
var _mat := StandardMaterial3D.new()


func _init() -> void:
	top_level = true
	visible = false
	layers = 2 # Same as fish and spray: not in the reflected world.
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.vertex_color_use_as_albedo = true
	_mat.render_priority = 1 # Above the water material's late transparent pass.
	material_override = _mat


func clear() -> void:
	_hide_pulse()
	_tracked = false
	_mode = &""
	_motion = Vector3.ZERO
	_wait_run = 0.0


func _hide_pulse() -> void:
	kind = &""
	visible = false


## real_at and lip are world coordinates; their Y is ignored. The release of
## a line or a step aside can change the rendered position, but is not a run.
func step(dt: float, mode: StringName, depth: float, reach: float,
		real_at: Vector3, lip: Vector3, world) -> void:
	real_at.y = 0.0
	lip.y = 0.0
	var down_mps := (depth - _previous_depth) / maxf(dt, 0.001) if _tracked else 0.0
	_previous_depth = depth
	var velocity := (real_at - _previous) / maxf(dt, 0.001) if _tracked else Vector3.ZERO
	_motion = _motion.lerp(velocity, minf(1.0, dt * 12.0))
	_tracked = true
	_previous = real_at

	if mode != _mode:
		_hide_pulse()
		if mode == DIVE:
			_dive_depth = depth
			_dive_seen = false
		if mode == RUN:
			_wait_run = 0.0
		_mode = mode
	_wait_run = maxf(0.0, _wait_run - dt)
	if reach < MIN_REACH or (mode != RUN and mode != DIVE):
		_hide_pulse()
		return

	var speed_mps := _motion.length()
	if mode == RUN:
		if kind == &"" and _wait_run <= 0.0 and speed_mps >= RUN_SPEED and velocity.length() >= RUN_SPEED:
			_start(RUN, lip)
			_wait_run = RUN_INTERVAL
	elif not _dive_seen and _dive_depth <= DIVE_START_DEPTH and depth - _dive_depth >= DIVE_DROP \
			and down_mps >= 0.15 and speed_mps >= 0.20:
		_start(DIVE, lip)
		_dive_seen = true
	if kind == &"":
		return
	_age += dt
	var span := RUN_LIFE if kind == RUN else DIVE_LIFE
	if _age >= span:
		_hide_pulse()
		return

	if kind == RUN:
		_site = lip
		if speed_mps >= 0.20:
			_direction = _motion.normalized()
	var water: MeshInstance3D = world.water
	var plane := water.mesh as PlaneMesh if is_instance_valid(water) else null
	if plane == null:
		_hide_pulse()
		return
	var local := water.to_local(_site)
	var waterline := water.global_position.y
	if absf(local.x) >= plane.size.x * 0.5 or absf(local.z) >= plane.size.y * 0.5 \
			or float(world.height(_site.x, _site.z)) > waterline - 0.05:
		_hide_pulse()
		return

	# Match the local slope of the real water for the few metres of the mark.
	var across := Vector3.UP.cross(_direction)
	var y0: float = world.swell_at(_site.x, _site.z)
	var tilt_x: float = world.swell_at(_site.x + across.x, _site.z + across.z) - y0
	var tilt_z: float = world.swell_at(_site.x + _direction.x, _site.z + _direction.z) - y0
	var axis_z := (_direction + Vector3.UP * tilt_z).normalized()
	var axis_x := (across + Vector3.UP * tilt_x).normalized()
	var axis_y := axis_z.cross(axis_x).normalized()
	axis_x = axis_y.cross(axis_z)
	var fade := _age / span
	var width := (0.95 + 0.42 * fade) if kind == RUN else (0.78 + 0.74 * fade)
	var length := (0.92 + 0.34 * fade) if kind == RUN else (0.85 + 0.66 * fade)
	# A fish running deep after a dive leaves a much quieter directional
	# streak, not another surface break or a burst of false foam.
	var deep := smoothstep(0.85, 3.2, depth)
	# Compensate a little for foreshortening, not a full screen-size lock.
	# The max world size stays bounded even when the model runs beyond view.
	var distant := smoothstep(20.0, 55.0, reach)
	width *= lerpf(1.0, 1.50, distant)
	length *= lerpf(1.0, 1.58, distant)
	if kind == RUN:
		width *= lerpf(1.0, 0.88, deep)
		length *= lerpf(1.0, 0.92, deep)
	global_transform = Transform3D(Basis(axis_x * width, axis_y, axis_z * length),
		Vector3(_site.x, waterline + y0 + LIFT, _site.z))
	var alpha := smoothstep(0.0, 0.12, fade) * (1.0 - smoothstep(0.35, 1.0, fade))
	if kind == RUN:
		alpha *= lerpf(1.0, 0.76, deep)
	_mat.albedo_color = Color(1, 1, 1, alpha)
	visible = true


func _start(form: StringName, site: Vector3) -> void:
	kind = form
	mesh = _run_look if form == RUN else _dive_look
	_site = site
	_direction = _motion.normalized()
	_age = 0.0


## Soft, tapered ribbons. Static geometry: a short V with discernible arms,
## or an open, compressed crescent. Neither is a billboard/icon or applies
## force to anything. The horizontal trails run behind +Z, our swim axis.
static func _create_mesh(dive: bool) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for branch in (1 if dive else 2):
		var points := PackedVector3Array()
		const STEPS := 12
		for i in range(STEPS + 1):
			var u := float(i) / STEPS
			if dive:
				var a := lerpf(-1.44, 1.44, u)
				points.append(Vector3(sin(a) * 0.85, 0, -0.17 - cos(a) * 0.82))
			else:
				var side := -1.0 if branch == 0 else 1.0
				points.append(Vector3(side * (0.035 + 0.61 * pow(u, 0.78)), 0, -0.04 - 1.8 * u))
		var rows: Array[PackedVector3Array] = []
		var colors := PackedColorArray()
		for i in range(STEPS + 1):
			var u := float(i) / STEPS
			var strength := pow(maxf(sin(PI * u), 0.0), 0.64)
			var across := Vector3.UP.cross(points[mini(i + 1, STEPS)] - points[maxi(i - 1, 0)]).normalized()
			var width := lerpf(0.045, 0.17 if dive else 0.19, strength)
			rows.append(PackedVector3Array([points[i] - across * width, points[i], points[i] + across * width]))
			var color := Color(0.79, 0.92, 0.90, 0.67 * strength) if dive else Color(0.86, 0.95, 0.88, 0.84 * strength)
			colors.append(color)
		for i in STEPS:
			for band in 2:
				_vertex(tool, rows, colors, i, band)
				_vertex(tool, rows, colors, i + 1, band)
				_vertex(tool, rows, colors, i + 1, band + 1)
				_vertex(tool, rows, colors, i, band)
				_vertex(tool, rows, colors, i + 1, band + 1)
				_vertex(tool, rows, colors, i, band + 1)
	return tool.commit()


static func _vertex(tool: SurfaceTool, rows: Array[PackedVector3Array], colors: PackedColorArray,
		row: int, column: int) -> void:
	var color := colors[row]
	if column != 1:
		color.a = 0.0
	tool.set_color(color)
	tool.add_vertex(rows[row][column])
