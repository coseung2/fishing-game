extends RefCounted
## Casimbu rocky-island pioneer shrubs only; original island stones, snags,
## physics, gameplay RNG and water untouched. Flood-combed rheophyte clumps:
## two branch specimens of the scanned shrub the river banks already grow
## (shrub_02: narrow willow leaves, alpha cut), laid downstream and drawn as
## MultiMeshes, on roots that follow the rock. All dimensions in metres.
const Stone=preload("res://maps/photoreal/WornStone.gd")
const Support=preload("res://maps/photoreal/CasimbuTurtleBody.gd")
const Fidelity=preload("res://maps/Fidelity.gd")
const Cover=preload("res://maps/photoreal/ScanCover.gd")
const CELL:=.30
const SPECIES:=["Myrciaria floribunda","Couepia cataractae","Eugenia patens"]
## Geometry from the plant scenery() loads; leaf colour with its alpha and the
## relief from the understory's copy of the same scan (same UVs).
const MODEL:="res://assets/models/shrub_02.glb"
const SCAN:="res://assets/photoreal/understory/shrub_02_"
## The model holds four specimens side by side along x, apart at these.
const CUTS:=[-.66,.70,2.73]
## The wide low fan and the small spray: file counts 1,573 and 858 vertices.
const BOUGHS:=[2,3]
## Which of the two each shrub is made of: 5,720 vertices a shrub in
## the file, 6,434 once imported.
const CLUMP:=[0,0,1,1,1]
## The river runs toward +z (the falls are upstream, at FALL_Z).
const DOWNSTREAM:=Vector3(0.,0.,1.)

static func support_sets(world,rocks:Array)->Array:
	var forms:Array=[]
	for k in 6:forms.append(Stone.of(k))
	var result:=[]
	for island in 4:
		var triangles:=PackedVector3Array()
		for j in 26:
			var k:=island*26+j
			var xf:Transform3D=world.seated([Stone.lie(rocks[k])])[0]
			Support._append_triangles(triangles,forms[k%6],xf)
		result.append(triangles)
	return result

static func _index(tri:PackedVector3Array)->Dictionary:
	var grid:={}
	for i in range(0,tri.size(),3):
		var a:=tri[i];var b:=tri[i+1];var c:=tri[i+2]
		var x0:=floori(minf(a.x,minf(b.x,c.x))/CELL)
		var x1:=floori(maxf(a.x,maxf(b.x,c.x))/CELL)
		var z0:=floori(minf(a.z,minf(b.z,c.z))/CELL)
		var z1:=floori(maxf(a.z,maxf(b.z,c.z))/CELL)
		for x in range(x0,x1+1):
			for z in range(z0,z1+1):
				var key:=Vector2i(x,z)
				var row:PackedVector3Array=grid.get(key,PackedVector3Array())
				row.append(a);row.append(b);row.append(c);grid[key]=row
	return grid

static func _height(grid:Dictionary,x:float,z:float)->float:
	return Support.height_at(grid.get(Vector2i(floori(x/CELL),floori(z/CELL)),PackedVector3Array()),x,z)

## Root centreline follows exact rendered rock surface at each station.
## Contact stations partly embed; the terminal tip disappears into the
## crevice. Never bridge a wet hole or stand on invented ground.
static func _roots(grid:Dictionary,p:Vector3,phase:float)->Array:
	var roots:=[]
	for k in 8:
		var a:=phase+k*TAU/8.
		var d:=Vector3(cos(a),0.,sin(a))
		var path:=PackedVector3Array([p+Vector3.UP*.012])
		var heights:Array[float]=[p.y]
		var last:=p.y
		for j in range(1,7):
			var radius:=.065*j
			var q:=p+d*radius+Vector3(-d.z,0.,d.x)*.027*sin(j*.9+k)
			var h:=_height(grid,q.x,q.z)
			if not is_finite(h) or h<.083 or absf(h-last)>.13:break
			q.y=h+.008
			var mid:=path[path.size()-1].lerp(q,.5)
			var mh:=_height(grid,mid.x,mid.z)
			if not is_finite(mh) or mh<.083 or absf(mid.y-mh)>.023:break
			path.append(q);heights.append(h);last=h
		if path.size()>=4:
			# Terminal root merges into actual stone crevice.
			var v:=path[path.size()-1];v.y=heights.back()-.014;path[path.size()-1]=v
			roots.append({"path":path,"heights":heights})
		if roots.size()>=5:break
	return roots

static func placements(world,rocks:Array,shrubs:Array)->Dictionary:
	var supports:=support_sets(world,rocks)
	var grids:=[]
	for tri:PackedVector3Array in supports:grids.append(_index(tri))
	var selected:Array[Vector3]=[]
	var records:=[]
	for i in shrubs.size():
		var old:Transform3D=shrubs[i]
		var island:=floori(float(i)/7.)
		var grid:Dictionary=grids[island]
		var rng:=RandomNumberGenerator.new();rng.seed=9927316+i*9173
		var phase:=rng.randf()*TAU
		var best:=INF;var root:=Vector3.ZERO;var paths:=[]
		# Same source-centred neighbourhood as original plant layer;
		# support/crevice quality rather than a camera-facing location.
		for k in 30:
			var a:=float(k)*2.399963
			var r:=.055+1.18*float(k)/29.
			var q:=old.origin+Vector3(cos(a)*r,0.,sin(a)*r)
			var y:=_height(grid,q.x,q.z)
			if not is_finite(y) or y<.145 or y>1.25:continue
			q.y=y
			if selected.any(func(s):return Vector2(s.x,s.z).distance_to(Vector2(q.x,q.z))<.58):continue
			var found:=_roots(grid,q,phase)
			if found.size()<3:continue
			var ny:=_height(grid,q.x+.16,q.z)
			var relief:=absf(y-ny) if is_finite(ny) else .22
			var score:=r*.42+absf(y-.40)*.52-minf(relief,.25)*.48-.027*found.size()
			if score<best:best=score;root=q;paths=found
		if not is_finite(best):continue
		var species:=0 if i%5<3 else (1 if i%5==3 else 2)
		var h:float=rng.randf_range([1.18,1.62,1.32][species],[1.87,2.55,2.25][species])
		records.append({"id":i,"island":island,"origin":root,"species":species,"height":h,"phase":phase,"root_paths":paths,"source_origin":old.origin})
		selected.append(root)
	return {"records":records,"supports":supports,"grids":grids}

static func _surface()->SurfaceTool:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);return st
static func _put(st:SurfaceTool,p:Vector3,n:Vector3,uv:Vector2,c:Color)->void:
	st.set_normal(n);st.set_uv(uv);st.set_color(c);st.add_vertex(p)

## Tapered closed branch loft. All vertices use actual shape normals;
## root and branch tips are solid caps, not open pipes.
static func _tube(st:SurfaceTool,path:PackedVector3Array,radii:Array,sides:int,col:Color)->void:
	var rows:Array[PackedVector3Array]=[];var ns:Array[PackedVector3Array]=[]
	var old:=Vector3.RIGHT;var run:=0.;var distances:=[]
	for i in path.size():
		if i>0:run+=path[i].distance_to(path[i-1])
		distances.append(run)
		var axis:=(path[mini(i+1,path.size()-1)]-path[maxi(i-1,0)]).normalized()
		var u:=old-axis*old.dot(axis)
		if u.length_squared()<1.e-7:u=axis.cross(Vector3.RIGHT if absf(axis.x)<.9 else Vector3.UP)
		u=u.normalized();old=u
		var v:=axis.cross(u)
		var row:=PackedVector3Array();var rn:=PackedVector3Array()
		for j in sides:
			var a:=TAU*j/sides;var n:=u*cos(a)+v*sin(a)
			row.append(path[i]+n*float(radii[i])*(1.+.055*sin(a*3.+i*.8)));rn.append(n)
		rows.append(row);ns.append(rn)
	for i in rows.size():
		for j in sides:
			var around:=rows[i][(j+1)%sides]-rows[i][posmod(j-1,sides)]
			var along:=rows[mini(i+1,rows.size()-1)][j]-rows[maxi(i-1,0)][j]
			var n:=around.cross(along).normalized()
			if n.length_squared()>.5:ns[i][j]=n
	for i in rows.size()-1:
		for j in sides:
			for c:int in [0,2,1,1,2,3]:
				var row:=i+(c>>1);var k:=j+(c&1)
				_put(st,rows[row][k%sides],ns[row][k%sides],Vector2(TAU*float(k)/sides*float(radii[row]),distances[row]),col)
	for e in [0,rows.size()-1]:
		var n:=(path[e]-path[1 if e==0 else e-1]).normalized()
		for j in sides:
			_put(st,path[e],n,Vector2(.5,.5),col)
			for k in ([j,(j+1)%sides] if e==0 else [(j+1)%sides,j]):
				_put(st,rows[e][k],n,Vector2(.5+.5*cos(k*TAU/sides),.5+.5*sin(k*TAU/sides)),col)

## One specimen cut out of the model, its stem base at the origin, with the
## vertex colours TreeScan reads (as tools/scenery/trees/understory.py paints
## them): r open to the sky, g how far up, b a number of its own.
static func _specimen(src:Array,which:int)->Dictionary:
	var at:PackedVector3Array=src[Mesh.ARRAY_VERTEX]
	var index:PackedInt32Array=src[Mesh.ARRAY_INDEX]
	var normals:PackedVector3Array=src[Mesh.ARRAY_NORMAL]
	var uvs:PackedVector2Array=src[Mesh.ARRAY_TEX_UV]
	var tangents:PackedFloat32Array=src[Mesh.ARRAY_TANGENT]
	var moved:={};var used:=PackedInt32Array();var ix:=PackedInt32Array()
	for i in range(0,index.size(),3):
		var x:=(at[index[i]].x+at[index[i+1]].x+at[index[i+2]].x)/3.
		var k:=0
		for cut:float in CUTS:
			if x>cut:k+=1
		if k!=which:continue
		for j in 3:
			var from:=index[i+j]
			if not moved.has(from):
				moved[from]=used.size();used.append(from)
			ix.append(moved[from])
	var low:=INF;var top:=0.
	for from in used:
		low=minf(low,at[from].y);top=maxf(top,at[from].y)
	var base:=Vector3.ZERO;var count:=0
	for from in used:
		if at[from].y<low+.06:
			base+=at[from];count+=1
	base/=float(maxi(1,count));base.y=0.
	var wide:=.01
	for from in used:wide=maxf(wide,Vector2(at[from].x-base.x,at[from].z-base.z).length())
	var p:=PackedVector3Array();var n:=PackedVector3Array();var uv:=PackedVector2Array()
	var t:=PackedFloat32Array();var c:=PackedColorArray()
	for from in used:
		var q:=at[from]-base
		var h:=clampf(q.y/top,0.,1.)
		var r:=Vector2(q.x,q.z).length()/wide
		var own:=sin(q.x*41.+q.z*57.)*43758.5453
		p.append(q)
		# Lit as one soft clump: normals lean up and outward.
		var out:=Vector3(q.x,top*.35,q.z).normalized()
		n.append((normals[from]*.55+(out*.45+Vector3.UP*.55)*.45).normalized())
		uv.append(uvs[from])
		for j in 4:t.append(tangents[from*4+j])
		c.append(Color(.45+.55*minf(1.,h*.8+r*.55),h,(own-floorf(own))*.6+.2,1.))
	var arrays:=[];arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=p;arrays[Mesh.ARRAY_NORMAL]=n;arrays[Mesh.ARRAY_TANGENT]=t
	arrays[Mesh.ARRAY_TEX_UV]=uv;arrays[Mesh.ARRAY_COLOR]=c;arrays[Mesh.ARRAY_INDEX]=ix
	return {"arrays":arrays,"tall":top}

static func specimens()->Array:
	var scene:=Cover.own_scene(MODEL)
	var node:MeshInstance3D=scene.find_children("*","MeshInstance3D",true,false)[0]
	var src:Array=node.mesh.surface_get_arrays(0)
	scene.free()
	var out:=[]
	for which:int in BOUGHS:out.append(_specimen(src,which))
	return out

## Where one shrub's boughs stand: [[form, transform about `offset`], ...].
## Each is turned and sized on its own, then pressed down and combed
## downstream (a shear, so the base stays on the rock and nothing dips under).
static func boughs(rec:Dictionary,offset:Vector3)->Array:
	var rng:=RandomNumberGenerator.new();rng.seed=881347+int(rec.id)*7937
	var size:float=[1.15,1.45,1.30][int(rec.species)]*rng.randf_range(.90,1.10)
	var at:Vector3=rec.origin-offset-Vector3.UP*.015
	var out:=[]
	for j in CLUMP.size():
		var form:int=CLUMP[j]
		# The wide fan's long side lies along the current, either end first.
		var yaw:float=PI*.5+(PI if rng.randf()<.5 else 0.)+rng.randf_range(-.6,.6)
		var s:=size*rng.randf_range(.94,1.06)
		if form==1:
			yaw=float(rec.phase)+j*2.399963+rng.randf_range(-.5,.5)
			s*=rng.randf_range(.82,1.02)
		var flat:=rng.randf_range(.76,.92)
		var lean:=rng.randf_range(.25,.60)
		var comb:=Basis(Vector3.RIGHT,Vector3(0.,flat,0.)+DOWNSTREAM*lean,Vector3.BACK)
		var turned:=Basis(Vector3.UP,yaw).scaled(Vector3.ONE*s)
		out.append([form,Transform3D(comb*turned,at)])
	return out

## Each island's roots and bough poses, and the two shared specimens.
## Draws on no shared stream: every shrub has its own seed.
static func _shapes(world,rocks:Array,shrubs:Array)->Dictionary:
	var records:Array=placements(world,rocks,shrubs).records
	var shared:=specimens()
	var made:=[]
	for island in 4:
		var wood:=_surface()
		var records_here:Array=records.filter(func(r):return r.island==island)
		if records_here.is_empty():continue
		var offset:=Vector3(records_here[0].origin.x,0.,records_here[0].origin.z)
		var poses:=BOUGHS.map(func(_k):return []);var measured:=[]
		for rec in records_here:
			var bark:Color=[Color("5f5949"),Color("574a3c"),Color("5e5342")][int(rec.species)]
			# Root radius tapers to a partly embedded tip on the rock.
			for item in rec.root_paths:
				var p:=PackedVector3Array()
				var rr:=[]
				for j in item.path.size():
					p.append(item.path[j]-offset)
					rr.append(lerpf(.024,.0038,float(j)/(item.path.size()-1)))
				_tube(wood,p,rr,5,bark)
			var top:=0.;var vertices:=0
			for pair in boughs(rec,offset):
				var form:Dictionary=shared[pair[0]]
				var xf:Transform3D=pair[1]
				poses[pair[0]].append(xf)
				for q:Vector3 in form.arrays[Mesh.ARRAY_VERTEX]:top=maxf(top,(xf*q).y+offset.y-rec.origin.y)
				vertices+=form.arrays[Mesh.ARRAY_VERTEX].size()
			measured.append({"id":rec.id,"island":rec.island,"species":SPECIES[int(rec.species)],"origin":rec.origin,
				"source_origin":rec.source_origin,"root_paths":rec.root_paths,"recipe":rec.duplicate(true),
				"roots":rec.root_paths.size(),"boughs":CLUMP.size(),"height":top,"vertices":vertices})
		wood.index();wood.generate_tangents()
		made.append({"island":island,"offset":offset,"stats":measured,"wood":wood.commit_to_arrays(),"poses":poses})
	return {"forms":shared,"islands":made}

## Dusty dark olive; wind from the place's shared gusts.
static func _leaves(world,tall:float)->ShaderMaterial:
	var m:=ShaderMaterial.new()
	m.shader=preload("res://maps/photoreal/TreeScan.gdshader")
	m.set_shader_parameter("colour",load(SCAN+"color.webp"))
	m.set_shader_parameter("relief",load(SCAN+"normal.webp"))
	m.set_shader_parameter("piece_height",tall)
	m.set_shader_parameter("stiffness",2.6)
	m.set_shader_parameter("bend",.22)
	m.set_shader_parameter("tint_a",Color("c3d8a4"))
	m.set_shader_parameter("tint_b",Color("a9bd86"))
	m.set_shader_parameter("gain",1.05)
	m.set_shader_parameter("season",.02)
	m.set_shader_parameter("stem",.7)
	return world.windy(m)

static func add(world,rocks:Array,shrubs:Array)->void:
	if not world.scanned:return
	var made:Dictionary=world.keep('crevice_shrubs',func()->Dictionary: return _shapes(world,rocks,shrubs))
	var bark:Material=Fidelity.scan_material('jolcham_oak_bark_01',.46,Color('8f8371'))
	if bark==null:
		var fallback:=StandardMaterial3D.new();fallback.albedo_color=Color('4d4336');fallback.roughness=.94;bark=fallback
	var meshes:=[];var skins:=[]
	for form:Dictionary in made.forms:
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,form.arrays)
		meshes.append(mesh);skins.append(_leaves(world,form.tall))
	var meta:=[]
	var roots:=[]
	for one:Dictionary in made.islands:
		for stats:Dictionary in one.stats:
			meta.append(stats);roots.append(stats.origin)
		var wood:=ArrayMesh.new()
		wood.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,one.wood)
		var nodes:Array=[world.draw_mesh(world,wood,one.offset,bark)]
		nodes[0].name="CasimbuCreviceShrub_%d_wood"%one.island
		for k in meshes.size():
			var poses:Array=one.poses[k]
			var mm:=MultiMesh.new()
			mm.transform_format=MultiMesh.TRANSFORM_3D
			mm.mesh=meshes[k]
			mm.instance_count=poses.size()
			for i in poses.size():mm.set_instance_transform(i,poses[i])
			var node:=MultiMeshInstance3D.new()
			node.multimesh=mm
			node.material_override=skins[k]
			node.position=one.offset
			node.name="CasimbuCreviceShrub_%d_bough%d"%[one.island,k]
			node.set_meta("new_poses",poses.duplicate())
			world.add_child(node)
			nodes.append(node)
		for node in nodes:
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.set_meta("casimbu_forest_layer",true)
	world.set_meta("casimbu_crevice_roots",roots)
	world.set_meta("casimbu_island_shrubs",meta)
	world.set_meta("casimbu_island_inputs",[rocks.duplicate(),shrubs.duplicate()])
