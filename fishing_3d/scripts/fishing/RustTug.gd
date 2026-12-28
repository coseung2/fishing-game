extends 'res://scripts/fishing/TugFight.gd'
## Adapter only: use the same equipment ratings and presentation contract as TugFight.
## The inherited solver is never stepped. Coordinates here are (right, away, depth).
const RustTemperament := preload("res://scripts/fishing/RustTemperament.gd")
const LEGACY_SPECIES := RustTemperament.LEGACY_SPECIES
const ABI_VERSION := 2
const NATIVE_CLASS := &'RustFishingFight'
# An older installed DLL still has begin/advance, but not the new validated
# capacity/profile ABI. Never call its old method with the new argument list.
static func available() -> bool:
	if not ClassDB.class_exists(NATIVE_CLASS) or not ClassDB.can_instantiate(NATIVE_CLASS): return false
	if not ClassDB.class_has_method(NATIVE_CLASS,&'abi_version') or not ClassDB.class_has_method(NATIVE_CLASS,&'begin_v2'):
		return false
	var probe:Variant=ClassDB.instantiate(NATIVE_CLASS)
	return probe!=null and probe.abi_version()==ABI_VERSION
## The spool's line holds this much more than the leader tied to it.
const LINE_OVER:=1.12
var core
var wear:=PackedFloat64Array()
var curve:=PackedVector3Array()
var ratio:=0.0
var clicks:=0
var drag_notice:=0.0
var capacity_m:=0.0
var remaining_m:=0.0
var spool_bound:=false
var broken_part:=''
var _origin:=Vector2.ZERO

## fray: strength the leader loses in a second at full load (Hooks.fray).
func begin_native(species:String, seed_value:int, feet:Vector2, fray:float, capacity:float, mass:float, speed:float, catalog_row:Dictionary={}) -> bool:
	if not available(): return false
	if not is_finite(capacity) or capacity<1.0 or capacity>1000.0 or not is_finite(mass) or mass<=0.0 or not is_finite(speed):
		return false
	core=ClassDB.instantiate(NATIVE_CLASS)
	if core==null or core.abi_version()!=ABI_VERSION: return false
	# Preserve the exact original three profiles and their historical minimum
	# mass/force setup. Generic fish use the actual catalog weight, including
	# true small fish, and the same established thrust formula.
	if species not in LEGACY_SPECIES:
		weight=mass
		force=.15+1.1*pow(weight,.85)*(.8+.4*speed)
	_origin=feet
	stance=feet
	var at:=Vector3(-feet.x,-fz,feet.y-fy)
	# One catalog-only preference mapping per strike, not per physics tick.
	var temperament:=RustTemperament.preferences(species,catalog_row,mass)
	if not core.begin_v2(species,seed_value,weight,force,Vector3(line_limit*LINE_OVER,line_limit,strain_load()),at,depth_max,drag_step,wear,fray,capacity,temperament):
		core=null
		return false
	line=at.distance_to(Vector3(0,1.4,0)+Vector3(0,sin(.18),-cos(.18))*2.16)
	capacity_m=capacity
	remaining_m=maxf(0.0,capacity_m-line)
	spool_bound=false
	broken_part=''
	return true

## The load that tires this fish at the full rate (kgf). Not a limit: the hook holds.
func strain_load() -> float: return minf(5.0,1.3+.9*weight)

## What the tackle still holds, as a part of what it holds new.
func holds() -> float:
	return 1.0 if wear.size()!=7 else clampf(minf(LINE_OVER*(1.0-wear[1]),1.0-wear[2]),0.0,1.0)

func advance_native(dt:float, wind:bool, lift:bool, notches:int, yaw:float, opened:bool, feet:Vector2, wind_scale:float) -> bool:
	if core==null: return false
	var frame:Dictionary=core.advance(feet-_origin,yaw,wind,lift,notches,opened,wind_scale)
	if frame.is_empty() or not frame.has('capacity') or not frame.has('remaining') or not frame.has('spool_bound') or not frame.has('broken_part'):
		return false
	var pos:Vector3=frame.fish
	var motion:=Vector2(pos.x+_origin.x-fx,pos.y+_origin.y-fy)
	if motion.length_squared()>1e-8: heading=atan2(motion.x,motion.y)
	fx=pos.x+_origin.x
	fy=pos.y+_origin.y
	fz=pos.z
	stance=feet
	line=frame.line
	capacity_m=frame.capacity
	remaining_m=frame.remaining
	spool_bound=frame.spool_bound
	broken_part=frame.broken_part
	tension=frame.tension
	ratio=frame.ratio
	peak=maxf(peak,tension)
	drag_step=frame.drag
	drag_notice=1.2 if notches!=0 else maxf(0,drag_notice-dt)
	heat=frame.heat
	stamina=frame.stamina
	slack_time=frame.slack
	slip=frame.outgoing
	reel_rate=frame.incoming
	clicks=frame.clicks
	mode=frame.mode
	result=frame.result
	curve=frame.rod
	wear=frame.wear
	time+=dt
	return true
