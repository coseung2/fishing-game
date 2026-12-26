extends RefCounted
## What the sea leaves on the sand: a line of torn kelp and eelgrass at the
## reach of the last tide, an older, drier one above it, bleached driftwood,
## shells and a lost float.
const Mesher:=preload('res://assets/AquariumMeshes.gd')
const Timber:=preload('res://maps/photoreal/Timber.gd')
const DockGear:=preload('res://maps/photoreal/harbour/HarbourDockGear.gd')
const FROM:=-106.0
const TO:=-9.0
const CHUNK:=16.0

## A heap of ribbons, some 90 cm across, its thickest part `high` metres up.
static func _heap(seed_value:int,blades:int,high:float,grass:float)->ArrayMesh:
	var rng:=RandomNumberGenerator.new();rng.seed=seed_value
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in blades:
		var eel:=rng.randf()<grass
		var long:=rng.randf_range(.40,1.0) if eel else rng.randf_range(.22,.75)
		var wide:=rng.randf_range(.0045,.008) if eel else rng.randf_range(.016,.050)
		var steps:=11 if eel else 9
		var way:=rng.randfn(0.0,.75)+(PI if rng.randf()<.5 else 0.0)
		var at:=Vector2(rng.randfn(0.0,.34),rng.randfn(0.0,.13))-Vector2(cos(way),sin(way))*long*.5
		var turn:=rng.randfn(0.0,.16)
		var phase:=rng.randf()*TAU
		var tone:=rng.randf()
		var base:=Color(.050,.052,.022).lerp(Color(.115,.105,.050),tone) if eel else Color(.026,.021,.010).lerp(Color(.084,.065,.028),tone*tone)
		var layer:=rng.randf()
		var last:=[]
		for k in steps+1:
			var t:=k/float(steps)
			way+=turn+rng.randfn(0.0,.13)
			at+=Vector2(cos(way),sin(way))*long/steps
			var mound:=high*exp(-(at.x*at.x*3.4+at.y*at.y*16.0))
			var y:=.004+mound*(.25+.75*layer)+.007*absf(sin(phase+t*(9.0 if eel else 15.0)))
			var half:=wide*(1.0-pow(absf(2.0*t-1.0),3.5)*.8)*(1.0 if eel else .72+.28*sin(phase+t*21.0))
			var side:=Vector3(-sin(way),.55*sin(phase+t*11.0),cos(way)).normalized()
			var mid:=Vector3(at.x,y,at.y)
			var row:=[mid-side*half,mid+Vector3(0,(.0 if eel else .004),0),mid+side*half]
			for q in 3: row[q].y=maxf(row[q].y,.002)
			if not last.is_empty():
				for q in 2:
					var shade:=base*(.80+.35*sin(phase+t*7.0+q)*.5+.2*t)
					for v:Vector3 in [last[q],row[q],row[q+1],last[q],row[q+1],last[q+1]]:
						st.set_color(Color(shade.r,shade.g,shade.b,1));st.add_vertex(v)
			last=row
	st.index();st.generate_normals()
	var mesh:=st.commit()
	return mesh

static func _shell()->ArrayMesh:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring:=func(k:int,r:float)->Vector3:
		var a:=lerpf(-1.25,1.25,k/14.0)
		var rib:=1.0+.035*(1 if k%2 else -1)
		return Vector3(sin(a)*r*rib,.34*sin(minf(r,1.0)*PI*.5+.0)*(1.0-r*r*.92)+.03,-.42+cos(a)*r*rib)
	for j in 4:
		for k in 14:
			var r0:=j/4.0;var r1:=(j+1)/4.0
			for v:Vector3 in [ring.call(k,r0),ring.call(k,r1),ring.call(k+1,r1),ring.call(k,r0),ring.call(k+1,r1),ring.call(k+1,r0)]:
				st.set_color(Color.WHITE.lerp(Color(.62,.50,.42),.5*r1*(k%2)));st.add_vertex(v)
	st.index();st.generate_normals()
	return st.commit()

static func _stuff(rough:float,spec:float,tint:=Color.WHITE,sea_lift:=false)->StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.vertex_color_use_as_albedo=true;m.albedo_color=tint
	m.roughness=rough;m.metallic_specular=spec;m.cull_mode=BaseMaterial3D.CULL_DISABLED
	if sea_lift:
		# Keep wet wrack from reading as black holes on the sand at night.
		m.emission_enabled=true;m.emission=Color(.085,.095,.055);m.emission_energy_multiplier=.42
	return m

static func _lie(world,x:float,z:float,yaw:float,size:Vector3)->Transform3D:
	var h:=float(world.drawn_height(x,z))
	var up:=Vector3(h-float(world.drawn_height(x+.3,z)),.3,h-float(world.drawn_height(x,z+.3))).normalized()
	var ahead:=up.cross(Vector3(sin(yaw),0,cos(yaw))).normalized()
	return Transform3D(Basis(ahead,up,ahead.cross(up)).scaled_local(size),Vector3(x,h,z))

static func _strew(world,name:String,mesh:Mesh,mat:Material,poses:Array,far:float)->void:
	var by:={}
	for t:Transform3D in poses:
		var c:=floori(t.origin.x/CHUNK)
		if not by.has(c):by[c]=[]
		by[c].append(t)
	for c:int in by:
		var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=mesh
		mm.instance_count=by[c].size()
		for i in by[c].size():mm.set_instance_transform(i,by[c][i])
		var o:=MultiMeshInstance3D.new();o.name='%s_%d'%[name,c];o.multimesh=mm;o.material_override=mat
		o.visibility_range_end=far;o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if far<40.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		world.add_child(o)

static func lay(world)->void:
	var rng:=RandomNumberGenerator.new();rng.seed=70411
	var drift:=FastNoiseLite.new();drift.seed=57;drift.frequency=.11
	var wet:=[[],[],[]];var dry:=[[],[]]
	var x:=FROM
	while x<TO:
		x+=rng.randf_range(.16,.42)
		var much:=drift.get_noise_2d(x,0.0)*.5+.5
		# The tide's line wanders with the cusps, thick in the bays and all but
		# gone on the horns.
		var line:=3.35+.75*sin(x*.33)+1.2*drift.get_noise_2d(x*1.7,40.0)
		if rng.randf()<smoothstep(.30,.62,much)*.95+.05:
			var size:=rng.randf_range(.55,1.25)*(.60+.9*much)
			var z:=float(world.zs(x))+line+rng.randfn(0.0,.16)
			wet[rng.randi()%3].append(_lie(world,x,z,rng.randfn(PI*.5,.5),Vector3(size,size*rng.randf_range(.7,1.2),size*rng.randf_range(.7,1.1))))
		var old:=drift.get_noise_2d(x,90.0)*.5+.5
		if rng.randf()<smoothstep(.42,.75,old)*.55+.03:
			var size:=rng.randf_range(.45,1.05)
			var z:=float(world.zs(x))+line+2.35+rng.randfn(0.0,.28)
			dry[rng.randi()%2].append(_lie(world,x,z,rng.randfn(PI*.5,.8),Vector3(size,size*.7,size)))
	for k in 3:_strew(world,'WrackFresh%d'%k,_heap(301+k*17,78,.105,.30),_stuff(.72,.16,Color(.45,.46,.30),true),wet[k],85.0)
	for k in 2:_strew(world,'WrackDry%d'%k,_heap(911+k*29,56,.05,.6),_stuff(.92,.10,Color(.82,.80,.68)),dry[k],70.0)
	var shells:=[]
	for i in 900:
		var sx:=rng.randf_range(FROM,TO)
		var d:=3.4+.75*sin(sx*.33)+rng.randfn(0.0,.75)
		if d<.9:continue
		var s:=lerpf(.010,.030,pow(rng.randf(),2.0))
		var t:=_lie(world,sx,float(world.zs(sx))+d,rng.randf()*TAU,Vector3(s,s,s))
		if rng.randf()<.3:t=t*Transform3D(Basis(Vector3.RIGHT,PI),Vector3(0,.3,0))
		shells.append(t)
	_strew(world,'WrackShells',_shell(),_stuff(.45,.5,Color('b8ae9f')),shells,26.0)
	# Driftwood: two old trunks and broken limbs half sunk, and a litter of sticks.
	var logs:=[['dead_tree_trunk_02',-23.5,5.9,2.6,.35],['dead_tree_trunk',-41.0,6.2,3.1,-.5],['bark_debris_01',-19.4,4.4,.75,1.1],['bark_debris_01',-28.6,3.9,.9,2.6],['root_cluster_01',-34.0,5.2,1.2,.4],['dead_tree_trunk_02',-66.0,5.6,2.9,2.8]]
	for q:Array in logs:
		var lz:float=float(world.zs(q[1]))+float(q[2])
		world.scenery(q[0],Vector3(q[1],float(world.drawn_height(q[1],lz))-.05,lz),q[3],q[4],110)
	var wood:=Mesher.surface()
	for i in 120:
		var wx:float=rng.randf_range(-92.0,-12.0) if i>40 else rng.randf_range(-34.0,-14.0)
		var d:=3.45+.75*sin(wx*.33)+(rng.randfn(0.0,.22) if rng.randf()<.55 else rng.randf_range(1.7,3.0))
		var long:float=lerpf(.10,.75,pow(rng.randf(),2.0))
		var yaw:=rng.randfn(0.0,.9)
		var thick:=clampf(long*.017,.0035,.013)*rng.randf_range(.7,1.3)
		var path:=PackedVector3Array()
		var bend:=rng.randf_range(-.16,.16)
		for k in 4:
			var t:float=(k/3.0-.5)*long
			var px:float=wx+cos(yaw)*t-sin(yaw)*bend*long*(1.0-pow(2.0*t/long,2.0));var pz:float=float(world.zs(wx))+d+sin(yaw)*t+cos(yaw)*bend*long*(1.0-pow(2.0*t/long,2.0))
			path.append(Vector3(px,float(world.drawn_height(px,pz))+thick*.7,pz))
		Timber.pole(wood,path,thick,thick*rng.randf_range(.4,.8),500+i,6,.7)
	Timber.put(world,wood,Timber.finish('weathered_planks',.9,Color('cfc5b4'),.95),Transform3D.IDENTITY,70.0).name='WrackSticks'
	# A net float come ashore with a rag of its rope.
	var fx:=-20.7;var fz:=float(world.zs(fx))+4.1
	var float_:=MeshInstance3D.new();float_.name='WrackFloat'
	var ball:=SphereMesh.new();ball.radius=.075;ball.height=.20;ball.radial_segments=28;ball.rings=14
	float_.mesh=ball
	var skin:=ShaderMaterial.new();skin.shader=preload('res://maps/photoreal/harbour/HarbourSkiff.gdshader')
	skin.set_shader_parameter('paint',Color('7a4316'));skin.set_shader_parameter('gloss',.62);skin.set_shader_parameter('dirt',1.4);skin.set_shader_parameter('chip',.0)
	float_.material_override=skin
	float_.transform=Transform3D(Basis.from_euler(Vector3(1.35,.7,0)),Vector3(fx,float(world.drawn_height(fx,fz))+.045,fz))
	world.add_child(float_)
	var cord:=Mesher.surface();var line_:=PackedVector3Array()
	for k in 34:
		var t:=k/33.0
		var px:float=fx+.10+t*.85+.10*sin(t*9.0);var pz:=fz+.12*sin(t*13.0)+.22*t
		line_.append(Vector3(px,float(world.drawn_height(px,pz))+.008+.012*absf(sin(t*17.0)),pz))
	DockGear.rope_mesh(cord,line_,.0065,6)
	Timber.put(world,cord,_stuff(.92,.2,Color('5e7d6b')),Transform3D.IDENTITY,45.0).name='WrackCord'
