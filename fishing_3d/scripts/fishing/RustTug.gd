extends 'res://scripts/fishing/TugFight.gd'
## Adapter only: use the same equipment ratings and presentation contract as TugFight.
## The inherited solver is never stepped. Coordinates here are (right, away, depth).
const RustTemperament := preload("res://scripts/fishing/RustTemperament.gd")
const LEGACY_SPECIES := RustTemperament.LEGACY_SPECIES
const ABI_VERSION := 3
const LEGACY_ABI := 2
const NATIVE_CLASS := &'RustFishingFight'
const GearStages := preload('res://scripts/fishing/GearStages.gd')
# The earlier v2 DLL is safe on its exact old path. A v3 DLL accepts the new
# independent gear stages. Unknown/v1 ABIs must fall back to Classic.
static func native_version() -> int:
	if not ClassDB.class_exists(NATIVE_CLASS) or not ClassDB.can_instantiate(NATIVE_CLASS): return 0
	if not ClassDB.class_has_method(NATIVE_CLASS,&'abi_version') or not ClassDB.class_has_method(NATIVE_CLASS,&'begin_v2'): return 0
	var probe:Variant=ClassDB.instantiate(NATIVE_CLASS)
	if probe==null: return 0
	var version:int=probe.abi_version()
	if version==ABI_VERSION: return version if ClassDB.class_has_method(NATIVE_CLASS,&'begin_v3') else 0
	return version if version==LEGACY_ABI else 0

static func available() -> bool:
	return native_version()!=0

static func rated_available() -> bool:
	return native_version()==ABI_VERSION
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
# ZERO explicitly retains the v2 API for existing direct callers.
var gear_stages:=Vector3i.ZERO
var main_limit_kgf:=0.0

## ABI3 starts with a straight 2.16 m rod at pitch .18, hand y=1.4.
## Wear scales stiffness, not initial rod length (fishing_core/src/rod.rs).
static func initial_line_m(at:Vector3)->float:
	return at.distance_to(Vector3(0,1.4,0)+Vector3(0,sin(.18),-cos(.18))*2.16)

## fray: strength the leader loses in a second at full load (Hooks.fray).
func begin_native(species:String, seed_value:int, feet:Vector2, fray:float, capacity:float, mass:float, speed:float, catalog_row:Dictionary={}, stages:=Vector3i.ZERO, require_rated:=false) -> bool:
	var version:=native_version()
	if version==0 or (require_rated and (version!=ABI_VERSION or not GearStages.valid(stages))): return false
	if not is_finite(capacity) or capacity<1.0 or capacity>1000.0 or not is_finite(mass) or mass<=0.0 or not is_finite(speed):
		return false
	core=ClassDB.instantiate(NATIVE_CLASS)
	if core==null or core.abi_version()!=version: return false
	if stages!=Vector3i.ZERO and not GearStages.valid(stages): core=null; return false
	gear_stages=stages if version==ABI_VERSION else Vector3i.ZERO
	main_limit_kgf=GearStages.line_kgf(gear_stages) if GearStages.valid(gear_stages) else line_limit*LINE_OVER
	# Preserve the exact original three profiles and their historical minimum
	# mass/force setup. Generic fish use the actual catalog weight, including
	# true small fish, and the same established thrust formula.
	if species not in LEGACY_SPECIES:
		weight=mass
		force=.15+1.1*pow(weight,.85)*(.8+.4*speed)
	_origin=feet
	stance=feet
	var at:=Vector3(-feet.x,-fz,feet.y-fy)
	if require_rated:
		var length:=initial_line_m(at)
		if not at.is_finite() or not is_finite(depth_max) or depth_max<.1 or depth_max>1000.0 or fz<=0.0 or fz>=depth_max or not is_finite(length) or length<.25 or length>capacity:
			core=null
			return false
	# One catalog-only preference mapping per strike, not per physics tick.
	var temperament:=RustTemperament.preferences(species,catalog_row,mass)
	var ratings:=Vector3(main_limit_kgf,line_limit,strain_load())
	var begun:bool=core.begin_v3(species,seed_value,weight,force,ratings,at,depth_max,drag_step,wear,fray,capacity,temperament,gear_stages) if GearStages.valid(gear_stages) else core.begin_v2(species,seed_value,weight,force,ratings,at,depth_max,drag_step,wear,fray,capacity,temperament)
	if not begun:
		core=null
		return false
	line=initial_line_m(at)
	capacity_m=capacity
	remaining_m=maxf(0.0,capacity_m-line)
	spool_bound=false
	broken_part=''
	return true

## The load that tires this fish at the full rate (kgf). Not a limit: the hook holds.
func strain_load() -> float:
	return GearStages.strain_kgf(weight) if GearStages.valid(gear_stages) else minf(5.0,1.3+.9*weight)

func drag() -> float:
	return GearStages.drag_kgf(drag_step,gear_stages,capacity_m,line) if GearStages.valid(gear_stages) else super.drag()

## What the tackle still holds, as a part of what it holds new.
func holds() -> float:
	if wear.size()!=7: return 1.0
	var line_share:=main_limit_kgf/maxf(line_limit,.001) if GearStages.valid(gear_stages) else LINE_OVER
	return clampf(minf(line_share*(1.0-wear[1]),1.0-wear[2]),0.0,1.0)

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
