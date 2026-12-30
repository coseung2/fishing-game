extends RefCounted
## Closed anatomical lofts, authored to the flying great egret (not gull silhouettes).
## 1.42 m span, tucked S-neck, spear bill, trailing black feet, separated convex primaries.
const FEATHER := Color("e8e6d8")
const DOWN := Color("c8cabd")
const BILL := Color("aa7e32")
const SHANK := Color("353d35")

# Add a triangle clockwise as seen from the outside, with continuous loft normals.
static func tri(st:SurfaceTool, pos:Array, ns:Array, uv:Array, colors:Array, i:int,j:int,k:int, wing:=false) -> void:
	for ix:int in [i,j,k]:
		if wing:
			# Chord across the whole hand, including the seven individual quills.
			# UV.x/y above are feather grain; keep the fold coordinates separate.
			var v:Vector3=pos[ix]
			var tip:=smoothstep(.43,.71,absf(v.x))
			var q:=inverse_lerp(lerpf(-.19,-.045,tip),lerpf(.105,.18,tip),v.z)
			st.set_uv2(Vector2(clampf(q,0.,1.),1.0))
		else:
			st.set_uv2(Vector2.ZERO)
		st.set_color(colors[ix])
		st.set_normal(ns[ix]); st.set_uv(uv[ix]); st.add_vertex(pos[ix])

# A tightly folded neck can make one diagonal concave against the smooth
# normal. Change that quad's diagonal, never one triangle's orientation:
# a flipped triangle leaves three directed edges shared in the same direction.
static func agrees(pos:Array, n:Array, a:int,b:int,c:int)->bool:
	return (pos[b]-pos[a]).cross(pos[c]-pos[a]).dot(n[a]+n[b]+n[c])<0.

# A chain of elliptical sections perpendicular to the centreline. Along a
# wing the fixed cross-axis points to its trailing edge; along the bird, sideways.
static func tube(st:SurfaceTool, centers:Array, radii:Array, axis:Vector3, colors:Array, sides:int, wing:=false) -> void:
	var pos:=[]; var normal:=[]; var uv:=[]; var paint:=[]
	for i in centers.size():
		var direction:Vector3=(centers[mini(i+1,centers.size()-1)]-centers[maxi(0,i-1)]).normalized()
		var u:Vector3=(axis-direction*direction.dot(axis)).normalized()
		var v:=direction.cross(u).normalized()
		var rad:Vector2=radii[i]
		for j in sides:
			var theta:=TAU*j/sides
			var n:Vector3=(cos(theta)*u/rad.x + sin(theta)*v/rad.y).normalized()
			pos.append(centers[i]+cos(theta)*rad.x*u+sin(theta)*rad.y*v)
			normal.append(n); uv.append(Vector2(float(i)/(centers.size()-1),float(j)/sides))
			var c:Color=colors[mini(i,colors.size()-1)]
			paint.append(c.darkened(.11*maxf(0.0,-n.y)))
	for i in centers.size()-1:
		for j in sides:
			var a:=i*sides+j; var b:=i*sides+(j+1)%sides
			var c:=a+sides; var d:=b+sides
			if (not agrees(pos,normal,a,c,b) or not agrees(pos,normal,b,c,d)) and agrees(pos,normal,a,c,d) and agrees(pos,normal,a,d,b):
				tri(st,pos,normal,uv,paint,a,c,d,wing)
				tri(st,pos,normal,uv,paint,a,d,b,wing)
			else:
				tri(st,pos,normal,uv,paint,a,c,b,wing)
				tri(st,pos,normal,uv,paint,b,c,d,wing)
	for end in 2:
		var i:=0 if end==0 else centers.size()-1
		var j:=1 if end==0 else i-1
		var n:Vector3=(centers[i]-centers[j]).normalized()
		# Duplicate cap normals so a cut end cannot invert or soften the edge.
		for k in sides:
			var v0:Vector3=pos[i*sides+k]; var v1:Vector3=pos[i*sides+(k+1)%sides]
			tri(st,[centers[i],v0,v1],[n,n,n],[Vector2(.5,.5),Vector2.ZERO,Vector2.ONE],
				[paint[i*sides],paint[i*sides+k],paint[i*sides+(k+1)%sides]],0,1 if end==0 else 2,2 if end==0 else 1,wing)

static func make() -> ArrayMesh:
	var s:=SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Breast/shoulder mass to tucked rump and tail.
	tube(s,[Vector3(0,.012,-.247),Vector3(0,-.014,-.17),Vector3(0,.002,-.025),Vector3(0,.035,.11),Vector3(0,.059,.267),Vector3(0,.074,.347)],
		[Vector2(.035,.044),Vector2(.077,.093),Vector2(.083,.107),Vector2(.072,.076),Vector2(.045,.03),Vector2(.012,.009)],Vector3.RIGHT,[DOWN,FEATHER,FEATHER,FEATHER,DOWN,DOWN],10)
	# Folded neck forms the projecting keel below a second, higher head.
	tube(s,[Vector3(0,-.037,-.153),Vector3(0,-.052,-.224),Vector3(0,-.027,-.275),Vector3(0,.066,-.235),Vector3(0,.104,-.287),Vector3(0,.102,-.335)],
		[Vector2(.047,.044),Vector2(.041,.043),Vector2(.034,.037),Vector2(.029,.031),Vector2(.027,.029),Vector2(.031,.034)],Vector3.RIGHT,[DOWN,FEATHER,DOWN,FEATHER,FEATHER,FEATHER],8)
	tube(s,[Vector3(0,.101,-.286),Vector3(0,.116,-.328),Vector3(0,.112,-.361),Vector3(0,.105,-.381)],
		[Vector2(.022,.02),Vector2(.037,.033),Vector2(.034,.025),Vector2(.016,.014)],Vector3.RIGHT,[FEATHER],9)
	tube(s,[Vector3(0,.103,-.359),Vector3(0,.103,-.395),Vector3(0,.101,-.466),Vector3(0,.105,-.492)],
		[Vector2(.017,.017),Vector2(.014,.013),Vector2(.006,.005),Vector2(.001,.001)],Vector3.RIGHT,[Color("91a35c"),BILL,BILL,Color("634e34")],6)
	for sign_x:float in [-1.,1.]:
		tube(s,[Vector3(sign_x*.048,.04,-.08),Vector3(sign_x*.18,.077,-.066),Vector3(sign_x*.33,.049,-.067),Vector3(sign_x*.46,.036,-.031),Vector3(sign_x*.55,.028,.027)],
			[Vector2(.115,.032),Vector2(.145,.031),Vector2(.119,.025),Vector2(.089,.016),Vector2(.043,.009)],Vector3.BACK,[DOWN,FEATHER,FEATHER,FEATHER,DOWN],10,true)
		# Curved, individually tapered primary feathers, overlapping proximally.
		for n in 7:
			var t:=n/6.0
			var base:=Vector3(sign_x*(.448-.092*t),.035-.006*t,-.072+.174*t)
			var tip:=Vector3(sign_x*(.710-.113*t*t),.008+.014*t,-.016+.213*t)
			var mid:=base.lerp(tip,.61)+Vector3(0,.007,0)
			tube(s,[base,mid,tip],[Vector2(.024,.0085),Vector2(.019,.0065),Vector2(.0022,.0021)],Vector3.BACK,
				[FEATHER,FEATHER.darkened(.025*t),DOWN],6,true)
		var leg:=Vector3(sign_x*.025,-.02,.14)
		var joint:=Vector3(sign_x*.028,-.074,.283)
		var foot:=Vector3(sign_x*.033,-.084,.51)
		tube(s,[leg,joint,foot],[Vector2(.012,.015),Vector2(.011,.009),Vector2(.005,.005)],Vector3.RIGHT,[SHANK],6)
		for toe in 3:
			tube(s,[foot,foot+Vector3(sign_x*(toe-1)*.018,-.006,.062-.012*absi(toe-1))],[Vector2(.0035,.0035),Vector2(.0012,.0012)],Vector3.RIGHT,[SHANK],4)
	s.index()
	return s.commit()
