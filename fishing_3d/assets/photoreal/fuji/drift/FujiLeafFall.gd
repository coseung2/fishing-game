extends MultiMeshInstance3D
## Only Fuji's late-autumn specimen maples shed a few leaves. The mesh and
## transforms are spatial, not view-facing; reflected and direct views agree.
const Blade:=preload("res://assets/photoreal/fuji/drift/MomijiBlade.gd")
const MaterialSource:=preload("res://assets/photoreal/fuji/trees/FujiTree.gdshader")
const DIFF:=preload("res://assets/photoreal/fuji/trees/tissue_diff.webp")
const RELIEF:=preload("res://assets/photoreal/fuji/trees/tissue_nra.webp")
const ORIGINAL_COUNT:=26
const CAP:=6
const REACH:=36.0
var world
var releases:Array=[]
var _last_visible:=-1

static func plant(place,source:Transform3D)->MultiMeshInstance3D:
	# Same 26 x (x,y,z) draws and same argument order as MapBase.drift. No
	# additional draw here or during flight. Off-tree build performs no camera IO.
	var trunk:=source.origin
	trunk.y=place.drawn_height(trunk.x,trunk.z)
	var node = new()
	node.name="FujiFallingMaple_%s"%str(roundi(trunk.x)).replace("-","W")
	node.world=place
	node.position=trunk
	var maker:=place.motion_rng as RandomNumberGenerator
	var anchors:=crown_samples(place)
	for i in ORIGINAL_COUNT:
		var rnd:=Vector3(maker.randf_range(-1.,1.),maker.randf_range(-1.,1.),maker.randf_range(-1.,1.))
		if i<CAP and not anchors.is_empty():
			var spec:=release_for(trunk,rnd,i)
			spec.home=attachment(anchors,source.basis,rnd,i)
			var wx:float=trunk.x+spec.home.x;var wz:float=trunk.z+spec.home.z
			spec.foot=maxf(.012,place.drawn_height(wx,wz))-trunk.y
			node.releases.append(spec)
	var seven:=roundi(absf(trunk.x))%3!=0
	var cache:=&"fuji_fallen_maple_7" if seven else &"fuji_fallen_maple_5"
	if not place.has_meta(cache): place.set_meta(cache,Blade.make(seven))
	var mm:=MultiMesh.new(); mm.transform_format=MultiMesh.TRANSFORM_3D; mm.use_custom_data=true
	mm.mesh=place.get_meta(cache);mm.instance_count=CAP;mm.visible_instance_count=0
	mm.custom_aabb=AABB(Vector3(-5.8,-1.1,-5.8),Vector3(11.6,9.2,11.6))
	node.multimesh=mm;node.custom_aabb=mm.custom_aabb
	var matkey:=&"fuji_fallen_maple_finish"
	if not place.has_meta(matkey):
		var leaf_mat:=ShaderMaterial.new();leaf_mat.shader=MaterialSource
		leaf_mat.set_shader_parameter("base_map",DIFF);leaf_mat.set_shader_parameter("relief_map",RELIEF)
		# Detached blades already rotate/translate with the same wind below;
		# keep the rooted tree's vertex wind off. Root rain/lighting still apply.
		leaf_mat.set_shader_parameter("gust",0.0)
		place.set_meta(matkey,leaf_mat)
	node.material_override=place.get_meta(matkey)
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end=REACH+5.8
	place.add_child(node)
	return node

## A reservoir of *actual L0 leaf-surface positions* in tree-height units,
## sampled once per map. Uses whichever revision of the Fuji crown is installed.
## No hand-placed leaf over the bridge, no tree file or vertex buffer retained.
static func crown_samples(place)->PackedVector3Array:
	var key:=&"fuji_maple_shedding_sockets"
	if place.has_meta(key): return place.get_meta(key)
	var points:=PackedVector3Array()
	var model:=load("res://assets/photoreal/fuji/trees/momiji.glb") as PackedScene
	if model!=null:
		var root:=model.instantiate()
		var crown:=root.find_child("l0",true,false) as MeshInstance3D
		if crown!=null:
			var mesh:=crown.mesh
			var high:=maxf(.01,mesh.get_aabb().end.y)
			for j in mesh.get_surface_count():
				var skin:=mesh.surface_get_material(j)
				if skin==null or skin.resource_name.to_lower().begins_with("bark"): continue
				var vertices:PackedVector3Array=mesh.surface_get_arrays(j)[Mesh.ARRAY_VERTEX]
				# Distributed along the actual baked shoots, not the eight corners of an AABB.
				for k in range(0,vertices.size(),maxi(1,vertices.size()/1100)):
					var p:=vertices[k]/high
					if p.y>.34 and p.y<.89 and Vector2(p.x,p.z).length()>.15: points.append(p)
		root.free()
	if points.is_empty(): push_error("Fuji: cannot attach falling leaves: missing L0 maple foliage surface")
	place.set_meta(key,points)
	return points

static func attachment(pool:PackedVector3Array,tree_basis:Basis,rnd:Vector3,i:int)->Vector3:
	# Sample six distinct sectors of the outer shoots instead of six releases
	# sometimes all on the same side. This follows the *actual* specimen yaw/height.
	var az:=float(i)*TAU/CAP-.64+.18*rnd.x
	var dir:=Vector2(cos(az),sin(az)); var side:=Vector2(-dir.y,dir.x)
	var target:float=tree_basis.y.length()*(.60+.11*rnd.y)
	var best:=-INF
	var pick:=Vector3.ZERO
	for point in pool:
		var v:=tree_basis*point;var xz:=Vector2(v.x,v.z)
		var merit:=xz.dot(dir)-.34*absf(xz.dot(side))-.38*absf(v.y-target)
		if merit>best: best=merit;pick=v
	return pick

static func release_for(trunk:Vector3,rnd:Vector3,i:int)->Dictionary:
	var q:Vector3=(rnd+Vector3.ONE)*.5
		# The original draw stream is the source of differences; no repeated
	# patch-local INSTANCE_ID pattern when looking from the bridge to the walk.
	return {"home":Vector3.ZERO,"foot":0.0,"fall":4.95+q.z*2.18,"period":14.6+q.x*8.3+i*.32,
		"phase":q.y*21.24+fposmod(absf(trunk.x)*.2181+i*3.726,7.71),
		"bearing":q.x*TAU,"rate":1.38+.66*q.y,"hand":-1. if q.z<.5 else 1.,
		"size":.82+q.y*.28,"aspect":.86+.21*q.x,"curl":.27+.58*q.z,
		"tint":clampf((.77 if trunk.x>0 else .08)+.32*q.y-.09,.0,1.)}

static func air_motion(spec:Dictionary,u:float,seconds:float,w:Vector2,gust_strength:float,wet:float)->Vector2:
	if w.length_squared()>.0001: w=w.normalized()
	else: w=Vector2.ZERO
	var crosswind:=Vector2(-w.y,w.x) if w!=Vector2.ZERO else Vector2(cos(spec.bearing),sin(spec.bearing))
	var span:=sin(PI*u)
	var phase:float=spec.bearing
	var sweep:=sin(seconds*float(spec.rate)+phase)-sin(phase)
	var skid:Vector2=w*maxf(gust_strength,0.)*u*(1.48+.36*spec.curl)*(1.-.33*wet)
	return skid+crosswind*sweep*span*(.22+.11*spec.curl)*(1.-.72*wet)+w*.105*sin(seconds*1.31+phase)*span

static func pose_for(place,trunk:Vector3,s:Dictionary,clock:float,wet:float,eye:Vector3=Vector3.INF)->Variant:
	var age:=fposmod(clock+float(s.phase),float(s.period))
	var flight:=float(s.fall)
	if age>=flight+.86: return null # no tree-full of orange confetti
	var u:=clampf(age/flight,0.,1.)
	var progress:=lerpf(u,pow(u,.82),wet*.68) # damp blades nose over earlier, no clock resets
	var g:float=place.gust*(.20+place.wind_gust(trunk+s.home,clock)*.95)
	var dx:=air_motion(s,progress,age,place.wind_dir,g,wet)
	var at:Vector3=s.home+Vector3(dx.x,0,dx.y)
	var ground:float=s.foot
	if progress>.55:
		var exact:=maxf(.012,place.drawn_height(trunk.x+at.x,trunk.z+at.z))-trunk.y
		ground=lerpf(ground,exact,smoothstep(.55,.81,progress))
	var yaw:float=s.bearing+float(s.hand)*(age*(.28+.40*s.curl)+.31*sin(age*1.30+s.bearing))
	var on_air:=1.-smoothstep(.76,1.,progress)
	var pitch:float=sin(age*s.rate*1.72+s.bearing)*(.78-.25*wet)*on_air
	var roll:float=(sin(age*s.rate+s.bearing)*(.86-.47*wet)+.44*sin(age*s.rate*1.61+s.bearing*.5))*on_air
	# Airborne folded leaf sides turn through the light. The last stroke
	# lays them down flat on their own destination, not the tree trunk's y.
	var live:=clampf(age/.13,0.0,1.)*(1.-smoothstep(flight+.31,flight+.86,age))
	at.y=lerpf(s.home.y,ground+.0035,progress) + .056*absf(sin(roll))*on_air + sin(PI*progress)*sin(age*s.rate*2.1+s.bearing)*.065
	if eye.is_finite():
		var d:=eye.distance_to(trunk+at)
		# Leave the last few centimetres before the first-person lens clear.
		live*=smoothstep(.56,1.08,d)*(1.-smoothstep(REACH-5.,REACH,d))
	if live<.025: return null
	var basis:=Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,pitch)*Basis(Vector3.BACK,roll)
	basis=basis*Basis.from_scale(Vector3(s.aspect*live,live,live)*float(s.size))
	return Transform3D(basis,at)

func draw_at(clock:float,wet:float,eye:Vector3)->int:
	var shown:=0
	if not eye.is_finite() or eye.distance_squared_to(position)<(REACH+5.8)*(REACH+5.8):
		for s:Dictionary in releases:
			var result=pose_for(world,position,s,clock,wet,eye)
			if result==null: continue
			multimesh.set_instance_transform(shown,result)
			multimesh.set_instance_custom_data(shown,Color(float(s.tint),0,0,1))
			shown+=1
	if shown!=_last_visible:
		multimesh.visible_instance_count=shown
		_last_visible=shown
	return shown

func _process(_delta:float)->void:
	var camera:=get_viewport().get_camera_3d()
	if camera==null: return
	var wet:float=world.skies.now.get("wet",0.) if world.skies!=null else 0.
	draw_at(world.swell_clock(),clampf(wet,0.,1.),camera.global_position)
