extends RefCounted
## Hand-set granite retaining bank. Visual only: no MapBase construction RNG,
## collider or altered shoreline. Coordinates in metres. +Z is inland.
const ROOT:="res://assets/photoreal/fuji/ground/"
const LO:=-46.0
const HI:=26.0
const ROW:=[-1.68,-1.12,-.65,-.18,.25,.69,1.038]
const SEED:=37762351
# From the lake face (+x) around both end returns; chamfered corners and two
# intermediate arrises per long edge make individual worn contact silhouettes.
const CONTOUR:=[Vector2(.07,.025),Vector2(.31,0),Vector2(.64,0),Vector2(.90,.012),
	Vector2(.985,.105),Vector2(1,.39),Vector2(.99,.81),Vector2(.94,.967),
	Vector2(.72,1),Vector2(.39,1),Vector2(.10,.986),Vector2(.008,.90),
	Vector2(.0,.64),Vector2(.009,.24)]
const RING_T:=[.0,.076,.46,.91,1.]
const INSET:=[.032,.007,.0,.009,.049]

static func design(w) -> Dictionary:
	var r:=RandomNumberGenerator.new()
	r.seed=SEED
	var d:={"edge":PackedFloat32Array(),"blocks":[],"chips":[],"end_chips":[],"back_chips":[]}
	for i in 145:
		var x:=LO+i*.5
		var lo:=float(w._shore_z(x))-.28
		var hi:=lo+.34
		for k in 8:
			var z:float=(lo+hi)*.5
			if float(w.shore(x,z))>0.:hi=z
			else:lo=z
		# The coarse terrain triangles span the abrupt height jump at
		# the authored waterline. Fit the masonry toe to the DRAWN
		# triangle rather than letting its gravel face cross the wall.
		var rim: float=(lo+hi)*.5
		var toe:=rim
		for q in 20:
			var zz:=rim-.05*(q+1)
			if float(w.drawn_height(x,zz))<=-.56:
				toe=zz
				break
			toe=zz
		d.edge.append(toe)
	# Keep the surveyed plan smooth across adjacent .5 m samples without
	# allowing averaging to move a toe inland through a protruding triangle.
	var raw:PackedFloat32Array=d.edge.duplicate()
	for i in range(1,raw.size()-1):
		d.edge[i]=minf(raw[i],(raw[i-1]+2.*raw[i]+raw[i+1])*.25)
	for row in 6:
		var x:=LO
		while x<HI-.001:
			var length_:=r.randf_range(.54,1.35) if row==5 else r.randf_range(.44,1.43)
			if row<2:length_*=1.34
			var end:=minf(HI,x+length_)
			if HI-end<.42:end=HI
			var seed_:int=r.randi()
			d.blocks.append([x,end,row,seed_])
			# Pinning chips sit back in selected PERP joints. They are not
			# a necklace of little stones laid across the top of the wall.
			if x>LO+.2 and row in [2,3,4,5] and r.randf()<.26:
				var front:=_front(x,row)
				d.chips.append([Vector3(x,_level(row,x)+r.randf_range(.035,.074),edge(d.edge,x)+front+.026),r.randf_range(.036,.074),r.randf(),seed_])
			x=end
	for i in 82:
		var x:=r.randf_range(LO+.1,HI-.1)
		var z:=edge(d.edge,x)-r.randf_range(.80,1.72)
		var h:=float(w.drawn_height(x,z))
		if h>-.17 or h< -1.32:continue
		var s:=r.randf_range(.038,.143)
		d.end_chips.append([Vector3(x,h+s*.13,z),s,r.randf(),r.randi()])
	# Small hand-set fines only behind the coping where the new grade
	# joins the footpath. Shared bank RNG and existing chip positions are
	# untouched; no stones through the walkway, lantern, or new deck.
	var fill:=RandomNumberGenerator.new()
	fill.seed=SEED+7201
	for i in 47:
		var cx:=lerpf(LO+.8,HI-.8,float(i)/46.)+fill.randf_range(-.24,.24)
		if absf(cx+24.)<1.65:continue
		for j in fill.randi_range(2,5):
			var x:=cx+fill.randf_range(-.19,.19)
			var offset:=fill.randf_range(1.46,1.78)
			var z:=edge(d.edge,x)+offset
			var blocked:=false
			for lx:float in [-38.,-22.,-8.,8.,21.]:
				if Vector2(x,z).distance_to(Vector2(lx,w._shore_z(lx)+2.6))<.53:
					blocked=true
			if blocked:continue
			var s:=fill.randf_range(.019,.054)
			var y:=grade(float(w.drawn_height(x,z)),x,offset)+.012
			d.back_chips.append([Vector3(x,y,z),s,fill.randf(),fill.randi(),.61])
	return d

## Same deterministic physical metre profile as the visual-only shader.
static func grade(natural:float, x:float, d:float)->float:
	var strength:=smoothstep(-1.4,-.70,d)*(1.-smoothstep(1.50,2.2,d))
	strength*=smoothstep(LO-.8,LO-.1,x)*(1.-smoothstep(HI+.1,HI+.8,x))
	var shoulder:=lerpf(-.72,.895,smoothstep(-.43,.39,d))
	return lerpf(natural,minf(natural,shoulder),strength)

## Thin, sparse living tufts occupy real upper masonry joints. The
## block's shared joint cut and continuous core datum define the location.
## The tuft centre lies on the exact linearly interpolated backing plane.
static func joint_moss(d:Dictionary)->Array:
	var rng:=RandomNumberGenerator.new()
	rng.seed=SEED+171
	var poses:=[]
	for block:Array in d.blocks:
		if block[2]!=5:continue
		var join:float=block[1]
		if join>HI-.25 or join<LO+.25 or absf(join+24.)<1.6:continue
		if rng.randf()>.43:continue
		var v:=rng.randf_range(.42,.77)
		var x:=_joint(join,5,v)
		var z:=edge(d.edge,x)+lerpf(_front(x,5),1.36,v)
		var y:=mortar_top(x)-.004
		var scale:=rng.randf_range(.12,.23)
		poses.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled_local(Vector3(scale,scale*.46,scale)),Vector3(x,y,z)))
	return poses

static func mortar_top(x:float)->float:
	var i:=clampi(floori((x-LO)*2.),0,143)
	var a:=LO+i*.5
	return lerpf(_level(6,a)-.078,_level(6,a+.5)-.078,clampf((x-a)*2.,0.,1.))

static func edge(list:PackedFloat32Array,x:float) -> float:
	var u:=clampf((x-LO)*2.,0.,float(list.size()-1))
	var i:=mini(floori(u),list.size()-2)
	return lerpf(list[i],list[i+1],u-i)

static func _level(row:int,x:float) -> float:
	if row==0:return ROW[0]
	if row==6:
		# The later jetty runs landward over coping (top deck y=1.04).
		# Recess only visual upper stones under its x-width as a timber
		# saddle, with a gentle return to the unchanged neighboring cap.
		var saddle:=1.-smoothstep(1.10,1.40,absf(x+24.))
		return ROW[6]+.012*sin(x*.73+.8)+.007*sin(x*2.37)-.075*saddle
	return ROW[row]+.033*sin(.74*x+row*2.17)+.018*cos(x*2.15+row*1.22)

static func _front(x:float,row:int) -> float:
	return -.505-(5.-row)*.027+.020*sin(x*1.29+.7*row)

static func _joint(x:float,row:int,v:float) -> float:
	# Both adjacent stones share the very same cut. It is not a fixed 4 m
	# box length trying to span a diagonal shore.
	if x<LO+.001 or x>HI-.001:return x
	return x+(v-.5)*(.135*sin(x*2.16+row)+.042*cos(x*3.4-row*.9))

static func _vertex(wp:Vector3, n:Vector3, dye:Color) -> Array:
	return [wp,n.normalized(),dye]

static func _one(st:SurfaceTool,v:Array,axis:int,offset:Vector2) -> void:
	var p:Vector3=v[0]
	st.set_normal(v[1])
	st.set_color(v[2])
	# Local metric UV projected onto the dominant face (compound bevels
	# retain the same stone); tangents then come from the projection below.
	var uv:=Vector2(p.x,-p.y) if axis==2 else (Vector2(p.z,-p.y) if axis==0 else Vector2(p.x,p.z))
	st.set_uv(uv+offset)
	st.add_vertex(p)

static func _tri(st:SurfaceTool,a:Array,b:Array,c:Array,shift:Vector2) -> void:
	var cp:Vector3=(b[0]-a[0]).cross(c[0]-a[0])
	if cp.length_squared()<1e-15:return
	var an:=cp.abs()
	var axis:=1 if an.y>an.z and an.y>an.x else (2 if an.z>=an.x else 0)
	# Winding is set by the ring/return topology, never by interpolated
	# appearance normals. On a deeply nicked bevel, all three neighbouring
	# corner normals can point across this triangle's plane. Give just that
	# tiny facet its geometric normal; don't punch a back-facing face in it.
	var outward:Vector3=-cp.normalized()
	var corner:Vector3=a[1]+b[1]+c[1]
	if outward.dot(corner)<=0.:
		_one(st,[a[0],outward,a[2]],axis,shift)
		_one(st,[b[0],outward,b[2]],axis,shift)
		_one(st,[c[0],outward,c[2]],axis,shift)
	else:
		_one(st,a,axis,shift)
		_one(st,b,axis,shift)
		_one(st,c,axis,shift)

static func _quad(st:SurfaceTool,a:Array,b:Array,c:Array,d:Array,shift:Vector2) -> void:
	_tri(st,a,b,c,shift)
	_tri(st,a,c,d,shift)

static func _block(st:SurfaceTool,rim:PackedFloat32Array,b:Array) -> void:
	var left:float=b[0]
	var right:float=b[1]
	var row:int=b[2]
	var r:=RandomNumberGenerator.new()
	r.seed=b[3]
	var s:=r.randf_range(.21,.90)
	var dye:=Color(s,1,.5,(r.randi()%4+.5)/4.)
	var phase:=r.randf()*TAU
	var loosen:=r.randf_range(.006,.014)
	var reach:=r.randf_range(-.061,.046)
	var back:=r.randf_range(1.28,1.43)
	var slip:=r.randf_range(.004,.016)
	var chip_i:=r.randi_range(0,CONTOUR.size()-1)
	var chip:=r.randf_range(.027,.083)
	var offset:=Vector2(r.randf()*7.,r.randf()*9.)
	var rings:=[]
	for j in RING_T.size():
		var ring:=[]
		for i in CONTOUR.size():
			var uv:Vector2=CONTOUR[i]
			# Fixed side outline from top to bottom, with one chipped shoulder
			# and long picks along the middle of the face, not rounded cubes.
			var plan:=Vector2((uv.x-.5)*(right-left),uv.y-.5)
			var out:=Vector2(0.,-1.) if i in [0,1,2,3] else (Vector2.RIGHT if i in [4,5,6] else (Vector2.DOWN if i in [7,8,9,10] else Vector2.LEFT))
			if i in [0,3,4,6,7,10,11,13]:out=(out*.70+plan.normalized()*.78).normalized()
			var inset:float=INSET[j]+(chip if i==chip_i and j>2 else 0.)+ .006*(.5+.5*sin(i*2.3+phase))
			var v:=uv.y-out.y*inset
			var x:=lerpf(_joint(left+loosen,row,v),_joint(right-loosen,row,v),uv.x)-out.x*inset
			var front:=_front(x,row)+reach+(sin(x*6.1+phase)+cos(i*1.53+phase))*.008
			var z:=edge(rim,x)+lerpf(front,back,v)+(.012*sin(i*4.3+phase) if j==2 else 0.)
			var low:=_level(row,x)+slip*.50
			var high:=_level(row+1,x)-slip*.35
			if row==5:high+=.011*sin(uv.x*5.4+phase)-.025*maxf(v-.40,0.)
			var y:=lerpf(low,high,RING_T[j])+sin(i*.92+phase)*.004
			var dx:float=edge(rim,x+.19)-edge(rim,x-.19)
			var side:=Vector3(out.x-out.y*dx/.38,0.,out.y).normalized()
			var vertical:float=[-.85,-.23,.0,.24,.81][j]
			ring.append(_vertex(Vector3(x,y,z),side*sqrt(1.-vertical*vertical)+Vector3.UP*vertical,dye))
		rings.append(ring)
	for j in rings.size()-1:
		for i in CONTOUR.size():
			var k:=(i+1)%CONTOUR.size()
			_quad(st,rings[j][i],rings[j][k],rings[j+1][k],rings[j+1][i],offset)
	for j:int in [0,rings.size()-1]:
		var mid:=Vector3.ZERO
		for v:Array in rings[j]:mid+=v[0]
		mid/=float(CONTOUR.size())
		mid.y+=.008 if j>0 else -.004
		var centre:=_vertex(mid,Vector3.UP if j>0 else Vector3.DOWN,dye)
		# In x/z the outline advances from the lake face to the east
		# return. The underside must oppose the upper fan.
		for i in CONTOUR.size():
			var k:=(i+1)%CONTOUR.size()
			if j==0:_tri(st,centre,rings[j][k],rings[j][i],offset)
			else:_tri(st,centre,rings[j][i],rings[j][k],offset)

static func _core(st:SurfaceTool,rim:PackedFloat32Array,x:float,y:float) -> void:
	var dx:=y-x
	var dye:=Color(.38,.08,.5,.38)
	var uv:=Vector2(3.27,.59)
	# Continuous recessed, granite-and-fines backing. No water/sky is ever
	# visible through an assembly seam, even in a close grazing-angle shot.
	var f0:=Vector3(x,-1.79,edge(rim,x)-.39)
	var f1:=Vector3(y,-1.79,edge(rim,y)-.39)
	var t0:=Vector3(x,_level(6,x)-.078,edge(rim,x)-.39)
	var t1:=Vector3(y,_level(6,y)-.078,edge(rim,y)-.39)
	var b0:=t0+Vector3(0,-.006,1.9)
	var b1:=t1+Vector3(0,-.006,1.9)
	var norm:=Vector3((edge(rim,y)-edge(rim,x))/dx,0,-1.).normalized()
	_quad(st,_vertex(f0,norm,dye),_vertex(f1,norm,dye),_vertex(t1,norm,dye),_vertex(t0,norm,dye),uv)
	_quad(st,_vertex(t0,Vector3.UP,dye),_vertex(t1,Vector3.UP,dye),_vertex(b1,Vector3.UP,dye),_vertex(b0,Vector3.UP,dye),uv)
	var u0:=Vector3(b0.x,-1.79,b0.z)
	var u1:=Vector3(b1.x,-1.79,b1.z)
	_quad(st,_vertex(b0,-norm,dye),_vertex(b1,-norm,dye),_vertex(u1,-norm,dye),_vertex(u0,-norm,dye),uv)
	# The physical returns at the two ends also close the backing.
	if x==LO:_quad(st,_vertex(f0,Vector3.LEFT,dye),_vertex(t0,Vector3.LEFT,dye),_vertex(b0,Vector3.LEFT,dye),_vertex(u0,Vector3.LEFT,dye),uv)
	if y==HI:_quad(st,_vertex(f1,Vector3.RIGHT,dye),_vertex(u1,Vector3.RIGHT,dye),_vertex(b1,Vector3.RIGHT,dye),_vertex(t1,Vector3.RIGHT,dye),uv)

static func _chip(st:SurfaceTool,source:Array) -> void:
	var c:Vector3=source[0]
	var s:float=source[1]
	var twist:=Basis(Vector3.UP,float(source[2])*TAU)
	var dye:=Color(.38+source[2]*.48,float(source[4]) if source.size()>4 else .87,.5,(int(source[3])%4+.5)/4.)
	var shell:=[]
	for p:Vector3 in [Vector3(-.96,-.26,-.52),Vector3(.58,-.38,-.66),Vector3(.98,-.07,.26),Vector3(-.41,-.15,.73),Vector3(-.58,.22,-.28),Vector3(.30,.56,.06)]:
		var v:Vector3=twist*p
		shell.append(_vertex(c+v*s,v.normalized(),dye))
	for t:Array in [[0,1,4],[1,5,4],[1,2,5],[2,3,5],[3,4,5],[3,0,4],[0,3,2],[0,2,1]]:
		_tri(st,shell[t[0]],shell[t[1]],shell[t[2]],Vector2(1.27,1.52))

static func add(w) -> Node3D:
	if not w.scanned:return null
	var d:=design(w)
	var root:=Node3D.new()
	root.name="FujiGraniteBank"
	w.add_child(root)
	var m:=ShaderMaterial.new()
	m.shader=preload("res://assets/photoreal/fuji/ground/FujiBankStone.gdshader")
	m.set_shader_parameter("dry_specular",.07)
	for pair:Array in [["grain","color"],["micro","normal"],["pores","arm"]]:
		m.set_shader_parameter(pair[0],load(ROOT+"bank_granite_"+pair[1]+".webp"))
	# Real stone at, under and above the reflected plane. Spatially bounded
	# batches, not a 72 m-wide shadowing/reflecting multi-mesh proxy.
	for cell in 8:
		var x0:=LO+cell*9.
		var x1:=x0+9.
		var st:=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for j in 18:_core(st,d.edge,x0+j*.5,x0+(j+1)*.5)
		for block:Array in d.blocks:
			var center:float=(block[0]+block[1])*.5
			if center>=x0 and center<x1:_block(st,d.edge,block)
		for sources:Array in [d.chips,d.end_chips,d.back_chips]:
			for ch:Array in sources:
				if ch[0].x>=x0 and ch[0].x<x1:_chip(st,ch)
		st.index()
		st.generate_tangents()
		var n:=MeshInstance3D.new()
		n.name="GraniteReach%d"%cell
		n.mesh=st.commit()
		n.layers=1
		n.material_override=m
		root.add_child(n)
	return root
