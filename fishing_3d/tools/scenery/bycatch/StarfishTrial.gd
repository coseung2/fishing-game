extends SceneTree
const Starfish=preload('res://assets/bycatch/Starfish.gd')
var checks:=0
var failures:=0
func _initialize():run.call_deferred()
func ck(ok:bool,msg:String):
	checks+=1
	if not ok:
		failures+=1
		if failures<20:printerr(msg)
func tri_list(m:Mesh)->Array:
	var a=m.surface_get_arrays(0);var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var result:Array=[]
	for j in range(0,ix.size(),3):
		var x:=p[ix[j]];var y:=p[ix[j+1]];var z:=p[ix[j+2]]
		result.append({'p':[x,y,z],'minx':minf(x.x,minf(y.x,z.x)),'maxx':maxf(x.x,maxf(y.x,z.x)),'minz':minf(x.z,minf(y.z,z.z)),'maxz':maxf(x.z,maxf(y.z,z.z))})
	return result
func support_gap(p:Vector3,triangles:Array)->float:
	var nearest:=INF
	for d:Dictionary in triangles:
		if p.x<d.minx-.000001 or p.x>d.maxx+.000001 or p.z<d.minz-.000001 or p.z>d.maxz+.000001:continue
		var q:Array=d.p
		var hit=Starfish._intersect_tri(Vector2(p.x,p.z),q[0],q[1],q[2])
		if not hit.is_empty():nearest=minf(nearest,p.distance_to(hit.p))
	return nearest
func run():
	for seed_value in [60,61]:
		var star=Starfish.build(seed_value,.20 if seed_value%2==0 else .16)
		var body:Node3D=star.get_node('StarfishVisual')
		var shell:MeshInstance3D=body.get_node('ContinuousBody')
		var triangles:=tri_list(shell.mesh)
		var top:Array=star.get_meta('dorsal_support_samples');var oral:Array=star.get_meta('oral_support_samples')
		var max_gap:=0.
		for record:Array in top+oral:
			var p:Vector3=record[0]
			var gap:=support_gap(p,triangles);max_gap=maxf(max_gap,gap)
			ck(gap<.00001,'surface detail not on actual triangulated body')
		var foot_rows:int=star.get_meta('tube_foot_rows_per_arm')
		ck(foot_rows==(4 if seed_value%2==0 else 2),'species tube foot rows')
		ck(top.size()>200 and oral.size()>50,'too few actual surface details')
		ck(star.get_meta('arm_count')==5,'five arms missing')
		var width:=shell.mesh.get_aabb().size.z*body.scale.z
		ck(absf(width-float(star.get_meta('rest_span_m')))<.0001,'real rest span mismatch')
		print('STARFISH_VARIANT seed=',seed_value,' span=',width,' actual dorsal support=',top.size(),' oral support=',oral.size(),' tube rows=',foot_rows,' max support gap=',max_gap,' triangles=',star.get_meta('model_triangles'))
		star.free()
	print('STARFISH_TRIAL checks=',checks,' failures=',failures,' (CPU geometry; GPU bending pending)')
	quit(1 if failures else 0)
