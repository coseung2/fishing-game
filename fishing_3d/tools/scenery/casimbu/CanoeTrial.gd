extends SceneTree
## Actual imported geometry, contact, float-envelope, link endpoints, and
## optional latest-map hook check. No visual RTX claim from the headless test.
const Kit := preload('res://maps/photoreal/CasimbuCanoe.gd')
var checks:=0
var failed:=0

class MockMap extends Node3D:
	func height(x:float,z:float)->float:
		return .108-.060*(x+16.36381)+.009*sin(z*.81)
	func drawn_height(x:float,z:float)->float:
		return height(x,z)

func ck(ok:bool,note:String)->void:
	checks+=1
	if not ok:
		failed+=1
		push_error(note)

func _initialize()->void:
	run.call_deferred()

func _new_boat(map:Node3D,at:Vector3,rot:Vector3)->Node3D:
	var boat:=Node3D.new()
	map.add_child(boat)
	boat.position=at
	boat.rotation=rot
	for i in 3:boat.add_child(MeshInstance3D.new())
	return boat

func _geometry(visual:Node3D)->void:
	var node:=visual.get_node('Casimbu_dugout') as MeshInstance3D
	var mesh:=node.mesh as ArrayMesh
	var box:=mesh.get_aabb()
	ck(mesh.shadow_mesh!=null and mesh.get_surface_count()==6,'actual baked LOD/shadow mesh and six physical surfaces')
	ck(node.layers==1,'canoe is on real mirror-visible layer 1')
	ck(absf(box.size.z-5.2)<.002 and absf(box.size.x-.902)<.004,'dugout 5.2m x .902m metric hull')
	var hull:=PackedVector3Array()
	var inner:=PackedVector3Array()
	var rim:=PackedVector3Array()
	var motor_top:float=-INF
	var tris:=0
	var volume:=0.
	for i in mesh.get_surface_count():
		var slot:=Kit._slot(mesh,i)
		var mat:=node.get_surface_override_material(i) as ShaderMaterial
		ck(mat!=null and mat.shader==Kit.FINISH,'local canoe wood/eye PBR '+slot)
		for p in ['grain','grain_normal','arm']:
			var tex:=mat.get_shader_parameter(p) as Texture2D
			ck(tex!=null and tex.get_width()==2048 and tex.get_height()==2048,'actual existing CC0 scan '+slot+'/'+p)
		var a:=mesh.surface_get_arrays(i)
		var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		var n:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
		var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
		var tang:PackedFloat32Array=a[Mesh.ARRAY_TANGENT]
		var idx:PackedInt32Array=a[Mesh.ARRAY_INDEX]
		ck(v.size()==n.size() and uv.size()==v.size() and tang.size()==4*v.size() and idx.size()%3==0,'actual vertex/normal/uv/tangent arrays '+slot)
		var bad:=0
		for j in v.size():
			var tv:=Vector3(tang[j*4],tang[j*4+1],tang[j*4+2])
			if not v[j].is_finite() or not uv[j].is_finite() or not n[j].is_finite() or n[j].length_squared()<.94 or not tv.is_finite() or tv.length_squared()<.92 or absf(tang[j*4+3])<.94:bad+=1
			if slot=='hull':hull.append(v[j])
			elif slot=='interior':inner.append(v[j])
			elif slot=='rim' and absf(v[j].z)<2.35:rim.append(v[j])

		for j in range(0,idx.size(),3):
			var u:=idx[j]
			var k:=idx[j+1]
			var l:=idx[j+2]
			var g:Vector3=(v[l]-v[u]).cross(v[k]-v[u])
			if g.length_squared()<1e-20 or g.dot(n[u]+n[k]+n[l])< -1.e-10:bad+=1
			if slot=='thwart':
				# Actual surface hit at the installed engine base, not a vertex
				# subset that changes when the supporting seat becomes wider.
				var hit=Geometry3D.ray_intersects_triangle(Vector3(0.,1.,2.30),Vector3.DOWN,v[u],v[k],v[l])
				if hit!=null:motor_top=maxf(motor_top,hit.y)
			volume+=v[u].dot(v[l].cross(v[k]))/6.
			tris+=1
		ck(bad==0,'finite tangent/uv and no inverted/degenerate faces '+slot+' bad='+str(bad))
	ck(tris==6296 and volume>.33 and volume<.39,'actual finest triangles, positive enclosed volume')
	var outer_bottom:float=INF
	var inner_bottom:float=INF
	for v in hull:
		if absf(v.z)<.21:outer_bottom=minf(outer_bottom,v.y)
	for v in inner:
		if absf(v.z)<.21:inner_bottom=minf(inner_bottom,v.y)
	ck(absf(outer_bottom+.135)<.002 and absf(inner_bottom+.078)<.002 and inner_bottom-outer_bottom>.05,'hollow cross-section separate inner/outer walls')
	ck(absf(.27-outer_bottom-.405)<.002,'nominal midsection depth .405 m')
	ck(motor_top>.27 and motor_top<.31,'real stern platform intersects existing engine bottom .27 m, top='+str(motor_top))
	# Lake swell=0, original amount .5 and gust .35. Independent samples
	# of its published heave/pitch/roll noise extrema (not a fluid simulator).
	var min_rim:float=INF
	var max_keel:float=-INF
	for p:float in [-.015,0.,.015]:
		for r:float in [-.03025,0.,.03025]:
			var rot:=Basis.from_euler(Vector3(p,.4,r))
			for h:float in [-.035,.035]:
				var low:float=INF
				for v in hull:low=minf(low,(rot*v).y+h)
				max_keel=maxf(max_keel,low)
				for v in rim:min_rim=minf(min_rim,(rot*v).y+h)
	ck(min_rim>.19 and max_keel<-.08,'sampled freeboard/draft remains above/below lake y0')
	print('DUGOUT actual tris=',tris,' volume=',volume,' centre outer=',outer_bottom,' inner=',inner_bottom,' motor top=',motor_top,' min freeboard=',min_rim,' max keel=',max_keel)

func _rope(line,boat:Node3D,visual:Node3D)->void:
	var start:=boat.transform*visual.transform*Kit.EYE
	# Dummy rendering server cannot reliably return written instance transforms.
	# Validate the exact CPU transforms submitted to the actual MultiMesh.
	var a:Transform3D=line.link_transforms[0]
	var b:Transform3D=line.link_transforms[13]
	ck(line.layers==1,'rope remains in mirror-visible layer 1')
	ck(line.multimesh.instance_count==14 and (a*Vector3(0,-.5,0)).distance_to(start)<.00001,'painter attaches to actual visual bow eye')
	ck((b*Vector3(0,.5,0)).distance_to(line.anchor)<.00001,'painter attaches to real anchor')
	var min_y:float=INF
	for i in 15:min_y=minf(min_y,line.point(float(i)/14.,start).y)
	ck(min_y>.035,'painter stays above water datum')

func _mock()->void:
	var map:=MockMap.new()
	root.add_child(map)
	var boat:=_new_boat(map,Vector3(13.2,0,9),Vector3(0,.4,0))
	var old:=boat.transform
	var visual:=Kit.replace(map,boat,false,'b8453a')
	ck(boat.transform==old and boat.get_child_count()==1,'preserve original root pose, only replace three render nodes')
	_geometry(visual)
	var line:=Kit.moor(map,boat,visual)
	_rope(line,boat,visual)
	var before:Vector3=line.last_eye
	boat.position.y=.035
	boat.rotation.x=.015
	line.sync(true)
	_rope(line,boat,visual)
	ck(before.distance_to(line.last_eye)>.01,'rope follows actual floating boat, no detached endpoint')
	var bank:=_new_boat(map,Vector3(-16.36381,map.height(-16.36381,0)+.12,0),Vector3(.03,-.35,.06))
	var book:=bank.transform
	var settled:=Kit.replace(map,bank,true,'2f7a5a')
	ck(bank.transform==book,'stationary original parent orientation and origin preserved')
	var report:=Kit.contact_report(map,bank,settled)
	ck(report.min_gap>-.010 and report.min_gap<.001 and report.near>6 and report.support_span>.40,'actual visual keel contact and no hover '+str(report))
	var bl:=Kit.anchor_bank(map,bank,settled)
	_rope(bl,bank,settled)
	ck(not bl.is_processing(),'stationary bank rope requires no process')
	ck(map.find_children('*','CollisionObject3D',true,false).is_empty(),'no new collision body')
	print('BANK MOCK contact=',report,' settled child=',settled.transform)
	map.free()

func _actual()->void:
	# Only loaded in the full exact latest worktree after root integrates the
	# scanned hook. Uses the real terrain and props, not the isolated mock.
	var catalog=load('res://maps/MapCatalog.gd')
	var map:Node3D=catalog.create('casimbu_riffle')
	map.scanned=true
	root.add_child(map) # true full latest make()/build() calls the exact hooks
	var boats:=map.find_children('CasimbuDugoutVisual','Node3D',true,false)
	ck(boats.size()==2,'actual latest map uses exactly two dugout visuals')
	if boats.size()==2:
		var float_visual:=boats[0] as Node3D
		var bank_visual:=boats[1] as Node3D
		var float_boat:=float_visual.get_parent() as Node3D
		var bank_boat:=bank_visual.get_parent() as Node3D
		ck(float_boat.position.is_equal_approx(Vector3(13.2,0,9.)) and absf(float_boat.rotation.y-.4)<.00001,'actual old float pose unchanged')
		var f:Array=map._floating
		ck(f.size()==1 and f[0].node==float_boat and f[0].pos.is_equal_approx(float_boat.position) and absf(f[0].k-.5)<.000001,'actual old floating record registered once')
		var bank_x:float=map.cx(0.)-map.hw(0.)-1.8
		ck(bank_boat.position.is_equal_approx(Vector3(bank_x,map.height(bank_x,0.)+.12,0.)) and bank_boat.rotation.is_equal_approx(Vector3(.03,-.35,.06)),'actual original stationary root preserved')
		var contact:=Kit.contact_report(map,bank_boat,bank_visual)
		ck(contact.min_gap>-.010 and contact.min_gap<.001 and contact.near>6,'actual drawn ground contact '+str(contact))
		ck(map.cast_blocked(Vector3(13.2,0.,9.)),'old moored canoe cast blocker unchanged')
		var rope=map.get_node_or_null('CasimbuFloatingPainter')
		var bankline=map.get_node_or_null('CasimbuBankPainter')
		ck(rope!=null and bankline!=null,'actual visual anchors installed')
		if rope!=null:_rope(rope,float_boat,float_visual)
		if bankline!=null:_rope(bankline,bank_boat,bank_visual)
		# Existing long-tail block and shaft are children of the settled visual,
		# so both share the same ground-fit transform and original root pose.
		var tail:=0
		for child in bank_visual.get_children():
			if not child is MeshInstance3D:continue
			var aabb: AABB=child.transform*child.get_aabb()
			if aabb.end.z>4.8:tail+=1
		ck(tail>0 and bank_visual.get_child_count()>8,'actual original engine/shaft attached to settled hull')
		ck(float_boat.find_children('*','CollisionObject3D',true,false).is_empty() and bank_boat.find_children('*','CollisionObject3D',true,false).is_empty(),'boats remain render-only')
		print('ACTUAL BANK contact=',contact,' float record=',f[0].seed,' motor/shaft tails=',tail)
	map.free()

func run()->void:
	_mock()
	if 'actual' in OS.get_cmdline_user_args():_actual()
	print('CASIMBU_CANOE: ',checks-failed,'/',checks,' checks; failures ',failed)
	quit(int(failed>0))
