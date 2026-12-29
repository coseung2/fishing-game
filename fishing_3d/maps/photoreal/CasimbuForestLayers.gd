extends RefCounted
## Opaque 3D foliage only; local seeds, no gameplay calls.
const Trees=preload('res://maps/photoreal/CasimbuTrees.gd')
const Bank=preload('res://maps/photoreal/BankTrunks.gd')
const Support=preload('res://maps/photoreal/CasimbuTurtleBody.gd')
const Stone=preload('res://maps/photoreal/WornStone.gd')
const EYE:=Vector3(17.3,2.22,0)
const T:=0.70020754
const ASPECT:=16.0/9.0
static func _basis()->Basis:
	return Basis.from_euler(Vector3(deg_to_rad(-5.7296),deg_to_rad(51.5662),0))
static func _ray(px:float,py:float,depth:float)->Vector3:
	return EYE+_basis()*Vector3((px/960.0-1.0)*T*ASPECT,(1.0-py/540.0)*T,-1.0)*depth
static func pixel(p:Vector3)->Vector2:
	var d:=_basis().inverse()*(p-EYE)
	return Vector2(960.0*(1.0+d.x/maxf(-d.z,.01)/(T*ASPECT)),540.0*(1.0-d.y/maxf(-d.z,.01)/T))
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
static func _foliage(world,seed_value:int,tall:bool,shrub:bool)->ArrayMesh:
	var done:Dictionary=world.get_meta(&'casimbu_far_foliage',{})
	var key:=Vector3i(seed_value,int(tall),int(shrub))
	if not done.has(key):
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,world.keep('far_foliage_%d_%d_%d'%[key.x,key.y,key.z],_foliage_arrays.bind(seed_value,tall,shrub)))
		done[key]=mesh
		world.set_meta(&'casimbu_far_foliage',done)
	return done[key]
static func _foliage_arrays(seed_value:int,tall:bool,shrub:bool)->Array:
	var rng:=RandomNumberGenerator.new()
	rng.seed=510827+seed_value
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sockets:Array=Trees.attachments(seed_value%4,tall)
	for a:Dictionary in sockets:
		var green:=Color('647c45').lerp(Color('a5ac68'),rng.randf_range(.0,.42)).darkened(rng.randf_range(.0,.22))
		for j in (10 if shrub else 5):
			var branch:Vector3=a.direction
			var direction:=branch.rotated(Vector3.UP,rng.randf_range(-1.90,1.90))+Vector3.UP*rng.randf_range(-.50,.72)
			var from:Vector3=a.position-branch*rng.randf_range(.0,.055)+Vector3(rng.randf_range(-.018,.018),rng.randf_range(-.025,.025),rng.randf_range(-.018,.018))
			_leaf(st,from,direction,rng.randf_range(.024,.052) if not shrub else rng.randf_range(.035,.068),green.lightened(rng.randf_range(.0,.10)))
	st.index()
	return st.commit_to_arrays()
static func _tree_batch(world,poses:Array,variant:int,tall:bool,shrub:bool,name_str:String)->void:
	if poses.is_empty():return
	var bark:Material=preload('res://maps/Fidelity.gd').scan_material('jolcham_oak_bark_01',.46,Color('b6a993'))
	if bark==null:
		var fallback:=StandardMaterial3D.new()
		fallback.albedo_color=Color('5d5041')
		fallback.roughness=.94
		bark=fallback
	var stem:MultiMeshInstance3D=world.batch(Trees._wood(variant,tall,3,world),poses,bark)
	stem.name=name_str+'_wood'
	stem.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var leaves:MultiMeshInstance3D=world.batch(_foliage(world,variant,tall,shrub),poses,Bank._foliage(world,1.0,Color.WHITE,'oak_leaf_color.webp'))
	leaves.name=name_str+'_leaf'
	leaves.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for node in [stem,leaves]:
		node.set_meta('casimbu_forest_layer',true)
		node.set_meta('new_poses',poses.duplicate())
static func _support(world,outer,x:float,z:float)->float:
	return float(outer.support_y(world,x,z)) if outer!=null else float(world.drawn_height(x,z))
static func far_layers(world,outer)->void:
	if not world.scanned or outer==null:return
	var rng:=RandomNumberGenerator.new();rng.seed=8219063
	var lines:Array=[[],[]];var emergent:Array=[]
	for layer in 2:
		for i in 24:
			var px:float=1230.+i*(385./23.)+rng.randf_range(-10.,10.)
			var py:float=(420. if layer==0 else 374.)+23.*sin(i*.44+layer*1.9)+rng.randf_range(-9.,9.)
			var best:=INF;var chosen:=Transform3D()
			for depth in range(68+layer*25,128+layer*38,2):
				var top:=_ray(px,py,float(depth));var x:=top.x;var z:=top.z
				var d:float=world.shore(x,z)
				if d<1.2 or Vector2(x,z).length()<76. or not outer.has_surface(x,z):continue
				var y:=_support(world,outer,x,z)-.18
				var h:=top.y-y
				if h<2.5 or h>19.0:continue
				var score:=absf(h-(8. if layer==0 else 11.5))+absf(float(depth)-(87.+layer*35))*.10
				if score<best:
					best=score
					chosen=Transform3D(Basis.IDENTITY.scaled(Vector3(h*1.35,h,h*1.35)),Vector3(x,y,z))
			if not is_finite(best):continue
			chosen.basis=Basis(Vector3.UP,rng.randf()*TAU)*chosen.basis
			if not lines[layer].is_empty() and chosen.origin.distance_to(lines[layer][-1].origin)<1.85:continue
			lines[layer].append(chosen)
	for layer in 2:
		for variant in 4:
			var group:Array=[]
			for i in range(variant,lines[layer].size(),4):group.append(lines[layer][i])
			_tree_batch(world,group,variant,false,false,'CasimbuFarRidge_%d_%d'%[layer,variant])
	for i in 8:
		var px:float=1245.+i*(355./7.)+rng.randf_range(-13.,13.)
		var best:=INF;var chosen:=Transform3D()
		for depth in range(100,149,3):
			var q:=_ray(px,390.,float(depth))
			if float(world.shore(q.x,q.z))<5.5 or not outer.has_surface(q.x,q.z):continue
			var y:=_support(world,outer,q.x,q.z)-.2
			var h:=14.*(1.4+.4*float(i%5)/4.)
			var p:=Vector3(q.x,y,q.z)
			var tip:=pixel(p+Vector3.UP*h)
			if tip.y<15. or tip.y>465.:continue
			if emergent.any(func(e):return e.origin.distance_to(p)<5.5):continue
			var score:=absf(float(depth)-128.)+absf(tip.y-270.)*.055
			if score<best:
				best=score
				chosen=Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(h*1.25,h,h*1.25)),p)
		if is_finite(best):emergent.append(chosen)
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
