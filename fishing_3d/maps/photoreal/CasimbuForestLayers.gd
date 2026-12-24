extends RefCounted
## Opaque 3D foliage only; local seeds, no gameplay calls.
const Trees=preload('res://maps/photoreal/CasimbuTrees.gd')
const Bank=preload('res://maps/photoreal/BankTrunks.gd')
const Support=preload('res://maps/photoreal/CasimbuTurtleBody.gd')
const Stone=preload('res://maps/photoreal/WornStone.gd')
static func _tri(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,col:Color)->void:
	var n:=(c-a).cross(b-a).normalized()
	for p in [a,b,c]:
		st.set_normal(n);st.set_color(col);st.add_vertex(p)
static func _leaf(st:SurfaceTool,at:Vector3,dir:Vector3,len:float,col:Color)->void:
	var d:=dir.normalized()
	var s:=d.cross(Vector3.UP).normalized()
	if s.length_squared()<0.01:s=d.cross(Vector3.RIGHT).normalized()
	var n:=s.cross(d).normalized()
	var mid:=at+d*len*.47
	var l:=mid+s*len*.25
	var r:=mid-s*len*.25
	var tip:=at+d*len-Vector3.UP*len*.11
	var crest:=mid+n*len*.075
	var underside:=mid-n*len*.018
	for f in [[at,l,crest],[l,tip,crest],[tip,r,crest],[r,at,crest],[l,at,underside],[tip,l,underside],[r,tip,underside],[at,r,underside]]:
		_tri(st,f[0],f[1],f[2],col)
static func _foliage(seed_value:int,tall:bool,shrub:bool)->ArrayMesh:
	var rng:=RandomNumberGenerator.new()
	rng.seed=510827+seed_value
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sockets:Array=Trees.attachments(seed_value%4,tall)
	for a:Dictionary in sockets:
		var green:=Color('456238').lerp(Color('859455'),rng.randf_range(.0,.56)).darkened(rng.randf_range(.0,.20))
		for j in (10 if shrub else 5):
			var branch:Vector3=a.direction
			var direction:=branch.rotated(Vector3.UP,rng.randf_range(-1.48,1.48))+Vector3.UP*rng.randf_range(-.43,.42)
			var from:Vector3=a.position-branch*rng.randf_range(.0,.055)+Vector3(rng.randf_range(-.018,.018),rng.randf_range(-.025,.025),rng.randf_range(-.018,.018))
			_leaf(st,from,direction,rng.randf_range(.024,.052) if not shrub else rng.randf_range(.035,.068),green.lightened(rng.randf_range(.0,.10)))
	st.index()
	return st.commit()
static func _tree_batch(world,poses:Array,variant:int,tall:bool,shrub:bool,name_str:String)->void:
	if poses.is_empty():return
	var bark:Material=preload('res://maps/Fidelity.gd').scan_material('jolcham_oak_bark_01',.46,Color('b6a993'))
	if bark==null:
		var fallback:=StandardMaterial3D.new()
		fallback.albedo_color=Color('5d5041')
		fallback.roughness=.94
		bark=fallback
	var stem:MultiMeshInstance3D=world.batch(Trees._wood(variant,tall,3),poses,bark)
	stem.name=name_str+'_wood'
	stem.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var leaves:MultiMeshInstance3D=world.batch(_foliage(variant,tall,shrub),poses,Bank._foliage(world,1.0,Color.WHITE,'oak_leaf_color.webp'))
	leaves.name=name_str+'_leaf'
	leaves.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for node in [stem,leaves]:
		node.set_meta('casimbu_forest_layer',true)
		node.set_meta('new_poses',poses.duplicate())
static func _support(world,outer,x:float,z:float)->float:
	return float(outer.support_y(world,x,z)) if outer!=null else float(world.drawn_height(x,z))
## A world-space staggered gallery on both banks of the entire outer
## riparian belt. Terrain support, dry-bank distance, slope and spacing rule;
## no camera, pixel or target projection enters the recipe.
static func _outer_poses(world,outer,rng:RandomNumberGenerator,level:int,occupied:Array)->Array:
	var out:=[]
	var inner:float=[90.,119.,104.][level];var outer_r:float=[118.,157.,174.][level]
	var limit:int=[16,16,8][level]
	for bank_sign:float in [-1.,1.]:
		var bank:=0
		for attempt in 320:
			if bank>=limit/2:break
			var a:=rng.randf_range(-PI/2.,PI/2.)
			var radius:=sqrt(lerpf(inner*inner,outer_r*outer_r,rng.randf()))
			var x:=bank_sign*cos(a)*radius;var z:=sin(a)*radius
			var p:=Vector3(x,0.,z)
			if float(world.shore(x,z))<[3.,8.,12.][level] or not outer.has_surface(x,z):continue
			p.y=_support(world,outer,x,z)-.18
			if p.y<.8 or p.y>32.:continue
			var slope:=maxf(absf(_support(world,outer,x+1.5,z)-p.y-.18),absf(_support(world,outer,x,z+1.5)-p.y-.18))
			if slope>2.5:continue
			if occupied.any(func(q):return Vector2(q.x,q.z).distance_to(Vector2(x,z))<[8.,11.,13.][level]):continue
			var h:float=rng.randf_range([6.,9.,16.][level],[10.,14.,23.][level])
			var spread:=rng.randf_range(.93,1.28)
			var pose:=Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(h*spread,h,h*spread*rng.randf_range(.84,1.09))),p)
			out.append(pose);occupied.append(p);bank+=1
	return out

static func far_layers(world,outer)->void:
	if not world.scanned or outer==null:return
	var rng:=RandomNumberGenerator.new();rng.seed=8219063
	var occupied:Array=[]
	var lines:Array=[_outer_poses(world,outer,rng,0,occupied),_outer_poses(world,outer,rng,1,occupied)]
	var emergent:Array=_outer_poses(world,outer,rng,2,occupied)
	for layer in 2:
		for variant in 4:
			var group:Array=[]
			for i in range(variant,lines[layer].size(),4):group.append(lines[layer][i])
			_tree_batch(world,group,variant,false,false,'CasimbuFarRidge_%d_%d'%[layer,variant])
	for variant in 4:
		var group:Array=[]
		for i in range(variant,emergent.size(),4):group.append(emergent[i])
		_tree_batch(world,group,variant,true,false,'CasimbuFarEmergent_%d'%variant)
	var vines:=SurfaceTool.new();vines.begin(Mesh.PRIMITIVE_TRIANGLES)
	var strands:=0
	for i in range(0,lines[0].size(),2):
		var p:Transform3D=lines[0][i]
		var sockets:Array=Trees.attachments(i%4,false)
		var sorted:=sockets.duplicate()
		var side:float=signf(p.origin.x-world.cx(p.origin.z))
		sorted.sort_custom(func(a,b): return (p*a.position).x*side<(p*b.position).x*side)
		for j in mini(3,sorted.size()):
			var a:Vector3=p*sorted[j].position
			var h:=minf(4.7,p.basis.y.length()*.42)*rng.randf_range(.68,1.)
			var finish:=a+Vector3(-side*.85,-h,rng.randf_range(-.38,.38))
			finish.y=maxf(finish.y,_support(world,outer,finish.x,finish.z)+.24)
			if a.y-finish.y<.4:continue
			var previous:=a
			for k in range(1,8):
				var f:=float(k)/7.
				var q:=a.lerp(finish,f)+Vector3(sin(f*PI*2.5+j)*.11,0,cos(f*PI*1.8+j)*.09)*sin(PI*f)
				Bank._shoot(vines,previous,q,.022,Color('5e552d'))
				for l in 3:_leaf(vines,q,Vector3(-side*rng.randf_range(.2,.9),-.3,rng.randf_range(-.9,.9)),rng.randf_range(.15,.26),Color('6c884b').darkened(rng.randf_range(.0,.2)))
				previous=q
			strands+=1
	if strands>0:
		vines.index()
		var n:MeshInstance3D=world.draw_mesh(world,vines.commit(),Vector3.ZERO,Bank._foliage(world,400.,Color.WHITE,'oak_leaf_color.webp'))
		n.name='CasimbuFarVines';n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.set_meta('casimbu_forest_layer',true)
	world.set_meta('casimbu_far_layers',{'ridge_counts':[lines[0].size(),lines[1].size()],'emergents':emergent.size(),'vine_count':strands})
static func island_plants(world,rocks:Array,shrubs:Array)->void:
	if not world.scanned:return
	var rng:=RandomNumberGenerator.new();rng.seed=9927316
	var groups:Array=[[],[],[],[]];var supports:Array=[]
	for island in 4:
		var triangles:=PackedVector3Array()
		for j in 26:
			var k:=island*26+j
			var xf:Transform3D=world.seated([Stone.lie(rocks[k])])[0]
			Support._append_triangles(triangles,Stone.of(k%6),xf)
		supports.append(triangles)
	var selected:Array=[]
	for i in shrubs.size():
		var old:Transform3D=shrubs[i]
		var island:=floori(float(i)/7.)
		var tri:PackedVector3Array=supports[island]
		var best:=INF;var p:=Vector3.ZERO
		for k in 21:
			var a:=float(k)*2.399963;var r:=.10+.99*float(k)/20.
			var q:=old.origin+Vector3(cos(a)*r,0,sin(a)*r)
			var y:=Support.height_at(tri,q.x,q.z)
			if not is_finite(y) or y<.10 or y>1.25:continue
			q.y=y-.045
			if selected.any(func(s):return s.distance_to(q)<.55):continue
			var side_y:=Support.height_at(tri,q.x+.18,q.z)
			var relief:=absf(y-side_y) if is_finite(side_y) else .32
			var score:=r*.42+absf(y-.38)*.6-minf(relief,.35)*.45
			if score<best:best=score;p=q
		if not is_finite(best):continue
		var h:=rng.randf_range(.56,1.18);var s:=h*rng.randf_range(1.65,2.32)
		var xf:=Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(s,h,s)),p)
		groups[i%4].append(xf);selected.append(p)
	for variant in 4:_tree_batch(world,groups[variant],variant,false,true,'CasimbuCreviceShrub_%d'%variant)
	world.set_meta('casimbu_crevice_roots',selected)
