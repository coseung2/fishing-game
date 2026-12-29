extends RefCounted
## Narrow Mist-only correction for actual scan mesh bottom contacts in two
## flagged views. The source transform is corrected before all LOD batches.
## Never change X/Z, scale, rotation, instance counts, RNG or colliders.
const Cover=preload('res://maps/photoreal/ScanCover.gd')
const IDS:=['grass','meadow','fern','herb','shrub','dock']
const CELL:=.5
static func _bins(world)->Dictionary:
	if world.has_meta('mist_seat_bins'):return world.get_meta('mist_seat_bins')
	var bins:={}
	if not world.has_meta('mist_granite_prepared'):return bins
	var parts:Array=world.get_meta('mist_granite_prepared').parts
	for part:Dictionary in parts:
		var ar:Array=part.arrays if part.has('arrays') else part.mesh.surface_get_arrays(0)
		var v:PackedVector3Array=ar[Mesh.ARRAY_VERTEX]
		var idx:PackedInt32Array=ar[Mesh.ARRAY_INDEX]
		for i in range(0,idx.size(),3):
			var a:=v[idx[i]];var b:=v[idx[i+1]];var c:=v[idx[i+2]]
			if (c-a).cross(b-a).y<=1e-8:continue
			for x in range(floori(minf(a.x,minf(b.x,c.x))/CELL),floori(maxf(a.x,maxf(b.x,c.x))/CELL)+1):
				for z in range(floori(minf(a.z,minf(b.z,c.z))/CELL),floori(maxf(a.z,maxf(b.z,c.z))/CELL)+1):
					var k:=Vector2i(x,z)
					if not bins.has(k):bins[k]=[]
					bins[k].append([a,b,c])
	world.set_meta('mist_seat_bins',bins)
	return bins
static func _support(world,bins:Dictionary,p:Vector3)->float:
	var y:float=world.drawn_height(p.x,p.z)
	for f:Array in bins.get(Vector2i(floori(p.x/CELL),floori(p.z/CELL)),[]):
		var hit=Geometry3D.ray_intersects_triangle(Vector3(p.x,48.,p.z),Vector3.DOWN,f[0],f[1],f[2])
		if hit!=null:y=maxf(y,hit.y)
	return y
static func _pixel(world,p:Vector3,pitch:float,yaw:float)->Vector2:
	var eye:=Vector3(14.2,world.drawn_height(14.2,-6.2)+1.62,-6.2)
	var inv:=Basis.from_euler(Vector3(deg_to_rad(pitch),deg_to_rad(yaw),0.)).inverse()
	var q:=inv*(p-eye)
	if q.z>=-.1:return Vector2.INF
	var bound:=tan(deg_to_rad(70.)*.5)
	return Vector2(960.+960.*q.x/(-q.z*bound*16./9.),540.-540.*q.y/(-q.z*bound))
static func _target(world,p:Vector3)->bool:
	var a:=_pixel(world,p,-7.,47.);var b:=_pixel(world,p,-14.,82.)
	return Rect2(215,335,650,215).has_point(a) or Rect2(815,255,540,205).has_point(b)
static func _feet(mesh:Mesh)->PackedVector3Array:
	var aabb:=mesh.get_aabb();var out:=PackedVector3Array();var low:float=INF
	var r:float=maxf(.015,maxf(aabb.size.x,aabb.size.z)*.27)
	var surfaces:=[]
	for s in mesh.get_surface_count():surfaces.append(mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
	for v:PackedVector3Array in surfaces:
		for p in v:
			if Vector2(p.x,p.z).length()<=r:low=minf(low,p.y)
	if not is_finite(low):return out
	for v:PackedVector3Array in surfaces:
		for p in v:
			if Vector2(p.x,p.z).length()<=r and p.y<=low+.045:out.append(p)
	if out.size()>48:
		var small:=PackedVector3Array()
		for i in 48:small.append(out[int(i*out.size()/48)])
		return small
	return out
static func _all_feet(forms:Array)->Array:
	var feet:=[]
	for pair:Array in forms:feet.append([_feet(pair[0]),_feet(pair[1])])
	return feet
static func seat(world,id:String,poses:Array)->Array:
	if not id in IDS or poses.is_empty():return poses
	if not world.has_meta('mist_granite_prepared'):return poses
	var bins:=_bins(world)
	var old_wind:int=world._windy.size()
	var forms:Array=Cover.forms(world,id)
	world._windy.resize(old_wind)
	if forms.is_empty():return poses
	# Finding them reads the scans' meshes back: kept in the baked file.
	var feet:Array=world.keep('seat_feet_'+id,_all_feet.bind(forms))
	var out:Array=poses.duplicate()
	var report:Dictionary=world.get_meta('mist_plant_seat_report',{'scanned':0,'moved':0,'unresolved':0,'max_before':0.,'max_after':0.,'max_move':0.})
	for i in poses.size():
		var t:Transform3D=poses[i]
		if not _target(world,t.origin):continue
		if world.shore(t.origin.x,t.origin.z)<1.2 or world.trail(t.origin.x,t.origin.z,0.)<1.4 or world.paved(t.origin.x,t.origin.z):continue
		var near_feet:PackedVector3Array=feet[i%forms.size()][0];var mid_feet:PackedVector3Array=feet[i%forms.size()][1]
		if near_feet.is_empty() or mid_feet.is_empty():continue
		var gaps:=[INF,INF]
		for j in 2:
			var pts:PackedVector3Array=near_feet if j==0 else mid_feet
			for q in pts:
				var p:Vector3=t*q
				gaps[j]=minf(gaps[j],p.y-_support(world,bins,p))
		report.scanned+=1
		var g:float=maxf(gaps[0],gaps[1]);report.max_before=maxf(report.max_before,g)
		if g<=.06:continue
		var delta:float=g+.018
		if delta>.42 or minf(gaps[0],gaps[1])-delta<-.08:
			report.unresolved+=1;report.max_after=maxf(report.max_after,g);continue
		t.origin.y-=delta;out[i]=t
		report.moved+=1;report.max_move=maxf(report.max_move,delta);report.max_after=maxf(report.max_after,g-delta)
	world.set_meta('mist_plant_seat_report',report)
	return out
## The report accumulates across the original calls. Restore its state too on
## a bake hit, not just the positions. Seat's temporary triangle grid and
## temporary wind registrations are only needed by the live calculation.
static func _report(world)->Dictionary:
	return world.get_meta('mist_plant_seat_report',{}).duplicate(true)
static func _restore_report(world,report:Dictionary)->void:
	if not report.is_empty():world.set_meta('mist_plant_seat_report',report.duplicate(true))

## The shared ScanDress sown lists and its RNG continuation remain intact.
## The result is an Array of Transform3D, decoded by Godot directly; callers
## only read it, so no per-transform GDScript unpacking is needed. A missing
## part still runs the original filtering and seating on the original inputs.
static func layout(world,id:String,poses:Array,hard:float)->Array:
	var made:Dictionary=world.keep('mist_seated_cover_'+id,func()->Dictionary:
		var final_poses:Array=world.clear_of_ledges(poses,hard)
		if hard==0.0:final_poses=seat(world,id,final_poses)
		return {'poses':final_poses,'report':_report(world)})
	_restore_report(world,made.report)
	return made.poses

## Slope beds have no later consumer of their unseated poses or local RNG.
## Keep only the final four lists, in the same seat order, and cumulative
## report. If the new record is absent, regenerate from the original recipe.
static func slope_layouts(world,make_beds:Callable)->Dictionary:
	var made:Dictionary=world.keep('mist_seated_slopes',func()->Dictionary:
		var beds:Dictionary=make_beds.call()
		for id in ['fern','shrub','grass','herb']:beds[id]=seat(world,id,beds[id])
		return {'beds':beds,'report':_report(world)})
	_restore_report(world,made.report)
	return made.beds

static func spread(world,id:String,poses:Array,near:float,far:float,shade:=false)->void:
	Cover.spread(world,id,seat(world,id,poses),near,far,shade)
static func finish(world)->void:
	if world.has_meta('mist_seat_bins'):world.remove_meta('mist_seat_bins')
	print('MIST_PLANT_SEAT ',world.get_meta('mist_plant_seat_report',{}))
