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

## Two boulder scans (tools/blender/granite_boulders.py), a metre across with
## their foot at y = 0, and the granite that dresses each.
static var _scans:Array=[]
static func scans()->Array:
	if _scans.is_empty():
		var it:Node=load('res://assets/photoreal/boulders/granite_boulders.glb').instantiate()
		for o:MeshInstance3D in it.find_children('*','MeshInstance3D',true,false):
			var id:='04' if String(o.name).contains('04') else '06'
			var mats:=[]
			for tone:float in [.82,1.0,1.16]:
				var m:=ShaderMaterial.new()
				m.shader=load('res://maps/photoreal/harbour/HarbourGranite.gdshader')
				for kind:Array in [['albedo_map','diff'],['normal_map','nor'],['arm_map','arm']]: m.set_shader_parameter(kind[0],load('res://assets/photoreal/boulders/boulder_%s_%s.webp'%[id,kind[1]]))
				m.set_shader_parameter('tone',tone)
				mats.append(m)
			_scans.append([o.mesh,mats,o.mesh.get_aabb()])
		it.free()
	return _scans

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
		var node:=MeshInstance3D.new()
		var scan:Array=scans()[0 if k==0 or rng.randf()<.55 else 1]
		var box:AABB=scan[2]
		var tall:=span*rng.randf_range(.50,.78)
		var laid:=Basis(Vector3(rng.randf()-.5,0,rng.randf()-.5).normalized(),rng.randf_range(.0,.30))*pose.basis
		node.mesh=scan[0];node.material_override=scan[1][rng.randi()%3]
		# Bedded a quarter deep, never perched.
		node.transform=Transform3D(laid.scaled_local(Vector3(span/box.size.x*1.08,tall/box.size.y,span*rng.randf_range(.72,1.0)/box.size.z)),Vector3(p.x,bed-tall*rng.randf_range(.18,.34),p.y))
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

## Three low reefs that run out of the sand into the sea: scanned boulders
## pressed flat and leaning on one another, the great ones in the middle and
## broken ones round them. The stone is one dark scan, so what lies together
## reads as one rock.
const LOOSE:=[preload('res://assets/photoreal/nature/slab_moss.glb'),preload('res://assets/photoreal/nature/boulder_wet.glb'),preload('res://assets/photoreal/nature/boulder_moss.glb')]

static func _mesh_of(scene:PackedScene)->Mesh:
	var it:Node=scene.instantiate()
	var mesh:Mesh=(it if it is MeshInstance3D else it.find_children('*','MeshInstance3D',true,false)[0]).mesh
	it.free()
	return mesh

static func crest_groups(world,occupied:Array)->Dictionary:
	var mat:Material=load('res://maps/Fidelity.gd').wet_scan_material('seaside_rock',.62,Color(.46,.42,.37),0.,.34,.62,.35)
	# Damp, not lacquered, and dull where it is always under.
	if mat is ShaderMaterial:mat.set_shader_parameter('canopy',.85)
	var loose:=[scans()[0][0],scans()[1][0],scans()[0][0]]
	var stones:=0
	for gi in 3:
		var rng:=RandomNumberGenerator.new();rng.seed=991271+gi*5309
		var x:=lerpf(-92.,-22.,(gi+rng.randf_range(.3,.7))/3.)
		# Its line runs out from the edge of the water, a little along the shore.
		var at:=Vector2(x,float(world.zs(x))-rng.randf_range(1.8,2.6))
		var run:=Vector2(rng.randf_range(.75,1.)*(1. if gi%2 else -1.),-rng.randf_range(.25,.55)).normalized()
		occupied.append(Vector3(at.x,at.y,5.5))
		for k in 46:
			var big:=k<9
			var along:=rng.randf_range(-5.2,5.2) if big else rng.randfn(0.,4.)
			var off:=rng.randfn(0.,.75 if big else 1.7)
			var p:=at+run*along+run.orthogonal()*off
			if p.y>float(world.zs(p.x))+.9:continue
			var mesh:Mesh=loose[rng.randi()%(2 if big else 3)]
			var b:=mesh.get_aabb()
			var across:=rng.randf_range(2.4,4.4)*(1.-.07*absf(along)) if big else lerpf(.3,1.5,pow(rng.randf(),1.8))
			var high:=across*(rng.randf_range(.34,.50) if big else rng.randf_range(.45,.75))
			var turned:=Basis.from_euler(Vector3(rng.randf_range(-.22,.22),rng.randf()*TAU,rng.randf_range(-.22,.22)))
			var how:=Transform3D(turned.scaled_local(Vector3(across/b.size.x,high/b.size.y,across*rng.randf_range(.6,.95)/b.size.z)),Vector3(p.x,0.,p.y))
			how.origin.y=maxf(float(world.drawn_height(p.x,p.y)),-.55)-b.position.y*high/b.size.y-high*rng.randf_range(.16,.34)
			var node:=MeshInstance3D.new()
			node.mesh=mesh;node.transform=how;node.material_override=scans()[1 if mesh==scans()[1][0] else 0][1][rng.randi()%3]
			node.name='SolbaramReefStone_%d_%d'%[gi,k]
			world.add_child(node);stones+=1
	var report:={'groups':3,'stones':stones,'seed':991271}
	world.set_meta('solbaram_beach_crests',report);return report
