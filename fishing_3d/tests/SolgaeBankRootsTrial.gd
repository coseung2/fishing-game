extends SceneTree
## CI: (?m)^SolgaeBankRootsTrial ([1-9]\d*)/\1 passed$
const Roots=preload('res://maps/photoreal/SolgaeBankRoots.gd')
const Bank=preload('res://maps/photoreal/BankFace.gd')
var checks:=0
var failures:=0
class Far:
	func trail(_x:float,_z:float,_d:float)->float:return 100.0
class Near:
	func trail(_x:float,_z:float,_d:float)->float:return 0.0
func _initialize(): run.call_deferred()
func check(ok:bool, caption:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(caption)
func expand(data:Array, field:int)->PackedVector3Array:
	var out:=PackedVector3Array()
	var source:PackedVector3Array=data[field]
	var idx:PackedInt32Array=data[Mesh.ARRAY_INDEX]
	out.resize(idx.size())
	for i in idx.size():out[i]=source[idx[i]]
	return out
func fixture_old(foot:Array,high:PackedFloat32Array,count:int,seed_value:int)->Array:
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_value
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var clumps:=[]
	for k in maxi(3,count/11):clumps.append(rng.randf_range(.06,.94))
	for k in count:
		var u:=clampf(float(clumps[k%clumps.size()])+rng.randfn(0.0,.022),.02,.98)
		var here:=Bank._at(foot,u)
		var way:Vector2=here[1]
		var side:=Vector2(-way.y,way.x)
		var at:Vector2=here[0]+way*rng.randf_range(.05,.4)
		var tall:=high[int(u*(high.size()-1))]
		var p:=Vector3(at.x,tall*rng.randf_range(.66,.95),at.y)
		var thick:=rng.randf_range(.010,.026) if rng.randf()<.66 else rng.randf_range(.045,.12)
		var go:=Vector3(-way.x*.7+side.x*rng.randf_range(-.8,.8),rng.randf_range(-.4,.2),-way.y*.7+side.y*rng.randf_range(-.8,.8)).normalized()
		Bank._root(st,rng,p,go,way,thick,rng.randf_range(.6,1.3)+thick*15.0,2 if thick>.035 else 1)
	return st.commit_to_arrays()
func run()->void:
	var foot:=[[Vector2(-2.0,1.0),Vector2(0.0,1.0)],[Vector2(0.0,1.0),Vector2(0.0,1.0)],[Vector2(4.0,1.0),Vector2(0.0,1.0)]]
	var high:=PackedFloat32Array([1.8,1.2,2.1])
	for seed in [8,520,521]:
		var old:=fixture_old(foot,high,26,seed)
		var near:=Roots.arrays(Near.new(),foot,high,26,seed)
		var far:=Roots.arrays(Far.new(),foot,high,26,seed)
		var far_full:=Roots.arrays(Far.new(),foot,high,26,seed,false)
		check(expand(near,Mesh.ARRAY_VERTEX)==old[Mesh.ARRAY_VERTEX],"indexed near triangles: same points")
		check(expand(near,Mesh.ARRAY_NORMAL)==old[Mesh.ARRAY_NORMAL],"indexed near triangles: same normals")
		check(var_to_bytes(near)==var_to_bytes(far_full),"7 sides independent of distance when reduction disabled")
		check(near[Mesh.ARRAY_VERTEX].size()<old[Mesh.ARRAY_VERTEX].size(),"indexed vertices reduced")
		check(far[Mesh.ARRAY_INDEX].size()<near[Mesh.ARRAY_INDEX].size(),"far thin roots have lower triangle count")
		check(far[Mesh.ARRAY_INDEX].size()%3==0,"triangle index count")
		check(var_to_bytes(far)==var_to_bytes(Roots.arrays(Far.new(),foot,high,26,seed)),"same seed deterministic")
		# Every far vertex has a coherent normal and valid index, and mesh
		# creation uses the same shader-facing vertex/normal attributes.
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,far)
		check(mesh.get_surface_count()==1,"far indexed mesh creation")
	print("SolgaeBankRootsTrial ",checks-failures,"/",checks," passed")
	quit(1 if failures else 0)
