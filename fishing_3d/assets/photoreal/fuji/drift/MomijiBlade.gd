extends RefCounted
## A detached Acer palmatum blade: real palmate perimeter, folded upper and
## lower skin, serrations cut out of the silhouette and a tapered petiole.
const LEAF_LENGTH := .055
const THICK := .00013
const TIPS := [-118.,-79.,-40.,0.,39.,76.,116.]
const ANGLES_5 := [-102.,-51.,0.,50.,102.]
const EDGE_STEPS := [Vector2(0,0),Vector2(.24,.18),Vector2(.31,.12),Vector2(.51,.43),Vector2(.58,.35),Vector2(.78,.69),Vector2(.84,.59),Vector2(1,1)]

static func outline(seven:bool) -> PackedVector2Array:
	var tip:Array=TIPS if seven else ANGLES_5
	var points:=PackedVector2Array()
	for i in tip.size():
		var a:=float(tip[i])
		var m0:float=(a+float(tip[i-1]))*.5 if i else -152.
		var m1:float=(a+float(tip[i+1]))*.5 if i+1<tip.size() else 151.
		var peak:=1.0-.36*pow(absf(a)/120.,1.25)
		for side in 2:
			for k in EDGE_STEPS.size():
				if side==1 and k==0: continue # lobe tip belongs only to the left flank
				if side==1 and k==EDGE_STEPS.size()-1: continue # next lobe owns the sinus
				var t:Vector2=EDGE_STEPS[k if side==0 else EDGE_STEPS.size()-1-k]
				var boundary:=m0 if side==0 else m1
				var angle:=deg_to_rad(lerpf(boundary,a,t.x))
				var sinus:=.32-.095*absf(boundary)/155.
				var radius:=lerpf(sinus,peak,t.y)
				points.append(Vector2(sin(angle)*radius,cos(angle)*radius))
	var base_a:=deg_to_rad(151.)
	points.append(Vector2(sin(base_a)*.23,cos(base_a)*.23))
	points.append(Vector2(.02,-.305))
	return points

static func fold(p:Vector2,variant:float)->float:
	# Millimetre-scale cupping with an off-centre curled edge. A turn seen
	# edge-on reveals the bent margin even before the petiole is visible.
	return (.00155-.00365*p.x*p.x+.0029*p.y*p.y+.00485*p.x*p.y
		+.0016*sin(p.y*5.8+variant)*p.x*p.x+.00115*exp(-absf(p.x)*10.)*maxf(0.,p.y))

static func _vertex(p:Vector2,above:bool,variant:float)->Array:
	var scale:=LEAF_LENGTH
	var n:=Vector3(-(fold(p+Vector2(.002,0),variant)-fold(p-Vector2(.002,0),variant))/(.004*scale),
		1.,-(fold(p+Vector2(0,.002),variant)-fold(p-Vector2(0,.002),variant))/(.004*scale)).normalized()
	var height:=fold(p,variant)+(THICK if above else -THICK)
	var at:=Vector3(p.x*scale,height,p.y*scale)
	var tex:=Vector2(.5*clampf(.5+.46*p.x,.025,.975),clampf(.90-.77*p.y,.025,.975))
	var g:=clampf(.92+.085*p.y-.20*maxf(0.,absf(p.x)-.6),.7,1.08)*(1. if above else .82)
	# Vertex values are linear. Same red/brown family as FujiTree.gdshader;
	# its established amber tint and the leaf-surface atlas finish the colour.
	var pigment:=Color("b9542c").srgb_to_linear()
	return [at,n if above else -n,tex,Color(pigment.r*g,pigment.g*g,pigment.b*g)]

static func _tri(st:SurfaceTool,a:Array,b:Array,c:Array,normal:Vector3) -> void:
	# Clockwise seen from outside is Godot's front face.
	var p:Vector3=a[0]
	var wrong:=((b[0] as Vector3)-p).cross((c[0] as Vector3)-p).dot(normal)>0.
	var verts:=[a,c,b] if wrong else [a,b,c]
	for item:Array in verts:
		st.set_normal(item[1]); st.set_uv(item[2]); st.set_color(item[3]); st.add_vertex(item[0])

static func _rim(p:Array,other:Array,reverse:bool)->Array:
	var x:Vector3=p[0]; var z:Vector3=other[0]; var d:=z-x if not reverse else x-z
	var n:=Vector3(-d.z,0,d.x).normalized()
	return [p[0],n,p[2],p[3]]

static func _stem(st:SurfaceTool)->void:
	var line:=[Vector3(0,.00155,-.001),Vector3(.0008,.0025,-.022),Vector3(.0038,.0047,-.040)]
	var rings:=[]
	for j in line.size():
		var ring:=[]
		for i in 5:
			var a:=float(i)*TAU/5.
			var n:=Vector3(cos(a),sin(a),0).normalized()
			var pos:Vector3=line[j]+n*(.00078-float(j)*.00014)
			ring.append([pos,n,Vector2(.245+i*.0008,.95-float(j)*.035),Color("92452e").srgb_to_linear()])
		rings.append(ring)
	for j in 2:
		for i in 5:
			var k:=(i+1)%5
			var u:Array=rings[j][i];var v:Array=rings[j][k]
			var w:Array=rings[j+1][k];var q:Array=rings[j+1][i]
			var n:=((u[1] as Vector3)+(v[1] as Vector3)).normalized()
			_tri(st,u,v,w,n);_tri(st,u,w,q,n)
	for j in [0,2]:
		var n:=Vector3.BACK if j==0 else Vector3.FORWARD
		var c:Array=[line[j],n,Vector2(.246,.94),Color("864031").srgb_to_linear()]
		for i in 5: _tri(st,c,rings[j][i],rings[j][(i+1)%5],n)

static func make(seven:bool)->ArrayMesh:
	var edges:=outline(seven);var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var variant:=.47 if seven else 1.86
	for above in [true,false]:
		var normal:=Vector3.UP if above else Vector3.DOWN
		var c:=_vertex(Vector2.ZERO,above,variant)
		for i in edges.size():
			var a:=edges[i];var b:=edges[(i+1)%edges.size()]
			var r0:=_vertex(a*.50,above,variant);var r1:=_vertex(b*.50,above,variant)
			var q0:=_vertex(a,above,variant);var q1:=_vertex(b,above,variant)
			_tri(st,c,r0,r1,normal); _tri(st,r0,q0,q1,normal); _tri(st,r0,q1,r1,normal)
	for i in edges.size():
		var j:=(i+1)%edges.size()
		var a:=_vertex(edges[i],true,variant);var b:=_vertex(edges[j],true,variant)
		var c:=_vertex(edges[j],false,variant);var d:=_vertex(edges[i],false,variant)
		var u:=_rim(a,b,false);var v:=_rim(b,a,true);var w:=_rim(c,d,true);var q:=_rim(d,c,false)
		_tri(st,u,v,w,u[1]); _tri(st,u,w,q,u[1])
	_stem(st)
	st.index();st.generate_tangents()
	return st.commit()
