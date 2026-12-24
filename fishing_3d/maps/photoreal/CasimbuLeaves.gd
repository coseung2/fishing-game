extends RefCounted
## Leaves for Casimbu's gallery forest, its babaçu and the Brazil nut: sprays
## photographed from modelled leaves (tools/scenery/tropical/leaves.py) hung on
## the twig ends CasimbuTrees records. October, the end of the dry season: the
## crowns are full but dusty, and here and there one is turning.
const DIR := 'res://assets/photoreal/tropical/'
const LEAF := preload('res://maps/photoreal/SprayLeaf.gdshader')
const Trees := preload('res://maps/photoreal/CasimbuTrees.gd')
const LeafRanges := preload('res://maps/photoreal/CasimbuLeafRanges.gd')
## Seen by the eye alone, and by the water's mirror too.
const EYE := 4
const BOTH := 1
const LEVELS: Array[Vector4] = [Vector4(-1, 1, 26, 2), Vector4(26, 2, 54, 3), Vector4(54, 3, 96, 6), Vector4(96, 6, -1, 1)]
const Blades:=preload('res://maps/photoreal/CasimbuLeafBlades.gd')
## Visual baseline. For the explicit performance A/B only, set both
## handoff distances to 10 and handoff fades to 1.25; do not alter one alone.
const REAL_NEAR:=Vector4(-1,1,12,1.5)
const CURVED_MID:=Vector4(12,1.5,26,2)
const REAL_TILE:=6.0
## Cards at every twig end, and how large, by level.
const MANY := [8, 5, 4, 3]
const LARGE := [1.0, 1.26, .56, .74]
const FROND_LONG := 5.4

static var _book := {}


static func _page(plant: String, far: bool) -> Dictionary:
	if _book.is_empty(): _book = JSON.parse_string(FileAccess.get_file_as_string(DIR + 'sprays.json'))
	return _book[plant]['far' if far else 'near']


static func _skin(world, plant: String, far: bool, high: float, reach: Vector4, tints: Array, mirror := false, lean := .075) -> ShaderMaterial:
	var stem := DIR + plant + ('' if plant in ['frond', 'vine'] else ('_far' if far else '_near'))
	var m := ShaderMaterial.new()
	m.shader = LEAF
	m.set_shader_parameter('base_map', load(stem + '_color.webp'))
	m.set_shader_parameter('relief_map', load(stem + '_nt.webp'))
	m.set_shader_parameter('keep', PackedFloat32Array(_page(plant, far).keep))
	m.set_shader_parameter('model_height', high)
	m.set_shader_parameter('ranges', reach)
	m.set_shader_parameter('mirror_only', mirror)
	m.set_shader_parameter('lean', lean)
	m.set_shader_parameter('tint_a', Color(tints[0]))
	m.set_shader_parameter('tint_b', Color(tints[1]))
	m.set_shader_parameter('waxy', .18)
	m.set_shader_parameter('gain', .70)
	m.set_shader_parameter('through', .85)
	return world.windy(m)


## A leaf card from `base` along `way`, folded down the middle, its tip hanging.
static func _card(st: SurfaceTool, base: Vector3, way: Vector3, up: Vector3, wide: float, long: float, cell: Array, own: float, rows: int, flip: bool, middle: Vector3, radii: Vector3, sculpted:=false, physical:=false) -> void:
	way = way.normalized()
	var side := way.cross(up)
	if side.length_squared() < 1e-6: side = way.cross(Vector3.RIGHT)
	side = side.normalized()
	up = side.cross(way).normalized()
	var points := []
	for j in rows + 1:
		var t := float(j) / rows
		var c := base + way * long * t + Vector3.DOWN * .10 * long * t * t
		var taper:=1.
		if sculpted:
			taper=(.90+.10*pow(maxf(0.,sin(PI*t)),.72)) if physical else (.57+.46*pow(maxf(0.,sin(PI*t)),.72))
			c+=side*wide*.14*sin(PI*t)*sin(own*TAU*2.)+up*wide*.13*sin(PI*t)
			c+=Vector3.DOWN*long*.10*t*t
		for i in 3:
			var s := i - 1.0
			if not sculpted:
				points.append([c + side * s * wide * .5 - up * absf(s) * .24 * wide * .5, Vector2(cell[0] + cell[2] * (.5 + .5 * s * (-1.0 if flip else 1.0)), cell[1] + cell[3] * (1.0 - t)), t])
			else:
				var edge:=s*wide*.5*taper*(1.+.10*s*sin(own*TAU+t*5.))
				var fold:=absf(s)*wide*(.13+.10*sin(PI*t))
				points.append([c+side*edge-up*fold,Vector2(cell[0]+cell[2]*(.5+.5*s*(-1. if flip else 1.)),cell[1]+cell[3]*(1.-t)),t])
	var mid := base + way * long * .5
	var off := (mid - middle) / radii
	# Lit as part of one round crown, a little by its own lie; dark inside it.
	var out := ((mid - middle) / (radii * radii)).normalized()
	var normal := (up*.82+out*.18).normalized() if physical else (out + Vector3.UP * .42 + up * .35).normalized()
	var open := clampf(.16 + .84 * smoothstep(.35, 1.05, off.length()) * (.62 + .38 * smoothstep(-.8, .7, off.y)), 0.0, 1.0)
	for j in rows:
		for i in 2:
			var a := j * 3 + i
			var order:Array[int]=[a,a+1,a+4,a,a+4,a+3]
			if not sculpted:
				for k: int in order:
					var p: Array = points[k]
					st.set_normal(normal)
					st.set_uv(p[1])
					st.set_color(Color(open, .35 + .65 * p[2], .002 + own * .992, 1))
					if physical:st.set_custom(0,Color(base.x,base.y,base.z,1.))
					st.add_vertex(p[0])
			else:
				for l in [0,3]:
					var p0:Vector3=points[order[l]][0];var p1:Vector3=points[order[l+1]][0];var p2:Vector3=points[order[l+2]][0]
					var face:Vector3=(p2-p0).cross(p1-p0).normalized()
					var indices:Array[int]=[order[l],order[l+1],order[l+2]]
					if face.dot(up)<0.:
						face=-face;indices=[order[l],order[l+2],order[l+1]]
					var nrm:Vector3=(face*.82+normal*.18).normalized() if physical else (face*.42+normal*.58).normalized()
					for k:int in indices:
						var p:Array=points[k]
						st.set_normal(nrm);st.set_uv(p[1]);st.set_color(Color(open,.35+.65*p[2],own,1.))
						if physical:st.set_custom(0,Color(base.x,base.y,base.z,1.))
						st.add_vertex(p[0])


static func _crown(sockets: Array, plant: String, level: int, metre: float, seed_value: int, sculpted:=false) -> ArrayMesh:
	var far := level >= 2
	var page := _page(plant, far)
	var cells: Array = page.cells.values()
	var size: float = float(page.metres[0]) * metre
	var low := Vector3.ONE * INF
	var high := -low
	for s: Dictionary in sockets:
		low = low.min(s.position)
		high = high.max(s.position)
	var middle := (low + high) * .5
	var radii := ((high - low) * .5 + Vector3.ONE * size * .55).max(Vector3.ONE * .001)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 7 + level
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in sockets.size():
		if level == 3 and n % 2: continue
		var s: Dictionary = sockets[n]
		var way: Vector3 = s.direction
		var side := way.cross(Vector3.UP).normalized()
		for k in MANY[level]:
			var d := way if k == 0 else (way * rng.randf_range(.3, 1.0) + side * (1.0 if k % 2 else -1.0) * rng.randf_range(.4, 1.1) + Vector3.UP * rng.randf_range(-.45, .75)).normalized()
			var long: float = size * LARGE[level] * rng.randf_range(.80, 1.14)
			# They clothe the twig back from its end, not its tip alone.
			var from: Vector3 = s.position - way * long * (rng.randf_range(.05, .95) if k else .55)
			var up := (Vector3.UP + Vector3(rng.randf_range(-.9, .9), rng.randf_range(-.2, .2), rng.randf_range(-.9, .9))).normalized()
			var cell:Array=cells[rng.randi()%cells.size()]
			var number:float=rng.randf()
			var flip:bool=rng.randf()<.5
			_card(st,from,d,up,long,long,cell,Blades.ownership(seed_value,n,k) if sculpted else number,2 if level==0 else 1,flip,middle,radii,sculpted)
	st.index()
	st.generate_tangents()
	return st.commit()


## Casimbu gallery-only middle distance, physical-length alternate leaf twigs.
## Existing true leaf near tier and all far tiers remain untouched.
static var _mid_book:Dictionary={}
static func _mid_page()->Dictionary:
	if _mid_book.is_empty():
		_mid_book=JSON.parse_string(FileAccess.get_file_as_string(DIR+"casimbu_mid.json"))
	return _mid_book

static func _mid_crown(sockets:Array,level:int,metre:float,seed_value:int)->ArrayMesh:
	var page:=_mid_page()
	var cells:Array=page.cells.values()
	var size:float=float(page.metres[0])*metre
	var low:=Vector3.ONE*INF;var high:Vector3=-low
	for s:Dictionary in sockets:
		low=low.min(s.position);high=high.max(s.position)
	var middle:Vector3=(low+high)*.5
	var radii:Vector3=((high-low)*.5+Vector3.ONE*size*.55).max(Vector3.ONE*.001)
	var rng:=RandomNumberGenerator.new();rng.seed=seed_value*7+level
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0,SurfaceTool.CUSTOM_RGBA_FLOAT)
	for n in sockets.size():
		var s:Dictionary=sockets[n]
		var way:Vector3=s.direction
		var side:=way.cross(Vector3.UP).normalized()
		for k in MANY[level]:
			var direction:Vector3=way if k==0 else (way*rng.randf_range(.3,1.)+side*(1. if k%2 else -1.)*rng.randf_range(.4,1.1)+Vector3.UP*rng.randf_range(-.45,.75)).normalized()
			# No L1 size multiplier: preserve physical leaf dimensions through LOD.
			var from:Vector3=s.position-way*size*(rng.randf_range(.15,.48) if k else .35)
			var up:=Vector3.UP+Vector3(rng.randf_range(-.9,.9),rng.randf_range(-.2,.2),rng.randf_range(-.9,.9))
			var cell:Array=cells[rng.randi()%cells.size()]
			var own:float=Blades.ownership(seed_value,n,k)
			var flip:bool=rng.randf()<.5
			_card(st,from,direction,up.normalized(),size,size,cell,own,2 if level==0 else 1,flip,middle,radii,level==0,true)
	st.index();st.generate_tangents();return st.commit()

static func _mid_skin(world,reach:Vector4,tints:Array,metre:float)->ShaderMaterial:
	var m:=ShaderMaterial.new();m.shader=preload("res://maps/photoreal/CasimbuMidSpray.gdshader")
	m.set_shader_parameter("base_map",load(DIR+"casimbu_mid_color.webp"))
	m.set_shader_parameter("relief_map",load(DIR+"casimbu_mid_nt.webp"))
	m.set_shader_parameter("keep",PackedFloat32Array(_mid_page().keep))
	m.set_shader_parameter("model_height",1.)
	m.set_shader_parameter("physical_nominal",1./metre)
	m.set_shader_parameter("ranges",reach)
	m.set_shader_parameter("tint_a",Color(tints[0]));m.set_shader_parameter("tint_b",Color(tints[1]))
	m.set_shader_parameter("gain",.67);m.set_shader_parameter("through",.66);m.set_shader_parameter("waxy",.12)
	return world.windy(m)

static func _hang(world, mesh: ArrayMesh, skin: Material, poses: Array, pivot: Vector3, label: String, reach: Vector4, layers: int, shade := false, allow_split := true, wind_padding := 0.) -> void:
	# The two nearest gallery tiers have the highest triangle cost. Split
	# only dense 24m batches into up to four 12m groups, keeping transforms
	# and shader seeds byte-for-byte. Never split sparse/far proxy draws.
	if allow_split and poses.size()>=8 and label.begins_with('CasimbuGallery_') and (label.ends_with('_leaves_0') or label.ends_with('_leaves_1')):
		var groups := LeafRanges.partition(poses)
		if groups.size()>1:
			var suffix := label.right(9)
			var stem := label.left(-9)
			for k: Vector2i in groups:
				_hang(world,mesh,skin,groups[k],pivot,stem+'_s%d_%d'%[k.x,k.y]+suffix,reach,layers,shade,false,wind_padding)
			return
	# All crown/frond/stalk meshes have exactly one surface. Share their
	# geometry resources across batches and bind the same skin per node,
	# rather than duplicating identical arrays for each tile/subtile.
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = poses.size()
	var pad := 0.0
	for i in poses.size():
		mm.set_instance_transform(i, poses[i])
		pad = maxf(pad, Vector2(poses[i].origin.x, poses[i].origin.z).length())
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = skin
	node.name = label
	node.position = pivot
	node.layers = layers
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if shade else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Each tree hands over by its own distance; the tile only has to cover them.
	if reach.x >= 0.0: node.visibility_range_begin = maxf(0.0, reach.x - reach.y - pad - 14.0)
	if reach.z >= 0.0: node.visibility_range_end = reach.z + reach.w + pad + 14.0
	world.add_child(node)
	# The shader knows the actual root distance in each viewport. Replace
	# loose tile-plus-14m bounds with conservative exact root-to-AABB bounds.
	# Non-leaf stalks and unbounded hero crowns keep their original behavior.
	if skin is ShaderMaterial and (label.begins_with('CasimbuGallery_') or label.begins_with('CasimbuFrond_')):
		LeafRanges.configure(node,poses,reach)
		if wind_padding>0.:
			var box:=LeafRanges.bounds_for(mesh,poses).grow(wind_padding)
			node.multimesh.custom_aabb=box
			var range_m:=LeafRanges.limits(box,poses,reach)
			node.visibility_range_begin=range_m.x
			node.visibility_range_end=range_m.y


## What grows on each of the four gallery skeletons and on the tall ones.
const KINDS := [
	['broad', ['ffffff', 'e3e6b0'], 1.0], ['broad', ['d8ecc8', 'fff0b8'], .92],
	['pinnate', ['f4ffe0', 'ffe9a8'], .95], ['palmate', ['ffffff', 'dfe8b8'], .95]]


## Distant crown: separate closed, creased broad leaves oriented on actual
## twig sockets. No ellipsoid or atlas plane. All tiers preserve source poses.
static func _far_face(st:SurfaceTool,pts:Array[Vector3],uv:Array[Vector2],a:int,b:int,c:int,inside:Vector3,open:float,own:float)->void:
	var normal:Vector3=(pts[c]-pts[a]).cross(pts[b]-pts[a]).normalized()
	var order:Array[int]=[a,b,c]
	if normal.dot((pts[a]+pts[b]+pts[c])/3.-inside)<0.:
		order=[a,c,b];normal=-normal
	for i:int in order:
		st.set_normal(normal);st.set_uv(uv[i]);st.set_color(Color(open,.35+.65*uv[i].y,own,1.));st.add_vertex(pts[i])

static func _far_leaf(st:SurfaceTool,at:Vector3,way:Vector3,span:float,width:float,roll:float,open:float,own:float)->void:
	var dir:=way.normalized()
	var side:=dir.cross(Vector3.UP if absf(dir.y)<.94 else Vector3.RIGHT).normalized().rotated(dir,roll)
	var up:=side.cross(dir).normalized()
	var mid:=at+dir*span*.46
	var tip:=at+dir*span-up*span*.10
	var pts:Array[Vector3]=[at,mid+side*width*.5,mid+up*span*.065,mid-side*width*.5,tip,mid-up*span*.018]
	var uv:Array[Vector2]=[Vector2(.5,0),Vector2(0,.46),Vector2(.5,.46),Vector2(1,.46),Vector2(.5,1),Vector2(.5,.46)]
	var inside:Vector3=(pts[0]+pts[1]+pts[2]+pts[3]+pts[4]+pts[5])/6.
	for f:Array in [[0,1,2],[1,4,2],[4,3,2],[3,0,2],[1,0,5],[4,1,5],[3,4,5],[0,3,5]]:
		_far_face(st,pts,uv,f[0],f[1],f[2],inside,open,own)

static func _far_crown(sockets:Array,plant:String,level:int,metre:float,seed_value:int)->ArrayMesh:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng:=RandomNumberGenerator.new();rng.seed=918219+seed_value*37
	var lo:=Vector3.ONE*INF;var hi:Vector3=-lo
	for s:Dictionary in sockets:
		var p:Vector3=s.position;lo=lo.min(p);hi=hi.max(p)
	var center:Vector3=(lo+hi)*.5
	for i in sockets.size():
		# Nested subsets for L3: omit every fourth socket and alternate branches.
		if level==3 and i%4==3:continue
		var s:Dictionary=sockets[i]
		var at:Vector3=s.position
		var way:Vector3=s.direction.normalized()
		var side:=way.cross(Vector3.UP if absf(way.y)<.94 else Vector3.RIGHT).normalized()
		var edge:float=Vector2(at.x-center.x,at.z-center.z).length()
		var open:float=clampf(.33+.67*smoothstep(.04,.23,edge)*smoothstep(lo.y-.01,hi.y+.04,at.y),.30,1.)
		for j in (1 if level==3 else 2):
			var sign_v:float=1. if (i+j)%2==0 else -1.
			var d:Vector3=(way*rng.randf_range(.45,.88)+side*sign_v*rng.randf_range(.38,.98)+Vector3.UP*rng.randf_range(-.42,.25)).normalized()
			# Size is a distant foliage unit, not botanical single-leaf scale:
			# broken, overlapping foliage lobes remain separate 3D volumes.
			var span:float=metre*rng.randf_range(1.00,1.65)
			if level==3:span*=1.16
			var width:float=span*rng.randf_range(.58,.86 if plant=="palmate" else .74)
			var root:Vector3=at-way*span*rng.randf_range(.12,.48)
			_far_leaf(st,root,d,span,width,rng.randf_range(-.7,.7),open,Blades.ownership(seed_value,i,j))
	st.index();return st.commit()

static func _far_skin(world,plant:String,reach:Vector4,tints:Array,mirror:bool)->ShaderMaterial:
	var m:=ShaderMaterial.new();m.shader=preload("res://maps/photoreal/CasimbuFarCanopy.gdshader")
	m.set_shader_parameter("ranges",reach)
	m.set_shader_parameter("mirror_only",mirror)
	m.set_shader_parameter("leaf_scan",load("res://assets/photoreal/nature/oak_leaf_color.webp"))
	var colors:Array=["405b31","769052"] if plant=="broad" else (["365332","70864c"] if plant=="pinnate" else ["465e36","829350"])
	m.set_shader_parameter("dark_leaf",Color(colors[0]));m.set_shader_parameter("light_leaf",Color(colors[1]))
	m.set_shader_parameter("tint_a",Color(tints[0]));m.set_shader_parameter("tint_b",Color(tints[1]))
	return world.windy(m)

static func gallery(world) -> void:
	var meshes := {}
	var skins := {}
	for node in world.get_children():
		if not node.has_meta('leaf_sockets') or not node.has_meta('tree_poses'): continue
		var v: int = node.get_meta('tree_variant')
		var tall: bool = node.get_meta('tree_tall')
		var kind: Array = KINDS[(v + 2) % 4] if tall else KINDS[v]
		var metre: float = kind[2] / (27.0 if tall else 15.2)
		var poses: Array = node.get_meta('tree_poses')
		var near_key:='r%d_%s'%[v,tall]
		var mid_key:='m%d_%s'%[v,tall]
		var seed_value:int=v+(10 if tall else 0)
		if not meshes.has(near_key):meshes[near_key]=Blades.mesh(node.get_meta('leaf_sockets'),kind[0],metre,seed_value)
		if not meshes.has(mid_key):meshes[mid_key]=_mid_crown(node.get_meta('leaf_sockets'),0,metre,seed_value)
		if not skins.has(near_key):skins[near_key]=Blades.skin(world,kind[0],REAL_NEAR,kind[1])
		if not skins.has(mid_key):skins[mid_key]=_mid_skin(world,CURVED_MID,kind[1],metre)
		var tight:Dictionary={}
		for pose:Transform3D in poses:
			var cell:=Vector2i(floori(pose.origin.x/REAL_TILE),floori(pose.origin.z/REAL_TILE))
			if not tight.has(cell):tight[cell]=[]
			tight[cell].append(pose)
		for cell:Vector2i in tight:
			_hang(world,meshes[near_key],skins[near_key],tight[cell],node.position,'%s_r%d_%d_leaves_0'%[node.name,cell.x,cell.y],REAL_NEAR,EYE,false,false,Blades.WIND_PADDING)
		_hang(world,meshes[mid_key],skins[mid_key],poses,node.position,'%s_leaves_0'%node.name,CURVED_MID,EYE,false,true,1.5)
		for level in range(1,7):
			if level==1:
				var k1:='t%d_%s'%[v,tall]
				if not meshes.has(k1):meshes[k1]=_mid_crown(node.get_meta('leaf_sockets'),1,metre,seed_value)
				if not skins.has(k1):skins[k1]=_mid_skin(world,LEVELS[1],kind[1],metre)
				_hang(world,meshes[k1],skins[k1],poses,node.position,'%s_leaves_1'%node.name,LEVELS[1],EYE,false,true,1.5)
				continue
			# 4: mirror proxy; 5: original near shade; 6: far shade only.
			var form: int = [0, 1, 2, 3, 2, 2, 3][level]
			var reach: Vector4 = LEVELS[level] if level < 4 else [Vector4(-1, 1, LEVELS[2].x, LEVELS[2].y), Vector4(-1, 1, 54, 3), Vector4(54, 3, 72, 3)][level-4]
			# Far visible layers and mirror proxy only. Preserve the existing
			# near shade and far shadow casters along with near/mid foliage.
			var volume:bool=level in [2,3,4]
			var key := '%d_%s_%d_%s' % [v, tall, form, volume]
			if not meshes.has(key):
				meshes[key]=_far_crown(node.get_meta('leaf_sockets'),kind[0],form,metre,seed_value) if volume else _crown(node.get_meta('leaf_sockets'),kind[0],form,metre,seed_value)
			var dress := '%d_%s_%d' % [v, tall, level]
			if not skins.has(dress):
				skins[dress]=_far_skin(world,kind[0],reach,kind[1],level==4) if volume else _skin(world,kind[0],form>=2,1.0,reach,kind[1],level==4)
			_hang(world, meshes[key], skins[dress], poses, node.position, '%s_leaves_%d' % [node.name, level], reach, EYE if level < 2 or level >= 5 else BOTH, level >= 5,true,Blades.WIND_PADDING if volume else 0.)


## Babaçu: stiff plumes six metres long, two rows of leaflets off one stalk that
## stand in a trough near the crown and droop toward the end.
static func _frond_mesh(level: int) -> ArrayMesh:
	var page := _page('frond', false)
	var cells: Array = page.cells.values()
	var steps: int = [11, 6, 3][level]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var spine := func(t: float) -> Vector3: return Vector3(.10 * sin(PI * t), -FROND_LONG * t, 1.15 * t * t - .55 * sin(PI * t) * (1.0 - t))
	for side: float in [-1.0, 1.0]:
		var cell: Array = cells[1 if side > 0.0 else 2]
		var rows := []
		for i in steps + 1:
			var t := float(i) / steps
			var p: Vector3 = spine.call(t)
			# Held up beside the stalk at first, hanging by the end.
			var rise := lerpf(-.55, .50, smoothstep(.05, .9, t))
			var row := []
			for j in 3:
				var run: float = [0.0, .45, 1.0][j]
				var bend := rise + run * .55
				row.append([p + (Vector3(side * cos(bend), 0, sin(bend)) + Vector3(0, -.12, 0)) * 1.05 * run, Vector2(cell[0] + cell[2] * (.004 + .992 * run), cell[1] + cell[3] * (1.0 - t)), Vector3(side * sin(bend) * .8, -.1, -cos(bend)).normalized(), Color(.55 + .45 * t, .2 + .8 * maxf(t, run * .5), .5 + .2 * side, 1)])
			rows.append(row)
		for i in steps:
			for j in 2:
				for k: Array in [[i, j], [i, j + 1], [i + 1, j + 1], [i, j], [i + 1, j + 1], [i + 1, j]]:
					var q: Array = rows[k[0]][k[1]]
					st.set_normal(q[2])
					st.set_uv(q[1])
					st.set_color(q[3])
					st.add_vertex(q[0])
	st.index()
	st.generate_tangents()
	return st.commit()


static func _stalk_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var path := PackedVector3Array()
	var wide := []
	for i in 9:
		var t := i / 8.0
		path.append(Vector3(.10 * sin(PI * t), -FROND_LONG * t, 1.15 * t * t - .55 * sin(PI * t) * (1.0 - t)))
		wide.append(.046 * pow(1.0 - t, .8) + .005)
	Trees._tube(st, path, wide, 5, 17)
	st.index()
	st.generate_tangents()
	return st.commit()


static func palms(world) -> void:
	var wood: Node = null
	for node in world.get_children():
		if node.has_meta('frond_sockets'): wood = node
	if wood == null: return
	var bins := {}
	for pose: Transform3D in wood.get_meta('frond_sockets'):
		var tile := Vector2i(floori(pose.origin.x / 20.0), floori(pose.origin.z / 20.0))
		if not bins.has(tile): bins[tile] = []
		var pivot := Vector3((tile.x + .5) * 20.0, 0, (tile.y + .5) * 20.0)
		bins[tile].append(Transform3D(pose.basis, pose.origin - pivot))
	var reaches: Array[Vector4] = [Vector4(-1, 1, 24, 2), Vector4(24, 2, 60, 3), Vector4(60, 3, -1, 1), Vector4(-1, 1, 60, 3), Vector4(-1, 1, 72, 3)]
	var forms := [_frond_mesh(0), _frond_mesh(1), _frond_mesh(2)]
	var skins := []
	for level in 5: skins.append(_skin(world, 'frond', false, 1.0, reaches[level], ['f2ffe0', 'e8e2a0'], level == 3, 0.0))
	for skin: ShaderMaterial in skins: skin.set_shader_parameter('gain', .52)
	var stalk := _stalk_mesh()
	var green: Material = world.paint('8c8f52', .8)
	for tile: Vector2i in bins:
		var pivot := Vector3((tile.x + .5) * 20.0, 0, (tile.y + .5) * 20.0)
		for level in 5: _hang(world, forms[[0, 1, 2, 2, 1][level]], skins[level], bins[tile], pivot, 'CasimbuFrond_%d_%d_%d' % [tile.x, tile.y, level], reaches[level], EYE if level < 2 or level == 4 else BOTH, level == 4)
		_hang(world, stalk, green, bins[tile], pivot, 'CasimbuFrondStalk_%d_%d' % [tile.x, tile.y], Vector4(-1, 1, 60, 3), BOTH)


## The Brazil nut's great umbrella, forty metres up: whole branch ends at a time.
static func castanheira(world) -> void:
	for node in world.get_children():
		if not node.has_meta('original_crown_poses'): continue
		var sockets := []
		var rng := RandomNumberGenerator.new()
		rng.seed = 90071
		for s: Dictionary in node.get_meta('leaf_sockets'):
			for k in 16:
				var off := Vector3(rng.randfn(0, 2.3), rng.randfn(.3, 1.0), rng.randfn(0, 2.3))
				sockets.append({'position': s.position + off, 'direction': (s.direction + off * .35 + Vector3.UP * .3).normalized()})
		var reach := Vector4(-1, 1, -1, 1)
		_hang(world, _crown(sockets, 'broad', 2, 1.5, 77), _skin(world, 'broad', true, 48.0, reach, ['e6f2d0', 'f0ecc0'], false, .02), [Transform3D.IDENTITY], node.position, 'CasimbuCastanheiraLeaves', reach, BOTH)


## The wood's edge comes down to the ground: saplings and shrubs under the first
## rows of trees, so no one looks through bare trunks to a bare hill.
static func thicket(world) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 440117
	var bins := {}
	for i in 11500:
		# The last of them close the bend above the falls, where one looks
		# straight up the river into the bank.
		var bend := i >= 9000
		var x := rng.randf_range(-118.0, 118.0) if not bend else rng.randf_range(-75.0, 30.0)
		var z := rng.randf_range(-118.0, 118.0) if not bend else rng.randf_range(-118.0, -44.0)
		var d: float = world.shore(x, z)
		var beach: float = world._beach(x, z)
		if d < (5.0 if not bend else 1.0) + beach * 10.5 or d > (34.0 if not bend else 20.0) + beach * 10.0: continue
		# The bank the angler walks stays open.
		if Vector2(x - world.SHELF.x, z - world.SHELF.z).length() < 17.0: continue
		# In clumps, thinning as the shade deepens.
		var clump := sin(x * .31 + sin(z * .17) * 2.0) * sin(z * .27 + sin(x * .13) * 2.0)
		if not bend and clump < rng.randf_range(-1.2, .25) + d * .008: continue
		var high := (rng.randf_range(1.3, 3.2) + (d * .09 if bend else 0.0)) * (1.0 + .5 * maxf(0.0, clump))
		var tile := Vector3i(floori(x / 24.0), rng.randi() % 3, floori(z / 24.0))
		if not bins.has(tile): bins[tile] = []
		var pivot := Vector3((tile.x + .5) * 24.0, 0, (tile.z + .5) * 24.0)
		bins[tile].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(rng.randf_range(.85, 1.25), 1, rng.randf_range(.85, 1.25)) * high), Vector3(x, world.height(x, z) - .08, z) - pivot))
	var meshes := []
	for v in 3:
		var sockets := []
		for n in 26:
			var a := n * 2.399963 + v
			var up := (n + .5) / 26.0
			var out := .42 * sqrt(sin(PI * clampf(up * .78 + .18, 0.0, 1.0))) * rng.randf_range(.6, 1.1)
			var at := Vector3(cos(a) * out, .10 + up * .86, sin(a) * out)
			sockets.append({'position': at, 'direction': (Vector3(cos(a), .55 + up * .8, sin(a))).normalized()})
		var plant: String = ['broad', 'pinnate', 'broad'][v]
		meshes.append([_crown(sockets, plant, 1, .34, 300 + v), _crown(sockets, plant, 2, .34, 300 + v), plant])
	var near := Vector4(-1, 1, 30, 3)
	var away := Vector4(30, 3, -1, 1)
	var skins := []
	for v in 3:
		var tints: Array = KINDS[v][1]
		skins.append([_skin(world, meshes[v][2], false, 1.0, near, tints, false, .03), _skin(world, meshes[v][2], true, 1.0, away, tints, false, .03)])
	for tile: Vector3i in bins:
		var pivot := Vector3((tile.x + .5) * 24.0, 0, (tile.z + .5) * 24.0)
		for level in 2: _hang(world, meshes[tile.y][level], skins[tile.y][level], bins[tile], pivot, 'CasimbuThicket_%d_%d_%d_%d' % [tile.x, tile.z, tile.y, level], [near, away][level], BOTH if level else EYE)


## What stands on the wood's floor on the angler's own bank: ferns, seedlings,
## fallen branches, thickest where the big trees leave a little light.
static func floor_cover(world) -> void:
	var cover := load('res://maps/photoreal/ScanCover.gd')
	if not cover.ready(): return
	var rng := RandomNumberGenerator.new()
	rng.seed = 440213
	var by := {'fern': [], 'shrub': [], 'herb': [], 'branch': []}
	for i in 5200:
		var x := rng.randf_range(-70.0, 70.0)
		var z := rng.randf_range(-70.0, 70.0)
		var d: float = world.shore(x, z)
		if d < 4.2 + world._beach(x, z) * 11.0 or d > 40.0: continue
		if Vector2(x - world.SHELF.x, z - world.SHELF.z).length() < 6.5: continue
		var pick := rng.randf()
		var id := 'fern' if pick < .34 else ('shrub' if pick < .62 else ('herb' if pick < .84 else 'branch'))
		for k in (1 if id == 'branch' else rng.randi_range(2, 6)):
			var at := Vector2(x + rng.randfn(0, .8), z + rng.randfn(0, .8))
			var size := rng.randf_range(.55, 1.5) * float({'fern': 1.2, 'shrub': 1.0, 'herb': 1.1, 'branch': 1.0}[id])
			by[id].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * size), Vector3(at.x, world.drawn_height(at.x, at.y) - .04, at.y)))
	var budget := preload('res://maps/photoreal/CasimbuFloorBudget.gd')
	budget.spread(world, 'fern', by.fern, 13.0, 70.0)
	budget.spread(world, 'shrub', by.shrub, 14.0, 90.0, true)
	budget.spread(world, 'herb', by.herb, 11.0, 46.0)
	cover.spread(world, 'branch', by.branch, 12.0, 40.0)
