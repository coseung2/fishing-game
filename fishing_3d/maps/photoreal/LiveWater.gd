extends Node3D
## Water that answers: a square of the surface round whatever is being fished
## carried as heights on a grid and stepped as a wave equation on the graphics
## card. What strikes the water or is drawn through it presses the grid; the
## rings run out, cross one another, come back off rock, post and bank and die.
## WaterReal.gdshader reads the slopes (LiveWater.gdshaderinc).
##
## MapBase makes one for a photoreal place. It needs a rendering device, so
## headless trials and other renderers have none, and the water keeps the
## drawn rings it had.
##
## The grid keeps to whole cells of the world. When the fishing moves off, the
## square moves by whole cells and carries its waves along.

const N := 512
const CELL := .05
const SIZE := N * CELL
const STEP := 1.0 / 60.0
## Metres a second: a ripple of a hand's length.
const SPEED := .80
## What is left of the motion after each step.
const KEEP := .989
const SLACK := 5.0 # The square follows once the fishing is this far off middle.
const SNAP := 16 # Cells it moves by.
const PUSHES := 40 # Most places pressed in one step.
const ROWS := 256 # Rows of the map of what stands in the water.
const ROWS_A_FRAME := 6
const WAKE := .20 # Pressed for every metre drawn.
const QUIET := 9.0 # Seconds after the last push before it rests.

const STEP_CODE := """#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, rg32f) uniform readonly image2D was;
layout(set = 0, binding = 1, rg32f) uniform writeonly image2D becomes;
layout(set = 0, binding = 2, r8) uniform readonly image2D stands;
layout(set = 0, binding = 3, std430) readonly buffer Pushes { vec4 push[]; };
layout(push_constant) uniform P { ivec2 moved; ivec2 stood; float pull; float keep; int count; int size; } p;
bool solid(ivec2 c) {
	ivec2 m = (c + p.stood) / 2;
	if (any(lessThan(m, ivec2(0))) || any(greaterThanEqual(m, imageSize(stands)))) return false;
	return imageLoad(stands, m).r > 0.5;
}
vec2 at(ivec2 c) {
	ivec2 q = c + p.moved;
	if (any(lessThan(q, ivec2(0))) || any(greaterThanEqual(q, ivec2(p.size)))) return vec2(0.0);
	return imageLoad(was, q).rg;
}
void main() {
	ivec2 c = ivec2(gl_GlobalInvocationID.xy);
	if (solid(c)) { imageStore(becomes, c, vec4(0.0)); return; }
	vec2 own = at(c);
	// Eight neighbours, so a ring stays round. Off rock the wave comes back.
	float sum = 0.0;
	float speeds = 0.0;
	for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
		if (i == 0 && j == 0) continue;
		ivec2 q = c + ivec2(i, j);
		float w = (i == 0 || j == 0) ? 4.0 : 1.0;
		vec2 there = solid(q) ? own * vec2(0.96, 0.0) : at(q);
		sum += there.x * w;
		speeds += there.y * w;
	}
	float v = own.y + p.pull * (sum / 6.0 - own.x * 20.0 / 6.0);
	v += (speeds / 20.0 - v) * 0.012; // The shortest waves die first.
	for (int k = 0; k < p.count; k++) {
		vec4 s = push[k];
		vec2 d = (vec2(c) - s.xy) / s.z;
		float r = dot(d, d);
		// Water pressed down in the middle stands up round about.
		if (r < 9.0) v += s.w * (1.0 - r) * exp(-r);
	}
	v *= p.keep;
	float h = (own.x + v) * 0.998;
	// Out at the edge of the square it is taken in quietly.
	ivec2 rim = min(c, ivec2(p.size - 1) - c);
	float calm = smoothstep(0.0, 36.0, float(min(rim.x, rim.y)));
	float hold = mix(0.86, 1.0, calm);
	imageStore(becomes, c, vec4(clamp(h, -0.30, 0.30) * hold, clamp(v, -0.05, 0.05) * hold, 0.0, 0.0));
}
"""

const SHOW_CODE := """#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, rg32f) uniform readonly image2D now;
layout(set = 0, binding = 1, rgba16f) uniform writeonly image2D shown;
layout(set = 0, binding = 2, r8) uniform readonly image2D stands;
layout(set = 0, binding = 3, std430) buffer Told { float told[]; };
layout(push_constant) uniform P { ivec2 ask; ivec2 stood; float cell; float a; int b; int size; } p;
bool solid(ivec2 c) {
	ivec2 m = (c + p.stood) / 2;
	if (any(lessThan(m, ivec2(0))) || any(greaterThanEqual(m, imageSize(stands)))) return false;
	return imageLoad(stands, m).r > 0.5;
}
float h(ivec2 c, float own) {
	c = clamp(c, ivec2(0), ivec2(p.size - 1));
	return solid(c) ? own : imageLoad(now, c).r;
}
void main() {
	ivec2 c = ivec2(gl_GlobalInvocationID.xy);
	float o = imageLoad(now, c).r;
	float e = h(c + ivec2(1, 0), o), w = h(c - ivec2(1, 0), o), s = h(c + ivec2(0, 1), o), n = h(c - ivec2(0, 1), o);
	imageStore(shown, c, vec4(vec2(e - w, s - n) / (2.0 * p.cell), (e + w + s + n - 4.0 * o) / (p.cell * p.cell), o));
	if (c == p.ask) told[0] = o;
}
"""

var material: ShaderMaterial
var ready_to_run := false
## The height of the water where it was last asked after (a float rides it).
var told := 0.0

var _rd: RenderingDevice
var _shaders: Array[RID] = []
var _pipes: Array[RID] = []
var _heights: Array[RID] = []
var _shown := RID()
var _stands := RID()
var _pushes := RID()
var _answer := RID()
var _step_sets: Array[RID] = []
var _show_sets: Array[RID] = []
var _picture: Texture2DRD
var _turn := 0
var _origin := Vector2i.ZERO # The square's first cell, in cells of the world.
var _moved := Vector2i.ZERO
var _placed := false
var _late := 0.0
var _gone := 0.0 # Metres drawn so far.
var _drift := Vector2.ZERO # Of the whole square down the stream, in cells, under one.
var _rest := 0.0
var _strikes: Array = [] # [at, radius, strength, age, period]
var _once: Array = [] # [at, radius, strength]: pressed for one step.
var _due: Array = [] # [seconds left, at, force]: drops still in the air.
var _ask := Vector2.INF
var _asking := false
# What stands in the water, read a few rows at a time.
var _map := PackedByteArray()
var _map_origin := Vector2i.ZERO
var _map_row := ROWS
var _map_used := Vector2i.ZERO
var _map_ready := false


## False where there is no rendering device to run it on.
func setup(water: ShaderMaterial) -> bool:
	name = "LiveWater"
	material = water
	_rd = RenderingServer.get_rendering_device()
	if _rd == null: return false
	_picture = Texture2DRD.new()
	RenderingServer.call_on_render_thread(_build)
	return true


func _exit_tree() -> void:
	if _picture != null: _picture.texture_rd_rid = RID()
	if material != null: material.set_shader_parameter("live_at", Vector4.ZERO)
	ready_to_run = false
	if _rd != null: RenderingServer.call_on_render_thread(_free_all.bind(_rd, _step_sets + _show_sets + _pipes + _shaders + _heights + ([_shown, _stands, _pushes, _answer] as Array[RID])))
	_rd = null


static func _free_all(rd: RenderingDevice, rids: Array) -> void:
	for rid: RID in rids:
		if rid.is_valid(): rd.free_rid(rid)


## Something struck the water. force 1 is a fish falling back.
func strike(at: Vector3, force: float) -> void:
	if not ready_to_run or force <= 0.0: return
	_look_at(Vector2(at.x, at.z), force)
	var f := clampf(force, .01, 1.6)
	var k := _wider(at)
	_strikes.append([Vector2(at.x, at.z), (.050 + .085 * sqrt(f)) * k, .0034 * pow(f, .50) * k, 0.0, (.21 + .13 * sqrt(f)) * k])
	if _strikes.size() > PUSHES / 2: _strikes.pop_front()
	_rest = QUIET


## Far off, a hand's length of ripple lies under one row of the screen and is
## gone, though an eye on the bank still sees the rings go out. So the farther a
## strike is from the eye the broader its rings, up to two and a half times.
func _wider(at: Vector3) -> float:
	var eye := get_viewport().get_camera_3d() if is_inside_tree() else null
	if eye == null: return 1.0
	return clampf(eye.global_position.distance_to(at) / 5.0, 1.0, 2.6)


## Something was drawn through the surface from one place to another: water piles
## up before it and falls in behind it, all along the way, so what goes faster
## than its own rings trails them in a V. `share` is how much of it is in reach.
func draw_through(from: Vector2, to: Vector2, broad: float, share := 1.0) -> void:
	var far := from.distance_to(to)
	if not ready_to_run or far < .0004: return
	_look_at(to, .5)
	var way := (to - from) / far
	var wide := maxf(broad, .06)
	var parts := clampi(ceili(far / .03), 1, 6)
	var each := WAKE * far / parts * clampf(broad / .10, .6, 2.4) * share
	for i in parts:
		# Nothing goes quite straight or presses quite evenly: it rolls from side
		# to side and digs in and lets go, and the V behind it breaks up.
		_gone += far / parts
		var at := from.lerp(to, (i + 1.0) / parts) + way.orthogonal() * wide * (.55 * sin(_gone * 19.0) + .35 * sin(_gone * 43.0 + 1.3))
		var dug := each * (1.0 + .55 * sin(_gone * 11.0 + .7) + .40 * sin(_gone * 29.0))
		_once.append([at + way * wide * .7, wide, -dug * .8])
		_once.append([at - way * wide * .7, wide, dug])
	_rest = QUIET


## Whatever is held to or swims by the surface, told of every step: it draws a
## wake as it goes, and rings the water as it breaks through or bobs in it.
## `under` is its height over the water at rest, `broad` how wide it is.
var _passing: Dictionary = {}
func passing(key: StringName, at: Vector3, under: float, broad: float, dt: float) -> void:
	if not ready_to_run or dt <= 0.0: return
	var last: Array = _passing.get(key, [])
	_passing[key] = [at, under, Time.get_ticks_msec()]
	if last.is_empty() or Time.get_ticks_msec() - int(last[2]) > 250: return
	var went := Vector2(at.x - last[0].x, at.z - last[0].z)
	if went.length() > 1.5: return # Set down elsewhere, not drawn there.
	var near := 1.0 - smoothstep(broad * .5, broad * .5 + .30, absf(under))
	if near <= 0.0: return
	draw_through(Vector2(last[0].x, last[0].z), Vector2(at.x, at.z), broad, near)
	var sinking := absf(under - float(last[1])) / dt
	if sinking > .22: _strike_softly(key, at, minf(sinking * broad * .55, .35) * near)


var _struck_at: Dictionary = {}
func _strike_softly(key: StringName, at: Vector3, force: float) -> void:
	# One ring to a dip, not one to a step.
	if Time.get_ticks_msec() - int(_struck_at.get(key, -9999)) < 170: return
	_struck_at[key] = Time.get_ticks_msec()
	strike(at, force)


## Drops thrown up that will come down again: [[seconds, at, force], ...]
func expect(drops: Array) -> void:
	if ready_to_run: _due.append_array(drops)


## The surface's height at a point, a few frames old.
func height_at(at: Vector3) -> float:
	_ask = Vector2(at.x, at.z)
	return told if ready_to_run and _rest > 0.0 else 0.0


## Bring the square over the fishing. A small ring far off does not call it away.
func _look_at(at: Vector2, force: float) -> void:
	var middle := (Vector2(_origin) + Vector2.ONE * N * .5) * CELL
	if _placed:
		var off := at.distance_to(middle)
		if off < SLACK or (_rest > 0.0 and force < .12): return
	var to := Vector2i(((at / CELL - Vector2.ONE * N * .5) / SNAP).round()) * SNAP
	if _placed: _moved += to - _origin
	_origin = to
	_placed = true
	_map_origin = to
	_map_row = 0
	_map.clear()


func _process(delta: float) -> void:
	if not ready_to_run or not _placed: return
	for i in range(_due.size() - 1, -1, -1):
		_due[i][0] -= delta
		if _due[i][0] <= 0.0:
			var drop: Array = _due.pop_at(i)
			_strikes.append([Vector2(drop[1].x, drop[1].z), .055, .0013 * drop[2], .0, .20])
	if _map_row < ROWS: _survey()
	if _rest <= 0.0:
		_once.clear()
		material.set_shader_parameter("live_at", Vector4.ZERO)
		return
	_rest -= delta
	# On a stream the rings go down with the water they are in.
	var flow = material.get_shader_parameter("flow")
	if flow is Vector2 and flow != Vector2.ZERO:
		_drift += (flow as Vector2).limit_length(.6) * delta / CELL
		var whole := Vector2i(_drift.floor())
		_moved -= whole
		_drift -= Vector2(whole)
	_late = minf(_late + delta, STEP * 3.0)
	var steps: Array[PackedFloat32Array] = []
	while _late >= STEP:
		_late -= STEP
		steps.append(_press())
	var stood := _origin - _map_used if _map_ready else Vector2i.ONE * 100000
	var ask := Vector2i.ONE * -1
	if _ask.is_finite(): ask = Vector2i((_ask / CELL).floor()) - _origin
	if not steps.is_empty():
		RenderingServer.call_on_render_thread(_run.bind(steps, _moved, stood, ask))
		_moved = Vector2i.ZERO
	var fade := smoothstep(0.0, 1.5, _rest)
	material.set_shader_parameter("live_at", Vector4((_origin.x + _drift.x) * CELL, (_origin.y + _drift.y) * CELL, 1.0 / SIZE, fade))


## What presses the grid in this step: four numbers each.
func _press() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for push: Array in _once:
		_add(out, push[0], push[1], -push[2])
	_once.clear()
	for i in range(_strikes.size() - 1, -1, -1):
		var s: Array = _strikes[i]
		# It goes in, the hole closes and springs up, and so on, less each time.
		var swing := sin(TAU * s[3] / s[4]) * exp(-s[3] / (s[4] * 1.15))
		_add(out, s[0], s[1], -s[2] * swing)
		s[3] += STEP
		if s[3] > s[4] * 4.0: _strikes.remove_at(i)
	return out


func _add(out: PackedFloat32Array, at: Vector2, radius: float, strength: float) -> void:
	if out.size() >= PUSHES * 4: return
	var c := at / CELL - Vector2(_origin) - _drift - Vector2.ONE * .5
	out.append_array([c.x, c.y, radius / CELL, strength])


## Which water is taken up by something: along each row, from where a ray at the
## surface goes into a thing to where one coming back does.
func _survey() -> void:
	var space := get_world_3d().direct_space_state
	var wide := CELL * 2.0
	var from_x := _map_origin.x * CELL
	for n in ROWS_A_FRAME:
		if _map_row >= ROWS: break
		var z := (_map_origin.y + _map_row * 2 + 1) * CELL
		_map.append_array(_row(space, Vector3(from_x, .02, z), Vector3(from_x + SIZE, .02, z), wide))
		_map_row += 1
	if _map_row < ROWS: return
	_map_ready = true
	_map_used = _map_origin
	RenderingServer.call_on_render_thread(_lay.bind(_map.duplicate()))


static func _row(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3, wide: float) -> PackedByteArray:
	var row := PackedByteArray()
	row.resize(ROWS)
	var into := _hits(space, a, b)
	var out := _hits(space, b, a)
	out.reverse()
	# Inside something at the start: solid up to the first way out.
	var edges: Array = []
	for x: float in into: edges.append([x, 1])
	for x: float in out: edges.append([x, -1])
	edges.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	var start := a.x if not edges.is_empty() and edges[0][1] == -1 else INF
	for e: Array in edges:
		if e[1] == 1: start = minf(start, e[0])
		elif start < INF:
			_fill(row, start - a.x, e[0] - a.x, wide)
			start = INF
	if start < INF: _fill(row, start - a.x, b.x - a.x, wide)
	return row


static func _fill(row: PackedByteArray, from: float, to: float, wide: float) -> void:
	for i in range(clampi(roundi(from / wide), 0, ROWS), clampi(maxi(roundi(to / wide), roundi(from / wide) + 1), 0, ROWS)): row[i] = 255


static func _hits(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> Array:
	var found: Array = []
	var ray := PhysicsRayQueryParameters3D.create(a, b)
	ray.hit_back_faces = false
	var way := (b - a).normalized()
	for i in 24:
		var hit := space.intersect_ray(ray)
		if hit.is_empty(): break
		found.append(hit.position.x)
		ray.from = hit.position + way * .04
		if (b - ray.from).dot(way) <= 0.0: break
	return found


# --- On the render thread -----------------------------------------------------

func _build() -> void:
	var rd := _rd
	if rd == null: return
	for code: String in [STEP_CODE, SHOW_CODE]:
		var source := RDShaderSource.new()
		source.source_compute = code
		var spirv := rd.shader_compile_spirv_from_source(source)
		if spirv == null or spirv.compile_error_compute != "":
			push_warning("LiveWater: " + (spirv.compile_error_compute if spirv != null else "no compiler"))
			return
		var shader := rd.shader_create_from_spirv(spirv)
		_shaders.append(shader)
		_pipes.append(rd.compute_pipeline_create(shader))
	for i in 2: _heights.append(_texture(rd, N, RenderingDevice.DATA_FORMAT_R32G32_SFLOAT))
	_shown = _texture(rd, N, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
	_stands = _texture(rd, ROWS, RenderingDevice.DATA_FORMAT_R8_UNORM)
	var none := PackedByteArray()
	none.resize(PUSHES * 16)
	_pushes = rd.storage_buffer_create(none.size(), none)
	_answer = rd.storage_buffer_create(4, PackedFloat32Array([0.0]).to_byte_array())
	for i in 2:
		_step_sets.append(rd.uniform_set_create([_image(0, _heights[i]), _image(1, _heights[1 - i]), _image(2, _stands), _buffer(3, _pushes)], _shaders[0], 0))
		_show_sets.append(rd.uniform_set_create([_image(0, _heights[i]), _image(1, _shown), _image(2, _stands), _buffer(3, _answer)], _shaders[1], 0))
	_begin.call_deferred()


func _begin() -> void:
	if _rd == null: return
	_picture.texture_rd_rid = _shown
	material.set_shader_parameter("live_map", _picture)
	ready_to_run = true


static func _texture(rd: RenderingDevice, size: int, format: int) -> RID:
	var f := RDTextureFormat.new()
	f.format = format
	f.width = size
	f.height = size
	f.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	var made := rd.texture_create(f, RDTextureView.new(), [])
	rd.texture_clear(made, Color(0, 0, 0, 0), 0, 1, 0, 1)
	return made


static func _image(binding: int, rid: RID) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	u.binding = binding
	u.add_id(rid)
	return u


static func _buffer(binding: int, rid: RID) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	u.binding = binding
	u.add_id(rid)
	return u


func _lay(bytes: PackedByteArray) -> void:
	if _rd != null: _rd.texture_update(_stands, 0, bytes)


func _run(steps: Array[PackedFloat32Array], moved: Vector2i, stood: Vector2i, ask: Vector2i) -> void:
	var rd := _rd
	if rd == null or _show_sets.is_empty(): return
	for pushes in steps:
		if not pushes.is_empty(): rd.buffer_update(_pushes, 0, pushes.size() * 4, pushes.to_byte_array())
		var p := PackedByteArray()
		p.resize(32)
		for i in 4: p.encode_s32(i * 4, [moved.x, moved.y, stood.x, stood.y][i])
		p.encode_float(16, pow(SPEED * STEP / CELL, 2.0))
		p.encode_float(20, KEEP)
		p.encode_s32(24, pushes.size() / 4)
		p.encode_s32(28, N)
		_dispatch(rd, _pipes[0], _step_sets[_turn], p)
		_turn = 1 - _turn
		moved = Vector2i.ZERO
	var q := PackedByteArray()
	q.resize(32)
	for i in 4: q.encode_s32(i * 4, [ask.x, ask.y, stood.x, stood.y][i])
	q.encode_float(16, CELL)
	q.encode_s32(28, N)
	_dispatch(rd, _pipes[1], _show_sets[_turn], q)
	if ask.x >= 0 and not _asking:
		_asking = rd.buffer_get_data_async(_answer, _heard) == OK


func _heard(bytes: PackedByteArray) -> void:
	_asking = false
	if bytes.size() >= 4: told = bytes.decode_float(0)


static func _dispatch(rd: RenderingDevice, pipe: RID, uniforms: RID, constants: PackedByteArray) -> void:
	var list := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(list, pipe)
	rd.compute_list_bind_uniform_set(list, uniforms, 0)
	rd.compute_list_set_push_constant(list, constants, constants.size())
	rd.compute_list_dispatch(list, N / 8, N / 8, 1)
	rd.compute_list_end()
