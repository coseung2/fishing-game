extends "res://tools/CheckedTree.gd"
## Actual Godot4.8 map predicates, plus one forced catalog native fish on
## stock Lake. Test-only forced bite/seed and legal pier stance; no game save,
## physics or map change. --baseline records the unchanged old display replay.
const WaterProjection=preload("res://scripts/fishing/TugWaterProjection.gd")
const DT:=1.0/60.0
const Land=preload("res://tests/Land.gd")
const BASE_SEED:=123
var g
var checks:=0
var failures:=0

class Channels:
	extends RefCounted
	var first:=2.0
	var blocked_from:=6.0
	var blocked_to:=7.5
	var limit:=20.0
	func height(x:float,_z:float)->float:
		return -2.0 if x>=first and x<=limit else 1.0
	func cast_blocked(at:Vector3)->bool:
		return at.x>=blocked_from and at.x<=blocked_to

# Force only the first terminal bank predicate to reject near water.
# All live height/cast geometry is the real map, and the subsequent
# player step and mooring use the actual restored world/collisions.
class BankGate:
	extends RefCounted
	var world
	var angler
	func height(x:float,z:float)->float:
		return 1.0 if angler.tug!=null and angler.tug.result=="landed" else world.height(x,z)
	func cast_blocked(at:Vector3)->bool:return world.cast_blocked(at)

func set_fixture_drag(f, step:int) -> void:
	if f.rust_enabled and f.RustTug.rated_available():
		f._reset_rated_drag()
		f._rated_drag=step
	else:
		f.tug_drag=step

func _initialize(): run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("TUG_WATER_FAIL ",label)

func planar(p:Vector3)->Vector3:return Vector3(p.x,0,p.z)

func synthetic()->void:
	var near:=14.2
	var eps:=.001
	var slope_left:float=(WaterProjection.radius_at(near,near,near,61)-WaterProjection.radius_at(near-eps,near-eps,near,61))/eps
	var slope_right:float=(WaterProjection.radius_at(near+eps,near+eps,near,61)-WaterProjection.radius_at(near,near,near,61))/eps
	check(absf(slope_left-1.0)<.0001 and absf(slope_right-1.0)<.0001,"unit derivative on both sides of near threshold")
	var w:=Channels.new()
	var p:=WaterProjection.new()
	var at:=p.project(w,Vector3.ZERO,Vector3(4,0,0),4.0,4.2,.9,Vector3(4,0,0),DT)
	check(p.has_surface and is_equal_approx(at.x,4.0),"cold accepted wet point held")
	for i in 120:
		if p.completed:break
		at=p.project(w,Vector3.ZERO,Vector3(4,0,0),4.0,4.2,.9,Vector3(4,0,0),DT)
	check(p.completed and p.has_surface and is_equal_approx(at.x,4.0),"initial dry skipped; near safe identity")
	check(p._first>=2.0 and p._first<2.02 and p._far<6.0 and p._far>5.95,"first wet segment refined, not second wet interval")
	var before:=at
	for i in 150:
		at=p.project(w,Vector3.ZERO,Vector3(22,0,0),22.0,8.0,.9,Vector3(4,0,0),DT)
		check(WaterProjection.water_at(w,at) and at.x<6.0 and at.distance_to(before)<=WaterProjection.MAX_VISUAL_STEP+.0001,
			"narrow fallback remains safe and smoothly bounded")
		before=at
	# A moving boundary makes the prior cache stale; force current endpoint
	# validation without following wet water behind the first blocked strip.
	w.blocked_from=4.50
	at=p.project(w,Vector3.ZERO,Vector3(22,0,0),22.0,8.0,.9,Vector3(4,0,0),DT)
	check(WaterProjection.water_at(w,at) and at.x<4.50,"cached invalid endpoint selects wet replacement now")
	if not p.has_surface:
		at=p.project(w,Vector3.ZERO,Vector3(22,0,0),22.0,8.0,.9,Vector3(4,0,0),DT)
	check(p.has_surface and WaterProjection.water_at(w,at) and at.x<4.50,"invalidated old visible point hides before verified replacement, not a dry teleport")
	# Wet endpoint alone cannot prove the contiguous interval. A narrow
	# blocker skipped by the old .75m scan must be detected on a fresh
	# scan, and on a cached ray by the bounded refresh. Old center may
	# hold or move safely toward its new interval, never advance outward.
	var narrow:=Channels.new()
	narrow.blocked_from=6.05
	narrow.blocked_to=6.45
	var n:=WaterProjection.new()
	var n_at:=n.project(narrow,Vector3.ZERO,Vector3(18,0,0),18,8,.9,Vector3(4,0,0),DT)
	for i in 120:
		if n.completed:break
		n_at=n.project(narrow,Vector3.ZERO,Vector3(18,0,0),18,8,.9,Vector3(4,0,0),DT)
	check(n.completed and n._far<6.05 and n._far>6.03 and n_at.x<=n._far and WaterProjection.water_at(narrow,n_at),"quarter-metre scan finds .40m blocker")
	narrow.blocked_from=100
	narrow.blocked_to=101
	n.reset()
	for i in 120:
		n_at=n.project(narrow,Vector3.ZERO,Vector3(18,0,0),18,8,.9,Vector3(4,0,0),DT)
	var prior:=n_at
	check(n._far>=19.9 and prior.x>6.45,"unblocked ray starts beyond later interior blocker")
	narrow.blocked_from=6.05
	narrow.blocked_to=6.45
	var path_safe:=true
	var detected:=false
	var completed_ticks:=0
	for i in 120:
		n_at=n.project(narrow,Vector3.ZERO,Vector3(18,0,0),18,8,.9,Vector3(4,0,0),DT)
		var observed:bool=n._scan_phase==WaterProjection.SCAN_REFINE_FAR and n._scan_far<6.05 or n._far<6.05
		if observed:
			detected=true
			path_safe=path_safe and n_at.x<=prior.x+.0001
		path_safe=path_safe and WaterProjection.water_at(narrow,n_at) and n_at.distance_to(prior)<=WaterProjection.MAX_VISUAL_STEP+.0001 and n.last_scan_probes<=WaterProjection.SCAN_PROBE_CAP
		prior=n_at
		completed_ticks=i+1
		if n._far<6.05:break
	check(detected and n._far<6.05 and path_safe,"wet stale endpoint incremental rescan finds newly shortened first interval and conservatively holds")
	print("NARROW_RESCAN ticks=",completed_ticks," W=",n._far)
	var last:=n_at
	for i in 100:
		n_at=n.project(narrow,Vector3.ZERO,Vector3(18,0,0),18,8,.9,Vector3(4,0,0),DT)
		path_safe=path_safe and WaterProjection.water_at(narrow,n_at) and n_at.x<=last.x+.0001 and n_at.distance_to(last)<=WaterProjection.MAX_VISUAL_STEP+.0001
		last=n_at
	check(path_safe,"disconnected prior wet placement moves or holds without crossing known blocker")
	# Cold 120m ray and continuously moving stance/bearing, with no
	# starvation: active origin/bearing locked, pending latest completes.
	var wide:=Channels.new()
	wide.limit=200.0
	wide.blocked_from=1000
	wide.blocked_to=1001
	var c:=WaterProjection.new()
	var cast:=Vector3(14.2,0,0)
	var cold_ticks:=0
	var cold_safe:=true
	var last_c:=cast
	var max_slice:=0
	for i in 180:
		var feet:=Vector3(.45*sin(i*.13),0,.35*cos(i*.09))
		var dir:=Vector3.RIGHT.rotated(Vector3.UP,.15*sin(i*.11))
		var c_at:=c.project(wide,feet,dir*101,101,14.2,.9,cast,DT)
		if not c.completed:
			cold_ticks+=1
			cold_safe=cold_safe and c_at.distance_to(cast)<.0001
		cold_safe=cold_safe and c.has_surface and WaterProjection.water_at(wide,c_at) and c_at.distance_to(last_c)<=WaterProjection.MAX_VISUAL_STEP+.0001
		cold_safe=cold_safe and c.last_scan_probes<=WaterProjection.SCAN_PROBE_CAP
		max_slice=maxi(max_slice,c.last_scan_probes)
		last_c=c_at
	check(cold_ticks>=20 and cold_ticks<90 and c.scan_completions>=3 and cold_safe,"cold 120m accepted point held, moving locked scans complete without starvation")
	print("COLD_MOVING ticks=",cold_ticks," completions=",c.scan_completions," starts=",c.scans," max_slice_probes=",max_slice)
	var old_world_id:=p._world_id
	var none:=Channels.new()
	none.first=1000.0
	at=p.project(none,Vector3.ZERO,Vector3(8,0,0),8.0,4.0,.9,Vector3(4,0,0),DT)
	check(not p.has_surface and p._world_id!=old_world_id and p._last_safe==Vector3.INF and at.is_finite(),"new world never reuses previous-map safe point; no safe geometry certificate")
	at=p.project(null,Vector3.ZERO,Vector3(8,0,0),8.0,4.0,.9,Vector3(4,0,0),DT)
	check(not p.has_surface and at.is_finite(),"absent world finite old projection; no validation claim")
	var unsupported:=Object.new()
	at=p.project(unsupported,Vector3.ZERO,Vector3.ZERO,0.0,4.0,.9,Vector3(4,0,0),DT)
	check(not p.has_surface and at.is_finite(),"unsupported geometry finite fallback")
	unsupported.free()
	p.reset()
	check(p.samples==0 and p.scans==0 and p._last_safe==Vector3.INF,"fight cache reset")

func safe_anchor(world,from:Vector3,bearing:Vector3)->Vector3:
	for i in range(1,241):
		var at:=from+bearing*(float(i)*.5)
		if WaterProjection.water_at(world,at):return at
	return Vector3.INF

func report_map(label:String,world,from:Vector3,bearing:Vector3)->void:
	var p:=WaterProjection.new()
	var anchor:=safe_anchor(world,from,bearing)
	if not anchor.is_finite():
		check(false,label+": no test water on chosen bearing")
		return
	var near:=14.2
	var cast:=from+bearing*near
	if WaterProjection.water_at(world,cast):anchor=cast
	var previous:=Vector3.INF
	var r:=near
	var max_step:=0.0
	var monotone:=true
	var safe:=true
	var times: Array[int]=[]
	var slices: Array[int]=[]
	var max_samples:=0
	var max_slice_probes:=0
	var cold_ticks:=0
	var values:=[]
	# First accepted cast stays wet and held until its incremental W
	# completes. Measure every cold tick, not merely the warm steady ray.
	for i in 120:
		var s0:int=p.samples
		var t0:=Time.get_ticks_usec()
		var cold:=p.project(world,from,bearing*near,near,near,.9,anchor,DT)
		times.append(Time.get_ticks_usec()-t0)
		slices.append(p.last_scan_us)
		max_samples=maxi(max_samples,p.samples-s0)
		max_slice_probes=maxi(max_slice_probes,p.last_scan_probes)
		cold_ticks=i+1
		safe=safe and p.has_surface and WaterProjection.water_at(world,cold) and (p.completed or cold.distance_to(anchor)<.0001)
		previous=cold
		if p.completed:break
	check(p.completed and cold_ticks<=120,label+": cold reach completes in slices")
	# For narrow first water, allow bounded inward/outward convergence
	# before checking near identity. All frames remain safe.
	for i in 20:
		var t0:=Time.get_ticks_usec()
		var s0:int=p.samples
		var point:=p.project(world,from,bearing*near,near,near,.9,anchor,DT)
		times.append(Time.get_ticks_usec()-t0)
		slices.append(p.last_scan_us)
		max_samples=maxi(max_samples,p.samples-s0)
		max_slice_probes=maxi(max_slice_probes,p.last_scan_probes)
		safe=safe and p.has_surface and WaterProjection.water_at(world,point)
		max_step=maxf(max_step,point.distance_to(previous))
		previous=point
	for checkpoint in [14.2,27.9,57.1,101.0]:
		var at:=Vector3.ZERO
		while r<float(checkpoint)-.000001 or previous==Vector3.INF:
			r=minf(float(checkpoint),r+.20)
			var s0:int=p.samples
			var t0:=Time.get_ticks_usec()
			at=p.project(world,from,bearing*r,r,near,.9,anchor,DT)
			times.append(Time.get_ticks_usec()-t0)
			slices.append(p.last_scan_us)
			max_slice_probes=maxi(max_slice_probes,p.last_scan_probes)
			max_samples=maxi(max_samples,p.samples-s0)
			safe=safe and p.has_surface and WaterProjection.water_at(world,at)
			if previous.is_finite():
				max_step=maxf(max_step,at.distance_to(previous))
				monotone=monotone and at.distance_to(from)+.001>=previous.distance_to(from)
			previous=at
		values.append(previous.distance_to(from))
	var old:=[]
	for out in [27.9,57.1,101.0]:
		old.append(WaterProjection.legacy_radius(out,out,near))
	check(safe and monotone and max_step<=WaterProjection.MAX_VISUAL_STEP+.0001,label+": safe increasing run, no jump")
	if p._first<near and p._far*.9>=near*1.2:
		check(absf(values[0]-near)<.001,label+": near identity")
		check(values[2]>values[1]+.05 and values[3]>values[2]+.05,label+": actual long run keeps growing")
	var measured_first:=p._first
	var measured_w:=p._far
	# Actual sideways/rotating bearing and moving stance; every endpoint
	# revalidated, with bounded steps even around a new sampled boundary.
	var before_completions:=p.scan_completions
	for i in 120:
		var moved:=from+Vector3.RIGHT*(.25*sin(i*.035))
		var dir:=bearing.rotated(Vector3.UP,.16*sin(i*.035))
		var t0:=Time.get_ticks_usec()
		var s0:int=p.samples
		var point:=p.project(world,moved,dir*60,60.0,near,.9,anchor,DT)
		times.append(Time.get_ticks_usec()-t0)
		slices.append(p.last_scan_us)
		max_slice_probes=maxi(max_slice_probes,p.last_scan_probes)
		max_samples=maxi(max_samples,p.samples-s0)
		safe=safe and p.has_surface and WaterProjection.water_at(world,point)
		max_step=maxf(max_step,point.distance_to(previous))
		previous=point
	check(safe and max_step<=WaterProjection.MAX_VISUAL_STEP+.0001 and p.scan_completions>before_completions,label+": moving stance and rotated bearing safe, scans do not starve")
	check(max_slice_probes<=WaterProjection.SCAN_PROBE_CAP,label+": per-tick scan probe hard cap")
	times.sort()
	slices.sort()
	var p95:int=times[clampi(ceili(times.size()*.95)-1,0,times.size()-1)]
	var s95:int=slices[clampi(ceili(slices.size()*.95)-1,0,slices.size()-1)]
	var active_slices:=slices.filter(func(usec):return usec>0)
	var active95:int=active_slices[clampi(ceili(active_slices.size()*.95)-1,0,active_slices.size()-1)]
	print("WATER_MAP ",label," first=",measured_first," W=",measured_w," moving_W=",p._far," old=",old," rendered=",values,
		" max_step=",max_step," cold_ticks=",cold_ticks," scans=",p.scans," completed=",p.scan_completions,
		" samples=",p.samples," frames=",times.size()," mean_samples=",float(p.samples)/times.size()," max_samples=",max_samples,
		" max_slice_probes=",max_slice_probes," slice_p95_us=",s95," active_slice_p95_us=",active95," slice_max_us=",slices[-1]," projection_p95_us=",p95," projection_max_us=",times[-1])
	var zero:=p.project(world,from,Vector3.ZERO,0.0,near,.9,anchor,DT)
	var behind:=p.project(world,from,-bearing*4,-4.0,near,.9,anchor,DT)
	check(zero.is_finite() and behind.is_finite() and p.has_surface and WaterProjection.water_at(world,behind),label+": zero/negative out safe")

func real_rock(world,from:Vector3)->void:
	# Choose a real mapped rock bearing that has a wet interval ahead of
	# the blocker; later wet water is not considered part of this segment.
	var rocks:Variant=world.get("_sea_rocks")
	if not rocks is PackedVector3Array:
		check(false,"Jeju rock data available")
		return
	var found:=false
	for rock in rocks:
		var to:=Vector3(rock.x-from.x,0,rock.z-from.z)
		if to.length()<4.0 or to.length()>WaterProjection.MAX_WATER_M-5.0: continue
		var bearing:=to.normalized()
		var anchor:=safe_anchor(world,from,bearing)
		if not anchor.is_finite(): continue
		var projection:=WaterProjection.new()
		var point:=projection.project(world,from,bearing*101.0,101.0,14.2,.9,anchor,DT)
		for i in 120:
			if projection.completed:break
			point=projection.project(world,from,bearing*101.0,101.0,14.2,.9,anchor,DT)
		if not projection.completed or not projection.has_surface or projection._far>=to.length() or projection._far<=projection._first: continue
		# The rock's center is known invalid when reached by this same live
		# bearing. Endpoint must stay before it, even for >100m simulated run.
		if WaterProjection.water_at(world,from+bearing*to.length()):continue
		check(WaterProjection.water_at(world,point) and point.distance_to(from)<=projection._far+.001,
			"actual Jeju registered rock bearing stops at first wet segment")
		print("WATER_ROCK actual rock=",rock," range=",to.length()," W=",projection._far," rendered=",point.distance_to(from))
		found=true
		break
	check(found,"real Jeju rock blocker case measured")

func force_giant(kg:=12.4,drag:=0,species_id:="mid_latitude_carp",cm:=0.0)->bool:
	var f=g.f
	f.cancel()
	f.set_rig('float')
	g.p.position=Vector3(0,g.p.position.y,24.5)
	g.p.rotation.y=0.0
	seed(1221)
	if not f.bail_open:f.toggle_bail()
	f.click(true,g.p,g.w)
	# Charge from the real game's inverse reach mapping, 14.2m.
	var throws:Dictionary=f.RigShape.of('float')
	f.power=pow((14.2-throws.near)/(throws.far-throws.near),1.0/f.RigShape.CURVE)
	f.click(false,g.p,g.w)
	if f.phase!="flight":return false
	for i in 180:
		f.tick(DT,g.p,g.gear.tip.global_position,g.w)
		if f.phase=="wait":break
	if f.phase!="wait":return false
	f.index=f.catalog.find_custom(func(row):return row.species_id==species_id)
	var row:Dictionary=f.catalog[f.index]
	f._tell_bite(0)
	f.story.ends=f.FloatBite.TAKE
	f.coming=0.0
	f.timer=-.02
	for i in 120:
		f.tick(DT,g.p,g.gear.tip.global_position,g.w)
		if f.phase=="bite":break
	if f.phase!="bite":return false
	f.timer=maxf(f.timer,f.strike_window().x+.01)
	f.tug_seed=BASE_SEED
	f.tug_length_cm=cm if cm>0 else pow(kg*1000.0/float(row.grams_per_cm3),1.0/3.0)
	set_fixture_drag(f,drag)
	if f.bail_open:f.toggle_bail()
	f.click(true,g.p,g.w)
	return f.phase=="fight" and f.native_fight()

func real_fight(baseline:bool)->void:
	var f=g.f
	check(force_giant(),"real accepted 14.2m cast, forced 12.4kg catalog carp, drag0 native")
	if not f.native_fight():return
	var t=f.tug
	var prev:=Vector3.INF
	var max_step:=0.0
	var max_line:=0.0
	var safe:=true
	var joined:=true
	var next_check:=0
	var trace:=[]
	var marks:=[27.9,57.1,99.9]
	var derived_ok:=true
	var visible_frames:=0
	var hidden_frames:=0
	var cold_frames:=0
	var cold_max_displacement:=0.0
	var digest:=HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	for i in 7200:
		f.held=true
		f.pulling=false
		f.tick(DT,g.p,g.gear.tip.global_position,g.w)
		max_line=maxf(max_line,t.line)
		# Numeric physical values only, same real inputs and fixed clock.
		var bytes:=PackedFloat64Array([t.line,t.tension,t.ratio,t.fx,t.fy,t.fz,t.stamina,t.time]).to_byte_array()
		digest.update(bytes)
		derived_ok=derived_ok and is_equal_approx(float(f.state.distance),t.line)
		if f.phase!="fight":break
		g.gear.update_gear(f,DT)
		g.landing.follow(DT)
		var model:Node3D=g.landing.specimen
		if is_instance_valid(model) and model.visible:
			visible_frames+=1
			var center:=planar(model.global_position)
			var lip:=planar(model.to_global(Vector3(.47,0,0)))
			joined=joined and f.hook.distance_to(model.to_global(Vector3(.47,0,0)))<.0001
			if not baseline:
				if not f._tug_visual.completed:
					cold_frames+=1
					cold_max_displacement=maxf(cold_max_displacement,center.distance_to(planar(f.target)))
				safe=safe and WaterProjection.water_at(g.w,center) and WaterProjection.water_at(g.w,lip) and planar(f.bob).distance_to(center)<.0001
			if prev.is_finite():max_step=maxf(max_step,center.distance_to(prev))
			prev=center
		else: hidden_frames+=1
		if next_check<marks.size() and t.line>=marks[next_check]:
			trace.append([t.line,planar(f.bob).distance_to(planar(g.p.global_position)),Vector2(t.fx,t.fy).length()])
			next_check+=1
	print("REAL_FIGHT baseline=",baseline," cast=",f._tug_cast_m," kg=",t.weight," result=",t.result,
		" line=",max_line," trace(line,display,raw radial)=",trace," visible_frames=",visible_frames," hidden_frames=",hidden_frames," cold_frames=",cold_frames," cold_max_displacement=",cold_max_displacement," max_center_step=",max_step," physical_sha256=",digest.finish().hex_encode())
	check(joined and derived_ok,"actual lip connection and solver state.distance unchanged")
	if not baseline:
		check(cold_frames>0 and cold_frames<120 and cold_max_displacement<.001,"actual accepted cold fish center remains held until first W completion")
		check(safe and visible_frames>0 and hidden_frames==0 and max_step<=WaterProjection.MAX_VISUAL_STEP+.001,"actual model center and mouth never leave valid water, bounded step")
		check(trace.size()==3 and max_line>=99.9 and trace[-1][1]>trace[1][1]+.1 and trace[1][1]>trace[0][1]+.1,"actual Native long run no fixed plateau")
	f.cancel()

func terminal_retry(baseline:bool,far_return:=false)->void:
	check(force_giant(2.0 if far_return else .5,0 if far_return else 4,"mid_latitude_carp" if far_return else "crucian_carp",0.0 if far_return else 35),"actual native small fish for forced first mooring rejection")
	if not g.f.native_fight():return
	var f=g.f
	var gate:=BankGate.new()
	gate.world=g.w
	gate.angler=f
	var t=f.tug
	var first:=Vector3.INF
	var lip:=Vector3.INF
	var previous:=Vector3.INF
	var max_terminal_step:=0.0
	var terminal_visible:=false
	var terminal_water:=false
	var far_seen:=false
	var peak_radial:=0.0
	var peak_line:=0.0
	var previous_visible:=Vector3.INF
	var max_run_step:=0.0
	var unsafe_visible:=false
	for i in 7200:
		var raw_radial:=Vector2(t.fx,t.fy).length()
		peak_radial=maxf(peak_radial,raw_radial)
		peak_line=maxf(peak_line,t.line)
		if far_return and not far_seen and raw_radial>=f._tug_cast_m+6.0:
			far_seen=true
			for j in 6:
				var wheel:=InputEventMouseButton.new()
				wheel.button_index=MOUSE_BUTTON_WHEEL_UP
				wheel.pressed=true
				f._tug_wheel_input(wheel)
		f.held=true
		f.pulling=false
		f.tick(DT,g.p,g.gear.tip.global_position,gate)
		if f.phase!="fight":break
		g.gear.update_gear(f,DT)
		if t.result=="landed":first=f.hook
		g.landing.follow(DT)
		if t.result=="landed":
			lip=f.hook
			var model:Node3D=g.landing.specimen
			terminal_visible=model.visible
			terminal_water=WaterProjection.water_at(g.w,model.global_position) and WaterProjection.water_at(g.w,lip)
			if not baseline:
				check((terminal_visible and terminal_water) or (not terminal_visible and not terminal_water and not g.gear.line.visible),"terminal wet view or hidden invalid body and line")
				if terminal_visible and previous.is_finite(): max_terminal_step=planar(model.global_position).distance_to(previous)
			break
		if is_instance_valid(g.landing.specimen):
			previous=planar(g.landing.specimen.global_position)
			if g.landing.specimen.visible:
				if previous_visible.is_finite():max_run_step=maxf(max_run_step,previous.distance_to(previous_visible))
				previous_visible=previous
				unsafe_visible=unsafe_visible or not WaterProjection.water_at(g.w,previous) or not WaterProjection.water_at(g.w,f.hook)
	if far_return:
		check(far_seen,"actual native fish ran at least 6m beyond the cast before winding back")
		if not baseline:check(not unsafe_visible and max_run_step<=WaterProjection.MAX_VISUAL_STEP+.001,"far return visible body and lip safe with bounded steps")
		print("FAR_RETURN baseline=",baseline," peak_radial=",peak_radial," peak_line=",peak_line," result=",t.result," max_visible_step=",max_run_step)
	check(t.result=="landed" and f.phase=="fight" and lip.is_finite(),"actual native terminal remains pending after first blocked moor")
	if f.phase!="fight" or t.result!="landed":return
	# Actually capsule-tested, supported step along the pier before retry.
	var before:Vector3=g.p.global_position
	f.bank_at=before+Vector3.RIGHT
	f.in_reach=false
	var stepped:=Land.step_to_edge(f,g.p,.15,Vector3.RIGHT)
	check(stepped and planar(g.p.global_position).distance_to(planar(before))>.1,"supported legal pier step before retry")
	var time:float=t.time
	f.tick(DT,g.p,g.gear.tip.global_position,g.w)
	check(f.phase=="land" and t.time==time,"restored actual water moors terminal without re-advancing core")
	var bank:Vector3=f.bank_at
	var gap:float=f.gap
	var reachable:bool=f.in_reach
	var landed:=Land.finish(f,g.p,g.w)
	check(landed,"actual bank controller completes pending native catch")
	print("TERMINAL_RETRY baseline=",baseline," first=",first," lip=",lip," move=",planar(g.p.global_position).distance_to(planar(before)),
		" bank=",bank," gap=",gap," reachable=",reachable," landed=",landed," terminal_visible=",terminal_visible," terminal_water=",terminal_water," max_terminal_step=",max_terminal_step)
	if not baseline:check(max_terminal_step<=WaterProjection.MAX_VISUAL_STEP+.001,"terminal return no large visible jump")

## Independently calculate the old terminal center from the actual core
## frame, not Angling.bob/hook or its saved canonical side channel.
func terminal_reference(f,player,t)->Vector3:
	var feet:Vector3=player.global_position
	var forward:=planar(f.target-f.start).normalized()
	var side:=forward.cross(Vector3.UP)
	var moved:Vector3=feet-f.start
	var out:float=t.fy-moved.dot(forward)
	var raw:Vector3=forward*out+side*(t.fx-moved.dot(side))
	var near:=maxf(f._tug_cast_m,4.0)
	if out>near: raw*=minf(near+.35*(out-near),near*1.6)/out
	if raw.length()<f._bank_m:raw=raw.normalized()*f._bank_m
	return planar(feet+raw)

## Independent geometric bank oracle: probe the actual map bed and raycast
## with the physical bank distances. Do not call Angling._moor/_to_bank
## or _water_along; the candidate must not supply its own expected bank.
func reference_open_distance(f,player,world,origin:Vector3,dir:Vector3,maximum:float)->float:
	var d:float=f.BANK_M
	var eye:float=player.eye.global_position.y
	var space:PhysicsDirectSpaceState3D=player.get_world_3d().direct_space_state
	while d<maximum:
		var at:=origin+dir*d
		if world.height(at.x,at.z)<=-.08:
			var query:=PhysicsRayQueryParameters3D.create(Vector3(at.x,eye+.4,at.z),Vector3(at.x,-.02,at.z))
			if space.intersect_ray(query).is_empty():return d
		d+=.15
	return -1.0

func reference_bank(f,player,world,anchor:Vector3)->Vector3:
	var feet:Vector3=player.global_position
	if f._bank_m>=f.BANK_SCAN_M:
		return planar(f.start+planar(f.target-f.start).normalized()*f._bank_m)
	var forward:=planar(anchor-feet).normalized()
	if forward.is_zero_approx():forward=planar(f.target-f.start).normalized()
	var dir:=forward
	var distance:=reference_open_distance(f,player,world,feet,dir,f.BANK_SCAN_M)
	if distance<0.0 or distance>f.NET_REACH:
		for degrees in [-30.,30.,-60.,60.,-90.,90.]:
			var aside:=forward.rotated(Vector3.UP,deg_to_rad(degrees))
			var side_distance:=reference_open_distance(f,player,world,feet,aside,f.NET_REACH+.001)
			if side_distance<0.0:continue
			var edge:=feet+aside*side_distance
			var toward:=planar(anchor-edge).normalized()
			if reference_open_distance(f,player,world,edge,toward,f.BANK_M+.001)<0.0:continue
			if distance<0.0 or side_distance<distance:
				distance=side_distance
				dir=aside
	return planar(feet+dir*distance) if distance>=0.0 else Vector3.INF

func direct_terminal_anchor()->void:
	# The preceding real 100m run may now actually break the rated leader.
	# Fresh tackle is needed for this independent bank-anchor experiment.
	if g.f.RustTug.rated_available():
		g.f.equipment.renew(g.camp.hand)
	check(force_giant(.5,6 if g.f.RustTug.rated_available() else 4,"crucian_carp",35),"canonical anchor: actual native small fish")
	if not g.f.native_fight():return
	var f=g.f
	var t=f.tug
	# Test-only seed of an independently wet, *held* visible cache on a
	# different bearing. The native solver, cast and bank stay untouched.
	# This makes the projected point demonstrably different from the old
	# center at the exact terminal tick, rather than both paths coinciding.
	var wet:=Vector3.INF
	for side in [8.0,-8.0,12.0,-12.0]:
		var at:=planar(f.target)+Vector3(side,0,0)
		if WaterProjection.water_at(g.w,at):
			wet=at
			break
	check(wet.is_finite(),"canonical anchor: held projection seed is actual wet map point")
	if not wet.is_finite():f.cancel();return
	var projected_before:=Vector3.INF
	var projected_hook:=Vector3.INF
	var divergence:=0.0
	for i in 4800:
		var visual=f._tug_visual
		var seeded:bool=visual.completed and visual.has_surface
		if seeded:visual._last_safe=wet
		f.held=true
		f.pulling=false
		f.tick(DT,g.p,g.gear.tip.global_position,g.w)
		if f.phase!="fight":break
		if seeded and visual.has_surface:
			projected_before=planar(f.bob)
			projected_hook=planar(f.hook)
			divergence=projected_before.distance_to(terminal_reference(f,g.p,t))
		g.gear.update_gear(f,DT)
	check(f.phase=="land" and t.result=="landed","canonical anchor: actual first native terminal transitions directly to land")
	if f.phase!="land" or t.result!="landed":f.cancel();return
	var canonical:=terminal_reference(f,g.p,t)
	var expected_bank:=reference_bank(f,g.p,g.w,canonical)
	var expected_gap:=canonical.distance_to(expected_bank)
	var projected_bank:=reference_bank(f,g.p,g.w,projected_before) if projected_before.is_finite() else Vector3.INF
	var projected_gap:=projected_before.distance_to(projected_bank) if projected_bank.is_finite() else INF
	check(projected_before.is_finite() and projected_before.distance_to(projected_hook)<.0001 and divergence>1.0,
		"canonical anchor: projection was ON and live bob/hook demonstrably differ from canonical center")
	check(planar(f._tug_legacy_bob).distance_to(canonical)<.0001,"canonical anchor: stored legacy center equals independently derived final core frame")
	check(expected_bank.is_finite() and projected_bank.is_finite() and expected_bank.distance_to(projected_bank)>.05 and absf(expected_gap-projected_gap)>1.0,
		"canonical anchor: projected input would choose a different bank AND gap")
	check(f.bank_at.distance_to(expected_bank)<.0001,"canonical anchor: actual bank_at is the canonical-reference bank")
	check(absf(f.gap-expected_gap)<.0001,"canonical anchor: actual gap is from canonical center, not projected bob/hook")
	print("CANONICAL_TERMINAL canonical=",canonical," legacy=",planar(f._tug_legacy_bob)," live_projected_bob=",projected_before,
		" live_projected_hook=",projected_hook," expected_bank=",expected_bank," expected_gap=",expected_gap,
		" projected_bank=",projected_bank," projected_gap=",projected_gap," actual_bank=",f.bank_at," actual_gap=",f.gap)
	f.cancel()

func ring_route()->void:
	check(force_giant(),"actual Lake ring fixture has native fish")
	if not g.f.native_fight(): return
	g.ring_time=.6
	g._physics_process(DT)
	var model:Node3D=g.landing.specimen
	var accepted:bool=is_instance_valid(model) and model.visible and g.f.phase=="fight"
	check(accepted,"actual Lake periodic ring has visible native model")
	if accepted:
		check(planar(g.ring_at).distance_to(planar(model.global_position))<.0001 and planar(g.f.bob).distance_to(planar(g.ring_at))<.0001
			and g.f.hook.distance_to(model.to_global(Vector3(.47,0,0)))<.0001 and g.ring_time==0.0,
			"actual ring and body center identical horizontally, line at real mouth")
		var at:Vector3=g.ring_at
		g._physics_process(DT)
		check(g.ring_at==at and absf(g.ring_time-DT)<.0001,"periodic ring does not fire again next tick")
	g.f.cancel()

func run():
	if OS.get_cmdline_user_args().has("--synthetic-only"):
		synthetic()
		print("TUG_WATER_SYNTHETIC checks=",checks," failures=",failures)
		quit(1 if failures else 0)
		return
	var baseline:=OS.get_cmdline_user_args().has("--baseline")
	var folder:=DirAccess.create_temp("tug-water-XXXXXX")
	g=load("res://Lake.tscn").instantiate()
	g.save_path=folder.get_current_dir().path_join("save.json")
	g.aquarium_save_path=folder.get_current_dir().path_join("decor.json")
	g._shop_profile_dir=folder.get_current_dir()
	root.add_child(g)
	await process_frame
	g.menu("play");g.pointer.mode="drag"
	g.p.position=Vector3(0,g.p.position.y,24.5)
	for i in 20:await physics_frame
	g.set_physics_process(false)
	g._landed_once=true
	if OS.get_cmdline_user_args().has("--ring-only") or OS.get_cmdline_user_args().has("--retry-only") or OS.get_cmdline_user_args().has("--anchor-only"):
		if OS.get_cmdline_user_args().has("--anchor-only"):direct_terminal_anchor()
		elif OS.get_cmdline_user_args().has("--retry-only"):terminal_retry(baseline,OS.get_cmdline_user_args().has("--far-return"))
		else:ring_route()
		print("TUG_WATER_FOCUSED_TRIAL checks=",checks," failures=",failures)
		g.queue_free()
		await process_frame
		quit(1 if failures else 0)
		return
	if not baseline:
		synthetic()
		report_map("sanbit",g.w,planar(g.p.global_position),Vector3.FORWARD)
	real_fight(baseline)
	if not baseline:
		direct_terminal_anchor()
		check(g.travel("open_sea"),"actual open coast travel")
		report_map("open sea",g.w,planar(g.p.global_position),planar(-g.p.global_basis.z).normalized())
		check(g.travel("jeju_rocks"),"actual rocky coast travel")
		var feet:=planar(g.p.global_position)
		var direction:=planar(-g.p.global_basis.z).normalized()
		if not safe_anchor(g.w,feet,direction).is_finite():
			direction=direction.rotated(Vector3.UP,.40)
		report_map("Jeju",g.w,feet,direction)
		real_rock(g.w,feet)
	print("TUG_WATER_TRIAL checks=",checks," failures=",failures," baseline=",baseline)
	g.queue_free()
	await process_frame
	await process_frame
	quit(0 if failures==0 else 1)
