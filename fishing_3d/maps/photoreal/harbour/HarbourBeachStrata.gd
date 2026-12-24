extends RefCounted
const Mesher:=preload('res://assets/AquariumMeshes.gd')
const RockKit:=preload('res://maps/RockKit.gd')
## Irregular rounded wave-worked cobbles and boulders, not a repeating
## blocky bench. Every boulder is a closed mass with a bed-buried foot.

static func _emit(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,metric:Vector3)->void:
	var face:Vector3=(c-a).cross(b-a).normalized()
	for p:Vector3 in [a,b,c]:
		var radial:Vector3=(p/metric/metric).normalized()
		var norm:Vector3=face.lerp(radial,.42 if face.dot(radial)>.20 else .0).normalized()
		var axis:int=norm.abs().max_axis_index()
		var uv:=Vector2(p.z,p.y) if axis==0 else (Vector2(p.x,p.z) if axis==1 else Vector2(p.x,p.y))
		Mesher._vert(st,p,norm,uv)

static func boulder_mesh(world,pose:Transform3D,size:Vector3,seed_value:int,top_limit:float=.48)->ArrayMesh:
	var rng:=RandomNumberGenerator.new();rng.seed=seed_value*919+77
	var noise:=FastNoiseLite.new();noise.seed=seed_value;noise.frequency=1.;noise.fractal_octaves=2
	var count:int=20+(seed_value%4)*2
	var rows:Array=[]
	var phase:float=rng.randf()*TAU
	var lean:=Vector2(rng.randf_range(-.14,.14),rng.randf_range(-.16,.16))
	# Irregular rounded flanks, multiple ridges and narrow dome peak.
	var profile:Array[Vector2]=[Vector2(-.87,.29),Vector2(-.64,.69),Vector2(-.37,.87),Vector2(-.10,.99),Vector2(.24,.94),Vector2(.53,.77),Vector2(.77,.55),Vector2(.93,.26)]
	var rx:float=size.x*.43;var rz:float=size.z*.43;var ry:float=size.y*.5
	var metric:=Vector3(rx,ry,rz)
	for j in profile.size():
		var row:Array[Vector3]=[]
		var h:float=profile[j].x
		for i in count:
			var a:float=TAU*float(i)/count
			var q:float=a+.055*sin(a*3.+phase+j*.49)
			var r:float=profile[j].y*(1.+.095*sin(a*3.+phase)+.062*cos(a*5.+phase*1.7)+.065*noise.get_noise_2d(cos(a)*2.3+j*.79,sin(a)*2.3))
			var xx:float=(cos(q)*r+lean.x*h)*rx
			var zz:float=(sin(q)*r+lean.y*h)*rz
			var wp:=pose*Vector3(xx,0.,zz)
			var relief:float=(.085*sin(a*2.+phase+j*.6)+.055*noise.get_noise_2d(cos(a)*2.7+j,sin(a)*3.1))*ry*profile[j].y
			var yy:float=ry*h+relief
			if j==0:yy=minf(yy,float(world.drawn_height(wp.x,wp.z))-pose.origin.y-.055)
			yy=minf(yy,top_limit-pose.origin.y)
			row.append(Vector3(xx,yy,zz))
		rows.append(row)
	var low:=Vector3(-lean.x*rx,-ry,-lean.y*rz)
	var wp_low:=pose*low
	low.y=minf(low.y,float(world.drawn_height(wp_low.x,wp_low.z))-pose.origin.y-.10)
	var peak:=Vector3(lean.x*rx*.95,minf(ry,top_limit-pose.origin.y),lean.y*rz*.95)
	var st:=Mesher.surface()
	for i in count:
		var k:int=(i+1)%count
		_emit(st,low,rows[0][k],rows[0][i],metric)
		for j in rows.size()-1:
			_emit(st,rows[j][i],rows[j][k],rows[j+1][k],metric)
			_emit(st,rows[j][i],rows[j+1][k],rows[j+1][i],metric)
		_emit(st,peak,rows[-1][i],rows[-1][k],metric)
	return Mesher.finish(st)

static func cluster(world,x:float,off:float,wide:float,turned:float,group:int,occupied:Array)->void:
	var rng:=RandomNumberGenerator.new();rng.seed=887419+group*17209
	var amount:int=rng.randi_range(3,6)
	var cx:float=x+rng.randf_range(-1.2,1.2)
	var d0:float=clampf(off*.60+rng.randf_range(-.50,.55),.65,4.25)
	var cz:float=float(world.zs(cx))-d0
	var anchor:=Vector2(cx,cz)
	for k in amount:
		var accepted:=false
		var p:=Vector2.ZERO
		var span:float=clampf(wide*rng.randf_range(.52,.75),1.0,2.5) if k==0 else rng.randf_range(.36,1.32)
		if k==1:span=rng.randf_range(.85,1.75)
		var radius:float=span*.57
		for attempt in 16:
			var ang:float=turned+rng.randf()*TAU
			var gap:float=rng.randf_range(.10,.45) if k==0 else rng.randf_range(.58,2.80)
			p=anchor+Vector2(cos(ang)*gap,sin(ang)*gap*rng.randf_range(.65,1.25))
			if p.x>-13.0 or p.x<-104.0 or p.y>float(world.zs(p.x))-.35-radius:continue
			if p.y<float(world.zs(p.x))-6.5:continue
			var clear:=true
			for old:Vector3 in occupied:
				if p.distance_to(Vector2(old.x,old.y))<(radius+old.z)*.70:clear=false;break
			if not clear:continue
			accepted=true;break
		if not accepted:continue
		occupied.append(Vector3(p.x,p.y,radius))
		var thickness:float=span*rng.randf_range(.55,.91)
		var size:=Vector3(span,thickness,span*rng.randf_range(.58,.94))
		var bed:float=float(world.drawn_height(p.x,p.y))
		var center_y:float=minf(bed+thickness*rng.randf_range(.10,.24),.48-thickness*.5)
		var pose:=Transform3D(Basis(Vector3.UP,rng.randf()*TAU),Vector3(p.x,center_y,p.y))
		var key:int=9500+group*32+k
		var node:=MeshInstance3D.new();node.mesh=boulder_mesh(world,pose,size,key)
		# Sun energy4.6: modest charcoal base rather than bright pale cement.
		var color:=Color('494b48').lerp(Color('5a5850'),rng.randf())
		var material:=RockKit.stone_material(color,rng.randf_range(.12,.28),.12,.012,'seaside_rock',.88)
		material.set_shader_parameter('mirror_level',0.);material.set_shader_parameter('barnacles',0.)
		node.material_override=material;node.transform=pose
		node.name='SolbaramBeachBoulder_%02d_%d'%[group,k]
		node.set_meta('source_size',size);node.set_meta('source_seed',key);node.set_meta('beach_group',group);node.set_meta('source_anchor',Vector4(x,off,wide,turned));node.set_meta('embed_m',bed-center_y+size.y*.5)
		world.add_child(node)

## Additional far, low-tide stone crests. Independent seed, original
## boulders and physical shore remain untouched.
static func _wet_foot(world,p:Vector2,radius:float)->Dictionary:
	var bed:float=world.drawn_height(p.x,p.y)
	var top:=bed
	var ok:bool=bed<=-float(world.wade)-.06 and p.y<=world.zs(p.x)-.30
	for r:float in [.5,1.]:
		for i in 16:
			var q:=p+Vector2.from_angle(TAU*i/16.)*radius*r
			var h:float=world.drawn_height(q.x,q.y)
			bed=minf(bed,h);top=maxf(top,h)
			if h> -float(world.wade)-.06 or q.y>world.zs(q.x)-.30:ok=false
	return {'ok':ok,'bed_min':bed,'bed_max':top}
static func _clear(p:Vector2,radius:float,occupied:Array)->bool:
	for old:Vector3 in occupied:
		if p.distance_to(Vector2(old.x,old.y))<(radius+old.z)*.74:return false
	return true
# A fractured, tabular granite prism. Corresponding corners survive through
# the strata: true angular joint faces, thin recessed horizontal seams and
# a broad irregular summit, never a smooth radial dome.
static func _fractured(world,pose:Transform3D,span:Vector2,low:float,high:float,key:int)->ArrayMesh:
	var rng:=RandomNumberGenerator.new();rng.seed=key*919+77
	var ring:Array[Vector2]=[]
	var n:=8
	for i in n:
		var angle:=TAU*float(i)/n+rng.randf_range(-.13,.13)
		ring.append(Vector2(cos(angle)*span.x*.5,sin(angle)*span.y*.5)*rng.randf_range(.83,1.0))
	var lift:Array[float]=[]
	for i in n:lift.append(rng.randf_range(-.16,.12)*(high-low))
	# Chip each corner inward by a different amount. Two corners per old
	# vertex keep the existing conservative footprint and break planar slabs.
	var corners:=ring.duplicate()
	var old_lift:=lift.duplicate()
	ring.clear();lift.clear()
	for i in n:
		var prev:=(i+n-1)%n
		var next:=(i+1)%n
		var a:=rng.randf_range(.09,.30);var b:=rng.randf_range(.06,.24)
		ring.append(corners[i].lerp(corners[prev],a))
		ring.append(corners[i].lerp(corners[next],b))
		lift.append(lerpf(old_lift[i],old_lift[prev],a))
		lift.append(lerpf(old_lift[i],old_lift[next],b))
	n=ring.size()
	var rows:Array=[]
	for j in 8:
		var t:float=[0.,.12,.43,.46,.50,.81,.93,1.][j]
		var width:float=[.75,1.,.94,.87,.98,.91,.82,.70][j]
		var row:Array[Vector3]=[]
		for i in n:
			# A few corners lose extra material along one stratum, not an
			# all-over noisy normal. No outward displacement.
			var chipped:=1.-(.06+.07*absf(sin(float(key+i*17+j*11))))*float((i+j*3)%5==0)
			var point:=ring[i]*width*chipped+Vector2(.10*t*span.x,-.08*t*span.y)
			var y:float=lerpf(low,high,t)+lift[i]*t
			var wp:=pose*Vector3(point.x,0.,point.y)
			if j==0:y=minf(y,world.drawn_height(wp.x,wp.z)-pose.origin.y-.12)
			row.append(Vector3(point.x,y,point.y))
		rows.append(row)
	var st:=Mesher.surface()
	for i in n:
		var k:=(i+1)%n
		_flat(st,Vector3(0.,low-.18,0.),rows[0][k],rows[0][i])
		for j in rows.size()-1:
			_flat(st,rows[j][i],rows[j][k],rows[j+1][k])
			_flat(st,rows[j][i],rows[j+1][k],rows[j+1][i])
		_flat(st,Vector3(.10*span.x,high,-.08*span.y),rows[-1][i],rows[-1][k])
	return Mesher.finish(st)

static func _flat(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3)->void:
	var n:Vector3=(c-a).cross(b-a).normalized()
	var axis:int=n.abs().max_axis_index()
	for p:Vector3 in [a,b,c]:
		var uv:=Vector2(p.z,p.y) if axis==0 else (Vector2(p.x,p.z) if axis==1 else Vector2(p.x,p.y))
		Mesher._vert(st,p,n,uv)

static func _grant(world,p:Vector2,span:Vector2,rot:float,top:float,key:int)->Dictionary:
	var pose:=Transform3D(Basis(Vector3.UP,rot),Vector3(p.x,0.,p.y))
	# Grid sample including the entire conservative rectangular footprint.
	var bed_min:=INF
	for i in 13:
		for j in 13:
			var wp:=pose*Vector3(span.x*(i/12.-.5)*1.25,0.,span.y*(j/12.-.5)*1.25)
			var h:float=world.drawn_height(wp.x,wp.z)
			if h> -float(world.wade)-.06 or wp.z>world.zs(wp.x)-.30:return {}
			if wp.x< -103. or wp.x> -13.:return {}
			bed_min=minf(bed_min,h)
	var mesh:=_fractured(world,pose,span,bed_min-.15,top,key)
	var low:=INF;var high:=-INF
	for v:Vector3 in mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var wp:=pose*v;var h:float=world.drawn_height(wp.x,wp.z)
		if h> -float(world.wade)-.06 or wp.z>world.zs(wp.x)-.30:return {}
		low=minf(low,wp.y-h);high=maxf(high,wp.y)
	if low>-.10:return {}
	return {'pose':pose,'mesh':mesh,'span':span,'key':key,'high':high,'buried':low,'bed_min':bed_min}

# Scoped beach surface: direct bindings ensure the scan remains available
# under the headless test as well as Forward+.
static func _granite_material()->ShaderMaterial:
	var m:=ShaderMaterial.new()
	m.shader=preload('res://maps/photoreal/harbour/HarbourBeachGranite.gdshader')
	m.set_shader_parameter('scan_albedo',preload('res://assets/photoreal/seaside_rock_diff.webp'))
	m.set_shader_parameter('scan_normal',preload('res://assets/photoreal/seaside_rock_nor.webp'))
	m.set_shader_parameter('scan_arm',preload('res://assets/photoreal/seaside_rock_arm.webp'))
	return m

static func _plant_mass(world,piece:Dictionary,gi:int,k:int,mat:ShaderMaterial)->void:
	var node:=MeshInstance3D.new()
	node.mesh=piece.mesh;node.transform=piece.pose;node.material_override=mat
	node.name='SolbaramBeachCrest_%d_%d'%[gi,k]
	node.set_meta('crest_group',gi);node.set_meta('source_size',piece.span)
	node.set_meta('source_seed',piece.key);node.set_meta('crest_y',piece.high)
	node.set_meta('bed_min',piece.bed_min);node.set_meta('buried_m',piece.buried)
	world.add_child(node)

static func crest_groups(world,occupied:Array)->Dictionary:
	var groups:Array=[];var made:=0;var chips:=0
	# Alongshore cells are equal length, independent of any camera.
	for gi in 3:
		var rng:=RandomNumberGenerator.new();rng.seed=991271+gi*5309
		var lo:=lerpf(-100.,-14.,gi/3.)
		var hi:=lerpf(-100.,-14.,(gi+1)/3.)
		var pieces:Array=[];var centre:=Vector2.ZERO
		for attempt in 80:
			var x:=rng.randf_range(lo+4.8,hi-4.8)
			var d:=rng.randf_range(2.5,4.3)
			centre=Vector2(x,float(world.zs(x))-d)
			var yaw:=rng.randf_range(-.30,.30)
			var trial:Array=[]
			# Three touching but distinct strata, common strike; opposing joint
			# faces approach within a few centimetres, not repeated silhouettes.
			for k in 3:
				var p:=centre+Vector2([-2.35,0.,2.30][k],[-.10,.22,-.55][k]).rotated(-yaw)
				var span:=Vector2([2.65,3.25,2.68][k],rng.randf_range(1.5,2.15))
				var top:float=[rng.randf_range(1.,1.4),rng.randf_range(1.65,2.05),rng.randf_range(1.12,1.55)][k]
				var piece:=_grant(world,p,span,yaw+rng.randf_range(-.08,.08),top,12400+gi*1000+attempt*4+k)
				if piece.is_empty() or not _clear(p,span.length()*.43,occupied):break
				trial.append(piece)
			if trial.size()==3:pieces=trial;break
		if pieces.is_empty():groups.append(0);continue
		var mat:=_granite_material()
		for k in pieces.size():
			_plant_mass(world,pieces[k],gi,k,mat);made+=1
			var p:Vector3=pieces[k].pose.origin
			occupied.append(Vector3(p.x,p.z,1.25))
		groups.append(pieces.size())
		# Chip apron on the safe wet side; 20–60 cm graded fragments.
		for k in 35:
			var p:=centre+Vector2(rng.randf_range(-4.5,4.5),rng.randf_range(-2.7,1.5))
			var span:=Vector2(rng.randf_range(.20,.60),rng.randf_range(.18,.39))
			if not _clear(p,span.length()*.6,occupied):continue
			var bed:float=world.drawn_height(p.x,p.y)
			var piece:=_grant(world,p,span,rng.randf()*TAU,bed+span.x*.62,19000+gi*100+k)
			if piece.is_empty():continue
			_plant_mass(world,piece,gi,k+3,mat)
			var node:Node=world.get_child(world.get_child_count()-1)
			node.name='SolbaramBeachChip_%d_%d'%[gi,k]
			occupied.append(Vector3(p.x,p.y,span.length()*.6));chips+=1
	var report:={'groups':groups,'count':made,'chips':chips,'seed':991271}
	world.set_meta('solbaram_beach_crests',report);return report
