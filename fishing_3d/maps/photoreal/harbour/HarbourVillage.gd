extends RefCounted
## Solbaram: static hill-village kit. Use this ONLY for _village_scan rows 1..4.
## The quay's storefronts, cooperative, auction hall, lot RNG and gardens stay
## in EstuaryBreakwater.gd. This is a placement proposal, not a map replacement:
## see tools/scenery/harbour_village/INTEGRATION.md for the minimal call site.
##
## Batches combine imported, indexed triangle meshes by finish, NOT by house.
## No runtime visibility overlap or per-house draw submission. Row 1 uses the
## near geometry; rows 2..4 use the low geometry. This is static staging, not a
## camera-distance LOD system. Check actual play camera and Windows Forward+.

## The quay's ironwork, small, and read once a run: each visit asks for it again.
static var _iron: PackedScene
const ImportMemo := preload("res://maps/photoreal/harbour/HarbourImportMemo.gd")
const Bake := preload("res://maps/photoreal/harbour/HarbourBake.gd")
const GlassShader := preload("res://maps/photoreal/harbour/HarbourBuildingGlass.gdshader")
const ROOT := "res://assets/photoreal/harbour_village/"
const WINDOW_ROOT := "res://assets/photoreal/harbour_village_windows/"
const FINISH_SHADER := "res://maps/photoreal/harbour/HarbourVillageFinish.gdshader"
const MASONRY_SHADER := "res://maps/photoreal/harbour/HarbourMasonryFinish.gdshader"
const STAIR_SHADER := "res://maps/photoreal/harbour/HarbourStairFinish.gdshader"
## Drain outlet centre in each retaining module's local XY (from the masonry
## kit metrics): the shader runs damp/moss below the real bore.
const MASONRY_DRAIN := {
	"shore_rubble": Vector2(0.551401, 0.469200),
	"split_ledges": Vector2(-0.578642, 0.730501),
	"mended_course": Vector2(0.754018, 0.479927),
	"bonded_corner": Vector2(-0.065495, 0.152622),
	"stacked_bond": Vector2(-1.095616, 0.517969),
}
const WINDOW758_ROOT := "res://assets/photoreal/harbour_window_inserts_758/"
const WINDOW758_JOINERY := WINDOW758_ROOT + "HarbourRoomJoinery758.gdshader"
const WINDOW758_GLASS := WINDOW758_ROOT + "HarbourRoomGlass758.gdshader"
const WINDOW758_STYLES := ["linen_tasklamp", "pantry_sconce", "reed_pendant"]
const HOUSE_IDS := ["tile_courtyard", "tin_lean_to", "stair_slab", "corner_balcony", "tank_roof"]
const MODULE_IDS := ["stone_retaining", "cast_retaining", "alley_steps"]
const HOUSE_SIZE := {
	"tile_courtyard": Vector2(8.4, 6.6),
	"tin_lean_to": Vector2(7.0, 6.2),
	"stair_slab": Vector2(8.8, 6.8),
	"corner_balcony": Vector2(9.3, 7.1),
	"tank_roof": Vector2(9.8, 7.4),
}
const WALL_COLORS := ["e4d7bd", "a3c0d3", "d7b5ae", "b5b2a7"]
const ROOF_PALETTES := {
	"tile_blue": {"paint": "6f8fa8"},
	"tile_orange": {"paint": "a9735c"},
	"tile_slate": {"paint": "535c60"},
	"tin_green": {"paint": "5f7d6f"},
	"tin_rust": {"paint": "6b7866"},
	"slab_grey": {"paint": "8a877d"},
	"slab_green": {"paint": "648176"},
	"tank_grey": {"paint": "8a877d", "accent": "c9ab52"},
	"tank_green": {"paint": "648176", "accent": "c9ab52"},
}
# Geometry is preflighted as one kit. These names do not change house IDs,
# RNG, lot records, yard collision, terrain, or the existing batch materials.
const MASONRY_ROOT := "res://assets/photoreal/harbour_village_masonry/"
const MASONRY_IDS := ["shore_rubble", "split_ledges", "mended_course", "bonded_corner", "stacked_bond", "worn_flight"]
# Distance-switched masonry: modules are grouped per type in 8 m world cells.
# Within 10 m of any module every cell centre is nearer than near_end (cell
# radius + safety margin), so a player can never see mid/far stonework up close.
const MASONRY_CELL := 8.0
const MASONRY_NEAR_MIN := 14.0
const MASONRY_NEAR_SAFE := 10.0
const MASONRY_MID_SPAN := 16.0
const MASONRY_FAR_END := 260.0
## Dithered LOD overlap: 2 m fade, boundary shifted .5 m outward so no fade
## stipple is visible inside the walkable 19 m band.
const LOD_FADE := 2.0
const LOD_CLEAR := 2.5
const RETAIN_WIDTH := 4.0
const RETAIN_HEIGHT := 1.35
const RETAIN_DEPTH := 0.70
const STEP_WIDTH := 1.4
const STEP_LENGTH := 4.08
const STEP_RISE := 1.80
# Worn flight mesh visible faces dip 0.0558 local units below the 1.8 m rise line.
# Lift the flight by the measured buried depth + 1 cm so treads and risers clear
# the terrain plane; solid side skirts then hide under the slope instead.
const STEP_BURIED := 0.0558
const STEP_CLEARANCE := 0.010
const STEP_BASE_OFFSET := 0.035


class Batch:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	# Only the joinery batch needs UV2 for the per-fragment lamp field.
	var room_field := PackedVector2Array()

	# Preserve indexed geometry and linear vertex colours. The inverse transpose
	# is needed: lot width/depth and retaining height scale independently.
	# roof carries paint (linear albedo) and optional accent; painted roofs use
	# alpha 0 so the finish shader keeps their colour. window_states mark room
	# backs: 1 warm bulb, 2 cool fluorescent.
	func append(arrays: Array, pose: Transform3D, roof: Dictionary = {}, room_groups: Array = [], window_states: Array = [], wall_detail: bool = false) -> void:
		var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var ts: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var cs := PackedColorArray()
		if arrays[Mesh.ARRAY_COLOR] != null:
			cs = arrays[Mesh.ARRAY_COLOR]
		var ix := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] != null:
			ix = arrays[Mesh.ARRAY_INDEX]
		var window_meta := PackedVector2Array()
		if arrays[Mesh.ARRAY_TEX_UV2] != null:
			window_meta = arrays[Mesh.ARRAY_TEX_UV2]
		var first := vertices.size()
		var count := vs.size()
		var normal_matrix := pose.basis.inverse().transposed()
		vertices.resize(first + count)
		normals.resize(first + count)
		uvs.resize(first + count)
		colors.resize(first + count)
		var paint: Color = roof.get("paint", Color(-1., -1., -1., -1.))
		var accent: Color = roof.get("accent", Color(-1., -1., -1., -1.))
		var ref_lum: float = maxf(float(roof.get("ref", .1)), .001)
		if not room_field.is_empty():
			room_field.resize(first + count)
		var metric_delta: Array[Vector3] = []
		if window_meta.size() == count:
			for axis: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
				var w_axis := pose.basis * axis
				metric_delta.append(w_axis.normalized() * (.10 * (w_axis.length() - 1.0)))
		for i in count:
			var wp: Vector3 = pose * vs[i]
			if not metric_delta.is_empty():
				var m := window_meta[i]
				# Frame/pane faces only: 10 cm from the facade even after nonuniform lot scale.
				if absf(absf(m.y - .5) - .3125) < .001:
					var code := roundi(m.x * 4.0 - .5)
					if code >= 0 and code < 4 and absf((float(code) + .5) * .25 - m.x) < .001:
						wp += metric_delta[code]
			vertices[first + i] = wp
			normals[first + i] = (normal_matrix * ns[i]).normalized()
			uvs[first + i] = Vector2(wp.x - pose.origin.x, wp.y - pose.origin.y) if wall_detail else ts[i]
			var c: Color = cs[i] if cs.size() == count else Color.WHITE
			if not roof.is_empty():
				var lum := c.r * .2126 + c.g * .7152 + c.b * .0722
				var base := paint
				var scale := clampf(lum / ref_lum, .52, 1.45)
				if accent.r >= 0. and c.r < .19 and c.g > .19 and c.g - c.r > .05 and c.g > c.b + .01:
					base = accent
					scale = clampf(lum / .21, .82, 1.18)
				colors[first + i] = Color(base.r * scale, base.g * scale, base.b * scale, 0.)
			else:
				colors[first + i] = c
		if not room_groups.is_empty() and not window_states.is_empty():
			for gi in mini(room_groups.size(), window_states.size()):
				var state: int = int(window_states[gi])
				if state <= 0:
					continue
				var a: float = .25 if state == 1 else .75
				for vi: int in room_groups[gi]:
					var cc := colors[first + vi]
					cc.a = a
					colors[first + vi] = cc
		if not room_groups.is_empty() and window_meta.size() == count:
			# Supplemental marked surfaces belong to a closed room. The historical
			# TEXCOORD_1 back marker (.375/.625), its order and alpha .25/.75 stay intact.
			var receivers: Array = []
			var emitters: Array = []
			for gi in room_groups.size():
				receivers.append([])
				emitters.append([])
			for i in count:
				var m := window_meta[i]
				if absf(absf(m.y - .5) - .21875) >= .001:
					continue
				var gi := roundi(m.x * 256.0) - 1
				if gi < 0 or gi >= room_groups.size():
					continue
				(receivers[gi] as Array).append(i)
				if absf(ts[i].x - 32.) < .01:
					(emitters[gi] as Array).append(i)
			for gi in mini(room_groups.size(), window_states.size()):
				var state := int(window_states[gi])
				var bulbs: Array = emitters[gi]
				if state <= 0 or bulbs.is_empty():
					continue # Old GLBs keep their original illumination.
				if room_field.size() != first + count:
					room_field.resize(first + count)
				var lamp := Vector3.ZERO
				for vi: int in bulbs:
					lamp += vertices[first + vi]
				lamp /= float(bulbs.size())
				# Interpolating a vertex-to-fixed-source vector across a triangle gives
				# its exact per-fragment metric vector, not a four-corner illumination bake.
				var surfaces: Array = (receivers[gi] as Array) + (room_groups[gi] as Array)
				for vi: int in surfaces:
					var ray := lamp - vertices[first + vi]
					uvs[first + vi] = Vector2(ray.x, ray.y)
					var code := state + (2 if absf(ts[vi].x - 32.) < .01 else 0)
					room_field[first + vi] = Vector2(ray.z, float(code))
		var offset := indices.size()
		if ix.is_empty():
			indices.resize(offset + count)
			for i in count:
				indices[offset + i] = first + i
		else:
			indices.resize(offset + ix.size())
			for i in ix.size():
				indices[offset + i] = first + ix[i]

	func as_mesh() -> ArrayMesh:
		var result := ArrayMesh.new()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, packed())
		return result

	func packed() -> Array:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		if not room_field.is_empty():
			arrays[Mesh.ARRAY_TEX_UV2] = room_field
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		return arrays


# Optional #862 facade kit. No dependency on those assets if absent or partial.
const FACADE862_FIT := "res://assets/photoreal/harbour_village_facade_862/FacadeFit862.gd"
var _facade862: RefCounted
var _masonry_kit_active := false
var _assets: Dictionary = {}
var _batches: Dictionary = {}
## The world whose baked file keeps the finished batches. Unset, each piece is
## batched as it comes (the kit's own trials look at the batches then).
var keeper: Node = null
## With a keeper, what goes into the batches, in order: [finish, arrays, pose,
## roof, room groups, window states, wall detail]. Worked through in finish(),
## and not at all when the baked file already holds the result.
var _jobs: Array = []
var _material_cache: Dictionary = {}
var _finish_shader: Shader
var _ready := false
var _finished := false
var _house_count := 0
var _module_count := 0
var _near_count := 0
var _far_count := 0
var _style_history: Array[Dictionary] = []
var _lights_warm := 0
var _lights_cool := 0
## Estuary sets this to light about half the rooms (as evening falls) instead
## of the kit's default one in three. The kit's own trials keep it off.
var extra_window_lights := false
var _window_kit_active := false
var _masonry_instances: Array[Dictionary] = []
var _masonry_mesh_cache: Dictionary = {}
var _legacy_mortar: Batch = null
var _masonry_width_min := INF
var _masonry_width_max := 0.0
var _masonry_step_width_min := INF
var _masonry_step_width_max := 0.0


## Validate all files BEFORE changing any placement. A false result lets the
## caller retain the complete baseline layout. No partially imported village.
func prepare() -> bool:
	if _ready:
		return true
	if not ResourceLoader.exists(FINISH_SHADER):
		push_warning("HarbourVillage: finish shader is missing; using baseline village")
		return false
	_finish_shader = load(FINISH_SHADER) as Shader
	if _finish_shader == null:
		return false
	var stage:Array=[]
	for id:String in HOUSE_IDS:
		for lod:String in ["near","far"]:stage.append(["village_true",WINDOW_ROOT+id+"_"+lod+".glb"])
	for id:String in MASONRY_IDS:
		for lod:String in ["near","mid","far"]:stage.append(["village_false",MASONRY_ROOT+id+"_"+lod+".glb"])
	# Only the near standalone inserts are used by the shipping village/hall.
	# Stage their plain records with the body kit, not renderer work on a thread.
	for style: String in WINDOW758_STYLES:
		stage.append(["village_insert758", WINDOW758_ROOT + style + "_near.glb"])
	ImportMemo.prefetch(keeper,stage)
	for id: String in HOUSE_IDS:
		for lod: String in ["near", "far"]:
			if not _load_asset(id, lod, true):
				_assets.clear()
				break
		if _assets.is_empty():
			break
	_window_kit_active = _assets.size() == HOUSE_IDS.size() * 2 and _window758_set_ok()
	if not _window_kit_active:
		_assets.clear()
		push_warning("HarbourVillage: complete marked window kit unavailable; retaining original houses")
	_masonry_kit_active = _prepare_masonry()
	if _window_kit_active and _room758_active and Bake.available(keeper):
		var complete := true
		for style: String in WINDOW758_STYLES:
			if not ResourceLoader.exists(WINDOW758_ROOT + style + "_near.glb"):
				complete = false
				break
		if complete:
			for style: String in WINDOW758_STYLES:
				_remember_insert758(style + "_near", true)
	ImportMemo.clear_prefetch(keeper)
	var required_ids: Array = [] if _window_kit_active else HOUSE_IDS.duplicate()
	if not _masonry_kit_active:
		required_ids.append_array(MODULE_IDS)
	for id: String in required_ids:
		for lod: String in ["near", "far"]:
			if not _load_asset(id, lod):
				push_warning("HarbourVillage: missing/invalid %s_%s; using baseline village" % [id, lod])
				_assets.clear()
				return false
	# The add-on is fitted to the complete r54 physical-window bodies, never the legacy shell.
	if _room758_active and ResourceLoader.exists(FACADE862_FIT):
		var fitter := load(FACADE862_FIT) as GDScript
		if fitter != null and fitter.can_instantiate():
			var candidate: RefCounted = fitter.new()
			if candidate.prepare(self):
				_facade862 = candidate
	_ready = true
	return true


func _prepare_masonry() -> bool:
	# No mix of old/new walls and no global RNG. On partial installs retain the
	# complete original module set AND the previous backing face.
	for id: String in MASONRY_IDS:
		for lod: String in ["near", "mid", "far"]:
			if not ResourceLoader.exists(MASONRY_ROOT + id + "_" + lod + ".glb"):
				return false
	for id: String in MASONRY_IDS:
		for lod: String in ["near", "mid", "far"]:
			if not _load_asset(id, lod):
				for failed_id: String in MASONRY_IDS:
					for level: String in ["near", "mid", "far"]:
						_assets.erase(failed_id + "_" + level)
				return false
	return true


func _load_asset(id: String, lod: String, window_kit := false) -> bool:
	var key := id + "_" + lod
	var dir := MASONRY_ROOT if id in MASONRY_IDS else (WINDOW_ROOT if window_kit else ROOT)
	var path := dir + key + ".glb"
	var entry:=ImportMemo.checked(keeper,"village_"+str(window_kit),path,func()->Dictionary: return _read_asset(path,id,lod,window_kit,key))
	if entry.is_empty(): return false
	_assets[key]=entry
	return true


func _read_asset(path:String,id:String,lod:String,window_kit:bool,key:String)->Dictionary:
	if not ResourceLoader.exists(path):
		return {}
	var scene := load(path) as PackedScene
	if scene == null:
		return {}
	var root := scene.instantiate()
	var slices: Array[Dictionary] = []
	var ok := _collect(root, Transform3D.IDENTITY, slices)
	root.free()
	if not ok or slices.is_empty():
		return {}
	var bounds := AABB()
	var first := true
	var tags: Dictionary = {}
	var triangles := 0
	for slice: Dictionary in slices:
		var arrays: Array = slice["arrays"]
		var pose: Transform3D = slice["pose"]
		var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for v in vs:
			var p: Vector3 = pose * v
			if first:
				bounds = AABB(p, Vector3.ZERO)
				first = false
			else:
				bounds = bounds.expand(p)
		tags[slice["tag"]] = true
		var ix := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] != null:
			ix = arrays[Mesh.ARRAY_INDEX]
		triangles += floori(float(vs.size() if ix.is_empty() else ix.size()) / 3.0)
	if triangles == 0 or triangles > (15000 if lod == "near" else 2000) or tags.size() > 4:
		return {}
	if HOUSE_SIZE.has(id):
		if not tags.has("wall") or not tags.has("roof") or not tags.has("joinery") or not tags.has("glass"):
			return {}
		var nominal: Vector2 = HOUSE_SIZE[id]
		if not is_equal_approx(bounds.position.y, 0.0) and absf(bounds.position.y) > .15:
			return {}
		if absf(bounds.size.x - nominal.x) > .20 or absf(bounds.size.z - nominal.y) > .20:
			return {}
	var roof_ref := .1
	var wall_ref := .3
	for slice: Dictionary in slices:
		if slice["tag"] in ["roof", "wall"]:
			var cols: PackedColorArray = slice["arrays"][Mesh.ARRAY_COLOR]
			var total := 0.
			for c in cols:
				total += c.r * .2126 + c.g * .7152 + c.b * .0722
			if not cols.is_empty():
				if slice["tag"] == "roof":
					roof_ref = total / float(cols.size())
				else:
					wall_ref = total / float(cols.size())
	var room_groups: Array = []
	if HOUSE_SIZE.has(id):
		var marker := _marked_window_groups(slices)
		if not marker["ok"] or (window_kit and not marker["present"]):
			push_warning("HarbourVillage: invalid explicit room markers in " + key)
			return {}
		room_groups = marker["groups"] if marker["present"] else _window_groups(slices)
		# A house slice's CPU ray source is checked once at import, not each
		# entry. ImportMemo proves and hashes this record with its arrays;
		# an older, unverified or unsupported slice keeps the legacy path.
		# Keep even an unusual multi-piece import within a tiny proof budget.
		if slices.size() <= 32:
			for slice: Dictionary in slices:
				slice["wall_cpu_ok"] = _wall_arrays_ok(slice["arrays"])
	return {"slices": slices, "height": bounds.end.y, "bounds": bounds, "triangles": triangles, "roof_ref": roof_ref, "wall_ref": wall_ref, "room_groups": room_groups}


func _tri_indices(arrays: Array) -> PackedInt32Array:
	if arrays[Mesh.ARRAY_INDEX] != null:
		return arrays[Mesh.ARRAY_INDEX]
	var ix := PackedInt32Array()
	var count: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	ix.resize(count)
	for i in count:
		ix[i] = i
	return ix


## Explicit room-back vertices are authored in TEXCOORD_1 by the window kit:
## U=(zero-based stable room id+1)/256, V=.375 (or .625 after V-flip).
## Every other vertex has UV2=(0,0); only the single joinery surface may
## contain markers. Imported UV2 avoids glTF COLOR alpha stripping. The
## marker is consumed before batching, leaving the existing .25/.75 alpha
## lighting and roof alpha-zero paint contract unchanged.
func _marked_window_groups(slices: Array) -> Dictionary:
	var groups: Dictionary = {}
	var marked_surface_count := 0
	for slice: Dictionary in slices:
		var arrays: Array = slice["arrays"]
		if arrays[Mesh.ARRAY_TEX_UV2] == null:
			continue
		var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if uv2.size() != vs.size():
			return {"ok": false, "present": true, "groups": []}
		var owner: Dictionary = {}
		for i in uv2.size():
			var uv := uv2[i]
			# A GLB exporter or importer can invert V. Both marker heights
			# are unambiguous, and the U encodes the unchanged room id.
			if absf(uv.y - .375) > .001 and absf(uv.y - .625) > .001:
				continue
			var encoded := roundi(uv.x * 256.0)
			if slice["tag"] != "joinery" or encoded < 1 or encoded > 255 or absf(uv.x * 256.0 - encoded) > .01:
				return {"ok": false, "present": true, "groups": []}
			var id := encoded - 1
			if not groups.has(id):
				groups[id] = []
			(groups[id] as Array).append(i)
			owner[i] = id
		if owner.is_empty():
			continue
		marked_surface_count += 1
		if marked_surface_count > 1:
			return {"ok": false, "present": true, "groups": []}
		# No shared vertices or mixed IDs on a triangle: emission is
		# intentionally confined to the authored opaque back wall.
		var ix := _tri_indices(arrays)
		var used: Dictionary = {}
		for k in range(0, ix.size(), 3):
			var a: int = int(owner.get(ix[k], -1))
			var b: int = int(owner.get(ix[k + 1], -1))
			var c: int = int(owner.get(ix[k + 2], -1))
			if a == -1 and b == -1 and c == -1:
				continue
			if a != b or b != c:
				return {"ok": false, "present": true, "groups": []}
			used[ix[k]] = true
			used[ix[k + 1]] = true
			used[ix[k + 2]] = true
		if used.size() != owner.size():
			return {"ok": false, "present": true, "groups": []}
	if groups.is_empty():
		return {"ok": true, "present": false, "groups": []}
	var ordered: Array = []
	for id in groups.size():
		if not groups.has(id) or (groups[id] as Array).size() < 3:
			return {"ok": false, "present": true, "groups": []}
		ordered.append(groups[id])
	return {"ok": true, "present": true, "groups": ordered}


## Legacy room backs are the dark joinery quads 0.30 m behind a glass pane. The GLB
## stores VEC3 colours, so their original alpha marker was lost; recover the
## window groups from geometry once per asset, then choose lights per house.
func _window_groups(slices: Array) -> Array:
	var glass: Array = []
	for slice: Dictionary in slices:
		if slice["tag"] != "glass":
			continue
		var arrays: Array = slice["arrays"]
		var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var ix := _tri_indices(arrays)
		for k in range(0, ix.size(), 3):
			var p0: Vector3 = vs[ix[k]]
			var p1: Vector3 = vs[ix[k + 1]]
			var p2: Vector3 = vs[ix[k + 2]]
			var face := (p1 - p0).cross(p2 - p0)
			var length := face.length()
			if length < 1e-7:
				continue
			glass.append({"c": (p0 + p1 + p2) / 3., "n": face / length})
	var groups: Array = []
	if glass.is_empty():
		return groups
	var owner: Dictionary = {}
	for slice: Dictionary in slices:
		if slice["tag"] != "joinery":
			continue
		var arrays: Array = slice["arrays"]
		var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var cs: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		if cs.size() != vs.size():
			continue
		var ix := _tri_indices(arrays)
		for k in range(0, ix.size(), 3):
			var ia: int = ix[k]
			var ib: int = ix[k + 1]
			var ic: int = ix[k + 2]
			var p0: Vector3 = vs[ia]
			var p1: Vector3 = vs[ib]
			var p2: Vector3 = vs[ic]
			var face := (p1 - p0).cross(p2 - p0)
			var length := face.length()
			if length < 1e-7:
				continue
			var n := face / length
			if absf(n.y) >= .15 or length * .5 < .15:
				continue
			var lum := 0.
			for vi: int in [ia, ib, ic]:
				lum += cs[vi].r * .2126 + cs[vi].g * .7152 + cs[vi].b * .0722
			if lum / 3. > .25:
				continue
			var c: Vector3 = (p0 + p1 + p2) / 3.
			var matched := false
			for pane: Dictionary in glass:
				if absf(n.dot(pane["n"])) <= .985:
					continue
				var diff: Vector3 = pane["c"] - c
				var d: float = diff.dot(n)
				if absf(d) < .20 or absf(d) > .48:
					continue
				if (diff - n * d).length() < 1.2:
					matched = true
					break
			if not matched:
				continue
			var gi := -1
			for vi: int in [ia, ib, ic]:
				if owner.has(vi):
					gi = int(owner[vi])
					break
			if gi < 0:
				gi = groups.size()
				groups.append([])
			for vi: int in [ia, ib, ic]:
				if not owner.has(vi):
					owner[vi] = gi
					(groups[gi] as Array).append(vi)
	return groups


func _collect(node: Node, parent_pose: Transform3D, result: Array[Dictionary]) -> bool:
	var pose := parent_pose
	if node is Node3D:
		pose = parent_pose * (node as Node3D).transform
	if node is MeshInstance3D:
		var mesh := (node as MeshInstance3D).mesh as ArrayMesh
		if mesh == null:
			return false
		for surface in mesh.get_surface_count():
			if mesh.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
				return false
			var material := mesh.surface_get_material(surface)
			var tag := material.resource_name.to_lower() if material != null else ""
			if not tag in ["wall", "roof", "joinery", "glass"]:
				tag = mesh.surface_get_name(surface).to_lower()
			if not tag in ["wall", "roof", "joinery", "glass"]:
				push_warning("HarbourVillage: unrecognised surface finish '%s'" % tag)
				return false
			var arrays := mesh.surface_get_arrays(surface)
			var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			if vs.is_empty() or arrays[Mesh.ARRAY_NORMAL] == null or arrays[Mesh.ARRAY_TEX_UV] == null:
				return false
			if arrays[Mesh.ARRAY_NORMAL].size() != vs.size() or arrays[Mesh.ARRAY_TEX_UV].size() != vs.size():
				return false
			var ix := PackedInt32Array()
			if arrays[Mesh.ARRAY_INDEX] != null:
				ix = arrays[Mesh.ARRAY_INDEX]
			if (vs.size() if ix.is_empty() else ix.size()) % 3 != 0:
				return false
			result.append({"tag": tag, "arrays": arrays, "pose": pose})
	for child in node.get_children():
		if not _collect(child, pose, result):
			return false
	return true


func _queue(key: String, arrays: Array, pose: Transform3D, roof: Dictionary = {}, room_groups: Array = [], window_states: Array = [], wall_detail: bool = false) -> void:
	if keeper != null:
		_jobs.append([key, arrays, pose, roof, room_groups, window_states, wall_detail])
		return
	if not _batches.has(key):
		_batches[key] = Batch.new()
	(_batches[key] as Batch).append(arrays, pose, roof, room_groups, window_states, wall_detail)


func _built(jobs: Array) -> Dictionary:
	var by := {}
	for job: Array in jobs:
		if not by.has(job[0]):
			by[job[0]] = Batch.new()
		(by[job[0]] as Batch).append(job[1], job[2], job[3], job[4], job[5], job[6])
	return _filled(by)


static func _filled(by: Dictionary) -> Dictionary:
	var rows := {}
	for key: String in by:
		if not (by[key] as Batch).indices.is_empty():
			rows[key] = (by[key] as Batch).packed()
	return rows


## {finish: surface arrays}. The facade kit brings its own walls when `walls_done`.
func _rows(world: Node, walls_done: bool) -> Dictionary:
	if keeper == null:
		var by := _batches.duplicate()
		if walls_done:
			by.erase("wall")
		return _filled(by)
	var jobs := _jobs.filter(func(job: Array) -> bool: return not (walls_done and job[0] == "wall"))
	if not Bake.available(world):
		return _built(jobs)
	# What the result depends on: each job, and each imported surface once.
	var surfaces: Array = []
	var what: Array = []
	for job: Array in jobs:
		var at := -1
		for i in surfaces.size():
			if is_same(surfaces[i], job[1]):
				at = i
				break
		if at < 0:
			at = surfaces.size()
			surfaces.append(job[1])
		what.append([job[0], at, job[2], job[3], job[4], job[5], job[6]])
	var stamp := HashingContext.new()
	stamp.start(HashingContext.HASH_SHA256)
	stamp.update(var_to_bytes(what))
	for arrays: Array in surfaces:
		stamp.update(var_to_bytes(arrays))
	var key := stamp.finish()
	var make := func() -> Dictionary: return {"key": key, "rows": _built(jobs)}
	var part: Variant = world.keep("harbour_village_batches", make)
	if part is Dictionary and part.get("key") == key and part.get("rows") is Dictionary:
		return part.rows
	return _built(jobs)


func _append(id: String, lod: String, pose: Transform3D, serial: int, wall_idx: int = -1, roof_style: String = "", window_states: Array = []) -> void:
	# Retaining walls and stone steps are collected for distance-LOD MultiMesh
	# chunks instead of the static house batches. lod stays in the signature for
	# the placement audit override; distance decides the visible LOD at runtime.
	if id in MASONRY_IDS or id in MODULE_IDS:
		_masonry_instances.append({"id": id, "pose": pose})
		return
	var entry: Dictionary = _assets[id + "_" + lod]
	var house := wall_idx >= 0 and HOUSE_SIZE.has(id)
	for slice: Dictionary in entry["slices"]:
		var tag: String = slice["tag"]
		var child_pose: Transform3D = slice["pose"]
		if house:
			if tag == "wall":
				_queue("wall", slice["arrays"], pose * child_pose, _wall_paint(WALL_COLORS[wall_idx], float(entry["wall_ref"])), [], [], true)
			elif tag == "roof":
				_queue("roof", slice["arrays"], pose * child_pose, _roof_paint(roof_style, float(entry["roof_ref"])))
			elif tag == "joinery":
				_queue("joinery", slice["arrays"], pose * child_pose, {}, entry["room_groups"], window_states)
			else:
				_queue(tag, slice["arrays"], pose * child_pose)
		else:
			_queue(tag, slice["arrays"], pose * child_pose)


func _roof_paint(style: String, ref_luminance: float) -> Dictionary:
	var spec: Dictionary = ROOF_PALETTES.get(style, ROOF_PALETTES["slab_grey"])
	var out := {"paint": Color(String(spec["paint"])).srgb_to_linear(), "ref": ref_luminance}
	if spec.has("accent"):
		out["accent"] = Color(String(spec["accent"])).srgb_to_linear()
	return out


func _wall_paint(hex: String, ref_luminance: float) -> Dictionary:
	return {"paint": Color(hex).srgb_to_linear(), "ref": ref_luminance}


static func _hash_mix(salt: int, a: int, b: int) -> int:
	var h: int = (salt * 73856093 + a * 19349663 + b * 83492791) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return (h ^ (h >> 16)) & 0x7fffffff


static func _hash_pick(salt: int, a: int, b: int, count: int) -> int:
	return posmod(_hash_mix(salt, a, b), count)


static func _roof_candidates(id: String) -> Array[String]:
	match id:
		"tile_courtyard":
			return ["tile_blue", "tile_orange", "tile_slate"]
		"tin_lean_to":
			return ["tin_green", "tin_rust"]
		"tank_roof":
			return ["tank_grey", "tank_green"]
		_:
			return ["slab_grey", "slab_green"]


func _avoid_wall(idx: int, pos: Vector2) -> int:
	for attempt in WALL_COLORS.size():
		var candidate := (idx + attempt) % WALL_COLORS.size()
		var clash := false
		for old: Dictionary in _style_history:
			if int(old["wall"]) == candidate and Vector2(old["pos"]).distance_to(pos) < 15.0:
				clash = true
				break
		if not clash:
			return candidate
	return idx


func _avoid_roof(style: String, pos: Vector2, choices: Array[String]) -> String:
	var start := choices.find(style)
	if start < 0:
		return style
	for attempt in choices.size():
		var candidate: String = choices[(start + attempt) % choices.size()]
		var clash := false
		for old: Dictionary in _style_history:
			if String(old["roof"]) == candidate and Vector2(old["pos"]).distance_to(pos) < 15.0:
				clash = true
				break
		if not clash:
			return candidate
	return style


func _window_states(id: String, lod: String, serial: int, row: int) -> Array:
	var groups: Array = _assets[id + "_" + lod]["room_groups"]
	var states: Array = []
	states.resize(groups.size())
	states.fill(0)
	if groups.is_empty():
		return states
	var lit_count := maxi(1, floori((groups.size() + 1) / 3.))
	if extra_window_lights:
		lit_count = maxi(1, floori((groups.size() + 1) / 2.))
	var order: Array[int] = []
	for i in groups.size():
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool:
		var sa := _hash_mix(57, serial, row * 31 + a)
		var sb := _hash_mix(57, serial, row * 31 + b)
		return a < b if sa == sb else sa > sb
	)
	var base_style := _hash_pick(83, serial, row, 2)
	for k in mini(lit_count, order.size()):
		var wi: int = order[k]
		states[wi] = 1 + ((base_style + k) % 2)
	return states


static func _variant(row: int, serial: int, gable: bool, storeys: int) -> String:
	# Do not consume the map's layout RNG. Vary old roof types and flat homes,
	# keeping one-storey houses low farther uphill; 3-storey draws get the
	# stepped rooftop-room type rather than a third full-width box.
	if gable or storeys <= 1:
		return HOUSE_IDS[posmod(serial + row, 2)]
	if storeys >= 3:
		return "tank_roof"
	return HOUSE_IDS[2 + posmod(serial + row * 2, 3)]


static func _lod(row: int) -> String:
	return "near" if row == 1 else "far"


## A flat, cut-and-retained hillside pad. Baseline _village_scan measures
## height at the downhill facade; beyond z=54 the rear is ~0.43 m/m higher.
## Leave the lot rectangle unchanged, but prevent a low house sinking into
## uphill ground. The actual land is untouched; the terrace hides the slope.
func pad_position(world, at: Vector3, w: float, d: float) -> Vector3:
	if not _ready:
		return at
	var y := at.y
	for dx: float in [-w * .46, 0.0, w * .46]:
		for dz: float in [-d * .48, 0.0, d * .48]:
			y = maxf(y, float(world.height(at.x + dx, at.z + dz)) - .035)
	return Vector3(at.x, y, at.z)


## Return the selected asset's roof height, for a collision box proposal.
func house_height(row: int, serial: int, gable: bool, storeys: int) -> float:
	if not _ready or row <= 0:
		return storeys * 3.0 + 1.0
	return float(_assets[_variant(row, serial, gable, storeys) + "_" + _lod(row)]["height"])


## A CPU-only source of the already decoded triangle arrays. The stock
## Mesh.generate_triangle_mesh() expands indices and builds its BVH in C++.
## There is no need to upload a temporary ArrayMesh and read it back.
class WallSlice extends Mesh:
	var arrays: Array
	var vertex_count: int
	var index_count: int
	func _get_surface_count() -> int: return 1
	func _surface_get_array_len(_surface: int) -> int: return vertex_count
	func _surface_get_array_index_len(_surface: int) -> int: return index_count
	func _surface_get_arrays(_surface: int) -> Array: return arrays
	func _surface_get_format(_surface: int) -> int:
		return Mesh.ARRAY_FORMAT_VERTEX | (Mesh.ARRAY_FORMAT_INDEX if index_count > 0 else 0)
	func _surface_get_primitive_type(_surface: int) -> int: return Mesh.PRIMITIVE_TRIANGLES


static func _wall_arrays_ok(arrays: Array) -> bool:
	if arrays.size() != Mesh.ARRAY_MAX or not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array or OS.has_feature("double"):
		return false
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var count := vertices.size()
	if count == 0:
		return false
	# The validated house imports use ordinary 3D positions, normals, UVs,
	# optional tangents/colours/UV2. Unusual layouts keep the old mesh path.
	for i in range(Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_INDEX):
		if arrays[i] != null:
			return false
	for i in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_COLOR, Mesh.ARRAY_TANGENT]:
		var attr: Variant = arrays[i]
		if attr == null:
			continue
		var expected: int = TYPE_PACKED_VECTOR3_ARRAY if i == Mesh.ARRAY_NORMAL else (TYPE_PACKED_COLOR_ARRAY if i == Mesh.ARRAY_COLOR else (TYPE_PACKED_FLOAT32_ARRAY if i == Mesh.ARRAY_TANGENT else TYPE_PACKED_VECTOR2_ARRAY))
		if typeof(attr) != expected or attr.size() != count * (4 if i == Mesh.ARRAY_TANGENT else 1):
			return false
	for v: Vector3 in vertices:
		if not v.is_finite():
			return false
	if arrays[Mesh.ARRAY_INDEX] == null:
		return count % 3 == 0
	if not arrays[Mesh.ARRAY_INDEX] is PackedInt32Array:
		return false
	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if order.is_empty() or order.size() % 3 != 0:
		return false
	for i: int in order:
		if i < 0 or i >= count:
			return false
	return true


## Recheck the current triangle/index lengths and bounds before entering the
## native mesh routine, even for a proved memo record. The sorted scratch
## copy is only for min/max; the original index order is never modified.
static func _wall_indices_ok(arrays: Array) -> bool:
	if arrays.size() != Mesh.ARRAY_MAX or not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
		return false
	var count: int = arrays[Mesh.ARRAY_VERTEX].size()
	if count == 0:
		return false
	if arrays[Mesh.ARRAY_INDEX] == null:
		return count % 3 == 0
	if not arrays[Mesh.ARRAY_INDEX] is PackedInt32Array:
		return false
	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if order.is_empty() or order.size() % 3 != 0:
		return false
	var bounds := order.duplicate()
	bounds.sort()
	return bounds[0] >= 0 and bounds[-1] < count


static func _wall_triangle_mesh(arrays: Array, verified: bool) -> TriangleMesh:
	if verified and not OS.has_feature("double") and _wall_indices_ok(arrays):
		var held := WallSlice.new()
		held.arrays = arrays
		held.vertex_count = arrays[Mesh.ARRAY_VERTEX].size()
		held.index_count = 0 if arrays[Mesh.ARRAY_INDEX] == null else arrays[Mesh.ARRAY_INDEX].size()
		var solid := held.generate_triangle_mesh()
		if solid != null:
			return solid
	# Preserve the previous behaviour for an unexpected or malformed layout.
	var soup := ArrayMesh.new()
	soup.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return soup.generate_triangle_mesh()


## Where the bare front wall of such a house stands (z, from its middle) at a
## place (x, y) on its face, or NAN: its porches and side rooms stand back, and
## doors, windows and awnings before it.
func wall_front(size: Vector2, row: int, serial: int, gable: bool, storeys: int, at: Vector2) -> float:
	if not _ready or row <= 0:
		return NAN
	var id := _variant(row, serial, gable, storeys)
	var nominal: Vector2 = HOUSE_SIZE[id]
	var wall := NAN
	var first := -INF
	for slice: Dictionary in _assets[id + "_" + _lod(row)]["slices"]:
		if not slice.has("solid"):
			slice["solid"] = _wall_triangle_mesh(slice["arrays"], slice.get("wall_cpu_ok", false) == true)
		var back: Transform3D = (slice["pose"] as Transform3D).affine_inverse()
		var hit: Dictionary = (slice["solid"] as TriangleMesh).intersect_ray(
			back * Vector3(at.x * nominal.x / size.x, at.y, nominal.y * .5 + 3.0), (back.basis * Vector3(0, 0, -1)).normalized())
		if hit.is_empty():
			continue
		var z := ((slice["pose"] as Transform3D) * (hit["position"] as Vector3)).z * size.y / nominal.y
		first = maxf(first, z)
		if slice["tag"] == "wall":
			wall = z if is_nan(wall) else maxf(wall, z)
	return wall if not is_nan(wall) and first - wall < .05 else NAN


## The nearest place in from one end of the front (x) where a thing of this
## size, held at height y, has plain wall behind all of it: (x, z of the wall),
## or NAN where the house has none.
func wall_spot(size: Vector2, row: int, serial: int, gable: bool, storeys: int, from: float, y: float, thing: Vector2) -> Vector2:
	for step in floori(size.x / .2):
		var x := from - signf(from) * .2 * step
		var z := wall_front(size, row, serial, gable, storeys, Vector2(x, y))
		var plain := not is_nan(z)
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			if plain:
				var other := wall_front(size, row, serial, gable, storeys, Vector2(x, y) + corner * thing * .5)
				plain = not is_nan(other) and absf(other - z) < .03
		if plain:
			return Vector2(x, z)
	return Vector2(NAN, NAN)


func add_house(pose: Transform3D, size: Vector2, row: int, serial: int, gable: bool, storeys: int) -> bool:
	if not _ready or _finished or row <= 0:
		return false
	var id := _variant(row, serial, gable, storeys)
	var lod := _lod(row)
	var nominal: Vector2 = HOUSE_SIZE[id]
	var basis := pose.basis * Basis.from_scale(Vector3(size.x / nominal.x, 1.0, size.y / nominal.y))
	var pos := Vector2(pose.origin.x, pose.origin.z)
	var wall_idx := _avoid_wall(_hash_pick(11, serial, row, WALL_COLORS.size()), pos)
	var choices := _roof_candidates(id)
	var roof_style := _avoid_roof(choices[_hash_pick(29, serial, row, choices.size())], pos, choices)
	var window_states := _window_states(id, lod, serial, row)
	for state: int in window_states:
		if state == 1:
			_lights_warm += 1
		elif state == 2:
			_lights_cool += 1
	_append(id, lod, Transform3D(basis, pose.origin), serial, wall_idx, roof_style, window_states)
	if _facade862 != null:
		_facade862.record(id, lod, Transform3D(basis, pose.origin), _wall_paint(WALL_COLORS[wall_idx], float(_assets[id + "_" + lod]["wall_ref"])))
	_style_history.append({"pos": pos, "wall": wall_idx, "roof": roof_style})
	_house_count += 1
	if lod == "near":
		_near_count += 1
	else:
		_far_count += 1
	return true


static func _retain_columns(span: float) -> int:
	var columns := maxi(1, roundi(span / RETAIN_WIDTH))
	# Keep stretched or squeezed courses inside 0.75..1.30 of the authored 4 m module.
	while columns > 1 and span / (RETAIN_WIDTH * float(columns)) < .75:
		columns -= 1
	while span / (RETAIN_WIDTH * float(columns)) > 1.3:
		columns += 1
	return columns


func _retaining(id: String, lod: String, center: Vector3, yaw: float, span: float, tall: float, serial: int) -> void:
	if tall < .12 or span < .15:
		return
	# New fieldstone contains a continuous recessed solid bed pierced by a
	# real drain. The old +.30 m flat quad would bury the joints and bore.
	if not _masonry_kit_active:
		_append_legacy_mortar(center, yaw, span, tall)
	# A tall hillside wall is courses, not giant vertically stretched rocks.
	# Courses overlap very slightly to avoid a light gap where modules meet.
	var columns := _retain_columns(span)
	var levels := maxi(1, ceili(tall / 1.7))
	var width := span / columns
	var ratio := width / RETAIN_WIDTH
	_masonry_width_min = minf(_masonry_width_min, ratio)
	_masonry_width_max = maxf(_masonry_width_max, ratio)
	var rise := tall / levels
	var rotation := Basis(Vector3.UP, yaw)
	for j in columns:
		for k in levels:
			var dx := -span * .5 + width * (j + .5)
			var p := center + rotation * Vector3(dx, 0.0, 0.0) + Vector3.UP * (rise * k)
			var scale := Vector3(width / RETAIN_WIDTH, (rise + (.014 if k < levels - 1 else 0.0)) / RETAIN_HEIGHT, 1.0)
			var mesh_id := id
			if _masonry_kit_active:
				# A corner module spans the same width as any straight and turns
				# its stones onto the two exposed end faces without a new pose.
				var terminal := 0 if posmod(serial + k, 2) == 0 else columns - 1
				var end_return := is_equal_approx(yaw, PI) and j == terminal
				var side_seed := roundi(center.x * 8.0) + 17 * roundi(center.z * 8.0) + 37 * k
				var pick := posmod(serial + j * 2 + k, 3) if is_equal_approx(yaw, PI) else _hash_pick(93, serial + j, side_seed, 3)
				mesh_id = MASONRY_IDS[3] if end_return else MASONRY_IDS[pick]
				if k < levels - 1:
					mesh_id = "stacked_bond" # no exposed coping on intermediate lifts
			_append(mesh_id, "near", Transform3D(rotation * Basis.from_scale(scale), p), serial)
			_module_count += 1


func _append_legacy_mortar(center: Vector3, yaw: float, span: float, tall: float) -> void:
	# A mortar backing fills the deep joints between the scanned stones.
	var prot := Basis(Vector3.UP, yaw)
	var pv := PackedVector3Array()
	var pn := PackedVector3Array()
	var pc := PackedColorArray()
	var pi := PackedInt32Array()
	var zback := 0.30
	var corners := [Vector3(-span*.5,-.10,zback), Vector3(span*.5,-.10,zback), Vector3(span*.5,tall+.05,zback), Vector3(-span*.5,tall+.05,zback)]
	for c: Vector3 in corners:
		pv.append(center + prot * c)
		pn.append(prot * Vector3(0.0, 0.0, 1.0))
		pc.append(Color(.30,.27,.225,0.0))
	for idx: int in [0,2,1,0,3,2, 0,1,2,0,2,3]:
		pi.append(idx)
	var muv := PackedVector2Array()
	muv.resize(pv.size())
	var ma := []
	ma.resize(Mesh.ARRAY_MAX)
	ma[Mesh.ARRAY_VERTEX] = pv
	ma[Mesh.ARRAY_NORMAL] = pn
	ma[Mesh.ARRAY_TEX_UV] = muv
	ma[Mesh.ARRAY_COLOR] = pc
	ma[Mesh.ARRAY_INDEX] = pi
	if _legacy_mortar == null:
		_legacy_mortar = Batch.new()
	_legacy_mortar.append(ma, Transform3D.IDENTITY)


func _transform_aabb(b: AABB, pose: Transform3D) -> AABB:
	var out := AABB(pose * b.position, Vector3.ZERO)
	for i in 8:
		var c := b.position + Vector3(
			b.size.x if (i & 1) else 0.0,
			b.size.y if (i & 2) else 0.0,
			b.size.z if (i & 4) else 0.0)
		out = out.expand(pose * c)
	return out


func _masonry_lod_source(id: String, lod: String) -> String:
	if _assets.has(id + "_" + lod):
		return lod
	if lod == "mid":
		# The legacy fallback kit only imported near/far modules.
		if _assets.has(id + "_near"):
			return "near"
		return "far"
	return "near" if _assets.has(id + "_near") else "far"


func _masonry_slice_mesh(id: String, lod: String, tag: String) -> ArrayMesh:
	var key := id + "_" + lod + "_" + tag
	if _masonry_mesh_cache.has(key):
		return _masonry_mesh_cache[key] as ArrayMesh
	var asset: Dictionary = _assets[id + "_" + lod]
	var mesh: ArrayMesh = null
	for slice: Dictionary in asset["slices"]:
		if String(slice["tag"]) != tag:
			continue
		var arrays: Array = slice["arrays"]
		mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		break
	_masonry_mesh_cache[key] = mesh
	return mesh


func _masonry_material_key(id: String) -> String:
	return "masonry_stairs" if id == "worn_flight" else "masonry_" + id


## Build per-type MultiMesh chunks in 8 m cells with near/mid/far visibility
## ranges measured on the cell's real geometry. Returns node/triangle totals.
func _build_masonry(world: Node3D) -> Dictionary:
	if _masonry_instances.is_empty():
		return {"nodes": 0, "triangles": 0, "cells": 0, "near_end": 0.0, "mid_end": 0.0, "max_radius": 0.0}
	var cells: Dictionary = {}
	for inst: Dictionary in _masonry_instances:
		var p: Vector3 = (inst["pose"] as Transform3D).origin
		var key := Vector2i(floori(p.x / MASONRY_CELL), floori(p.z / MASONRY_CELL))
		if not cells.has(key):
			cells[key] = []
		(cells[key] as Array).append(inst)
	var infos: Dictionary = {}
	var max_radius := 0.0
	for key: Vector2i in cells:
		var insts: Array = cells[key]
		var bounds := AABB()
		var first := true
		for inst: Dictionary in insts:
			var id: String = inst["id"]
			var source := _masonry_lod_source(id, "near")
			var mb: AABB = (_assets[id + "_" + source]["bounds"] as AABB)
			var wb := _transform_aabb(mb, inst["pose"])
			if first:
				bounds = wb
				first = false
			else:
				bounds = bounds.merge(wb)
		var center := bounds.get_center()
		var radius := 0.0
		for inst: Dictionary in insts:
			var id: String = inst["id"]
			var source := _masonry_lod_source(id, "near")
			var mb: AABB = (_assets[id + "_" + source]["bounds"] as AABB)
			var wb := _transform_aabb(mb, inst["pose"])
			for i in 8:
				var c := wb.position + Vector3(
					wb.size.x if (i & 1) else 0.0,
					wb.size.y if (i & 2) else 0.0,
					wb.size.z if (i & 4) else 0.0)
				radius = maxf(radius, c.distance_to(center))
		max_radius = maxf(max_radius, radius)
		infos[key] = {"center": center, "aabb": bounds, "radius": radius}
	# One shared boundary beyond 10 m + the largest cell radius guarantees that
	# every module within 10 m of the player is drawn with its near LOD.
	var near_end := maxf(MASONRY_NEAR_MIN, ceilf(max_radius + MASONRY_NEAR_SAFE + 0.25))
	var mid_end := near_end + MASONRY_MID_SPAN
	var nodes := 0
	var triangles := 0
	for key: Vector2i in cells:
		var info: Dictionary = infos[key]
		var center: Vector3 = info["center"]
		var wb: AABB = info["aabb"]
		var local_box := AABB(wb.position - center, wb.size)
		var by_type: Dictionary = {}
		for inst: Dictionary in cells[key]:
			var id: String = inst["id"]
			if not by_type.has(id):
				by_type[id] = []
			(by_type[id] as Array).append(inst["pose"])
		for id: String in by_type:
			var poses: Array = by_type[id]
			for lod: String in ["near", "mid", "far"]:
				var source := _masonry_lod_source(id, lod)
				var asset: Dictionary = _assets[id + "_" + source]
				for slice: Dictionary in asset["slices"]:
					var tag: String = slice["tag"]
					var mesh := _masonry_slice_mesh(id, source, tag)
					if mesh == null:
						continue
					var mm := MultiMesh.new()
					mm.transform_format = MultiMesh.TRANSFORM_3D
					mm.mesh = mesh
					mm.instance_count = poses.size()
					mm.custom_aabb = local_box
					var slice_pose: Transform3D = slice["pose"]
					for i in poses.size():
						mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, -center) * (poses[i] as Transform3D) * slice_pose)
					var node := MultiMeshInstance3D.new()
					node.name = "Masonry_%s_%s_%s_%d_%d" % [id, lod, tag, key.x, key.y]
					node.multimesh = mm
					node.material_override = _material(_masonry_material_key(id) if tag == "roof" else "joinery")
					node.transform = Transform3D(Basis.IDENTITY, center)
					node.custom_aabb = local_box
					node.gi_mode = GeometryInstance3D.GI_MODE_STATIC
					var near_fade_end:=near_end+LOD_CLEAR
					var mid_fade_end:=mid_end+LOD_CLEAR
					node.visibility_range_begin = 0.0 if lod == "near" else (near_fade_end if lod == "mid" else mid_fade_end)
					node.visibility_range_end = near_fade_end if lod == "near" else (mid_fade_end if lod == "mid" else MASONRY_FAR_END)
					node.visibility_range_begin_margin = 0.0 if lod == "near" else LOD_FADE
					node.visibility_range_end_margin = LOD_FADE
					node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
					node.set_meta("masonry_lod", lod)
					node.set_meta("masonry_type", id)
					node.set_meta("masonry_tag", tag)
					node.set_meta("masonry_cell", key)
					node.set_meta("masonry_center", center)
					node.set_meta("masonry_near_end", near_end)
					node.set_meta("masonry_mid_end", mid_end)
					node.set_meta("masonry_radius", float(info["radius"]))
					world.add_child(node)
					nodes += 1
					var tris := 0
					for s in mesh.get_surface_count():
						tris += mesh.surface_get_array_index_len(s) / 3
					triangles += tris * poses.size()
	return {"nodes": nodes, "triangles": triangles, "cells": cells.size(),
		"near_end": near_end, "mid_end": mid_end, "max_radius": max_radius}


func _yard_top(at: Vector3, w: float, front: float, rear: float) -> void:
	# One continuous textured apron above the natural slope. House base is
	# 2cm above it. This is a real top surface, no placeholder boxes.
	var x0 := at.x - w * .5 - .43
	var x1 := at.x + w * .5 + .43
	var y := at.y - .02
	var vs := PackedVector3Array([Vector3(x0,y,front),Vector3(x1,y,front),Vector3(x1,y,rear),Vector3(x0,y,rear)])
	var ns := PackedVector3Array([Vector3.UP,Vector3.UP,Vector3.UP,Vector3.UP])
	var uv := PackedVector2Array()
	for v in vs:
		uv.append(Vector2(v.x, v.z))
	var c := Color(.30, .285, .255, 1.0)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vs
	arrays[Mesh.ARRAY_NORMAL] = ns
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray([c,c,c,c])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0,1,2,0,2,3])
	_queue("roof", arrays, Transform3D.IDENTITY)


## Retain each raised pad on downhill and side edges. Old _yard collision
## remains a coarse block; do not turn decorative drains/planters into colliders.
func add_yard(world, at: Vector3, w: float, d: float, row: int, serial: int) -> bool:
	if not _ready or _finished or row <= 0:
		return false
	var front := at.z - d * .5 - 1.9
	var rear := at.z + d * .5 + .45
	var id: String = MODULE_IDS[posmod(serial + row, 2)]
	var span := w + .88
	var low := minf(float(world.height(at.x - w * .5, front)), float(world.height(at.x + w * .5, front))) - .12
	var high := maxf(.15, at.y - low)
	_retaining(id, "near", Vector3(at.x, low, front + RETAIN_DEPTH * .5), PI, span, high, serial)
	_yard_top(at, w, front + RETAIN_DEPTH * .5, rear)
	world.solid(Vector3(at.x, low + high * .5, front + 1.05), Vector3(w + .9, high, 2.1))
	# Return walls recede into the hill in short retaining sections, so the
	# sides taper with actual terrain rather than enclosing every pad in cubes.
	var run := rear - front - RETAIN_DEPTH
	var segments := maxi(1, roundi(run / 3.8))
	var length := run / segments
	for side: float in [-1.0, 1.0]:
		var x := at.x + side * (w * .5 + .43 - RETAIN_DEPTH * .5)
		for j in segments:
			var z0 := front + RETAIN_DEPTH + length * j
			var z1 := z0 + length
			var b := minf(float(world.height(x,z0)), float(world.height(x,z1))) - .09
			_retaining(id, "near", Vector3(x,b,(z0+z1)*.5), side*PI*.5, length, at.y-b, serial)
	return true


## Two 12-tread flights replace the original 22 decorative steps; sample
## terrain rise at the start/end of each so rails and treads sit on the hill.
## Module front points +Z locally, so PI rotation runs uphill toward +world Z.
## Baseline steps are decorative; no new physics collision is added here.
func add_steps(world, x: float, z: float, wide: float, row: int, serial: int) -> bool:
	if not _ready or _finished or row <= 0:
		return false
	var total := 22.0 * .43
	var flight := total * .5
	# A shallow slope still gets usable-sized risers; if terrain turns level,
	# leave the original lane so it does not become an unnatural staircase.
	var middle := float(world.height(x, z + flight))
	var bottom := float(world.height(x,z))
	var top := float(world.height(x,z + total))
	if minf(middle-bottom,top-middle) < .36:
		return false
	var step_ratio := wide / STEP_WIDTH
	_masonry_step_width_min = minf(_masonry_step_width_min, step_ratio)
	_masonry_step_width_max = maxf(_masonry_step_width_max, step_ratio)
	for i in 2:
		var z0 := z + flight * i
		var y0 := bottom if i == 0 else middle
		var y1 := middle if i == 0 else top
		var scale_y := (y1 - y0) / STEP_RISE
		var lift := STEP_BASE_OFFSET + STEP_CLEARANCE + STEP_BURIED * scale_y
		# Subtract the old base offset: origin rises by the buried depth plus clearance.
		# The old pose sat at y0 - .035; the corrected pose sits at y0 - .035 + lift.
		var center := Vector3(x, y0 - STEP_BASE_OFFSET + lift, z0 + flight * .5)
		var scale := Vector3(wide / STEP_WIDTH, scale_y, flight / STEP_LENGTH)
		_append("worn_flight" if _masonry_kit_active else "alley_steps", "near", Transform3D(Basis(Vector3.UP,PI) * Basis.from_scale(scale), center), serial)
		_module_count += 1
		if world.has_method("solid_at"):
			_stair_walk_collider(world, x, z0, z0 + flight, wide, y0, y1, scale_y, lift)
	return true


func _stair_walk_collider(world, x: float, z0: float, z1: float, wide: float, y0: float, y1: float, scale_y: float, lift: float) -> void:
	# Walkable ramp along the visible tread tops; the terrain mesh stays below it.
	var low := y0 - STEP_BASE_OFFSET + lift + .145 * scale_y
	var high := y0 - STEP_BASE_OFFSET + lift + STEP_RISE * scale_y
	var lead_in := float(world.height(x, z0 - .8))
	var lead_out := float(world.height(x, z1 + .6))
	_stair_ramp(world, x, z0 - .8, lead_in, z0, low, wide)
	_stair_ramp(world, x, z0, low, z1, high, wide)
	_stair_ramp(world, x, z1, high, z1 + .6, lead_out, wide)


func _stair_ramp(world, x: float, za: float, ya: float, zb: float, yb: float, wide: float) -> void:
	var dz := zb - za
	var dy := yb - ya
	var length := sqrt(dz * dz + dy * dy)
	var angle := atan2(dy, dz)
	var basis := Basis(Vector3.RIGHT, -angle)
	var center := Vector3(x, (ya + yb) * .5, (za + zb) * .5) - basis.y * .10
	world.solid_at(Transform3D(basis, center), Vector3(wide, .20, length))
	# Side aprons: a short slope from each ramp edge down to the surrounding
	# ground so a walker can step onto the stairs from the side without
	# catching on the 7-24 cm side of the ramp box.
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	var faces := PackedVector3Array()
	for side: float in [-1.0, 1.0]:
		var ix := x + side * (wide * .5 - .12)
		var ox := x + side * (wide * .5 + .45)
		var ia := Vector3(ix, ya, za)
		var ib := Vector3(ix, yb, zb)
		var oa := Vector3(ox, float(world.height(ox, za)), za)
		var ob := Vector3(ox, float(world.height(ox, zb)), zb)
		if side > 0.0:
			faces.append_array([ia, ib, ob, ia, ob, oa])
		else:
			faces.append_array([ia, ob, ib, ia, oa, ob])
	shape.set_faces(faces)
	cs.shape = shape
	body.add_child(cs)
	world.add_child(body)


var _room758_active := false


## One replacement set or none. The old marked deep-window kit remains valid on its own;
## a mixed old/new set, missing room shader or bad new room falls back to the original
## whole-house set through prepare's existing all-or-none path. No mixed night lighting.
func _window758_set_ok() -> bool:
	_room758_active = false
	var upgraded := 0
	var invalid := false
	for id: String in HOUSE_IDS:
		for lod: String in ["near", "far"]:
			var e: Dictionary = _assets[id + "_" + lod]
			var has_extra := false
			var has_metric := false
			var fixtures: Dictionary = {}
			for slice: Dictionary in e["slices"]:
				var ar: Array = slice["arrays"]
				if ar[Mesh.ARRAY_TEX_UV2] == null:
					continue
				var meta: PackedVector2Array = ar[Mesh.ARRAY_TEX_UV2]
				var uv: PackedVector2Array = ar[Mesh.ARRAY_TEX_UV]
				for vi in meta.size():
					if absf(absf(meta[vi].y - .5) - .3125) < .001:
						has_metric = true
					if absf(absf(meta[vi].y - .5) - .21875) >= .001:
						continue
					has_extra = true
					if String(slice["tag"]) != "joinery":
						invalid = true
					var gi := roundi(meta[vi].x*256.) - 1
					if gi < 0 or gi >= (e["room_groups"] as Array).size():
						invalid = true
					if absf(uv[vi].x - 32.) < .01:
						fixtures[gi] = true
			if has_extra or has_metric:
				upgraded += 1
				if not has_extra or not has_metric or fixtures.size() != (e["room_groups"] as Array).size():
					invalid = true
	if upgraded == 0:
		return true
	if invalid or upgraded != HOUSE_IDS.size()*2 or not ResourceLoader.exists(WINDOW758_JOINERY) or not ResourceLoader.exists(WINDOW758_GLASS):
		return false
	var finish := load(WINDOW758_JOINERY) as Shader
	var pane := load(WINDOW758_GLASS) as Shader
	if finish == null or pane == null:
		return false
	_room758_active = true
	return true



var _window_insert_cache758: Dictionary = {}
# Three near entries, at most 768 KiB of plain serialized slices in the bake.
const WINDOW758_MEMO_LIMIT := 256 * 1024


func _read_insert758(path: String) -> Dictionary:
	if not ResourceLoader.exists(path):
		return {}
	var scene := load(path) as PackedScene
	if scene == null:
		return {}
	var node := scene.instantiate()
	var slices: Array[Dictionary] = []
	var ok := _collect(node, Transform3D.IDENTITY, slices)
	node.free()
	var groups := _marked_window_groups(slices)
	if not ok or not groups["ok"] or not groups["present"] or (groups["groups"] as Array).size() != 1:
		return {}
	return {"slices": slices, "groups": groups["groups"]}


func _insert_record_ok758(spec: Dictionary) -> bool:
	return spec.get("slices") is Array and not spec["slices"].is_empty() and spec.get("groups") is Array and spec["groups"].size() == 1


func _remember_insert758(key: String, memo: bool) -> bool:
	if _window_insert_cache758.has(key):
		return true
	var path := WINDOW758_ROOT + key + ".glb"
	if not ResourceLoader.exists(path):
		return false
	var spec: Dictionary
	if memo and Bake.available(keeper):
		var live: Array = [null]
		var make := func() -> Dictionary:
			var data := _read_insert758(path)
			live[0] = data
			# A large or unsupported insert still renders through the live path.
			return data if var_to_bytes(data).size() <= WINDOW758_MEMO_LIMIT else {}
		spec = ImportMemo.checked(keeper, "village_insert758", path, make)
		if not _insert_record_ok758(spec):
			spec = live[0] if live[0] != null else _read_insert758(path)
	else:
		spec = _read_insert758(path)
	if not _insert_record_ok758(spec):
		return false
	_window_insert_cache758[key] = spec
	return true


## Optional non-hillside owner hook. Omit unless its old pane/room is REMOVED and the
## facade has a physical aperture. wall_pose origin=exterior sill centre, +local Z outward.
## Never touches row0, layout, collision, or another worker's scene automatically.
func add_window_insert_758(wall_pose: Transform3D, aperture: Vector2, style: int, light_state: int = 1, far: bool = false) -> bool:
	if not _ready or _finished or not _room758_active or style < 0 or style >= 3 or aperture.x <= .1 or aperture.y <= .1:
		return false
	if light_state < 0 or light_state > 2:
		return false
	var key: String = WINDOW758_STYLES[style] + ("_far" if far else "_near")
	if not _remember_insert758(key, not far):
		return false
	var spec: Dictionary = _window_insert_cache758[key]
	var fitted := wall_pose * Transform3D(Basis.from_scale(Vector3(aperture.x / 1.40, aperture.y / 1.20, 1.0)), Vector3.ZERO)
	for slice: Dictionary in spec["slices"]:
		var tag := String(slice["tag"])
		var t: Transform3D = fitted * (slice["pose"] as Transform3D)
		if tag == "glass":
			_queue("glass", slice["arrays"], t)
		elif tag == "joinery":
			_queue("joinery", slice["arrays"], t, {}, spec["groups"], [light_state])
		else:
			_queue("joinery", slice["arrays"], t) # mineral reveal on the removable insert
	return true


## Owner preflight for add_window_insert_758: the room window set is live and
## every standalone insert mesh this LOD needs is present. Callers strip old
## panes/cards only after this returns true.
func window758_ready(far: bool = false) -> bool:
	if not _ready or not _room758_active:
		return false
	for style: String in WINDOW758_STYLES:
		if not ResourceLoader.exists(WINDOW758_ROOT + style + ("_far" if far else "_near") + ".glb"):
			return false
	return true


func _scan_textures(mat:ShaderMaterial, prefix: String, scan: String) -> void:
	var root := "res://assets/photoreal/"
	for part: String in ["diff", "nor", "arm"]:
		mat.set_shader_parameter(prefix + "_" + part, load(root + scan + "_" + part + ".webp"))


func _material(key: String) -> Material:
	if _material_cache.has(key):
		return _material_cache[key]
	var material: Material
	if key.begins_with("masonry"):
		var stone := ShaderMaterial.new()
		if key == "masonry_stairs":
			stone.shader = load(STAIR_SHADER)
			_scan_textures(stone, "flr", "concrete_floor_02")
			_scan_textures(stone, "wall6", "concrete_wall_006")
			_scan_textures(stone, "wall7", "concrete_wall_007")
		else:
			stone.shader = load(MASONRY_SHADER)
			_scan_textures(stone, "rock0", "seaside_rock")
			_scan_textures(stone, "rock1", "dark_rock")
			_scan_textures(stone, "rock2", "mossy_rock")
			var kind := key.trim_prefix("masonry_")
			stone.set_shader_parameter("mas_drain", MASONRY_DRAIN.get(kind, Vector2(0.551401, 0.469200)))
		_material_cache[key] = stone
		return stone
	if key == "glass":
		var glass := ShaderMaterial.new()
		glass.shader = (load(WINDOW758_GLASS) as Shader) if _room758_active else GlassShader
		material = glass
	else:
		var finish := ShaderMaterial.new()
		finish.shader = (load(WINDOW758_JOINERY) as Shader) if key == "joinery" and _room758_active else _finish_shader
		if key == "masonry":
			finish.set_shader_parameter("metal_mix", .15)
			finish.set_shader_parameter("masonry_mix", 1.0)
		else:
			finish.set_shader_parameter("metal_mix", .28 if key == "joinery" else (0.0 if key == "wall" else .15))
			if key == "wall":
				finish.set_shader_parameter("wall_mix", 1.0)
				finish.set_shader_parameter("near_detail", 1.0)
		material = finish
	_material_cache[key] = material
	return material


## Seal the batch once AFTER the nested row/lot loops. House walls, roofs,
## joinery and glass stay in at most four merged mesh surfaces; fieldstone
## retaining walls and steps are distance-LOD MultiMesh chunks per type.
## Row 0's _house_put batches remain as in baseline.
func finish(world: Node3D) -> Dictionary:
	if not _ready or _finished:
		return {}
	_finished = true
	var triangles := 0
	var calls := 0
	# Stage first: legacy surfaces remain intact if any component of the add-on fails.
	var facade: Dictionary = _facade862.seal(world) if _facade862 != null else {}
	var rows := _rows(world, not facade.is_empty())
	if not facade.is_empty():
		rows["wall"] = (facade["static"] as Batch).packed() # real invariant shell, not an invisible backer
	var keys := rows.keys()
	keys.sort()
	for key: String in keys:
		var instance := MeshInstance3D.new()
		instance.name = "HarbourVillageBatch_" + key
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, rows[key])
		instance.mesh = mesh
		instance.material_override = facade["wall_material"] if key == "wall" and not facade.is_empty() else _material(key)
		if key == "wall" and not facade.is_empty():
			instance.add_child(facade["detail"]) # all mesh vertices are in village-local metric coordinates
		instance.gi_mode = GeometryInstance3D.GI_MODE_STATIC
		instance.visibility_range_end = 260.0
		world.add_child(instance)
		triangles += floori(float((rows[key][Mesh.ARRAY_INDEX] as PackedInt32Array).size()) / 3.0)
		calls += 1
	if _legacy_mortar != null and not _legacy_mortar.indices.is_empty():
		var mortar := MeshInstance3D.new()
		mortar.name = "HarbourVillageMasonry_legacy_mortar"
		mortar.mesh = _legacy_mortar.as_mesh()
		mortar.material_override = _material("roof")
		mortar.gi_mode = GeometryInstance3D.GI_MODE_STATIC
		mortar.visibility_range_end = 260.0
		world.add_child(mortar)
		triangles += floori(float(_legacy_mortar.indices.size()) / 3.0)
	var masonry := _build_masonry(world)
	triangles += int(masonry["triangles"])
	var stats := {
		"houses": _house_count, "near": _near_count, "far": _far_count,
		"modules": _module_count, "surfaces": calls, "triangles": triangles,
		"lights_warm": _lights_warm, "lights_cool": _lights_cool,
		"window_kit_active": _window_kit_active,
		"masonry_kit_active": _masonry_kit_active,
		"masonry_cells": int(masonry["cells"]),
		"masonry_nodes": int(masonry["nodes"]),
		"masonry_triangles": int(masonry["triangles"]),
		"masonry_near_end": float(masonry["near_end"]),
		"masonry_mid_end": float(masonry["mid_end"]),
		"masonry_max_radius": float(masonry["max_radius"]),
		"masonry_width_min": (_masonry_width_min if _masonry_width_max > 0.0 else 0.0),
		"masonry_width_max": _masonry_width_max,
		"masonry_step_width_min": (_masonry_step_width_min if _masonry_step_width_max > 0.0 else 0.0),
		"masonry_step_width_max": _masonry_step_width_max,
	}
	# Existing direct-batch accounting stays comparable; record all extra cell geometry separately.
	stats["facade_kit_active"] = not facade.is_empty()
	stats["facade_details"] = facade.get("stats", {})
	world.set_meta("harbour_village_batch_stats", stats)
	# Optional fixed, decorative quay kit. Do not consume placement RNG, replace
	# bollards, attach to boats, or add a collision body. finish runs off-tree.
	var iron_path := "res://assets/photoreal/harbour_quay_iron/QuayIronFitments.tscn"
	if world.has_node("SolbaramQuayApron") and not world.has_node("QuayIronFitments") and ResourceLoader.exists(iron_path):
		if _iron == null: _iron = load(iron_path) as PackedScene
		var iron := _iron
		if iron != null:
			var iron_node:=iron.instantiate() as Node3D
			world.add_child(iron_node)
			_quay_iron_lod(iron_node)
	return stats
## Quay iron keeps its high-detail near mesh through the walkable 19 m band,
## then cross-fades near→mid→far with a two-metre dither overlap. The source
## kit's own scene ranges stay untouched for its standalone validator.
static func _quay_iron_lod(iron:Node3D)->void:
	const FADE:=2.0
	## Boundaries start the 2 m fade at 19.5 m or farther, clear of the 19 m
	## walkable band, while the near LOD stays in use across that whole band.
	const B1:=21.5
	const B2:=37.5
	for anchor in iron.get_children():
		var near:=anchor.get_node_or_null("Near/Hardware") as MeshInstance3D
		var mid:=anchor.get_node_or_null("Mid/Hardware") as MeshInstance3D
		var far:=anchor.get_node_or_null("Far/Hardware") as MeshInstance3D
		if near!=null:
			near.visibility_range_begin=0.0;near.visibility_range_end=B1
			near.visibility_range_begin_margin=0.0;near.visibility_range_end_margin=FADE
			near.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		if mid!=null:
			mid.visibility_range_begin=B1;mid.visibility_range_end=B2
			mid.visibility_range_begin_margin=FADE;mid.visibility_range_end_margin=FADE
			mid.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		if far!=null:
			far.visibility_range_begin=B2
			far.visibility_range_begin_margin=FADE;far.visibility_range_end_margin=FADE
			far.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
