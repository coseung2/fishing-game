extends SceneTree
## Tests the *imported production meshes*, not the generator's declarations.
const Gate:=preload('res://maps/photoreal/TidalSluice.gd')
const Detail:=preload('res://maps/photoreal/TidalGateLeaf.gd')
var checks:=0
var failures:=0
var counts:=[0,0,0]
var topologies:=[]
func test(valid:bool,msg:String) -> void:
	checks+=1
	if not valid:
		failures+=1
		if failures<15: printerr('SLUICE FAIL: ',msg)

func hits(mesh:Mesh,x:float,y:float) -> Array[float]:
	var arr:=mesh.surface_get_arrays(0)
	var v:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
	var ix:PackedInt32Array=arr[Mesh.ARRAY_INDEX]
	var zz:Array[float]=[]
	for i in range(0,ix.size(),3):
		var h=Geometry3D.ray_intersects_triangle(Vector3(x,y,24),Vector3.BACK,v[ix[i]],v[ix[i+1]],v[ix[i+2]])
		if h!=null:
			var found:=false
			for z in zz:
				if absf(h.z-z)<.0005: found=true
			if not found: zz.append(h.z)
	zz.sort(); return zz

func at(list:Array[float],target:float) -> bool:
	for z in list:
		if absf(z-target)<.001: return true
	return false

func _initialize() -> void:
	var owner:=Node3D.new()
	var root3:=Gate.build(owner)
	var uniforms:=[]
	for info in Detail.FINISH.get_shader_uniform_list(): uniforms.append(info.name)
	for expected in ['scan','scan_normal','scan_arm','finish','coat','epdm','oxide','polished']: test(uniforms.has(expected),'Godot shader frontend missing '+expected)
	for tier in 3:
		for g in Detail.ROLES.size():
			var node:MeshInstance3D=root3.get_node(Detail.NEAR_NAMES[g] if tier==0 else 'GateDistanceTiers/'+Detail.ROLES[g]+str(tier))
			var arr:=node.mesh.surface_get_arrays(0)
			var vv:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
			var nn:PackedVector3Array=arr[Mesh.ARRAY_NORMAL]
			var ix:PackedInt32Array=arr[Mesh.ARRAY_INDEX]
			var uv:PackedVector2Array=arr[Mesh.ARRAY_TEX_UV]
			var channels:PackedColorArray=arr[Mesh.ARRAY_COLOR]
			test(vv.size()==nn.size() and vv.size()==uv.size() and vv.size()==channels.size(),'normal/UV/material channel absent')
			test(node.visibility_range_begin==Detail.STEPS[tier] and node.visibility_range_end==Detail.STEPS[tier+1] and node.custom_aabb==Detail.GATE_BOUNDS,'LOD switch mismatch')
			var mat:ShaderMaterial=node.material_override
			test(mat!=null and mat.shader==Detail.FINISH and mat.get_shader_parameter('finish')==g and mat.get_shader_parameter('scan')==Detail.DIFF and mat.get_shader_parameter('scan_normal')==Detail.NORM and mat.get_shader_parameter('scan_arm')==Detail.ARM,'CC0 maps/role mismatch')
			var edges:={}
			for i in range(0,ix.size(),3):
				var a:=ix[i];var b:=ix[i+1];var c:=ix[i+2]
				var cross:=(vv[b]-vv[a]).cross(vv[c]-vv[a])
				test(cross.length_squared()>1e-16 and cross.dot(nn[a]+nn[b]+nn[c])<0.,'invalid face '+str(node.name))
				for pair in [[a,b],[b,c],[c,a]]:
					var p:=str(Vector3i((vv[pair[0]]*100000.).round()))
					var q:=str(Vector3i((vv[pair[1]]*100000.).round()))
					var k:=p+'|'+q if p<q else q+'|'+p
					edges[k]=int(edges.get(k,0))+1
			for k in edges: test(edges[k]==2,'open or nonmanifold '+str(node.name))
			counts[tier]+=ix.size()/3
			topologies.append([str(node.name),ix.size()/3,edges.size()])
			if g==0:
				var box:=node.mesh.get_aabb()
				test(absf(box.size.x-5.5)<.0001 and absf(box.position.y-1.10)<.0001,'leaf envelope')
				var room:=hits(node.mesh,.711,1.10+.215+.051)
				for z in [25.345,25.364,25.571,25.59,25.65]: test(at(room,z),'H flange/plate surface at '+str(z)+' '+str(room))
				var web:=hits(node.mesh,.711,1.10+.215)
				test(at(web,25.345) and not at(web,25.364) and not at(web,25.571),'solid H web between flanges')
			if g==1:
				var gap:=hits(node.mesh,2.449,2.113)
				for z in [25.406,25.430,25.715,25.740]: test(at(gap,z),'C guide air gap '+str(z)+' '+str(gap))
				for sx in [-1.,1.]:
					for bolt_y in [.18,.60,1.03,1.46,1.89,2.29]:
						for flange_x in [2.422,2.433,2.444]: test(at(hits(node.mesh,sx*flange_x,1.1+bolt_y),25.406),'bolt loses backing at cutout')
					for y in [.34,2.04]:
						var rim:=hits(node.mesh,sx*2.553,1.10+y+.025)
						test(rim.size()>=2,'missing original axle roller')
						var through:=hits(node.mesh,sx*2.482,1.1+y+.009)
						test(not at(through,25.406) and through.size()>=2,'front lip hides inspection aperture')
			if g==2: test(node.mesh.get_aabb().size.z>.12,'not a real bulb seal')
	test(counts[0]<=20000 and counts[2]<counts[1] and counts[1]<counts[0],'LOD budget')
	var fixed:=0
	for path in ['Reducer','Reducer/FixedDriveAndShaft']:
		var item:MeshInstance3D=root3.get_node(path)
		var a:=item.mesh.surface_get_arrays(0)
		fixed+=a[Mesh.ARRAY_INDEX].size()/3
	test(root3.find_children('*','CollisionObject3D',true,false).is_empty(),'unexpected collision')
	test(Gate.TOP==1.10 and Gate.GATE_Z==25.62 and Gate.SHAFT_Z==25.60 and Gate.GATE_HEIGHT==2.36 and Gate.GATE_WIDTH==5.5,'anchors changed')
	print('TIDAL_LEAF tiers=',counts,' fixed_upper=',fixed,' complete_near=',counts[0]+fixed,' meshes=',topologies,' checks=',checks,' failures=',failures)
	owner.free();quit(0 if failures==0 else 1)

