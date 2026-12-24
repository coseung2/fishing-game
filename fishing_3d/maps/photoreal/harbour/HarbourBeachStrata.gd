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
static func crest_groups(world,occupied:Array)->Dictionary:
	# Cover the same west beach segment as the original ten stone clusters.
	# Stratified alongshore cells provide bounded density without any camera.
	const X_MIN:float=-100.
	const X_MAX:float=-14.
	const CELLS:int=3
	var groups:Array=[];var made:=0
	for gi in CELLS:
		var rng:=RandomNumberGenerator.new();rng.seed=991271+gi*5309
		var cell_min:=lerpf(X_MIN,X_MAX,float(gi)/CELLS)
		var cell_max:=lerpf(X_MIN,X_MAX,float(gi+1)/CELLS)
		var anchor_x:=rng.randf_range(cell_min+4.,cell_max-4.)
		var anchor_d:=rng.randf_range(2.4,3.1)
		var pockets:Array[Vector4]=[
			Vector4(rng.randf_range(-.6,.6),rng.randf_range(-.15,.15),rng.randf_range(3.1,3.4),rng.randf_range(.96,1.02)),
			Vector4(rng.randf_range(2.08,2.50),rng.randf_range(-.44,.42),rng.randf_range(2.0,2.2),rng.randf_range(.60,.72)),
			Vector4(rng.randf_range(-2.63,-2.30),rng.randf_range(.84,1.08),rng.randf_range(1.6,1.7),rng.randf_range(.49,.51))]
		var accepted:=0
		for k in pockets.size():
			var slot:Vector4=pockets[k]
			var span:float=slot.z;var radius:=span*.63
			for attempt in 32:
				var jitter:=Vector2.ZERO if attempt==0 else Vector2(rng.randf_range(-1.8,1.8),rng.randf_range(-.56,.72))
				var x:=anchor_x+slot.x+jitter.x;var d:=anchor_d+slot.y+jitter.y
				var p:=Vector2(x,float(world.zs(x))-d)
				if x<cell_min+radius or x>cell_max-radius or d<.75 or not _clear(p,radius,occupied):continue
				var foot:=_wet_foot(world,p,radius)
				if not foot.ok:continue
				var thick:=slot.w-float(foot.bed_min)+.14
				if thick>span*1.12:continue
				var size:=Vector3(span,thick,span*rng.randf_range(.70,.96))
				var center:=Vector3(p.x,slot.w-thick*.5,p.y)
				var pose:=Transform3D(Basis(Vector3.UP,rng.randf()*TAU),center)
				var key:int=12400+gi*1000+k*64+attempt
				var mesh:=boulder_mesh(world,pose,size,key,slot.w)
				var vertices:PackedVector3Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				var highest:=-INF;var buried:=INF;var good:=true
				for v:Vector3 in vertices:
					var wp:=pose*v;var bed:float=world.drawn_height(wp.x,wp.z)
					buried=minf(buried,wp.y-bed)
					highest=maxf(highest,wp.y)
					if bed> -float(world.wade)-.06 or wp.z>world.zs(wp.x)-.30:good=false;break
				if not good or buried>-.05 or absf(highest-slot.w)>.002:continue
				var material:=RockKit.stone_material(Color('555750').lerp(Color('686258'),rng.randf()),rng.randf_range(.18,.34),.10,.018,'seaside_rock',rng.randf_range(.72,.95))
				material.set_shader_parameter('mirror_level',0.);material.set_shader_parameter('barnacles',0.)
				var n:=MeshInstance3D.new();n.mesh=mesh;n.transform=pose;n.material_override=material
				n.name='SolbaramBeachCrest_%d_%d'%[gi,k]
				n.set_meta('crest_group',gi);n.set_meta('source_size',size);n.set_meta('source_seed',key);n.set_meta('crest_y',highest);n.set_meta('bed_min',foot.bed_min);n.set_meta('buried_m',buried)
				world.add_child(n);occupied.append(Vector3(p.x,p.y,radius))
				accepted+=1;made+=1;break
		groups.append(accepted)
	var report:={'groups':groups,'count':made,'seed':991271,'peak_range':[.49,1.02]}
	world.set_meta('solbaram_beach_crests',report);return report
