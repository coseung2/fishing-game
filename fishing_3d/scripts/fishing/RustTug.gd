extends 'res://scripts/fishing/TugFight.gd'
## Adapter only: use the same equipment ratings and presentation contract as TugFight.
## The inherited solver is never stepped. Coordinates here are (right, away, depth).
const SUPPORTED := ['crucian_carp','mid_latitude_carp','largemouth_bass']
## The spool's line holds this much more than the leader tied to it.
const LINE_OVER:=1.12
var core
var wear:=PackedFloat64Array()
var curve:=PackedVector3Array()
var ratio:=0.0
var clicks:=0
var drag_notice:=0.0
var _origin:=Vector2.ZERO

## fray: strength the leader loses in a second at full load (Hooks.fray).
func begin_native(species:String, seed_value:int, feet:Vector2, fray:=0.0) -> bool:
	core=ClassDB.instantiate(&'RustFishingFight')
	_origin=feet
	stance=feet
	var at:=Vector3(-feet.x,-fz,feet.y-fy)
	if core==null or not core.begin(species,seed_value,weight,force,Vector3(line_limit*LINE_OVER,line_limit,strain_load()),at,depth_max,drag_step,wear,fray):
		return false
	line=at.distance_to(Vector3(0,1.4,0)+Vector3(0,sin(.18),-cos(.18))*2.16)
	return true

## The load that tires this fish at the full rate (kgf). Not a limit: the hook holds.
func strain_load() -> float: return minf(5.0,1.3+.9*weight)

## What the tackle still holds, as a part of what it holds new.
func holds() -> float:
	return 1.0 if wear.size()!=7 else clampf(minf(LINE_OVER*(1.0-wear[1]),1.0-wear[2]),0.0,1.0)

func advance_native(dt:float, wind:bool, lift:bool, notches:int, yaw:float, opened:bool, feet:Vector2, wind_scale:float) -> bool:
	var frame:Dictionary=core.advance(feet-_origin,yaw,wind,lift,notches,opened,wind_scale)
	if frame.is_empty(): return false
	var pos:Vector3=frame.fish
	var motion:=Vector2(pos.x+_origin.x-fx,pos.y+_origin.y-fy)
	if motion.length_squared()>1e-8: heading=atan2(motion.x,motion.y)
	fx=pos.x+_origin.x
	fy=pos.y+_origin.y
	fz=pos.z
	stance=feet
	line=frame.line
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
