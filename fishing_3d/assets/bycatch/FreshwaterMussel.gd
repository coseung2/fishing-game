extends RefCounted
## Freshwater unionid Nodularia douglasiae (말조개), two individually
## watertight thick valves, no marine epibionts or copied textures.
## size = actual length in metres, 0.05–0.12. +X is towards hook at origin.

const MIN_SIZE:=.05
const MAX_SIZE:=.12
const SIDES:=80
const OUT_RINGS:=44
const IN_RINGS:=16

class MusselRig extends Node3D:
	var visual:Node3D
	var phase:float
	var shell_length_m:float
	## Passive object: small lifting sway only. No opening/closing motion,
	## no biological or gameplay simulation, hook contact stays at origin.
	func pose(t:float,vigor:float)->void:
		var v:=clampf(vigor,0.,1.)
		visual.rotation=Vector3(.075*v*sin(t*3.1+phase),.055*v*sin(t*2.37+phase*.6),.065*v*cos(t*2.6+phase))

static func _outline(a:float,variant:int)->Vector2:
	var c:=cos(a);var s:=sin(a)
	# Asymmetric elongate unionid outline: rounded anterior (hook is
	# +X tip), slightly pointed/sloping posterior, upper dorsal largely
	# straight and lower ventral conspicuously curved.
	var x:=-.5+.5*c
	var height:float=[.46,.49,.42][variant]
	var amp:=height*(.38 if s>=0. else .62)
	var dorsal:=pow(absf(s),.70) if s>=0. else pow(absf(s),.89)
	var asym:=.94+.13*c
	var y:=signf(s)*amp*dorsal*asym
	if s>=0.:
		y+=.013*sin(a)*cos(a)-.035*pow(maxf(0.,-c),1.6)*sin(a)
	else:y+=.018*pow(maxf(0.,-c),2.)*absf(s)
	return Vector2(x,y)

static func _center(variant:int)->Vector2:
	# Beak in anterior half, not at the ellipse center.
	return Vector2([-.28,-.31,-.25][variant],[.102,.113,.092][variant])

static func _rim(a:float)->float:
	# Tiny dark seam narrows to exact physical contact at the caught lip.
	return .00065*(.5-.5*cos(a))

static func _outer_relief(r:float,a:float,variant:int,phase:float)->Vector2:
	# Age rings share one umbo; non-uniform spacing compressed near rim,
	# curved angular waves, not straight ribs or superficial flat stripes.
	var warping:=(.017*sin(a*3.+phase)+.008*sin(a*7.-phase))*sin(r*PI)
	var t:=clampf(r+warping,0.,1.)
	var age_phase:=TAU*(8.5*t+4.*t*t)
	var fine:=pow(.5+.5*cos(age_phase),5.)
	var occasional:=pow(.5+.5*cos(age_phase*.30+.7),9.)
	var edge_fade:=smoothstep(.07,.24,r)*(1.-smoothstep(.94,1.,r))
	var annulus:=(.0022*fine+.0020*occasional)*edge_fade
	# Small W-like juvenile nodules around worn umbo. Low posterior
	# keel is integral to the valve surface, never a detached ornament.
	var w:=pow(.5+.5*cos(a*4.+4.*sin(a*2.)+phase),6.)
	var umbo_nodule:=.0028*w*exp(-pow((r-.20)/.09,2.))
	return Vector2(annulus+umbo_nodule,fine*.63+occasional*.37)

static func _outer_z(r:float,a:float,variant:int,phase:float)->float:
	var width:float=[.172,.183,.153][variant]
	# Convex smooth upper inflation, tapering toward elongated lip.
	var dome:=width*pow(maxf(0.,1.-r*r),.72)
	var topward:=.89+.11*sin(a)
	# Center limit independent of angle to ensure one apex and no cracks.
	dome*=lerpf(1.,topward,smoothstep(0.,.45,r))
	var keel:=.0055*exp(-pow(wrapf(a-PI*.84,-PI,PI)/.16,2.))*sin(PI*r)
	return dome+_rim(a)*r+_outer_relief(r,a,variant,phase).x+keel

static func _color_outer(r:float,a:float,variant:int,phase:float)->Color:
	var base:Color=[Color("65513b"),Color("695f3b"),Color("524b37")][variant]
	var warm:=.5+.5*sin(a*2.+phase)
	var grain:=.5+.5*sin(a*19.+r*63.+phase)*sin(a*9.-r*48.)
	var shade:=.85+.13*warm+.09*grain
	var rings:=_outer_relief(r,a,variant,phase).y
	var c:=base*shade
	c=c.lerp(Color("302e24"),rings*.40)
	# Umbonal periostracum wear is localized; age-darkened lip and
	# patchy adhered freshwater silt remain subtle.
	var erosion:=(1.-smoothstep(.10,.31,r))*(.72+.28*grain)
	c=c.lerp(Color("b0a591"),erosion*.70)
	var dark_edge:=smoothstep(.83,.99,r)
	c=c.lerp(Color("302b1f"),dark_edge*.60)
	var sand:=smoothstep(.73,.94,grain)*smoothstep(.34,.72,r)*smoothstep(-.12,.80,-sin(a))
	c=c.lerp(Color("9b8968"),sand*.27)
	# Alpha carries roughness only; shader never writes ALPHA.
	c.a=clampf(.57+.14*erosion+.09*sand-.09*dark_edge,.45,.85)
	return c

static func _color_inner(r:float,a:float)->Color:
	var c:=Color("c5c3b6").lerp(Color("d3d4cd"),.55+.35*sin(a*3.+r*13.))
	c=c.lerp(Color("887b59"),smoothstep(.82,1.,r)*.68)
	c.a=.40+.12*smoothstep(.74,1.,r)
	return c

static func _put(s:SurfaceTool,p:Vector3,uv:Vector2,c:Color)->void:
	s.set_uv(uv)
	s.set_color(c)
	s.add_vertex(p)

static func _emit(s:SurfaceTool,p0:Vector3,p1:Vector3,p2:Vector3,c0:Color,c1:Color,c2:Color,size:float,reverse:bool)->void:
	# Godot uses clockwise front faces. Reverse is determined by
	# valve handedness and whether face is inner vs outer.
	for i in ([0,2,1] if reverse else [0,1,2]):
		var p:Vector3=[p0,p1,p2][i];var c:Color=[c0,c1,c2][i]
		_put(s,p,Vector2(1.+p.x/size,.5+p.y/size),c)

static func _disk_points(size:float,side:float,variant:int,phase:float,count:int,inner:bool)->Dictionary:
	var center:=_center(variant)
	var points:Array[PackedVector3Array]=[]
	var colors:Array[PackedColorArray]=[]
	for i in range(1,count+1):
		var u:=float(i)/count
		# Denser exterior rim sampling, where annuli are tighter.
		var r:=1.-pow(1.-u,1.22) if not inner else u
		var row:=PackedVector3Array();var cols:=PackedColorArray()
		for j in SIDES:
			var a:=TAU*float(j)/SIDES
			var edge:=_outline(a,variant)
			if inner:edge=center.lerp(edge,.977)
			var xy:=center.lerp(edge,r)
			var z:=_outer_z(r*(.977 if inner else 1.),a,variant,phase)
			if inner:
				# Bowl inner wall offset, true ~1.0–2.4 mm shell at full
				# scale; front lip thickness has its own closed bridge.
				var th:float=[.020,.022,.017][variant]
				z=maxf(.004+_rim(a),z-th)
			# Exact anterior caught point lies on each outside lip.
			if not inner and i==count and j==0:xy=Vector2.ZERO;z=0.
			row.append(Vector3(xy.x,xy.y,z*side)*size)
			cols.append(_color_inner(r,a) if inner else _color_outer(r,a,variant,phase))
		points.append(row);colors.append(cols)
	var cz:=_outer_z(0.,0.,variant,phase)
	if inner:cz-=float([.020,.022,.017][variant])
	var c:=(_color_inner(0.,0.) if inner else _color_outer(0.,0.,variant,phase))
	return {"points":points,"colors":colors,"center":Vector3(center.x,center.y,cz*side)*size,"center_color":c}

static func _disk(s:SurfaceTool,data:Dictionary,size:float,reverse:bool)->void:
	var rows:Array=data.points;var cols:Array=data.colors
	for j in SIDES:
		var k:=(j+1)%SIDES
		_emit(s,data.center,rows[0][k],rows[0][j],data.center_color,cols[0][k],cols[0][j],size,reverse)
	for i in rows.size()-1:
		for j in SIDES:
			var k:=(j+1)%SIDES
			_emit(s,rows[i][j],rows[i][k],rows[i+1][j],cols[i][j],cols[i][k],cols[i+1][j],size,reverse)
			_emit(s,rows[i][k],rows[i+1][k],rows[i+1][j],cols[i][k],cols[i+1][k],cols[i+1][j],size,reverse)

static func _valve(size:float,side:float,variant:int,phase:float)->ArrayMesh:
	var s:=SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var outer:=_disk_points(size,side,variant,phase,OUT_RINGS,false)
	var inner:=_disk_points(size,side,variant,phase,IN_RINGS,true)
	s.set_smooth_group(0)
	_disk(s,outer,size,side<0.)
	s.set_smooth_group(1)
	_disk(s,inner,size,side>0.)
	var o:PackedVector3Array=outer.points.back();var inn:PackedVector3Array=inner.points.back()
	var oc:PackedColorArray=outer.colors.back();var ic:PackedColorArray=inner.colors.back()
	s.set_smooth_group(2)
	for j in SIDES:
		var k:=(j+1)%SIDES
		# The interior disk and the exterior disk wind oppositely; rim
		# connects their exact endpoints, closing each entire valve.
		_emit(s,o[j],o[k],inn[j],oc[j],oc[k],ic[j],size,side<0.)
		_emit(s,o[k],inn[k],inn[j],oc[k],ic[k],ic[j],size,side<0.)
	s.generate_normals()
	s.index()
	s.generate_tangents()
	return s.commit()

static func _finish()->ShaderMaterial:
	var shader:=Shader.new()
	shader.code="""shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx, depth_draw_opaque;
void fragment(){
    ALBEDO = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
    ROUGHNESS = clamp(COLOR.a,0.36,0.86);
    METALLIC = 0.0;
    SPECULAR = 0.34;
}"""
	var material:=ShaderMaterial.new();material.shader=shader
	return material

static func build(seed:int,size:float)->Node3D:
	if not is_finite(size) or size<MIN_SIZE or size>MAX_SIZE:
		push_error("FreshwaterMussel.build: shell length must be 0.05–0.12 m")
		return null
	var variant:=posmod(seed,3)
	var rng:=RandomNumberGenerator.new();rng.seed=seed
	var rig:=MusselRig.new();rig.name="BycatchFreshwaterMussel"
	rig.phase=rng.randf_range(0.,TAU);rig.shell_length_m=size
	rig.set_meta("variant",variant);rig.set_meta("size",size)
	rig.set_meta("species","Nodularia douglasiae");rig.set_meta("shell_length_m",size)
	rig.set_meta("hook_axis",Vector3.RIGHT)
	var marker:=Marker3D.new();marker.name="Hook";rig.add_child(marker)
	rig.visual=Node3D.new();rig.visual.name="ClosedPairedValves";rig.add_child(rig.visual)
	var mat:=_finish()
	for side in [-1.,1.]:
		var valve:=MeshInstance3D.new()
		valve.name="LeftValve" if side<0. else "RightValve"
		valve.mesh=_valve(size,side,variant,rig.phase)
		valve.material_override=mat
		rig.visual.add_child(valve)
	rig.pose(0.,0.)
	return rig
