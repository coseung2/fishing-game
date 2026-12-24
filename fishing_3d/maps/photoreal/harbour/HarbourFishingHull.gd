extends RefCounted
## Original Solbaram scaled 9.77t-class FRP coastal boat. Nominal water y=0.
## Three sister-vessel styles retain the existing harbour berth/float envelope.
const M=preload("res://assets/AquariumMeshes.gd")
const F=preload("res://maps/photoreal/harbour/HarbourFacade.gd")
const T=preload("res://maps/photoreal/Timber.gd")
const DECK:=.425
const N:=64
const BOTTOM:=12
const SIDE:=10
static func style(seed_value:int)->int:return posmod(seed_value-70,3)
static func sheer(t:float,st:int)->float:
	return .72+.62*pow(1.-t,2.4)+.06*t+(.08 if st==0 else (.03 if st==1 else .12))*pow(1.-t,4.)
static func half_width(t:float,beam:float,st:int)->float:
	# Curved entry, full working midships and narrower transom, all <= old beam.
	var full:=pow(smoothstep(0.,.54,t),.66+float(st)*.055)
	var aft:=lerpf(1.,[.88,.92,.86][st],smoothstep(.70,1.,t))
	return beam*.5*lerpf(.022,1.,full)*aft
static func z_at(t:float,y:float,long:float)->float:
	return lerpf(-long*.5,long*.5,t)-.75*(1.-smoothstep(0.,.18,t))*clampf(y+.3,0.,1.6)
static func row(t:float,long:float,beam:float,st:int)->Array[Vector3]:
	var half:=half_width(t,beam,st)
	var keel:=lerpf(-.49,-.31,smoothstep(.68,1.,t))+.59*(1.-smoothstep(0.,.28,t))
	var chine:=.055+.18*(1.-smoothstep(0.,.23,t))
	var gun:=sheer(t,st)
	var right:Array[Vector3]=[]
	for j in BOTTOM+1:
		var u:=float(j)/BOTTOM
		var y:=lerpf(keel,chine,pow(u,1.18))+.035*sin(PI*u)*smoothstep(.12,.54,t)
		right.append(Vector3(.86*half*u,y,z_at(t,y,long)))
	for j in range(1,SIDE+1):
		var u:=float(j)/SIDE
		var y:=lerpf(chine,gun,u)
		var x:=half*lerpf(.86,1.045,u)+half*.025*sin(PI*u)
		right.append(Vector3(x,y,z_at(t,y,long)))
	var out:Array[Vector3]=[]
	for i in range(right.size()-1,0,-1):
		var p:=right[i];p.x=-p.x;out.append(p)
	out.append_array(right)
	return out
static func rows(long:float,beam:float,st:int,sections:int)->Array:
	var out:Array=[]
	for j in sections+1:out.append(row(float(j)/sections,long,beam,st))
	return out
static func deck_point(points:Array)->Vector3:
	for i in range(int(points.size()/2)-1,-1,-1):
		var a:Vector3=points[i+1];var b:Vector3=points[i]
		if a.y<=DECK and b.y>=DECK:return a.lerp(b,(DECK-a.y)/maxf(.00001,b.y-a.y))
	return points[0]
static func deck_pair(points:Array)->Array:
	var a:=deck_point(points)
	var thickness:=minf(.045,absf(a.x)*.32)
	a.x+=thickness
	var b:=a;b.x=-b.x
	return [a,b]
static func section(points:Array)->Array:
	var result:Array=points.duplicate()
	var l:Vector3=points[0]
	var r:Vector3=points[-1]
	var d:=deck_pair(points)
	var thick:=minf(.045,minf(absf(l.x),absf(r.x))*.35)
	r.x-=thick;r.y-=.018
	l.x+=thick;l.y-=.018
	result.append(r);result.append(d[1]);result.append(d[0]);result.append(l)
	return result
## Godot winding is clockwise. Use a single cross section topology all the way
## to bow/transom; no separate hovering inner skin or overlapping antifouling.
static func _face(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3)->void:
	var n:Vector3=(c-a).cross(b-a)
	if n.length_squared()<1.e-16:return
	n=n.normalized()
	for p:Vector3 in [a,b,c]:M._vert(st,p,n,Vector2(p.z*.55,(p.y+absf(p.x)*.30)*.55))
static func _loft_face(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,d:Vector3)->void:
	_face(st,a,b,c);_face(st,a,c,d)
static func shell(long:float,beam:float,st:int)->Dictionary:
	var outer:=M.surface();var inner:=M.surface();var deck:=M.surface();var cap:=M.surface()
	var rows_outer:=rows(long,beam,st,N)
	var sections:Array=[]
	for points:Array in rows_outer:sections.append(section(points))
	var outer_count:int=rows_outer[0].size();var count:int=sections[0].size()
	for j in N:
		var a:Array=sections[j];var b:Array=sections[j+1]
		for i in count:
			var q:=(i+1)%count
			var tool:=outer if i<outer_count-1 else (deck if i==outer_count+1 else inner)
			_loft_face(tool,a[i],b[i],b[q],a[q])
	for end:int in [0,N]:
		var sec:Array=sections[end]
		var poly:=PackedVector2Array()
		for p:Vector3 in sec:poly.append(Vector2(p.x,p.y))
		var inds:=Geometry2D.triangulate_polygon(poly)
		for i in range(0,inds.size(),3):
			var a:Vector3=sec[inds[i]];var b:Vector3=sec[inds[i+1]];var c:Vector3=sec[inds[i+2]]
			var wanted:=Vector3.FORWARD if end==0 else Vector3.BACK
			if (c-a).cross(b-a).dot(wanted)<0.:_face(cap,a,c,b)
			else:_face(cap,a,b,c)
	return {"outer":M.finish(outer),"inner":M.finish(inner),"deck":M.finish(deck),"cap":M.finish(cap),"sections":N+1,"profile":count}
## Preserve original gelcoat procedural texture and add real CC0 paint/rust
## scan only where physical fender/stain/waterline masks already exist.
static func hull_finish(long:float,trim:String,seed_value:int)->ShaderMaterial:
	var m:=ShaderMaterial.new()
	m.shader=preload("res://maps/photoreal/harbour/HarbourFishingHullFinish.gdshader")
	m.set_shader_parameter("pigment",Color(["f1efe8","e7e9eb","eee5d8"][style(seed_value)]))
	m.set_shader_parameter("bottom_paint",Color(["b23a2e","2f5f9e","2c5748"][style(seed_value)]))
	m.set_shader_parameter("boat_length",long)
	m.set_shader_parameter("boat_seed",float(seed_value))
	var gel=load("res://assets/materials/boat_gelcoat_diff.webp")
	var nor=load("res://assets/materials/boat_gelcoat_nor.webp")
	if gel!=null and nor!=null:
		m.set_shader_parameter("gelcoat",gel);m.set_shader_parameter("surface_normal",nor);m.set_shader_parameter("scan_mix",.68)
	var diff=load("res://assets/photoreal/green_metal_rust_diff.webp")
	var normal=load("res://assets/photoreal/green_metal_rust_nor.webp")
	var arm=load("res://assets/photoreal/green_metal_rust_arm.webp")
	if diff!=null and normal!=null and arm!=null:
		m.set_shader_parameter("rust_scan",diff);m.set_shader_parameter("rust_normal",normal);m.set_shader_parameter("rust_arm",arm);m.set_shader_parameter("rust_mix",.30)
	return m
static func add_shell(world,root:Node3D,long:float,beam:float,st:int,trim:String,seed_value:int,deck:Material)->void:
	var model:=shell(long,beam,st)
	var white:=hull_finish(long,trim,seed_value)
	for item:Array in [["outer","HullOuter",white],["inner","HullInner",white],["deck","HullSealedDeck",deck],["cap","HullBowTransom",white]]:
		var n:MeshInstance3D=world.draw_mesh(root,model[item[0]],Vector3.ZERO,item[2])
		n.name=item[1]
	root.set_meta("boat_loft_sections",model.sections)
	root.set_meta("boat_profile_points",model.profile)
## Sloped bridge fronts / individual recessed panes; lower wall is a shell of
## moulded bevel solids, leaving windows distinct from the body.
static func wheelhouse(root:Node3D,house_z:float,beam:float,seed_value:int,white:Material,band:Material,steel:Material)->void:
	var st:=style(seed_value)
	var h:float=.64+[0.0,.035,-.02][st]
	var y:=1.86
	var width:=beam*.60
	var front_z:=house_z-.98
	var rake:float=[-.24,-.34,-.30][st]
	var cab:=M.surface();var roof:=M.surface();var belt:=M.surface()
	T.piece(cab,Transform3D(Basis(),Vector3(0,1.02,house_z)),Vector3(width,1.12,2.0),.045)
	# True raked front plane and a roof with its front edge set back.
	var turn:=Transform3D(Basis(Vector3.UP,PI)*Basis(Vector3.RIGHT,rake),Vector3(0,y,front_z+.10))
	var tool:Dictionary={"glass":M.surface(),"frame":M.surface(),"seal":M.surface()}
	F.glazed_opening(tool,turn,0.,0.,h,width,0.,3 if st!=1 else 2,seed_value,.065)
	for side:float in [-1.,1.]:
		var a:=turn*Vector3(side*width*.5,-h*.5,0)
		var b:=turn*Vector3(side*width*.5,h*.5,0)
		T.piece(cab,Transform3D(turn.basis,(a+b)*.5),Vector3(.085,a.distance_to(b)+.04,.12),.012)
	for side:int in [1,3]:
		var tf:=Transform3D(Basis(Vector3.UP,side*PI*.5),Vector3(0,y,house_z+.04))
		F.glazed_opening(tool,tf,0.,0.,h,1.82,beam*.30,3 if st==1 else 2,seed_value+side,.055)
	var aft:=Transform3D(Basis(),Vector3(0,y,house_z+1.))
	F.glazed_opening(tool,aft,0.,0.,h,width,0.,2,seed_value+7,.055)
	T.piece(roof,Transform3D(Basis(Vector3.RIGHT,.015),Vector3(0,y+h*.5+.075,house_z+.10)),Vector3(beam*.68,.14,2.15),.045)
	T.piece(belt,Transform3D(Basis(),Vector3(0,1.50,house_z)),Vector3(beam*.61,.09,2.02),.02)
	T.put(root,cab,white).name="WheelhouseCabin"
	T.put(root,roof,white).name="WheelhouseRoof"
	T.put(root,belt,band).name="WheelhouseBelt"
	T.put(root,tool.glass,F.glazing()).name="WheelhouseGlazing"
	T.put(root,tool.frame,white).name="WheelhouseFrames"
	T.put(root,tool.seal,F.gasket_material()).name="WheelhouseGaskets"
	var equip:=M.surface();var dark:=M.surface()
	var roof_y:=y+h*.5+.145
	var mast:=Vector3(beam*.15,roof_y,house_z+.43)
	F.rod(equip,Transform3D.IDENTITY,mast,mast+Vector3.UP*.42,.028,12)
	T.piece(equip,Transform3D(Basis(Vector3.UP,.12*st),mast+Vector3.UP*.43),Vector3(.78+.08*st,.11,.14),.035)
	T.piece(dark,Transform3D(Basis(),mast+Vector3.UP*.35),Vector3(.18,.13,.18),.02)
	for k in 2:
		var antenna:=Vector3((-1. if k==0 else 1.)*beam*.22,roof_y,house_z+.65-.15*k)
		F.rod(equip,Transform3D.IDENTITY,antenna,antenna+Vector3(.02,1.0+.18*st,.05),.009,8)
	var roof_metal:=T.finish("rusty_metal_02",4.,Color("b9b8af"),.66)
	roof_metal.metallic=.42
	T.put(root,equip,roof_metal).name="BridgeRadarAntennae"
	T.put(root,dark,F.gasket_material()).name="BridgeRadarBearing"
## Actual raised hatch on the existing forward step top, plus bow bitts and
## side rollers on the exact gunwale points. Leave existing coil/net/hauler.
static func deck_hardware(root:Node3D,long:float,beam:float,st:int,steel:Material,white:Material)->void:
	var tool:=M.surface();var lid:=M.surface()
	var h:=.88+.22*.3+.03
	var p:=Vector3(0,h+.065,-long*.22)
	T.piece(lid,Transform3D(Basis(),p),Vector3(beam*.48,.13,long*.052),.025)
	for s:float in [-1.,1.]:
		F.rod(tool,Transform3D.IDENTITY,p+Vector3(-beam*.13,.068,s*long*.018),p+Vector3(beam*.13,.068,s*long*.018),.013,8)
	var t:=.18
	var pts:=row(t,long,beam,st)
	var deck_edge:=absf(deck_point(pts).x)
	for s:float in [-1.,1.]:
		var at:=Vector3(s*deck_edge*.55,.88+.17*.3+.03,-long*.17)
		F.rod(tool,Transform3D.IDENTITY,at,at+Vector3.UP*.19,.037,12)
		F.rod(tool,Transform3D.IDENTITY,at+Vector3(-.075,.19,0),at+Vector3(.075,.19,0),.024,12)
	var q:=row(.42,long,beam,st)
	for side:float in [-1.,1.]:
		var gun:Vector3=q[0] if side<0. else q[-1]
		var at:=gun+Vector3(-side*.025,.035,0)
		F.rod(tool,Transform3D.IDENTITY,at+Vector3(0,-.025,-.23),at+Vector3(0,-.025,.23),.036,16)
		for z:float in [-.25,.25]:F.rod(tool,Transform3D.IDENTITY,at+Vector3(0,-.065,z),at+Vector3(0,.045,z),.025,10)
	var hardware:=T.finish("rusty_metal_02",4.8,Color("a9aaa0"),.64)
	hardware.metallic=.58
	T.put(root,tool,hardware).name="FishingRollersBitts"
	T.put(root,lid,white).name="FishHoldHatch"
## Registration is paint on the inclined topside, not a vertical floating
## billboard. Sample the same loft sections as the real outer mesh.
static func _registration_surface_x(y:float,z:float,long:float,beam:float,st:int)->float:
	var section_f:=clampf((z/long+.5)*N,0.,float(N)-.0001)
	var j:=int(section_f)
	var a:=row(float(j)/N,long,beam,st)
	var b:=row(float(j+1)/N,long,beam,st)
	var o:=Vector3(beam,y,z)
	for k in range(BOTTOM+SIDE,a.size()-1):
		for tri:Array in [[a[k],b[k],b[k+1]],[a[k],b[k+1],a[k+1]]]:
			var hit=Geometry3D.ray_intersects_triangle(o,Vector3.LEFT,tri[0],tri[1],tri[2])
			if hit!=null:return hit.x
	return absf(deck_point(a).x)
static func registration(root:Node3D,long:float,beam:float,st:int,seed_value:int)->void:
	for s:float in [-1.,1.]:
		# Clear the rubbing strake/gunwale while staying on the dry topside.
		var t:=.57
		var y:=.49
		var z:=z_at(t,y,long)
		var x:=_registration_surface_x(y,z,long,beam,st)
		var slope:=(_registration_surface_x(y+.05,z,long,beam,st)-_registration_surface_x(y-.05,z,long,beam,st))/.10
		var label:=Label3D.new()
		label.text="솔바람 %d호"%int(7+posmod(seed_value-70,6))
		var bold:=FontVariation.new()
		bold.base_font=preload("res://Gowun.ttf")
		bold.variation_embolden=.8
		label.font=bold;label.font_size=40;label.pixel_size=.0045
		label.outline_size=0;label.modulate=Color("253342")
		label.no_depth_test=false;label.double_sided=false
		label.name="FishingRegistration_%d"%int(s>0)
		var orientation:=Basis(Vector3.UP,s*PI*.5)*Basis(Vector3.RIGHT,atan(slope))
		var span:=label.font.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1.,label.font_size)*label.pixel_size
		# Fit the complete glyph envelope (not just the nominal font size) against
		# every actual sampled section. Keep a minimal 3mm ink-to-shell separation.
		var offset:=.003
		for iy in 11:
			for ix in 13:
				var p:=orientation*Vector3(span.x*(float(ix)/12.-.5),span.y*(float(iy)/10.-.5),0)
				var sx:=_registration_surface_x(y+p.y,z+p.z,long,beam,st)
				offset=maxf(offset,sx-x-s*p.x+.003)
		label.transform=Transform3D(orientation,Vector3(s*(x+offset),y,z))
		root.add_child(label)
