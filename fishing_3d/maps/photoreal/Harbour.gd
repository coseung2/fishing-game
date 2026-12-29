extends RefCounted
## What a small Korean fishing harbour is built of: armour units, cast
## breakwaters with their joints and stains, kerbs and tyre fenders, a light,
## working boats, the auction hall and the houses behind. Each thing is one mesh
## per finish, at the sizes such things have.

const Timber := preload('res://maps/photoreal/Timber.gd')
const Mesher := preload('res://assets/AquariumMeshes.gd')
const RockKit := preload('res://maps/RockKit.gd')
const CastWear:=preload('res://maps/photoreal/harbour/HarbourConcreteWear.gd')
const Facade:=preload('res://maps/photoreal/harbour/HarbourFacade.gd')
const Tetra:=preload('res://maps/photoreal/harbour/HarbourTetra.gd')
const DockGear:=preload('res://maps/photoreal/harbour/HarbourDockGear.gd')
const FishingHull:=preload('res://maps/photoreal/harbour/HarbourFishingHull.gd')


## Cast concrete that stands in the sea: weathered grey above, dark with weed at
## the waterline and under it (Basalt.gdshader).
static func sea_concrete(tint: Color, scale := .42) -> ShaderMaterial:
	var m := RockKit.stone_material(tint, .42, .35, .12, 'concrete_wall_007', scale)
	m.set_shader_parameter('mirror_level', 0.0)
	m.set_shader_parameter('barnacles', 0.0)
	m.set_shader_parameter('stain', 1.0)
	m.set_shader_parameter('drums', 0.0)
	return m


## Only the cast wall/kerb/deck gets this private variation; armour
## units are left for the next separate tetrapod quality pass.
static func cast_concrete(tint:Color,scale:=.42)->ShaderMaterial:
	var m:=ShaderMaterial.new()
	m.shader=preload('res://maps/photoreal/harbour/HarbourCastConcrete.gdshader')
	var params:={'base_color':tint,'wet_line':.48,'vesicles':.35,'lichen':.12,'detail_scale':scale,'mirror_level':0.,'barnacles':.55,'drums':0.,'stain':1.,'rust':.22}
	var scan:=preload('res://maps/Fidelity.gd').scan('concrete_wall_007')
	if not scan.is_empty():
		params.merge({'detail_albedo':scan.albedo,'detail_normal':scan.normal,'detail_arm':scan.arm,'detail_mix':.85})
	for key in params:m.set_shader_parameter(key,params[key])
	return m

## A rendered or painted wall in the sea wind: its colour, with rain runs and
## rust down it (the same shader as the concrete's).
static func wall(tint: Color, dirt := .62) -> ShaderMaterial:
	var m := RockKit.stone_material(tint, -60.0, .0, .0, 'concrete_wall_007', .5)
	m.set_shader_parameter('mirror_level', 0.0)
	m.set_shader_parameter('barnacles', 0.0)
	m.set_shader_parameter('stain', dirt)
	return m


## Painted render on a house wall (HarbourPlaster.gdshader).
static func plaster(tint: Color, worn := 1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload('res://maps/photoreal/harbour/HarbourPlaster.gdshader')
	m.set_shader_parameter('paint', tint)
	m.set_shader_parameter('worn', worn)
	var s: Dictionary = preload('res://maps/Fidelity.gd').scan('concrete_wall_007')
	if not s.is_empty():
		m.set_shader_parameter('grain_scan', s.albedo)
		m.set_shader_parameter('grain_normal', s.normal)
	return m


## The main breakwater rail retains intact yellow coating between genuine
## welded posts and wet feet. The original rusty metal scan is still used
## for exposed oxide, roughness and normals, without tinting all pigment.
static func rail_wear(world,deck_y:float,first_post_z:float)->Material:
	var scan:=preload('res://maps/Fidelity.gd').scan('rusty_metal_02')
	if scan.is_empty():return world.paint('e3c329',.5,.2)
	var m:=ShaderMaterial.new()
	m.shader=preload('res://maps/photoreal/harbour/HarbourRailWear.gdshader')
	m.set_shader_parameter('rust_scan',scan.albedo)
	m.set_shader_parameter('normal_scan',scan.normal)
	m.set_shader_parameter('arm_scan',scan.arm)
	m.set_shader_parameter('pigment',Color('e3c329'))
	m.set_shader_parameter('deck_y',deck_y)
	m.set_shader_parameter('first_post_z',first_post_z)
	return m

## A concrete utility pole with its crossarms, insulators, a transformer on
## some, and the wires to the next one (`to`, or Vector3.INF for none).
static func pole(world: Node3D, tool: SurfaceTool, wires: SurfaceTool, at: Vector3, yaw: float, tall: float, to: Vector3, seed_value: int) -> void:
	var turn := Basis(Vector3.UP, yaw)
	Timber.pole(tool, PackedVector3Array([at - Vector3.UP * .4, at + Vector3.UP * tall]), .17, .105, seed_value, 14, .0)
	for y: float in [tall - .35, tall - 1.15]:
		Timber.piece(tool, Transform3D(turn, at + Vector3.UP * y), Vector3(1.7, .09, .09), .012)
		for x: float in [-.75, -.28, .75]: Timber.pole(tool, PackedVector3Array([at + turn * Vector3(x, 0, 0) + Vector3.UP * (y + .03), at + turn * Vector3(x, 0, 0) + Vector3.UP * (y + .22)]), .045, .028, 2, 8, .0)
	if seed_value % 3 == 0: Timber.pole(tool, PackedVector3Array([at + turn * Vector3(.34, 0, .14) + Vector3.UP * (tall - 2.7), at + turn * Vector3(.34, 0, .14) + Vector3.UP * (tall - 1.75)]), .24, .24, 4, 14, .0)
	if not to.is_finite(): return
	for y: float in [tall - .13, tall - .93]:
		for x: float in [-.75, -.28, .75]:
			var from := at + turn * Vector3(x, 0, 0) + Vector3.UP * y
			var end := to + turn * Vector3(x, 0, 0) + Vector3.UP * y
			rope(wires, from, end, .35, .009)


## A line hanging between two points, `slack` metres low at its middle.
static func rope(tool: SurfaceTool, from: Vector3, to: Vector3, slack: float, thick: float) -> void:
	var path := PackedVector3Array()
	for k in 13:
		var t := k / 12.0
		path.append(from.lerp(to, t) - Vector3.UP * slack * 4.0 * t * (1.0 - t))
	Timber.pole(tool, path, thick, thick, 3, 5, .0)


## What stands about on a working quay: stacked fish boxes, folded nets with
## their floats, coils of rope, a hand cart of ice boxes. In heaps, not in rows.
static func quay_things(world, at: Vector3, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var by := {}
	var ice_poses:Array=[]
	var crates:Array=[]
	var colours := ['3d78a8', 'b9bcb8', 'c9a637', '2f7f6a']
	for heap in rng.randi_range(2, 4):
		var spot := at + Vector3(rng.randf_range(-1.7, 1.7), 0, rng.randf_range(-.8, .8))
		var colour: String = colours[rng.randi() % 4]
		if not by.has(colour): by[colour] = []
		var turn := rng.randf_range(-.3, .3)
		var count:=rng.randi_range(2,7)
		for k in count:
			var lie := Transform3D(Basis(Vector3.UP, turn + rng.randfn(0.0, .05)), spot + Vector3(rng.randfn(0.0, .015), .02 + k * .175, rng.randfn(0.0, .015)))
			by[colour].append(lie)
			crates.append({'colour':colour,'pose':lie,'heap':heap,'level':k})
			if k==count-1 and posmod(seed_value+heap,3)==0:
				ice_poses.append([lie,seed_value*13+heap])
	var bake=preload('res://maps/photoreal/harbour/HarbourBake.gd')
	for colour: String in by:
		var poses:Array=by[colour]
		var form:=func()->SurfaceTool:
			var t:=Mesher.surface()
			for lie:Transform3D in poses: DockGear.crate(t,lie)
			return t
		var box_mesh:=bake.surface(world,'harbour_quay_crates',[poses],form)
		bake.install(world,box_mesh,DockGear.finish(Color(colour),.63),Transform3D.IDENTITY,80.).name='DockFishBoxes_%d_%s'%[seed_value,colour]
	if not ice_poses.is_empty():
		var form:=func()->SurfaceTool:
			var t:=Mesher.surface()
			for item:Array in ice_poses:DockGear.ice(t,item[0],item[1])
			return t
		var ice_mesh:=bake.surface(world,'harbour_quay_ice',[ice_poses],form)
		bake.install(world,ice_mesh,DockGear.finish(Color('c5d5d6'),.44),Transform3D.IDENTITY,60.).name='DockIce_%d'%seed_value
	var net_size:=Vector3(rng.randf_range(1.3,2.1),rng.randf_range(.35,.5),rng.randf_range(.9,1.3))
	var noise:=DockGear.net_noise(seed_value+3)
	var net:=MeshInstance3D.new()
	net.mesh=DockGear.net_body(net_size,noise,world)
	net.material_override=DockGear.net_material(Color('597765' if seed_value%2 else '657e91'))
	net.position=at+Vector3(rng.randf_range(1.6,2.6),.0,rng.randf_range(-.4,.6))
	net.visibility_range_end=90.
	net.name='DockNetHeap_%d'%seed_value
	world.add_child(net)
	DockGear.add_twine(net,net_size,noise,Color('597765' if seed_value%2 else '657e91'),20,20,world)
	var floats:=Mesher.surface()
	var ties:=Mesher.surface()
	var float_contacts:Array=[]
	var float_seats:=DockGear.float_samples(net_size,noise)
	for k in 14:
		var way:=Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(.2,.75)
		var old_turn:=Vector2(rng.randf()-.5,rng.randf()-.5)
		if old_turn.length_squared()<.001:old_turn=Vector2.RIGHT
		var contact:=DockGear.seat_from_samples(float_seats,Vector2(way.x,way.y*.6))
		var tangent:=old_turn.normalized()
		var sample:=DockGear.seat_from_samples(float_seats,Vector2(contact.x,contact.z)+tangent*.08)
		var direction:=(sample-contact).normalized()
		if direction.length_squared()<.01:direction=Vector3(tangent.x,0,tangent.y)
		var a:=contact-direction*.076+Vector3.UP*.043
		var b:=contact+direction*.076+Vector3.UP*.043
		Timber.pole(floats,PackedVector3Array([net.position+a,net.position+b]),.055,.05,k,8,.0)
		Timber.pole(ties,PackedVector3Array([net.position+a,net.position+contact+Vector3.UP*.004,net.position+b]),.004,.004,k+17,5,.0)
		float_contacts.append({'point':net.position+contact,'a':net.position+a,'b':net.position+b})
	Timber.put(world,floats,DockGear.finish(Color('bd8743'),.68),Transform3D.IDENTITY,60.).name='DockNetFloats_%d'%seed_value
	Timber.put(world,ties,DockGear.finish(Color('95845d'),.89,1.),Transform3D.IDENTITY,60.).name='DockFloatTies_%d'%seed_value
	var coil := Mesher.surface()
	var middle := at + Vector3(-2.2, .03, rng.randf_range(-.3, .5))
	var ring:=DockGear.slack_rope(middle-Vector3.UP*.03,.48,4.2,seed_value,.023)
	DockGear.rope_mesh(coil,ring,.023,8)
	Timber.put(world,coil,DockGear.finish(Color('8d8258'),.9,1.),Transform3D.IDENTITY,60.).name='DockRope_%d'%seed_value
	net.set_meta('source_crates',crates)
	net.set_meta('source_net_size',net_size)
	net.set_meta('source_rng_final',rng.state)
	net.set_meta('float_contacts',float_contacts)
	net.set_meta('source_coil',middle)

static func dock_cart(world,at:Vector3)->Node3D:
	return DockGear.cart(world,at)


## A net let down in a heap: a low mound of loose folds, thin at its hem.
static func _heap(size: Vector3, seed_value: int) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 1.1
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ROUND := 64
	const RINGS := 16
	var at := func(i: int, j: int) -> Vector3:
		var a := TAU * (i % ROUND) / ROUND
		var u := float(j) / RINGS
		var way := Vector2.from_angle(a)
		var hem := 1.0 + .22 * noise.get_noise_2dv(way * 1.6)
		var mound := pow(1.0 - u * u, .8) * (1.0 + .55 * noise.get_noise_2dv(way * u * 1.5 + Vector2(9, 3)))
		# Folds run down from the crown and turn as they go.
		var fold := .10 * sin(a * 11.0 + 5.0 * noise.get_noise_2dv(way * u * 2.2) + u * 3.0) + .05 * sin(a * 23.0 - u * 6.0)
		return Vector3(way.x * u * hem * size.x * .5, maxf(0.0, mound + fold * u * (1.25 - u) * 2.0) * size.y, way.y * u * hem * size.z * .5)
	for j in RINGS:
		for i in ROUND:
			for q: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]: tool.add_vertex(at.call(i + q.x, j + q.y))
	tool.generate_normals()
	tool.index()
	return tool.commit()


static func _net(tint: Color) -> StandardMaterial3D:
	var net := StandardMaterial3D.new()
	net.albedo_texture = load('res://assets/photoreal/forest_leaves_03_diff.webp')
	net.albedo_color = Color(tint.r * 5.0, tint.g * 5.0, tint.b * 5.0)
	net.normal_enabled = true
	net.normal_texture = load('res://assets/photoreal/forest_leaves_03_nor.webp')
	net.uv1_triplanar = true
	net.uv1_scale = Vector3.ONE * 1.6
	net.roughness = .95
	net.metallic_specular = .1
	return net


## A four-legged armour unit two metres and more across: round tapered legs run
## together at the middle, their ends chamfered as the mould leaves them.
static func tetrapod(seed_value: int) -> ArrayMesh:
	return Tetra.mesh(seed_value)

static func tetrapod_concrete(tint:Color,seed_value:int)->ShaderMaterial:
	return Tetra.material(tint,seed_value)


## Poses for a slope of armour units: most standing on three legs as they are
## set, some thrown over by winters, each touching its neighbours.
## line: Callable(along) -> [middle, outward way] of the crest.
static func armour(from: float, to: float, line: Callable, rows: Array, size: float, seed_value: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var poses := []
	for row in rows.size():
		var at := from + size * .55 * (row % 2)
		while at < to:
			var crest: Array = line.call(at)
			var p: Vector3 = crest[0] + crest[1] * (float(rows[row][0]) + rng.randf_range(-.22, .22))
			p.y = float(rows[row][1]) + rng.randf_range(-.20, .20)
			var set_down := rng.randf()
			var b := Basis(Vector3.UP, rng.randf() * TAU)
			if set_down < .34: b = Basis(Vector3(rng.randf() - .5, 0, rng.randf() - .5).normalized(), PI + rng.randf_range(-.3, .3)) * b
			elif set_down < .58: b = Basis.from_euler(Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU)
			else: b = Basis(Vector3(rng.randf() - .5, 0, rng.randf() - .5).normalized(), rng.randf_range(0.0, .24)) * b
			poses.append(Transform3D(b.scaled(Vector3.ONE * size * rng.randf_range(.97, 1.03)), p))
			at += size * 1.46 * rng.randf_range(.92, 1.10)
	return poses


## A pier or breakwater cast in lengths along z: each length its own block, not
## quite in line with the next, with an open joint between and worn arrises.
## `across` and `height` are its section, `at` the middle of its foot at z 0.
static func cast(tool:SurfaceTool,at:Vector3,across:float,height:float,from:float,to:float,length:float,seed_value:int,bevel:=.035,chipped:=true,report:Dictionary={},level_top:float=INF) -> void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_value
	var z:=from
	var prev:=Transform3D.IDENTITY
	var have_prev:=false
	var rounded:=chipped and seed_value in [11,12,13,14,21,22,31]
	var levelled:=is_finite(level_top)
	var centre_y:=level_top-height*.5 if levelled else at.y+height*.5
	while z<to-.05:
		var long:=minf(length*rng.randf_range(.98,1.02),to-z)
		if to-z-long<length*.3:long=to-z
		var yaw:=rng.randfn(0.,.0016)
		var roll:=rng.randfn(0.,.0022)
		var lean:=Basis(Vector3.UP,clampf(yaw,-.0005,.0005) if rounded else yaw)*Basis(Vector3.BACK,0. if levelled else roll)
		# Retain the exact random draws; a walk deck has no slab-to-slab roll/height drift.
		var dx:=rng.randfn(0.,.008)
		var dy:=rng.randfn(0.,.006)
		var origin:=Vector3(at.x+dx,centre_y,at.z+z+long*.5) if levelled else at+Vector3(dx,height*.5+dy,z+long*.5)
		var pose:=Transform3D(lean,origin)
		var gap:=.015+.002*sin(z*1.7) if rounded else .022
		var size:=Vector3(across,height,long-gap)
		if tool==null: pass # Only the structural block report was requested.
		elif rounded:
			if have_prev:
				var fill:=CastWear.joint_fill(tool,Vector3(at.x,centre_y,at.z+z) if levelled else at+Vector3(0.,height*.5,z),across,height,prev,pose)
				if report.has('fillers'):report.fillers.append(fill)
			CastWear.chip_block(tool,pose,size,seed_value*100+roundi(z*10.),bevel)
		else:Timber.piece(tool,pose,size,bevel)
		if report.has('blocks'):report.blocks.append({'pose':pose,'size':size,'start':z,'nominal':long,'gap':gap,'seed':seed_value*100+roundi(z*10.)})
		prev=pose
		have_prev=true
		z+=long
	if report.has('blocks'):report['rng_state']=rng.state


## Kerb blocks along a quay's edge, yellow and black by turns: cast in one
## mould, the ends rolled over, the paint worn to concrete where ropes cross and
## boots land, one or two knocked askew. `way` runs along the edge.
static func kerbs(world: Node3D, from: Vector3, way: Vector3, run: float, seed_value: int, _yellow: Material, _black: Material) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var poses := [[],[]]
	var turn := Basis(Vector3.UP, atan2(way.x, way.z))
	var at := .7
	var n := 0
	while at < run:
		var askew := turn * Basis(Vector3.UP, rng.randfn(0.0, .022))
		poses[n % 2].append(Transform3D(askew, from + way * at + Vector3(0, -.004, 0)))
		n += 1
		at += 1.22 + rng.randf_range(.30, .46)
	for k in 2:
		var m := ShaderMaterial.new()
		m.shader = load('res://maps/photoreal/harbour/HarbourSkiff.gdshader')
		m.set_shader_parameter('paint', Color('7a5a20') if k == 0 else Color('1d1e1f'))
		m.set_shader_parameter('under', Color('86827a'))
		m.set_shader_parameter('gloss', .80)
		m.set_shader_parameter('bump', .007)
		m.set_shader_parameter('told', 1.0)
		m.set_shader_parameter('chip', 1.35)
		m.set_shader_parameter('dirt', 2.1)
		var stains: Dictionary = preload('res://maps/Fidelity.gd').scan('concrete_wall_006')
		if not stains.is_empty(): m.set_shader_parameter('stains', stains.albedo)
		var form:=func()->SurfaceTool:
			var t:=Mesher.surface()
			for pose:Transform3D in poses[k]:_kerb(t,pose,1.22,.29,.205)
			return t
		var bake=preload('res://maps/photoreal/harbour/HarbourBake.gd')
		var mesh:=bake.surface(world,'harbour_kerb',[poses[k]],form)
		bake.install(world,mesh,m,Transform3D.IDENTITY,140.0)


## One kerb block, its length along z, standing on y = 0. The vertex colour
## tells the paint how open the place is (r) and how worn its edge (g).
static func _kerb(tool: SurfaceTool, pose: Transform3D, long: float, wide: float, high: float) -> void:
	const ROLL := .035
	var side := [[-.5, 0.0, .15, .1], [-.5, .10, .6, .0], [-.47, .80, 1.0, .1], [-.44, .93, 1.0, .42], [-.38, 1.0, 1.0, .34], [-.30, 1.0, 1.0, .05], [0.0, 1.0, 1.0, .10], [.30, 1.0, 1.0, .05], [.38, 1.0, 1.0, .34], [.44, .93, 1.0, .42], [.47, .80, 1.0, .1], [.5, .10, .6, .0], [.5, 0.0, .15, .1]]
	var steps := PackedFloat32Array()
	for k in 7: steps.append(ROLL * (1.0 - cos(k / 6.0 * PI * .5)))
	for k in 5: steps.append(lerpf(ROLL, long - ROLL, (k + 1) / 6.0))
	for k in 7: steps.append(long - ROLL * (1.0 - cos((6 - k) / 6.0 * PI * .5)))
	var rows := []
	for d in steps:
		var into := minf(d, long - d)
		var up := high * (.84 + .16 * sqrt(maxf(0.0, 1.0 - pow(1.0 - minf(1.0, into / ROLL), 2.0))))
		var row := []
		for q: Array in side: row.append([Vector3(q[0] * wide, q[1] * up, d - long * .5), q[2], maxf(q[3], .52 * (1.0 - smoothstep(.0, .10, into)))])
		rows.append(row)
	var one := Mesher.surface()
	var tri := func(a: Array, b: Array, c: Array) -> void:
		for v: Array in [a, b, c]:
			one.set_color(Color(v[1], v[2], 0))
			one.set_uv(Vector2(v[0].x + v[0].y, v[0].z))
			one.add_vertex(v[0])
	for j in rows.size() - 1:
		for i in side.size() - 1:
			var a: Array = rows[j][i]; var b: Array = rows[j][i + 1]; var c: Array = rows[j + 1][i + 1]; var e: Array = rows[j + 1][i]
			tri.call(a, b, c); tri.call(a, c, e)
	one.set_smooth_group(-1) # The struck ends are flat.
	for end in [0, rows.size() - 1]:
		for i in range(1, side.size() - 1):
			if end == 0: tri.call(rows[end][0], rows[end][i + 1], rows[end][i])
			else: tri.call(rows[end][0], rows[end][i], rows[end][i + 1])
	one.index()
	one.generate_normals()
	tool.append_from(one.commit(), 0, pose)


## Worn tyres hung over the edge on rope, as fenders.
static func tyres(world: Node3D, poses: Array, rope: Material) -> void:
	var tool := Mesher.surface()
	var rng := RandomNumberGenerator.new()
	rng.seed = 311
	var rings := []
	for t: Transform3D in poses:
		var drop := rng.randf_range(.45, .85)
		var hang := Transform3D(t.basis * Basis(Vector3.FORWARD, rng.randf_range(-.12, .12)), t.origin - Vector3.UP * drop + t.basis.z * .13)
		rings.append(hang)
		for side: float in [-.10, .10]:
			# Embedded eye at the concrete top edge; emerge on the water side
			# below the walk plane, never stop as a detached pale rope tip.
			var anchor:=t.origin+t.basis.x*side*1.1-t.basis.z*.065-Vector3.UP*.035
			var emerge:=t.origin+t.basis.x*side+t.basis.z*.055-Vector3.UP*.045
			Timber.pole(tool,PackedVector3Array([anchor,emerge,hang.origin+t.basis.x*side+t.basis.y*.27]),.013,.013,7,6,.0)
	var tyre := _tyre()
	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = Color('26262a')
	rubber.roughness = .93
	rubber.metallic_specular = .18
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = tyre
	mm.instance_count = rings.size()
	for i in rings.size(): mm.set_instance_transform(i, rings[i])
	var o := MultiMeshInstance3D.new()
	o.multimesh = mm
	o.set_meta('fender_source_transforms',rings.duplicate())
	o.material_override = rubber
	o.visibility_range_end = 110.0
	world.add_child(o)
	Timber.put(world, tool, rope, Transform3D.IDENTITY, 60.0)


## A car tyre 62 cm across standing in x-y, its tread cut in blocks.
static func _tyre() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profile := PackedVector2Array([Vector2(.185, -.055), Vector2(.20, -.092), Vector2(.26, -.100), Vector2(.298, -.082), Vector2(.312, -.05), Vector2(.312, .05), Vector2(.298, .082), Vector2(.26, .100), Vector2(.20, .092), Vector2(.185, .055), Vector2(.215, .04), Vector2(.215, -.04)])
	const ROUND := 48
	var at := func(i: int, j: int) -> Vector3:
		var p: Vector2 = profile[j % profile.size()]
		var a := TAU * i / ROUND
		var r := p.x - (.010 if i % 2 == 0 and (j % profile.size()) in [3, 4, 5, 6] else 0.0)
		return Vector3(cos(a) * r, sin(a) * r, p.y)
	for i in ROUND:
		for j in profile.size():
			for q: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]: tool.add_vertex(at.call(i + q.x, j + q.y))
	tool.generate_normals()
	tool.index()
	return tool.commit()


## A harbour light: a tapered drum on a plinth with a door and a barred window,
## a railed gallery and a glazed lantern. Returns the lamp, for the flash.
static func light(world, at: Vector3, tall: float, body: Material, white: Material, stone: Material, steel: Material, lamp_mat: Material) -> MeshInstance3D:
	world.draw_mesh(world, world.lathe([Vector2(2.15, 0), Vector2(2.15, .9), Vector2(2.05, 1.0), Vector2(1.75, 1.0), Vector2(1.75, 1.25), Vector2(1.68, 1.32), Vector2(0, 1.32)], 40, stone), at, stone)
	var foot := 1.3
	var top := foot + tall
	world.draw_mesh(world, world.lathe([Vector2(1.36, foot), Vector2(1.32, foot + .25), Vector2(1.24, foot + .3), Vector2(.98, top - .5), Vector2(1.0, top - .3), Vector2(1.40, top - .06), Vector2(1.48, top), Vector2(1.48, top + .15), Vector2(1.44, top + .19), Vector2(0, top + .19)], 40, body), at, body)
	world.draw_mesh(world, world.lathe([Vector2(.80, top + .17), Vector2(.80, top + .62), Vector2(.74, top + .70), Vector2(0, top + .70)], 28, white), at, white)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(.55, .66, .70, .30)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = .06
	glass.metallic_specular = .8
	world.draw_mesh(world, world.lathe([Vector2(.62, top + .68), Vector2(.62, top + 1.72)], 12, glass, false), at, glass)
	world.draw_mesh(world, world.lathe([Vector2(.86, top + 1.70), Vector2(.88, top + 1.77), Vector2(.72, top + 1.98), Vector2(.40, top + 2.20), Vector2(.10, top + 2.32), Vector2(.08, top + 2.62), Vector2(0, top + 2.66)], 28, body), at, body)
	var bars := Mesher.surface()
	for k in 14:
		var way := Vector3(cos(k * TAU / 14.0), 0, sin(k * TAU / 14.0))
		var foot_at := at + way * 1.38 + Vector3.UP * (top + .17)
		Timber.pole(bars, PackedVector3Array([foot_at, foot_at + Vector3.UP * .98]), .020, .020, k, 6, .0)
		if k % 2 == 0: Timber.pole(bars, PackedVector3Array([at + way * .63 + Vector3.UP * (top + .68), at + way * .63 + Vector3.UP * (top + 1.72)]), .020, .020, k, 6, .0)
	for y: float in [.60, 1.14]:
		var ring := PackedVector3Array()
		for k in 41: ring.append(at + Vector3(cos(k * TAU / 40.0) * 1.38, top + y, sin(k * TAU / 40.0) * 1.38))
		Timber.pole(bars, ring, .020, .020, 3, 6, .0)
	# Door now has a separate recessed leaf, raised jambs and head,
	# a real dark rubber reveal, threshold, hinges and handle. Keep all
	# tower/step colliders and the original landing and beacon geometry.
	door(world,at,foot,steel)
	for k in 4: Timber.piece(bars, Transform3D(Basis(), at + Vector3(0, .22 + k * .30, 2.24 - k * .03)), Vector3(.9, .05, .24), .01)
	Timber.put(world, bars, steel)
	var bulb: ArrayMesh = world.lathe([Vector2(0, 0), Vector2(.16, .04), Vector2(.22, .22), Vector2(.22, .46), Vector2(.14, .62), Vector2(0, .66)], 16, lamp_mat)
	return world.draw_mesh(world, bulb, at + Vector3.UP * (top + .82), lamp_mat)


## Actual welded door assembly, in the old landward opening. Separate
## finishes so the dark seal reads as a recess rather than a painted border.
static func door(world,at:Vector3,foot:float,steel:Material)->void:
	var center:=foot+1.34
	var seal:=Mesher.surface()
	Timber.piece(seal,Transform3D(Basis(),at+Vector3(0,center,1.185)),Vector3(.91,2.01,.28),.018)
	var rubber:=StandardMaterial3D.new();rubber.albedo_color=Color('242625');rubber.roughness=.92
	Timber.put(world,seal,rubber).name='HarbourLightDoorReveal'
	var leaf:=Mesher.surface()
	Timber.piece(leaf,Transform3D(Basis(),at+Vector3(0,center,1.32)),Vector3(.75,1.84,.075),.012)
	Timber.put(world,leaf,steel).name='HarbourLightDoorLeaf'
	var jamb:=Mesher.surface()
	for s:float in [-1.,1.]:
		Timber.piece(jamb,Transform3D(Basis(),at+Vector3(s*.443,center,1.333)),Vector3(.084,2.02,.15),.008)
	Timber.piece(jamb,Transform3D(Basis(),at+Vector3(0,center+.997,1.333)),Vector3(.96,.090,.15),.008)
	Timber.piece(jamb,Transform3D(Basis(),at+Vector3(0,center-.996,1.355)),Vector3(.96,.088,.19),.009)
	var frame:=Timber.put(world,jamb,steel)
	frame.name='HarbourLightDoorFrame'
	var fittings:=Mesher.surface()
	for y:float in [-.63,.63]:
		Timber.pole(fittings,PackedVector3Array([at+Vector3(-.381,center+y-.07,1.373),at+Vector3(-.381,center+y+.07,1.373)]),.024,.024,4,10,.0)
	Timber.pole(fittings,PackedVector3Array([at+Vector3(.26,center-.04,1.374),at+Vector3(.26,center-.04,1.419),at+Vector3(.14,center-.04,1.419)]),.016,.016,8,8,.0)
	Timber.put(world,fittings,steel).name='HarbourLightDoorHardware'

## A house or hall of `floors` storeys: walls with their openings cut deep,
## framed windows, a flat roof behind its parapet or a ribbed metal gable.
## tools: {'wall', 'trim', 'glass', 'roof', 'steel'} surfaces shared by a row.
## window_hook: optional deep-room owner hook (see HarbourVillage.add_window_insert_758).
## When valid it replaces the glazing of each regular window and needs the hollow
## core inset so the 1.03 m room behind each pane is not filled by solid wall.
static func house(tools: Dictionary, at: Transform3D, size: Vector2, floors: int, gable: bool, seed_value: int, window_hook: Callable = Callable(), front887: RefCounted = null) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var storey := rng.randf_range(2.75, 3.05)
	var tall := storey * floors + .25
	var put := func(tool: String, p: Vector3, s: Vector3, bevel := .02) -> void: Timber.piece(tools[tool], at * Transform3D(Basis(), p), s, bevel)
	var deep_room := window_hook.is_valid()
	var shop887: bool = front887 != null and front887.fits(seed_value,size,floors,gable,storey)
	if shop887: front887.record(seed_value,at)
	# The box stands .16 back of the wall's face, seen only through the openings.
	var core_inset := 2.30 if deep_room else .48
	put.call('wall', Vector3(0, tall * .5 - .5, 0), Vector3(size.x - core_inset, tall + 1.0, size.y - core_inset))
	for side in 4:
		var long := size.x if side % 2 == 0 else size.y
		var deep := (size.y if side % 2 == 0 else size.x) * .5
		var turn := at * Transform3D(Basis(Vector3.UP, side * PI * .5), Vector3.ZERO)
		var bays := maxi(1, int(long / rng.randf_range(2.1, 2.9)))
		var bay := long / bays
		for f in floors:
			var low := f * storey
			var door := rng.randi() % bays if f == 0 and side == 2 else -1
			for b in bays:
				var x := -long * .5 + bay * (b + .5)
				var wide := minf(bay * .56, 1.75)
				var sill := .95
				var head := 2.25
				var street_shop:bool=tools.has('arch_band') and seed_value>=200 and side==0 and f==0 and b==posmod(seed_value,bays)
				if street_shop:
					wide=minf(bay-.3,2.4)
					sill=.05
				elif b == door:
					wide = 1.05
					sill = .05
				elif side % 2 == 1 and rng.randf() < .45: wide = 0.0
				# The wall round the opening: under, over, and the piers.
				var z := deep - .12
				if wide <= 0.0:
					if not shop887: Timber.piece(tools.wall, turn * Transform3D(Basis(), Vector3(x, low + storey * .5, z)), Vector3(bay, storey, .24), .004)
					continue
				var below := .5 if f == 0 else 0.0
				if not shop887:
					Timber.piece(tools.wall, turn * Transform3D(Basis(), Vector3(x, low + (sill - below) * .5, z)), Vector3(bay, sill + below, .24), .004)
					Timber.piece(tools.wall, turn * Transform3D(Basis(), Vector3(x, low + (head + storey) * .5, z)), Vector3(bay, storey - head, .24), .004)
					for s: float in [-1.0, 1.0]: Timber.piece(tools.wall, turn * Transform3D(Basis(), Vector3(x + s * (wide + bay) * .25, low + (sill + head) * .5, z)), Vector3((bay - wide) * .5, head - sill, .24), .004)
				var mid := low + (sill + head) * .5
				if b == door or street_shop:
					if street_shop:rng.randf() # Preserve original per-window AC draw.
					if tools.has('arch_band'):
						if deep_room and street_shop and posmod(seed_value+side,2)==1:
							# Glazed sliding shop entry: the old inner box no longer sits directly
							# behind it, so keep a dark curtain card inside the glass.
							Facade.box(tools.arch_curtain,turn,Vector3(x,mid,deep-.239),Vector3(wide-.04,head-sill-.04,.006),Basis.IDENTITY,Color(.06,.065,.07).srgb_to_linear())
						if shop887 and street_shop:
							# Preserve the existing odd glass entry only. Other legacy entry
							# surfaces go into temporary, unsealed buffers, never rendered.
							front887.entry(seed_value,turn*Transform3D(Basis(),Vector3(x,sill,deep)))
							Facade.doorfront(tools,turn,x,sill,head,wide,deep,seed_value+side,false)
						else: Facade.doorfront(tools,turn,x,sill,head,wide,deep,seed_value+side)
						continue
					Timber.piece(tools.steel, turn * Transform3D(Basis(), Vector3(x, mid, deep - .185)), Vector3(wide, head - sill, .05), .008)
					Timber.piece(tools.trim, turn * Transform3D(Basis(), Vector3(x, head + .12, deep + .28)), Vector3(wide + .7, .10, .72), .02)
					continue
				var has_ac:=rng.randf()<.16
				Facade.window(tools,turn,x,low,sill,head,wide,bay,deep,seed_value,side,f,b,has_ac,window_hook)
			if f > 0:
				if tools.has('arch_band'):Facade.mass_band(tools,turn,long,deep,low,seed_value)
				else:Timber.piece(tools.wall, turn * Transform3D(Basis(), Vector3(0, low + .02, deep + .03)), Vector3(long + .06, .16, .10), .015)
		if tools.has('arch_stain') and seed_value!=5:Facade.base_stain(tools,turn,long,deep)
		if side%2==0:Facade.rain_pipe(tools,turn,long,deep,tall,seed_value,side)
	if gable:
		var rise := size.y * rng.randf_range(.20, .27)
		var slope := atan2(rise, size.y * .5)
		var run := size.y * .5 / cos(slope) + .42
		for s: float in [-1.0, 1.0]:
			var lie := Basis(Vector3.UP, 0.0 if s > 0.0 else PI) * Basis(Vector3.RIGHT, slope)
			var middle := Vector3(0, tall + rise * .5 - .06, s * size.y * .25) + Vector3(0, -sin(slope) * .2, s * cos(slope) * .2)
			Timber.piece(tools.roof, at * Transform3D(lie, middle), Vector3(size.x + .7, .05, run), .008)
			var ribs := int((size.x + .6) / .32)
			for k in ribs + 1: Timber.piece(tools.roof, at * Transform3D(lie, middle + lie * Vector3(-(size.x + .6) * .5 + k * .32, .035, 0)), Vector3(.05, .035, run), .012)
			# Gable ends in steps under the slope.
			for k in 6:
				var high := rise * (k + .5) / 6.0
				var deep_here := size.y * (1.0 - (k + .8) / 6.0)
				if deep_here > .1: put.call('wall', Vector3(s * (size.x * .5 - .08), tall + high - .02, 0), Vector3(.16, rise / 6.0 + .01, deep_here), .004)
		put.call('roof', Vector3(0, tall + rise + .02, 0), Vector3(size.x + .72, .09, .34), .03)
	else:
		put.call('wall', Vector3(0, tall + .02, 0), Vector3(size.x + .10, .16, size.y + .10), .02)
		for s: float in [-1.0, 1.0]:
			put.call('wall', Vector3(0, tall + .45, s * (size.y * .5 - .05)), Vector3(size.x + .1, .82, .16), .02)
			put.call('wall', Vector3(s * (size.x * .5 - .05), tall + .45, 0), Vector3(.16, .82, size.y - .1), .02)
		var tank:=rng.randf()<.7
		var tx:=0.;var tz:=0.
		if tank:
			tx=rng.randf_range(-.25,.25)*size.x;tz=rng.randf_range(-.2,.2)*size.y
		if tools.has('arch_band'):Facade.flat_roof(tools,at,size,tall,seed_value,tank,tx,tz)
		elif tank:put.call('roof',Vector3(tx,tall+1.0,tz),Vector3(1.3,1.5,1.3),.35)
		put.call('wall', Vector3(size.x * .28, tall + 1.2, -size.y * .22), Vector3(2.2, 2.3, 2.4), .03)


## The hull of an inshore boat of `long` metres: flared bow, hard chine, rubbing
## strake; bow toward -z, water at y 0. Rows of points for Timber.skin().
static func _hull(long: float, beam: float, top: Callable, from: float, to: float) -> Array:
	var rows := []
	for j in 41:
		var t := j / 40.0 # 0 at the bow, 1 at the transom.
		var z := lerpf(-long * .5, long * .5, t)
		var fine := pow(smoothstep(0.0, .55, t), .62)
		var half := beam * .5 * lerpf(.02, 1.0, fine) * lerpf(1.0, .90, smoothstep(.7, 1.0, t))
		var rake := (1.0 - smoothstep(0.0, .18, t)) * .75
		var row := []
		for i in 13:
			var s := i / 12.0 * 2.0 - 1.0 # Port to starboard, under the keel.
			var a := absf(s)
			var y: float
			var x: float
			if a > .45: # Topsides, flared.
				var u := (a - .45) / .55
				y = lerpf(from, float(top.call(t)) if to > 90.0 else to, u)
				x = half * lerpf(.86, 1.06, u)
			else: # Bottom, a shallow vee.
				y = lerpf(from - .42 * lerpf(1.6, 1.0, fine), from, a / .45)
				x = half * .86 * a / .45
			row.append(Vector3(signf(s) * x, y, z - rake * clampf(y + .3, 0.0, 1.6)))
		rows.append(row)
	return rows


# Close the actual original hull sections at bow and transom and
# seal the below-deck cavity with a shaped working deck. No shared water
# mask, no collision, and no move/scale of the original side skins.
static func _hull_tri(tool:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,normal:Vector3)->void:
	var n:Vector3=(c-a).cross(b-a)
	if n.length_squared()<1e-12:return
	if n.dot(normal)<0.:
		var t:=b;b=c;c=t;n=-n
	n=n.normalized()
	for p:Vector3 in [a,b,c]:Mesher._vert(tool,p,n,Vector2(p.x*.45,p.y*.45+p.z*.45))
static func _hull_caps(rows:Array)->ArrayMesh:
	var tool:=Mesher.surface()
	for j:int in [0,rows.size()-1]:
		var row:Array=rows[j]
		var center:Vector3=(row[0]+row[-1])*.5
		for i in row.size()-1:
			_hull_tri(tool,center,row[i],row[i+1],Vector3.FORWARD if j==0 else Vector3.BACK)
	return Mesher.finish(tool)
static func _deck_point(row:Array,level:float)->Vector3:
	for i in range(int(row.size()/2)-1,-1,-1):
		var a:Vector3=row[i+1];var b:Vector3=row[i]
		if a.y<=level and b.y>=level:return a.lerp(b,(level-a.y)/maxf(.00001,b.y-a.y))
	return row[0]
static func _sealed_deck(rows:Array)->ArrayMesh:
	var tool:=Mesher.surface()
	var prev:=Vector3.ZERO;var previous_right:=Vector3.ZERO
	for j in rows.size():
		var l:=_deck_point(rows[j],.425);var r:=Vector3(-l.x,l.y,l.z)
		if j>0:
			_hull_tri(tool,prev,l,r,Vector3.UP)
			_hull_tri(tool,prev,r,previous_right,Vector3.UP)
		prev=l;previous_right=r
	return Mesher.finish(tool)

static func _boat_wear(world,long:float,trim:String,seed_value:int)->Material:
	var m:=ShaderMaterial.new()
	m.shader=preload('res://maps/photoreal/harbour/HarbourBoatWear.gdshader')
	m.set_shader_parameter('pigment',Color('f1efe8'))
	m.set_shader_parameter('bottom_paint',Color('b23a2e' if trim!='b23a2e' else '2f5f9e'))
	m.set_shader_parameter('boat_length',long)
	m.set_shader_parameter('boat_seed',float(seed_value))
	var albedo=load('res://assets/materials/boat_gelcoat_diff.webp')
	var relief=load('res://assets/materials/boat_gelcoat_nor.webp')
	if albedo!=null and relief!=null:
		m.set_shader_parameter('gelcoat',albedo);m.set_shader_parameter('surface_normal',relief);m.set_shader_parameter('scan_mix',.68)
	return m
static func _boat_lights(world,root:Node3D,front:float,steel:Material)->void:
	var shade_profile:=[Vector2(0,-.26),Vector2(.105,-.26),Vector2(.145,-.23),Vector2(.12,-.18),Vector2(.085,-.09),Vector2(.033,-.045),Vector2(.033,0),Vector2(0,0)]
	var lens_profile:=[Vector2(0,-.285),Vector2(.078,-.285),Vector2(.101,-.27),Vector2(.101,-.247),Vector2(.075,-.225),Vector2(0,-.225)]
	var lens:=StandardMaterial3D.new()
	lens.albedo_color=Color('e0d8bc');lens.roughness=.28;lens.metallic=.03
	var rods:=Mesher.surface()
	for x:float in [-.7,0.,.7]:
		var pos:=Vector3(x,2.5,front)
		world.draw_mesh(root,world.lathe(shade_profile,20,null),pos,steel).name='FishingLampShade_%d'%roundi(x*10.+7.)
		world.draw_mesh(root,world.lathe(lens_profile,20,null),pos,lens).name='FishingLampLens_%d'%roundi(x*10.+7.)
		for z:float in [-.06,.06]:
			Facade.rod(rods,Transform3D.IDENTITY,pos+Vector3(-.10,-.26,z),pos+Vector3(.10,-.26,z),.007,6)
	Timber.put(root,rods,steel).name='FishingLampCages'
static func _boat_fenders(world,root:Node3D,rows:Array,long:float)->void:
	var tyre:=_tyre()
	var rubber:Material=world.paint('26262a',.93,.0)
	var ropes:=Mesher.surface()
	for s:float in [-1.,1.]:
		for z:float in [-.08,.27]:
			var j:=clampi(roundi((z+.5)*40.),0,40)
			var row:Array=rows[j]
			var contact:=_deck_point(row,.425)
			var at:=Vector3(s*(absf(contact.x)+.084),contact.y+.02,contact.z)
			var n:MeshInstance3D=world.draw_mesh(root,tyre,at,rubber)
			n.rotation.y=PI*.5;n.name='FishingTyreFender_%d_%d'%[1 if s>0. else 0,roundi((z+.12)*100.)]
			var top:Vector3=row[0] if s<0. else row[-1]
			for dz:float in [-.11,.11]:
				Timber.pole(ropes,PackedVector3Array([top+Vector3(0,0,dz*.4),at+Vector3(0,.276,dz)]),.012,.012,7,6,.0)
	Timber.put(root,ropes,world.paint('8d8258',.95)).name='FishingTyreRopes'
static func _boat_gear(world,root:Node3D,long:float,beam:float,steel:Material)->void:
	var tool:=Mesher.surface();var rope_tool:=Mesher.surface()
	var p:=Vector3(.20*beam,.49,.03*long)
	Facade.box(tool,Transform3D.IDENTITY,p+Vector3(0,.04,0),Vector3(.48,.08,.36))
	for x:float in [-.16,.16]:Facade.box(tool,Transform3D.IDENTITY,p+Vector3(x,.24,0),Vector3(.075,.38,.21))
	Facade.rod(tool,Transform3D.IDENTITY,p+Vector3(-.23,.39,0),p+Vector3(.23,.39,0),.035,10)
	Timber.put(root,tool,steel).name='FishingLineHaulerFrame'
	var drum:MeshInstance3D=world.draw_mesh(root,world.lathe([Vector2(0,-.17),Vector2(.13,-.17),Vector2(.13,-.13),Vector2(.09,-.115),Vector2(.09,.115),Vector2(.13,.13),Vector2(.13,.17),Vector2(0,.17)],24,null),p+Vector3(0,.39,0),steel)
	drum.rotation.z=PI*.5;drum.name='FishingLineHaulerDrum'
	var at:=Vector3(-.21*beam,.49,.08*long)
	var path:=DockGear.slack_rope(at,.25,3.1,roundi(long*103.),.014)
	DockGear.rope_mesh(rope_tool,path,.014,7)
	Timber.put(root,rope_tool,world.paint('8d8258',.95)).name='FishingRopeCoil'
static func _crate(tool:SurfaceTool,pose:Transform3D)->void:
	Facade.box(tool,pose,Vector3(0,-.103,0),Vector3(.58,.024,.40))
	for s:float in [-1.,1.]:
		Facade.box(tool,pose,Vector3(s*.279,0,0),Vector3(.022,.23,.40))
		Facade.box(tool,pose,Vector3(0,0,s*.189),Vector3(.536,.23,.022))

## A 9 m fishing boat: white moulded hull with its painted strake, a low
## wheelhouse aft, line hauler, lamps on the frame, crates, nets and flags.
## Recessed wheelhouse joinery builds the four actual cabin sides. The
## dark backing is opaque; no fabricated transparent interior/refraction.
static func _boat_windows(root:Node3D,house_z:float,beam:float,seed_value:int,white:Material)->void:
	var tools:Dictionary={}
	for id:String in ['glass','frame','seal']:tools[id]=Mesher.surface()
	for side in 4:
		var turn:=Transform3D(Basis(Vector3.UP,float(side)*PI*.5),Vector3(0.,0.,house_z))
		var w:=beam*.60 if side%2==0 else 2.
		var deep:=1. if side%2==0 else beam*.30
		Facade.glazed_opening(tools,turn,0.,1.86,.60,w,deep,2 if side%2==0 else 3,seed_value+side,.056)
		if side==2:
			for sign_x:float in [-1.,1.]:
				var a:=Vector3(sign_x*w*.25,1.58,deep-.018)
				var b:=a+Vector3(sign_x*.13,.25,-.026)
				Facade.rod(tools.seal,turn,a,b,.008,6)
				Facade.rod(tools.seal,turn,b-Vector3(.10,.035,0.),b+Vector3(.10,.035,0.),.009,6)
	Timber.put(root,tools.glass,Facade.glazing()).name='WheelhouseGlazing'
	Timber.put(root,tools.frame,white).name='WheelhouseFrames'
	Timber.put(root,tools.seal,Facade.gasket_material()).name='WheelhouseGaskets'
static func boat(world, trim: String, seed_value: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var root := Node3D.new()
	world.add_child(root)
	var white: Material = world.paint('b7b5ae', .5)
	var band: Material = world.paint(trim, .5)
	var deck: Material = world.paint('8b8f8c', .8)
	var steel: Material = world.paint('a5a298', .6)
	var dark: Material = world.paint('1d2a33', .15, .3)
	var long := rng.randf_range(8.6, 10.2)
	var beam := long * .30
	var st:=FishingHull.style(seed_value)
	white=_boat_wear(world,long,trim,seed_value)
	var outer_rows:=FishingHull.rows(long,beam,st,40)
	FishingHull.add_shell(world,root,long,beam,st,trim,seed_value,deck)
	var bake=preload('res://maps/photoreal/harbour/HarbourBake.gd')
	var meshes:=bake.group(world,'harbour_boat_deck_rails',[long,beam,outer_rows],func()->Dictionary:return _boat_deck_tools(long,beam,outer_rows),['strake','floor','rail'])
	bake.install(root,meshes.strake,band)
	bake.install(root,meshes.floor,deck)
	# Variant raked wheelhouse and real roof navigation equipment.
	var house_z:=long*.20
	FishingHull.wheelhouse(root,house_z,beam,seed_value,white,band,steel,world)
	FishingHull.deck_hardware(root,long,beam,st,steel,white,world)
	FishingHull.registration(root,long,beam,st,seed_value,world)
	# Mast and the frame over the working deck, with its lamps.
	var front:=-long*.20
	bake.install(root,meshes.rail,steel)
	_boat_lights(world,root,front,steel)
	_boat_fenders(world,root,outer_rows,long)
	_boat_gear(world,root,long,beam,steel)
	# What the crew left on deck.
	var crates: Array = [Color('2f6f9e'), Color('c9b23a'), Color('b9bcb8')]
	var placed:Array[Vector2]=[]
	var crate_poses:Array[Transform3D]=[]
	for k in rng.randi_range(3, 5):
		var box := Mesher.surface()
		var spot := Vector3(rng.randf_range(-.28, .28) * beam, .60 + .24 * (k % 2), rng.randf_range(-.13, .04) * long)
		var rotation:=rng.randf_range(-.2,.2)
		var chosen:=false
		# Retain every original random draw; place on actual deck, avoid
		# overlapping the hauler or coil. If space fills, stack directly
		# on the matching crate rim rather than float in midair.
		for trial in 23:
			var offset:=Vector2.ZERO if trial==0 else Vector2.from_angle(trial*2.39996)*.13*sqrt(float(trial))
			var p:=Vector2(clampf(spot.x+offset.x,-beam*.37+.34,beam*.37-.34),clampf(spot.z+offset.y,-long*.13+.24,long*.45-.24))
			if p.distance_to(Vector2(.20*beam,.03*long))<.54 or p.distance_to(Vector2(-.21*beam,.08*long))<.44:continue
			var clear:=true
			for q:Vector2 in placed:
				if absf(p.x-q.x)<.66 and absf(p.y-q.y)<.49:clear=false;break
			if not clear:continue
			placed.append(p);spot=Vector3(p.x,.605,p.y);chosen=true;break
		var pose:=Transform3D(Basis(Vector3.UP,rotation),spot)
		if not chosen:
			if crate_poses.is_empty():
				spot=Vector3(0,.605,long*.20);pose=Transform3D(Basis(Vector3.UP,rotation),spot);placed.append(Vector2(spot.x,spot.z))
			else:
				pose=crate_poses[-1];pose.origin.y+=.23
		crate_poses.append(pose)
		_crate(box,pose)
		Timber.put(root,box,world.paint(crates[k%3].to_html(false),.7),Transform3D.IDENTITY,90.).name='FishingOpenCrate_%d'%k
	var heap := MeshInstance3D.new()
	heap.position = Vector3(-beam * .08, .49, long * .40)
	var colour:=Color('3f8f78') if rng.randf() < .5 else Color('5f6f8f')
	var net_size:=Vector3(1.25,.34,.9)
	var net_noise:=DockGear.net_noise(seed_value+5)
	heap.mesh=DockGear.net_body(net_size,net_noise,world)
	heap.material_override=DockGear.net_material(colour)
	heap.name='FishingNetHeap'
	root.add_child(heap)
	DockGear.add_twine(heap,net_size,net_noise,colour,16,12,world)
	var pennant: MeshInstance3D = world.flag(Vector3(0, 5.1, house_z + .8), 0.0, Vector2(.75, .5), [Color('27508f'), Color('b98f1f'), Color('b98f1f'), Color('2c7560')][seed_value % 4], [Color('27508f'), Color('b98f1f'), Color('b98f1f'), Color('2c7560')][seed_value % 4], 0.0)
	pennant.material_override.set_shader_parameter('worn', 1.0)
	pennant.reparent(root, false)
	# A black work buoy or two hung over the side, and rust from the scuppers is in the paint.
	for s: float in [-1.0, 1.0]:
		for z: float in [-.12, .22]:
			var bob: ArrayMesh = world.lathe([Vector2(0, -.24), Vector2(.13, -.18), Vector2(.17, 0), Vector2(.13, .18), Vector2(.04, .25), Vector2(.03, .32), Vector2(0, .32)], 14, null)
			world.draw_mesh(root, bob, Vector3(s * beam * .57, .42, z * long), world.paint('c78a1b', .6) if rng.randf() < .6 else world.paint('2d2f31', .5, .4))
	return root

static func _boat_deck_tools(long:float,beam:float,outer_rows:Array)->Dictionary:
	var strake := Mesher.surface()
	var rail := Mesher.surface()
	for s: float in [-1.0, 1.0]:
		var path := PackedVector3Array()
		var upper := PackedVector3Array()
		for j in range(1, 41):
			var t:=j/40.
			var row:Array=outer_rows[j]
			var p:Vector3=row[0] if s<0. else row[-1]
			p.y-=.06
			path.append(p)
			if t < .62: upper.append(p + Vector3(-s * .05, .44, 0))
		Timber.pole(strake, path, .060, .060, 1, 8, .0)
		Timber.pole(rail, upper, .017, .017, 2, 6, .0)
		for k in range(0, upper.size(), 4): Timber.pole(rail, PackedVector3Array([upper[k] - Vector3(-s * .05, .44, 0), upper[k]]), .015, .015, k, 6, .0)
	var floor_tool := Mesher.surface()
	Timber.piece(floor_tool, Transform3D(Basis(), Vector3(0, .46, long * .16)), Vector3(beam * .74, .06, long * .58), .01)
	for step: Vector2 in [Vector2(.17, .60), Vector2(.22, .52), Vector2(.27, .42), Vector2(.32, .30)]: Timber.piece(floor_tool, Transform3D(Basis(), Vector3(0, .88 + step.x * .3, -long * step.x)), Vector3(beam * step.y, .06, long * .055), .01)
	var house_z:=long*.20
	Timber.pole(rail, PackedVector3Array([Vector3(0, 2.2, house_z + .7), Vector3(0, 5.0, house_z + .8)]), .045, .028, 5, 8, .1)
	Timber.pole(rail, PackedVector3Array([Vector3(-.75, 4.1, house_z + .78), Vector3(.75, 4.1, house_z + .78)]), .02, .02, 5, 6, .0)
	var front := -long * .20
	for x: float in [-1.0, 1.0]: Timber.pole(rail, PackedVector3Array([Vector3(x * beam * .40, .5, front), Vector3(x * beam * .38, 2.5, front)]), .03, .03, 6, 8, .0)
	Timber.pole(rail, PackedVector3Array([Vector3(-beam * .38, 2.5, front), Vector3(beam * .38, 2.5, front)]), .03, .03, 7, 8, .0)
	Timber.pole(rail, PackedVector3Array([Vector3(0, 2.5, front), Vector3(0, 2.32, house_z - .9)]), .024, .024, 8, 8, .0)
	return {'strake':strake,'floor':floor_tool,'rail':rail}
