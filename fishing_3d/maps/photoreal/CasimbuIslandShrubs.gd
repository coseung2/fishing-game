extends RefCounted
## Casimbu rocky-island pioneer shrubs only; original island stones, snags,
## physics, gameplay RNG and water untouched. True closed branches, roots
## and individual leaves, batched per island. All dimensions in metres.
const Stone=preload("res://maps/photoreal/WornStone.gd")
const Support=preload("res://maps/photoreal/CasimbuTurtleBody.gd")
const Bank=preload("res://maps/photoreal/BankTrunks.gd")
const Fidelity=preload("res://maps/Fidelity.gd")
const CELL:=.30
const SPECIES:=["Myrciaria floribunda","Couepia cataractae","Eugenia patens"]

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
static func _finish(st:SurfaceTool,leaf_lod:=false)->ArrayMesh:
	st.index();st.generate_tangents()
	var m:=st.commit()
	if not leaf_lod:return m
	var a:=m.surface_get_arrays(0)
	var lod:=ArrayMesh.new()
	lod.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a,[],_lods(a[Mesh.ARRAY_INDEX]))
	return lod

## Each LOD retains entire eight-triangle closed leaves.
static func _lods(ix:PackedInt32Array)->Dictionary:
	var middle:=PackedInt32Array();var far:=PackedInt32Array()
	for i in range(0,ix.size(),24):
		var ordinal:=floori(float(i)/24.)
		if ordinal%3!=2:middle.append_array(ix.slice(i,i+24))
		if ordinal%3==0:far.append_array(ix.slice(i,i+24))
	return {0.035:middle,0.12:far}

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

static func _leaf_face(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,center:Vector3,col:Color,origin:Vector3,along:Vector3,side:Vector3,size:float,width:float)->void:
	var n:=(c-a).cross(b-a)
	if n.dot((a+b+c)/3.-center)<0.:
		var t:=b;b=c;c=t;n=-n
	n=n.normalized()
	for p in [a,b,c]:
		var d:Vector3=p-origin
		_put(st,p,n,Vector2(d.dot(side)/width+.5,d.dot(along)/size),col)

## Smooth only the two triangles of one side of one leaf skin. The
## shared diagonal is softened, but the central vein, outer contour and
## upper/lower volumes stay separate, without smoothing across them.
static func _leaf_sector(st:SurfaceTool,faces:Array,center:Vector3,col:Color,origin:Vector3,along:Vector3,side:Vector3,size:float,width:float)->void:
	var oriented:Array=[]
	var normals:Array[Vector3]=[]
	for f:Array in faces:
		var a:Vector3=f[0];var b:Vector3=f[1];var c:Vector3=f[2]
		var n:Vector3=(c-a).cross(b-a)
		if n.dot((a+b+c)/3.-center)<0.:
			var t:=b;b=c;c=t;n=-n
		oriented.append([a,b,c]);normals.append(n)
	var shared_normal:Vector3=(normals[0]+normals[1]).normalized()
	for i in 2:
		for p:Vector3 in oriented[i]:
			var d:Vector3=p-origin
			var n:Vector3=shared_normal if oriented[1-i].has(p) else normals[i].normalized()
			_put(st,p,n,Vector2(d.dot(side)/width+.5,d.dot(along)/size),col)

## A closed eight-face leaf volume, with a real raised midrib and
## curved tip. Per-leaf size and orientation, no quads/imposters.
static func _leaf(st:SurfaceTool,at:Vector3,dir:Vector3,length_m:float,width_ratio:float,col:Color,smooth:=true)->void:
	var d:=dir.normalized()
	var s:=d.cross(Vector3.UP).normalized()
	if s.length_squared()<.1:s=d.cross(Vector3.RIGHT).normalized()
	var n:=s.cross(d).normalized()
	var mid:=at+d*length_m*.46
	var half_width:=length_m*width_ratio*.5
	var left:=mid+s*half_width
	var right:=mid-s*half_width
	var tip:=at+d*length_m-Vector3.UP*length_m*.12
	var crest:=mid+n*length_m*.057
	var lower:=mid-n*length_m*.022
	var center:=(at+left+right+tip+crest+lower)/6.
	var upper_faces:=[[at,left,crest],[left,tip,crest],[tip,right,crest],[right,at,crest]]
	var lower_faces:=[[left,at,lower],[tip,left,lower],[right,tip,lower],[at,right,lower]]
	var lower_col:=col.lerp(Color("768258"),.17)
	if smooth:
		for pair in [upper_faces.slice(0,2),upper_faces.slice(2,4)]:
			_leaf_sector(st,pair,center,col,at,d,s,length_m,half_width*2.)
		for pair in [lower_faces.slice(0,2),lower_faces.slice(2,4)]:
			_leaf_sector(st,pair,center,lower_col,at,d,s,length_m,half_width*2.)
	else:
		for f in upper_faces:
			_leaf_face(st,f[0],f[1],f[2],center,col,at,d,s,length_m,half_width*2.)
		for f in lower_faces:
			_leaf_face(st,f[0],f[1],f[2],center,lower_col,at,d,s,length_m,half_width*2.)

static func _mid(a:Vector3,b:Vector3,f:float)->Vector3:return a.lerp(b,f)

static func plant(wood:SurfaceTool,leaves:SurfaceTool,rec:Dictionary,offset:Vector3,smooth:=true)->Dictionary:
	var rng:=RandomNumberGenerator.new();rng.seed=881347+int(rec.id)*7937
	var h:float=rec.height;var k:int=rec.species
	var root:Vector3=rec.origin-offset
	var bark:Color=[Color("736b58"),Color("6a5948"),Color("72634f")][k]
	var color:Color=[Color("48643c"),Color("53623b"),Color("425c38")][k]
	var count_roots:=0
	# Root radius tapers to a partly embedded tip. Actual contact
	# paths are retained as metadata for the independent fixture.
	for item in rec.root_paths:
		var p:=PackedVector3Array()
		var rr:=[]
		for j in item.path.size():
			p.append(item.path[j]-offset)
			rr.append(lerpf(.024,.0038,float(j)/(item.path.size()-1)))
		_tube(wood,p,rr,5,bark.darkened(.13));count_roots+=1
	var stem_count:int=[4,3,4][k]
	var stems:=[]
	for j in stem_count:
		var angle:float=rec.phase+j*TAU/stem_count+rng.randf_range(-.32,.32)
		var d:=Vector3(cos(angle),0.,sin(angle))
		var height:=h*rng.randf_range(.78,1.0)
		if j==0:height=h
		var base:=root+d*.020-Vector3.UP*.020
		var end:=root+d*(h*rng.randf_range(.15,.31))+Vector3(0.,height,h*.055)
		var p:=PackedVector3Array([base,root+d*h*.055+Vector3.UP*(height*.27),root+d*h*.14+Vector3.UP*(height*.57),end])
		_tube(wood,p,[.026 if k!=1 else .034,.019,.011,.003],7,bark)
		stems.append(p)
	var leaf_count:=0;var min_leaf:=INF;var max_leaf:=0.
	var top_y:=root.y;var footprint:=0.
	for j in 12:
		var stem:PackedVector3Array=stems[j%stem_count]
		var f:=rng.randf_range(.41,.93)
		var f2:=clampf((f-.27)/.30,0.,1.)
		var base:=stem[1].lerp(stem[2],f2) if f<.57 else stem[2].lerp(stem[3],(f-.57)/.43)
		var angle:float=rec.phase+j*2.399963+rng.randf_range(-.39,.39)
		var d:=Vector3(cos(angle),0.,sin(angle))
		var s:=Vector3(-d.z,0.,d.x)
		var reach:=h*rng.randf_range(.40 if k==0 else .43,.62 if k==0 else .68)*sqrt(maxf(.18,1.-f*f))
		var mid:=base+d*reach*.48+Vector3.UP*h*rng.randf_range(.015,.048)
		var tip:=base+d*reach+s*h*rng.randf_range(-.024,.024)+Vector3.UP*h*rng.randf_range(.028,.075)
		_tube(wood,PackedVector3Array([base,mid,tip]),[.014,.008,.0023],5,bark)
		for twig in 3:
			var frac:=.42+twig*.25
			var q:=base.lerp(mid,frac/.48) if frac<.48 else mid.lerp(tip,(frac-.48)/.52)
			var side:=1. if (twig+j)%2==0 else -1.
			var te:=q+d*(h*rng.randf_range(.09,.16))+s*side*h*rng.randf_range(.10 if k==0 else .12,.19 if k==0 else .21)+Vector3.UP*h*rng.randf_range(.03,.085)
			var tm:=q.lerp(te,.47)
			_tube(wood,PackedVector3Array([q,te]),[.0055,.0012],3,bark)
			var pairs:=21 if k==0 else 15
			for l in pairs:
				var u:=lerpf(.14,.98,float(l)/maxi(1,pairs-1))
				var pt:=q.lerp(tm,u/.47) if u<.47 else tm.lerp(te,(u-.47)/.53)
				var td:=(te-tm).normalized()
				var lateral:=td.cross(Vector3.UP).normalized()
				for sign_value:float in [-1.,1.]:
					var length_m:float=3.*rng.randf_range([.039,.078,.051][k],[.076,.123,.092][k])
					var width_ratio:float=rng.randf_range([.29,.36,.39][k],[.37,.47,.49][k])
					var way:=(td*rng.randf_range(.23,.62)+lateral*sign_value*rng.randf_range(.66,1.0)+Vector3.UP*rng.randf_range(-.32,.40)).normalized()
					var tone:=color.lerp(Color("73834c"),rng.randf_range(.0,.28)).darkened(rng.randf_range(0.,.12))
					_leaf(leaves,pt,way,length_m,width_ratio,tone,smooth)
					leaf_count+=1;min_leaf=minf(min_leaf,length_m);max_leaf=maxf(max_leaf,length_m)
					top_y=maxf(top_y,pt.y+maxf(0.,way.y)*length_m+.008)
					footprint=maxf(footprint,Vector2(pt.x-root.x,pt.z-root.z).length()+length_m)
	return {"id":rec.id,"species":SPECIES[k],"roots":count_roots,"leaves":leaf_count,"min_leaf":min_leaf,"max_leaf":max_leaf,"height":maxf(top_y-root.y,h),"footprint_radius":footprint}

## Each island's wood and leaf surfaces and what was measured of its shrubs.
## Draws on no shared stream: every shrub has its own seed.
static func _shapes(world,rocks:Array,shrubs:Array,smooth:=true)->Array:
	var records:Array=placements(world,rocks,shrubs).records
	var made:=[]
	for island in 4:
		var wood:=_surface();var leaves:=_surface()
		var records_here:Array=records.filter(func(r):return r.island==island)
		if records_here.is_empty():continue
		var offset:=Vector3(records_here[0].origin.x,0.,records_here[0].origin.z)
		var measured:=[]
		for rec in records_here:
			var stats:=plant(wood,leaves,rec,offset,smooth)
			stats["origin"]=rec.origin;stats["island"]=rec.island;stats["source_origin"]=rec.source_origin
			stats["root_paths"]=rec.root_paths;stats["recipe"]=rec.duplicate(true)
			measured.append(stats)
		wood.index();wood.generate_tangents()
		var green:=_finish(leaves).surface_get_arrays(0)
		made.append({"island":island,"offset":offset,"stats":measured,"wood":wood.commit_to_arrays(),"leaf":green,"lods":_lods(green[Mesh.ARRAY_INDEX])})
	return made

static func add(world,rocks:Array,shrubs:Array)->void:
	if not world.scanned:return
	var islands:Array=world.keep('crevice_shrubs',func()->Array: return _shapes(world,rocks,shrubs))
	var bark:Material=Fidelity.scan_material('jolcham_oak_bark_01',.46,Color('b1a38c'))
	if bark==null:
		var fallback:=StandardMaterial3D.new();fallback.albedo_color=Color('5d5141');fallback.roughness=.94;bark=fallback
	var leaf_mat:=Bank._foliage(world,2.5,Color.WHITE,'oak_leaf_color.webp')
	var meta:=[]
	var roots:=[]
	for one:Dictionary in islands:
		for stats:Dictionary in one.stats:
			meta.append(stats);roots.append(stats.origin)
		for q in [["wood",bark,{}],["leaf",leaf_mat,one.lods]]:
			var mesh:=ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,one[q[0]],[],q[2])
			var node:MeshInstance3D=world.draw_mesh(world,mesh,one.offset,q[1])
			node.name="CasimbuCreviceShrub_%d_%s"%[one.island,q[0]]
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.set_meta("casimbu_forest_layer",true)
	world.set_meta("casimbu_crevice_roots",roots)
	world.set_meta("casimbu_island_shrubs",meta)
	world.set_meta("casimbu_island_inputs",[rocks.duplicate(),shrubs.duplicate()])
