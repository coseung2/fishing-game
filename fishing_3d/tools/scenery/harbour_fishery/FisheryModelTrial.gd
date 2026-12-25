extends SceneTree
## Import/geometry trial of the actual GLB replacements. This does not run the
## whole map, render Forward+, measure frame times, or change the player's route.
const Model:=preload("res://maps/photoreal/harbour/HarbourFisheryModel.gd")
const Letters:=preload("res://maps/photoreal/harbour/HarbourChannelLetters.gd")
const Emblem:=preload("res://maps/photoreal/harbour/HarbourCoopEmblem.gd")
var checks:=0
var errors:=0


func _initialize()->void:
	call_deferred("_run")


func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		errors+=1
		if errors<60: printerr(msg)


func first(faces:PackedVector3Array,pos:Vector3,dir:Vector3)->float:
	var low:=INF
	for i in range(0,faces.size(),3):
		var p=Geometry3D.ray_intersects_triangle(pos,dir,faces[i],faces[i+1],faces[i+2])
		if p!=null: low=minf(low,(p-pos).dot(dir))
	return low


func first_segment(faces:PackedVector3Array,start:Vector3,end:Vector3)->float:
	var d:=(end-start).normalized()
	var best:=INF
	for i in range(0,faces.size(),3):
		var h=Geometry3D.segment_intersects_triangle(start,end,faces[i],faces[i+1],faces[i+2])
		if h!=null: best=minf(best,(h-start).dot(d))
	return best


func faces(w:Node,kind:String,tag:String)->PackedVector3Array:
	var node:=w.get_node_or_null("Fishery_"+kind+"_"+tag) as MeshInstance3D
	if node==null: return PackedVector3Array()
	return node.mesh.get_faces()


func all_faces(w:Node,kind:String)->PackedVector3Array:
	var arr:=PackedVector3Array()
	for tag:String in Model.TAGS: arr.append_array(faces(w,kind,tag))
	return arr


func _inspect(w:Node,kind:String,opens:Array,expected:int)->void:
	var wall:=faces(w,kind,"wall")
	var metal:=faces(w,kind,"metal")
	var glass:=faces(w,kind,"glass")
	var lit:=faces(w,kind,"lit")
	var interior:=faces(w,kind,"finish")
	var extra:=interior+lit
	var lit_count:=0
	var recess_min:=INF
	var recess_max:=-INF
	var depth_min:=INF
	ck(opens.size()==expected,kind+" exact opening count")
	var idx:=0
	for d:Dictionary in opens:
		var tf:Transform3D=d.turn
		var deep:float=d.deep
		var o:Vector3=tf*Vector3(d.probe_x,d.mid,deep+.08)
		var dir:Vector3=-tf.basis.z.normalized()
		var rg:=first(glass,o,dir)-.08
		var wg:=first(wall,o,dir)
		var fg:=first(metal,o,dir)
		recess_min=minf(recess_min,rg)
		recess_max=maxf(recess_max,rg)
		ck(rg>.137 and rg<.16,"%s #%d glass physical recess %.4f" % [kind,idx,rg])
		ck(wg>.32 and fg>.30,"%s #%d unobstructed original aperture wall %.4f metal %.4f" % [kind,idx,wg,fg])
		ck(first(extra,o,dir)>.32,"%s #%d no new opaque blocking aperture" % [kind,idx])
		var inside:=first(lit if d.lit else interior,o,dir)
		depth_min=minf(depth_min,inside)
		ck(inside>.67 and inside<.80,"%s #%d actual backing depth %.4f" % [kind,idx,inside])
		if d.lit: lit_count+=1
		var frame_o:Vector3=tf*Vector3(d.x+d.width*.5-.027,d.mid,deep+.08)
		var frame_depth:=first(metal,frame_o,dir)-.08
		ck(frame_depth>.12 and frame_depth<.16,"%s #%d inset frame %.4f" % [kind,idx,frame_depth])
		idx+=1
	ck(lit_count>0,kind+" retained lit rooms")
	print("FISHERY_MODEL_OPENINGS ",kind," count=",opens.size()," lit=",lit_count," pane_recess=",recess_min,"..",recess_max," backing_min=",depth_min)


func _main_shell(w:Node,kind:String,at:Transform3D,size:Vector2,floors:int,storey:float,model_kind:int)->void:
	var wall:=faces(w,kind,"wall")
	for side in 4:
		var long:=size.x if side%2==0 else size.y
		var deep:=(size.y if side%2==0 else size.x)*.5
		var tf:=at*Transform3D(Basis(Vector3.UP,side*PI*.5),Vector3.ZERO)
		var bays:=maxi(2,roundi(long/(2.65 if model_kind==0 else 2.35)))
		var bay:=long/bays
		# A pier between the two middle openings, clear of the glass plane.
		var x:=-long*.5+floori(float(bays)/2.)*bay
		for floor_no in floors:
			var p:=tf*Vector3(x,floor_no*storey+storey*.45,deep+.20)
			var hit:=first(wall,p,-tf.basis.z.normalized())
			ck(hit>.15 and hit<.25,"%s wall plane side=%d floor=%d hit %.4f" % [kind,side,floor_no,hit])


func _sign(w:Node,kind:String,board:Transform3D,size:Vector2,text:String)->void:
	var model:=all_faces(w,kind)
	var inv:=board.affine_inverse()
	var nearby:=PackedVector3Array()
	var coarse:=AABB(Vector3(-size.x*.5-.5,-size.y*.5-.5,-.45),Vector3(size.x+1.,size.y+1.,.9))
	for i in range(0,model.size(),3):
		var a:=inv*model[i]
		var b:=inv*model[i+1]
		var c:=inv*model[i+2]
		if AABB(a,Vector3.ZERO).expand(b).expand(c).intersects(coarse):
			nearby.append_array(PackedVector3Array([a,b,c]))
	# Same original geometry, physical 0.03m channel letters, same mounted gap.
	# The trial never adds substitute plate geometry or duplicate glyphs.
	var glyphs:=Letters.build(text)
	ck(glyphs!=null,kind+" original glyph resource")
	if glyphs==null: return
	var glyph_box:=glyphs.get_aabb()
	var offset:=Vector3(0,0,.0345)
	ck(glyph_box.size.y>=.659 and glyph_box.size.y<=.661,kind+" glyph ink height")
	ck(absf(glyph_box.size.z-.03)<.0001 and absf(glyph_box.position.z)<.0001,kind+" raised glyph thickness")
	ck(glyph_box.size.x<size.x-.15 and glyph_box.size.y<size.y-.08,kind+" glyphs within original sign plate")
	var fs:=glyphs.get_faces()
	var front:=0
	var count:=0
	for i in range(0,fs.size(),90):
		var a:=fs[i]
		var b:=fs[i+1]
		var c:=fs[i+2]
		if minf(a.z,minf(b.z,c.z))<glyph_box.end.z-.0001: continue
		var p:Vector3=(a+b+c)/3.+offset
		front+=1
		for sight:Vector3 in [Vector3.BACK,Vector3(.5,0,1),Vector3(-.5,0,1),Vector3(0,.4,1),Vector3(0,-.4,1)]:
			sight=sight.normalized()
			ck(not is_finite(first_segment(nearby,p+sight*.30,p)),kind+" obstruction in front of actual letter")
			count+=1
		if front%5==0:
			var backing:=first_segment(nearby,p,p-Vector3.BACK*.10)
			ck(absf(backing-.032)<.001,kind+" exact real board face behind glyph: %.4f" % backing)
	ck(front>30,kind+" sampled real glyph front triangles")
	print("FISHERY_MODEL_SIGN ",kind," glyph_tris=",fs.size()/3," front_samples=",front," audience_rays=",count)


func _emblem(w:Node,kind:String,mark:Transform3D,radius:float,gap:float)->void:
	var fs:=all_faces(w,kind)
	var toward:=mark.basis.z.normalized()
	for uv:Vector2 in [Vector2.ZERO,Vector2(.35,0),Vector2(-.35,0),Vector2(0,.35),Vector2(0,-.35)]:
		var base:=mark*Vector3(uv.x*radius,uv.y*radius,0.)
		var behind:=first_segment(fs,base+toward*.004,base-toward*.10)-.004
		ck(absf(behind-gap)<.003,kind+" fictional mark mounted on real plate: %.4f" % behind)
		ck(not is_finite(first_segment(fs,base+toward*.22,base+toward*.015)),kind+" clear fictional emblem relief")


func _hall_corridor(w:Node3D,at:Transform3D)->void:
	var all:=all_faces(w,"AuctionHall")
	# Ten round posts exactly on original axes. Test midheight radius from the
	# front, without counting a hidden collider or external staircase as a post.
	for x:float in [-8.4,-4.2,0.,4.2,8.4]:
		for z:float in [-2.9,2.9]:
			var pos:=at*Vector3(x,1.7,z+.5)
			var hit:=first(all,pos,-at.basis.z.normalized())
			ck(hit>.20 and hit<.33,"hall column missing/moved x=%s z=%s ray=%.4f" % [x,z,hit])
	# Open central/front piloti aisle, where there were no interior walls.
	for y:float in [.55,1.5,2.4]:
		ck(not is_finite(first_segment(all,at*Vector3(-7.9,y,0),at*Vector3(7.9,y,0))),"hall central longitudinal aisle blocked")
		for x:float in [-6.3,-2.1,2.1,6.3]:
			ck(not is_finite(first_segment(all,at*Vector3(x,y,2.3),at*Vector3(x,y,-1.85))),"hall cross aisle blocked")
	# Existing rear equipment survives as physical geometry at exact locations.
	for x:float in [-5.9,5.9]:
		var z:float=-2.52 if x<0. else -2.48
		var hit:=first(all,at*Vector3(x,1.25,z),-Vector3.UP)
		ck(hit>.15 and hit<.85,"hall rear service equipment missing/moved")
	var records:=Model.piloti(Transform3D(Basis(),Vector3(17.4,1.30,41.4)))
	ck(records.size()==2,"two unchanged rear equipment metadata records")
	for row:Dictionary in records:
		var p:Vector3=row.center
		var size:Vector3=row.size
		ck(absf(p.y-1.30)<.0001 and p.z-size.z*.5>43.3 and p.z+size.z*.5<44.65,"back row only")
		for x:float in [9.,13.2,17.4,21.6,25.8]:
			ck(absf(p.x-x)>size.x*.5+.25,"rear equipment clears original columns")


func _budget(w:Node,kind:String)->void:
	var stats:Dictionary=w.get_meta("fishery_model_"+kind,{})
	ck(stats.get("triangles",99999)<=25000 and stats.get("materials",99)==5 and stats.get("surfaces",99)==5,kind+" material/triangle budget")
	var tris:=0
	var groups:=0
	var bounds:=AABB()
	var first_bounds:=true
	for tag:String in Model.TAGS:
		var node:=w.get_node_or_null("Fishery_"+kind+"_"+tag) as MeshInstance3D
		ck(node!=null,kind+" actual material node "+tag)
		if node==null: continue
		groups+=1
		ck(node.mesh.get_surface_count()==1 and node.material_override is ShaderMaterial,kind+" one surface/actual shader "+tag)
		ck(node.transform==Transform3D.IDENTITY and node.visibility_range_end==260.0,kind+" world baked original visibility")
		var fs:=node.mesh.get_faces()
		for i in range(0,fs.size(),3):
			var a:=fs[i]
			var b:=fs[i+1]
			var c:=fs[i+2]
			ck(a.is_finite() and b.is_finite() and c.is_finite() and (b-a).cross(c-a).length_squared()>1e-15,kind+" finite nondegenerate triangle")
		tris+=floori(float(fs.size())/3.)
		var box:=node.mesh.get_aabb()
		bounds=box if first_bounds else bounds.merge(box)
		first_bounds=false
	ck(groups==5 and tris==stats.get("triangles",-1),kind+" budget accounts for all real triangles")
	print("FISHERY_MODEL_BUDGET ",kind," ",stats," accessory-inclusive AABB=",bounds)


func _run()->void:
	var w:=Node3D.new()
	root.add_child(w)
	var rng:=RandomNumberGenerator.new()
	rng.seed=5
	var storey:=rng.randf_range(2.75,3.05)
	var hall_at:=Transform3D(Basis(Vector3.UP,PI),Vector3(17.4,1.28,41.4))
	var office_at:=Transform3D(Basis(Vector3.UP,PI),Vector3(17.4,4.78,41.4))
	if not Model.place(w,"AuctionHall",hall_at,Vector2(18.4,7.2),1,storey):
		printerr("FISHERY_MODEL_TRIAL auction hall import failed")
		w.queue_free(); quit(1); return
	var lot_rng:=RandomNumberGenerator.new()
	lot_rng.seed=9014
	var x:=-7.0
	var serial:=0
	var coop_at:=Transform3D.IDENTITY
	var coop_size:=Vector2.ZERO
	var coop_floors:=0
	var coop_storey:=0.0
	while x<44.0:
		var ww:=lot_rng.randf_range(6.,10.5)
		var dd:=lot_rng.randf_range(6.,7.6)
		var p0:=Vector3(x+ww*.5,1.2,49.+lot_rng.randf_range(-.8,.8))
		var gable:=lot_rng.randf()<.42
		var floors:=1 if gable else lot_rng.randi_range(2,3)
		var yaw:=PI+lot_rng.randfn(0.,.03)
		if not gable:
			var local_rng:=RandomNumberGenerator.new()
			local_rng.seed=200+serial
			coop_storey=local_rng.randf_range(2.75,3.05)
			coop_floors=floors
			coop_size=Vector2(ww,dd)
			coop_at=Transform3D(Basis(Vector3.UP,yaw),p0)
			break
		x+=ww+lot_rng.randf_range(1.2,3.4)
		serial+=1
	if not Model.place(w,"Cooperative",coop_at,coop_size,coop_floors,coop_storey):
		printerr("FISHERY_MODEL_TRIAL cooperative import failed")
		w.queue_free(); quit(1); return
	_budget(w,"AuctionHall")
	_budget(w,"Cooperative")
	_inspect(w,"AuctionHall",Model.openings(office_at,Vector2(18.4,7.2),1,storey,0),18)
	_inspect(w,"Cooperative",Model.openings(coop_at,coop_size,coop_floors,coop_storey,1),26)
	_main_shell(w,"AuctionHall",office_at,Vector2(18.4,7.2),1,storey,0)
	_main_shell(w,"Cooperative",coop_at,coop_size,coop_floors,coop_storey,1)
	_sign(w,"AuctionHall",office_at*Transform3D(Basis(),Vector3(0,storey-.425,3.735)),Vector2(9.2,.82),"솔바람항 위판장")
	_sign(w,"Cooperative",coop_at*Transform3D(Basis(),Vector3(0,coop_storey-.425,coop_size.y*.5+.12)),Vector2(minf(coop_size.x*.75,6.4),.82),"솔바람 수협")
	var original_mark:=Emblem.build()
	print("FISHERY_MODEL_ORIGINAL_MARK triangles=",original_mark.get_faces().size()/3," copies hall=1 cooperative=2")
	_emblem(w,"AuctionHall",office_at*Transform3D(Basis(),Vector3(-2.70,storey-.425,3.735+.033)),.33,.0005)
	_emblem(w,"Cooperative",coop_at*Transform3D(Basis(),Vector3(-2.06,coop_storey-.425,coop_size.y*.5+.12+.033)),.33,.0005)
	_emblem(w,"Cooperative",coop_at*Transform3D(Basis(),Vector3(0,coop_floors*coop_storey+1.42,coop_size.y*.5-.30+.07)),.72,.02)
	_hall_corridor(w,hall_at)
	# A mismatched future footprint must fall back atomically; helper creates
	# no physics and does not modify the current map RNG/colliders.
	var previous:=w.get_child_count()
	ck(not Model.place(w,"AuctionHall",hall_at,Vector2(18.7,7.2),1,storey),"dimension mismatch must not stretch the building")
	ck(w.get_child_count()==previous and w.find_children("*","CollisionShape3D",true,false).is_empty(),"helper adds no partial draw/collision")
	print("FISHERY_MODEL_TRIAL checks=",checks," failures=",errors)
	w.queue_free()
	quit(1 if errors else 0)
