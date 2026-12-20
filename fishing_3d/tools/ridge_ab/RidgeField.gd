extends RefCounted
## Photoreal tier experiment, desktop only and opt-in (no map builds it;
## tools/ridge_ab/ridge_ab_preview.gd does, for an A/B look). This folder has
## a .gdignore, so the editor never scans it: no UID, no import, and no
## export (web or desktop) carries these files. One stretch of
## MapBase.ridges() rebuilt as a dense heightfield turned into meshes with
## three levels of detail, instead of _ridges_lit()'s single 16-row strip.
##
## The stretch keeps its place: the same arc round the same centre, the same
## front foot (4 m under the water) and back edge, and the skyline of the
## ridge it stands in for (its crest height along the arc, read from that
## ridge's own mesh). What changes is the ground between: a front face that
## rises from a gentle foot to a steep upper slope, cut by V-shaped gullies
## that run down it (wandering, with smaller side gullies higher up, deepest
## mid-slope, notching the crest a little where they start), with ridged
## noise for rock and spur detail, on a master grid about half a metre apart.
## Hollowness (COLOR.r, gullies darker) is read from that grid, so the paint
## is Mountain.gdshader's with the same numbers as the stretch it replaces.
##
## The grid is cut into CHUNKS pieces along the arc; each piece has one mesh
## per level (every 1st, 2nd and 4th sample), shown by distance with
## visibility ranges. Normals come from the master grid at each level's own
## spacing, so neighbouring pieces at different levels shade alike, and a
## short skirt hangs from each piece's two side edges, so no gap shows where
## a finer piece meets a coarser one.

## Master grid intervals along the arc and across it (front foot to back).
const ALONG := 768
const ACROSS := 96
const CHUNKS := 12
## Each level keeps every n-th master sample and is drawn from begin to end
## metres from the eye (end 0: no limit), with MARGIN either side so a piece
## at the border does not flicker between two levels.
const LOD_STEP := [1, 2, 4]
const LOD_BEGIN := [0.0, 160.0, 340.0]
const LOD_END := [160.0, 340.0, 0.0]
const MARGIN := 8.0
## How far the skirts hang below a piece's side edges.
const SKIRT := 3.0

var center := Vector3.ZERO
var radius := 0.0
var a0 := 0.0
var a1 := 0.0
var top := 0.0
var depth := 0.0
## The master grid, row by row (front foot first), ALONG+1 samples a row.
var points := PackedVector3Array()
var heights := PackedFloat32Array()
var hollows := PackedFloat32Array()
## Triangles per level, skirts included, and the pieces' nodes (one per
## piece, its levels as children).
var tris := [0, 0, 0]
var pieces: Array[Node3D] = []
var _warp := FastNoiseLite.new()
var _gully := FastNoiseLite.new()
var _branch := FastNoiseLite.new()
var _meander := FastNoiseLite.new()
var _rock := FastNoiseLite.new()


func _init(at: Vector3, r: float, from_angle: float, to_angle: float, height: float, salt := 0) -> void:
	center = at
	radius = r
	a0 = from_angle
	a1 = to_angle
	top = height
	# As _ridges_lit(): the strip runs from 70% of this in front of the arc
	# to 30% behind it.
	depth = height * 2.4
	var k := 0
	for n: FastNoiseLite in [_warp, _gully, _branch, _meander, _rock]:
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.fractal_type = FastNoiseLite.FRACTAL_NONE
		n.frequency = 1.0
		n.seed = 7130 + salt * 31 + k
		k += 1


## The crest height of a _ridges_lit() strip along its arc: per column of
## its mesh (cols across, rows deep), the highest of its rows.
static func crest_of(mesh: ArrayMesh, cols: int, rows: int) -> PackedFloat32Array:
	var verts: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var out := PackedFloat32Array()
	out.resize(cols)
	for i in cols:
		var best := -INF
		for j in rows:
			best = maxf(best, verts[j * cols + i].y)
		out[i] = best
	return out


## Builds the master grid under the given skyline (crest heights spread
## evenly from a0 to a1).
func build_field(crest: PackedFloat32Array) -> void:
	var cols := ALONG + 1
	var rows := ACROSS + 1
	points.resize(cols * rows)
	heights.resize(cols * rows)
	hollows.resize(cols * rows)
	var d0 := -depth * .7
	var d1 := depth * .3
	for i in cols:
		var u := float(i) / ALONG
		var a := lerpf(a0, a1, u)
		var dir := Vector3(sin(a), 0, -cos(a))
		var s := a * radius
		var x := u * (crest.size() - 1)
		var c0 := mini(int(x), crest.size() - 2)
		var ridge_h := lerpf(crest[c0], crest[c0 + 1], x - c0)
		# The crest line wanders a few metres in and out.
		var dc := depth * .05 + 3.0 * _meander.get_noise_2d(s / 70.0, .5)
		for j in rows:
			var d := lerpf(d0, d1, float(j) / ACROSS)
			var h := _height(s, d, dc, d0, d1, ridge_h)
			points[j * cols + i] = center + dir * (radius + d) + Vector3(0, h, 0)
			heights[j * cols + i] = h
	# Hollowness: how far a sample sits below the mean of a ring about 4 m out.
	var ring := 7
	var norm := top * .08
	for j in rows:
		for i in cols:
			var sum := 0.0
			for o: Vector2i in [Vector2i(ring, 0), Vector2i(-ring, 0), Vector2i(0, ring), Vector2i(0, -ring),
					Vector2i(ring, ring), Vector2i(-ring, -ring), Vector2i(ring, -ring), Vector2i(-ring, ring)]:
				sum += heights[clampi(j + o.y, 0, rows - 1) * cols + clampi(i + o.x, 0, cols - 1)]
			hollows[j * cols + i] = clampf((sum / 8.0 - heights[j * cols + i]) / norm, 0.0, 1.0)


## The ground's height at arc distance s and depth d (front foot d0, crest
## line dc, back edge d1), under a crest ridge_h high.
func _height(s: float, d: float, dc: float, d0: float, d1: float, ridge_h: float) -> float:
	var front := d < dc
	var t := clampf((d - d0) / (dc - d0), 0.0, 1.0)
	var tb := clampf((d - dc) / (d1 - dc), 0.0, 1.0)
	# Front: a gentle foot, a steep upper slope, a rounded crest. Back: a
	# slower fall, as _ridges_lit()'s.
	var p := pow(sin(t * PI * .5), 1.4) if front else 1.0 - .6 * pow(tb, 1.3)
	# Gullies: V-shaped where the noise crosses zero, wandering along the
	# arc as they run down, deepest mid-slope; side gullies higher up.
	var ws := s + 6.0 * _warp.get_noise_2d(s / 50.0, d / 45.0)
	var g1 := absf(_gully.get_noise_2d(ws / 45.0, d / 160.0))
	var ws2 := ws + 6.0 * _meander.get_noise_2d(s / 20.0 + 9.0, d / 12.0)
	var g2 := absf(_branch.get_noise_2d(ws2 / 16.0 + 40.0, d / 45.0))
	var cut := pow(maxf(0.0, 1.0 - g1 / .5), 1.6)
	var cut2 := pow(maxf(0.0, 1.0 - g2 / .32), 2.0) * clampf(t * 1.3, 0.0, 1.0)
	var e := pow(sin(PI * clampf(t * .85 + .08, 0.0, 1.0)), .7)
	var gul := e * (.34 * cut + .12 * cut2)
	if not front:
		gul *= pow(1.0 - tb, 1.5)
	var h := ridge_h * (p - gul)
	if front:
		h -= 4.0 * (1.0 - p)
	# Ridged multifractal detail: rock ribs and spurs.
	h += .06 * ridge_h * p * (_ridged(s / 24.0, d / 24.0) - .5)
	return h


func _ridged(x: float, y: float) -> float:
	var sum := 0.0
	var amp := .5
	var f := 1.0
	var w := 1.0
	for o in 4:
		var n := 1.0 - absf(_rock.get_noise_2d(x * f + o * 17.0, y * f))
		n = n * n * w
		w = clampf(n * 2.0, 0.0, 1.0)
		sum += n * amp
		amp *= .5
		f *= 2.0
	return sum


## Meshes the master grid: CHUNKS pieces along the arc, each with one
## MeshInstance3D per level, painted with `material`. Adds them to `parent`
## and returns the node that holds them.
func build_meshes(parent: Node3D, material: Material) -> Node3D:
	var holder := Node3D.new()
	holder.name = 'RidgeFieldB'
	parent.add_child(holder)
	var cols := ALONG + 1
	var per := int(ALONG / float(CHUNKS))
	for c in CHUNKS:
		var i0 := c * per
		var i1 := i0 + per
		# The piece's origin is the middle of its box, which is where its
		# distance to the eye is measured from.
		var box := AABB(points[i0], Vector3.ZERO)
		for j in ACROSS + 1:
			for i in range(i0, i1 + 1):
				box = box.expand(points[j * cols + i])
		var piece := Node3D.new()
		piece.name = 'Piece%d' % c
		piece.position = box.get_center()
		holder.add_child(piece)
		pieces.append(piece)
		for level in LOD_STEP.size():
			var step: int = LOD_STEP[level]
			var o := MeshInstance3D.new()
			o.name = 'Lod%d' % level
			o.mesh = _mesh(i0, i1, step, piece.position, level)
			o.material_override = material
			o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			o.visibility_range_begin = LOD_BEGIN[level]
			o.visibility_range_end = LOD_END[level]
			o.visibility_range_begin_margin = MARGIN if level > 0 else 0.0
			o.visibility_range_end_margin = MARGIN if level < LOD_STEP.size() - 1 else 0.0
			piece.add_child(o)
	return holder


## Which level a piece shows from `eye` (as its visibility ranges pick, at
## the middle of the margins).
func level_at(piece: Node3D, eye: Vector3) -> int:
	var dist := eye.distance_to(piece.global_position)
	for level in LOD_STEP.size():
		var end: float = LOD_END[level]
		if end <= 0.0 or dist < end:
			return level
	return LOD_STEP.size() - 1


func _mesh(i0: int, i1: int, step: int, origin: Vector3, level: int) -> ArrayMesh:
	var cols := ALONG + 1
	var rows := ACROSS + 1
	var nx := int((i1 - i0) / float(step)) + 1
	var ny := int(ACROSS / float(step)) + 1
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var col := PackedColorArray()
	for jj in ny:
		var j := jj * step
		for ii in nx:
			var i := i0 + ii * step
			var k := j * cols + i
			pos.append(points[k] - origin)
			var tx := points[j * cols + mini(i + step, cols - 1)] - points[j * cols + maxi(i - step, 0)]
			var tz := points[mini(j + step, rows - 1) * cols + i] - points[maxi(j - step, 0) * cols + i]
			var n := tx.cross(tz).normalized()
			if n.y < 0.0:
				n = -n
			nrm.append(n)
			# As _ridges_lit(): hollowness, and the forest band for the paint.
			col.append(Color(hollows[k], (.6 + .5 * clampf(heights[k] / maxf(top, 1.0), 0.0, 1.0)) / 4.0, 0, 1))
	var idx := PackedInt32Array()
	for jj in ny - 1:
		for ii in nx - 1:
			var a := jj * nx + ii
			var b := a + 1
			var c := a + nx
			var d := c + 1
			# Godot culls counter-clockwise faces: wind so the top faces up.
			if (pos[c] - pos[a]).cross(pos[b] - pos[a]).y > 0:
				idx.append_array([a, b, c, b, d, c])
			else:
				idx.append_array([a, c, b, b, c, d])
	# Skirts down from the two side edges, seen from either side.
	for ii: int in [0, nx - 1]:
		var first := pos.size()
		for jj in ny:
			var k := jj * nx + ii
			pos.append(pos[k] - Vector3(0, SKIRT, 0))
			nrm.append(nrm[k])
			col.append(col[k])
		for jj in ny - 1:
			var a := jj * nx + ii
			var c := a + nx
			var a2 := first + jj
			var c2 := a2 + 1
			idx.append_array([a, c, a2, c, c2, a2, a, a2, c, c, a2, c2])
	tris[level] += int(idx.size() / 3.0)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pos
	arrays[Mesh.ARRAY_NORMAL] = nrm
	arrays[Mesh.ARRAY_COLOR] = col
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
