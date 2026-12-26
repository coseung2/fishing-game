extends RefCounted
## Metric original models from field-guide silhouettes, never textured planes.
## +Z is tail, -Z is beak; closed lofts meet beneath the feathers. Each loft has
## an explicitly oriented cap at both ends, a material coordinate and normals.
const PALE:=Color("e2e3dd")
const GREY:=Color("a8b1ae")
const CAP:=Color("242927")
const BILL:=Color("d8ac39")
const RED:=Color("a73932")
const GOLD:=Color("cfab43")
const BLUE:=Color("375c74")

static func vertex(st:SurfaceTool,p:Vector3,n:Vector3,col:Color,uv:Vector2) -> void:
	st.set_color(col); st.set_uv(uv); st.set_normal(n.normalized()); st.add_vertex(p)

static func tube(st:SurfaceTool,pts:Array,rx:Array,rz:Array,axis:Vector3,base:Array,
		nside:=8,cap_head:=false) -> void:
	var points:=PackedVector3Array();var normals:=PackedVector3Array();var colors:=PackedColorArray();var uvs:=PackedVector2Array()
	for j in pts.size():
		var ax:Vector3=(pts[mini(pts.size()-1,j+1)]-pts[maxi(0,j-1)]).normalized()
		var u:Vector3=(axis-axis.dot(ax)*ax).normalized()
		var v:Vector3=ax.cross(u).normalized()
		for k in nside:
			var a:=TAU*k/nside
			var n:Vector3=(u*cos(a)/rx[j]+v*sin(a)/rz[j]).normalized()
			points.append(pts[j]+u*cos(a)*rx[j]+v*sin(a)*rz[j])
			normals.append(n);uvs.append(Vector2(float(j)/float(pts.size()-1),float(k)/nside))
			var col:Color=base[mini(j,base.size()-1)]
			if cap_head:
				var crown:=smoothstep(-.08,.38,n.y) * smoothstep(-.16,-.118,(pts[j] as Vector3).z)
				col=col.lerp(CAP,crown)
			colors.append(col.darkened(.075*maxf(0.,-n.y)))
	for j in range(pts.size()-1):
		for k in nside:
			var a:=j*nside+k;var b:=j*nside+(k+1)%nside
			for ix in [a,a+nside,b,b,a+nside,b+nside]:
				vertex(st,points[ix],normals[ix],colors[ix],uvs[ix])
	for end in 2:
		var j:=0 if end==0 else pts.size()-1;var other:=1 if end==0 else j-1
		var n:Vector3=(pts[j]-pts[other]).normalized()
		for k in nside:
			var i:=j*nside+k;var h:=j*nside+(k+1)%nside
			vertex(st,pts[j],n,colors[i],Vector2(.5,.5))
			for ix in ([i,h] if end==0 else [h,i]):
				vertex(st,points[ix],n,colors[ix],uvs[ix])

static func make_tern() -> ArrayMesh:
	var s:=SurfaceTool.new();s.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Narrow fuselage and dark crown with white forehead over the straw-yellow bill.
	tube(s,[Vector3(0,.005,-.084),Vector3(0,.004,-.048),Vector3(0,.001,.005),Vector3(0,.004,.055),Vector3(0,.014,.091)],[.014,.027,.030,.021,.008],[.019,.031,.032,.022,.009],Vector3.RIGHT,[PALE,PALE,GREY,GREY,GREY],12)
	tube(s,[Vector3(0,.024,-.146),Vector3(0,.028,-.133),Vector3(0,.029,-.112),Vector3(0,.022,-.09),Vector3(0,.016,-.07)],[.005,.017,.024,.020,.012],[.004,.014,.023,.02,.012],Vector3.RIGHT,[PALE],12,true)
	tube(s,[Vector3(0,.023,-.138),Vector3(0,.023,-.159),Vector3(0,.021,-.177)],[.007,.004,.0007],[.006,.0035,.0007],Vector3.RIGHT,[BILL,BILL,Color("a28c45")],8)
	for sx:float in [-1.,1.]:
		# Downstretched arm, sharply flexed wrist, tapering/overlapping primaries.
		tube(s,[Vector3(.016*sx,.015,-.039),Vector3(.064*sx,.028,-.032),Vector3(.121*sx,.034,-.061),Vector3(.157*sx,.026,-.038),Vector3(.178*sx,.017,-.013)],[.040,.044,.034,.023,.012],[.012,.012,.009,.007,.0028],Vector3.BACK,[GREY,GREY,GREY,GREY,CAP],10)
		for f in 6:
			var t:=float(f)/5.
			var root:=Vector3((.143-.021*t)*sx,.027-.008*t,-.065+.069*t)
			var tip:=Vector3((.252-.055*t*t)*sx,.009-.003*t,-.025+.102*t)
			tube(s,[root,root.lerp(tip,.61)+Vector3.UP*.003,tip],[.011,.010,.0008],[.0035,.0023,.00055],Vector3.BACK,[GREY,GREY.lerp(CAP,.26+.24*(1.-t)),CAP.lerp(GREY,t*.48)],6)
		# Distinct pointed fork, not a gull's broad wedge.
		tube(s,[Vector3(sx*.005,.010,.064),Vector3(sx*.019,.012,.095),Vector3(sx*.033,.013,.133)],[.010,.010,.001],[.004,.0027,.0008],Vector3.RIGHT,[GREY,PALE,PALE],8)
		# Eyes are a separate dark recessed globe just forward of the trailing cap.
		tube(s,[Vector3(sx*.0208,.031,-.119),Vector3(sx*.0238,.031,-.119),Vector3(sx*.0248,.031,-.119)],[.002,.0029,.0011],[.002,.0029,.0011],Vector3.BACK,[CAP,Color("111411"),CAP],6)
	s.index();return s.commit()

static func make_macaw() -> ArrayMesh:
	var s:=SurfaceTool.new();s.begin(Mesh.PRIMITIVE_TRIANGLES)
	tube(s,[Vector3(0,.03,-.13),Vector3(0,.008,-.064),Vector3(0,0,.029),Vector3(0,.018,.126),Vector3(0,.026,.178)],[.038,.063,.062,.043,.019],[.050,.073,.063,.043,.017],Vector3.RIGHT,[RED,RED,RED,Color("96382f"),RED],12)
	tube(s,[Vector3(0,.047,-.201),Vector3(0,.061,-.177),Vector3(0,.072,-.137),Vector3(0,.045,-.096)],[.016,.038,.048,.038],[.022,.045,.050,.035],Vector3.RIGHT,[Color("beafa0"),RED,RED,RED],12)
	# Hooked parrot maxilla / short mandible, not the tern's spear.
	tube(s,[Vector3(0,.059,-.186),Vector3(0,.058,-.210),Vector3(0,.045,-.227),Vector3(0,.018,-.231)],[.026,.022,.015,.002],[.019,.019,.010,.002],Vector3.RIGHT,[Color("c3ad89"),Color("d1bb94"),Color("948878"),CAP],8)
	tube(s,[Vector3(0,.033,-.183),Vector3(0,.024,-.199),Vector3(0,.024,-.214)],[.021,.017,.003],[.014,.012,.003],Vector3.RIGHT,[CAP,CAP,CAP],8)
	for sx:float in [-1.,1.]:
		tube(s,[Vector3(sx*.036,.016,-.074),Vector3(sx*.116,.049,-.075),Vector3(sx*.251,.070,-.037),Vector3(sx*.322,.051,-.011)],[.069,.083,.076,.045],[.019,.022,.017,.011],Vector3.BACK,[RED,RED,GOLD,Color("547952")],10)
		for n in 8:
			var t:=float(n)/7.
			var r:=Vector3(sx*(.275-.095*t),.060-.026*t,-.079+.155*t)
			var e:=Vector3(sx*(.478-.12*t*t),.013+.015*t,.006+.140*t)
			tube(s,[r,r.lerp(e,.59)+Vector3.UP*.008,e],[.023,.020,.0017],[.007,.0053,.0012],Vector3.BACK,[GOLD,BLUE,BLUE.darkened(.17)],6)
		for n in 3:
			var t:=float(n)/2.
			var r:=Vector3(sx*(.008+.014*t),.015,.129)
			var e:=Vector3(sx*(.022+.041*t),.001,.554-.139*t)
			tube(s,[r,r.lerp(e,.47),e],[.014,.014,.0013],[.005,.003,.0009],Vector3.RIGHT,[RED,Color("95563e"),BLUE],6)
		tube(s,[Vector3(sx*.033,.060,-.174),Vector3(sx*.038,.060,-.174),Vector3(sx*.039,.060,-.174)],[.009,.010,.003],[.010,.010,.003],Vector3.BACK,[Color("cabba7"),Color("c8b9a8"),CAP],8)
	s.index();return s.commit()
