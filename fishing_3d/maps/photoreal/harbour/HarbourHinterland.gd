extends RefCounted
## Upper Solbaram settlement. The six rear houses, coastal pines, oak/hornbeam
## stands and most woodland understory already exist; never create them twice.
## This dresses only the missing contour lane, power service and forest edge.
const M = preload("res://assets/AquariumMeshes.gd")
const T = preload("res://maps/photoreal/Timber.gd")
const H = preload("res://maps/photoreal/Harbour.gd")
const COVER = preload("res://maps/photoreal/ScanCover.gd")
const WATER = preload("res://maps/WaterBlocks.gd")
const X0 := -32.
const X1 := 44.
const HALF := 1.48
const PATCH := 44.0
const POLES := [-28.,-8.,16.,40.]
static func lane_z(x: float) -> float:
	return 105.5 + 1.75*sin(x*.074+.4) + .82*sin(x*.139-1.2)
static func _top(w,x:float)->float:
	# Follow the uphill shoulder: the shell reaches the real, not noise-only,
	# drawn ground at the rear; a battered wall supports the downhill edge.
	var z:=lane_z(x)
	var level := -INF
	for side:float in [-HALF-.14,-HALF,0.,HALF,HALF+.17]:
		level=maxf(level,float(w.drawn_height(x,z+side)))
	return level + .10
static func _vertices(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,out:Vector3)->void:
	var n:=(c-a).cross(b-a)
	if n.length_squared()<1.e-10: return
	var p:Array[Vector3]=[a,b,c]
	if n.dot(out)<0.:
		p=[a,c,b]
		n=-n
	n=n.normalized()
	for pt:Vector3 in p:
		var uv:=Vector2(pt.x,pt.z) if absf(n.y)>.65 else Vector2(pt.x+.24*pt.z,pt.y)
		M._vert(st,pt,n,uv)
static func _quad(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,d:Vector3,out:Vector3)->void:
	_vertices(st,a,b,c,out)
	_vertices(st,a,c,d,out)
static func _section(w,x:float)->Array[Vector3]:
	var z:=lane_z(x)
	var top:=_top(w,x)
	var toe:=Vector3(x,float(w.drawn_height(x,z-HALF-.14))-.16,z-HALF-.14)
	var lip:=Vector3(x,top-.075,z-HALF)
	var uphill:=Vector3(x,top,z+HALF)
	var back:=Vector3(x,float(w.drawn_height(x,z+HALF+.17))-.16,z+HALF+.17)
	return [toe,lip,uphill,back]
static func _road(w)->void:
	var road:=M.surface();var face:=M.surface();var coping:=M.surface()
	var a:=_section(w,X0)
	var sections:=38
	for j in range(1,sections+1):
		var x:=lerpf(X0,X1,float(j)/sections)
		var b:=_section(w,x)
		_quad(road,a[1],b[1],b[2],a[2],Vector3.UP)
		_quad(face,a[0],a[1],b[1],b[0],Vector3.FORWARD)
		_quad(face,a[2],b[2],b[3],a[3],Vector3.BACK)
		_quad(face,a[3],b[3],b[0],a[0],Vector3.DOWN)
		# Continuous battered wall; cap stones are independent with open joints.
		var lo:=a[1].lerp(b[1],.012)
		var hi:=a[1].lerp(b[1],.988)
		var along:=hi-lo
		var side:=Vector3.UP.cross(along.normalized()).normalized()
		var bas:=Basis(along.normalized(),-along.normalized().cross(side),side)
		var mid:=(lo+hi)*.5+Vector3.UP*.018
		var one:=M.surface()
		M.box(one,Vector3.ZERO,Vector3(along.length(),.10,.24),.018,1.,1)
		coping.append_from(one.commit(),0,Transform3D(bas,mid))
		a=b
	# End faces key into the natural shoulder; the road lies outside walk radius.
	for x:float in [X0,X1]:
		var e:=_section(w,x)
		_quad(face,e[0],e[1],e[2],e[3],Vector3.LEFT if x==X0 else Vector3.RIGHT)
	T.put(w,road,w.surface("asphalt_02",.6,Color("aba69c"))).name="Hinterland_ContourLane"
	T.put(w,face,H.wall(Color("8b877b"),.73)).name="Hinterland_RetainingWall"
	T.put(w,coping,H.wall(Color("aaa395"),.46)).name="Hinterland_Coping"
static func _cap(st:SurfaceTool,at:Vector3,r:float,sides:int,normal:Vector3)->void:
	for side in sides:
		var a:=TAU*side/sides
		var b:=TAU*(side+1)/sides
		_vertices(st,at,at+Vector3(cos(a)*r,0,sin(a)*r),at+Vector3(cos(b)*r,0,sin(b)*r),normal)
static func _utilities(w)->void:
	var poles:=M.surface();var iron:=M.surface();var ceramic:=M.surface();var wire:=M.surface()
	var prev:Array[Vector3]=[]
	for i in POLES.size():
		var x:float=POLES[i]
		var z:=lane_z(x)+HALF+.63
		var foot:=Vector3(x,float(w.drawn_height(x,z)),z)
		var height:float=[7.2,7.55,7.35,7.05][i]
		var pole_profile:=PackedVector2Array([Vector2(.17,-.24),Vector2(.164,.16),Vector2(.15,2.0),Vector2(.106,height-.06),Vector2(.09,height)])
		M.lathe(poles,foot,pole_profile,12)
		_cap(poles,foot+Vector3.UP*height,.09,12,Vector3.UP)
		_cap(poles,foot-Vector3.UP*.24,.17,12,Vector3.DOWN)
		var ang:=atan2(lane_z(x+1.)-lane_z(x-1.),2.)
		var side:=Vector3(-sin(ang),0,cos(ang))
		var cross_at:=foot+Vector3.UP*(height-.48)
		M.rod(iron,PackedVector3Array([cross_at-side*.79,cross_at+side*.79]),.052,6)
		for sign_:float in [-1.,1.]:
			M.rod(iron,PackedVector3Array([cross_at+Vector3.DOWN*.52,cross_at+side*sign_*.53]),.024,6)
		var attachments:Array[Vector3]=[]
		for lateral:float in [-.63,0.,.63]:
			var pin:=cross_at+side*lateral
			var profile:=PackedVector2Array([Vector2(.039,0),Vector2(.039,.04),Vector2(.066,.06),Vector2(.047,.075),Vector2(.063,.105),Vector2(.036,.122),Vector2(.035,.152)])
			M.lathe(ceramic,pin,profile,8)
			_cap(ceramic,pin+Vector3.UP*.152,.035,8,Vector3.UP)
			var tip:=pin+Vector3.UP*.16
			attachments.append(tip)
		if not prev.is_empty():
			for k in 3:
				var line:=PackedVector3Array()
				var span:=prev[k].distance_to(attachments[k])
				for j in 9:
					var u:=float(j)/8.
					line.append(prev[k].lerp(attachments[k],u)-Vector3.UP*(span*.029*4.*u*(1.-u)))
				M.rod(wire,line,.0165,5)
		prev=attachments
	T.put(w,poles,H.wall(Color("89877b"),.48)).name="Hinterland_DistributionPoles"
	T.put(w,iron,T.finish("rusty_metal_02",.76,Color("7b7f78"),.68)).name="Hinterland_Crossarms"
	var glaze:StandardMaterial3D=w.surface("boat_gelcoat",1.2,Color("a1b1a8")).duplicate()
	glaze.metallic=0.;glaze.roughness=.34;glaze.normal_scale=.08;glaze.clearcoat_enabled=true;glaze.clearcoat=.55;glaze.clearcoat_roughness=.26
	T.put(w,ceramic,glaze).name="Hinterland_Insulators"
	T.put(w,wire,T.finish("rusty_metal_02",1.30,Color("353833"),.68)).name="Hinterland_Conductors"
static func _lot_margin(w,p:Vector2)->float:
	var nearest:=INF
	for lot:Rect2 in w._lots:
		if lot.get_center().y<65.:continue
		var d:=p-p.clamp(lot.position,lot.end)
		nearest=minf(nearest,d.length())
	return nearest
static func _plant(w,slots:Dictionary,spacing:Dictionary,kind:String,t:Transform3D)->bool:
	var forms:Array=COVER.forms(w,kind)
	if forms.is_empty():return false
	var p:=t.origin
	var salt:=M.salt(p.x*.364+p.z*.782)
	var form:=clampi(int(salt*forms.size()),0,forms.size()-1)
	var shape:AABB=forms[form][0].get_aabb()
	var h:=lerpf(1.04,2.82,M.salt(p.x+.19*p.z)) if kind=="shrub" else lerpf(.23,.53,M.salt(p.z+.29*p.x))
	var size:=h/maxf(shape.size.y,.01)
	var wide:=size*lerpf(.91,1.19,M.salt(.17*p.x-p.z))
	# Wind-bent groups keep their natural spread; two scan centres cannot share
	# the same crown footprint. World positions determine this before rendering.
	var rad:=clampf(maxf(shape.size.x,shape.size.z)*wide*.40,.64,1.35) if kind=="shrub" else .36
	var cell:=Vector2i(floori(p.x/3.),floori(p.z/3.))
	for dx in range(-1,2):
		for dz in range(-1,2):
			for previous:Vector3 in spacing.get(cell+Vector2i(dx,dz),[]):
				var gap:=Vector2(previous.x-p.x,previous.z-p.z)
				if gap.length_squared()<pow((rad+previous.y)*.78,2):return false
	if not spacing.has(cell):spacing[cell]=[]
	spacing[cell].append(Vector3(p.x,rad,p.z))
	var face:=Basis(Vector3.UP,TAU*M.salt(p.x-p.z*.37))
	var scaled:=face.scaled(Vector3(wide,size,wide))
	var at:=Vector3(p.x,float(w.drawn_height(p.x,p.z))-.018-shape.position.y*size,p.z)
	var xf:=Transform3D(scaled,at)
	# Long, thin meadow/yard margins divided into broad, contiguous spatial cells.
	var key:=Vector3i(floori(p.x/PATCH),form,floori(p.z/PATCH))
	if not slots[kind].has(key):slots[kind][key]=[]
	slots[kind][key].append(xf)
	return true
static func _cover(w,kind:String,cells:Dictionary)->void:
	var forms:Array=COVER.forms(w,kind)
	# Only this May coast instance gets the cool, salt-washed foliage finish.
	var mat:ShaderMaterial=COVER.skin(w,kind).duplicate()
	mat.set_shader_parameter("tint_a",Color("d2d6a6") if kind=="shrub" else Color("d9d4a0"))
	mat.set_shader_parameter("tint_b",Color("a2b47e") if kind=="shrub" else Color("a1a876"))
	mat.set_shader_parameter("season",.27)
	w.windy(mat)
	for key:Vector3i in cells:
		var poses:Array=cells[key]
		var centre:=Vector3((key.x+.5)*PATCH,poses[0].origin.y,(key.z+.5)*PATCH)
		var rel:Array=poses.map(func(t:Transform3D)->Transform3D:return Transform3D(t.basis,t.origin-centre))
		for level in 2:
			var mesh:ArrayMesh=forms[key.y][level]
			var mm:=MultiMesh.new()
			mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=mesh;mm.instance_count=rel.size()
			var box:AABB=rel[0]*mesh.get_aabb()
			for i in rel.size():
				mm.set_instance_transform(i,rel[i])
				box=box.merge(rel[i]*mesh.get_aabb())
			mm.custom_aabb=box
			var n:=MultiMeshInstance3D.new()
			n.multimesh=mm;n.position=centre;n.material_override=mat
			n.name="Hinterland_%s_%s_%s_%s_%s"%[kind,key.x,key.y,key.z,level]
			n.layers=5
			n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var near:=26. if kind=="shrub" else 15.
			n.visibility_range_begin=near if level else 0.
			n.visibility_range_end=(143. if kind=="shrub" else 65.) if level else near
			# Overhead expensive cast is unnecessary for these already shaded edge plants.
			WATER.laid(n,rel);w.add_child(n)
static func install(w,poses:Dictionary)->void:
	if not w.scanned or not COVER.ready():return
	var slots:={"shrub":{},"grass":{}}
	var ct:={"shrub":0,"grass":0}
	var removed:=0
	var crowded:=0
	var spacing:={}
	for id:String in poses:
		var keep:Array=[]
		for t:Transform3D in poses[id]:
			var p:=Vector2(t.origin.x,t.origin.z)
			var h:=t.basis.get_scale().y
			var dz:=absf(p.y-lane_z(p.x))
			if p.x>=X0-1.9 and p.x<=X1+1.9 and dz<HALF+.80+clampf(h*.21,.15,1.80):
				removed+=1
				continue
			var dry:=p.x>-37. and p.x<46. and p.y>65. and p.y<124.
			if dry and h<3.7 and not w._built_on(p.x,p.y):
				var margin:=_lot_margin(w,p)
				var edge:=margin<9.5 or (p.x>X0-7. and p.x<X1+3. and dz<9.2)
				if edge:
					# Larger true shrub crowns behind the light-seeking grass rim.
					var kind:="grass" if (margin<4.6 or dz<4.9) else "shrub"
					if _plant(w,slots,spacing,kind,t):ct[kind]+=1
					else:crowded+=1
					continue
			keep.append(t)
		poses[id]=keep
	_cover(w,"shrub",slots.shrub)
	_cover(w,"grass",slots.grass)
	_road(w);_utilities(w)
	var rear:=0
	for lot:Rect2 in w._lots:
		if lot.get_center().y>73.:rear+=1
	var nearest:=INF
	for i in 77:
		var x:=X0+i
		nearest=minf(nearest,Vector2(x,lane_z(x)-HALF-.15).length())
	w.set_meta("hinterland_report",{"houses_reused":rear,"poles":POLES.size(),"lane_length_projected_m":X1-X0,"lane_nearest":nearest,"shrubs":ct.shrub,"grass":ct.grass,"cleared_from_road":removed,"overlapping_crowns_removed":crowded})
