extends RefCounted
## Perspective only. Never read or advance the fight's solver here. The live
## horizontal fish vector determines the bearing; contiguous sampled water
## along it bounds the displayed radius, not line length or landing reach.
const MAX_WATER_M:=120.0
const STEP_M:=.25
const REFINE_STEPS:=6
const REFRESH_TICKS:=8
const SCAN_PROBE_CAP:=24
# Leave room for endpoint/path checks in the .3ms per-tick target.
# A single engine predicate or scheduling preemption cannot be interrupted.
const SCAN_BUDGET_US:=210
const SCAN_FIND:=0
const SCAN_REFINE_FIRST:=1
const SCAN_REFINE_FAR:=2
const STANCE_M:=.35
const BEARING_EDGE_M:=.65
const VISUAL_MPS:=12.0
const MAX_VISUAL_STEP:=.75
const EPS:=.0001

var _world_id:=0
var _origin:=Vector3.ZERO
var _bearing:=Vector3.FORWARD
var _first:=-1.0
var _far:=-1.0
var _age:=REFRESH_TICKS
var completed:=false
var _scan_active:=false
var _scan_pending:=false
var _scan_origin:=Vector3.ZERO
var _scan_bearing:=Vector3.FORWARD
var _scan_distance:=0.0
var _scan_first:=-1.0
var _scan_far:=-1.0
var _scan_phase:=SCAN_FIND
var _ref_valid:=0.0
var _ref_invalid:=0.0
var _ref_steps:=0
var scan_completions:=0
var last_scan_probes:=0
var last_scan_us:=0
var _last_safe:=Vector3.INF
var _last_raw:=Vector3.INF
var has_surface:=false
# Cheap scalar diagnostics for the isolated performance/geometry trial.
var samples:=0
var scans:=0

func reset()->void:
	_world_id=0
	_origin=Vector3.ZERO
	_bearing=Vector3.FORWARD
	_first=-1.0
	_far=-1.0
	_age=REFRESH_TICKS
	completed=false
	_scan_active=false
	_scan_pending=false
	_scan_origin=Vector3.ZERO
	_scan_bearing=Vector3.FORWARD
	_scan_distance=0.0
	_scan_first=-1.0
	_scan_far=-1.0
	_scan_phase=SCAN_FIND
	_ref_valid=0.0
	_ref_invalid=0.0
	_ref_steps=0
	scan_completions=0
	last_scan_probes=0
	last_scan_us=0
	_last_safe=Vector3.INF
	_last_raw=Vector3.INF
	has_surface=false
	samples=0
	scans=0

static func usable_world(world)->bool:
	return world is Object and is_instance_valid(world) and world.has_method('height') and world.has_method('cast_blocked')

## The same horizontal placement contract as accepted casts.
static func water_at(world,point:Vector3)->bool:
	return usable_world(world) and _known_water(world,point)

static func _known_water(world,point:Vector3)->bool:
	if not point.is_finite(): return false
	var sample:Variant=world.height(point.x,point.z)
	if typeof(sample)!=TYPE_FLOAT and typeof(sample)!=TYPE_INT: return false
	var bed:=float(sample)
	if not is_finite(bed) or bed>-.12: return false
	var blocked:Variant=world.cast_blocked(Vector3(point.x,0,point.z))
	return typeof(blocked)==TYPE_BOOL and not blocked

func _probe(world,point:Vector3)->bool:
	samples+=1
	return _known_water(world,point)

## A bounded visual step must not cross a sampled obstruction even when
## both endpoints are wet. Maximum spacing on a .75m step is .1875m.
func _step_safe(world,a:Vector3,b:Vector3)->bool:
	var length:=a.distance_to(b)
	if length<=.05: return true
	if not _probe(world,a.lerp(b,.5)): return false
	if length>.25:
		return _probe(world,a.lerp(b,.25)) and _probe(world,a.lerp(b,.75))
	return true

## One scalar scan state per fight. Each slice performs at most 24
## probes (including boundary refinement) and stops before its soft
## monotonic time budget when possible. A moving ray is coalesced: the
## active locked ray completes, then the newest ray starts, never
## discarding partial progress each time the player/bearing moves.
func _start_scan(from:Vector3,bearing:Vector3)->void:
	scans+=1
	_scan_active=true
	_scan_pending=false
	_scan_origin=from
	_scan_bearing=bearing
	_scan_distance=0.0
	_scan_first=-1.0
	_scan_far=-1.0
	_scan_phase=SCAN_FIND

func _finish_scan()->void:
	_origin=_scan_origin
	_bearing=_scan_bearing
	_first=_scan_first
	_far=_scan_far
	_age=0
	_scan_active=false
	completed=true
	scan_completions+=1

func _begin_refine(phase:int,valid:float,invalid:float)->void:
	_scan_phase=phase
	_ref_valid=valid
	_ref_invalid=invalid
	_ref_steps=0

func _scan_one(world)->void:
	if _scan_phase!=SCAN_FIND:
		var mid:=(_ref_valid+_ref_invalid)*.5
		if _probe(world,_scan_origin+_scan_bearing*mid): _ref_valid=mid
		else: _ref_invalid=mid
		_ref_steps+=1
		if _ref_steps>=REFINE_STEPS:
			if _scan_phase==SCAN_REFINE_FIRST:
				_scan_first=_ref_valid
				_scan_phase=SCAN_FIND
			else:
				_scan_far=_ref_valid
				_finish_scan()
		return
	if _scan_distance>MAX_WATER_M:
		_finish_scan()
		return
	var d:=_scan_distance
	_scan_distance+=STEP_M
	# Skip initial dry shore, then stop at the FIRST sampled invalid
	# point. .25m resolves typical .5m dry cells, not arbitrary grazes.
	if _probe(world,_scan_origin+_scan_bearing*d):
		if _scan_first<0.0:
			_scan_first=d
			_scan_far=d
			if d>0.0: _begin_refine(SCAN_REFINE_FIRST,d,d-STEP_M)
		else: _scan_far=d
	elif _scan_first>=0.0:
		# This known blocker constrains W immediately, even before its
		# final bisection completes on this or a subsequent tick.
		_begin_refine(SCAN_REFINE_FAR,_scan_far,d)

func _scan_slice(world)->void:
	last_scan_probes=0
	last_scan_us=0
	if not _scan_active:return
	var started:=Time.get_ticks_usec()
	var before:=samples
	while _scan_active and samples-before<SCAN_PROBE_CAP:
		if samples>before and Time.get_ticks_usec()-started>=SCAN_BUDGET_US:break
		_scan_one(world)
	last_scan_probes=samples-before
	last_scan_us=Time.get_ticks_usec()-started

func _changed_ray(from:Vector3,bearing:Vector3,origin:Vector3,axis:Vector3,extent:float)->bool:
	return from.distance_squared_to(origin)>STANCE_M*STANCE_M or bearing.distance_to(axis)*extent>BEARING_EDGE_M

## Radial compression has unit derivative at the cast's near threshold.
## Narrow reaches retain the previous longitudinal squeeze, but the actual
## point is subsequently bounded by this ray's sampled valid interval.
static func radius_at(radial:float,out:float,near:float,water:float)->float:
	if radial<=near: return radial
	var room:=.9*water-near
	if room>=.2*near:
		return near+room*(1.0-exp(-(radial-near)/room))
	return legacy_radius(radial,out,near)

static func legacy_radius(radial:float,out:float,near:float)->float:
	var squeeze:=1.0 if out<=near else minf(near+.35*(out-near),near*1.6)/out
	return radial*squeeze

func _candidate(from:Vector3,bearing:Vector3,radial:float,out:float,near:float,bank:float)->Vector3:
	if not completed or _first<0.0:return Vector3.INF
	var first:=_first
	var far:=_far
	# A newly observed interior blocker is already known. Conservatively
	# shorten the previous completed W without waiting for full refinement.
	if _scan_active and _scan_phase==SCAN_REFINE_FAR:
		first=_scan_first
		far=minf(far,_scan_far)
	if far<first:return Vector3.INF
	var draw:=maxf(bank,radius_at(radial,out,near,far))
	return from+bearing*clampf(draw,first,far)

## Last safe center is updated after Landing's existing clearance/avoidance
## only if that actual displayed center is still valid water in this world.
func accept_displayed(world,point:Vector3)->void:
	if usable_world(world) and world.get_instance_id()==_world_id and water_at(world,point):
		_last_safe=Vector3(point.x,0,point.z)

func project(world,feet:Vector3,raw:Vector3,out:float,near:float,bank:float,anchor:Vector3,dt:float)->Vector3:
	last_scan_probes=0
	last_scan_us=0
	var world_ok:=usable_world(world)
	var id:int=world.get_instance_id() if world_ok else 0
	if id!=_world_id:
		reset()
		_world_id=id
	var from:=Vector3(feet.x,0,feet.z)
	raw.y=0.0
	var radial:=raw.length()
	if not from.is_finite() or not raw.is_finite() or not is_finite(radial):
		has_surface=false
		return _last_safe if _last_safe.is_finite() else (anchor if anchor.is_finite() else Vector3.ZERO)
	near=maxf(4.0,near) if is_finite(near) else 4.0
	out=out if is_finite(out) else radial
	bank=maxf(0.0,bank) if is_finite(bank) else 0.0
	var bearing:=raw/radial if radial>EPS else (_scan_bearing if _scan_active else _bearing)
	if radial<=EPS and _last_raw==Vector3.INF and anchor.is_finite():
		var to_anchor:=Vector3(anchor.x-from.x,0,anchor.z-from.z)
		if to_anchor.length_squared()>EPS*EPS: bearing=to_anchor.normalized()
	var legacy:=from+bearing*maxf(bank,legacy_radius(radial,out,near))
	if not world_ok:
		# No water evidence in geometry-less controller fixtures. Keep the
		# original finite projection, but never certify it as a water point.
		has_surface=false
		return legacy if legacy.is_finite() else from
	_age+=1
	var extent:=maxf(near,_far)
	if _scan_active:
		# Do not restart the in-flight ray on every small movement.
		if _changed_ray(from,bearing,_scan_origin,_scan_bearing,maxf(extent,_scan_far)):
			_scan_pending=true
	elif not completed or _scan_pending or _age>=REFRESH_TICKS or _changed_ray(from,bearing,_origin,_bearing,extent):
		_start_scan(from,bearing)
	_scan_slice(world)
	var wanted:=_candidate(from,bearing,radial,out,near,bank)
	# Always test the actual moving endpoint. A stale cached bound that
	# hits dry geometry queues the next ray instead of doing a full scan.
	var wanted_ok:=wanted.is_finite() and _probe(world,wanted)
	if wanted.is_finite() and not wanted_ok:
		_scan_pending=true
	var previous_ok:=_last_safe.is_finite() and _probe(world,_last_safe)
	if not wanted_ok:
		# Cold scan: keep the accepted, independently wet cast/body point
		# until W is complete; never extend along an uncertified prefix.
		# If no accepted point exists, only use a sampled known-valid first
		# point (also revalidated), or hide rather than draw on dry land.
		if previous_ok: wanted=_last_safe
		elif _probe(world,anchor): wanted=Vector3(anchor.x,0,anchor.z)
		elif _scan_first>=0.0:
			var certified:=_scan_origin+_scan_bearing*_scan_first
			if _probe(world,certified):wanted=certified
			else:
				has_surface=false
				return legacy
		else:
			has_surface=false
			return legacy
	# Normal radial motion is not eased. Limit only jumps greater than the
	# actual horizontal displacement (or a short visual step) on a changed
	# water boundary/bearing. Pick a bounded, re-validated next point, never
	# jump over a now-invalid segment while the previous point is still wet.
	var actual_at:=from+raw
	if previous_ok and _last_raw.is_finite():
		var step:=clampf(maxf(maxf(dt,0.0)*VISUAL_MPS,actual_at.distance_to(_last_raw)*1.25),.15,MAX_VISUAL_STEP)
		if wanted.distance_to(_last_safe)>step:
			wanted=_last_safe.move_toward(wanted,step)
			if not _probe(world,wanted): wanted=_last_safe
		if not _step_safe(world,_last_safe,wanted): wanted=_last_safe
	# A previously visible point may itself become dry. No valid segment
	# starts there, so hide this tick before reappearing at a verified wet
	# replacement, rather than visibly teleporting across the obstruction.
	var interrupted:=_last_safe.is_finite() and not previous_ok and wanted.distance_to(_last_safe)>MAX_VISUAL_STEP
	_last_raw=actual_at
	_last_safe=wanted
	has_surface=not interrupted
	return wanted
