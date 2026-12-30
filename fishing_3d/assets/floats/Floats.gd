extends RefCounted
## The floats of docs/RIG_SHAPES.md, true to life: a thin body on a
## carbon leg under a thin banded antenna, turned in code. Metres. The origin
## is where the resting float meets the water and +Y is up.
## assets/StrikeFloat.gd stays the float of the places not yet told apart.

const Finish := preload("res://assets/floats/Float.gdshader")
## body: its widest, total: eye to antenna tip, above: dry when at rest.
## antenna and leg are lengths, the body takes what is left; antenna_wide and
## leg_wide are thicknesses.
const SPECS := {
	&"slim": {"body": .012, "total": .28, "above": .05, "antenna": .12, "leg": .05, "antenna_wide": .0014, "leg_wide": .0012},
	&"short": {"body": .010, "total": .18, "above": .03, "antenna": .08, "leg": .03, "antenna_wide": .0012, "leg_wide": .0011},
	&"long": {"body": .014, "total": .38, "above": .06, "antenna": .16, "leg": .07, "antenna_wide": .0016, "leg_wide": .0013},
	# The sea's: the line runs through it. Its bright head alone stands out.
	&"hole": {"body": .027, "total": .035, "above": .011},
}
## The hole float's outline from its foot to its crown: share of its height and
## of its widest radius. The hole is as wide as the first and the last row.
const BARREL := [[0.0, .13], [.02, .42], [.14, .74], [.34, .95], [.52, 1.0], [.70, .97], [.86, .80], [.96, .50], [1.0, .13]]
const HEAD := Color("ff4a12")
const HEAD_RING := Color("fff6bd")
const FOOT := Color("20262b")
## One mark of the antenna, counted down from its tip: bright, dark, bright,
## dark, so how far the float has risen can be read far off.
const MARK := .033
const MARKS := [Color("ff4614"), Color("1b1f23"), Color("fff6bd"), Color("1b1f23")]
const CARBON := Color("23272b")
const RUBBER := Color("14171a")
const WOOD := Color("8a5a30")
const WOOD_DARK := Color("3a2416")
const BRASS := Color("b08a4a")
## The body's outline from its foot to its shoulder: share of its length and of
## its widest radius.
const SPINDLE := [[.06, .24], [.16, .47], [.30, .74], [.45, .92], [.60, 1.0], [.72, .95], [.83, .74], [.93, .42]]
## Told to the shader in UV2.y.
enum Part { CARBON_LEG, BODY, ANTENNA, EYE }
const BODY_SIDES := 32
const THIN_SIDES := 12
const EASE := 4
## The eye's length at the foot of the leg.
const EYE_LONG := .008
## How far past the mesh the shader may widen the antenna, for culling.
const WIDENED := .08


static func spec(model: StringName) -> Dictionary: return SPECS.get(model, SPECS[&"slim"])


## Height of the antenna's tip: the night light is clipped here.
static func top_at(model: StringName) -> float: return spec(model).above


## Height of the eye at the foot of the leg, where the line is tied.
static func tie_at(model: StringName) -> float: return spec(model).above - spec(model).total


static func build(model: StringName) -> MeshInstance3D:
	if model == &"hole": return _finished(_barrel())
	var row := spec(model)
	var top := top_at(model)
	var foot := tie_at(model)
	var body_foot: float = foot + row.leg
	var shoulder: float = top - row.antenna
	var leg_radius: float = row.leg_wide * .5
	var antenna_radius: float = row.antenna_wide * .5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# The eye the line is tied to, a short rubber sleeve on the foot of the leg.
	var eye := leg_radius * 2.2
	_turn(st, PackedVector2Array([Vector2(0, foot), Vector2(eye, foot + .0012), Vector2(eye, foot + EYE_LONG - .0012), Vector2(leg_radius * .5, foot + EYE_LONG)]), RUBBER, Part.EYE, THIN_SIDES)
	_turn(st, PackedVector2Array([Vector2(leg_radius, foot + EYE_LONG * .5), Vector2(leg_radius, body_foot)]), CARBON, Part.CARBON_LEG, THIN_SIDES)

	var outline := PackedVector2Array([Vector2(leg_radius, body_foot)])
	for point in SPINDLE:
		outline.append(Vector2(row.body * .5 * point[1], lerpf(body_foot, shoulder, point[0])))
	outline.append(Vector2(antenna_radius, shoulder))
	outline = _eased(outline)
	for i in outline.size() - 1:
		var share := ((outline[i].y + outline[i + 1].y) * .5 - body_foot) / (shoulder - body_foot)
		var colour := WOOD_DARK if share < .3 else WOOD
		if (share >= .28 and share < .33) or share >= .93: colour = BRASS
		_turn_step(st, outline, i, colour, Part.BODY, BODY_SIDES)

	# The antenna, mark by mark from its tip down, closed with a rounded end.
	var mark := 0
	var high := top
	while high > shoulder + .0001:
		var low := maxf(shoulder, high - MARK)
		var rows := PackedVector2Array([Vector2(antenna_radius, low), Vector2(antenna_radius, high)])
		if mark == 0:
			rows = PackedVector2Array([Vector2(antenna_radius, low), Vector2(antenna_radius, high - antenna_radius), Vector2(antenna_radius * .7, high - antenna_radius * .3), Vector2(0, high)])
		_turn(st, rows, MARKS[mark % MARKS.size()], Part.ANTENNA, THIN_SIDES, antenna_radius)
		high = low
		mark += 1

	return _finished(st)


## A stout barrel, dark under the water line, a pale ring and a bright head.
static func _barrel() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var row: Dictionary = SPECS[&"hole"]
	var foot := tie_at(&"hole")
	var outline := PackedVector2Array()
	for point in BARREL: outline.append(Vector2(row.body * .5 * point[1], foot + row.total * point[0]))
	outline = _eased(outline)
	for i in outline.size() - 1:
		var middle := (outline[i].y + outline[i + 1].y) * .5
		var colour := FOOT if middle < -.0005 else (HEAD_RING if middle < .0022 else HEAD)
		_turn_step(st, outline, i, colour, Part.BODY, BODY_SIDES, maxf(outline[i].x, outline[i + 1].x) if middle > 0.0 else 0.0)
	# The brass of the hole, seen from above.
	var hole: float = row.body * .5 * .13
	_turn(st, PackedVector2Array([Vector2(hole, top_at(&"hole")), Vector2(hole * .2, top_at(&"hole") - .0006)]), WOOD_DARK, Part.EYE, THIN_SIDES)
	return st


static func _finished(st: SurfaceTool) -> MeshInstance3D:
	st.index()
	var finish := ShaderMaterial.new()
	finish.shader = Finish
	var made := MeshInstance3D.new()
	made.name = "Float"
	made.mesh = st.commit()
	made.material_override = finish
	made.custom_aabb = made.mesh.get_aabb().grow(WIDENED)
	# The antenna is widened for the eye looking at it, not for the sun.
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return made


## The outline with its corners eased: each span cut into EASE steps.
static func _eased(points: PackedVector2Array) -> PackedVector2Array:
	var line := PackedVector2Array()
	var last := points.size() - 1
	for i in last:
		for k in EASE:
			var at := points[i].cubic_interpolate(points[i + 1], points[maxi(i - 1, 0)], points[mini(i + 2, last)], k / float(EASE))
			line.append(Vector2(maxf(0.0, at.x), at.y))
	line.append(points[last])
	return line


## Turns an outline of (radius, height) rows, lowest first, about the Y axis.
static func _turn(st: SurfaceTool, rows: PackedVector2Array, colour: Color, part: Part, sides: int, widen := 0.0) -> void:
	for i in rows.size() - 1:
		_turn_step(st, rows, i, colour, part, sides, widen)


## One band of the turned outline. widen: the radius the shader holds to a
## least width on screen, 0 for parts it leaves alone. Wound clockwise as seen
## from outside, which Godot takes for the front.
static func _turn_step(st: SurfaceTool, rows: PackedVector2Array, i: int, colour: Color, part: Part, sides: int, widen := 0.0) -> void:
	var lean := []
	for k in [i, i + 1]:
		# A straight rod's ends stay square to it; a curve leans with its neighbours.
		var way: Vector2 = rows[i + 1] - rows[i]
		if part == Part.BODY: way = rows[mini(k + 1, rows.size() - 1)] - rows[maxi(k - 1, 0)]
		lean.append(Vector2(way.y, -way.x).normalized())
	for j in sides:
		for corner in [0, 1, 2, 2, 1, 3]:
			var share: float = (j + int(corner) % 2) / float(sides)
			var radial := Vector3(cos(TAU * share), 0, sin(TAU * share))
			var end := 0 if corner < 2 else 1
			var point := rows[i + end]
			var normal: Vector2 = lean[end]
			st.set_color(colour)
			st.set_uv(Vector2(share, point.y))
			st.set_uv2(Vector2(widen, part))
			st.set_normal((radial * normal.x + Vector3.UP * normal.y).normalized())
			st.add_vertex(radial * point.x + Vector3.UP * point.y)
