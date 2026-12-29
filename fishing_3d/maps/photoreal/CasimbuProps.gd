extends RefCounted
## Xingu dry-season day camp, small river boat and sight-casting station.
## Visual-only apart from the four pre-existing tarp pole collision boxes.
## No map RNG calls; construction may be on a worker thread.
const P = preload("res://assets/Props.gd")
const DIR = "res://assets/photoreal/"
const FABRIC = preload("res://maps/photoreal/CasimbuFabric.gdshader")

static func _scan(id:String, color:Color, metallic:float=0.0)->StandardMaterial3D:
	var m=StandardMaterial3D.new()
	m.albedo_texture=load(DIR+id+"_diff.webp")
	m.normal_enabled=true
	m.normal_texture=load(DIR+id+"_nor.webp")
	m.normal_scale=.85
	m.roughness_texture=load(DIR+id+"_arm.webp")
	m.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.ao_enabled=true
	m.ao_texture=m.roughness_texture
	m.ao_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.albedo_color=color
	m.metallic=metallic
	m.metallic_specular=.24
	return m

static func _fabric(color:Color, second:Color, stripes:float, freq:float)->ShaderMaterial:
	var m=ShaderMaterial.new()
	m.shader=FABRIC
	m.set_shader_parameter("base_color",color)
	m.set_shader_parameter("second_color",second)
	m.set_shader_parameter("striping",stripes)
	m.set_shader_parameter("frequency",freq)
	return m

# Closed swept tube. UV.x follows the axis (grain), UV.y runs across a
# narrow selected strip inside a plank, avoiding scan seams on round posts.
static func _tube(parent:Node3D, points:Array, radii:Array, mat:Material, sides:int=12, seed:float=.13)->MeshInstance3D:
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings:Array=[]
	var lengths:Array=[0.0]
	for i in points.size():
		var p:Vector3=points[i]
		var axis:Vector3=(points[mini(i+1,points.size()-1)]-points[maxi(0,i-1)]).normalized()
		var u:Vector3=axis.cross(Vector3.UP)
		if u.length_squared()<.01: u=axis.cross(Vector3.RIGHT)
		u=u.normalized()
		var v:Vector3=axis.cross(u)
		var ring:Array=[]
		for j in sides:
			var a:float=TAU*j/sides
			var shape:float=1.0+.035*sin(a*3.0+i*.7)
			ring.append(p+(u*cos(a)+v*sin(a))*float(radii[i])*shape)
		rings.append(ring)
		if i>0: lengths.append(float(lengths[-1])+p.distance_to(points[i-1]))
	for i in points.size()-1:
		st.set_smooth_group(0)
		for j in sides:
			var k:int=(j+1)%sides
			var uv0:=Vector2(seed+float(lengths[i])*.38,.36+.09*float(j)/sides)
			var uv1:=Vector2(seed+float(lengths[i+1])*.38,uv0.y)
			var uv2:=Vector2(uv0.x,.36+.09*float(j+1)/sides)
			var uv3:=Vector2(uv1.x,uv2.y)
			_tri(st,rings[i][j],rings[i+1][k],rings[i][k],uv0,uv3,uv2)
			_tri(st,rings[i][j],rings[i+1][j],rings[i+1][k],uv0,uv1,uv3)
	st.set_smooth_group(-1)
	for j in sides:
		var k:int=(j+1)%sides
		_tri(st,points[0],rings[0][j],rings[0][k],Vector2(.4,.4),Vector2(.35,.35),Vector2(.45,.40))
		_tri(st,points[-1],rings[-1][k],rings[-1][j],Vector2(.4,.4),Vector2(.35,.35),Vector2(.45,.40))
	st.generate_normals()
	st.generate_tangents()
	return P.part(parent,st.commit(),Vector3.ZERO,mat)

static func _tri(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,ua:Vector2,ub:Vector2,uc:Vector2)->void:
	st.set_uv(ua); st.add_vertex(a)
	st.set_uv(ub); st.add_vertex(b)
	st.set_uv(uc); st.add_vertex(c)

static func _rope(parent:Node3D,points:Array,r:float,mat:Material)->void:
	var rr:Array=[]
	for _p in points: rr.append(r)
	_tube(parent,points,rr,mat,8)

static func _coil(parent:Node3D,at:Vector3,r:float,mat:Material)->void:
	var points:Array=[]
	for i in 81:
		var t:float=float(i)/80.0
		var a:float=t*TAU*3.3
		var rad:float=r*(1.0-.58*t)
		points.append(at+Vector3(cos(a)*rad,.005+.017*t,sin(a)*rad))
	_rope(parent,points,.007,mat)

static func _ring(parent:Node3D,at:Vector3,r:float,mat:Material)->void:
	var mesh=TorusMesh.new()
	mesh.inner_radius=r*.83
	mesh.outer_radius=r
	mesh.rings=24
	mesh.ring_segments=8
	P.part(parent,mesh,at,mat)

## A leader spool and a split-ring plier: places to prepare a visible-fish
## lure rather than a generic decorative box; no item pickup or rule here.
static func _prep(parent:Node3D,at:Vector3,metal:Material,poly:Material)->void:
	var root=Node3D.new()
	root.name="SightCastLeaderStation"
	root.position=at
	parent.add_child(root)
	for i in 2:
		var p=Vector3(float(i)*.10,.034,float(i)*-.05)
		_tube(root,[p+Vector3.DOWN*.024,p+Vector3.DOWN*.020,p+Vector3.DOWN*.014,p+Vector3.UP*.014,p+Vector3.UP*.020,p+Vector3.UP*.024],[.037,.042,.027,.027,.042,.037],poly,24)
		for j in 6: _ring(root,p+Vector3.UP*(j-2.5)*.004,.031,metal)
	for s in [-1.0,1.0]:
		_tube(root,[Vector3(s*.045,.016,.17),Vector3(s*.031,.016,.105),Vector3(s*.015,.016,.056)],[.012,.013,.009],poly,12)
		_tube(root,[Vector3(s*.018,.016,.07),Vector3(0,.016,.045),Vector3(-s*.009,.018,.012),Vector3(-s*.006,.022,-.010)],[.005,.011,.006,.003],metal,10)
	_tube(root,[Vector3(0,.005,.045),Vector3(0,.029,.045)],[.012,.012],metal)

static func shelf(map:Node3D,canoe:Node3D)->void:
	var wood=_scan("rough_wood",Color(.78,.68,.52))
	var metal=_scan("rusty_metal_02",Color(.8,.85,.85),.58)
	var rope=_fabric(Color("81745c"),Color("6b6255"),0.0,160.0)
	var poly=_fabric(Color("535a50"),Color("555d56"),0.0,260.0)
	var base:=Vector3(15.0,minf(float(map.height(15.0,7.6)),.05)-.12,7.6)
	_tube(map,[base,Vector3(15.012,.18,7.61),Vector3(15.005,.92,7.605),Vector3(15.01,1.0,7.60)],[.061,.055,.051,.044],wood,16)
	for j in 4:
		var points:Array=[]
		for i in 25:
			var a:float=i*TAU/24.0
			points.append(Vector3(15.005+cos(a)*.06,.67+j*.014+i*.00025,7.605+sin(a)*.06))
		_rope(map,points,.008,rope)
	# Deck rope stays aboard during float animation; bank coil is fixed.
	_coil(map,Vector3(15.20,float(map.height(15.20,7.75))+.018,7.75),.15,rope)
	_coil(canoe,Vector3(.05,.23,-1.7),.13,rope)
	# Existing shelf equipment is on the right; prep tools remain on the
	# high part of that same shelf, out of the centre stance.
	_prep(map,Vector3(19.0,.615,.48),metal,poly)

static func _fabric_panel(parent:Node3D, corners:Array, mat:Material, hammock:bool=false)->void:
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows:int=20
	var cols:int=16
	var fn=func(u:float,v:float)->Vector3:
		var p:Vector3=corners[0].lerp(corners[1],u).lerp(corners[2].lerp(corners[3],u),v)
		if hammock:
			p.x=corners[0].x+(u-.5)*(.035+.885*sin(v*PI))
			p.y-=.76*sin(v*PI)+.11*sin(u*PI)*sin(v*PI)
		else:
			p.y-=.085*sin(u*PI)*sin(v*PI)+.02*sin(v*PI*5.0)*sin(u*PI)
		return p
	for sign_y in [-1,1]:
		st.set_smooth_group(0)
		for j in rows:
			for i in cols:
				var u0=float(i)/cols; var u1=float(i+1)/cols
				var v0=float(j)/rows; var v1=float(j+1)/rows
				var a:Vector3=fn.call(u0,v0)+Vector3.UP*sign_y*.0025
				var b:Vector3=fn.call(u1,v0)+Vector3.UP*sign_y*.0025
				var c:Vector3=fn.call(u1,v1)+Vector3.UP*sign_y*.0025
				var d:Vector3=fn.call(u0,v1)+Vector3.UP*sign_y*.0025
				var ua:=Vector2(u0,v0); var ub:=Vector2(u1,v0); var uc:=Vector2(u1,v1); var ud:=Vector2(u0,v1)
				if sign_y>0:
					_tri(st,a,b,c,ua,ub,uc); _tri(st,a,c,d,ua,uc,ud)
				else:
					_tri(st,a,c,b,ua,uc,ub); _tri(st,a,d,c,ua,ud,uc)
	# Closing hems: finite fabric thickness, not an uncullable card.
	st.set_smooth_group(-1)
	for e in 4:
		var segments:int=cols if e%2==0 else rows
		for i in segments:
			var f0=float(i)/segments;var f1=float(i+1)/segments
			var uv_a:Vector2;var uv_b:Vector2
			match e:
				0: uv_a=Vector2(f0,0);uv_b=Vector2(f1,0)
				1: uv_a=Vector2(1,f0);uv_b=Vector2(1,f1)
				2: uv_a=Vector2(1-f0,1);uv_b=Vector2(1-f1,1)
				_: uv_a=Vector2(0,1-f0);uv_b=Vector2(0,1-f1)
			var a:Vector3=fn.call(uv_a.x,uv_a.y);var b:Vector3=fn.call(uv_b.x,uv_b.y)
			_tri(st,a+Vector3.UP*.0025,b-Vector3.UP*.0025,b+Vector3.UP*.0025,uv_a,uv_b+Vector2(.001,.001),uv_b)
			_tri(st,a+Vector3.UP*.0025,a-Vector3.UP*.0025,b-Vector3.UP*.0025,uv_a,uv_a+Vector2(.001,.001),uv_b+Vector2(.001,.001))
	st.generate_normals();st.generate_tangents()
	P.part(parent,st.commit(),Vector3.ZERO,mat)

## Props.rounded(), its arrays kept in the place's baked file.
static func _rounded(map:Node3D,parent:Node3D,pos:Vector3,size:Vector3,r:float,mat:Material)->void:
	var mesh:=ArrayMesh.new()
	var arrays:Array=map.keep('rounded',P.rounded_arrays.bind(size,r)) if map.has_method('keep') else P.rounded_arrays(size,r)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	P.part(parent,mesh,pos,mat)

static func camp(map:Node3D,canoe:Node3D,bx:float,y:float,z:float)->void:
	var wood=_scan("rough_wood",Color(.82,.72,.56))
	var engine=_scan("rusty_metal_02",Color("9c5346"),.48)
	var steel=_scan("rusty_metal_02",Color("999b96"),.68)
	var rope=_fabric(Color("9e9072"),Color("8f7c62"),0.0,140.0)
	var tarp=_fabric(Color("325b76"),Color("36556a"),0.0,420.0)
	var cloth=_fabric(Color("8f442c"),Color("bd9148"),1.0,330.0)
	## A small exposed longtail engine mounted on the original stern.
	_rounded(map,canoe,Vector3(0,.32,2.35),Vector3(.28,.10,.30),.022,steel)
	_rounded(map,canoe,Vector3(0,.46,2.40),Vector3(.27,.23,.31),.045,engine)
	_rounded(map,canoe,Vector3(0,.59,2.33),Vector3(.28,.11,.22),.032,engine)
	for i in 5:
		_rounded(map,canoe,Vector3(0,.375+i*.031,2.46),Vector3(.30,.016,.22),.006,steel)
	_tube(canoe,[Vector3(0,.44,2.53),Vector3(0,.26,3.35),Vector3(0,-.02,4.95)],[.034,.028,.019],steel,14)
	for s in [-1.0,1.0]:
		_tube(canoe,[Vector3(s*.06,.34,2.32),Vector3(s*.14,.34,2.25),Vector3(s*.18,.43,1.94)],[.018,.016,.012],steel)
		_rounded(map,canoe,Vector3(s*.14,.31,2.28),Vector3(.055,.055,.12),.012,steel)
	var corners:Array=[]
	for p in [Vector3(-2,0,-1.6),Vector3(2,0,-1.6),Vector3(-2,0,1.6),Vector3(2,0,1.6)]:
		var tall:float=2.3 if p.x<0 else 1.8
		var centre:=Vector3(bx+p.x,y+tall*.5,z+p.z)
		# Exact original solid footprint, position, extent.
		map.solid(centre,Vector3(.09,tall,.09))
		var low:=Vector3(centre.x,minf(y,float(map.height(centre.x,centre.z)))-.09,centre.z)
		var high:=Vector3(centre.x,y+tall,centre.z)
		_tube(map,[low,low.lerp(high,.4)+Vector3(.014,0,.007),high],[.045,.042,.037],wood,12,.21+p.x*.13+p.z*.08)
		corners.append(high+Vector3(signf(p.x)*.27,0,signf(p.z)*.30))
		var anchor:=high+Vector3(signf(p.x)*.38,0,signf(p.z)*.40)
		anchor.y=float(map.height(anchor.x,anchor.z))+.04
		_rope(map,[high,high.lerp(anchor,.45)+Vector3.DOWN*.025,anchor],.006,rope)
		_tube(map,[anchor-Vector3.UP*.14,anchor+Vector3.UP*.08],[.018,.013],wood)
	_fabric_panel(map,corners,tarp)
	var a:=Vector3(bx-1.95,y+1.45,z-1.5)
	var b:=Vector3(bx-1.95,y+1.45,z+1.5)
	_fabric_panel(map,[a,a,b,b],cloth,true)
	for end in [a,b]:
		var inward:float=1.0 if end.z<z else -1.0
		for i in 6:
			var f:float=(float(i)-2.5)/5.0
			_rope(map,[end+Vector3(0,.10,-inward*.10),end+Vector3(f*.12,-.12,inward*.18)],.003,rope)
