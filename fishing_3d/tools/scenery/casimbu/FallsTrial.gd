extends SceneTree
const Falls=preload("res://maps/photoreal/CasimbuFalls.gd")
const FALL_Z:=-38.0
const LEDGE:=.9
var noise:=FastNoiseLite.new()
var fail:Array[String]=[]
var checks:=0
class HeightWorld extends Node3D:
	var sample:Callable
	func height(x:float,z:float)->float: return sample.call(x,z)

# Exact base 01f8aa93 terrain formula / noise settings. Integration tests must
# additionally instantiate the actual map; this independent geometry test
# needs neither large model assets nor a GPU.
func cx(z:float)->float:
	var bend=.018*pow(maxf(0,z-52),2)-.02*pow(maxf(0,-50-z),2)
	return 3.0*sin(z*.028)+1.5*sin(z*.07+.9)+bend
func hw(z:float)->float:
	return 15.0+2.5*sin(z*.05+.3)
func lift(z:float)->float:
	var t=clampf((FALL_Z+1.5-z)/3.0,0,1)
	return LEDGE*t*t*(3-2*t)
func shore(x,z):
	return absf(x-cx(z))-hw(z)
func _beach(x,z)->float:
	if x>cx(z): return 0.0
	return smoothstep(-26,-14,z)*(1-smoothstep(26,40,z))
func height(x,z):
	var d=shore(x,z)
	var up=lift(z)
	if d<0:
		var t=clampf(-d/maxf(hw(z),1),0,1)
		var pool=exp(-pow((z-2)/17,2))
		var depth=.45+2.1*pool+.2*(.5+.5*sin(z*.17))
		if z<FALL_Z: depth=.55
		elif z<-18: depth=lerpf(.42,depth,smoothstep(-24,-16,z))
		var bed=up-(.12+depth*(1-pow(1-t,2)))
		bed+=maxf(0,noise.get_noise_2d(x*.35,z*.35))*.55*(1-pool*.6)
		return bed+noise.get_noise_2d(x*2,z*2)*.06
	var beach=_beach(x,z)
	var h=minf(d,4)*lerpf(.2,.06,beach)
	h+=maxf(0,d-4)*lerpf(.42,.1,beach)*(1+.3*noise.get_noise_2d(x*.3,z*.3))
	h+=maxf(0,d-22)*(.45+.25*noise.get_noise_2d(x*.2,z*.2))
	h+=smoothstep(3,12,d)*noise.get_noise_2d(x*1.4,z*1.4)*(1.1-beach*.8)
	return minf(h,26)+up
func check(ok:bool, what:String)->void:
	checks+=1
	if not ok: fail.append(what)
func _initialize()->void:
	noise.seed=4471
	noise.frequency=.05
	var g:=Falls.geometry(cx(FALL_Z),FALL_Z,hw(FALL_Z),height)
	var verts:PackedVector3Array=g.verts
	var faces:PackedInt32Array=g.faces
	var edges:={}
	var volume:=0.0
	for i in range(0,faces.size(),3):
		var a:=verts[faces[i]]
		var b:=verts[faces[i+1]]
		var c:=verts[faces[i+2]]
		check((c-a).cross(b-a).length_squared()>1e-12,"degenerate rock triangle")
		volume+=a.dot(c.cross(b))/6.0
		for j in 3:
			var u:=faces[i+j]
			var v:=faces[i+(j+1)%3]
			var key:=Vector2i(mini(u,v),maxi(u,v))
			var e:Vector2i=edges.get(key,Vector2i.ZERO)
			edges[key]=e+Vector2i(1,1 if u<v else -1)
	for e in edges.values(): check(e==Vector2i(2,0),"rock edge incidence")
	check(volume>0.0,"positive closed shell")
	var max_drop:=-INF
	var min_drop:=INF
	var min_cover:=INF
	var n:=0
	for i in range(1,g.nx-1):
		var x:float=g.x0+g.dx*i
		var lx:float=x-g.center
		if absf(lx)>hw(FALL_Z)-.4: continue
		var lip:=Falls.lip(lx,FALL_Z)
		var top:=Falls.surface_y(g,x,lip)
		var bottom:=Falls.surface_y(g,x,lip+1.05)
		var drop:=top-bottom
		min_drop=minf(min_drop,drop)
		max_drop=maxf(max_drop,drop)
		check(drop>=.3 and drop<=.8,"rock drop %.4f"%drop)
		# Every face column covers the sand at the crest and waterfall toe.
		for off in [0.0,.14,.30,.52,.78,1.05]:
			var y:=Falls.surface_y(g,x,lip+off)
			var cover:=y-float(height(x,lip+off))
			min_cover=minf(min_cover,cover)
			check(cover>0.0,"uncovered sand")
			n+=1
	var mesh:=Falls.mesh(g)
	check(mesh.get_surface_count()==1,"rock mesh accepted")
	var flow_tri:=0
	var min_clear:=INF
	var max_clear:=-INF
	for id in Falls.flows(g).size():
		var d:=Falls.flows(g)[id]
		var p:PackedVector3Array=d.verts
		var ix:PackedInt32Array=d.faces
		var widths:PackedFloat32Array=d.widths
		check(Array(widths).min()>=.5 and Array(widths).max()<=3.0,"chute physical width")
		var m:=Falls.mesh(d)
		check(m.get_surface_count()==1,"flow mesh accepted")
		var cols:int=d.cols
		var rows:int=d.rows
		for j in range(1,rows):
			var a:=p[(j-1)*cols+cols/2]
			var b:=p[j*cols+cols/2]
			check(b.z>a.z,"downstream path")
		for i in range(0,ix.size(),3):
			var a:=p[ix[i]]
			var b:=p[ix[i+1]]
			var c:=p[ix[i+2]]
			check((c-a).cross(b-a).length_squared()>1e-12,"degenerate flow triangle")
			for q in [a,b,c,(a+b+c)/3.0,(a+b)*.5,(b+c)*.5,(c+a)*.5]:
				var y:=Falls.surface_y(g,q.x,q.z)
				if y==-INF: continue
				var gap:float=q.y-y
				min_clear=minf(min_clear,gap)
				max_clear=maxf(max_clear,gap)
				check(gap>=.002,"flow penetration %.6f"%gap)
		flow_tri+=ix.size()/3
		print("flow ",id," width ",Array(widths).min(),"–",Array(widths).max()," start ",p[cols/2]," end ",p[(rows-1)*cols+cols/2])
	print("rock tris ",faces.size()/3," flow tris ",flow_tri," volume ",volume," drop ",min_drop,"–",max_drop," sand samples ",n," min cover ",min_cover," min clearance ",min_clear," max clearance ",max_clear)
	if "--material" in OS.get_cmdline_user_args(): material_trial()
	if "--actual" in OS.get_cmdline_user_args(): actual_trial()
	print("checks ",checks," failures ",fail.size())
	for s in fail.slice(0,40): printerr(s)
	quit(0 if fail.is_empty() else 1)

func material_trial()->void:
	var w:=HeightWorld.new()
	w.sample=height
	var original:=ShaderMaterial.new()
	original.shader=load("res://maps/photoreal/WetStone.gdshader")
	for pair in [["albedo_scan","diff"],["normal_scan","nor"],["arm_scan","arm"]]:
		var path:String="res://assets/photoreal/dark_rock_"+pair[1]+".webp"
		var tex:Texture2D=load(path) if ResourceLoader.exists(path) else ImageTexture.create_from_image(Image.load_from_file(path))
		check(tex is Texture2D,"actual existing scan "+str(pair[1]))
		original.set_shader_parameter(pair[0],tex)
	original.set_shader_parameter("water_y",0.0)
	Falls.add(w,FALL_Z,cx(FALL_Z),hw(FALL_Z),original)
	check(w.get_child_count()==5,"five actual installed MeshInstances")
	for n in w.get_children():
		check(n is MeshInstance3D and n.mesh.get_surface_count()==1,"actual installed mesh")
		if n.name=="CasimbuPedralContinuous":
			check(n.material_override!=original,"material locally duplicated")
			check(n.material_override.shader==original.shader,"original scanned shader")
			for key in ["albedo_scan","normal_scan","arm_scan"]:
				check(n.material_override.get_shader_parameter(key)==original.get_shader_parameter(key),"same scan "+key)
			check(is_equal_approx(float(original.get_shader_parameter("water_y")),0.0),"original shared material untouched")
		else:
			check(n.layers==2 and n.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"flow mirror exclusion and shadows")
			check(n.material_override.shader.resource_path.ends_with("CasimbuFalls.gdshader"),"actual flow shader resource")
	w.free()

func actual_trial()->void:
	var script=load("res://maps/CasimbuRiffle.gd")
	var old=script.new()
	var newer=script.new()
	for pair in [[old,false],[newer,true]]:
		var w=pair[0]
		w.scanned=pair[1]
		w.enable_private_construction_rng()
		w._seed_construction(4471)
		w.noise.seed=4471
		w.noise.frequency=.05
		var motion:int=w.motion_rng.state
		w.pedral()
		check(w.motion_rng.state==motion,"motion RNG unchanged by actual pedral")
		check(w.find_children("*","CollisionObject3D",true,false).is_empty(),"no new collision bodies")
	check(old._construction_rng.state==newer._construction_rng.state,"same actual private construction RNG")
	check(newer.get_node_or_null("CasimbuPedralContinuous")!=null,"actual scanned hook reached")
	check(old.get_node_or_null("CasimbuPedralContinuous")==null,"plain hook untouched")
	for x in range(-20,21):
		for z in range(-43,-31):
			check(is_equal_approx(float(newer.height(x,z)),float(old.height(x,z))),"same actual depth")
			check(newer.cast_blocked(Vector3(x,0,z))==old.cast_blocked(Vector3(x,0,z)),"same actual cast")
	print("actual pedral RNG state ",newer._construction_rng.state," legacy children ",old.get_child_count()," scanned children ",newer.get_child_count())
	old.free()
	newer.free()
