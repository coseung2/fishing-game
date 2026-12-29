extends RefCounted
## Small coastal building joinery in actual facade-local metres.
## Low-sided cylinders and boxes avoid high bevel overdraw; no RNG.
const Mesher=preload('res://assets/AquariumMeshes.gd')
## The box (0) and the cylinders (by side count) every piece is cut from, one
## unit across: asking the renderer for each new pane and rod waits.
static var _units:={}
static var _units_lock:=Mutex.new()
static func unit(sides:int)->Array:
	_units_lock.lock()
	var found:Array=_units.get(sides,[])
	_units_lock.unlock()
	if not found.is_empty():return found
	if sides==0:
		var b:=BoxMesh.new()
		b.size=Vector3.ONE
		found=b.surface_get_arrays(0)
	else:
		var c:=CylinderMesh.new()
		c.top_radius=1.;c.bottom_radius=1.;c.height=1.
		c.radial_segments=sides;c.rings=0
		found=c.surface_get_arrays(0)
	_units_lock.lock()
	_units[sides]=found
	_units_lock.unlock()
	return found
static func _append(tool:SurfaceTool,ar:Array,size:Vector3,tf:Transform3D,tint:=Color.WHITE)->void:
	var v:PackedVector3Array=ar[Mesh.ARRAY_VERTEX]
	var n:PackedVector3Array=ar[Mesh.ARRAY_NORMAL]
	var uv:PackedVector2Array=ar[Mesh.ARRAY_TEX_UV]
	var ix:PackedInt32Array=ar[Mesh.ARRAY_INDEX] if ar[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
	var ct:=ix.size() if not ix.is_empty() else v.size()
	for i in ct:
		var j:int=ix[i] if not ix.is_empty() else i
		Mesher._vert(tool,tf*(v[j]*size),(tf.basis*n[j]).normalized(),uv[j],tint)
static func box(tool:SurfaceTool,at:Transform3D,p:Vector3,size:Vector3,basis:=Basis.IDENTITY,tint:=Color.WHITE)->void:
	_append(tool,unit(0),size,at*Transform3D(basis,p),tint)
static func rod(tool:SurfaceTool,at:Transform3D,a:Vector3,b:Vector3,radius:float,sides:=8)->void:
	var v:=b-a
	if v.length_squared()<1e-8:return
	var y:=v.normalized()
	var x:=y.cross(Vector3.FORWARD).normalized()
	if x.length_squared()<.01:x=y.cross(Vector3.RIGHT).normalized()
	var z:=x.cross(y).normalized()
	_append(tool,unit(sides),Vector3(radius,v.length(),radius),at*Transform3D(Basis(x,y,z),(a+b)*.5))
## Closed individual glazing panes, not a transparent solid box.
static func glazing()->StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.vertex_color_use_as_albedo=true
	m.roughness=.23
	m.metallic=0.
	m.metallic_specular=.68
	return m
static func frame_material()->StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.albedo_color=Color('b4b8b2')
	m.roughness=.46
	m.metallic=.18
	return m
static func gasket_material()->StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.albedo_color=Color('202729')
	m.roughness=.83
	m.metallic_specular=.18
	return m
static func glazed_opening(tools:Dictionary,turn:Transform3D,x:float,y:float,h:float,w:float,deep:float,count:int,style:int,recess:float)->void:
	var pitch:=w/float(count)
	var bar:=.044
	
	# Boat uses its original opaque backing; architectural glazing has actual
	# curtain/room behind it, so only perimeter gaskets may occlude the glass.
	if not tools.has('arch_glass'):box(tools.seal,turn,Vector3(x,y,deep-recess-.024),Vector3(w,h,.025))
	for k in count:
		var px:=x-w*.5+(float(k)+.5)*pitch
		var tint:Color=[Color('26343b'),Color('35454a'),Color('263a3c'),Color('43504f')][posmod(style+k*3,4)]
		box(tools.get('arch_glass',tools.glass),turn,Vector3(px,y,deep-recess),Vector3(pitch-bar-.008,h-.094,.012),Basis.IDENTITY,tint.srgb_to_linear())
		for edge:float in [-1.,1.]:
			box(tools.seal,turn,Vector3(px+edge*(pitch*.5-.023),y,deep-recess+.01),Vector3(.014,h-.06,.018))
			box(tools.seal,turn,Vector3(px,y+edge*(h*.5-.041),deep-recess+.01),Vector3(pitch-.055,.014,.018))
	for k in count+1:
		var jx:=clampf(x-w*.5+float(k)*pitch,x-w*.5+bar*.5,x+w*.5-bar*.5)
		box(tools.frame,turn,Vector3(jx,y,deep-recess*.5+.004),Vector3(bar,h,recess+.012))
	for edge:float in [-1.,1.]:
		box(tools.frame,turn,Vector3(x,y+edge*(h*.5-bar*.5),deep-recess*.5+.004),Vector3(w-bar*2.,bar,recess+.012))
static func window(tools:Dictionary,turn:Transform3D,x:float,low:float,sill:float,head:float,wide:float,bay:float,deep:float,seed_value:int,side:int,floor_no:int,bay_no:int,has_ac:bool,insert_hook:Callable=Callable())->void:
	var mid:=low+(sill+head)*.5
	var h:=head-sill
	var style:=posmod(seed_value*31+side*17+floor_no*13+bay_no*7,11)
	# Optional deep-room window: the hook removes the old panes, curtains,
	# backing card and sill in favour of its own modelled window. Shutters,
	# AC units and the exterior rain stain remain.
	var inserted:=insert_hook.is_valid() and bool(insert_hook.call(turn*Transform3D(Basis(),Vector3(x,low+sill,deep)),Vector2(wide,h),style,seed_value,side,floor_no,bay_no))
	if not inserted:
		glazed_opening(tools,turn,x,mid,h,wide,deep-.04,2,style,.155)
		if tools.has('arch_glass'):window_arch(tools,turn,x,low,sill,head,wide,deep,style)
		box(tools.wall,turn,Vector3(x,low+sill-.044,deep-.02),Vector3(wide+.15,.07,.25),Basis(Vector3.RIGHT,.085))
		box(tools.frame,turn,Vector3(x,low+sill-.081,deep+.103),Vector3(wide+.11,.025,.025))
	elif tools.has('arch_stain'):
		var drop:=.27+float(style%4)*.075
		box(tools.arch_stain,turn,Vector3(x,low+sill-drop*.5-.10,deep+.002),Vector3(wide*.74,drop,.006),Basis.IDENTITY,Color(.33,.34,.31,.66))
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
			rod(tools.oxide,turn,Vector3(ax+dx,ay-.51,deep+.04),Vector3(ax+dx,ay-.285,deep+.27),.018,6)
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
		box(tools.oxide if posmod(seed_value+i,4)==0 else tools.steel,turn,Vector3(x,i*1.55,deep+.035),Vector3(.15,.035,.067))
		rod(tools.pipe,turn,Vector3(x,i*1.55-.035,z),Vector3(x,i*1.55+.035,z),.048,10)

## Large-scale joinery and service architecture. Dimensions are facade-local;
## no screen coordinates, no global RNG or new collision shapes.
static func mass_band(tools:Dictionary,turn:Transform3D,long:float,deep:float,low:float,seed_value:int)->void:
	var tone:=.82 if seed_value%2==0 else .67
	box(tools.arch_band,turn,Vector3(0,low+.07,deep+.065),Vector3(long+.16,.30,.21),Basis.IDENTITY,Color(tone,tone,tone))
	box(tools.arch_band,turn,Vector3(0,low+.25,deep+.11),Vector3(long+.28,.065,.32))
	box(tools.arch_band,turn,Vector3(0,low-.10,deep+.072),Vector3(long+.14,.045,.17))

static func doorfront(tools:Dictionary,turn:Transform3D,x:float,sill:float,head:float,wide:float,deep:float,style:int,opaque_entry:bool=true)->void:
	var h:=head-sill
	var mid:=(head+sill)*.5
	if style%2==0:
		if not opaque_entry:return
		# Recessed shutter on the actual opening, separate guide channels.
		var ct:=maxi(3,int(h/.096))
		for i in ct:
			var yy:=sill+(i+.5)*h/ct
			box(tools.shutter,turn,Vector3(x,yy,deep-.146),Vector3(wide-.04,h/ct*.85,.055))
		for dx:float in [-1.,1.]:
			box(tools.frame,turn,Vector3(x+dx*(wide*.5-.02),mid,deep-.095),Vector3(.06,h,.10))
		box(tools.arch_band,turn,Vector3(x,head-.06,deep+.045),Vector3(wide+.14,.18,.23))
	else:
		# Framed actual sliding entry, lower kick panels.
		for dx:float in [-1.,1.]:
			var xx:=x+dx*wide*.25
			box(tools.arch_glass,turn,Vector3(xx,mid+.13,deep-.141),Vector3(wide*.47,h-.44,.012),Basis.IDENTITY,Color('7b8d8b').srgb_to_linear())
			if opaque_entry:
				box(tools.shutter,turn,Vector3(xx,sill+.14,deep-.125),Vector3(wide*.47,.27,.038))
		if not opaque_entry:return
		for xx:float in [x-wide*.5,x,x+wide*.5]:
			box(tools.frame,turn,Vector3(xx,mid,deep-.09),Vector3(.036,h,.09))
	# Overhead awning, twin braces anchored above the occupied ground path.
	var z:=deep+.31
	box(tools.roof,turn,Vector3(x,head+.17,z),Vector3(wide+.82,.09,.84),Basis(Vector3.RIGHT,.13))
	for xx:float in [x-wide*.44,x+wide*.44]:
		rod(tools.steel,turn,Vector3(xx,head+.50,deep+.04),Vector3(xx,head+.16,deep+.66),.023)
	box(tools.arch_band,turn,Vector3(x,head+.08,deep+.69),Vector3(wide+.80,.15,.055))

static func window_arch(tools:Dictionary,turn:Transform3D,x:float,low:float,sill:float,head:float,wide:float,deep:float,style:int)->void:
	var mid:=low+(sill+head)*.5
	var h:=head-sill
	# Curtains sit behind each recessed pane, visible through genuine glazing.
	var curtain:=Color('b7aa91') if style%3==0 else (Color('b9c4bc') if style%3==1 else Color('8f8a81'))
	var part:=.42 if style%4==0 else (.22 if style%4==1 else .12)
	for sign_x:float in [-1.,1.]:
		var cx:=x+sign_x*(wide*.5-wide*part*.5)
		for j in 5:
			var px:=cx+wide*part*((j+.5)/5.-.5)
			box(tools.arch_curtain,turn,Vector3(px,mid,deep-.226+float(j%2)*.006),Vector3(wide*part/5.,h-.10,.008),Basis.IDENTITY,curtain.srgb_to_linear())
	# Casement partially open on selected bays; within sill/trim projection.
	if style%5==0:
		var axis:=Basis(Vector3.UP,.37)
		var px:=x-wide*.25
		box(tools.arch_glass,turn,Vector3(px,mid,deep-.079),Vector3(wide*.43,h-.12,.012),axis,Color('8d9c9c').srgb_to_linear())
		for dx:float in [-1.,1.]:
			var off:=axis*Vector3(dx*wide*.215,0,0)
			box(tools.frame,turn,Vector3(px,mid,deep-.079)+off,Vector3(.035,h-.08,.035),axis)
	# Recessed backing variation: warm/neutral interior panel, not uniform cyan.
	var tint:=Color('dbc9a0') if style%6==0 else Color('565c59')
	box(tools.arch_lit if style%6==0 else tools.arch_curtain,turn,Vector3(x,mid,deep-.239),Vector3(wide-.10,h-.10,.006),Basis.IDENTITY,tint.srgb_to_linear())
	# Drain stain immediately under sill, with irregular per-window width/depth.
	var drop:=.27+float(style%4)*.075
	box(tools.arch_stain,turn,Vector3(x,low+sill-drop*.5-.10,deep+.002),Vector3(wide*.74,drop,.006),Basis.IDENTITY,Color(.33,.34,.31,.66))

static func base_stain(tools:Dictionary,turn:Transform3D,long:float,deep:float)->void:
	box(tools.arch_stain,turn,Vector3(0,.19,deep+.004),Vector3(long-.05,.42,.007),Basis.IDENTITY,Color(.30,.31,.27,.76))

static func flat_roof(tools:Dictionary,at:Transform3D,size:Vector2,tall:float,seed_value:int,has_tank:bool,tank_x:float,tank_z:float)->void:
	# Overhanging concrete slab with drip edge. No new obstruction on ground.
	var y:=tall+.12
	box(tools.arch_band,at,Vector3(0,y,0),Vector3(size.x+.62,.17,size.y+.62))
	# Safety railing on the high parapet, continuous posts at metre scale.
	for side in 4:
		var turn:=at*Transform3D(Basis(Vector3.UP,side*PI*.5),Vector3.ZERO)
		var long:=size.x if side%2==0 else size.y
		var deep:=(size.y if side%2==0 else size.x)*.5-.12
		var ct:=maxi(2,ceili(long/1.5))
		for k in range(1,ct):
			var x:=-long*.5+k*long/ct
			rod(tools.steel,turn,Vector3(x,tall+.83,deep),Vector3(x,tall+1.10,deep),.022)
		for yy:float in [tall+.91,tall+1.10]:
			rod(tools.steel,turn,Vector3(-long*.5+.10,yy,deep),Vector3(long*.5-.10,yy,deep),.019)
	# Closed ribbed water tank on elevated steel feet, in former roof box site.
	if has_tank:
		var x:=clampf(tank_x,-size.x*.16,size.x*.16);var z:=clampf(tank_z,-size.y*.19,size.y*.19)
		var c:=Vector3(x,tall+.12,z)
		for dx:float in [-.38,.38]:
			for dz:float in [-.38,.38]:
				box(tools.steel,at,c+Vector3(dx,.20,dz),Vector3(.07,.40,.07))
		box(tools.steel,at,c+Vector3(0,.38,0),Vector3(1.12,.08,1.12))
		rod(tools.arch_tank,at,c+Vector3(0,.42,0),c+Vector3(0,1.55,0),.61,20)
		for i in 5:
			rod(tools.arch_tank,at,c+Vector3(0,.49+i*.235,0),c+Vector3(0,.53+i*.235,0),.635,20)
		rod(tools.arch_tank,at,c+Vector3(0,1.54,0),c+Vector3(0,1.64,0),.49,20)
		rod(tools.pipe,at,c+Vector3(.60,.55,0),c+Vector3(.81,.55,0),.033)
		rod(tools.pipe,at,c+Vector3(.81,.55,0),c+Vector3(.81,.02,0),.033)
	# Roof service stair to access cabin, within the original roof footprint.
	var sx:=size.x*.28;var cabin_z:=-size.y*.22
	var start_z:=cabin_z+1.21
	var run:=minf(size.y*.5-.30-start_z,2.1)
	if run>.75:
		var ct:=10
		for i in ct:
			var yy:float=tall+.13+(ct-i)*.215
			var zz:float=start_z+(i+.5)*run/ct
			box(tools.arch_band,at,Vector3(sx,yy,zz),Vector3(.77,.18,run/ct+.025))
		for sign_x:float in [-1.,1.]:
			rod(tools.steel,at,Vector3(sx+sign_x*.30,tall+2.11,start_z),Vector3(sx+sign_x*.30,tall+.17,start_z+run),.09,8)
			rod(tools.steel,at,Vector3(sx+sign_x*.41,tall+2.87,start_z),Vector3(sx+sign_x*.41,tall+.89,start_z+run),.023)
			for i in [1,5,9]:
				var yy:float=tall+.13+(ct-i)*.215
				var zz:float=start_z+(i+.5)*run/ct
				rod(tools.steel,at,Vector3(sx+sign_x*.41,yy,zz),Vector3(sx+sign_x*.41,yy+.76,zz),.021)
	var mast:=Vector3(-size.x*.30,tall+.12,-size.y*.23)
	rod(tools.steel,at,mast,mast+Vector3.UP*2.6,.032)
	for h:float in [1.85,2.28,2.55]:
		rod(tools.steel,at,mast+Vector3(-.49,h,0),mast+Vector3(.49,h,0),.012)
