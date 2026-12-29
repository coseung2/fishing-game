extends RefCounted
## Summer Caddo shore. Pure, private-seed placement over the original collision.
## Axes/metres: Vector2.x = world x, Vector2.y = world z; water rests at y=0.
const Outer := preload("res://maps/photoreal/CypressOuterEcotopes.gd")
const Patch := preload("res://maps/photoreal/GroundPatch.gd")
const Gate := preload("res://assets/photoreal/cypress/ground/CypressNearBank.gd")
const HERE := "res://assets/photoreal/cypress/ground/"
const MAIN := "forest_leaves_03"
const ALT := "cypress/ground/brown_mud_02"
const SEED := 18490703
const BAIT_FOOT := Vector2(5.9,36.9)
const EAST_EYE := Vector2(32.0,26.0)
const EAST_BLOCK := Vector2(44.13,27.5)
const OX := Vector2(0.,-24.)
const PEBBLE := [Color("645e4f"), Color("868174"), Color("847a68"), Color("565447"), Color("736f63")]
const LEE := [Vector2(7.4,17.6),Vector2(8.4,16.2),Vector2(-14.,-9.),Vector2(-17.,-17.),Vector2(-15.,-24.),Vector2(-8.8,-33.),Vector2(14.5,-11.),Vector2(16.,-19.),
	Vector2(13.,-24.),Vector2(8.4,-35.),Vector2(-8.,4.),Vector2(11.,9.),Vector2(-8.,17.),Vector2(8.,21.),Vector2(-10.,28.),Vector2(12.,26.)]
const KINDS := ["lily","duckweed","cattail","sedge","grass"]
# Distance in metres from a batch centre (tiles are 6 m, not the map origin).
const RANGES := [[4.5,10.,50.],[2.6,5.2,42.],[12.,30.,77.],[8.,21.,51.],[6.,17.,40.]]

static func _lh(p:Vector2)->float:
	var q:=Vector2(fposmod(p.x*.1031,1.0),fposmod(p.y*.1031,1.0))
	return fposmod(sin(q.x*127.1+q.y*311.7)*43758.5453,1.0)
static func _ln(p:Vector2)->float:
	var i:=Vector2(float(int(floor(p.x))),float(int(floor(p.y))))
	var f:Vector2 = p - i
	f=Vector2(f.x*f.x*(3.0-2.0*f.x),f.y*f.y*(3.0-2.0*f.y))
	return lerpf(lerpf(_lh(i),_lh(i+Vector2(1,0)),f.x),lerpf(_lh(i+Vector2(0,1)),_lh(i+Vector2(1,1)),f.x),f.y)
static func _lfbm(p:Vector2)->float:
	return _ln(p)*.56+_ln(p*2.17+Vector2(7.3,1.9))*.29+_ln(p*4.61-Vector2(2.1,4.3))*.15
static func _bank(world, p:Vector2) -> float:
	var v := p - OX
	return v.length()-float(world.radius_at(v.angle()))

static func _point(world, a:float, s:float) -> Vector2:
	return OX+Vector2.from_angle(a)*(float(world.radius_at(a))+s)

static func _hard(p:Vector2,r:float) -> bool:
	# The radius is the shoot/raft's footprint, not just its stem.
	return Rect2(-2.5,-3.0,5.0,43.).grow(r).has_point(p) or Rect2(-5.4,-4.5,10.8,12.5).grow(r).has_point(p) or Rect2(6.4,36.,10.0,11.5).grow(r).has_point(p) or p.distance_to(Vector2(6.2,1.2))<3.2+r or (p-Geometry2D.get_closest_point_to_segment(p,Vector2(.2,36.0),Vector2(11.,38.4))).length()<1.5+r

static func _channel(p:Vector2,r:float) -> bool:
	# The original two clear cast corridors, plus the reach by the pier.
	return _hard(p,r) or Rect2(-11.,-26.,22.,29.).grow(r).has_point(p) or Rect2(-6.,-38.,12.,41.).grow(r).has_point(p)

static func _clear_trunks(world, p:Vector2,rad:float) -> bool:
	for t:Vector3 in world._trunks:
		if p.distance_squared_to(Vector2(t.x,t.z)) < (t.y+.04+rad)*(t.y+.04+rad): return false
	return true

static func _spread_ok(spatial:Dictionary,p:Vector2,spacing:float) -> bool:
	var cell := Vector2i(floori(p.x/2.),floori(p.y/2.))
	for x in range(cell.x-1,cell.x+2):
		for z in range(cell.y-1,cell.y+2):
			for q:Vector3 in spatial.get(Vector2i(x,z),[]):
				if p.distance_squared_to(Vector2(q.x,q.z)) < pow(spacing+q.y,2.): return false
	if not spatial.has(cell): spatial[cell]=[]
	spatial[cell].append(Vector3(p.x,spacing,p.y))
	return true

static func _ground_normal(world,p:Vector2)->Vector3:
	var e:=.30
	var hx:=float(world.drawn_height(p.x+e,p.y))-float(world.drawn_height(p.x-e,p.y))
	var hz:=float(world.drawn_height(p.x,p.y+e))-float(world.drawn_height(p.x,p.y-e))
	return Vector3(-hx/(2.0*e),1.,-hz/(2.0*e)).normalized()
static func _leaf_pose(world,p:Vector2,k:float,yaw:float)->Transform3D:
	# Fit one small plane to the four footprint corners' drawn_height, keep its
	# normal within 12 deg of the ground normal, then lift its four corners to
	# 0.8-6 mm above the ground; rough spots are skipped.
	var ax:=.95*k; var az:=1.05*k
	var ex:=Vector2(cos(yaw),-sin(yaw)); var ez:=Vector2(sin(yaw),cos(yaw))
	var h00:=float(world.drawn_height(p.x-ax*ex.x-az*ez.x,p.y-ax*ex.y-az*ez.y))
	var h10:=float(world.drawn_height(p.x+ax*ex.x-az*ez.x,p.y+ax*ex.y-az*ez.y))
	var h01:=float(world.drawn_height(p.x-ax*ex.x+az*ez.x,p.y-ax*ex.y+az*ez.y))
	var h11:=float(world.drawn_height(p.x+ax*ex.x+az*ez.x,p.y+ax*ex.y+az*ez.y))
	var gx:=((h10+h11)-(h00+h01))/(4.0*ax)
	var gz:=((h01+h11)-(h00+h10))/(4.0*az)
	var n:=Vector3(-(gx*ex.x+gz*ez.x),1.,-(gx*ex.y+gz*ez.y)).normalized()
	if n.angle_to(_ground_normal(world,p))>deg_to_rad(11.5): return Transform3D(Basis(),Vector3(INF,0.,INF))
	var b:=Basis(Quaternion(Vector3.UP,n)*Quaternion(Vector3.UP,yaw)).scaled_local(Vector3(k,k,k))
	var lo:=INF;var hi:=-INF
	for form in [[-.90,.93,-.80,.77],[-.87,.85,-1.04,.91],[-.71,.91,-.89,.71],[-.83,.90,-.87,1.0]]:
		for cx in [form[0],form[1]]:
			for cz in [form[2],form[3]]:
				var wp:=b*Vector3(cx,0.,cz)
				var c:=wp.y-float(world.drawn_height(p.x+wp.x,p.y+wp.z))
				lo=minf(lo,c);hi=maxf(hi,c)
	if hi-lo>.0045: return Transform3D(Basis(),Vector3(INF,0.,INF))
	var shift:=.0008-lo
	var lift:=shift-float(world.drawn_height(p.x,p.y))
	if lift<0.0 or lift>.0055: return Transform3D(Basis(),Vector3(INF,0.,INF))
	return Transform3D(b,Vector3(p.x,shift,p.y))
static func _pose(p:Vector2,h:float,k:float,yaw:float,ys:=1.) -> Transform3D:
	return Transform3D(Basis(Vector3.UP,yaw).scaled_local(Vector3(k,k*ys,k)),Vector3(p.x,h,p.y))

static func plan(world) -> Dictionary:
	var d := {"feet":[],"stones":[],"lily":[],"duckweed":[],"cattail":[],"sedge":[],"grass":[]}
	var rng := RandomNumberGenerator.new()
	rng.seed=SEED
	for t:Vector3 in world._trunks:
		if maxf(absf(t.x),absf(t.z))>62.8 or float(world.height(t.x,t.z)) < -.94: continue
		d.feet.append([Vector2(t.x,t.z),t.y*.83,clampf(t.y*.6,.3,.72),.33,.81])
	for x:float in [7.4,14.6]:
		for z:float in [40.2,45.8]: d.feet.append([Vector2(x,z),.20,.52,.62,.95])
	for x:float in [-1.1,1.1]:
		for iz in 16:
			var z := 34.0-2.4*iz
			if float(world.drawn_height(x,z))>-.95: d.feet.append([Vector2(x,z),.12,.30,.16,.61])
	# Dark river pebble and mineral fans; mud between them remains dominant.
	# Down-drain of the shop, near foot of pier and around the outer shore.
	for site in 30:
		var a := rng.randf()*TAU
		var p := _point(world,a,rng.randf_range(-1.3,2.8))
		if site<7: p = _point(world,(PI*.5)+(float(site)-3.)*.062,rng.randf_range(-.8,3.4))
		var drift := Vector2.from_angle(a+PI*.5)
		for j in rng.randi_range(6,15):
			var at := p+drift*rng.randfn(0.,.97)+drift.orthogonal()*rng.randfn(0.,.39)
			if _hard(at,.16) or not _clear_trunks(world,at,.12): continue
			var y:=float(world.drawn_height(at.x,at.y))
			if y<-.74 or y>.57: continue
			var length_ := rng.randf_range(.027,.132)
			d.stones.append([at.x,at.y,length_,PEBBLE[rng.randi()%PEBBLE.size()],rng.randf_range(.53,.78)])
	# Cattail colonises shallow silt; sedge stands just above and below
	# high water. Inland grass occupies sunlit edges, not the cast/walkway.
	var dry_cells := {}
	for site in 49:
		var a := (float(site)+rng.randf_range(-.29,.29))/49.0*TAU
		var type := str(["cattail","sedge","grass"][site%3])
		var coast := rng.randf_range(-1.55,.85) if type=="cattail" else (rng.randf_range(-.20,2.2) if type=="sedge" else rng.randf_range(2.2,5.5))
		var at := _point(world,a,coast)
		var direction := Vector2.from_angle(a+PI*.5+rng.randf_range(-.40,.40))
		for j in rng.randi_range(9,18):
			var p := at+direction*rng.randfn(0.,1.85)+direction.orthogonal()*rng.randfn(0.,.63)
			var scale := rng.randf_range(.71,1.24)
			var y:=float(world.drawn_height(p.x,p.y))
			if type=="cattail":
				var eb:=EAST_BLOCK-EAST_EYE
				var et:=clampf((p-EAST_EYE).dot(eb)/eb.length_squared(),0.,1.)
				if p.distance_to(EAST_EYE+eb*et)<3.4: continue
			if _hard(p,scale*.57) or not _clear_trunks(world,p,scale*.41): continue
			if type=="cattail" and (y<-.61 or y>.28): continue
			if type=="sedge" and (y<-.23 or y>.69): continue
			if type=="grass" and (y<.075 or y>1.18): continue
			if not _spread_ok(dry_cells,p,.24*scale): continue
			d[type].append(_pose(p,y-.011,scale,rng.randf()*TAU,rng.randf_range(.87,1.15)))
	# Eddies along the lee of the grove roll into irregular, multi-lobed
	# islands. Deeper water can carry duckweed but not rooted young lilies.
	var wet_cells := {}
	var spots := Array(LEE).duplicate()
	for site in 29:
		var a := (site+rng.randf_range(-.31,.31))/29.*TAU
		spots.append(_point(world,a,-rng.randf_range(2.0,10.4)))
	for i in spots.size():
		var at:Vector2=spots[i]
		var tangent := Vector2.from_angle(rng.randf()*TAU)
		var step := rng.randf_range(1.05,1.58)
		for j in rng.randi_range(10,18):
			var u := rng.randfn(0.,1.29)
			var p := at+tangent*u*step+tangent.orthogonal()*(rng.randfn(0.,.81)+.21*sin(u))
			var wet := -float(world.drawn_height(p.x,p.y))
			if wet<.23 or wet>3.05: continue
			var type := "lily" if (i<2 or i%4==0 or (i%4!=1 and rng.randf()<.36)) and wet<2.62 else "duckweed"
			var scale := rng.randf_range(.68,1.35) if type=="lily" else rng.randf_range(.26,.58)
			var radius := scale*.69
			if _channel(p,radius) or not _clear_trunks(world,p,radius): continue
			if not _spread_ok(wet_cells,p,scale*(.40 if type=="lily" else .20)):continue
			d[type].append(_pose(p,.006+rng.randf_range(.0,.0018),scale,rng.randf()*TAU))
	# A second, denser pass wraps the shallows that the cast lanes leave free:
	# mats along the water's edge and rings around the standing trees. It has
	# its own RNG so the original colonies above keep their exact places.
	var cover_rng := RandomNumberGenerator.new()
	cover_rng.seed = SEED + 911
	var lily_target := 368
	var duck_target := 600
	# The shallow embayment the bank view looks across: dense lily and duckweed
	# drifts, still stopping at the cast lane, trunks and the bank's wet foot.
	var focus:Array=[[Vector2(6.6,18.5),4.4],[Vector2(9.05,14.1),4.2],[Vector2(8.4,16.2),4.6],[Vector2(8.0,21.0),4.0],[Vector2(10.8,12.2),4.0]]
	var focus_l := mini(lily_target,d.lily.size()+64)
	var focus_d := mini(duck_target,d.duckweed.size()+64)
	for site:Array in focus:
		var at:Vector2=site[0]
		for j in 60:
			if d.lily.size()>=focus_l and d.duckweed.size()>=focus_d: break
			var p:=at+Vector2.from_angle(cover_rng.randf()*TAU)*sqrt(cover_rng.randf())*float(site[1])
			var wet := -float(world.drawn_height(p.x,p.y))
			if wet<.23 or wet>2.75: continue
			var type := "lily" if cover_rng.randf()<.48 and wet<2.62 else "duckweed"
			if d[type].size()>=(focus_l if type=="lily" else focus_d): type = "duckweed" if type=="lily" else "lily"
			if d[type].size()>=(focus_l if type=="lily" else focus_d): continue
			var scale := cover_rng.randf_range(.68,1.35) if type=="lily" else cover_rng.randf_range(.24,.56)
			var radius := scale*.69
			if _channel(p,radius) or not _clear_trunks(world,p,radius): continue
			if not _spread_ok(wet_cells,p,scale*(.30 if type=="lily" else .19)):continue
			d[type].append(_pose(p,.006+cover_rng.randf_range(.0,.0018),scale,cover_rng.randf()*TAU))
	var ring_l := mini(lily_target,d.lily.size()+72)
	var ring_d := mini(duck_target,d.duckweed.size()+72)
	var rings := Array(world._trunks).duplicate()
	for t:Vector3 in rings:
		if d.lily.size()>=ring_l and d.duckweed.size()>=ring_d: break
		var bed := float(world.drawn_height(t.x,t.z))
		if bed > -.22 or bed < -2.85: continue
		var origin := Vector2(t.x,t.z)
		for j in cover_rng.randi_range(3,6):
			if d.lily.size()>=ring_l and d.duckweed.size()>=ring_d: break
			var ang := cover_rng.randf()*TAU
			var p := origin+Vector2.from_angle(ang)*(t.y+cover_rng.randf_range(.74,2.15))
			var wet := -float(world.drawn_height(p.x,p.y))
			if wet<.23 or wet>3.05: continue
			var type := "lily" if cover_rng.randf()<.60 and wet<2.62 else "duckweed"
			if d[type].size()>= (ring_l if type=="lily" else ring_d): type = "duckweed" if type=="lily" else "lily"
			if d[type].size()>= (ring_l if type=="lily" else ring_d): continue
			var scale := cover_rng.randf_range(.68,1.35) if type=="lily" else cover_rng.randf_range(.24,.56)
			var radius := scale*.69
			if _channel(p,radius) or not _clear_trunks(world,p,radius): continue
			if not _spread_ok(wet_cells,p,scale*(.32 if type=="lily" else .20)):continue
			d[type].append(_pose(p,.006+cover_rng.randf_range(.0,.0018),scale,cover_rng.randf()*TAU))
	for site in 150:
		if d.lily.size()>=lily_target and d.duckweed.size()>=duck_target: break
		var a := (float(site)+cover_rng.randf_range(-.4,.4))/150.0*TAU
		var at := _point(world,a,-cover_rng.randf_range(.55,3.8))
		var tangent := Vector2.from_angle(a+PI*.5+cover_rng.randf_range(-.3,.3))
		for j in cover_rng.randi_range(10,16):
			if d.lily.size()>=lily_target and d.duckweed.size()>=duck_target: break
			var p := at+tangent*cover_rng.randfn(0.,2.1)+tangent.orthogonal()*cover_rng.randfn(0.,.72)
			var wet := -float(world.drawn_height(p.x,p.y))
			if wet<.23 or wet>3.05: continue
			var type := "lily" if cover_rng.randf()<.56 and wet<2.62 else "duckweed"
			var cap_now := lily_target if type=="lily" else duck_target
			if d[type].size()>=cap_now: type = "duckweed" if type=="lily" else "lily"
			if d[type].size()>=(lily_target if type=="lily" else duck_target): continue
			var scale := cover_rng.randf_range(.68,1.35) if type=="lily" else cover_rng.randf_range(.24,.56)
			var radius := scale*.69
			if _channel(p,radius) or not _clear_trunks(world,p,radius): continue
			if not _spread_ok(wet_cells,p,scale*(.32 if type=="lily" else .20)):continue
			d[type].append(_pose(p,.006+cover_rng.randf_range(.0,.0018),scale,cover_rng.randf()*TAU))
	return d

static func apply(world,land:MeshInstance3D) -> Node3D:
	var outer_feet:Dictionary=world.get_meta(&"_cypress_outer_feet",{})
	if world.has_meta(&"_cypress_outer_feet"): world.remove_meta(&"_cypress_outer_feet")
	if not world.scanned or str(world.place_id)!="cypress_bayou" or land==null or not land.material_override is ShaderMaterial: return null
	if not Patch.ready_for(MAIN,ALT): return null
	var calm := [[Rect2(-2.,-2.,4.,41.),.09],[Rect2(-5.3,-4.,10.6,12.),.08],[Rect2(6.,36.,10.,11.5),.17]]
	var skin = Patch.lay(world,land,1.0,100.0,MAIN,ALT,Vector2(.052,.038),calm)
	var soil:ShaderMaterial=land.material_override
	soil.set_shader_parameter("sheen",.18)
	soil.set_shader_parameter("steep",.27)
	soil.set_shader_parameter("wet_level",.13)
	soil.set_shader_parameter("wet_breakup",.46)
	soil.set_shader_parameter("wet_edge",.18)
	soil.set_shader_parameter("wet_gloss",.65)
	soil.set_shader_parameter("wet_shine",.0)
	soil.set_shader_parameter("foot_gain",.854)
	soil.set_shader_parameter("alt_saturation",.55)
	soil.set_shader_parameter("main_saturation",.74)
	soil.set_shader_parameter("night_soil",1.0)
	soil.set_shader_parameter("strewn",1.0)
	soil.set_shader_parameter("blackest",Vector3(.028,.0215,.0145))
	var holder := Node3D.new()
	holder.name="CypressShoreDressing"
	world.add_child(holder)
	var gate := Gate.new()
	gate.name="NearBankBudget"
	holder.add_child(gate)
	gate.setup(world,skin)
	var d:Dictionary=world.keep("cypress_shore_plan",plan.bind(world)).duplicate(true) if world._construction_rng != null else plan(world)
	for f:Array in d.feet: skin.foot(f[0],Vector2.ZERO,0.,f[1],f[2],f[3],f[4])
	# Contact shade and banked soil at the foot of the bait shop stairs.
	skin.foot(Vector2(11.0,39.28),Vector2(.92,.34),0.0,0.0,.55,.82,.98)
	# Positional contact shade (0.4-1.2 m, ground_shader ground_feet): bait shop
	# posts and floor, boathouse posts/floor, and every pier pile where it
	# meets the mud or water.
	for at in [Vector2(7.4,40.2),Vector2(14.6,40.2),Vector2(7.4,45.8),Vector2(14.6,45.8)]:
		skin.foot(at,Vector2(.11,.11),0.,0.,1.0,.25,1.0)
	skin.foot(Vector2(11.,43.),Vector2(3.8,3.0),0.,0.,1.1,0.0,1.0)
	for x in [-4.3,4.3]:
		for z in [1.2,3.6,6.0]: skin.foot(Vector2(x,z),Vector2(.10,.10),0.,0.,1.0,.20,1.0)
	skin.foot(Vector2(0.,3.6),Vector2(4.4,3.2),0.,0.,1.1,0.0,1.0)
	var pz:=34.0
	while pz>-1.0:
		for px in [-1.1,1.1]: skin.foot(Vector2(px,pz),Vector2(.10,.10),0.,0.,.9,.14,1.0)
		pz-=2.4
	skin.foot(Vector2(0.,17.5),Vector2(1.2,18.5),0.,0.,.8,0.0,.75)
	var r:=RandomNumberGenerator.new()
	r.seed=SEED+73
	if not d.stones.is_empty(): skin.stones(holder,skin.bed_stones(d.stones,r))
	var aqu:=ShaderMaterial.new()
	aqu.shader=preload("res://assets/photoreal/cypress/ground/CypressAquatics.gdshader")
	aqu.set_shader_parameter("fronds",load(HERE+"duckweed_detail.webp"))
	world.windy(aqu)
	var emergent:=ShaderMaterial.new()
	emergent.shader=preload("res://assets/photoreal/cypress/ground/CypressMarsh.gdshader")
	world.windy(emergent)
	var models:=forms()
	# Only aquatic form meshes are replaced. Keep the exact old plan,
	# tiling/LOD placement, mirror layers, physics and emergent vegetation.
	# The duckweed here uses _duck_cards(), never the old shell meshes.
	models["lily"]=_lily_geometry()
	models["duckweed"]=_duck_cards(world)
	var duck:=ShaderMaterial.new()
	duck.shader=preload("res://assets/photoreal/cypress/ground/CypressFloatingScatter.gdshader")
	world.windy(duck)
	var reed:=_cattails(world,models)
	for i in KINDS.size():
		var key:String=KINDS[i]
		if key=="cattail" and reed!=null:
			# They stand in colonies: each clump has another at its elbow.
			for j in d[key].size():
				var t:Transform3D=d[key][j]
				var aside:=Vector2.from_angle(j*2.39996)*(.26+.16*fposmod(j*.381966,1.0))
				var y:=float(world.drawn_height(t.origin.x+aside.x,t.origin.z+aside.y))
				var by_it:=Vector2(t.origin.x,t.origin.z)+aside
				if y<-.61 or y>.28 or _hard(by_it,.3) or not _clear_trunks(world,by_it,.25): continue
				d[key].append(Transform3D(t.basis.rotated(Vector3.UP,j*1.7).scaled(Vector3.ONE*(.78+.3*fposmod(j*.7549,1.0))),Vector3(t.origin.x+aside.x,y-.011,t.origin.z+aside.y)))
			_batch(holder,key,d[key],models[key],reed,RANGES[i],true)
			continue
		_batch(holder,key,d[key],models[key],(duck if key=="duckweed" else aqu) if i<2 else emergent,RANGES[i],key=="cattail" or key=="sedge" or key=="lily")
	# 기존 물가 타일의 중심과 부들 곁순까지 확정된 뒤 외곽만 별도로 묶는다.
	var outer := Outer.new()
	var fringe := Node3D.new()
	fringe.name = "OuterMarsh"
	holder.add_child(fringe)
	var starts := {"cattail": d.cattail.size(), "sedge": d.sedge.size(), "grass": d.grass.size()}
	outer.dress(world, d, outer_feet, true, _channel, _leaf_pose)
	for key: String in starts:
		var material := reed if key == "cattail" and reed != null else emergent
		_batch(fringe, key, d[key].slice(starts[key]), models[key], material, RANGES[KINDS.find(key)], key != "grass")
	understory(world,skin,outer_feet,outer)
	# Mud splashed up the stilt posts and the lower stairs, fading within reach.
	var shop_node=world.get_node_or_null('Caddo_bait_shop')
	if shop_node!=null: skin.stain(shop_node)
	return skin

## The wood's floor back from the water: ferns, saplings and shrubs standing in
## leaf litter and dead branches, thickest under the oaks' edge. Its own seed.
static func understory(world,skin=null,outer_feet:Dictionary={},outer:=Outer.new()) -> void:
	var cover := load("res://maps/photoreal/ScanCover.gd")
	if not cover.ready(): return
	# Outer.dress appends to these lists. Never mutate the recorded part.
	var by: Dictionary = world.keep('cypress_forest_floor', _forest_floor.bind(world)).duplicate(true) if world._construction_rng != null else _forest_floor(world)
	var litter_poses: Array = by.litter
	outer.dress(world, by, outer_feet, false, _channel, _leaf_pose)
	outer.draw_wood(world)
	if not litter_poses.is_empty() and skin!=null:
		cover.spread(world,"litter",litter_poses,9.0,30.0,true)
		# Its own copy: the scan's material outlives the place, and the reservoir's
		# leaves would lie flat and shadeless too after a visit here.
		var shared:ShaderMaterial=cover.skin(world,"litter")
		if shared!=null:
			var lm:ShaderMaterial=shared.duplicate()
			var col:Variant=lm.get_shader_parameter("colour")
			var rel:Variant=lm.get_shader_parameter("relief")
			lm.shader=load("res://maps/photoreal/CypressLitter.gdshader")
			if col!=null: lm.set_shader_parameter("colour",col)
			if rel!=null: lm.set_shader_parameter("relief",rel)
			skin.dress(lm)
			# No LeafShade pass: it throws the shade of leaves standing as the scan
			# has them, inches up, and of the third this shader leaves out. These
			# lie flat, and black leaf shapes lay about with nothing over them.
			lm.next_pass=null
			for node in world.get_children():
				if node is MultiMeshInstance3D and str(node.name).begins_with("ScanCover_litter_"): node.material_override=lm
	load("res://maps/photoreal/CypressDebris.gd").lay(world,skin)
	var before:int = world.get_child_count()
	cover.spread(world,"fern",by.fern,14.,100.)
	# Willows by the water and up the damp of the slope; the scanned sapling
	# only here and there among them.
	var willows := []
	var saplings := []
	for i in by.shrub.size():
		var dry := smoothstep(1.2,4.5,by.shrub[i].origin.y)
		var lot := fposmod(i*.618034,1.0)
		if lot<.30+.35*dry: saplings.append(by.shrub[i])
		elif lot<.86: willows.append(by.shrub[i]*Transform3D(Basis.from_scale(Vector3(.86,.70,.86)),Vector3.ZERO))
	cover.spread(world,"shrub",saplings,15.,120.,true)
	cover.spread(world,"willow",willows,11.,120.,true)
	cover.spread(world,"herb",by.herb,12.,84.)
	cover.spread(world,"grass",by.grass,11.,70.)
	cover.spread(world,"branch",by.branch,14.,50.)
	cover.spread(world,"roots",by.roots,13.,62.)
	# Root clusters and dead branches keep their scanned colour/normal maps,
	# only tinted toward weathered grey-brown.
	var dead_mats := {}
	for i in range(before,world.get_child_count()):
		var node := world.get_child(i) as GeometryInstance3D
		if node==null: continue
		var id := str(node.name).get_slice("_",1)
		if id!="roots" and id!="branch": continue
		if not dead_mats.has(id):
			var sm := cover.skin(world,id) as StandardMaterial3D
			if sm==null: continue
			var dm:=sm.duplicate() as StandardMaterial3D
			dm.albedo_color=Color(.80,.74,.66)
			dm.roughness=.94
			dead_mats[id]=dm
		if dead_mats.has(id): node.material_override=dead_mats[id]
	# The same scans in midsummer: the reservoir wears them turning in October.
	var summer := {}
	for i in range(before,world.get_child_count()):
		var node := world.get_child(i) as GeometryInstance3D
		var id := str(node.name).get_slice("_",1)
		if not id in ["fern","shrub","willow","herb","grass"]: continue
		if not summer.has(id):
			var m:ShaderMaterial = cover.skin(world,id).duplicate()
			m.set_shader_parameter("season",0.)
			m.set_shader_parameter("tint_a",Color("dcecc0"))
			m.set_shader_parameter("tint_b",Color("a8c890"))
			m.set_shader_parameter("gain",.62 if id in ["shrub","willow"] else .74)
			if id=="willow":
				# Leaf by leaf from deep green to a worn yellow, on dark stems.
				m.set_shader_parameter("tint_b",Color("d2c878"))
				m.set_shader_parameter("season",.14)
				m.set_shader_parameter("stem",.42)
			summer[id]=world.windy(m)
		node.material_override=summer[id]

## Placements only: all streams here are local to the floor. Keep materials,
## near-bank state, mutable outer-bed lists and nodes out of the baked file.
static func _forest_floor(world) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 211
	var by := {"fern":[],"shrub":[],"herb":[],"grass":[],"branch":[],"roots":[]}
	for site in 1500:
		var a := rng.randf()*TAU
		var back := 1.8 + 52.0*pow(rng.randf(),1.15)
		var mid := _point(world,a,back)
		var pick := rng.randf()
		var kind := "fern" if pick<.40 else ("shrub" if pick<.66 else ("herb" if pick<.80 else ("grass" if pick<.94 else "branch")))
		var many:int = {"fern":7,"shrub":3,"herb":5,"grass":6,"branch":1}[kind]
		for j in rng.randi_range(maxi(1,many-3),many):
			var p := mid + Vector2(rng.randfn(0.,1.25),rng.randfn(0.,1.25))
			if kind=="branch" and p.distance_to(BAIT_FOOT)<2.4: continue
			var size:float = rng.randf_range(.75,1.35)*{"fern":1.25,"shrub":1.05,"herb":1.2,"grass":1.1,"branch":1.0}[kind]
			var yaw := rng.randf()*TAU
			if maxf(absf(p.x),absf(p.y))>98.0 or _bank(world,p)<1.4 or _hard(p,.7) or not _clear_trunks(world,p,.25): continue
			var fy:=float(world.drawn_height(p.x,p.y))
			# Ferns on the wet mud lip lay out across bare mud like floating
			# leaves; keep them on dry bank shelves only.
			if kind=="fern" and fy<.45: continue
			by[kind].append(_pose(p,fy-.02,size,yaw,rng.randf_range(.85,1.15)))
	# Low hillside cover outside the walk/cast clearing: ferns, low shrubs,
	# grass and herbs on the raised back banks, where the far shore was bare
	# mud between trunks. Mostly seen at distance, so the light mesh carries it.
	var hill := RandomNumberGenerator.new()
	hill.seed = SEED + 433
	var hill_n := {"fern":0,"shrub":0,"grass":0,"herb":0}
	var hill_cells := {}
	for site in 3600:
		if hill_n.fern>=245 and hill_n.shrub>=120 and hill_n.grass>=330 and hill_n.herb>=130: break
		var p := _point(world,hill.randf()*TAU,hill.randf_range(.7,28.0))
		if maxf(absf(p.x),absf(p.y))>98.0 or Vector2(p.x,p.y-24.0).length()<37.0 or _hard(p,.55) or not _clear_trunks(world,p,.22): continue
		var y := float(world.drawn_height(p.x,p.y))
		if y<.18 or y>5.6 or _bank(world,p)<.5: continue
		var pick := hill.randf()
		var kind := "fern" if pick<.36 else ("shrub" if pick<.55 else ("grass" if pick<.86 else "herb"))
		var cap:Dictionary = {"fern":245,"shrub":120,"grass":330,"herb":130}
		if hill_n[kind]>=int(cap[kind]): continue
		if not _spread_ok(hill_cells,p,.42): continue
		hill_n[kind]+=1
		var size := hill.randf_range(.52,.95) if kind=="grass" else (hill.randf_range(.62,1.0) if kind=="fern" else (hill.randf_range(.30,.55) if kind=="shrub" else hill.randf_range(.6,.95)))
		by[kind].append(_pose(p,y-.02,size,hill.randf()*TAU,hill.randf_range(.85,1.15)))
	# Buttonbush and swamp privet crowd the water's edge in clumps, waist high
	# here and over a man's head there, with gaps between: from across the lake
	# the bare foot of the bank was a ruled line behind a row of posts.
	for site in 420:
		var a := rng.randf()*TAU
		var stand := rng.randf()
		if fposmod(sin(floorf(a*17.0)*91.7)*437.5,1.0)<.34: continue
		for j in rng.randi_range(2,6):
			var p := _point(world,a+rng.randfn(0.,.022),.35+4.2*pow(rng.randf(),1.6))
			if maxf(absf(p.x),absf(p.y))>98.0 or _bank(world,p)<.25 or _hard(p,1.6) or not _clear_trunks(world,p,.1): continue
			if Vector2(p.x,p.y-24.0).length()<34.0: continue # Not where anyone walks or casts.
			var pose := _pose(p,float(world.drawn_height(p.x,p.y))-.05,lerpf(1.2,2.9,stand*rng.randf_range(.6,1.)),rng.randf()*TAU,rng.randf_range(.9,1.25))
			by["shrub" if rng.randf()<.8 else "fern"].append(pose)
	# The bait shop yard: short grass, herbs, ferns, young shrubs and exposed
	# roots fill the mud right up to the stilts and stairs, leaving the stair
	# approach open. Own seed; feet and stain dressing stay on the ground map.
	var yard := RandomNumberGenerator.new()
	yard.seed = SEED + 307
	var yard_cells := {}
	var yard_cap := {"grass":390,"herb":130,"fern":105,"shrub":150,"roots":0,"branch":34}
	var yard_n := {}
	for site in 9500:
		if yard_n.get("grass",0)>=yard_cap.grass and yard_n.get("herb",0)>=yard_cap.herb and yard_n.get("fern",0)>=yard_cap.fern and yard_n.get("shrub",0)>=yard_cap.shrub and yard_n.get("roots",0)>=yard_cap.roots and yard_n.get("branch",0)>=yard_cap.branch: break
		var p := Vector2(yard.randf_range(1.2,24.5),yard.randf_range(33.6,56.0))
		if p.x>7.2 and p.x<14.8 and p.y>39.1 and p.y<46.2: continue
		if p.x>9.55 and p.x<12.45 and p.y>38.4 and p.y<39.5: continue
		if p.x>9.45 and p.x<12.55 and p.y>33.0 and p.y<38.5: continue
		if _bank(world,p)<.8: continue
		var y:=float(world.drawn_height(p.x,p.y))
		if y<.02 or y>5.6 or not _clear_trunks(world,p,.26): continue
		var pick := yard.randf()
		var kind := "grass" if pick<.48 else ("herb" if pick<.68 else ("fern" if pick<.79 else ("shrub" if pick<.92 else "branch")))
		if kind=="branch" and p.distance_to(BAIT_FOOT)<2.2: continue
		if yard_n.get(kind,0)>=int(yard_cap[kind]): continue
		var size := yard.randf_range(.50,1.30) if kind=="grass" else (yard.randf_range(.8,1.45) if kind=="herb" else (yard.randf_range(.7,1.25) if kind=="fern" else (yard.randf_range(.45,.85) if kind=="shrub" else (yard.randf_range(.22,.40) if kind=="roots" else yard.randf_range(.55,1.0)))))
		var spacing:float = {"grass":.34,"herb":.28,"fern":.55,"shrub":.62,"roots":1.15,"branch":.8}[kind]
		if not _spread_ok(yard_cells,p,spacing): continue
		yard_n[kind] = int(yard_n.get(kind,0))+1
		var lift := -.11 if kind=="roots" else (-.055 if kind=="branch" else -.02)
		var pose := _pose(p,y+lift,size,yard.randf()*TAU,yard.randf_range(.85,1.15))
		by[kind].append(pose)
	# Shore band: low shrubs, wet sedge/grass, fallen twigs and roots along
	# the muddy foot of the bank; skips piers, lanes and the shop clearing.
	var shore := RandomNumberGenerator.new()
	shore.seed = SEED + 509
	var shore_cells := {}
	var shore_cap := {"grass":160,"fern":70,"shrub":42,"branch":70,"roots":0}
	var shore_n := {}
	for site in 2200:
		if shore_n.get("grass",0)>=shore_cap.grass and shore_n.get("fern",0)>=shore_cap.fern and shore_n.get("shrub",0)>=shore_cap.shrub and shore_n.get("branch",0)>=shore_cap.branch and shore_n.get("roots",0)>=0: break
		var a := shore.randf()*TAU
		var at := _point(world,a,shore.randf_range(-.32,.55))
		var p := at+Vector2.from_angle(shore.randf()*TAU)*shore.randf_range(0.,.85)
		if maxf(absf(p.x),absf(p.y))>98.0 or _hard(p,.45) or not _clear_trunks(world,p,.18): continue
		var y := float(world.drawn_height(p.x,p.y))
		if y<-.26 or y>.50: continue
		var pick := shore.randf()
		var kind := "branch" if pick<.24 else ("shrub" if pick<.44 else ("fern" if pick<.66 else "grass"))
		if kind=="fern" and (_bank(world,p)<.34 or y<.10): continue
		if kind=="branch" and y<.06: continue # level over a falling bed it would hang in the water
		if shore_n.get(kind,0)>=int(shore_cap[kind]): continue
		var size := shore.randf_range(.42,.95) if kind=="grass" else (shore.randf_range(.55,.95) if kind=="fern" else (shore.randf_range(.42,.80) if kind=="shrub" else (shore.randf_range(.45,.85) if kind=="branch" else shore.randf_range(.20,.34))))
		var spacing:float = {"grass":.30,"fern":.48,"shrub":.75,"branch":.55,"roots":.85}[kind]
		if not _spread_ok(shore_cells,p,spacing): continue
		shore_n[kind] = int(shore_n.get(kind,0))+1
		var lift := -.02 if y>0.02 else -.05
		by[kind].append(_pose(p,y+lift,size,shore.randf()*TAU,shore.randf_range(.82,1.15)))
	# Fallen leaves, laid by what gathers them and never by where one looks from:
	# at the foot of every stem that stands on land, in a broken line of drift a
	# little above the water, and thin and patchy over the slopes between.
	var litter_poses:Array = []
	var lit_rng := RandomNumberGenerator.new()
	lit_rng.seed = SEED + 907
	var lay := func(p:Vector2,small:float,big:float)->bool:
		if maxf(absf(p.x),absf(p.y))>74.0 or _hard(p,.2) or not _clear_trunks(world,p,.04): return false
		if p.x>6.95 and p.x<15.0 and p.y>39.0 and p.y<46.5: return false # under the shop
		var y := float(world.drawn_height(p.x,p.y))
		if y<.02 or y>14.0: return false
		var lp:=_leaf_pose(world,p,lit_rng.randf_range(small,big),lit_rng.randf()*TAU)
		if not is_finite(lp.origin.x): return false
		litter_poses.append(lp)
		return true
	for t:Vector3 in world._trunks:
		var foot := Vector2(t.x,t.z)
		if foot.length()>72.0 or float(world.drawn_height(t.x,t.z))<.05: continue
		for k in 11:
			lay.call(foot+Vector2.from_angle(lit_rng.randf()*TAU)*(t.y*.8+1.5*pow(lit_rng.randf(),1.5)),.44,.90)
	var laid := 0
	for site in 6000:
		if laid>=700: break
		var p:Vector2 = _point(world,lit_rng.randf()*TAU,.25+3.4*pow(lit_rng.randf(),1.6))
		if lit_rng.randf()>smoothstep(.34,.60,_lfbm(p*.37+Vector2(5.3,9.1))): continue
		if lay.call(p,.50,1.0): laid+=1
	laid=0
	# Small mats up the slopes: a wide one would bridge the hollows there.
	for site in 26000:
		if laid>=2600: break
		var p:Vector2 = _point(world,lit_rng.randf()*TAU,3.0+38.0*lit_rng.randf())
		if lit_rng.randf()>smoothstep(.34,.60,_lfbm(p*.19+Vector2(3.1,7.4))): continue
		if lay.call(p,.22,.40): laid+=1
	# Brush, twigs and half-buried roots on the banks and slopes, thick in some
	# places and open in others by the land's own noise, never by a viewpoint.
	var brush := RandomNumberGenerator.new()
	brush.seed = SEED + 1777
	var brush_cells := {}
	var brush_n := {"shrub":0,"branch":0,"roots":0}
	const BRUSH_CAP := {"shrub":640,"branch":620,"roots":80}
	for site in 26000:
		var p := _point(world,brush.randf()*TAU,.25+36.0*pow(brush.randf(),1.5))
		var pick := brush.randf()
		if brush_n.shrub>=BRUSH_CAP.shrub and brush_n.branch>=BRUSH_CAP.branch and brush_n.roots>=BRUSH_CAP.roots: break
		var kind := "shrub" if pick<.62 else ("branch" if pick<.92 else "roots")
		if brush_n[kind]>=BRUSH_CAP[kind]: continue
		if maxf(absf(p.x),absf(p.y))>74.0 or _hard(p,.4) or not _clear_trunks(world,p,.22): continue
		if p.x>6.4 and p.x<15.6 and p.y>36.6 and p.y<47.0: continue # the shop, its steps and porch
		var y := float(world.drawn_height(p.x,p.y))
		if y<.05 or y>11.0: continue
		# Torn root mats belong to the bank the water cuts, not to dry leaves.
		if kind=="roots" and y>.7: kind="branch"
		if brush_n[kind]>=BRUSH_CAP[kind]: continue
		var thick := _lfbm(p*.16+Vector2(8.7,2.9))
		if brush.randf()>smoothstep(.36,.62,thick+(.10 if y<.9 else 0.)): continue
		if not _spread_ok(brush_cells,p,.62 if kind=="shrub" else .8): continue
		brush_n[kind]+=1
		if kind=="shrub":
			# Low by the water, waist high and more up the slope.
			var size := lerpf(.62,1.55,smoothstep(.2,1.8,y))*brush.randf_range(.8,1.35)
			# Not one kind of sapling everywhere: ferns in the damp noise, tall herbs
			# where it is open, and saplings from knee to well over head height.
			var sort := _lfbm(p*.31+Vector2(21.0,5.0))+brush.randf_range(-.12,.12)
			var turn := brush.randf()*TAU
			if sort<.44: by.fern.append(_pose(p,y-.03,brush.randf_range(.8,1.7),turn,brush.randf_range(.85,1.1)))
			elif sort>.60: by.herb.append(_pose(p,y-.03,brush.randf_range(.8,1.5),turn,brush.randf_range(.85,1.15)))
			else: by.shrub.append(_pose(p,y-.04,size*brush.randf_range(.65,1.45),turn,brush.randf_range(.84,1.12)))
		elif kind=="branch":
			by.branch.append(_pose(p,y-.07,brush.randf_range(.20,.60),brush.randf()*TAU,brush.randf_range(.8,1.1)))
		else:
			by.roots.append(_pose(p,y-.11,brush.randf_range(.16,.28),brush.randf()*TAU,brush.randf_range(.8,1.1)))
	# The dry wood behind the bank: ferns stand in beds metres across with open
	# leaf litter between them, young trees and herbs in looser ones, by two
	# noises of the land's own; the back slopes were bare brown between trunks.
	var beds := RandomNumberGenerator.new()
	beds.seed = SEED + 2609
	var bed_cells := {}
	var bed_n := {"fern":0,"shrub":0,"herb":0,"grass":0}
	const BED_CAP := {"fern":3400,"shrub":700,"herb":600,"grass":900}
	for site in 90000:
		var p := Vector2(beds.randf_range(-97.0,97.0),beds.randf_range(-97.0,97.0))
		var y := float(world.drawn_height(p.x,p.y))
		if y<.55 or y>17.0: continue
		var damp := _lfbm(p*.14+Vector2(31.7,12.9))
		var loose := _lfbm(p*.23+Vector2(4.4,47.1))
		var roll := beds.randf()
		# Closer together up the slopes, where nobody has worn a way through.
		var wild := .07*smoothstep(2.2,5.5,y)
		var kind := ""
		if roll<.62*smoothstep(.47,.60,damp+wild): kind="fern"
		elif roll>1.0-.42*smoothstep(.48,.63,loose+wild): kind=["shrub","herb","herb","grass","grass"][beds.randi()%5]
		if kind=="" or bed_n[kind]>=BED_CAP[kind]: continue
		if _hard(p,.6) or _bank(world,p)<1.2 or not _clear_trunks(world,p,.2): continue
		if not _spread_ok(bed_cells,p,.46): continue
		bed_n[kind]+=1
		# A bed is tallest in its middle.
		var heart := smoothstep(.47,.70,damp if kind=="fern" else loose)
		var size:float = {"fern":lerpf(.65,1.30,heart),"shrub":lerpf(.6,1.7,heart*beds.randf()),"herb":lerpf(.8,1.5,heart),"grass":lerpf(.6,1.1,heart)}[kind]*beds.randf_range(.8,1.2)
		by[kind].append(_pose(p,y-.03,size,beds.randf()*TAU,beds.randf_range(.85,1.15)))
	by["litter"] = litter_poses
	return by

## Duckweed grain cards: 3-5 real 4-8 mm round fronds per card, scattered over
## each patch with individual cards drifting out past its edge (about 30 cm at
## the poses' 0.3-0.55 scale). Built once; no per-frame mesh work.
## World-independent geometry, recorded as plain arrays (never Mesh resources).
static func _duck_arrays() -> Array:
	var out:Array=[]
	var UP:=Vector3.UP
	for k in 3:
		var lods:Array=[]
		for li in 3:
			var count:int=[760,300,95][li]
			var rng:=RandomNumberGenerator.new()
			rng.seed=SEED+7100+k*193+li*37
			var verts:=PackedVector3Array();var norms:=PackedVector3Array()
			var cols:=PackedColorArray();var uvs:=PackedVector2Array();var idx:=PackedInt32Array()
			for ci in count:
				var fringe:bool=ci%4==0
				var ang:=rng.randf()*TAU
				var rr:float
				if fringe:
					rr=.43+rng.randf_range(.05,.60)
				else:
					rr=sqrt(rng.randf())*.44*(.84+.16*sin(ang*3.+k*1.7))
				var ctr:=Vector2(cos(ang)*rr,sin(ang)*rr*.86)
				if not fringe and sin(ctr.x*13.+k*2.1)*sin(ctr.y*15.-k*1.3)<-.72: continue
				var ng:=rng.randi_range(3,5)
				for gi in ng:
					var gp:=ctr+Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(.002,.017)
					var rad:=rng.randf_range(.0065,.0125)
					var sides:=7
					var tone:=rng.randf()
					var cole:=Color(.105+.070*tone,.180+.085*tone,.045+.032*tone,.95)
					var base:=verts.size()
					var cy:=.0004*rng.randf()
					verts.append(Vector3(gp.x,cy,gp.y));norms.append(UP);cols.append(cole);uvs.append(Vector2(.5,.5))
					for sidx in sides:
						var a:=TAU*sidx/sides
						verts.append(Vector3(gp.x+cos(a)*rad,0.,gp.y+sin(a)*rad*.88))
						norms.append(UP);cols.append(cole*Color(.94,.98,.93,1.));uvs.append(Vector2(.5+.5*cos(a),.5+.5*sin(a)))
					for sidx in sides:
						idx.append(base);idx.append(base+1+sidx);idx.append(base+1+(sidx+1)%sides)
			var arrays:=[]
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX]=verts;arrays[Mesh.ARRAY_NORMAL]=norms
			arrays[Mesh.ARRAY_COLOR]=cols;arrays[Mesh.ARRAY_TEX_UV]=uvs;arrays[Mesh.ARRAY_INDEX]=idx
			lods.append(arrays)
		out.append(lods)
	return out


## The nine original meshes, with exactly the same vertex/index data and flags.
static func _duck_cards(world=null) -> Array:
	var arrays: Array = world.keep("cypress_duck_geometry", _duck_arrays) if world != null and world._construction_rng != null else _duck_arrays()
	var out: Array=[]
	for form: Array in arrays:
		var lods: Array=[]
		for surface: Array in form:
			var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,surface)
			lods.append(mesh)
		out.append(lods)
	return out

static func forms() -> Dictionary:
	var result:={}
	var book:PackedScene=load(HERE+"summer_aquatics.glb")
	if book==null: return result
	var root:=book.instantiate()
	for kind:String in KINDS:
		result[kind]=[]
		for k in 3:
			var seq:=[]
			for l in 3:
				var n:=root.find_child("%s_%d_l%d"%[kind,k,l],true,false) as MeshInstance3D
				if n!=null:seq.append(n.mesh)
			if seq.size()==3:result[kind].append(seq)
	root.free()
	return result

## Immutable geometry only: every world binds its own material_override in
## _batch. Like the common tree/cover assets, these never carry world state.
## The map builders are sequential; the arrays are private to this dresser.
static var _lily_meshes: Array=[]
static var _cattail_meshes: Array=[]

static func _lily_geometry() -> Array:
	if _lily_meshes.is_empty():
		_lily_meshes=preload("res://maps/photoreal/CypressFloatingPlants.gd").lilies()
	return _lily_meshes


## Cattails with leaves that have two sides and turn every way; swaps them into
## the models and returns what they wear.
static func _cattails(world,models:Dictionary)->ShaderMaterial:
	const AT := "res://assets/photoreal/cypress/shore_796/cattail/cattail"
	if not ResourceLoader.exists(AT+".glb"): return null
	if _cattail_meshes.is_empty():
		var root:Node=load(AT+".glb").instantiate()
		var out:=[]
		for k in 3:
			var seq:=[]
			for l in 3: seq.append((root.find_child("cattail_%d_l%d"%[k,l],true,false) as MeshInstance3D).mesh)
			out.append(seq)
		root.free()
		_cattail_meshes=out
	models["cattail"]=_cattail_meshes
	var m:=ShaderMaterial.new()
	m.shader=load("res://maps/photoreal/TreeScan.gdshader")
	m.set_shader_parameter("colour",load(AT+"_color.png"))
	m.set_shader_parameter("relief",load(AT+"_normal.png"))
	m.set_shader_parameter("tint_a",Color("ffffff"))
	m.set_shader_parameter("tint_b",Color("dfe2b4"))
	m.set_shader_parameter("gain",.8)
	m.set_shader_parameter("season",0.0)
	m.set_shader_parameter("piece_height",1.7)
	m.set_shader_parameter("stiffness",2.4)
	m.set_shader_parameter("bend",.25)
	m.set_shader_parameter("parting",1.7)
	world.windy(m)
	return m

static func _batch(holder:Node3D,id:String,poses:Array,shapes:Array,mat:ShaderMaterial,limits:Array,reflects:bool) -> void:
	if shapes.is_empty():return
	var cells:={}
	for i in poses.size():
		var t:Transform3D=poses[i]
		var tx:=floori(t.origin.x/10.)
		var tz:=floori(t.origin.z/10.)
		# One mesh type per small colony/tile. Rotation, size and composition
		# still differ per clump; interleaving three meshes per tile would
		# triple draw calls for no additional leaf silhouette.
		var variant:=posmod(tx*139+tz*37+floori(tx*.37+tz*.73),shapes.size())
		var k:=Vector3i(tx,variant,tz)
		if not cells.has(k):cells[k]=[]
		cells[k].append(t)
	for k:Vector3i in cells:
		var poses_:Array=cells[k]
		var centre:=Vector3.ZERO
		for p:Transform3D in poses_: centre+=p.origin
		centre/=float(poses_.size())
		for l in 3:
			var mm:=MultiMesh.new()
			mm.transform_format=MultiMesh.TRANSFORM_3D
			mm.mesh=shapes[k.y][l]
			mm.instance_count=poses_.size()
			for j in poses_.size():
				var p:Transform3D=poses_[j]
				p.origin-=centre
				mm.set_instance_transform(j,p)
			var node:=MultiMeshInstance3D.new()
			node.name="%s_%d_%d_%d_l%d"%[id,k.x,k.y,k.z,l]
			node.multimesh=mm
			node.position=centre
			node.layers=1 if reflects else 4
			node.material_override=mat
			# Individual mm-scale shadows are not material on a dark lake. Cast
			# the emergents at near/mid range; keep water free of tiny noise.
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if id in ["cattail","sedge"] and l<2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if l>0:
				node.visibility_range_begin=limits[l-1]
				node.visibility_range_begin_margin=.65
			node.visibility_range_end=limits[l]
			node.visibility_range_end_margin=.65
			node.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			holder.add_child(node)
