extends Node3D
const HarborTrace := preload('res://tools/HarborArrivalTrace.gd') # HARBOR_TRACE_ONLY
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
layout(push_constant) uniform P { ivec2 moved; vec2 stood; float pull; float keep; int count; int size; } p;
bool solid(ivec2 c) {
	ivec2 m = ivec2(floor((vec2(c) + 0.5 + p.stood) * 0.5));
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
layout(push_constant) uniform P { ivec2 ask; vec2 stood; float cell; float a; int b; int size; } p;
bool solid(ivec2 c) {
	ivec2 m = ivec2(floor((vec2(c) + 0.5 + p.stood) * 0.5));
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

## What lies on the graphics card for one stay in the tree. Only the render
## thread touches it after it is made, in the order it was asked to, so it is
## never freed before it is built nor built after it is freed. The calls carry
## it along (bound), which keeps it alive until the last of them has run.
class Card:
	var rd: RenderingDevice
	var shaders: Array[RID] = []
	var pipes: Array[RID] = []
	var heights: Array[RID] = []
	var shown := RID()
	var stands := RID()
	var pushes := RID()
	var answer := RID()
	var step_sets: Array[RID] = []
	var show_sets: Array[RID] = []
	var turn := 0
	var built := false
	var asking := false
	var told := 0.0 # The height last heard,
	var told_at := Vector2.INF # and where.

var _rd: RenderingDevice
var _card: Card
var _picture: Texture2DRD
var _origin := Vector2i.ZERO # The square's first cell, in cells of the world.
var _moved := Vector2i.ZERO # Cells its waves have yet to be carried over.
var _sent := Vector2i.ZERO # And were, with the last steps.
var _placed := false
var _late := 0.0
var _gone := 0.0 # Metres drawn so far.
var _drift := Vector2.ZERO # Of the whole square down the stream, in cells, under one.
var _rest := 0.0
var _live_bound := false # The shader defaults to an empty ripple square.
var _strikes: Array = [] # [at, radius, strength, age, period]
var _once: Array = [] # [at, radius, strength]: pressed for one step.
var _due: Array = [] # [seconds left, at, force]: drops still in the air.
var _ask := Vector2.INF
# What stands in the water, read a few rows at a time.
var _map := PackedByteArray()
var _map_origin := Vector2i.ZERO
var _map_row := ROWS
var _map_used := Vector2i.ZERO
var _map_ready := false
# Reuse the main-thread query objects across the rows of a survey.
var _survey_ray := PhysicsRayQueryParameters3D.new()
var _survey_point := PhysicsPointQueryParameters3D.new()


## False where there is no rendering device to run it on. Nothing is made on the
## card yet: a place built ahead of need may be thrown away unseen.
func setup(water: ShaderMaterial) -> bool:
	name = "LiveWater"
	material = water
	_rd = RenderingServer.get_rendering_device()
	if is_inside_tree(): _enter_tree()
	return _rd != null


func _enter_tree() -> void:
	if _rd == null or _card != null: return
	_card = Card.new()
	_card.rd = _rd
	RenderingServer.call_on_render_thread(_build.bind(_card, _begin.bind(_card)))


func _exit_tree() -> void:
	HarborTrace.mark("live_water.exit.begin") # HARBOR_TRACE_ONLY
	ready_to_run = false
	if material != null:
		material.set_shader_parameter("live_at", Vector4.ZERO)
		material.set_shader_parameter("live_map", null)
	if _picture != null: _picture.texture_rd_rid = RID()
	_picture = null
	HarborTrace.mark("live_water.texture_detach.done") # HARBOR_TRACE_ONLY
	if _card != null: HarborTrace.thread_mark('live_water.card_free.submit', _card.get_instance_id()) # HARBOR_TRACE_ONLY
	if _card != null: RenderingServer.call_on_render_thread(_free_card.bind(_card))
	HarborTrace.mark("live_water.free_submit.done") # HARBOR_TRACE_ONLY
	_card = null
	_map_ready = false
	_placed = false
	_rest = 0.0
	_live_bound = false
	HarborTrace.mark("live_water.exit.end") # HARBOR_TRACE_ONLY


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
func passing(key: StringName, at: Vector3, under: float, broad: float, dt: float, wake: float = 1.0) -> void:
	if not ready_to_run or dt <= 0.0: return
	var last: Array = _passing.get(key, [])
	_passing[key] = [at, under, Time.get_ticks_msec()]
	if last.is_empty() or Time.get_ticks_msec() - int(last[2]) > 250: return
	var went := Vector2(at.x - last[0].x, at.z - last[0].z)
	if went.length() > 1.5: return # Set down elsewhere, not drawn there.
	var near := (1.0 - smoothstep(broad * .5, broad * .5 + .30, absf(under))) * clampf(wake, 0.0, 1.0)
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
	# Not what was heard of another place, or of where the float lay before.
	if not ready_to_run or _rest <= 0.0 or _cell_of(_ask).x < 0 or _card.told_at.distance_to(_ask) > .25: return 0.0
	return _card.told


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
		if _live_bound:
			material.set_shader_parameter("live_at", Vector4.ZERO)
			_live_bound = false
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
	# Between steps the picture on the card is still the last one: where it lies
	# is told only together with the steps that carry it there.
	if steps.is_empty(): return
	var corner := Vector2(_origin) + _drift
	var stood := corner - Vector2(_map_used) if _map_ready else Vector2.ONE * 1e6
	RenderingServer.call_on_render_thread(_run.bind(_card, steps, _moved, stood, _cell_of(_ask), _ask))
	_sent = _moved
	_moved = Vector2i.ZERO
	material.set_shader_parameter("live_at", Vector4(corner.x * CELL, corner.y * CELL, 1.0 / SIZE, smoothstep(0.0, 1.5, _rest)))
	_live_bound = true


## The cell of the square a point lies in, (-1, -1) outside it.
func _cell_of(at: Vector2) -> Vector2i:
	if not at.is_finite(): return Vector2i.ONE * -1
	var c := Vector2i((at / CELL - Vector2(_origin) - _drift).floor())
	return c if Rect2i(0, 0, N, N).has_point(c) else Vector2i.ONE * -1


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
	# A tide lifts and lowers it.
	var sheet = get_parent().get("water")
	var top := (sheet as Node3D).global_position.y + .02 if sheet is Node3D and sheet.is_inside_tree() else .02
	for n in ROWS_A_FRAME:
		if _map_row >= ROWS: break
		var z := (_map_origin.y + _map_row * 2 + 1) * CELL
		_map.append_array(_row(space, Vector3(from_x, top, z), Vector3(from_x + SIZE, top, z), wide, _survey_ray, _survey_point))
		_map_row += 1
	if _map_row < ROWS: return
	_map_ready = true
	_map_used = _map_origin
	RenderingServer.call_on_render_thread(_lay.bind(_card, _map.duplicate()))


static func _row(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3, wide: float,
		ray: PhysicsRayQueryParameters3D = null, point: PhysicsPointQueryParameters3D = null) -> PackedByteArray:
	var row := PackedByteArray()
	row.resize(ROWS)
	if ray == null: ray = PhysicsRayQueryParameters3D.new()
	if point == null: point = PhysicsPointQueryParameters3D.new()
	var into := _hits(space, a, b, ray)
	var out := _hits(space, b, a, ray)
	# A solid shape can be asked whether a point lies in it: once between each
	# two places where the ray met anything. Two that share a face, one inside
	# another, or one longer than the row are all told right this way.
	var marks: Array[float] = [a.x, b.x]
	for hit: Array in into + out: marks.append(hit[0])
	marks.sort()
	for i in marks.size() - 1:
		if marks[i + 1] - marks[i] < .005: continue
		point.position = Vector3((marks[i] + marks[i + 1]) * .5, a.y, a.z)
		if not space.intersect_point(point, 1).is_empty(): _fill(row, marks[i] - a.x, marks[i + 1] - a.x, wide)
	# A shell (a mesh, a ground) has no inside to ask after: each is gone into
	# and out of in turn, and one first met on the way out held the row's start.
	var shells := {}
	for hit: Array in into:
		if hit[1] != null: shells.get_or_add(hit[1], []).append([hit[0], 1])
	for hit: Array in out:
		if hit[1] != null: shells.get_or_add(hit[1], []).append([hit[0], -1])
	for edges: Array in shells.values():
		edges.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
		var start := a.x if edges[0][1] == -1 else INF
		for e: Array in edges:
			if e[1] == 1: start = minf(start, e[0])
			elif start < INF:
				_fill(row, start - a.x, e[0] - a.x, wide)
				start = INF
		if start < INF: _fill(row, start - a.x, b.x - a.x, wide)
	# A row that meets no shell at all lies in open water, or wholly under a
	# straight bank: there a ray from above goes into the ground and not out.
	if shells.is_empty():
		var mid := (a + b) * .5
		var deep := {}
		for hit: Array in _hits(space, mid + Vector3.UP * 80.0, mid, ray):
			if hit[1] != null: deep[hit[1]] = deep.get(hit[1], 0) + 1
		for hit: Array in _hits(space, mid, mid + Vector3.UP * 80.0, ray):
			if hit[1] != null: deep[hit[1]] = deep.get(hit[1], 0) - 1
		for more: int in deep.values():
			if more > 0: row.fill(255)
	return row


static func _fill(row: PackedByteArray, from: float, to: float, wide: float) -> void:
	for i in range(clampi(roundi(from / wide), 0, ROWS), clampi(maxi(roundi(to / wide), roundi(from / wide) + 1), 0, ROWS)): row[i] = 255


## Where a ray goes into things, and which shell it was (null for a solid).
static func _hits(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3, ray: PhysicsRayQueryParameters3D) -> Array:
	var found: Array = []
	ray.from = a
	ray.to = b
	ray.hit_back_faces = false
	var way := (b - a).normalized()
	for i in 24:
		var hit := space.intersect_ray(ray)
		if hit.is_empty(): break
		var shape := PhysicsServer3D.body_get_shape(hit.rid, hit.shape)
		var hollow := PhysicsServer3D.shape_get_type(shape) in [PhysicsServer3D.SHAPE_CONCAVE_POLYGON, PhysicsServer3D.SHAPE_HEIGHTMAP]
		found.append([hit.position.x, [hit.rid, hit.shape] if hollow else null])
		ray.from = hit.position + way * .04
		if (b - ray.from).dot(way) <= 0.0: break
	return found


func _begin(card: Card) -> void:
	# It may have left the tree, and even come back, since this was asked for.
	if card != _card: return
	_picture = Texture2DRD.new()
	_picture.texture_rd_rid = card.shown
	material.set_shader_parameter("live_map", _picture)
	ready_to_run = true


# --- On the render thread -----------------------------------------------------

static func _build(card: Card, done: Callable) -> void:
	var rd := card.rd
	for code: String in [STEP_CODE, SHOW_CODE]:
		var source := RDShaderSource.new()
		source.source_compute = code
		var spirv := rd.shader_compile_spirv_from_source(source)
		if spirv == null or spirv.compile_error_compute != "":
			push_warning("LiveWater: " + (spirv.compile_error_compute if spirv != null else "no compiler"))
			_free_card(card)
			return
		var shader := rd.shader_create_from_spirv(spirv)
		card.shaders.append(shader)
		if shader.is_valid(): card.pipes.append(rd.compute_pipeline_create(shader))
	for i in 2: card.heights.append(_texture(rd, N, RenderingDevice.DATA_FORMAT_R32G32_SFLOAT))
	card.shown = _texture(rd, N, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
	card.stands = _texture(rd, ROWS, RenderingDevice.DATA_FORMAT_R8_UNORM)
	var none := PackedByteArray()
	none.resize(PUSHES * 16)
	card.pushes = rd.storage_buffer_create(none.size(), none)
	card.answer = rd.storage_buffer_create(4, PackedFloat32Array([0.0]).to_byte_array())
	if not _whole(card.shaders + card.pipes + card.heights + ([card.shown, card.stands, card.pushes, card.answer] as Array[RID])):
		push_warning("LiveWater: the card would not hold it")
		_free_card(card)
		return
	for i in 2:
		card.step_sets.append(rd.uniform_set_create([_image(0, card.heights[i]), _image(1, card.heights[1 - i]), _image(2, card.stands), _buffer(3, card.pushes)], card.shaders[0], 0))
		card.show_sets.append(rd.uniform_set_create([_image(0, card.heights[i]), _image(1, card.shown), _image(2, card.stands), _buffer(3, card.answer)], card.shaders[1], 0))
	if not _whole(card.step_sets + card.show_sets):
		_free_card(card)
		return
	card.built = true
	done.call_deferred()


static func _whole(rids: Array) -> bool:
	return rids.all(func(rid: RID) -> bool: return rid.is_valid())


static func _free_card(card: Card) -> void:
	HarborTrace.thread_mark('live_water.card_free.begin', card.get_instance_id()) # HARBOR_TRACE_ONLY
	card.built = false
	for rid: RID in card.step_sets + card.show_sets + card.pipes + card.shaders + card.heights + ([card.shown, card.stands, card.pushes, card.answer] as Array[RID]):
		if rid.is_valid(): card.rd.free_rid(rid)
	HarborTrace.thread_mark('live_water.card_free.rids_done', card.get_instance_id()) # HARBOR_TRACE_ONLY
	for kept: Array in [card.step_sets, card.show_sets, card.pipes, card.shaders, card.heights]: kept.clear()
	card.shown = RID()
	card.stands = RID()
	card.pushes = RID()
	card.answer = RID()
	HarborTrace.thread_mark('live_water.card_free.end', card.get_instance_id()) # HARBOR_TRACE_ONLY


static func _texture(rd: RenderingDevice, size: int, format: int) -> RID:
	var f := RDTextureFormat.new()
	f.format = format
	f.width = size
	f.height = size
	f.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	var made := rd.texture_create(f, RDTextureView.new(), [])
	if made.is_valid(): rd.texture_clear(made, Color(0, 0, 0, 0), 0, 1, 0, 1)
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


static func _lay(card: Card, bytes: PackedByteArray) -> void:
	if card.built: card.rd.texture_update(card.stands, 0, bytes)


static func _run(card: Card, steps: Array[PackedFloat32Array], moved: Vector2i, stood: Vector2, ask: Vector2i, at: Vector2) -> void:
	if not card.built: return
	var rd := card.rd
	for pushes in steps:
		if not pushes.is_empty(): rd.buffer_update(card.pushes, 0, pushes.size() * 4, pushes.to_byte_array())
		var p := PackedByteArray()
		p.resize(32)
		p.encode_s32(0, moved.x)
		p.encode_s32(4, moved.y)
		p.encode_float(8, stood.x)
		p.encode_float(12, stood.y)
		p.encode_float(16, pow(SPEED * STEP / CELL, 2.0))
		p.encode_float(20, KEEP)
		p.encode_s32(24, pushes.size() / 4)
		p.encode_s32(28, N)
		_dispatch(rd, card.pipes[0], card.step_sets[card.turn], p)
		card.turn = 1 - card.turn
		moved = Vector2i.ZERO
	var q := PackedByteArray()
	q.resize(32)
	q.encode_s32(0, ask.x)
	q.encode_s32(4, ask.y)
	q.encode_float(8, stood.x)
	q.encode_float(12, stood.y)
	q.encode_float(16, CELL)
	q.encode_s32(28, N)
	_dispatch(rd, card.pipes[1], card.show_sets[card.turn], q)
	if ask.x >= 0 and not card.asking:
		card.asking = rd.buffer_get_data_async(card.answer, _heard.bind(card, at)) == OK


static func _heard(bytes: PackedByteArray, card: Card, at: Vector2) -> void:
	card.asking = false
	if bytes.size() < 4: return
	card.told = bytes.decode_float(0)
	card.told_at = at


static func _dispatch(rd: RenderingDevice, pipe: RID, uniforms: RID, constants: PackedByteArray) -> void:
	var list := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(list, pipe)
	rd.compute_list_bind_uniform_set(list, uniforms, 0)
	rd.compute_list_set_push_constant(list, constants, constants.size())
	rd.compute_list_dispatch(list, N / 8, N / 8, 1)
	rd.compute_list_end()
