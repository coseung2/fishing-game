extends RefCounted
## The scanned low-water rock bed below Casimbu's existing pedral.
## A closed low mass carved into uneven, wet channels. Visual only; no
## changes to water, original rock instances, collision, cast, or map RNG.
const Rock := preload("res://maps/photoreal/WornStone.gd")
const CELL := .28
const Z0 := -36.0
const Z1 := -17.0
const CHUTES := [-9.5, -2.0, 4.5, 10.5]
const WET := -.035

## Raster the real existing rock surfaces rather than assuming that their
## requested scale is their shape. The source transforms and meshes are read
## only; exactly the same deterministic lie/seated/variant as boulders().
static func _rocks(poses:Array, x0:float, dx:float, dz:float, nx:int, nz:int)->PackedFloat32Array:
	var top:=PackedFloat32Array()
	top.resize(nx*nz)
	top.fill(-INF)
	var meshes:Array=[]
	for k in 6:meshes.append(Rock.of(k,false))
	for k in poses.size():
		if poses[k]==null:continue
		var xf:Transform3D=poses[k]
		var mesh:Mesh=meshes[k%6]
		var box:AABB=xf*mesh.get_aabb()
		if box.end.z<Z0 or box.position.z>Z1:continue
		var a:=mesh.surface_get_arrays(0)
		var verts:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		var faces:PackedInt32Array=a[Mesh.ARRAY_INDEX]
		var points:=PackedVector3Array()
		points.resize(verts.size())
		for i in verts.size():points[i]=xf*verts[i]
		for f in range(0,faces.size(),3):
			var p:=points[faces[f]]
			var q:=points[faces[f+1]]
			var r:=points[faces[f+2]]
			var d:float=(q.x-p.x)*(r.z-p.z)-(q.z-p.z)*(r.x-p.x)
			if absf(d)<.00000001:continue
			var lo_x:=clampi(ceili((minf(p.x,minf(q.x,r.x))-x0)/dx),0,nx-1)
			var hi_x:=clampi(floori((maxf(p.x,maxf(q.x,r.x))-x0)/dx),0,nx-1)
			var lo_z:=clampi(ceili((minf(p.z,minf(q.z,r.z))-Z0)/dz),0,nz-1)
			var hi_z:=clampi(floori((maxf(p.z,maxf(q.z,r.z))-Z0)/dz),0,nz-1)
			for j in range(lo_z,hi_z+1):
				var z:=Z0+j*dz
				for i in range(lo_x,hi_x+1):
					var x:=x0+i*dx
					var u:=((x-p.x)*(r.z-p.z)-(z-p.z)*(r.x-p.x))/d
					var v:=((q.x-p.x)*(z-p.z)-(q.z-p.z)*(x-p.x))/d
					if u>=-.0001 and v>=-.0001 and u+v<=1.0001:
						var y:=p.y+u*(q.y-p.y)+v*(r.y-p.y)
						var at:=j*nx+i
						top[at]=maxf(top[at],y)
	return top

static func _desired(world,id:int,z:float)->float:
	var t:=clampf((z-Z0)/(Z1-Z0),0.0,1.0)
	# Four actual chute axes at the crest, then wander downstream.
	return lerpf(world.cx(world.FALL_Z),world.cx(z),smoothstep(0.0,.35,t))+CHUTES[id]+sin(t*TAU*.68+id*1.8)*.55*sin(PI*t)

## Offline route plan from exact c2a7 original WornStone triangles.
## 5x3 sample buffer, four separated bands, all 72 blocking visuals
## individually add-back-minimal for the conservative depth/width guard.
const PLAN_NX := 111
const PLAN_NZ := 69
const PLAN_X0 := -17.641746439
const PLAN_DX := 0.278467432
const PLAN_DZ := 0.279411765
const PLAN_AFFECTED := [0, 1, 3, 15, 18, 19, 20, 22, 24, 27, 28, 35, 39, 44, 52, 53, 59, 64, 66, 72, 74, 75, 85, 93, 94, 96, 97, 99, 103, 106, 111, 115, 116, 117, 119, 126, 127, 129, 130, 133, 134, 141, 144, 151, 153, 156, 162, 165, 170, 174, 179, 181, 183, 185, 189, 193, 194, 196, 200, 201, 203, 205, 207, 208, 209, 211, 212, 214, 219, 220, 223, 229]
const PLAN_ROUTES := [[11, 10, 9, 8, 7, 118, 229, 340, 451, 562, 673, 784, 895, 1006, 1117, 1228, 1339, 1450, 1561, 1672, 1783, 1894, 2005, 2116, 2227, 2338, 2449, 2560, 2671, 2782, 2783, 2894, 2895, 3006, 3117, 3228, 3339, 3450, 3561, 3672, 3783, 3894, 4005, 4116, 4227, 4338, 4449, 4560, 4671, 4672, 4783, 4894, 5005, 5116, 5227, 5338, 5449, 5560, 5671, 5782, 5893, 6004, 6115, 6226, 6337, 6448, 6559, 6670, 6781, 6892, 7003, 7114, 7225, 7336, 7447, 7558], [40, 151, 262, 373, 484, 595, 706, 817, 928, 1039, 1150, 1261, 1372, 1371, 1482, 1481, 1592, 1703, 1814, 1925, 2036, 2147, 2258, 2369, 2480, 2481, 2592, 2593, 2594, 2705, 2706, 2707, 2818, 2929, 3040, 3151, 3262, 3373, 3374, 3485, 3596, 3707, 3818, 3819, 3930, 4041, 4152, 4263, 4374, 4485, 4596, 4707, 4818, 4929, 5040, 5151, 5262, 5373, 5374, 5485, 5486, 5487, 5488, 5599, 5710, 5821, 5932, 6043, 6154, 6265, 6376, 6487, 6598, 6709, 6820, 6931, 7042, 7153, 7264, 7375, 7486, 7597], [68, 69, 70, 71, 72, 73, 74, 185, 296, 407, 518, 629, 740, 851, 962, 1073, 1184, 1295, 1406, 1517, 1518, 1629, 1740, 1851, 1962, 2073, 2184, 2295, 2406, 2407, 2518, 2629, 2740, 2851, 2962, 3073, 3074, 3185, 3296, 3407, 3518, 3629, 3630, 3741, 3852, 3963, 4074, 4185, 4186, 4297, 4408, 4519, 4630, 4741, 4852, 4853, 4964, 5075, 5186, 5297, 5408, 5519, 5520, 5631, 5742, 5853, 5964, 6075, 6186, 6297, 6408, 6519, 6630, 6741, 6852, 6963, 7074, 7185, 7296, 7407, 7518, 7629], [83, 82, 81, 80, 79, 78, 189, 300, 411, 522, 633, 744, 855, 966, 1077, 1188, 1189, 1190, 1301, 1412, 1523, 1634, 1635, 1746, 1857, 1968, 2079, 2190, 2301, 2302, 2413, 2524, 2525, 2636, 2637, 2748, 2859, 2970, 3081, 3192, 3303, 3414, 3525, 3636, 3747, 3858, 3969, 4080, 4191, 4302, 4413, 4524, 4635, 4746, 4857, 4968, 5079, 5190, 5301, 5412, 5523, 5634, 5745, 5856, 5967, 6078, 6189, 6300, 6411, 6522, 6633, 6744, 6855, 6966, 7077, 7188, 7189, 7300, 7411, 7522, 7633]]
const PLAN_ORIGINS := [Vector3(-14.524731,-0.033074,-21.446705),Vector3(-14.133567,0.119903,-22.758749),Vector3(-2.901355,-0.059948,-26.877527),Vector3(2.758300,-0.094875,-27.674561),Vector3(-9.762673,-0.108637,-34.316135),Vector3(0.966803,-0.003250,-25.882381),Vector3(-10.222585,-0.031352,-28.591026),Vector3(-13.372254,-0.079793,-25.157022),Vector3(-4.487928,-0.085082,-31.777590),Vector3(0.857396,-0.464342,-20.087904),Vector3(-11.469671,-0.165716,-35.055000),Vector3(0.424846,0.017575,-25.861837),Vector3(2.325487,-0.335244,-21.735212),Vector3(-13.528997,0.021324,-24.893757),Vector3(-9.216634,-0.013561,-28.365570),Vector3(5.641976,-0.123895,-24.415979),Vector3(-8.180153,-0.188038,-26.088995),Vector3(-8.663717,-0.036975,-27.477303),Vector3(1.479458,-0.012089,-32.383621),Vector3(2.564530,0.114801,-29.931044),Vector3(-13.842429,0.096622,-17.741934),Vector3(-4.013447,-0.254481,-29.277205),Vector3(-7.318624,-0.211568,-30.401031),Vector3(-9.967119,-0.092249,-31.770340),Vector3(-15.172775,0.063096,-21.436277),Vector3(-10.356075,0.028456,-21.755383),Vector3(-11.843935,0.115367,-27.411360),Vector3(1.887940,0.065602,-33.482563),Vector3(5.452868,0.186569,-29.950706),Vector3(-0.620524,-0.114932,-26.646973),Vector3(1.228718,-0.186696,-33.430351),Vector3(0.071240,-0.134661,-30.740602),Vector3(-1.186392,-0.276786,-25.439146),Vector3(-3.211732,-0.268503,-31.263271),Vector3(0.497972,-0.475098,-18.587589),Vector3(5.210239,0.154319,-32.715302),Vector3(1.448735,-0.830373,-17.664349),Vector3(-11.598523,-0.175039,-32.526073),Vector3(-10.051439,-0.232567,-26.115803),Vector3(4.057880,-0.026780,-24.994928),Vector3(-10.099720,-0.229966,-19.697769),Vector3(-11.927790,-0.157763,-20.267365),Vector3(-14.385259,-0.036736,-33.084522),Vector3(1.340828,-0.208492,-27.897732),Vector3(-5.435272,-0.097603,-31.737928),Vector3(0.268925,-0.487796,-19.120663),Vector3(0.936329,-0.138930,-29.852846),Vector3(-5.119048,-0.283102,-32.505024),Vector3(-9.085292,-0.234958,-27.210909),Vector3(8.363280,0.296884,-28.357534),Vector3(-2.226937,-0.355547,-26.227930),Vector3(-10.460150,-0.238422,-34.291279),Vector3(-4.508059,-0.092030,-29.799479),Vector3(-0.021874,-0.051119,-34.965801),Vector3(7.776574,-0.108304,-21.213043),Vector3(-1.382962,-0.232520,-31.382349),Vector3(-1.545854,-0.108776,-27.778530),Vector3(-0.017553,-0.166645,-22.569490),Vector3(0.162203,-0.162388,-25.961979),Vector3(-6.734952,-0.247452,-31.775330),Vector3(-9.139618,-0.205941,-26.215195),Vector3(4.904271,-0.446175,-19.719730),Vector3(7.964331,-0.116595,-19.101103),Vector3(9.446224,-0.155063,-18.605246),Vector3(-14.157816,-0.087599,-19.628654),Vector3(0.353780,-0.172025,-24.385990),Vector3(5.606772,0.316419,-33.083897),Vector3(-10.972643,-0.181366,-27.703739),Vector3(8.922700,-0.196255,-17.519869),Vector3(-6.198396,-0.642255,-19.174583),Vector3(1.224870,-0.544329,-18.865156),Vector3(-9.541810,-0.105374,-23.501116),Vector3(5.685797,-0.560008,-17.798668),Vector3(6.368443,0.248081,-33.376797),Vector3(-6.090134,-0.185278,-24.475914),Vector3(6.639342,0.254452,-28.321415),Vector3(-8.574384,-0.433632,-20.081480),Vector3(-3.273489,-0.122837,-23.691494),Vector3(7.777940,0.129812,-20.892033),Vector3(-4.921068,-0.066798,-30.907646),Vector3(-10.776564,-0.235794,-27.273937),Vector3(-13.187336,0.037387,-22.486851),Vector3(-8.681372,-0.286727,-31.920876),Vector3(-2.628870,-0.065189,-25.967300),Vector3(1.165439,-0.151650,-27.885500),Vector3(-4.574707,-0.091909,-25.662045),Vector3(8.172049,-0.069142,-18.651031),Vector3(0.913295,-0.157497,-23.651060),Vector3(-7.359200,-0.191605,-25.927401),Vector3(-11.918365,-0.189932,-25.032816),Vector3(1.942603,-0.307651,-24.865557),Vector3(-12.697162,0.101175,-34.992119),Vector3(-5.952668,-0.404126,-20.223345),Vector3(-6.231965,-0.185808,-26.376793),Vector3(-3.798453,-0.454044,-19.964994),Vector3(-11.267036,-0.112859,-24.439720),Vector3(5.840244,-0.148926,-21.285006),Vector3(3.975014,0.002266,-25.583036),Vector3(-12.411801,0.123369,-29.543362),Vector3(-7.065943,-0.162933,-29.658333),Vector3(9.487719,-0.143210,-18.824875),Vector3(-4.116235,-0.575725,-20.456413),Vector3(-8.649902,-0.217578,-25.814270),Vector3(-15.225732,0.162413,-31.386110),Vector3(-8.195561,-0.173211,-27.196371),Vector3(-12.876425,-0.042936,-19.293158),Vector3(-7.806223,-0.260742,-32.204247),Vector3(-9.159661,-0.396373,-18.243193),Vector3(-9.060617,-0.311053,-25.284086),Vector3(2.084781,-0.079137,-21.701126),Vector3(-9.254045,-0.268257,-24.515871),Vector3(0.718680,-0.038690,-34.237808),Vector3(10.121078,0.082150,-19.056404),Vector3(-7.044958,-0.320497,-26.298256),Vector3(-8.020434,-0.041441,-22.333586),Vector3(-13.096553,-0.064230,-19.641970),Vector3(-4.051699,-0.121628,-26.159592),Vector3(-2.887532,-0.031238,-26.380316),Vector3(-8.304380,-0.134806,-34.462761),Vector3(3.049200,0.038807,-29.554218),Vector3(-11.942674,-0.007233,-25.956123),Vector3(3.543231,-0.359808,-20.420643),Vector3(8.140547,0.175056,-23.945530),Vector3(2.366033,-0.899430,-17.807594),Vector3(0.138683,-0.286143,-20.937922),Vector3(-8.675041,-0.545685,-17.398125),Vector3(1.847504,-0.078244,-27.822083),Vector3(6.323575,0.027964,-23.120852),Vector3(9.260120,0.215899,-22.088369),Vector3(3.617997,0.007842,-30.411554),Vector3(-13.773641,0.218271,-24.463089),Vector3(2.235447,-0.240612,-20.904024),Vector3(6.247113,0.108645,-33.952332),Vector3(-6.295499,-0.098988,-22.500814),Vector3(4.819613,0.295621,-30.669640),Vector3(-7.329824,-0.363849,-19.290445),Vector3(-6.889200,-0.278466,-23.555786),Vector3(2.259244,-0.250654,-23.074165),Vector3(-0.950007,0.008040,-31.456802),Vector3(-4.318229,-0.283843,-28.323809),Vector3(-0.306286,-0.533429,-19.700853),Vector3(3.421627,0.141737,-28.213327),Vector3(-10.311872,-0.393807,-17.617558),Vector3(10.175801,-0.123662,-17.869011),Vector3(3.290878,-0.068803,-35.242836),Vector3(6.995984,-0.123373,-24.869551),Vector3(1.519579,0.093478,-29.730844),Vector3(10.344492,0.025061,-17.306644),Vector3(-6.779548,-0.627342,-17.136927),Vector3(-9.654974,-0.300099,-18.388884),Vector3(7.245969,0.119561,-29.843111),Vector3(-6.860714,-0.050566,-28.964106),Vector3(-2.686930,-0.166720,-23.521513),Vector3(2.663802,-0.182619,-21.915674),Vector3(8.021052,0.290334,-34.090179),Vector3(-2.460591,-0.378330,-22.549849),Vector3(-13.773000,-0.123485,-18.082575),Vector3(1.495304,-0.008413,-33.772503),Vector3(-9.627087,-0.218293,-30.699669),Vector3(-3.058595,-0.900905,-17.101290),Vector3(-1.200299,-0.195536,-23.137495),Vector3(7.714740,-0.053098,-25.776289),Vector3(6.100777,0.356065,-33.959743),Vector3(-4.008170,-0.198390,-33.777840),Vector3(-9.327027,-0.264850,-22.717922),Vector3(5.221938,-0.422831,-19.811695),Vector3(-11.881738,0.052717,-30.348200),Vector3(-3.186614,-0.281937,-33.570343),Vector3(-2.254256,-0.119059,-35.076958),Vector3(-0.284098,-0.250675,-28.331417),Vector3(-3.736360,-0.088355,-25.139843),Vector3(-10.388476,-0.063777,-21.715303),Vector3(-11.732563,0.020657,-35.404671),Vector3(-4.286337,-0.377782,-23.659580),Vector3(5.635602,-0.000626,-24.384487),Vector3(1.763441,-0.027784,-22.653933),Vector3(-7.991269,-0.234607,-33.690567),Vector3(-10.485200,-0.161171,-34.182854),Vector3(-8.432495,-0.288265,-28.039093),Vector3(-14.416041,0.032733,-20.082380),Vector3(-9.731214,-0.210203,-26.044226),Vector3(2.642931,-0.163296,-22.919081),Vector3(6.827640,0.055754,-34.778042),Vector3(7.908026,0.088669,-23.707010),Vector3(7.170131,-0.113400,-23.154665),Vector3(-5.515574,-0.336582,-24.883986),Vector3(1.000697,-0.309360,-22.415743),Vector3(-11.426097,-0.223681,-21.047842),Vector3(-4.768348,-0.176019,-31.274158),Vector3(-15.525297,0.119627,-25.647659),Vector3(0.423362,-0.046309,-29.661646),Vector3(-8.682825,-0.456365,-20.366724),Vector3(8.276146,0.269204,-27.842661),Vector3(-15.064631,0.227877,-33.702869),Vector3(-4.669292,-0.116125,-27.858919),Vector3(-1.586190,-0.093771,-31.066723),Vector3(-14.959949,0.067563,-19.778461),Vector3(6.478746,0.041537,-33.498112),Vector3(-11.775346,-0.077522,-26.734615),Vector3(-0.754601,-0.049557,-28.695007),Vector3(4.730174,0.093590,-31.786930),Vector3(-14.086001,-0.081531,-23.282553),Vector3(-9.660014,-0.183107,-29.244694),Vector3(4.691794,0.117141,-28.146242),Vector3(1.955204,-0.416858,-20.928974),Vector3(5.983800,-0.183344,-19.155766),Vector3(-10.471452,-0.116118,-30.928263),Vector3(6.682540,-0.267602,-19.713848),Vector3(-5.389793,-0.053114,-30.448935),Vector3(4.732848,-0.148302,-27.065550),Vector3(3.158317,-0.394800,-21.116430),Vector3(3.624096,-0.243654,-21.748056),Vector3(6.700326,0.327700,-29.850821),Vector3(-2.613474,-0.181678,-32.887672),Vector3(-6.911459,-0.222105,-27.564974),Vector3(-12.028044,0.042198,-25.070051),Vector3(7.799793,0.089049,-34.989002),Vector3(-8.318868,-0.207613,-25.665386),Vector3(-6.967628,-0.177706,-24.288084),Vector3(-4.922784,-0.324064,-22.026102),Vector3(2.738327,0.026292,-31.897274),Vector3(9.640790,-0.187988,-17.508278),Vector3(7.428312,0.224568,-31.927187),Vector3(5.070974,-0.211816,-19.884108),Vector3(-8.698658,-0.282879,-35.113853),Vector3(6.987259,0.337937,-34.567680),Vector3(-7.629846,-0.250479,-27.800011),Vector3(0.531555,-0.203308,-23.576017),Vector3(2.221315,-0.846970,-17.411606),Vector3(5.568089,-0.513075,-17.838852)]

static func _shelf(x:float,z:float)->float:
	# Weathered fault plates, long on the channel axis. Broad flat crowns
	# at distinct levels, with crooked, much narrower recessed fractures.
	var u:=x+1.06*sin(z*.31)+.37*sin(z*.89+.8)
	var v:=z+1.16*sin(x*.36+z*.18)+.28*sin(x*1.13)
	var field:=.57+.27*sin(u*.34+v*.09)+.21*sin(v*.48-u*.12)+.10*sin(u*.81+v*.56)
	var q:=clampf(field,0.,.999)
	var level:=floorf(q*4.)
	var f:=q*4.-level
	var heights:=[.015,.18,.33,.46,.47]
	var flat:float=lerpf(heights[int(level)],heights[int(level)+1],smoothstep(.78,.97,f))
	var seam_a:=1.-smoothstep(.035,.17,absf(sin(u*.63-v*.33+.7)))
	var seam_b:=1.-smoothstep(.025,.13,absf(sin(v*.46+u*.19+1.2)))
	var seam:=maxf(seam_a*.105,seam_b*.075)
	var ripple:=.012*sin(u*3.7+v*1.9)+.006*sin(u*9.8-v*5.1)
	return clampf(flat-seam+ripple,-.13,.485)

## Only small, rounded shoulders already wholly inside the upstream
## cast-blocked reach are lowered into the continuous rock mass. Never
## expand a source footprint or move its contact. Larger erratic boulders
## remain as real, varied-height landmarks above the worn plates.
static func _terrace(x:float,z:float)->float:
	var u:=x+.83*sin(z*.35)+.31*sin(z*.91+x*.19)
	var v:=z+.75*sin(x*.32)+.26*sin(x*1.05+z*.18)
	var s:=v*.44+u*.18+.43*sin(u*.44)+.19*sin(v*.93-u*.25)
	var course:=floorf(s)
	var tread:=s-course
	var dip:=.025*sin(u*.31+course*.92)
	var ledge:=.22+.11*sin(course*1.84)+.055*sin(u*.57+course*.8)
	var rise:=.09+.045*sin(u*.93+course*2.1)
	var crown:=ledge+rise*smoothstep(.11,.28,tread)-rise*.76*smoothstep(.79,.98,tread)
	var joint:=absf(sin(u*.71-v*.18+.56*sin(v*.37)+.18*sin(v*1.11)))
	var opened:=1.-smoothstep(.035,.12,joint)
	var split:=opened*(.045+.035*smoothstep(-.4,.7,sin(v*.71+u*.31)))
	return clampf(crown+dip-split+.009*sin(u*3.7+v*2.1),.025,.455)

static func _settle_plate(world,xf:Transform3D,box:AABB,mask:PackedByteArray,x0:float,dx:float,dz:float,nx:int,nz:int)->Dictionary:
	var a:=xf*box
	if a.end.z>=-21.0 or a.position.z<=Z0+.5 or a.end.y>.87 or a.size.y>1.82 or a.end.y<-.16:return {}
	if not _outside(a,mask,x0,dx,dz,nx,nz):return {}
	if _shelf(xf.origin.x,xf.origin.z)<.12:return {}
	for x in [a.position.x,a.end.x,xf.origin.x]:
		for z in [a.position.z,a.end.z,xf.origin.z]:
			if world.shore(x,z)>-1.1 or maxf(world.height(x,z),world.drawn_height(x,z))>-.14:return {}
	# Shrink world Y only, preserving horizontal placement and the exact
	# lowest support plane. This cannot increase the occupied surface.
	var h:=.36+.23*(.5+.5*sin(xf.origin.x*1.7+xf.origin.z*.93))
	var t:=xf
	t.basis=xf.basis.scaled(Vector3(1.,h,1.))
	var after:=t*box
	t.origin.y+=a.position.y-after.position.y
	after=t*box
	if after.end.y>a.end.y+.0001:return {}
	return {"xf":t,"ratio":h,"old_top":a.end.y,"new_top":after.end.y}

## Conservative physical clearance: the required corridor is five x
## samples by three longitudinal samples. Retain all nonblocking poses
## exactly, move/scale the original blocked visual instances where possible.
static func _lane_mask(nx:int,nz:int,routes:Array)->PackedByteArray:
	var mask:=PackedByteArray()
	mask.resize(nx*nz)
	for path:PackedInt32Array in routes:
		for at in path:
			var j:=int(at/nx)
			var i:=at%nx
			for dj in [-1,0,1]:
				for di in [-2,-1,0,1,2]:
					if j+dj>=0 and j+dj<nz and i+di>=0 and i+di<nx:mask[(j+dj)*nx+i+di]=1
	return mask

static func _outside(box:AABB,mask:PackedByteArray,x0:float,dx:float,dz:float,nx:int,nz:int)->bool:
	# Half-cell guard protects triangles between the raster samples.
	var x1:=clampi(floori((box.position.x-x0)/dx-.5),0,nx-1)
	var x2:=clampi(ceili((box.end.x-x0)/dx+.5),0,nx-1)
	var z1:=clampi(floori((box.position.z-Z0)/dz-.5),0,nz-1)
	var z2:=clampi(ceili((box.end.z-Z0)/dz+.5),0,nz-1)
	for j in range(z1,z2+1):
		for i in range(x1,x2+1):
			if mask[j*nx+i]!=0:return false
	return true

static func _move(world,xf:Transform3D,box:AABB,mask:PackedByteArray,x0:float,dx:float,dz:float,nx:int,nz:int)->Dictionary:
	var original_y:float=world.drawn_height(xf.origin.x,xf.origin.z)
	var best:={}
	var best_cost:=INF
	# Prefer retaining the entire actual worn mesh. The only changed things
	# are horizontal visual position/scale and its seated vertical contact.
	# No random sampling, no changed collider, and no altered rock material.
	for factor in [1.0,.88,.74,.60]:
		for mx in [-.45,.45,-.90,.90,-1.35,1.35,-1.80,1.80,-2.25,2.25,-2.70,2.70]:
			for mz in [0.,-.45,.45,-.9,.9]:
				var cost:float=Vector2(mx,mz).length()+3.1*(1.0-factor)
				if cost>=best_cost:continue
				var t:=xf
				t.basis=xf.basis.scaled(Vector3(factor,lerpf(.78,1.0,factor),factor))
				t.origin.x+=mx
				t.origin.z+=mz
				if t.origin.z<Z0 or t.origin.z>Z1 or world.shore(t.origin.x,t.origin.z)>-1.25:continue
				var ground:float=world.drawn_height(t.origin.x,t.origin.z)
				if ground>-.13:continue
				t.origin.y+=ground-original_y
				var a:AABB=t*box
				if a.position.y>ground-.025:
					t.origin.y-=a.position.y-ground+.025
					a=t*box
				if _outside(a,mask,x0,dx,dz,nx,nz):
					best={"xf":t,"scale":factor,"shift":Vector2(mx,mz).length()}
					best_cost=cost
	return best

static func geometry(world,poses:Array)->Dictionary:
	var x0:float=world.cx(Z0)-world.hw(Z0)-1.1
	var x1:float=world.cx(Z1)+world.hw(Z1)+1.1
	var nx:=ceili((x1-x0)/CELL)+1
	var nz:=ceili((Z1-Z0)/CELL)+1
	var dx:float=(x1-x0)/(nx-1)
	var dz:float=(Z1-Z0)/(nz-1)
	# Candidate is tied to the agreed exact original formation, not a
	# blanket policy for future terrain/seed changes.
	if nx!=PLAN_NX or nz!=PLAN_NZ or absf(x0-PLAN_X0)>.001 or absf(dx-PLAN_DX)>.0001 or absf(dz-PLAN_DZ)>.0001 or poses.size()!=PLAN_ORIGINS.size():
		return {"valid":false,"reason":"route geometry source changed"}
	for i in poses.size():
		if (poses[i] as Transform3D).origin.distance_to(PLAN_ORIGINS[i])>.004:return {"valid":false,"reason":"original rock position changed"}
	var base:=PackedFloat32Array()
	base.resize(nx*nz)
	var raw:=PackedFloat32Array()
	raw.resize(nx*nz)
	for j in nz:
		var z:=Z0+j*dz
		for i in nx:
			var x:=x0+i*dx
			var at:=j*nx+i
			raw[at]=world.height(x,z)
			base[at]=world.drawn_height(x,z)
	var routes:Array=[]
	for p:Array in PLAN_ROUTES:routes.append(PackedInt32Array(p))
	var mask:=_lane_mask(nx,nz,routes)
	var transforms:Array=[]
	var old:Array=[]
	var meshes:Array=[]
	for k in 6:meshes.append(Rock.of(k,false))
	for p:Transform3D in poses:
		var t:Transform3D=world.seated([Rock.lie(p)])[0]
		transforms.append(t)
		old.append(t)
	var moved:=0
	var scaled:=0
	var omitted:=0
	var max_shift:=0.
	var kept:=0
	for i in transforms.size():
		if not PLAN_AFFECTED.has(i):
			kept+=1
			continue
		var result:=_move(world,transforms[i],meshes[i%6].get_aabb(),mask,x0,dx,dz,nx,nz)
		if result.is_empty():
			# Only a blocking original visual may be omitted; original
			# RNG and every physical/gameplay query remain unchanged.
			transforms[i]=null
			omitted+=1
		else:
			transforms[i]=result.xf
			moved+=1
			if result.scale<.999:scaled+=1
			max_shift=maxf(max_shift,result.shift)
	var settled:=0
	var settled_rows:Array=[]
	for i in transforms.size():
		if transforms[i]==null:continue
		var result:=_settle_plate(world,transforms[i],meshes[i%6].get_aabb(),mask,x0,dx,dz,nx,nz)
		if result.is_empty():continue
		if transforms[i]==old[i]:
			kept-=1
			moved+=1
		transforms[i]=result.xf
		settled+=1
		settled_rows.append({"index":i,"ratio":result.ratio,"old_top":result.old_top,"new_top":result.new_top})
	var rocks:=_rocks(transforms,x0,dx,dz,nx,nz)
	# Check the actual retained/transformed triangles before adding any
	# candidate mesh or batches. The original source remains fallback.
	for i in mask.size():
		if mask[i]==0:continue
		if base[i]>WET or rocks[i]>maxf(-.15,base[i]+.015)+.003:
			return {"valid":false,"reason":"retained rock or terrain closes required wet lane","cell":i,"base":base[i],"rock":rocks[i]}
	var lows:Array=[]
	var highs:Array=[]
	for path:PackedInt32Array in routes:
		var lo:=PackedInt32Array()
		var hi:=PackedInt32Array()
		lo.resize(nz)
		hi.resize(nz)
		lo.fill(nx)
		hi.fill(-1)
		for at in path:
			var j:=int(at/nx)
			var i:=at%nx
			lo[j]=mini(lo[j],i)
			hi[j]=maxi(hi[j],i)
		lows.append(lo)
		highs.append(hi)
	var top:=PackedVector3Array()
	top.resize(nx*nz)
	for j in nz:
		var z:=Z0+j*dz
		for i in nx:
			var x:=x0+i*dx
			var at:=j*nx+i
			var buried:=minf(raw[at],base[at])-.05
			var d:float=world.shore(x,z)
			# New exposed geometry only where the original terrain is too
			# deep to stand, even using the drawn relief rather than height().
			var depth:=maxf(raw[at],base[at])
			var bank:=smoothstep(.85,2.2,-d)
			var support:=1.0-smoothstep(-.24,-.13,depth)
			var ends:=smoothstep(Z0,Z0+1.6,z)*(1.0-smoothstep(-22.0,-20.0,z))
			var channel:=1.0
			for id in routes.size():
				var lo:int=lows[id][j]
				var hi:int=highs[id][j]
				var distance:=maxf(maxf((lo-i)*dx,(i-hi)*dx),0.0)
				var wet_width:=.60+.17*sin(z*.76+id*1.8)+.09*sin(z*1.51-id)
				channel=minf(channel,smoothstep(wet_width,wet_width+.64,distance))
			var target:=_shelf(x,z)
			var strength:=bank*support*ends*channel
			var core:=smoothstep(.63,.90,strength)*(1.-smoothstep(-.38,-.29,depth))*(1.-smoothstep(-23.5,-22.0,z))
			var bench:=_terrace(x,z)
			target=lerpf(target,maxf(target*.86,bench),core)
			var y:=lerpf(buried,target,strength)
			if mask[at]!=0:y=buried
			if is_finite(rocks[at]):
				# Outboard, channel and downstream guard remain identical.
				# In the strong, deeply submerged-source plate cores the
				# geological mass continues through rounded minor stones:
				# their crowns may be swallowed by the plate while the large
				# boulders remain exposed. No circular depression per stone.
				var recessed:=minf(y,rocks[at]-.055)
				var merge:=maxf(smoothstep(.48,.88,strength)*(1.-smoothstep(-23.0,-21.0,z)),core)
				y=lerpf(recessed,y,merge)
			# At and downstream of the castable boundary the old end fade
			# already puts geometry entirely below the original surface.
			top[at]=Vector3(x,minf(y,.5),z)
	var verts:=top.duplicate()
	for i in top.size():
		var p:=top[i]
		verts.append(Vector3(p.x,minf(minf(base[i],raw[i])-.26,p.y-.24),p.z))
	var faces:=PackedInt32Array()
	var count:=top.size()
	for j in nz-1:
		for i in nx-1:
			var a:=j*nx+i
			var b:=a+1
			var c:=a+nx
			var d:=c+1
			faces.append_array([a,b,c,b,d,c,a+count,c+count,b+count,b+count,c+count,d+count])
	var edge:=PackedInt32Array()
	for i in nx:edge.append(i)
	for j in range(1,nz):edge.append(j*nx+nx-1)
	for i in range(nx-2,-1,-1):edge.append((nz-1)*nx+i)
	for j in range(nz-2,0,-1):edge.append(j*nx)
	for k in edge.size():
		var a:=edge[k]
		var b:=edge[(k+1)%edge.size()]
		faces.append_array([b,a,a+count,b,a+count,b+count])
	return {"valid":true,"top":top,"verts":verts,"faces":faces,"base":base,"raw":raw,"rocks":rocks,"routes":routes,"mask":mask,"transforms":transforms,"source":poses.duplicate(),"original":old,"movement":{"kept":kept,"moved":moved,"scaled":scaled,"omitted":omitted,"max_shift":max_shift,"settled":settled,"settled_rows":settled_rows},"nx":nx,"nz":nz,"x0":x0,"dx":dx,"dz":dz}

static func mesh(data:Dictionary)->ArrayMesh:
	var points:PackedVector3Array=data.verts
	var faces:PackedInt32Array=data.faces
	var normals:=PackedVector3Array()
	normals.resize(points.size())
	for i in range(0,faces.size(),3):
		var a:=faces[i]
		var b:=faces[i+1]
		var c:=faces[i+2]
		var n:=(points[c]-points[a]).cross(points[b]-points[a])
		normals[a]+=n
		normals[b]+=n
		normals[c]+=n
	for i in normals.size():normals[i]=normals[i].normalized()
	var arrays:Array=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=points
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_INDEX]=faces
	var out:=ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return out

## Preserve the portion of a legacy patch outside the approved reach.
## Original local coordinates, UVs, normals and MODEL_MATRIX remain exact.
static func _clip_polygon(poly:Array,xf:Transform3D,limit:float,above:bool)->Array:
	var out:Array=[]
	for i in poly.size():
		var a:Array=poly[i]
		var b:Array=poly[(i+1)%poly.size()]
		var za:float=(xf*(a[0] as Vector3)).z
		var zb:float=(xf*(b[0] as Vector3)).z
		var ina:=za>=limit if above else za<=limit
		var inb:=zb>=limit if above else zb<=limit
		if ina:out.append(a)
		if ina!=inb:
			var t:=clampf((limit-za)/(zb-za),0.,1.)
			out.append([(a[0] as Vector3).lerp(b[0],t),(a[1] as Vector2).lerp(b[1],t),(a[2] as Vector3).lerp(b[2],t)])
	return out

static func keep_outer_foam(world,plane:Mesh,pos:Vector3,turn:float,mat:Material)->void:
	# Kept: reading the plane's own mesh waits for the renderer.
	var arrays:Array=world.keep('outer_foam',_outer_foam.bind(plane,pos,turn))
	if arrays.is_empty():return
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var node:MeshInstance3D=world.draw_mesh(world,mesh,pos,mat)
	node.name="CasimbuRapidsOutsideFoam"
	node.rotation=Vector3(-PI/2,turn,0)
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## The part of a foam plane outside the sculpted bed, as surface arrays.
static func _outer_foam(plane:Mesh,pos:Vector3,turn:float)->Array:
	var rot:=Vector3(-PI/2,turn,0)
	var xf:=Transform3D(Basis.from_euler(rot),pos)
	var a:=plane.surface_get_arrays(0)
	var verts:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
	var nor:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	var idx:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	if idx.is_empty():
		for i in verts.size():idx.append(i)
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count:=0
	for i in range(0,idx.size(),3):
		var tri:Array=[]
		for j in 3:
			var k:=idx[i+j]
			tri.append([verts[k],uv[k],nor[k]])
		for side in [false,true]:
			var poly:=_clip_polygon(tri,xf,Z1 if side else Z0,side)
			for k in range(1,poly.size()-1):
				for row in [poly[0],poly[k],poly[k+1]]:
					st.set_uv(row[1])
					st.set_normal(row[2])
					st.add_vertex(row[0])
				count+=1
	if count==0:return []
	return st.commit_to_arrays()

## Foam follows actual wet lane sections at a drop or in the lee of
## an exposed retained rock. It is never a wide rectangle over the bed.
static func _foam(world,data:Dictionary)->Array:
	var report:Array=[]
	var mat:Material=world.shaded("res://maps/photoreal/RiffleFoam.gdshader",{"speed":1.1,"cover":.62,"opacity":.86})
	var nx:int=data.nx
	var nz:int=data.nz
	var top:PackedVector3Array=data.top
	for id in data.routes.size():
		var path:PackedInt32Array=data.routes[id]
		var last_z:=-99.0
		for k in range(2,path.size()-4):
			var at:=path[k]
			var j:=int(at/nx)
			var ix:=at%nx
			var z:float=top[at].z
			if z-last_z<2.0 or j<3 or j>nz-5:continue
			var drop:=false
			var lee:=false
			for dz in [-1,0,1]:
				for di in [-5,-4,-3,3,4,5]:
					if ix+di<0 or ix+di>=nx:continue
					var n: int=(j+dz)*nx+ix+di
					if data.rocks[n]>.07:lee=true
					if top[n].y-top[at].y>.24:drop=true
			if not drop and not lee:continue
			var st:=SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var line:Array[Vector3]=[]
			var width:=.53+.12*sin(z*.93+id)
			for h in range(k,k+5):line.append(top[path[h]])
			for h in line.size()-1:
				var p:Vector3=line[h]
				var q:Vector3=line[h+1]
				if q.distance_squared_to(p)<.0001:continue
				var u:float=float(h)/(line.size()-1)
				var v:float=float(h+1)/(line.size()-1)
				var side:=Vector2(-(q.z-p.z),q.x-p.x).normalized()*width*.5
				for row in [[p,side,0.,u],[p,-side,1.,u],[q,side,0.,v],[q,side,0.,v],[p,-side,1.,u],[q,-side,1.,v]]:
					var pos:Vector3=row[0]
					var off:Vector2=row[1]
					st.set_uv(Vector2(row[2],row[3]))
					# Rotate the mesh into the river so the shared foam shader's
					# own MODEL_MATRIX flow direction remains downstream (+Z).
					st.add_vertex(Vector3(pos.x+off.x,-pos.z-off.y,.026))
			st.generate_normals()
			var node:=MeshInstance3D.new()
			node.name="CasimbuRapidsGrooveFoam_%d_%d"%[id,report.size()]
			node.mesh=st.commit()
			node.material_override=mat
			node.rotation.x=-PI/2
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			world.add_child(node)
			report.append({"lane":id,"z":z,"width":width,"drop":drop,"lee":lee})
			last_z=z
	return report

static func add(world,poses:Array,tint:Color)->bool:
	var data:Dictionary=world.keep('rapids_bed',func()->Dictionary: return geometry(world,poses)).duplicate()
	if not data.valid:
		world.set_meta("rapids_route_failure",data)
		push_warning("Casimbu rapids bed: route validation failed, original rocks retained: "+str(data))
		world.boulders(poses,tint)
		return false
	var material:Material=Rock.river(tint)
	for k in 6:
		var selected:Array=[]
		for i in range(k,data.transforms.size(),6):
			if data.transforms[i]!=null:selected.append(data.transforms[i])
		if not selected.is_empty():
			var instance:MultiMeshInstance3D=world.batch(Rock.of(k,false),selected,material)
			instance.name="CasimbuRapidsWorn_%d"%k
	var node:=MeshInstance3D.new()
	node.name="CasimbuRapidsRockBed"
	node.mesh=mesh(data)
	node.material_override=material
	world.add_child(node)
	data.foam=_foam(world,data)
	node.set_meta("rapids_bed_geometry",data)
	return true
