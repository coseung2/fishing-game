extends RefCounted
## Small coastal building joinery in actual facade-local metres.
## Low-sided cylinders and boxes avoid high bevel overdraw; no RNG.
const Mesher=preload('res://assets/AquariumMeshes.gd')
static func _append(tool:SurfaceTool,mesh:Mesh,tf:Transform3D)->void:
	var ar:=mesh.surface_get_arrays(0)
	var v:PackedVector3Array=ar[Mesh.ARRAY_VERTEX]
	var n:PackedVector3Array=ar[Mesh.ARRAY_NORMAL]
	var uv:PackedVector2Array=ar[Mesh.ARRAY_TEX_UV]
	var ix:PackedInt32Array=ar[Mesh.ARRAY_INDEX] if ar[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
	var ct:=ix.size() if not ix.is_empty() else v.size()
	for i in ct:
		var j:int=ix[i] if not ix.is_empty() else i
		Mesher._vert(tool,tf*v[j],(tf.basis*n[j]).normalized(),uv[j])
static func box(tool:SurfaceTool,at:Transform3D,p:Vector3,size:Vector3,basis:=Basis.IDENTITY)->void:
	var m:=BoxMesh.new()
	m.size=size
	_append(tool,m,at*Transform3D(basis,p))
static func rod(tool:SurfaceTool,at:Transform3D,a:Vector3,b:Vector3,radius:float,sides:=8)->void:
	var v:=b-a
	if v.length_squared()<1e-8:return
	var y:=v.normalized()
	var x:=y.cross(Vector3.FORWARD).normalized()
	if x.length_squared()<.01:x=y.cross(Vector3.RIGHT).normalized()
	var z:=x.cross(y).normalized()
	var m:=CylinderMesh.new()
	m.top_radius=radius;m.bottom_radius=radius;m.height=v.length()
	m.radial_segments=sides;m.rings=0
	_append(tool,m,at*Transform3D(Basis(x,y,z),(a+b)*.5))
static func window(tools:Dictionary,turn:Transform3D,x:float,low:float,sill:float,head:float,wide:float,bay:float,deep:float,seed_value:int,side:int,floor_no:int,bay_no:int,has_ac:bool)->void:
	var mid:=low+(sill+head)*.5
	var h:=head-sill
	for edge:float in [-1.,1.]:
		box(tools.seal,turn,Vector3(x+edge*(wide*.5-.025),mid,deep-.176),Vector3(.032,h-.06,.025))
		box(tools.seal,turn,Vector3(x,mid+edge*(h*.5-.025),deep-.176),Vector3(wide-.06,.028,.025))
	for edge:float in [-1.,1.]:box(tools.steel,turn,Vector3(x+edge*wide*.255,mid,deep-.14),Vector3(.024,h-.1,.032))
	box(tools.trim,turn,Vector3(x,mid-.04,deep-.105),Vector3(wide-.04,.038,.04))
	var style:=posmod(seed_value*31+side*17+floor_no*13+bay_no*7,11)
	if style in [0,1,2] and wide>.8:
		var sign_x:float=-1.0 if style==1 else 1.0
		var panel_w:=wide*.42
		var sx:=x+sign_x*(wide*.5-panel_w*.5-.025)
		var sy0:=low+sill+.04;var sy1:=low+head-.04
		for xx:float in [sx-panel_w*.5,sx+panel_w*.5]:box(tools.shutter,turn,Vector3(xx,(sy0+sy1)*.5,deep+.035),Vector3(.036,sy1-sy0,.06))
		for yy:float in [sy0,sy1]:box(tools.shutter,turn,Vector3(sx,yy,deep+.035),Vector3(panel_w,.036,.06))
		var count:=maxi(5,int((sy1-sy0)/.10))
		for j in count:
			var yy:=lerpf(sy0+.06,sy1-.06,float(j)/float(count-1))
			box(tools.shutter,turn,Vector3(sx,yy,deep+.042),Vector3(panel_w-.045,.045,.066),Basis(Vector3.RIGHT,-.39))
		box(tools.steel,turn,Vector3(sx-panel_w*.36,mid,deep+.09),Vector3(.05,.12,.028))
	if has_ac and sill>.7 and bay>1.2:
		var ax:=x+(.16 if style%2 else -.16)
		var ay:=low+.47;var az:=deep+.19
		box(tools.trim,turn,Vector3(ax,ay,az),Vector3(.78,.53,.31))
		box(tools.seal,turn,Vector3(ax-.12,ay,deep+.348),Vector3(.44,.38,.014))
		rod(tools.seal,turn,Vector3(ax-.12,ay,deep+.354),Vector3(ax-.12,ay,deep+.362),.173,16)
		rod(tools.steel,turn,Vector3(ax-.12,ay,deep+.360),Vector3(ax-.12,ay,deep+.376),.049,12)
		for j in 5:
			var a:=float(j)*TAU/5.
			var pp:=Vector3(ax-.12+.092*sin(a),ay+.092*cos(a),deep+.37)
			box(tools.steel,turn,pp,Vector3(.06,.15,.012),Basis(Vector3.FORWARD,a+.3))
		for j in 7:
			var dy:float=(j-3)*.047
			var width:=2.0*sqrt(maxf(.0,.174*.174-dy*dy))
			box(tools.trim,turn,Vector3(ax-.12,ay+dy,deep+.39),Vector3(width,.011,.016))
		for j in 4:box(tools.steel,turn,Vector3(ax+.23,ay+(j-1.5)*.073,deep+.353),Vector3(.13,.018,.018))
		for dx:float in [-.28,.28]:
			box(tools.steel,turn,Vector3(ax+dx,ay-.29,deep+.14),Vector3(.042,.044,.32))
			box(tools.steel,turn,Vector3(ax+dx,ay-.42,deep+.024),Vector3(.042,.26,.055))
			rod(tools.steel,turn,Vector3(ax+dx,ay-.51,deep+.04),Vector3(ax+dx,ay-.285,deep+.27),.018,6)
		var pipe_x:=ax+.39
		rod(tools.pipe,turn,Vector3(pipe_x,ay-.15,deep+.19),Vector3(pipe_x+.10,ay-.15,deep+.095),.025)
		rod(tools.pipe,turn,Vector3(pipe_x+.10,ay-.15,deep+.095),Vector3(pipe_x+.10,mid-.12,deep+.095),.025)
		rod(tools.pipe,turn,Vector3(pipe_x+.10,mid-.12,deep+.095),Vector3(pipe_x+.10,mid-.12,deep+.015),.025)
static func rain_pipe(tools:Dictionary,turn:Transform3D,long:float,deep:float,tall:float,seed_value:int,side:int)->void:
	var x:=long*.5-.22
	if posmod(seed_value+side,2)==0:x=-x
	var z:=deep+.09
	rod(tools.pipe,turn,Vector3(x,tall-.18,z),Vector3(x,.26,z),.042,10)
	rod(tools.pipe,turn,Vector3(x,tall-.18,z),Vector3(x,tall+.03,deep+.02),.044,10)
	rod(tools.pipe,turn,Vector3(x,.26,z),Vector3(x,.15,z+.22),.044,10)
	for i in range(1,int(tall/1.55)+1):
		box(tools.steel,turn,Vector3(x,i*1.55,deep+.035),Vector3(.15,.035,.067))
		rod(tools.pipe,turn,Vector3(x,i*1.55-.035,z),Vector3(x,i*1.55+.035,z),.048,10)
