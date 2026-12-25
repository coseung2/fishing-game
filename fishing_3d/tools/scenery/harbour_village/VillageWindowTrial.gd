extends SceneTree
## Actual GLB import + current helper integration QA. This test exercises the
## user's existing lot RNG and batch/lighting contract, not the full map render.
const V := preload("res://maps/photoreal/harbour/HarbourVillage.gd")
class Hill:
	extends Node3D
	var solids: Array = []
	func height(_x: float, z: float) -> float:
		return 1.2+maxf(0.0,z-54.0)*.43
	func solid(p: Vector3,s: Vector3) -> void:
		solids.append([p,s])
var failed := 0
var checks := 0
var ray_tests := 0
var min_depth := INF
var lots: Array = []
var asset_scales: Dictionary = {}

func _initialize() -> void:
	call_deferred("_run")

func ck(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		if failed <= 40:
			push_error(msg)

func axis_scale(n: Vector3, scales: Vector2) -> float:
	return scales.x if absf(n.x) > absf(n.z) else scales.y

func triangles(entry: Dictionary, tag: String, marked_only := false) -> Array:
	var result: Array = []
	var wanted: Dictionary = {}
	if marked_only:
		for group: Array in entry["room_groups"]:
			for vi: int in group:
				wanted[vi] = true
	for slice: Dictionary in entry["slices"]:
		if slice["tag"] != tag:
			continue
		var ar: Array = slice["arrays"]
		var vs: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = ar[Mesh.ARRAY_INDEX] if ar[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var pose: Transform3D = slice["pose"]
		for k in range(0, vs.size() if ix.is_empty() else ix.size(), 3):
			var a: int = k if ix.is_empty() else ix[k]
			var b: int = k+1 if ix.is_empty() else ix[k+1]
			var c: int = k+2 if ix.is_empty() else ix[k+2]
			if marked_only and not (wanted.has(a) and wanted.has(b) and wanted.has(c)):
				continue
			result.append(PackedVector3Array([pose*vs[a],pose*vs[b],pose*vs[c]]))
	return result

func nearest(origin: Vector3, direction: Vector3, tris: Array, limit: float) -> float:
	var best := limit
	for tri: PackedVector3Array in tris:
		# Fast AABB rejection in a small, room-local segment.
		var end := origin + direction * limit
		var skip := false
		for axis in 3:
			var lo := minf(tri[0][axis], minf(tri[1][axis], tri[2][axis]))
			var hi := maxf(tri[0][axis], maxf(tri[1][axis], tri[2][axis]))
			if maxf(origin[axis],end[axis]) < lo-.0001 or minf(origin[axis],end[axis]) > hi+.0001:
				skip = true
				break
		if skip:
			continue
		var hit: Variant = Geometry3D.ray_intersects_triangle(origin,direction,tri[0],tri[1],tri[2])
		if hit != null:
			var d: float = origin.distance_to(hit)
			if d > .0001 and d < best:
				best = d
	return best

func check_windows(key: String, entry: Dictionary) -> void:
	var marker := V.new()._marked_window_groups(entry["slices"])
	ck(marker["ok"] and marker["present"], key+" invalid or absent UV2 groups")
	ck(not entry["room_groups"].is_empty(),key+" no room light groups")
	var panes := triangles(entry,"glass")
	var backs := triangles(entry,"joinery",true)
	var opaque := triangles(entry,"wall")+triangles(entry,"joinery")+triangles(entry,"roof")
	var scale: Vector2 = asset_scales.get(key, Vector2.ONE)
	var broad := 0
	var reached := 0
	var minimum := INF
	var bad_depth := 0
	var bad_seal := 0
	for tri: PackedVector3Array in panes:
		var cross := (tri[1]-tri[0]).cross(tri[2]-tri[0])
		if cross.length()*.5 < .015:
			continue
		var normal := cross.normalized()
		if absf(normal.y) > .10:
			continue
		broad += 1
		var point := (tri[0]+tri[1]+tri[2])/3.
		var ahead := nearest(point,normal,backs,2.0)
		var behind := nearest(point,-normal,backs,2.0)
		var d := minf(ahead,behind)
		if d >= 1.999:
			continue
		reached += 1
		var inward := normal if ahead <= behind else -normal
		var actual := d * axis_scale(inward,scale)
		minimum = minf(minimum,actual)
		min_depth = minf(min_depth,actual)
		if actual < .598:
			bad_depth += 1
		var tangent := inward.cross(Vector3.UP).normalized()
		for direction: Vector3 in [inward,(inward+.40*tangent).normalized(),(inward-.40*tangent).normalized(),(inward+.40*Vector3.UP).normalized(),(inward-.40*Vector3.UP).normalized()]:
			ray_tests += 1
			var limit := (d+.18)/maxf(.85,direction.dot(inward))
			var start := point+direction*.001
			var hit := nearest(start,direction,opaque,limit)
			if hit >= limit-.0001:
				bad_seal += 1
	ck(broad>0 and reached==broad,key+" marker back rays reached %s/%s"%[reached,broad])
	ck(bad_depth==0,key+" glass-to-room-back <0.60m: %d"%bad_depth)
	ck(bad_seal==0,key+" room shell leaks: %d"%bad_seal)
	print("WINDOWS ",key," groups=",entry["room_groups"].size()," broad=",broad," reached=",reached," min_scaled_depth=",minimum," depth_short=",bad_depth," leaks=",bad_seal)

func vec3(v: Array) -> Vector3:
	return Vector3(float(v[0]),float(v[1]),float(v[2]))

func frame_probes(key: String, entry: Dictionary, contracts: Dictionary) -> void:
	var split := key.rsplit("_",true,1)
	var data: Dictionary = contracts[split[0]][split[1]]
	var joinery := triangles(entry,"joinery")
	var actual_min := INF
	var actual_max := 0.0
	var mismatches := 0
	for window: Dictionary in data["windows"]:
		var n := vec3(window["normal_godot"])
		var f0 := vec3(window["frame_probe"][0])
		var f1 := vec3(window["frame_probe"][1])
		var hit0 := nearest(f0+n*.04,-n,joinery,.08)
		var hit1 := nearest(f1-n*.04,n,joinery,.08)
		if absf(hit0-.04)>.004 or absf(hit1-.04)>.004:
			mismatches += 1
		var d := f0.distance_to(f1) + (hit1-.04) + (hit0-.04)
		var matched_lot := false
		for lot: Array in lots:
			if lot[2] != key:
				continue
			matched_lot = true
			var m := d * axis_scale(n,lot[3])
			actual_min = minf(actual_min,m)
			actual_max = maxf(actual_max,m)
		if not matched_lot:
			actual_min = minf(actual_min,d)
			actual_max = maxf(actual_max,d)
	ck(mismatches==0,key+" physical frame front/back plane mismatches="+str(mismatches))
	ck(actual_min>=.079 and actual_max<=.151,key+" physical frame depth out of 8–15cm range: "+str([actual_min,actual_max]))
	print("FRAME ",key," windows=",data["windows"].size()," real_depth=[",actual_min,",",actual_max,"] mismatches=",mismatches)

func _run() -> void:
	var old := V.new()
	for id: String in V.HOUSE_IDS+V.MODULE_IDS:
		for lod: String in ["near","far"]:
			ck(old._load_asset(id,lod),id+" legacy fixture didn't load")
	old._finish_shader = load(V.FINISH_SHADER)
	old._ready = true
	var kit := V.new()
	if not kit.prepare():
		push_error("could not prepare the complete village")
		quit(1)
		return
	var require_windows := OS.get_cmdline_user_args().has("--require-windows")
	var contracts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(V.WINDOW_ROOT+"window_contract.json")) if require_windows else {}
	ck(kit._window_kit_active==require_windows,"all-or-none new window path mismatch")
	var before := Hill.new()
	var after := Hill.new()
	root.add_child(before)
	root.add_child(after)
	var rng := RandomNumberGenerator.new()
	rng.seed=9014
	var serial := 0
	var lanes := 0
	var row0 := 0
	for row in 5:
		var x := -7.0+row*3.0
		var last_end := INF
		while x < 44.0:
			var w := rng.randf_range(6.0,10.5)
			var d := rng.randf_range(6.0,7.6)
			var at := Vector3(x+w*.5,0,49.0+row*9.4+rng.randf_range(-.8,.8))
			if at.x+w*.5>46.0:
				break
			at.y=before.height(at.x,at.z-d*.5)
			if row>2 and rng.randf()<.34+.14*(row-3):
				x+=w*.8
				continue
			var gable := rng.randf()<.42
			var storeys := 1 if gable else rng.randi_range(2,3)
			if row>1:
				storeys=mini(storeys,2 if row==2 else 1+serial%2)
			var yaw := PI+rng.randfn(0.0,.03)
			if row==0:
				row0+=1
				ck(not kit.add_house(Transform3D(Basis(Vector3.UP,yaw),at),Vector2(w,d),row,serial,gable,storeys),"front row changed")
			else:
				var id := V._variant(row,serial,gable,storeys)
				var lod := V._lod(row)
				var key := id+"_"+lod
				var sz: Vector2 = Vector2(w,d)/V.HOUSE_SIZE[id]
				var prev: Vector2 = asset_scales.get(key,Vector2(INF,INF))
				asset_scales[key]=Vector2(minf(prev.x,sz.x),minf(prev.y,sz.y))
				var p0 := old.pad_position(before,at,w,d)
				var p1 := kit.pad_position(after,at,w,d)
				ck(p0==p1,"house pad moved")
				ck(old.add_yard(before,p0,w,d,row,serial) and kit.add_yard(after,p1,w,d,row,serial),"yard changed")
				if at.x-w*.5-last_end>1.0 and at.x-w*.5-last_end<9.0:
					var s0 := old.add_steps(before,(at.x-w*.5+last_end)*.5,at.z-d*.5-2.4,minf(at.x-w*.5-last_end-.35,1.7),row,serial)
					var s1 := kit.add_steps(after,(at.x-w*.5+last_end)*.5,at.z-d*.5-2.4,minf(at.x-w*.5-last_end-.35,1.7),row,serial)
					ck(s0==s1,"lane changed")
					lanes += 1 if s0 else 0
				ck(old.add_house(Transform3D(Basis(Vector3.UP,yaw),p0),Vector2(w,d),row,serial,gable,storeys),"old house missing")
				ck(kit.add_house(Transform3D(Basis(Vector3.UP,yaw),p1),Vector2(w,d),row,serial,gable,storeys),"new house missing")
				ck(absf(old.house_height(row,serial,gable,storeys)-kit.house_height(row,serial,gable,storeys))<.002,"roof/collision height changed")
				var states: Array = kit._window_states(id,lod,serial,row)
				ck(states==old._window_states(id,lod,serial,row),"old light identity changed")
				var again := kit._window_states(id,lod,serial,row)
				ck(states==again,"non-deterministic light selection")
				ck(states.count(1)+states.count(2)==maxi(1,floori((states.size()+1)/3.0)) if states.size()>0 else true,"night light count changed formula")
				lots.append([row,serial,key,sz,states.count(1),states.count(2)])
			last_end=at.x+w*.5
			x+=w+rng.randf_range(1.2,3.4)
			serial+=1
	ck(before.solids==after.solids,"yard collider positions changed")
	ck(old._style_history==kit._style_history,"wall/roof palettes changed")
	for id: String in V.HOUSE_IDS:
		for lod: String in ["near","far"]:
			var key := id+"_"+lod
			var orig: Dictionary = old._assets[key]
			var new: Dictionary = kit._assets[key]
			var a: AABB = orig["bounds"]
			var b: AABB = new["bounds"]
			ck(a.position.distance_to(b.position)<.002 and a.end.distance_to(b.end)<.002,key+" envelope changed")
			print("ASSET ",key," old_groups=",orig["room_groups"].size()," new_groups=",new["room_groups"].size()," old_tris=",orig["triangles"]," new_tris=",new["triangles"])
			if require_windows:
				check_windows(key,new)
				frame_probes(key,new,contracts)
	var old_stats := old.finish(before)
	var new_stats := kit.finish(after)
	ck(row0==4 and lots.size()==16 and lanes==11,"deterministic lot layout changed")
	ck(old_stats["houses"]==new_stats["houses"] and old_stats["modules"]==new_stats["modules"] and old_stats["near"]==new_stats["near"] and old_stats["far"]==new_stats["far"],"house/module counts changed")
	ck(old_stats["lights_warm"]==new_stats["lights_warm"] and old_stats["lights_cool"]==new_stats["lights_cool"],"old warm/cool room counts changed")
	ck(old_stats["surfaces"]==new_stats["surfaces"] and new_stats["surfaces"]<=4,"batch surfaces changed")
	# Compare the actual painted roof post-batch, not just the palette labels.
	var old_roof := before.get_node("HarbourVillageBatch_roof") as MeshInstance3D
	var new_roof := after.get_node("HarbourVillageBatch_roof") as MeshInstance3D
	var old_a := old_roof.mesh.surface_get_arrays(0)
	var new_a := new_roof.mesh.surface_get_arrays(0)
	ck(old_a[Mesh.ARRAY_VERTEX]==new_a[Mesh.ARRAY_VERTEX] and old_a[Mesh.ARRAY_COLOR]==new_a[Mesh.ARRAY_COLOR] and old_a[Mesh.ARRAY_INDEX]==new_a[Mesh.ARRAY_INDEX],"actual roof geometry/paint changed")
	var join := after.get_node("HarbourVillageBatch_joinery") as MeshInstance3D
	var cols: PackedColorArray = join.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var warm := 0
	var cool := 0
	for c: Color in cols:
		if absf(c.a-.25)<.01: warm += 1
		if absf(c.a-.75)<.01: cool += 1
	ck(warm>0 and cool>0,"actual joinery batch lost warm/cool emission marker")
	print("LAYOUT ",lots)
	print("OLD ",old_stats," NEW ",new_stats," warm_vertices=",warm," cool_vertices=",cool)
	print("WINDOW_TRIAL checks=",checks," rays=",ray_tests," min_depth=",min_depth," failures=",failed)
	before.queue_free()
	after.queue_free()
	quit(0 if failed==0 else 1)
