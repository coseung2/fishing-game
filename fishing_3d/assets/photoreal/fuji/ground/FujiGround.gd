extends RefCounted
## Fuji-only visual dressing. Reuses the existing, *unmodified* triangle surface,
## casts, body, walk grid and RNG. World positions use (x,z) in metres.
const Apron=preload('res://assets/photoreal/fuji/ground/FujiBankApron.gd')
const Bank=preload('res://assets/photoreal/fuji/ground/FujiBank.gd')
const Gravel=preload('res://assets/photoreal/fuji/ground/FujiGravel.gd')
const Margin=preload('res://assets/photoreal/fuji/ground/FujiForestMargin.gd')
const Patch = preload('res://maps/photoreal/GroundPatch.gd')
const HERE := 'res://assets/photoreal/fuji/ground/'
const SEED := 3776412
const LITTER := 'fuji/ground/forest_leaves_02'
const GRAVEL := 'fuji/ground/bicolour_gravel'
const WEAR := [Color('776f64'), Color('827f78'), Color('8d8474'), Color('aaa18e'), Color('635e55'), Color('514e49')]
const TRUNKS := [-44., -31., -16., -6., 12., 24.]
const LANTERNS := [-38., -22., -8., 8., 21.]

## FujiLake.embankment() uses this instead of the old non-colliding 4 m slabs.
static func embankment(world) -> Node3D:
	return preload('res://assets/photoreal/fuji/ground/FujiBank.gd').add(world)

static func apply(world, land: MeshInstance3D) -> Node3D:
	if not world.scanned or world.place_id != 'fuji_lake' or land == null: return null
	if not Patch.ready_for(LITTER, GRAVEL): return null
	var original:ShaderMaterial=land.material_override
	var soil:=Apron.material_for(original)
	land.material_override=soil
	soil.set_shader_parameter('sheen', .12)
	soil.set_shader_parameter('steep', .30)
	# Displacement range in metres is an art choice, not a survey of the site.
	# Flat areas under occupied camp/decks must not swallow the planks or feet.
	var calm := [[Rect2(-25.6,-6.3,3.2,17.6),.12], [Rect2(27.8,-13.,4.4,25.),.12],
		[Rect2(-6.1,10.6,5.8,4.4),.24], [Rect2(33.7,-23.,4.3,3.8),.15]]
	var skin = Patch.lay(world, land, 1.1, 121., LITTER, GRAVEL, Vector2(.036,.022), calm)
	var holder := Node3D.new()
	holder.name = 'FujiShoreDressing'
	world.add_child(holder)
	var masonry:=Bank.design(world)
	var rim:PackedFloat32Array=masonry.edge
	Apron.add(world,land,holder,rim)
	preload('res://assets/photoreal/fuji/ground/FujiForestMargin.gd').dress(world,land,holder)
	# Do not assign MapBase._soil: its existence changes how drawn_height() is
	# queried during map construction. GroundPatch's own surface is enough here.
	var recipe := plan(world)
	# Previous ornaments followed the old ungraded triangle. Keep them
	# beyond the replacement strip, where their old placement still fits.
	# Backfill visual-only shingle is already in the graded PBR surface.
	var loose:Array=[]
	for stone:Array in recipe.stones:
		var at:=Vector2(stone[0],stone[1])
		if Apron.contains(rim,at,stone[2]):continue
		var shore:float=world.shore(at.x,at.y)
		# The dry promenade now uses the measured 5–50mm shingle
		# exclusively, each with an AO footprint. Preserve the prior
		# larger water-worn rocks off the tread and underwater.
		if float(world.drawn_height(at.x,at.y))>.7 and shore>=1.9 and shore<=11.7 and Gravel.clear(at,.16):continue
		loose.append(stone)
	recipe.stones=loose
	for key:String in ['leaves','moss','single','susuki']:
		var kept:Array=[]
		for pose:Transform3D in recipe[key]:
			if not Apron.contains(rim,Vector2(pose.origin.x,pose.origin.z),.12):kept.append(pose)
		recipe[key]=kept
	for f: Array in recipe.feet:
		skin.foot(f[0], Vector2.ZERO, 0., f[1], f[2], f[3], f[4])
	var r := RandomNumberGenerator.new()
	r.seed = SEED + 43
	if not recipe.stones.is_empty():
		skin.stones(holder, skin.bed_stones(recipe.stones, r))
	Gravel.build(world,holder,skin,rim)
	var moss := ShaderMaterial.new()
	moss.shader = load(HERE+'FujiCushion.gdshader')
	skin.dress(moss)
	var plume := ShaderMaterial.new()
	plume.shader = load(HERE + 'FujiSusuki.gdshader')
	skin.dress(plume)
	world.windy(plume)
	# Mattes are local: two visiting places never overwrite each other's soil
	# textures, foot maps, ground eye or leaf-shade projection.
	# Existing scattered oak atlas is the wrong species beneath Acer.
	# Use the map's established closed five-/seven-lobed blade mesh and
	# its exact tissue atlas, both shared only within Fuji.
	var maple:=ShaderMaterial.new()
	maple.shader=preload(HERE+'FujiMapleLitter.gdshader')
	maple.set_shader_parameter('tissue',load('res://assets/photoreal/fuji/trees/tissue_diff.webp'))
	maple.set_shader_parameter('surface_detail',load('res://assets/photoreal/fuji/trees/tissue_nra.webp'))
	skin.dress(maple)
	var shade:=ShaderMaterial.new()
	shade.shader=preload(HERE+'FujiMapleContact.gdshader')
	skin.dress(shade)
	maple.next_pass=shade
	world.leaf_shade=shade
	var blade=preload('res://assets/photoreal/fuji/drift/MomijiBlade.gd')
	var m5:Mesh=blade.make(false)
	var m7:Mesh=blade.make(true)
	var maple_meshes:=[[m5,m5],[m7,m5]]
	_instance(holder, 'Leaf', recipe.leaves, maple_meshes, maple, [7.,24.],false)
	var moss_forms:=_forms(HERE+'foot_nature.glb','moss_%d_l%d',3)
	_instance(holder, 'Moss', recipe.moss, moss_forms, moss, [4.2,10.,18.], true)
	var joint:=ShaderMaterial.new()
	joint.shader=preload(HERE+'FujiJointMoss.gdshader')
	_instance(holder,'JointMoss',Bank.joint_moss(masonry),moss_forms,joint,[4.2,10.,18.],true)
	_instance(holder, 'Drift', recipe.single, maple_meshes, maple,[4.2,11.5],false)
	_instance(holder, 'Susuki', recipe.susuki, _forms(HERE+'susuki.glb','susuki_%d_l%d',3), plume, [7.,22.,64.], true)
	return skin

## The exact hard footprints; an extra buffer is passed for broad clumps.
static func _hard(at: Vector2, pad: float) -> bool:
	return Rect2(-25.6,-7.,3.2,18.3).grow(pad).has_point(at) or Rect2(28.,-13.,4.,25.).grow(pad).has_point(at) or Rect2(-6.,10.8,5.8,3.9).grow(pad).has_point(at) or at.distance_to(Vector2(34.,-18.)) < 8.+pad

static func _post(world,x:float,d:float) -> Vector2:
	return Vector2(x,float(world._shore_z(x))+d)

static func _transform(world, p:Vector2, s:float, angle:float, squash:=1.) -> Transform3D:
	return Transform3D(Basis(Vector3.UP,angle).scaled_local(Vector3(s,s*squash,s)),Vector3(p.x,world.drawn_height(p.x,p.y),p.y))

## Sampling is a separate pure operation: fixed RNG, no physics/materials,
## deterministic variation. Dry tread is sparse; the lee of a curb, last
## maple and bank gravel collect clusters rather than an all-over stipple.
static func plan(world) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = SEED
	var d := {'feet': [], 'stones': [], 'leaves': [], 'moss': [], 'susuki': [], 'single': []}
	var roots := []
	var feet := []
	for x: float in TRUNKS:
		var p := _post(world,x,7.)
		roots.append(p)
		feet.append([p,.30,.42,.22,.78])
	for x: float in LANTERNS:
		# Stone toe is a .425m octagonal plinth, already sunk .035m.
		# Close, restrained contact rather than a broad raised gravel ring.
		feet.append([_post(world,x,2.6),.43,.17,.08,.67])
	for x: float in [-25.,5.,35.]:
		feet.append([_post(world,x,6.5),.13,.23,.12,.61])
	d.feet = feet
	for i in 1370:
		var x := r.randf_range(-45.,36.)
		var p := _post(world,x,r.randf_range(-.25,12.))
		var shore := float(world.shore(p.x,p.y))
		if shore < .70 or _hard(p,.10): continue
		var open := true
		for f: Array in feet:
			if p.distance_squared_to(f[0]) < pow(f[1]+.07,2.): open = false; break
		if not open: continue
		# Thin out the inner walking band, leave little slow-changing fans of
		# fine volcanic shingle where runoff crosses the compacted gravel.
		var edge := shore<2.0 or shore>6.2
		var fan := .5+.5*sin(x*.44+p.y*.24+.8*sin(x*.21))
		var chance := (.39 if edge else .075)*(.24+.76*fan)
		if r.randf()>chance: continue
		var broad := r.randf_range(.039,.104) if edge else r.randf_range(.016,.037)
		d.stones.append([p.x,p.y,broad,WEAR[r.randi()%WEAR.size()],r.randf_range(.43,.70)])
	# The submerged strand is separate from loose gravel on the dry walk:
	# visible from the jetty and between the stone-wall pilings, never on the
	# deck or inside its colliders. Stone geometry only, no surface overlay.
	for patch: Vector2 in [Vector2(-41.,3.1),Vector2(-33.,6.9),Vector2(-27.8,4.6),
			Vector2(-21.3,4.0),Vector2(-14.6,9.2),Vector2(10.,7.3)]:
		for i in 19:
			var p := patch + Vector2(r.randfn(0.,.82),r.randfn(0.,.54))
			var y := float(world.drawn_height(p.x,p.y))
			if _hard(p,.22) or y>-.18 or y < -1.85: continue
			var length_ := r.randf_range(.07,.23)
			d.stones.append([p.x,p.y,length_,WEAR[r.randi()%WEAR.size()],r.randf_range(.50,.76)])
	# Dry central path: a few individual windrows, not a carpet. Most leaves
	# are caught downwind of their parent maple and against sheltered feet.
	for n in roots.size():
		var root: Vector2 = roots[n]
		var is_pine: bool = n==1
		for j in (3 if is_pine else 7):
			var p := root+Vector2(r.randfn(.55,1.13),r.randfn(.40,1.04))
			if _hard(p,.9) or float(world.shore(p.x,p.y))<2.: continue
			d.leaves.append(_transform(world,p,r.randf_range(.55,1.05),r.randf()*TAU,r.randf_range(.72,1.05)))
		for j in r.randi_range(2,4):
			var p := root+Vector2.from_angle(r.randf_range(.18,2.95))*r.randf_range(.33,.77)
			if not _hard(p,.4): d.moss.append(_transform(world,p,r.randf_range(.40,.68),r.randf()*TAU,.43))
	for x: float in [-38.,-22.,-8.,8.,21.]:
		var root := _post(world,x,2.6)
		for j in 3:
			var p := root+Vector2.from_angle(r.randf_range(-.2,2.75))*r.randf_range(.47,.64)
			if not _hard(p,.3): d.moss.append(_transform(world,p,r.randf_range(.31,.54),r.randf()*TAU,.38))
	# Only outside the walkway; interrupted drifts, with access to the water
	# kept clear. Built shoreline placements are inland of its gravel walk.
	var clumps: Array[Vector2] = []
	for x: float in [-53.,-43.,-34.,-20.,-11.,10.,20.,45.]:
		clumps.append(_post(world,x,r.randf_range(11.3,14.5)))
	# Map-authored ellipse, restricted by kit_clear, not the bridge/torii/island.
	for i in 28:
		var at: Vector2 = world.kit_spot(r, 'susuki',1.05,3.25)
		if world.kit_clear(at.x,at.y,2.5) and float(world.drawn_height(at.x,at.y))>.05:
			clumps.append(at)
	for clump: Vector2 in clumps:
		var cloud: Array[Vector2] = []
		for j in r.randi_range(2,5):
			var p: Vector2 = clump + Vector2(r.randfn(0.,.73),r.randfn(0.,.60))
			if _hard(p,1.) or float(world.drawn_height(p.x,p.y))<.04: continue
			var bank := float(world.shore(p.x,p.y))
			if (p.y > -12. and bank<9.9) or bank<.15: continue
			if p.y < -12. and not world.kit_clear(p.x,p.y,1.8): continue
			var spaced := true
			for old in cloud:
				if p.distance_squared_to(old)<.33: spaced = false; break
			if not spaced: continue
			cloud.append(p)
			d.susuki.append(_transform(world,p,r.randf_range(.66,1.03),r.randf()*TAU))
	# An independent stream: these loose leaves do not reshuffle stones or
	# established trees. Most of the gravel remains visible between drifts.
	var scatter:=RandomNumberGenerator.new()
	scatter.seed=3776227
	for j in 63:
		var xx:=lerpf(-48.,38.,float(j)/62.)+scatter.randf_range(-1.45,1.45)
		var zz:=scatter.randf_range(6.2,13.0)
		var cloud:=_post(world,xx,zz)
		var cover:=Margin.amount(float(world.shore(cloud.x,cloud.y)),cloud.x,cloud.y)
		if scatter.randf()>.43+.51*cover:continue
		var wind:=Vector2(.4,.9).normalized().rotated(scatter.randf_range(-.48,.48))
		var across:=wind.orthogonal()
		for k in scatter.randi_range(3,10):
			var p:=cloud+wind*scatter.randfn(0.,.89)+across*scatter.randfn(0.,.37)
			var h:=float(world.drawn_height(p.x,p.y))
			if _hard(p,.10) or h<.70:continue
			d.single.append(_transform(world,p,scatter.randf_range(.67,1.25),scatter.randf()*TAU,scatter.randf_range(.82,1.24)))
	return d

## Only meshes are shared; GroundPatch-bound materials are private to this map.
static func _forms(path:String, names:String, levels:int) -> Array:
	var forms := []
	var scene: PackedScene = load(path)
	if scene == null: return forms
	var src := scene.instantiate()
	var k := 0
	while true:
		var chain := []
		for i in levels:
			var n := src.find_child(names % [k,i],true,false) as MeshInstance3D
			if n==null: break
			chain.append(n.mesh)
		if chain.size()!=levels: break
		forms.append(chain)
		k += 1
	src.free()
	return forms

static func _instance(holder:Node3D,id:String,poses:Array,kinds:Array,skin:ShaderMaterial,ranges:Array,reflecting:bool) -> void:
	if kinds.is_empty() or poses.is_empty(): return
	var cells := {}
	for i in poses.size():
		var t: Transform3D = poses[i]
		var c := Vector3i(floori(t.origin.x/9.),i%kinds.size(),floori(t.origin.z/9.))
		if not cells.has(c): cells[c] = []
		cells[c].append(t)
	for c: Vector3i in cells:
		var set_: Array = cells[c]
		var center := Vector3.ZERO
		for t: Transform3D in set_: center += t.origin
		center /= float(set_.size())
		for l in ranges.size():
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = kinds[c.y][l]
			mm.instance_count = set_.size()
			for i in set_.size():
				var t: Transform3D = set_[i]
				t.origin -= center
				mm.set_instance_transform(i,t)
			var node := MultiMeshInstance3D.new()
			node.name = '%s_%d_%d_%d_l%d'%[id,c.x,c.y,c.z,l]
			node.multimesh = mm
			node.position = center
			node.material_override = skin
			node.layers = 1 if reflecting else 4
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if reflecting and l<2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if l>0: node.visibility_range_begin = ranges[l-1]
			node.visibility_range_end = ranges[l]
			if reflecting:
				node.visibility_range_begin_margin = 1.5 if l>0 else 0.
				node.visibility_range_end_margin = 1.5
				node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			holder.add_child(node)
