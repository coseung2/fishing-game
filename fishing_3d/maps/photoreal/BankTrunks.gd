extends RefCounted
## Solid buttresses for existing, collidable trees around the Sanbit trail.
## Local Y zero is ground level, not the buried origin of the crown atlas.
const SIDES := 16
const LEVELS := [-.52, -.06, .09, .26, .56, 1.3, 2.35, 3.25, 5.5, 7.8, 10.0]
const RADII := [.27, .22, .198, .17, .151, .132, .113, .094, .067, .038, .006]

static func _point(level: int, side: int, variant: int) -> Vector3:
	var y: float = LEVELS[level]
	var a := TAU * float(side % SIDES) / SIDES
	var flare := pow(maxf(0.0, cos(a * 5.0 + variant + y*.65)), 3.0)
	var r: float = RADII[level] * (1.0 + .055*sin(3*a + variant) + .04*cos(7*a))
	r += flare * .17 * (1.0-smoothstep(-.16,.55,y))
	var bend := Vector3(.026*sin(y*1.7+variant), 0, .022*sin(y*1.2))
	return Vector3(cos(a)*r, y, sin(a)*r) + bend

static func _mesh(variant: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in LEVELS.size()-1:
		for side in SIDES:
			for corner: int in [0,1,2,1,3,2]:
				var j := side + (corner & 1)
				var i := row + (corner >> 1)
				var up := _point(mini(i+1,LEVELS.size()-1),j,variant)-_point(maxi(i-1,0),j,variant)
				var around := _point(i,j+1,variant)-_point(i,j+SIDES-1,variant)
				st.set_normal(up.cross(around).normalized())
				st.set_uv(Vector2(float(j)/SIDES, -float(LEVELS[i])*.64))
				st.set_color(Color('685645').lerp(Color.WHITE, smoothstep(-.08,.6,LEVELS[i])))
				st.add_vertex(_point(i,j,variant))
	st.index()
	st.generate_tangents()
	return st.commit()


# Closed tapered shoots. No camera-facing vertices or alpha textures.
static func _shoot(st: SurfaceTool, a: Vector3, b: Vector3, radius: float, tint: Color) -> void:
	var axis := (b-a).normalized()
	var x := axis.cross(Vector3.UP if absf(axis.y)<.95 else Vector3.RIGHT).normalized()
	var z := axis.cross(x)
	var mid := a.lerp(b,.38)
	var u := [x,z,-x,-z]
	for j in 4:
		var left: Vector3 = u[j]
		var right: Vector3 = u[(j+1)%4]
		var points := [a,mid+left*radius,mid+right*radius,b]
		var normals := [-axis,left,right,axis]
		for k in [0,1,2,2,1,3]:
			var pos: Vector3 = points[k]
			st.set_normal(normals[k])
			st.set_color(tint)
			st.add_vertex(pos)

static func _branches(kind: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 413 + kind
	var green: Color = [Color('425631'),Color('748344'),Color('344e32'),Color('657937')][kind]
	for i in 46:
		var t := i/46.0
		var angle := i*2.39996 + rng.randf_range(-.3,.3)
		var d := Vector3(cos(angle),0,sin(angle))
		var side := d.cross(Vector3.UP)
		var height := 2.9+t*6.95
		var root := Vector3(.026*sin(height*1.7+kind),height,.022*sin(height*1.2))
		var span := (2.06 if kind%2==0 else 2.5)*pow(1.0-t,.55)*rng.randf_range(.45,1.09)
		var end := root + d*span + Vector3.UP*(.18+t*.48+rng.randf_range(-.58,.42))
		var joint := root.lerp(end,.52) + side*rng.randf_range(-.12,.12) - Vector3.UP*span*.085
		_shoot(st,root-d*.08,joint.lerp(end,.09),.043*(1.0-.6*t),Color('554433'))
		_shoot(st,joint.lerp(root,.09),end,.026*(1.0-.55*t),Color('52452d'))
		for j in 10:
			var f := .18+j*.085
			var base := root.lerp(joint,f/.52) if f<.52 else joint.lerp(end,(f-.52)/.48)
			var twig := base + (d*.28 + side*(1 if j%2==0 else -1)*(.92-f*.68))*span*.54 + Vector3.UP*rng.randf_range(.08,.46)
			_shoot(st,base,twig,.018,Color('52452d'))
			var colour := green.darkened(rng.randf_range(.0,.31)).lightened(.055*t)
			for n in 7:
				var start := base.lerp(twig,.18+.13*n)
				var delta := d*.16+side*rng.randf_range(-.24,.24)+Vector3.UP*rng.randf_range(-.09,.26)
				var shade := colour.darkened(rng.randf_range(.0,.28))
				if kind%2 == 0:
					# Fork each terminal spray along the twig instead of a single thick spike.
					var fork := start + delta*.37
					_shoot(st,start,start+delta,.017,shade)
					_shoot(st,fork,fork+delta*.62+side*(.073 if n%2==0 else -.073)+Vector3.UP*.046,.011,shade.lightened(.035))
				else:
					_shoot(st,start,start+delta,rng.randf_range(.024,.043),shade)
	st.index()
	return st.commit()

static func plant(world, groups: Array) -> void:
	for kind in groups.size():
		var mat := preload('res://maps/Fidelity.gd').scan_material('knotted_pine_bark' if kind%2==0 else 'jolcham_oak_bark_01')
		if mat == null: continue
		var poses := []
		var remaining := []
		for pose: Transform3D in groups[kind]:
			var pos := pose.origin + Vector3.UP*.35
			if world.shore(pos.x,pos.z)>15.0:
				remaining.append(pose)
				continue
			poses.append(Transform3D(pose.basis.scaled(Vector3.ONE*.1),pos))
		if poses.is_empty(): continue
		groups[kind] = remaining
		mat.uv1_triplanar=false
		mat.uv1_world_triplanar=false
		mat.uv1_scale=Vector3.ONE
		mat.vertex_color_use_as_albedo=true
		mat.vertex_color_is_srgb=true
		world.batch(_mesh(kind),poses,mat).name='BankTrunks'+str(kind)
		var leaves := _foliage(world,10.0,Color.WHITE,'oak_leaf_color.webp' if kind%2==1 else 'pine_leaf_color.webp')
		var canopy := _branches(kind)
		var tiles := {}
		# Dense shoreline boughs cost up to 56k triangles each. Keep their
		# culling bounds local for both the eye and shadow cascades.
		for pose: Transform3D in poses:
			var tile := Vector2i(floori(pose.origin.x/6.0),floori(pose.origin.z/6.0))
			if not tiles.has(tile): tiles[tile] = []
			tiles[tile].append(pose)
		for tile in tiles:
			var crown: MultiMeshInstance3D = world.batch(canopy,tiles[tile],leaves)
			crown.name='SolidBoughs_%d_%d_%d' % [kind,tile.x,tile.y]

# Shared inland/ridge clusters. Each spray has a closed volume; it never turns to face the camera.
static var _distant := {}
static func _ridge_tree(kind: int) -> ArrayMesh:
	if _distant.has(kind): return _distant[kind]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5137 + kind
	var species := kind % 4
	var broad := species % 2 == 1
	var tone: Color = [Color('475936'),Color('68793c'),Color('374c34'),Color('546737')][kind % 4]
	_shoot(st,Vector3.DOWN*.05,Vector3.UP*.94,.019,Color('584736'))
	for i in 50:
		var t := i / 50.0
		var a := i*2.39996 + rng.randf_range(-.35,.35)
		var d := Vector3(cos(a),0,sin(a))
		var skirt: float = [.38,.31,.19,.41][species]
		var y := skirt + (.86-skirt)*t + rng.randf_range(-.022,.022)
		var spread: float = [.23,.29,.19,.215][species]
		var profile := sin(.43 + 2.25*t) if broad else pow(1.0-t, .56 if species==0 else .93)
		var reach := spread*profile*rng.randf_range(.64,1.08)
		var root := Vector3.UP*y
		var rise := rng.randf_range(.06,.17) if broad else rng.randf_range(-.035,.09)
		var tip := root + d*reach + Vector3.UP*rise
		_shoot(st,root,tip,.009,Color('473c2c'))
		var shade := tone.darkened(rng.randf_range(.0,.32)).lightened(.04*t)
		for j in 4:
			var base := root.lerp(tip,.12+j*.24)
			var leafway := d.rotated(Vector3.UP,rng.randf_range(-1.6,1.6))
			var shoot := leafway*.013
			_shoot(st,base-Vector3.UP*.018,base+shoot+Vector3.UP*rng.randf_range(.016,.042),rng.randf_range(.009,.018),shade.lightened(rng.randf_range(0.0,.05)))
	st.index()
	var mesh := st.commit()
	_distant[kind] = mesh
	return mesh

static func ridge(world, poses: Array, tint: Vector3, kinds: Array) -> void:
	if poses.is_empty() or kinds.is_empty(): return
	var tone := Color(tint.x,tint.y,tint.z).lerp(Color.WHITE,.35 if tint.x > tint.y*1.3 else .65)
	var mats := []
	for k in 4: mats.append(_foliage(world,1.0,tone,'oak_leaf_color.webp' if k%2==1 else 'pine_leaf_color.webp'))
	var batches := {}
	# Keep the original 48 m silhouette selection independent of culling.
	var span := 16.0 if world.look.get('place','') == 'sanbit_reservoir' else 48.0
	for i in poses.size():
		var tr: Transform3D = poses[i]
		var cell := Vector2i(floori(tr.origin.x/48.0),floori(tr.origin.z/48.0))
		# Choose a stable silhouette per cell without multiplying draw calls.
		var variant := posmod(cell.x*7 + cell.y*11, 3)
		var key := Vector3i(floori(tr.origin.x/span), int(kinds[i%kinds.size()])%4 + variant*4, floori(tr.origin.z/span))
		if not batches.has(key): batches[key] = []
		var width := .84+.30*absf(sin(tr.origin.x*13.7+tr.origin.z*5.9))
		batches[key].append(tr.scaled_local(Vector3(width,1.0,width)))
	for key in batches:
		var node: MultiMeshInstance3D = world.batch(_ridge_tree(key.y),batches[key],mats[key.y%4])
		node.set_meta('solid_crown_count',batches[key].size())

static func _foliage(world, height: float, tone: Color, scan := 'pine_leaf_color.webp') -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload('res://maps/photoreal/SolidCrown.gdshader')
	mat.set_shader_parameter('tone',Vector3(tone.r,tone.g,tone.b))
	mat.set_shader_parameter('tree_height',height)
	mat.set_shader_parameter('leaf_scan',load('res://assets/photoreal/nature/'+scan))
	return world.windy(mat)

# Keep the original -Y palm axis and all authored crown transforms.
static func palm(world, poses: Array, width: float, length_m: float, pairs: int, base: Color, tip: Color) -> void:
	if poses.is_empty(): return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prev := Vector3.ZERO
	for i in range(1,pairs+1):
		var t := float(i)/pairs
		var root := Vector3(0,-length_m*t,length_m*.16*t*t)
		_shoot(st,prev,root,.028-.018*t,base)
		prev = root
		var reach := width*.49*sin(t*PI)
		for sign_x in [-1,1]:
			var end := root+Vector3(sign_x*reach,-.18,reach*(.23+.08*sin(i*3.7)))
			_shoot(st,root,end,.036,base.lerp(tip,t*.7))
	st.index()
	var mat := _foliage(world,-length_m,Color.WHITE,'oak_leaf_color.webp')
	var node: MultiMeshInstance3D = world.batch(st.commit(),poses,mat)
	node.set_meta('solid_fronds', poses.size())
