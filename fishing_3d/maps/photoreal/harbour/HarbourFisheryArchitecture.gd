extends RefCounted
## Site-specific working coastal auction hall and cooperative. Real shell,
## not an opaque backing cube with punched-looking overlays. All units metres.
const F=preload('res://maps/photoreal/harbour/HarbourFacade.gd')
const Timber=preload('res://maps/photoreal/Timber.gd')
const Mesher=preload('res://assets/AquariumMeshes.gd')
const WALL:=.24
const RECESS:=.15
const KEYS:=["wall","tile","trim","glass","frame","seal","roof","steel","pipe","stainless","interior","lit","tank","water","sign","shutter","oxide"]
static func tools()->Dictionary:
	var d:Dictionary={}
	for key:String in KEYS:d[key]=Mesher.surface()
	return d
static func _piece(t:Dictionary,id:String,tf:Transform3D,p:Vector3,size:Vector3,bevel:=.008)->void:
	var least:=minf(size.x,minf(size.y,size.z))
	if least<=.003:return
	# Small rectangular industrial extrusions/gaskets are real closed profiles,
	# but tessellating millimetre bevels on every piece costs tens of thousands of tris.
	if id in ["frame","seal","steel","pipe","water"] and least<=.10:
		F.box(t[id],tf,p,size)
	else:Timber.piece(t[id],tf*Transform3D(Basis(),p),size,bevel)
static func _window(t:Dictionary,turn:Transform3D,x:float,low:float,sill:float,head:float,wide:float,deep:float,bay:float,style:int)->Dictionary:
	var mid:=low+(sill+head)*.5;var h:=head-sill
	var z:=deep-WALL*.5
	var below:=low+sill
	# masonry sill, head and full-depth jambs separate physical solids.
	var mat:="tile" if low<.1 else "wall"
	_piece(t,mat,turn,Vector3(x,low+sill*.5,z),Vector3(bay,sill,WALL))
	for side:float in [-1.,1.]:
		_piece(t,"wall",turn,Vector3(x+side*(wide+bay)*.25,mid,z),Vector3((bay-wide)*.5,h,WALL))
	# actual frame depth and two closed glazed panes, no opaque full-window seal.
	var glass_z:=deep-RECESS
	# Frame sits entirely within masonry aperture and extends 9cm inward.
	for dx:float in [-1.,0.,1.]:
		_piece(t,"frame",turn,Vector3(x+dx*(wide*.5-.027) if dx!=0. else x,mid,glass_z-.035),Vector3(.054,h,.095),.004)
	for yy:float in [-1.,1.]:
		_piece(t,"frame",turn,Vector3(x,mid+yy*(h*.5-.025),glass_z-.035),Vector3(wide-.108,.05,.095),.004)
	for pane:float in [-1.,1.]:
		var px:=x+pane*wide*.25
		var tint:=Color('82979b') if posmod(style+int(pane),3)==0 else Color('59767c')
		F.box(t.glass,turn,Vector3(px,mid,glass_z),Vector3(wide*.5-.065,h-.112,.012),Basis.IDENTITY,tint.srgb_to_linear())
		for s:float in [-1.,1.]:
			_piece(t,"seal",turn,Vector3(px+s*(wide*.25-.033),mid,glass_z+.008),Vector3(.014,h-.09,.019),.001)
			_piece(t,"seal",turn,Vector3(px,mid+s*(h*.5-.045),glass_z+.008),Vector3(wide*.5-.055,.014,.019),.001)
	# Some blinds/lighting actually behind the glass, 0.58m inside; not in reveal.
	var shade:="lit" if style%4==0 else "interior"
	var px2:=x-wide*.25
	F.box(t[shade],turn,Vector3(px2,mid,deep-.68),Vector3(wide*.46,h-.13,.022),Basis.IDENTITY,Color('bbb8a6').srgb_to_linear())
	_piece(t,"tile",turn,Vector3(x,below-.035,deep-.025),Vector3(wide+.15,.07,.27),.006)
	return {"turn":turn,"x":x,"mid":mid,"deep":deep,"width":wide,"height":h,"lit":shade=="lit","probe_x":px2}
static func shell(t:Dictionary,at:Transform3D,size:Vector2,floors:int,storey:float,kind:int)->Array:
	var openings:Array=[]
	var tall:=floors*storey+.18
	# Floor and ceilings are physical thin slabs. No solid central box.
	for f in floors+1:
		var y:=float(f)*storey
		_piece(t,"interior",at,Vector3(0,y-.085,0),Vector3(size.x-.12,.17,size.y-.12))
	for side in 4:
		var long:=size.x if side%2==0 else size.y
		var deep:=(size.y if side%2==0 else size.x)*.5
		var turn:=at*Transform3D(Basis(Vector3.UP,side*PI*.5),Vector3.ZERO)
		var bays:=maxi(2,roundi(long/(2.65 if kind==0 else 2.35)))
		var bay:=long/bays
		for floor_no in floors:
			var low:=floor_no*storey
			for k in bays:
				var x:=-long*.5+(k+.5)*bay
				var wide:=minf(bay-.40,2.25)
				var sill:=.82;var head:=storey-.52
				if kind==1 and floor_no==0 and side==0:
					sill=.06;head=storey-.33
				# Vent/service bay, near a corner only: leaves loadbearing wall.
				if side%2==1 and k==0 and floor_no==0:
					_piece(t,"wall",turn,Vector3(x,low+storey*.5,deep-WALL*.5),Vector3(bay,storey,WALL))
					continue
				var style:=side*19+floor_no*7+k*3+kind
				var opening:=_window(t,turn,x,low,sill,head,wide,deep,bay,style)
				openings.append(opening)
				_piece(t,"wall",turn,Vector3(x,low+(head+storey)*.5,deep-WALL*.5),Vector3(bay,storey-head,WALL))
				# One grounded condenser per service bay, ledges and real pipes.
				if side in [1,3] and k==bays-1:
					_piece(t,"trim",turn,Vector3(x,low+.38,deep+.165),Vector3(.76,.48,.30))
					_piece(t,"steel",turn,Vector3(x,low+.12,deep+.14),Vector3(.87,.05,.34))
					for j in 7:_piece(t,"seal",turn,Vector3(x,low+.25+j*.043,deep+.32),Vector3(.58,.015,.018),.001)
					F.rod(t.pipe,turn,Vector3(x+.37,low+.38,deep+.20),Vector3(x+.48,low+.38,deep+.05),.025)
					F.rod(t.pipe,turn,Vector3(x+.48,low+.38,deep+.05),Vector3(x+.48,low+head,deep+.05),.025)
					F.rod(t.pipe,turn,Vector3(x+.48,low+head,deep+.05),Vector3(x+.48,low+head,deep-WALL-.05),.025)
			# Exterior slab fascia runs through structural piers; not across glazing.
			_piece(t,"trim",turn,Vector3(0,low+.015,deep+.045),Vector3(long+.14,.29 if floor_no>0 else .14,.17))
		# Overhead gutter, vertical downspout in the service bay, actually joins ground.
		_piece(t,"steel",turn,Vector3(0,tall+.03,deep+.18),Vector3(long+.34,.10,.20))
		F.rain_pipe(t,turn,long,deep,tall,kind,side)
	# Roof structure + asymmetrically positioned services on slab.
	_piece(t,"roof",at,Vector3(0,tall-.06,0),Vector3(size.x+.52,.18,size.y+.52))
	for side in 4:
		var long:=size.x if side%2==0 else size.y
		var deep:=(size.y if side%2==0 else size.x)*.5
		var turn:=at*Transform3D(Basis(Vector3.UP,side*PI*.5),Vector3.ZERO)
		_piece(t,"wall",turn,Vector3(0,tall+.31,deep-.04),Vector3(long,.56,.16))
	# Access cabin offset toward the non-seaward corner, supported on roof slab.
	var cabin:=Vector3(size.x*.27,tall+.72,-size.y*.21)
	_piece(t,"wall",at,cabin,Vector3(1.9,1.44,1.8))
	_piece(t,"trim",at,cabin+Vector3(0,.78,0),Vector3(2.12,.13,2.02))
	var tank_at:=Vector3(-size.x*.25,tall+.13,-size.y*.21)
	for xx:float in [-.42,.42]:
		for zz:float in [-.42,.42]:_piece(t,"steel",at,tank_at+Vector3(xx,.19,zz),Vector3(.07,.38,.07))
	_piece(t,"steel",at,tank_at+Vector3(0,.38,0),Vector3(1.12,.06,1.12))
	F.rod(t.tank,at,tank_at+Vector3(0,.41,0),tank_at+Vector3(0,1.49,0),.58,20)
	for j in 5:F.rod(t.tank,at,tank_at+Vector3(0,.48+j*.21,0),tank_at+Vector3(0,.52+j*.21,0),.61,20)
	F.rod(t.pipe,at,tank_at+Vector3(.59,.57,0),tank_at+Vector3(.80,.57,0),.032)
	F.rod(t.pipe,at,tank_at+Vector3(.80,.57,0),tank_at+Vector3(.80,0,0),.032)
	var mast:=Vector3(size.x*.25,tall+.08,size.y*.25)
	F.rod(t.steel,at,mast,mast+Vector3.UP*1.7,.030)
	F.rod(t.steel,at,mast+Vector3(-.38,1.5,0),mast+Vector3(.38,1.5,0),.013)
	return openings

## Ground-floor service area: rear row only, clear sea-front and central aisle.
## All coordinates local to hall (world origin y = existing apron surface).
static func workfloor(t:Dictionary,at:Transform3D)->Array:
	var records:Array=[]
	# Full lintel / ceiling ties on original ten visible columns.
	for x:float in [-8.4,-4.2,0.,4.2,8.4]:
		_piece(t,"wall",at,Vector3(x,3.29,0),Vector3(.38,.37,6.0))
		for z:float in [-1.8,1.8]:
			_piece(t,"steel",at,Vector3(x,3.065,z),Vector3(.15,.07,1.28))
			F.rod(t.lit,at,Vector3(x,3.006,z-.53),Vector3(x,3.006,z+.53),.022,10)
			for dz:float in [-.48,.48]:F.rod(t.steel,at,Vector3(x,3.06,z+dz),Vector3(x,3.31,z+dz),.009,6)
	# Rear-side continuous drain/water service along the existing column row.
	F.rod(t.pipe,at,Vector3(-8.3,3.13,2.68),Vector3(8.3,3.13,2.68),.044,10)
	for x:float in [-7.1,6.2]:
		F.rod(t.pipe,at,Vector3(x,.10,2.68),Vector3(x,3.13,2.68),.032,10)
		F.rod(t.pipe,at,Vector3(x,1.05,2.68),Vector3(x,1.05,2.36),.022,8)
	# Sorting table: genuine frame and legs on apron, behind central walk axis.
	var bench:=Vector3(-5.9,0.,2.48)
	for dx:float in [-.73,.73]:
		for dz:float in [-.30,.30]:_piece(t,"steel",at,bench+Vector3(dx,.43,dz),Vector3(.065,.86,.065))
	_piece(t,"stainless",at,bench+Vector3(0,.88,0),Vector3(1.65,.055,.74),.012)
	for s:float in [-1.,1.]:_piece(t,"stainless",at,bench+Vector3(0,.93,s*.35),Vector3(1.65,.07,.035))
	records.append({"center":at*Vector3(bench.x,0,bench.z),"size":Vector3(1.65,.97,.74)})
	# Real open-top live-fish tank, continuous base and separate walls.
	var tank:=Vector3(5.9,0.,2.52)
	_piece(t,"tank",at,tank+Vector3(0,.08,0),Vector3(1.60,.16,.78))
	for s:float in [-1.,1.]:
		_piece(t,"tank",at,tank+Vector3(0,.47,s*.36),Vector3(1.60,.68,.065))
		_piece(t,"tank",at,tank+Vector3(s*.767,.47,0),Vector3(.065,.68,.655))
	_piece(t,"water",at,tank+Vector3(0,.69,0),Vector3(1.45,.016,.63),.004)
	for s:float in [-1.,1.]:
		_piece(t,"stainless",at,tank+Vector3(0,.82,s*.36),Vector3(1.62,.055,.09))
		_piece(t,"stainless",at,tank+Vector3(s*.767,.82,0),Vector3(.09,.055,.69))
	F.rod(t.pipe,at,tank+Vector3(.55,.90,.28),tank+Vector3(.55,1.04,.28),.022)
	F.rod(t.pipe,at,tank+Vector3(.55,1.04,.28),tank+Vector3(.55,1.04,.58),.022)
	records.append({"center":at*Vector3(tank.x,0,tank.z),"size":Vector3(1.62,1.08,.81)})
	return records
static func sign_board(t:Dictionary,turn:Transform3D,center:Vector3,size:Vector2)->void:
	# Sign backing has real thickness and visible bolted brackets into facade.
	_piece(t,"steel",turn,center+Vector3(0,0,-.09),Vector3(size.x+.08,size.y+.06,.16))
	_piece(t,"sign",turn,center,Vector3(size.x,size.y,.065))
	for s:float in [-1.,1.]:
		_piece(t,"steel",turn,center+Vector3(s*size.x*.36,0,-.17),Vector3(.12,size.y*.72,.12))
		F.rod(t.stainless,turn,center+Vector3(s*size.x*.42,0,.028),center+Vector3(s*size.x*.42,0,.07),.022,8)
