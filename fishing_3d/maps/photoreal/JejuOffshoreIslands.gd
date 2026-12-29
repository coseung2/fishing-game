extends RefCounted
## Only the three sea islands, not Hallasan/oreum, or any playable shore.
## Original Columns.island footprint and submerged rings; exposed rock is a
## fractured body (real mixed scale ledges), with sparse rooted scan trees.

const ROUND := 160
const RINGS := 44
const TREES := preload("res://maps/photoreal/ScanTrees.gd")
# Three clearly different profiles: a broad low twin-hump, a narrow steep
# spire, and a long low knolled ridge.
const ISLANDS := [
	[Vector3(-430,0,-560),96.0,58.0,11],
	[Vector3(300,0,-820),54.0,88.0,23],
	[Vector3(560,0,-470),96.0,42.0,37],
]
const MAX_TREE_TRIANGLES := 11600 # per island, all far mesh draws
const MAX_TALUS_TRIANGLES := 4000

static func _noise(seed_value: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.frequency = 1.0
	n.fractal_octaves = 5
	return n

static func _s(j: int) -> float:
	return pow(float(j) / RINGS, .62) * 1.06

static func _aspect(seed_value: int) -> Vector2:
	if seed_value == 11: return Vector2(1.50, .76)
	if seed_value == 23: return Vector2(.94, 1.08)
	return Vector2(1.64, .62)

## Extra summit masses so the three islands do not share one cone silhouette.
static func _peaks(q: Vector2, seed_value: int) -> float:
	if seed_value == 11:
		# Twin humps with a shallow saddle, broad and low.
		return .32*exp(-pow((q.x+.30)/.30,2.0)-pow((q.y-.04)/.42,2.0)) \
			+.26*exp(-pow((q.x-.34)/.28,2.0)-pow((q.y+.08)/.38,2.0))
	if seed_value == 23:
		# One off-centre steep spire with a low shoulder.
		return .58*exp(-pow((q.x+.16)/.25,2.0)-pow((q.y-.03)/.29,2.0)) \
			+.10*exp(-pow((q.x-.36)/.20,2.0)-pow((q.y+.16)/.24,2.0))
	# A long ridge of three small knolls.
	return .18*exp(-pow((q.x+.46)/.21,2.0)-pow((q.y-.06)/.28,2.0)) \
		+.15*exp(-pow((q.x+.06)/.19,2.0)-pow((q.y+.10)/.26,2.0)) \
		+.21*exp(-pow((q.x-.42)/.23,2.0)-pow((q.y-.02)/.27,2.0))

static func baseline(radius: float, height: float, seed_value: int) -> Array:
	# Same sampling and original footprint as Columns.island(sheer=1).
	var n := _noise(seed_value)
	var rows := []
	var aspect := _aspect(seed_value)
	for j in RINGS + 1:
		var row := PackedVector3Array()
		var s := _s(j)
		for i in ROUND:
			var a := TAU * i / ROUND
			var way := Vector2(cos(a), sin(a))
			var reach := radius * (1.0 + .55 * n.get_noise_2dv(way * 1.1) + .16 * n.get_noise_2dv(way * 4.0))
			var p := way * reach * s * aspect
			var crown := .46 + .50*cos(minf(s,1.0)*PI*.5) + .55*n.get_noise_2dv(p/radius*.9+Vector2(30,0)) + .1*n.get_noise_2dv(p/radius*6.0)
			var cliff := 1.0-smoothstep(.70+.34*n.get_noise_2dv(way*2.6+Vector2(9,9)),1.0,s)
			var peak := _peaks(p/radius,seed_value)*smoothstep(.05,.55,s)
			var leaf := n.get_noise_2dv(p/radius*22.0)*height*.030*cliff
			row.append(Vector3(p.x,height*clampf(crown+peak,0.0,1.45)*cliff+leaf-3.0*float(s>.99),p.y))
		rows.append(row)
	return rows

static func land_rows(radius: float, height: float, seed_value: int) -> Array:
	var rows := baseline(radius,height,seed_value)
	var n := _noise(seed_value+1773)
	# Exposed faces only. Preserve the last rings exactly so the sea crossing
	# and original reach remain unchanged. Horizontal strata terraces, worn
	# back in layers rather than fluted up and down the cliff.
	for j in range(1,RINGS):
		var s := _s(j)
		var before: PackedVector3Array = rows[j]
		var after := PackedVector3Array()
		for i in ROUND:
			var p := before[i]
			if s < .48 or s >= .965 or p.y < 2.8:
				after.append(p)
				continue
			var a := TAU * i / ROUND
			var way := Vector2(cos(a),sin(a))
			var cliff_weight := smoothstep(.48,.76,s)*(1.0-smoothstep(.91,.965,s))*smoothstep(2.8,8.0,p.y)
			# Beds dip obliquely around the cliff and wander in thickness, so
			# no unbroken horizontal stripe rings the island. Each bed steps
			# out or back as a whole, staggered sideways from the one below.
			var azimuth := atan2(way.y,way.x)
			var dip := 1.35*sin(azimuth + seed_value*.7) + .55*sin(azimuth*2.3 - seed_value*.4) + .30*azimuth
			var phase := (p.y/height)*4.9 + dip + .48*n.get_noise_2dv(way*3.1+Vector2(5,8)) + .16*n.get_noise_2dv(way*9.0+Vector2(1,2))
			var frac := fposmod(phase,1.0)
			var layer := floorf(phase) + smoothstep(.14,.42,frac)
			var bench := (layer-phase) * (height/4.9) * .78
			# Fracture beds are sheared diagonally and broken into irregular
			# blocks; a gully cuts down across them at the same slant.
			var layer_id := floorf(phase)
			var broken := n.get_noise_3d(way.x*4.2+way.y*2.6+layer_id*.9,way.y*4.2-way.x*2.6,p.y*.075+layer_id*2.1)
			var columns := n.get_noise_2dv(way*9.0+Vector2(layer_id*7.1+azimuth*1.4,layer_id*3.3))
			var gully := smoothstep(.56,.82,n.get_noise_3d(way.x*3.7+way.y*2.2+p.y*.020,p.y*.15,way.y*3.7-way.x*2.2-p.y*.012))
			broken -= gully * .85
			var radial_limit: float = minf(_s(j)-_s(j-1),_s(j+1)-_s(j))*radius*.50
			# Shelves poke out at the top of each ledge; risers sit back.
			var shelf := smoothstep(.05,.19,frac)*(1.0-smoothstep(.32,.62,frac))
			var bed_step := n.get_noise_2dv(Vector2(layer_id*11.3+seed_value,layer_id*4.9))
			var dx := (shelf*.72+bed_step*.20+columns*.05+broken*.10)*radial_limit*cliff_weight
			var elev := clampf((bench*.74 + broken*2.1 + columns*.34)*cliff_weight,-3.6,3.6)
			# Each bed is staggered sideways from the one below, so the old
			# vertical buttress flutes break into separate blocks.
			var stagger := n.get_noise_2dv(way*8.0+Vector2(layer_id*13.7,layer_id*5.3))
			var tangent := Vector2(-way.y,way.x) * stagger * 1.8 * cliff_weight
			after.append(p + Vector3(way.x*dx*1.25+tangent.x,elev,way.y*dx*.85+tangent.y))
		rows[j] = after
	return rows

static func faces(rows: Array) -> Array:
	var tris := []
	for i in ROUND:
		var k := (i+1)%ROUND
		tris.append([rows[0][0],rows[1][i],rows[1][k],false])
	for j in range(1,RINGS):
		for i in ROUND:
			var k := (i+1)%ROUND
			var a: Vector3 = rows[j][i]
			var b: Vector3 = rows[j+1][i]
			var c: Vector3 = rows[j+1][k]
			var d: Vector3 = rows[j][k]
			tris.append([a,b,c,false])
			tris.append([a,c,d,false])
	# Original waterline continues unchanged down to -3m. Bottom closure
	# stays entirely below water, only to make the mesh watertight.
	for i in ROUND:
		tris.append([Vector3(0,-3.0,0),rows[RINGS][(i+1)%ROUND],rows[RINGS][i],true])
	return tris

static func _normal(a:Vector3,b:Vector3,c:Vector3)->Vector3:
	return (c-a).cross(b-a).normalized() # Godot clockwise exterior

static func terrain_mesh(rows:Array, height:float, seed_value:int)->ArrayMesh:
	var n := _noise(seed_value+551)
	var tris := faces(rows)
	var sums := {}
	for f in tris:
		var normal := _normal(f[0],f[1],f[2])
		for p:Vector3 in [f[0],f[1],f[2]]:
			sums[p] = sums.get(p,Vector3.ZERO)+normal
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f in tris:
		var normal := _normal(f[0],f[1],f[2])
		for p:Vector3 in [f[0],f[1],f[2]]:
			var smooth_normal:Vector3 = sums[p].normalized()
			# Evergreen lies in horizontal bands and on gentler ledges, not in
			# every vertical buttress; soften cliff shading towards the
			# rounded mass instead of striping the whole height.
			var band := smoothstep(.42,.58, n.get_noise_3d(p.x*.025+7.0,p.y*.30,p.z*.025))
			var green := smoothstep(.55,.86,smooth_normal.y + .17*n.get_noise_2d(p.x*.1,p.z*.1))*smoothstep(7.0,height*.5,p.y)
			green *= .35+.65*band
			var shade_normal := normal.lerp(smooth_normal,maxf(green*.92,.55)).normalized()
			if f[3] or shade_normal.dot(normal)<.05: shade_normal=normal
			st.set_normal(shade_normal)
			st.set_color(Color(green,.5+.5*n.get_noise_3d(p.x*.12,p.y*.10,p.z*.12),1,1))
			st.add_vertex(p)
	return st.commit()

static func _inside_tri(p:Vector2,a:Vector3,b:Vector3,c:Vector3)->Variant:
	var x:=Vector2(a.x,a.z)
	var u:=Vector2(b.x,b.z)-x
	var v:=Vector2(c.x,c.z)-x
	var d:=p-x
	var den:=u.cross(v)
	if absf(den)<1e-8:return null
	var m:=d.cross(v)/den
	var k:=u.cross(d)/den
	if m < -.0001 or k < -.0001 or m+k > 1.0001:return null
	return a+(b-a)*m+(c-a)*k

static func support(rows:Array,xz:Vector2)->Variant:
	# Test sampled actual triangles. Candidate selection is offline/on load,
	# and ring/sector range bounds make ray search small.
	var a := fposmod(atan2(xz.y/.85,xz.x/1.25),TAU)
	var i0:=floori(a/TAU*ROUND)%ROUND
	for j in RINGS:
		for di in range(-14,15):
			var i:=posmod(i0+di,ROUND)
			var k:=(i+1)%ROUND
			var p:Variant
			if j==0:
				p=_inside_tri(xz,rows[0][0],rows[1][i],rows[1][k])
			else:
				p=_inside_tri(xz,rows[j][i],rows[j+1][i],rows[j+1][k])
				if p==null:p=_inside_tri(xz,rows[j][i],rows[j+1][k],rows[j][k])
			if p!=null:return p
	return null

static func tree_poses(rows:Array, seed_value:int)->Array:
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_value+39101
	var n:=_noise(seed_value+331)
	var out: Array=[]
	for attempt in 320:
		if out.size()>=46: break
		var j:=rng.randi_range(9,28)
		var i:=rng.randi_range(0,ROUND-1)
		var k:=(i+1)%ROUND
		var a:Vector3=rows[j][i]
		var b:Vector3=rows[j+1][i]
		var c:Vector3=rows[j+1][k]
		var p:=a*.25+b*.32+c*.43
		if _normal(a,b,c).y<.66 or p.y<11.0:continue
		if n.get_noise_2d(p.x*.055,p.z*.055)<-.17:continue
		var clear:=true
		for entry in out:
			if (entry[0] as Vector3).distance_to(p)<4.7:clear=false;break
		if not clear:continue
		var h:=rng.randf_range(3.1,8.5)
		# Wind-pruned coastal scan proxies rather than species verification.
		var yaw:=rng.randf()*TAU
		out.append([p,"pine_a" if rng.randi()%3==0 else "pine_b",h,yaw])
	return out

static func _rock(st:SurfaceTool,p:Vector3,r:float,h:float,yaw:float,rng:RandomNumberGenerator)->void:
	var count:=8
	var rings: Array=[]
	var widths: Array=[]
	for i in count: widths.append(rng.randf_range(.76,1.20))
	for j in 3:
		var ring:=PackedVector3Array()
		for i in count:
			var a:=yaw+i*TAU/count
			var d:float=r*widths[i]*[.82,1.0,.59][j]
			ring.append(p+Vector3(cos(a)*d,[-.50,.02,.65][j]*h+ rng.randf_range(-.08,.08)*h,sin(a)*d*.73))
		rings.append(ring)
	for j in 2:
		for i in count:
			var k:=(i+1)%count
			# Rings go from bottom to top, so orientation reverses land down-slope.
			_rock_face(st,rings[j][i],rings[j+1][k],rings[j+1][i])
			_rock_face(st,rings[j][i],rings[j][k],rings[j+1][k])
	for i in count:
		var k:=(i+1)%count
		_rock_face(st,p+Vector3(0,h*.66,0),rings[2][i],rings[2][k])
		_rock_face(st,p-Vector3(0,h*.52,0),rings[0][k],rings[0][i])

static func _rock_face(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3)->void:
	var n:=_normal(a,b,c)
	for p in [a,b,c]:
		st.set_normal(n)
		st.set_color(Color(0,.45,1,1))
		st.add_vertex(p)

static func talus(rows:Array,seed_value:int)->Dictionary:
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_value+39137
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stones:=0
	for attempt in 460:
		if stones>=112:break
		var j:=rng.randi_range(20,41)
		var i:=rng.randi_range(0,ROUND-1)
		var k:=(i+1)%ROUND
		var a:Vector3=rows[j][i]
		var b:Vector3=rows[j+1][i]
		var c:Vector3=rows[j+1][k]
		var p:=a*.30+b*.34+c*.36
		var up:=_normal(a,b,c).y
		if p.y<3.6 or up<.27 or up>.90:continue
		var radius:=rng.randf_range(.8,2.5)
		var h:=rng.randf_range(.75,2.2)
		# Talus lies in bands along the ledges, embedded in the parent slope.
		_rock(st,p-Vector3(0,h*.32,0),radius,h,rng.randf()*TAU,rng)
		stones+=1
	if stones==0:return {"mesh":null,"stones":0}
	return {"mesh":st.commit(),"stones":stones}

static func material()->ShaderMaterial:
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://maps/photoreal/JejuOffshoreIslands.gdshader")
	for p in ["rock","soil"]:
		var scan: String="seaside_rock" if p=="rock" else "forest_leaves_03"
		for pair in [["albedo","diff"],["normal","nor"],["arm","arm"]]:
			mat.set_shader_parameter(p+"_"+pair[0],load("res://assets/photoreal/"+scan+"_"+pair[1]+".webp"))
	return mat

static func _draw(parent:Node3D,mesh:Mesh,mat:Material,label:String)->MeshInstance3D:
	var instance:=MeshInstance3D.new()
	instance.name=label
	instance.mesh=mesh
	instance.material_override=mat
	instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance

static func triangles(mesh:Mesh)->int:
	var count:=0
	for i in mesh.get_surface_count():
		var a:=mesh.surface_get_arrays(i)
		count+= (a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX]!=null else a[Mesh.ARRAY_VERTEX].size())/3
	return count

## Seat the selected crowns once; the mesh and the existing triangle-budget
## submission still run on each build.
static func _seated_tree_poses(rows:Array,seed_value:int)->Array:
	var poses:=tree_poses(rows,seed_value)
	# Seat each chosen crown point on the deformed mesh under the same xz, so
	# displaced ledges cannot leave a root hovering over the surface.
	for entry:Array in poses:
		var root:Vector3=entry[0]
		var seated:Variant=support(rows,Vector2(root.x,root.z))
		if seated!=null: entry[0]=seated
	return poses

static func add(world:Node3D, at:Vector3, radius:float, height:float, seed_value:int, keep_layout:=Callable())->Node3D:
	var group:=Node3D.new()
	group.name="JejuOffshoreIsland_%d"%seed_value
	group.position=at
	world.add_child(group)
	var rows:=land_rows(radius,height,seed_value)
	var mat:=material()
	var land:=terrain_mesh(rows,height,seed_value)
	_draw(group,land,mat,"FracturedRockCrown")
	var slide:=talus(rows,seed_value)
	if slide.mesh!=null:_draw(group,slide.mesh,mat,"DetachedTalus")
	var batches:Dictionary={}
	var budget:=0
	var make_poses:=_seated_tree_poses.bind(rows,seed_value)
	var poses:Array=keep_layout.call("jeju_island_seated_trees_%d"%seed_value,make_poses) if keep_layout.is_valid() else make_poses.call()
	var actual: Array=[]
	for entry:Array in poses:
		var id:String=entry[1]
		if not batches.has(id):
			var lod:Array=TREES.meshes(world,id)
			var m:Mesh=lod[3]
			batches[id]={"mesh":m,"poses":[],"tris":triangles(m)}
		var batch:Dictionary=batches[id]
		if budget+batch.tris>MAX_TREE_TRIANGLES:continue
		var p:Vector3=entry[0]
		var metric:=float(entry[2])/TREES.height(id)
		var basis:=Basis(Vector3.UP,float(entry[3])).scaled(Vector3(metric*1.14,metric,metric*1.03))
		var transform:=Transform3D(basis,p-Vector3(0,.20,0))
		batch.poses.append(transform)
		actual.append([p,id,transform])
		budget+=batch.tris
	for id in batches:
		var batch:Dictionary=batches[id]
		if batch.poses.is_empty():continue
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=batch.mesh
		mm.instance_count=batch.poses.size()
		for i in mm.instance_count:mm.set_instance_transform(i,batch.poses[i])
		var instance:=MultiMeshInstance3D.new()
		instance.name="CrownScan_"+id
		instance.multimesh=mm
		instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		group.add_child(instance)
		instance.set_meta("island_tree_poses",batch.poses)
	group.set_meta("island_root_points",actual)
	group.set_meta("island_tree_triangles",budget)
	group.set_meta("island_talus_stones",slide.stones)
	return group
