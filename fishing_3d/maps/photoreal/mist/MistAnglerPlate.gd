extends RefCounted
## Two existing fishing shelves, visual only. The original collision boxes
## define the walkable top; each plate is authored around them, not the
## other way around. Mesh vertices stay local to the old visual origins.
const SPECS := [
	{"visual_origin":Vector3(14.3,-.90,-6.4),"collision_origin":Vector3(14.4,.28,-6.4),"collision_size":Vector3(4.2,.64,3.6),"yaw":.3},
	{"visual_origin":Vector3(12.3,-.82,-5.0),"collision_origin":Vector3(12.5,.18,-5.3),"collision_size":Vector3(2.4,.4,2.6),"yaw":-.2},
]
const N:=16

static func _tri(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,inside:Vector3)->void:
	var points:=[a,b,c]
	if (c-a).cross(b-a).dot((a+b+c)/3.0-inside)<0.0: points=[a,c,b]
	for p:Vector3 in points:
		st.set_uv(Vector2(p.x,p.z))
		st.add_vertex(p)

static func _quad(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,d:Vector3,inside:Vector3)->void:
	_tri(st,a,b,c,inside)
	_tri(st,a,c,d,inside)

# Clockwise/CCW consistency is checked by _tri. Four samples on each rock
# plate edge, plus actual irregular shoulder profile below the walking lip.
static func _outline(half:Vector2,index:int)->Array[Vector2]:
	var ring:Array[Vector2]=[]
	for side in 4:
		for k in 4:
			var t:=float(k)/4.0
			var q:=Vector2.ZERO
			match side:
				0:q=Vector2(lerpf(-half.x,half.x,t),-half.y)
				1:q=Vector2(half.x,lerpf(-half.y,half.y,t))
				2:q=Vector2(lerpf(half.x,-half.x,t),half.y)
				3:q=Vector2(-half.x,lerpf(half.y,-half.y,t))
			var fx:=clampf(absf(q.x)/half.x,0.0,1.0)
			var fz:=clampf(absf(q.y)/half.y,0.0,1.0)
			var phase:=float(side*4+k+index*17)
			# The two shelves overlap along the main rock's left edge.
			# Its walking lip there must not overhang the lower step.
			var mx:=.000005 if index==0 and q.x<0.0 else .035+.023*sin(phase*2.89)
			var mz:=.028+.017*sin(phase*1.91+.2)
			if index==0 and (q.x<-.9*half.x or (q.y>0.0 and q.x<=0.0)):mz=.000005
			var x_margin:=mx if fx>.999 else 0.0
			var z_margin:=mz if fz>.999 else 0.0
			ring.append(q+Vector2(signf(q.x)*x_margin,signf(q.y)*z_margin))
	return ring

static func mesh_for(index:int)->ArrayMesh:
	var spec:Dictionary=SPECS[index]
	var size:Vector3=spec.collision_size
	var origin:Vector3=spec.visual_origin
	var offset:Vector3=spec.collision_origin-origin
	var b:=Basis(Vector3.UP,spec.yaw)
	var half:=Vector2(size.x,size.z)*.5
	var outline:=_outline(half,index)
	var top:float=size.y*.5
	var lower:float=-offset.y
	var rows:Array=[]
	for layer in 4:
		var row:Array[Vector3]=[]
		for j in N:
			var q:Vector2=outline[j]
			var phase:=float(j+index*41)
			var radial:=q.normalized()
			var on_join:=index==0 and (q.x<-.9*half.x or (q.y>.9*half.y and q.x<=0.0))
			var p:=q
			var y:=top
			match layer:
				0:
					y=top-.002+.003*sin(phase*3.29)
				1:
					# A real worn shoulder immediately beneath the top.
					# At the interlocking step, curve down rather than
					# extending a new unsupported high ledge.
					p+=radial*(-.035 if on_join else .055+.034*sin(phase*1.7))
					y=top-(.23 if on_join else .075+.018*cos(phase*2.3))
				2:
					p+=radial*(-.040 if on_join else .12+.067*sin(phase*2.43))
					y=lerpf(top,lower,.48+.065*sin(phase*1.21))
				3:
					p*=.94+.035*sin(phase*1.9)
					y=lower-.025+.018*sin(phase*2.7)
			row.append(offset+b*Vector3(p.x,y,p.y))
		rows.append(row)
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var inside:=offset+Vector3(0,(top+lower)*.5,0)
	var top_center:=offset+Vector3(0,top-.003,0)
	var bottom_center:=offset+Vector3(0,lower-.025,0)
	for j in N:
		var k:=(j+1)%N
		_tri(st,top_center,rows[0][j],rows[0][k],inside)
		for i in 3:
			_quad(st,rows[i][j],rows[i+1][j],rows[i+1][k],rows[i][k],inside)
		_tri(st,bottom_center,rows[3][k],rows[3][j],inside)
	st.generate_normals()
	return st.commit()
