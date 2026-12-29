extends RefCounted
## Casimbu dry-season gallery wood ONLY. Leaf assembly is separate.
## Original placement transforms and solid() calls are retained by the map.
## LODs share the same branch endpoints and stable socket IDs. Every mesh
## has closed bark tubes with clockwise front faces (Godot convention).
const TILE := 24.0
const DISTANCES := [0.0, 27.0, 55.0, 92.0, 0.0]
const BARK := 'jolcham_oak_bark_01'
const Fidelity := preload('res://maps/Fidelity.gd')
const RootBase := preload('res://maps/photoreal/CasimbuRootBase.gd')

static func _material(world, palm:=false) -> Material:
	var mat := Fidelity.scan_material(BARK, .68 if palm else .46, Color('c4b9a4') if palm else Color('b6a993'))
	if mat == null:
		return world.paint('7a6c5a' if palm else '5a4535', .91)
	mat.roughness = .92
	mat.metallic_specular = .05
	mat.normal_scale = 1.15
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	return mat

# Swept rings, local grain UV, continuous tapered radius and irregular plating.
# Tangent rotates with each ring axis, including roots and bent branches.
static func _tube(st: SurfaceTool, path: PackedVector3Array, radii: Array, sides: int, seed: int, buttress:=false) -> void:
	var rows: Array = []
	var norms: Array = []
	var length_m := 0.0
	var tex_y: Array[float] = []
	var previous_x := Vector3.ZERO
	for row in path.size():
		if row > 0: length_m += path[row].distance_to(path[row-1])
		tex_y.append(length_m)
		var axis := (path[mini(path.size()-1,row+1)]-path[maxi(0,row-1)]).normalized()
		var x := previous_x-axis*previous_x.dot(axis)
		if x.length_squared()<.00001: x = axis.cross(Vector3.RIGHT if absf(axis.x)<.9 else Vector3.UP)
		x=x.normalized()
		previous_x=x
		var z := axis.cross(x)
		var ring := PackedVector3Array()
		var normals := PackedVector3Array()
		for j in sides:
			var theta := TAU*j/sides
			var dir := x*cos(theta)+z*sin(theta)
			var r: float = radii[row]*(1.0+.055*sin(theta*3.0+seed)+.034*cos(theta*5.0+row*.25+seed))
			if buttress:
				var flare := pow(maxf(0.0,cos(theta*5.0+seed+row*.19)),3.0)
				r *= 1.0 + flare * 0.95 * exp(-float(row)*.9)
			ring.append(path[row]+dir*r)
			normals.append(dir)
		rows.append(ring)
		norms.append(normals)
	for row in path.size()-1:
		for j in sides:
			for corner: int in [0,2,1,1,2,3]:
				var a := row+(corner>>1)
				var b := j+(corner&1)
				var index := b%sides
				st.set_normal(norms[a][index])
				st.set_uv(Vector2(float(b)/sides,tex_y[a]*4.0))
				st.set_color(Color('827560').lerp(Color.WHITE, smoothstep(0.0,.12,tex_y[a])) if buttress else Color.WHITE)
				st.add_vertex(rows[a][index])
	# Closed end caps, deliberately clockwise as viewed from outside.
	for end: int in [0,path.size()-1]:
		var axis := (path[1]-path[0]).normalized() if end==0 else (path[end]-path[end-1]).normalized()
		var normal := -axis if end==0 else axis
		for j in sides:
			st.set_normal(normal)
			st.set_uv(Vector2(.5,.5))
			st.set_color(Color.WHITE)
			st.add_vertex(path[end])
			for k: int in ([j,(j+1)%sides] if end==0 else [(j+1)%sides,j]):
				st.set_normal(normal)
				st.set_uv(Vector2(.5+.5*cos(TAU*k/sides),.5+.5*sin(TAU*k/sides)))
				st.set_color(Color.WHITE)
				st.add_vertex(rows[end][k])

static func _new_surface() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

static func _finish(st: SurfaceTool) -> ArrayMesh:
	st.index()
	st.generate_tangents()
	return st.commit()

# Height-normalized gallery species. Tall type's first fork is higher and
# spread broader, ordinary type branches rise irregularly from a low bole.
static func _pattern(variant: int, tall: bool) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 528170 + variant + (91 if tall else 0)
	var spine := PackedVector3Array()
	for i in 12:
		var y := float(i)/11.0
		spine.append(Vector3(.021*sin(y*4.5+variant)*y,y,.014*sin(y*6.0+variant)*y))
	var branches: Array = []
	var sockets: Array = []
	for i in (9 if tall else 12):
		var t := float(i)/(8.0 if tall else 11.0)
		var f := lerpf(.58 if tall else .32,.88,t)
		var root := spine[mini(10,roundi(f*11.0))]
		var angle := variant*.7+i*2.399963+rng.randf_range(-.43,.43)
		var along := Vector3(cos(angle),0,sin(angle))
		var across := along.cross(Vector3.UP)
		var reach := (0.205 if tall else .185)*sin(.7+2.0*t)*rng.randf_range(.8,1.22)
		var mid := root+along*reach*.47+Vector3.UP*rng.randf_range(.032,.09)
		var tip := root+along*reach+across*rng.randf_range(-.024,.024)+Vector3.UP*rng.randf_range(.055,.12)*(1.0-t*.5)
		var radius := lerpf(.010,.0036,t)
		branches.append({'path':PackedVector3Array([root,mid,tip]),'radii':[radius,radius*.57,.0014],'detail':0})
		sockets.append({'id':'b%d_tip'%i,'position':tip,'direction':(tip-mid).normalized(),'detail':0})
		for j in 4:
			var fraction := .40+.15*j
			var start := root.lerp(mid,fraction/.47) if fraction<.47 else mid.lerp(tip,(fraction-.47)/.53)
			var side := -1.0 if j%2 else 1.0
			var end := start+along*reach*.24+across*side*reach*rng.randf_range(.22,.38)+Vector3.UP*rng.randf_range(.025,.059)
			var bend := start.lerp(end,.48)-Vector3.UP*.005
			branches.append({'path':PackedVector3Array([start,bend,end]),'radii':[radius*.46,radius*.25,.0007],'detail':1})
			sockets.append({'id':'b%d_s%d'%[i,j],'position':end,'direction':(end-bend).normalized(),'detail':1})
	return {'spine':spine,'branches':branches,'sockets':sockets}

static func attachments(variant: int, tall:=false) -> Array:
	# All normalized sockets, independent of active bark LOD; Local can
	# transform with instance_transform and tile global transform.
	return _pattern(variant,tall).sockets

static var _wood_cache := {}

## With a `world`, the arrays come from its baked file.
static func _wood(variant: int, tall: bool, lod: int, world = null) -> ArrayMesh:
	var key := Vector3i(variant,int(tall),lod)
	if _wood_cache.has(key): return _wood_cache[key]
	var arrays: Array = _wood_arrays(variant,tall,lod) if world==null else world.keep('wood_%d_%d_%d'%[variant,int(tall),lod], func() -> Array: return _wood_arrays(variant,tall,lod))
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	_wood_cache[key] = mesh
	return mesh

static func _wood_arrays(variant: int, tall: bool, lod: int) -> Array:
	var st := _new_surface()
	var pattern := _pattern(variant,tall)
	var source: PackedVector3Array = pattern.spine
	# Root ring remains at original buried base. The flare ends well below
	# chest height; collision dimensions remain owned by CasimbuRiffle.
	var center := PackedVector3Array([source[0],source[0]+Vector3.UP*.012,source[0]+Vector3.UP*.028,source[0]+Vector3.UP*.058])
	var radii: Array = RootBase.radii(tall)
	for j in range(1,source.size()):
		center.append(source[j])
		radii.append(lerpf(.012 if tall else .0105,.0012,pow(float(j)/11.0,.85)))
	var sides: int = [16,12,8,6][lod]
	# Only distant wood is simplified. Preserve the basal rings and exact
	# primary endpoints; sockets and their names remain generated by _pattern.
	if lod>=2:
		var reduced := PackedVector3Array()
		var rr := []
		for j in center.size():
			if j<5 or j==center.size()-1 or j%2==0:
				reduced.append(center[j])
				rr.append(radii[j])
		center = reduced
		radii = rr
	_tube(st,center,radii,sides,variant,true)
	for n in pattern.branches.size():
		var b: Dictionary = pattern.branches[n]
		if b.detail == 1 and (lod>=2 or (lod==1 and n%5 in [2,4])): continue
		# At the last tier, the smallest alternate upper branches are hidden
		# inside distant crowns. Keep a closed, solid trunk and irregular fork.
		if lod==3 and floori(float(n)/5.0)%2!=0: continue
		var branch_sides: int = 4 if lod==1 and b.detail==1 else maxi(4, floori(sides*.5))
		_tube(st,b.path,b.radii,branch_sides,variant+b.path.size())
	st.index()
	st.generate_tangents()
	return st.commit_to_arrays()

static func _tile(world, poses: Array, variant: int, tall: bool, tile: Vector2i, mat: Material) -> void:
	var pivot := Vector3((tile.x+.5)*TILE,0,(tile.y+.5)*TILE)
	for lod in 4:
		var local_poses: Array = []
		for pose: Transform3D in poses:
			local_poses.append(Transform3D(pose.basis,pose.origin-pivot))
		var batch: MultiMeshInstance3D = world.batch(_wood(variant,tall,lod,world),local_poses,mat)
		batch.position = pivot
		batch.name = 'CasimbuGallery_%s_v%d_%d_%d_l%d'%['emergent' if tall else 'gallery',variant,tile.x,tile.y,lod]
		batch.visibility_range_begin = DISTANCES[lod]
		batch.visibility_range_end = DISTANCES[lod+1]
		# The crown casts the distant shade; minute wood does not need to
		# repeat its geometry into the distant cascade.
		if lod>=2: batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batch.set_meta('tree_variant',variant)
		batch.set_meta('tree_tall',tall)
		batch.set_meta('tree_wood_lod',lod)
		# Logical anchors are recorded once (LOD0), even if hidden.
		if lod==0:
			batch.set_meta('leaf_sockets',attachments(variant,tall))
			batch.set_meta('tree_poses',local_poses.duplicate())
	# Actual terrain-gated roots have their own sparse draw. Never split or
	# change the original gallery nodes/pose lists used by Local leaf assembly.
	var rooted:Array=[]
	var contacts:=RootBase.support_samples(variant,tall)
	if not contacts.is_empty():
		rooted=world.keep('rooted',func()->Array: return _rooted(world,poses,contacts,pivot))
	if not rooted.is_empty():
		for lod in 4:
			var roots:MultiMeshInstance3D=world.batch(RootBase.mesh(variant,tall,lod,world),rooted,mat)
			roots.position=pivot
			roots.name='CasimbuButtress_%s_v%d_%d_%d_l%d'%['emergent' if tall else 'gallery',variant,tile.x,tile.y,lod]
			roots.visibility_range_begin=DISTANCES[lod]
			roots.visibility_range_end=DISTANCES[lod+1]
			if lod>=2: roots.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			roots.set_meta('root_variant',variant)
			roots.set_meta('root_tall',tall)
			roots.set_meta('root_lod',lod)
			if lod==0:roots.set_meta('root_poses',rooted.duplicate())

static func _rooted(world, poses: Array, contacts: PackedVector3Array, pivot: Vector3) -> Array:
	var out:Array=[]
	for pose:Transform3D in poses:
		if RootBase.eligible(world,pose,contacts):
			out.append(Transform3D(pose.basis,pose.origin-pivot))
	return out

static func gallery(world, crowns_at: Array, tall: Array) -> void:
	var mat := _material(world)
	for group in 2:
		var poses: Array = crowns_at if group==0 else tall
		var bins := {}
		for pose: Transform3D in poses:
			var tile := Vector2i(floori(pose.origin.x/TILE),floori(pose.origin.z/TILE))
			var variant := posmod(roundi(pose.origin.x*23.0+pose.origin.z*39.0),4)
			var key := Vector3i(tile.x,variant,tile.y)
			if not bins.has(key): bins[key]=[]
			bins[key].append(pose)
		for key: Vector3i in bins:
			_tile(world,bins[key],key.y,group==1,Vector2i(key.x,key.z),mat)

static func _palm_mesh() -> ArrayMesh:
	# Original stem transforms have world-metre XZ and height-scaled Y;
	# retain their centres and lean. Real stem scars are shallow ridges.
	var st := _new_surface()
	var path := PackedVector3Array()
	var radii := []
	for i in 41:
		var f := i/40.0
		path.append(Vector3(0,f-.5,0))
		radii.append(lerpf(.30,.22,f)*(1.012 if i%2==0 else .985))
	_tube(st,path,radii,14,291)
	return _finish(st)

static func palms(world, trunks: Array, fronds: Array) -> void:
	if trunks.is_empty(): return
	var stem: MultiMeshInstance3D = world.batch(_palm_mesh(),trunks,_material(world,true))
	stem.name = 'CasimbuBabacuWood'
	stem.set_meta('frond_sockets',fronds.duplicate())
	# No frond mesh: metadata retains original orientation/position per frond.

static func castanheira(world, origin: Vector3, limbs: Array) -> void:
	var st := _new_surface()
	var path := PackedVector3Array([Vector3.ZERO,Vector3.UP*1.2,Vector3.UP*4,Vector3.UP*12,Vector3(.22,20,0),Vector3(.4,29,.12),Vector3(.3,36,.27),Vector3(.3,44,.3)])
	_tube(st,path,[1.6,1.18,.98,.92,.85,.76,.69,.19],22,72,true)
	var sockets: Array = []
	for i in limbs.size():
		var pose: Transform3D = limbs[i]
		var tip := pose.origin-origin
		var root := Vector3(.25,clampf(tip.y-8.0,29.0,37.0),.2)
		if tip.distance_to(root)<.2: continue
		var mid := root.lerp(tip,.48)+Vector3.UP*1.4
		_tube(st,PackedVector3Array([root,mid,tip]),[.46,.28,.07],14,72+i)
		sockets.append({'id':'castanheira_b%d'%i,'position':tip,'direction':(tip-mid).normalized(),'detail':0})
	var wood: MeshInstance3D = world.draw_mesh(world,_finish(st),origin,_material(world))
	wood.name = 'CasimbuCastanheiraWood'
	wood.set_meta('leaf_sockets',sockets)
	wood.set_meta('original_crown_poses',limbs.duplicate())
