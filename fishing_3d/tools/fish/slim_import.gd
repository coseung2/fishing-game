@tool
extends EditorScenePostImport
## Shapes a catch model as it is imported (import_script/path of
## catch/models/*.glb). The builder draws every cross-section as the same oval,
## guesses the width and lays the eyes flat on the flank. Here each body plan
## gets its own cross-section, the head gets a forehead and a snout with some
## width, the eyes swell and turn a little forward in a seat cut for them, and a
## shut mouth is shut at its tip. Seen from the side nothing moves: only z
## (sideways) changes, but for the inside of the mouth at the very end.
## x runs from tail to nose.
##
## Godot does not import again when only this script changes: delete the
## models' entries in .godot/imported, or change something in their .import.

## One body plan: the exponent of the back's and the belly's curve (2 is an
## oval, lower draws in toward an edge, higher is squarer), and the least width
## of the head against its depth, at the eyes and at the lips. A very thin fish
## may add how often over its head may be widened and its own THINNEST.
const ROUND := [2.1, 2.3, .66, .82] # gudgeons, minnows, trouts, mackerels
const CARP := [1.8, 2.2, .68, .86]
const DEEP := [1.5, 1.8, .55, .72] # high and thin-backed: bitterlings, breams
const PERCH := [1.7, 2.0, .55, .76] # basses, rockfishes, groupers
const BLADE := [1.7, 1.6, .52, .66] # thin fish with a keeled belly
## A filefish as built is a sheet: more body, and a snout with a mouth on it.
const FILE := [1.7, 2.0, .14, .40, 6.0, .32]
## Broad heads and round bodies (catfish, eels, gobies, gars) keep the builder's.
const FLAT := []
## Every species not named here is ROUND. A young model goes with its adult.
const PLANS := [
	[CARP, "common_carp"],
	[DEEP, "crucian_carp huinjul rhodeus_uyekii tanakia_lanceolata tanakia_koreensis acheilognathus_yamatsutae muknapjaru bluegill redear_sunfish warmouth black_crappie white_crappie tambaqui red_piranha black_piranha oscar jaraqui gamseongdom bengedom chamdom doldom gangdamdom beomdom jaridom dokgasichi mangsangeo miyeokchi nunbolde"],
	[PERCH, "seabass largemouth_bass mandarin_fish kkeokji kkeokjeogi peacock_bass bollak jopibollak bulbollak gaebollak sseombaengi neungseongeo jabari bulkbari hokdom benjari yongchinollaegi nollaegi noraemi jwinoraemi imyeonsueo okdom mineo chamjogi daegu myeongtae freshwater_drum aimara payara chain_pickerel"],
	[BLADE, "galchi ungeo baendaengi jeoneo"],
	[FILE, "jwichi maljwichi"],
	[FLAT, "catfish redtail_catfish tiger_shovelnose blue_catfish channel_catfish flathead_catfish miyugi tunggari jagasari dongjagae kkochi_dongjagae bungjangeo baemjangeo tridentiger_brevispinis jjangttungeo kkukjeogu malttukmangdungeo munjeolmangduk nalmangduk pulmangduk milleo dukjunggae samsegi seongdae dongsari eolrukdongsari snakehead alligator_gar spotted_gar"],
]
## No body is thinner than this share of its height.
const THINNEST := .28
const BINS := 96
## The eye's seat runs forward and inward this steeply, and behind it outward.
const SEAT := .50
const SEAT_BACK := .18
## The eyeball's swell and its sunk rim, against its radius.
const DOME := .46
const SUNK := .10
## How much of the arch of the mouth's inside is left at the snout's tip.
const GAPE := .1
## Toward the crown the eye goes under the skin, from this height (1 is the back
## line) to that, or its top lies across the forehead like a band.
const LIFT_FROM := .80
const LIFT_TO := .94
const UNDER := .0006
## The rim stands no further past the skin than this, against the eye's radius.
const RIM := .08
## No point of an eye comes nearer the midline than this, against its radius.
const FLOOR := .12
## Sideways an eye runs no further in toward the crown from its middle than this,
## against its radius: what does is cut away, or seen head on it trails off over
## the forehead. The painted eye on the skin shows where it was.
const REACH := 1.35
## An eye that stands this far over the head, against its radius, is meant to
## (mudskippers): the two are stood side by side instead.
const STALKED := .8
var x0 := 0.0; var x1 := 1.0; var hi := PackedFloat32Array(); var lo := PackedFloat32Array(); var wide := PackedFloat32Array()
var plan: Array = []
var eye := Vector2(); var radius := .02; var seat := 0.0; var crown := 1.0
var fuller := 1.0; var much := 1.0; var stalked := false
## Corners of the made skin's triangles around the eyes, three by three.
var around := PackedVector3Array()


func _post_import(scene: Node) -> Object:
	var part := {}
	for n in scene.find_children("*", "MeshInstance3D", true, false): part[str(n.name)] = n
	if not (part.has("Body") and part.has("Eyes") and part.has("Fins")):
		push_error("Not a catch model: " + get_source_file())
		return scene
	plan = plan_of(get_source_file().get_file().get_basename())
	measure(part.Body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX], part.Eyes.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX])
	var fin_bones := bones_of(part.Fins)
	part.Body.mesh = _each(part.Body.mesh, body)
	gather(part.Body.mesh)
	part.Eyes.mesh = _each(part.Eyes.mesh, eyes)
	part.Fins.mesh = _each(part.Fins.mesh, fins.bind(fin_bones))
	return scene


static func plan_of(model: String) -> Array:
	for p in PLANS:
		if model.trim_suffix("_young") in str(p[1]).split(" "): return p[0]
	return ROUND


func measure(skin_points: PackedVector3Array, eye_points: PackedVector3Array) -> void:
	hi.resize(BINS); lo.resize(BINS); wide.resize(BINS); hi.fill(-9); lo.fill(9); wide.fill(0)
	x0 = 9; x1 = -9
	for v in skin_points: x0 = minf(x0, v.x); x1 = maxf(x1, v.x)
	for v in skin_points:
		var i := clampi(roundi((v.x - x0) / (x1 - x0) * (BINS - 1)), 0, BINS - 1)
		hi[i] = maxf(hi[i], v.y); lo[i] = minf(lo[i], v.y); wide[i] = maxf(wide[i], absf(v.z))
	var last := -1
	for i in BINS:
		if hi[i] < -8: continue
		if last >= 0:
			for k in range(last + 1, i):
				var t := float(k - last) / (i - last); hi[k] = lerpf(hi[last], hi[i], t); lo[k] = lerpf(lo[last], lo[i], t); wide[k] = lerpf(wide[last], wide[i], t)
		last = i
	var from := Vector2(9, 9); var to := Vector2(-9, -9)
	for v in eye_points:
		if v.z <= 0: continue
		from = from.min(Vector2(v.x, v.y)); to = to.max(Vector2(v.x, v.y))
	eye = (from + to) * .5
	radius = 0.001
	for v in eye_points:
		if v.z > 0: radius = maxf(radius, Vector2(v.x, v.y).distance_to(eye))
	var tall := 0.0; var broad := 0.0
	for i in BINS: tall = maxf(tall, hi[i] - lo[i]); broad = maxf(broad, 2.0 * wide[i])
	var thinnest: float = plan[5] if plan.size() > 5 else THINNEST
	fuller = maxf(1.0, thinnest * tall / broad)
	var e := at(eye.x); much = clampf((1.05 - 2.0 * e.z / maxf(.001, e.x - e.y)) / .35, 0.0, 1.0)
	stalked = false
	for v in eye_points:
		if v.z > 0 and (v.y - at(v.x).x) / radius > STALKED: stalked = true
	seat = skin(eye.x, eye.y)
	crown = maxf(.05, curve(eye.x, eye.y, .97))


## Back line, belly line and half width at x, as built.
func at(x: float) -> Vector3:
	var p := clampf((x - x0) / (x1 - x0), 0, 1) * (BINS - 1); var i := mini(int(p), BINS - 2); var t := p - i
	return Vector3(lerpf(hi[i], hi[i + 1], t), lerpf(lo[i], lo[i + 1], t), lerpf(wide[i], wide[i + 1], t))
## 1 on the back line, -1 on the belly line.
func height(x: float, y: float) -> float:
	var a := at(x)
	return 2.0 * (y - (a.x + a.y) * .5) / maxf(.002, a.x - a.y)
## The builder's cross-section: the share of the half width at height t.
static func built(t: float) -> float:
	return pow(maxf(0.0, 1.0 - t * t), .46) * (1.0 - .16 * pow(maxf(t, 0), 2))
## The plan's own cross-section at (x, y), never taken closer to an edge than far.
func curve(x: float, y: float, far: float) -> float:
	var t := clampf(height(x, y), -far, far)
	if plan.is_empty(): return built(t)
	var m: float = plan[0] if t > 0 else plan[1]
	return pow(1.0 - pow(absf(t), m), 1.0 / m)


## What the width of the head is multiplied by: a forehead and a blunt snout
## instead of an edge, wider toward the lips.
func head(x: float) -> float:
	if plan.is_empty(): return 1.0
	var a := at(x)
	var want := lerpf(plan[2], plan[3], smoothstep(eye.x, x1, x))
	var widest: float = plan[4] if plan.size() > 4 else 2.2
	var k := clampf(want * (a.x - a.y) / maxf(.0001, 2.0 * a.z), 1.0, widest)
	return lerpf(1.0, k, smoothstep(eye.x - .12, eye.x, x) * much)
## What the skin's z is multiplied by at (x, y), away from the eyes.
func shape(x: float, y: float) -> float:
	if plan.is_empty(): return fuller
	return lerpf(1.0, curve(x, y, .97) / built(clampf(height(x, y), -.97, .97)), much) * head(x) * fuller
## The half width of the shaped skin.
func skin(x: float, y: float) -> float:
	return at(x).z * built(clampf(height(x, y), -.999, .999)) * shape(x, y)
## The flank the eye sits on: forward of it the head draws in. An eye high on
## the head lies over the crown with it, not flat above it.
func plane(x: float, y: float) -> float:
	var d := x - eye.x
	return maxf(.003, seat - (SEAT if d > 0 else SEAT_BACK) * d) * minf(1.0, curve(x, y, .999) / crown)
## How much the skin at (x, y) is the eye's seat. It fades out before the back
## and belly lines, or the forehead would grow a brow.
func seated(x: float, y: float) -> float:
	var r := Vector2(x, y).distance_to(eye) / radius
	return (1.0 - smoothstep(.95, 1.7, r)) * (1.0 - smoothstep(.62, .95, absf(height(x, y))))


func skin_z(x: float, y: float, z: float) -> float:
	var w := seated(x, y)
	return z * shape(x, y) * (1.0 - w) + signf(z) * (plane(x, y) - SUNK * radius) * w
func eye_z(x: float, y: float) -> float:
	var r := minf(1.0, Vector2(x, y).distance_to(eye) / radius)
	if stalked: return radius * (.75 + .45 * sqrt(1.0 - r * r)) - .5 * (x - eye.x)
	return plane(x, y) + radius * (DOME * sqrt(1.0 - r * r) - SUNK * r)


## Keeps the triangles of the made skin that pass over the eyes, for flank().
func gather(m: ArrayMesh) -> void:
	around = PackedVector3Array()
	var from := eye - Vector2(radius, radius); var to := eye + Vector2(radius, radius)
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for t in range(0, index.size(), 3):
			var p := v[index[t]]; var q := v[index[t + 1]]; var r := v[index[t + 2]]
			if maxf(p.x, maxf(q.x, r.x)) < from.x or minf(p.x, minf(q.x, r.x)) > to.x: continue
			if maxf(p.y, maxf(q.y, r.y)) < from.y or minf(p.y, minf(q.y, r.y)) > to.y: continue
			around.push_back(p); around.push_back(q); around.push_back(r)
## How far the made skin reaches to one side at (x, y). Nothing where it is not.
func flank(x: float, y: float, side: float) -> float:
	var most := 0.0
	for t in range(0, around.size(), 3):
		var p := around[t]; var q := around[t + 1]; var r := around[t + 2]
		var den := (q.y - r.y) * (p.x - r.x) + (r.x - q.x) * (p.y - r.y)
		if absf(den) < 1e-12: continue
		var a := ((q.y - r.y) * (x - r.x) + (r.x - q.x) * (y - r.y)) / den
		var b := ((r.y - p.y) * (x - r.x) + (p.x - r.x) * (y - r.y)) / den
		if a < -1e-5 or b < -1e-5 or a + b > 1.00001: continue
		most = maxf(most, side * (a * p.z + b * q.z + (1.0 - a - b) * r.z))
	return most


## The scales' relief is lit along the tangent: it turns with the skin. (fx, fy,
## fz) is how the new z changes along x, y and the old z.
func _tangent(n: PackedVector3Array, along: PackedFloat32Array, i: int, fx: float, fy: float, fz: float) -> void:
	if along.is_empty(): return
	var t := Vector3(along[i * 4], along[i * 4 + 1], 0)
	t.z = fx * t.x + fy * t.y + fz * along[i * 4 + 2]
	t = (t - n[i] * n[i].dot(t)).normalized()
	for axis in 3: along[i * 4 + axis] = t[axis]


func body(a: Array) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var along: PackedFloat32Array = a[Mesh.ARRAY_TANGENT] if a[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
	# The inside of the mouth is marked in the second UV set. Its roof arches up
	# and its floor down right to the tip of the snout, so a shut mouth stood
	# open in front: close them at the very end.
	var tip := {}
	var lip := Vector2(-1, 0) # half width, height
	if a[Mesh.ARRAY_TEX_UV2] != null:
		var marks: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
		for i in v.size():
			if v[i].x < x1 - .0002 or marks[i].x <= .25: continue
			tip[v[i].snappedf(.00002)] = true
			if absf(v[i].z) > lip.x: lip = Vector2(absf(v[i].z), v[i].y)
	for i in v.size():
		var p := v[i]
		# Turn the normal and the tangent with the skin. On the midline both
		# sides meet and nothing turns.
		if absf(p.z) > .0001:
			var e := .002
			var dz := minf(.0004, absf(p.z) * .5)
			var fx := (skin_z(p.x + e, p.y, p.z) - skin_z(p.x - e, p.y, p.z)) / (2 * e)
			var fy := (skin_z(p.x, p.y + e, p.z) - skin_z(p.x, p.y - e, p.z)) / (2 * e)
			var fz := (skin_z(p.x, p.y, p.z + dz) - skin_z(p.x, p.y, p.z - dz)) / (2 * dz)
			var was := n[i]
			var made := Vector3(fz * was.x - fx * was.z, fz * was.y - fy * was.z, was.z)
			if made.length_squared() > 1e-10: n[i] = made.normalized()
			_tangent(n, along, i, fx, fy, fz)
		v[i].z = skin_z(p.x, p.y, p.z)
		if tip.has(p.snappedf(.00002)): v[i].y = lerpf(lip.y, p.y, GAPE)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	if not along.is_empty(): a[Mesh.ARRAY_TANGENT] = along


## Which eye each point belongs to (1 or -1), by the piece of mesh it is in.
## Where the builder's eye stands past the outline its rim crosses the midline,
## so z alone does not say, and those points made a bar across the forehead.
static func sides(v: PackedVector3Array, index: PackedInt32Array) -> PackedFloat32Array:
	var up: Array = range(v.size())
	var seen := {}
	for i in v.size():
		var here := v[i].snappedf(.00002)
		if seen.has(here): up[_root(up, i)] = _root(up, seen[here])
		else: seen[here] = i
	for t in range(0, index.size(), 3):
		for k in [1, 2]:
			var one := _root(up, index[t]); var two := _root(up, index[t + k])
			up[two] = one
	var sum := {}
	for i in v.size():
		var r := _root(up, i)
		sum[r] = sum.get(r, 0.0) + v[i].z
	var out := PackedFloat32Array()
	out.resize(v.size())
	for i in v.size(): out[i] = 1.0 if sum[_root(up, i)] >= 0 else -1.0
	return out
static func _root(up: Array, i: int) -> int:
	while up[i] != i:
		up[i] = up[up[i]]
		i = up[i]
	return i


func eyes(a: Array) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var along: PackedFloat32Array = a[Mesh.ARRAY_TANGENT] if a[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
	var which := sides(v, a[Mesh.ARRAY_INDEX])
	for i in v.size():
		var p := v[i]
		var side := which[i]
		# Slopes just inside the rim: at the rim itself the dome is upright.
		var from := eye + (Vector2(p.x, p.y) - eye).limit_length(radius * .96)
		var e := .0005
		var fx := (eye_z(from.x + e, from.y) - eye_z(from.x - e, from.y)) / (2 * e)
		var fy := (eye_z(from.x, from.y + e) - eye_z(from.x, from.y - e)) / (2 * e)
		n[i] = Vector3(-fx, -fy, side).normalized()
		_tangent(n, along, i, side * fx, side * fy, 0.0)
		var z := eye_z(p.x, p.y)
		var sunk := 0.0 if stalked else smoothstep(LIFT_FROM, LIFT_TO, height(p.x, p.y))
		if sunk > 0: z = lerpf(z, minf(z, maxf(0.0, flank(p.x, p.y, side) - UNDER)), sunk)
		if not stalked and Vector2(p.x, p.y).distance_to(eye) > radius * .9:
			var under := flank(p.x, p.y, side)
			if under > 0: z = minf(z, under + RIM * radius)
		v[i].z = side * maxf(z, FLOOR * radius)
	a[Mesh.ARRAY_INDEX] = round_off(v, a[Mesh.ARRAY_INDEX])
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	if not along.is_empty(): a[Mesh.ARRAY_TANGENT] = along


## The eyes' triangles without the ones that reach past REACH.
func round_off(v: PackedVector3Array, index: PackedInt32Array) -> PackedInt32Array:
	var middle := 0.0; var count := 0
	for p: Vector3 in v:
		if Vector2(p.x, p.y).distance_to(eye) < radius * .05:
			middle += absf(p.z); count += 1
	middle /= maxi(1, count)
	var kept := PackedInt32Array()
	for t in range(0, index.size(), 3):
		var far := 0.0
		for k in 3: far = maxf(far, middle - absf(v[index[t + k]].z))
		if far <= REACH * radius:
			for k in 3: kept.push_back(index[t + k])
	return kept


## The names of a part's bones, and where each one stands.
func bones_of(part: MeshInstance3D) -> Dictionary:
	var names: Array[String] = []; var stands := {}
	var skeleton := part.get_node_or_null(part.skeleton) as Skeleton3D
	for i in part.skin.get_bind_count():
		var bone := str(part.skin.get_bind_name(i))
		if bone.is_empty() and skeleton != null: bone = skeleton.get_bone_name(part.skin.get_bind_bone(i))
		names.append(bone)
		stands[bone] = part.skin.get_bind_pose(i).affine_inverse().origin
	return {"names": names, "stands": stands}


func fins(a: Array, bones: Dictionary) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var held: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var share: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var each := held.size() / v.size()
	for i in v.size():
		var p := v[i]
		var most := 0
		for k in range(1, each):
			if share[i * each + k] > share[i * each + most]: most = k
		var bone: String = bones.names[held[i * each + most]]
		var side := signf(p.z)
		if bone.begins_with("pectoral"):
			# A fan on each side from the front: fold it back toward the flank.
			var root: Vector3 = bones.stands[bone]
			var out := skin(root.x, root.y) - .002 + (absf(p.z) - absf(root.z)) * .45
			var line := at(p.x)
			if p.y > line.y and p.y < line.x: out = maxf(out, skin(p.x, p.y) + .0015)
			v[i].z = side * maxf(out, 0.0)
		elif bone.begins_with("barbel"):
			# A barbel moves whole with the lip it grows on.
			var root: Vector3 = bones.stands[bone.trim_suffix("_a").trim_suffix("_b") + "_a"]
			v[i].z = p.z + side * skin(root.x, root.y) * (1.0 - 1.0 / maxf(.001, shape(root.x, root.y)))
		else:
			var line := at(p.x)
			var t := height(p.x, p.y)
			var under := line.z * sqrt(maxf(0, 1 - t * t))
			v[i].z = p.z + side * minf(absf(p.z), under) * (shape(p.x, p.y) - 1.0)
	a[Mesh.ARRAY_VERTEX] = v


func _each(m: ArrayMesh, reshape: Callable) -> ArrayMesh:
	var out := ImporterMesh.new()
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		reshape.call(a)
		out.add_surface(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, m.surface_get_material(s), m.surface_get_name(s), m.surface_get_format(s) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	out.generate_lods(25.0, 60.0, [])
	var made := out.get_mesh()
	made.resource_name = m.resource_name
	return made
