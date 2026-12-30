extends Node
signal landed(index:int,length:float)
signal notice(text:String)
## A request was finished by the fish just taken.
signal request_done
## The hook is set: a bite has just become a fight, with this much line out.
## Emitted from click(), so it comes from input handling, not a physics tick.
signal struck(distance:float)
## The bail fell shut because the crank was turned on a lure.
signal latched
## Something that is no fish has come in on the hook (scripts/fishing/Bycatch.gd).
signal hauled(thing)
const SanbitCatchProfile=preload('res://scripts/data/SanbitCatchProfile.gd')
const SizeClass=preload('res://scripts/data/SizeClass.gd')
const CatchPressure=preload('res://scripts/fishing/CatchPressure.gd')
var model=preload('res://scripts/fishing/FightModel.gd').new()
var cover=preload('res://scripts/fishing/CoverRun.gd').new()
var catalog=JSON.parse_string(FileAccess.get_file_as_string('res://catalog.json'))
var state={}
var phase='idle':
	set(value):
		if value!='bite': _clear_troll_handoff()
		phase=value
var timer=0.0
var target=Vector3.ZERO
var start=Vector3.ZERO
var bob=Vector3.ZERO
var index=0
var hooked_cm=0.0
var appearance_seed := 0
var tech=preload('res://Technique.gd').new()
var beginner=true
var held=false
# The spinning bail is local tackle state, not a drag setting or a save field.
var bail_open:=false
const OPEN_BAIL_HINT='릴이 잠겨 있어요. V 키나 릴 버튼으로 풀고 던지세요'
# Keep B's last ordinary selection while the separate N option is equipped.
var minnow_equipped:=false
var pulling:=false
# Session setting, independent of drag and shared by lure and fight controls.
var wind_percent:=100
var wind_scale:=1.0
var speed_until_ms:=0

func adjust_wind(direction:int) -> void:
	wind_percent=clampi(wind_percent+direction*10,50,150)
	speed_until_ms=Time.get_ticks_msec()+1300

func _wind_rate(player) -> float:
	var fast:bool=held and not bail_open and not player.wait_for_keys and Input.is_physical_key_pressed(KEY_SHIFT)
	return wind_percent*.01*(1.8 if fast else 1.0)

var stance:=Vector3.ZERO
var cast_yaw:=0.0
var span_m:=0.0
var hook:=Vector3.ZERO
var line_delta:=0.0
var _last_eye:=Transform3D.IDENTITY
var bait=0
var baits=Baits.ORDER
const ShopCatalog=preload('res://scripts/shop/ShopCatalog.gd')
var _cast_resolver: Callable
var _managed_cast:=false
var _free_bait:=false
var _cast_loadout:=ShopCatalog.free_loadout()
var power=0.0
## Held with Shift, a cast winds up past the full swing: 1.0 is 100%.
const POWER_CAST := 1.3
## Seconds of holding the cast to wind up to full power.
const CHARGE_S := 1.35
var power_cast:=false
func power_limit() -> float: return POWER_CAST if power_cast else 1.0
var initial=0.0
const TugFight=preload('res://scripts/fishing/TugFight.gd')
const TugGauge=preload('res://scripts/fishing/TugGauge.gd')
## Opt-in experiment: a continuous tug of war instead of the timed fight.
## Off by default; on with the user argument --tug-fight (after "--" or
## "++" on the command line) or when a tool or test sets it. While it is on,
## a bite is struck the same way whenever it is pressed, the left button
## reels and raises the rod, the right button lifts the rod, the wheel sets
## the drag, and only the bottom gauge (TugGauge) is drawn during the fight.
var tug_mode:=false
## The fight now on in tug mode (TugFight), or null.
var tug=null
const RustTug=preload('res://scripts/fishing/RustTug.gd')
const GearStages=preload('res://scripts/fishing/GearStages.gd')
# Runtime fallback grades for free/legacy fixtures; ordinary play uses Purse.
var _gear_stages:=Vector3i.ONE
var _gear_explicit:=false
# Frozen only once a physical cast is accepted; Camp carries it with the rod.
var _cast_gear_stages:=Vector3i.ZERO
var _cast_rated_drag:=-1


# A real stern-holder take, handed over after Camp cancels/restores the
# hand. Never a general cast property and never copied by OF_THE_ROD.
const TROLL_NATIVE_SPECIES := ['chamdarangeo','dotsaechi']
var _troll_handoff:Dictionary={}

func _clear_troll_handoff()->void:
	_troll_handoff={}

# These are the accepted cast's original values, not another shop request.
static func _troll_snapshot_valid(snapshot:Dictionary)->bool:
	var stages:Variant=snapshot.get('gear_stages')
	var step:Variant=snapshot.get('rated_drag')
	var size:Variant=snapshot.get('hook_size')
	var loadout:Variant=snapshot.get('loadout')
	if not stages is Vector3i or not GearStages.valid(stages) or not step is int or step<0 or step>20:
		return false
	if not size is int or not Hooks.valid(size) or not loadout is Dictionary:
		return false
	var line:Variant=loadout.get('line')
	var food:Variant=loadout.get('bait')
	if not line is String or not food is String or not ShopCatalog.valid_line(line) or not ShopCatalog.valid_bait(food):
		return false
	return loadout==ShopCatalog.loadout(food,line)

func _troll_mount_snapshot()->Dictionary:
	# A cast already accepted by the hand keeps its original gear even if
	# the shared selection changes; it never asks the resolver twice.
	if rig!='lure' or not casts_lure() or hand_slot()<0 or hand_slot()>=3:
		return {}
	var snapshot:Dictionary={}
	if phase in ['wait','bite'] and spin!=null and _native_hand_cast and _cast_rig=='lure' and _spot_place=='open_sea':
		snapshot={'gear_stages':_cast_gear_stages,'rated_drag':_cast_rated_drag,'loadout':_cast_loadout.duplicate(true),'hook_size':hook_size}
	elif phase=='idle':
		# An idle mount has not paid for a physical cast. Only ordinary free
		# tackle can supply a snapshot without asking the wallet to cast.
		var host:=get_parent()
		if _cast_resolver.is_valid() or (host!=null and host.has_method('_uses_ordinary_bait') and not host.call('_uses_ordinary_bait')):
			return {}
		if not Hooks.valid(hook_size) or not has_hook(hook_size) or not equipment.broken(hand_slot()).is_empty():
			return {}
		var stages:=effective_gear_stages()
		if not GearStages.valid(stages) or (purse!=null and (purse.locked or (purse.gear_enabled and not purse.owns_gear(stages)))):
			return {}
		var step:=_rated_drag if _rated_drag_hook==hook_size and _rated_drag_gear==stages else GearStages.initial_step(stages,hook_size,Hooks.LEADER[hook_size])
		snapshot={'gear_stages':stages,'rated_drag':step,'loadout':ShopCatalog.free_loadout(),'hook_size':hook_size}
	return snapshot if _troll_snapshot_valid(snapshot) else {}

# Validated after Camp's cancel and restore, before the accepted strike.
# The native route may use this copy once; all Classic paths are unchanged.
func _troll_native_context(world)->Dictionary:
	var proof:=_troll_handoff
	if proof.is_empty() or phase!='bite' or spin!=null or rig!='lure' or _cast_rig!='lure' or not _troll_snapshot_valid(proof):
		return {}
	if world==null or str(world.get('place_id'))!='open_sea' or proof.get('place_id')!='open_sea' or world.get_instance_id()!=proof.get('world_id'):
		return {}
	# Gear may be found broken after a valid mount. Keep the identity and
	# snapshot so an otherwise eligible native strike can refuse it, not
	# silently fall back to the Classic fight.
	if hand_slot()<0 or hand_slot()>=3 or hand_slot()!=proof.get('slot') or index!=proof.get('index') or hook_size!=proof.hook_size:
		return {}
	if proof.get('species_id') not in TROLL_NATIVE_SPECIES or not catalog is Array or index<0 or index>=catalog.size() or not catalog[index] is Dictionary or str(catalog[index].get('species_id',''))!=proof.get('species_id'):
		return {}
	if troll_boil!=proof.get('bite_boil') or timer<0.0 or timer>strike_window().y or not world.has_method('sea_at'):
		return {}
	var sea:Vector2=world.sea_at(target.x,target.z)
	if not sea.is_finite() or not proof.get('sea_at') is Vector2 or sea.distance_to(proof.sea_at)>.10:
		return {}
	for key:String in ['lure_depth_m','water_depth_m']:
		var depth:Variant=proof.get(key)
		if not depth is float or not is_finite(depth) or depth<=0.0: return {}
	if proof.lure_depth_m>=proof.water_depth_m: return {}
	return proof.duplicate(true)

func _accept_troll_handoff(proof:Dictionary,world)->void:
	_clear_troll_handoff()
	_troll_handoff=proof.duplicate(true)
	if _troll_native_context(world).is_empty(): _clear_troll_handoff()

func effective_gear_stages() -> Vector3i:
	if purse!=null and purse.gear_enabled: return purse.gear_equipped
	return _gear_stages if _gear_explicit else GearStages.from_hook(hook_size)

## Equip owned shared grades only while the rod is idle.
func set_gear_stages(line_stage:int, rod_stage:int, reel_stage:int) -> bool:
	var chosen:=Vector3i(line_stage,rod_stage,reel_stage)
	if phase!='idle' or not GearStages.valid(chosen): return false
	if purse!=null:
		if not purse.set_gear(chosen): return false
		if _rated_drag_gear!=chosen: _reset_rated_drag()
		return true
	if _gear_explicit and _gear_stages==chosen: return true
	_gear_stages=chosen
	_gear_explicit=true
	_reset_rated_drag()
	return true

const TugWaterProjection=preload('res://scripts/fishing/TugWaterProjection.gd')
var _tug_visual:=TugWaterProjection.new()
var _tug_legacy_bob:=Vector3.INF
var _tug_near:=false
var rust_enabled:=false
var equipment:=preload('res://scripts/fishing/TackleWear.gd').new()
var wear_slot:=-1

func hand_slot() -> int:
	var host:=get_parent()
	return host.camp.hand if host!=null and host.get('camp')!=null else 0

## The other fights keep the leader's wear too, if the fish was too heavy for it; this many of the HUD's tension
## units make a whole leader (CatchPressure lays them out at the strike).
const LEADER_UNITS:=85.0
func save_wear() -> void:
	if wear_slot<0: return
	if tug is RustTug: equipment.record(wear_slot,tug.wear)
	elif state.get('scars',false) or state.get('broken_part','')=='leader':
		var parts:PackedFloat64Array=equipment.rows[wear_slot].duplicate()
		parts[2]=1.0 if state.get('broken_part','')=='leader' else clampf((float(state.leader_new)-float(state.leader))/LEADER_UNITS,parts[2],.99)
		equipment.record(wear_slot,parts)
	else:
		wear_slot=-1
		return
	if not equipment.flush(): notice.emit('채비 내구도 저장 실패 · 파일 확인 필요')
	wear_slot=-1


func native_fight() -> bool:
	return phase in ['fight','land'] and tug is RustTug

## This flag is deliberately not in Camp.OF_THE_ROD. A transferred/parked
## cast is restored through cancel(), and retains its established solver.
var _native_hand_cast:=false

func _legacy_native_route() -> bool:
	return _spot_place=='sanbit_reservoir' and _cast_rig in ['float','float_shallow','float_deep',Rigs.STRING.rig] \
		and catalog is Array and index>=0 and index<catalog.size() and catalog[index] is Dictionary \
		and catalog[index].get('species_id','') in RustTug.LEGACY_SPECIES

func _native_capacity_m() -> float:
	var value:Variant=_cast_loadout.get('line_capacity_m')
	if typeof(value) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(float(value)):
		return 0.0
	if float(value)<1.0 or float(value)>1000.0: return 0.0
	if not RustTug.rated_available(): return float(value)
	return GearStages.capacity_m(_cast_gear_stages if GearStages.valid(_cast_gear_stages) else effective_gear_stages(),float(value))

func _native_teaching() -> bool:
	var host:=get_parent()
	return bool(host.call('needs_lesson')) if host!=null and host.has_method('needs_lesson') else learning()

func _native_target(world=null) -> bool:
	if not rust_enabled or tug_mode or not _native_hand_cast or hand_slot()<0 or hands_full>0.0 or _tug_cast_m<=0.0:
		return false
	if Engine.physics_ticks_per_second!=60 or _native_capacity_m()<=0.0:
		return false
	if not catalog is Array or index<0 or index>=catalog.size() or not catalog[index] is Dictionary:
		return false
	var species:=str(catalog[index].get('species_id',''))
	if species.is_empty() or not strung.is_empty() or Rigs.strings(_cast_rig,_spot_place):
		return false
	var legacy:=_legacy_native_route()
	# Wakasagi outside Fuji was a single float in the original Sanbit native
	# scope; only that historical path is retained. New scope uses plain single rigs.
	if not legacy and _cast_rig not in ['float','float_shallow','float_deep','bottom']:
		return false
	# Keep the exact special leader/forest routes where their old rules apply.
	if Teeth.enabled_place(_spot_place) and (Teeth.toothed(species) or wire_fitted()):
		return false
	if species in cover.SPECIES and SizeClass.of(index,hooked_cm)>=SizeClass.BIG:
		if world!=null and world.has_method('cover_near'):
			if float(world.call('cover_near',target))<=cover.COVER_M+cover.EDGE: return false
		elif world==null and Teeth.enabled_place(_spot_place):
			return false
	# The old teaching assist is more generous than the newly expanded path.
	# Keep it only where the old route was Classic; the old three Sanbit fish
	# retain their historical native first-fish sequence.
	if not legacy and _native_teaching(): return false
	return RustTug.available()

## Only a genuine, unconsumed stern-holder bite can enter the rated offshore
## path. Validate the actual strike geometry before touching cast state; an
## ineligible route retains the original lure/Classic path.
func _native_troll_start(player,world)->Dictionary:
	if _troll_handoff.is_empty(): return {}
	if not rust_enabled or tug_mode or hands_full>0.0 or Engine.physics_ticks_per_second!=60 or not RustTug.rated_available(): return {}
	var proof:=_troll_native_context(world)
	if proof.is_empty() or proof.species_id not in TROLL_NATIVE_SPECIES or _native_teaching(): return {}
	if player==null or not player.global_position.is_finite() or not target.is_finite() or not is_zero_approx(target.y): return {}
	# The moving hull can reach a previously open lure before the strike.
	if not world.has_method('cast_blocked') or world.cast_blocked(target): return {}
	var eye:Vector3=player.eye.global_position
	if not eye.is_finite(): return {}
	var cast_m:=Vector2(target.x-eye.x,target.z-eye.z).length()
	if not is_finite(cast_m) or cast_m<=0.0: return {}
	var column:float=proof.water_depth_m
	var depth:float=proof.lure_depth_m
	if column<.1 or column>1000.0 or depth<=0.0 or depth>=column: return {}
	var loaded:Variant=proof.loadout.get('line_capacity_m')
	if typeof(loaded) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(float(loaded)) or float(loaded)<1.0 or float(loaded)>1000.0: return {}
	var capacity:=GearStages.capacity_m(proof.gear_stages,float(loaded))
	if not is_finite(capacity) or capacity<1.0 or capacity>1000.0: return {}
	var away:=Vector3(target.x-eye.x,0.0,target.z-eye.z).normalized()
	var offset:Vector3=player.global_position-eye
	var feet:=Vector2(offset.dot(away.cross(Vector3.UP)),offset.dot(away))
	var at:=Vector3(-feet.x,-depth,feet.y-cast_m)
	var length:=RustTug.initial_line_m(at)
	if not is_finite(length) or length<.25 or length>capacity: return {}
	proof.merge({'strike_eye':eye,'cast_m':cast_m,'capacity_m':capacity})
	return proof

## Seed of the next tug fight; -1 draws one.
var tug_seed:=-1
## Length of the next hooked fish in tug mode, for preview tools; 0 rolls it.
var tug_length_cm:=0.0
## The drag the reel is set to, kept from fight to fight.
# Keep legacy and rated click memories independent even when a rated
# angler switches to Classic/lure, another rod, or an older DLL.
var tug_drag:=TugFight.DRAG_DEFAULT
var _rated_drag:=TugFight.DRAG_DEFAULT
var _rated_drag_hook:=Hooks.DEFAULT
var _rated_drag_gear:=Vector3i.ONE

func _reset_rated_drag() -> void:
	_rated_drag_hook=hook_size
	_rated_drag_gear=effective_gear_stages()
	_rated_drag=GearStages.initial_step(_rated_drag_gear,hook_size,Hooks.LEADER[hook_size])

func _rated_drag_for(stages:Vector3i) -> int:
	if _rated_drag_hook!=hook_size or _rated_drag_gear!=stages:
		_rated_drag_hook=hook_size
		_rated_drag_gear=stages
		_rated_drag=GearStages.initial_step(stages,hook_size,Hooks.LEADER[hook_size])
	return _rated_drag
var _tug_wheel:=0
var _tug_gauge:Node=null
## Metres the cast went out, where the fight starts.
var _tug_cast_m:=0.0
const FRAYED:='목줄이 터졌어요. 이 바늘로는 버거운 놈이었어요 · U 장비'
const TUG_LOST:={'leader_break':'목줄이 끊어졌어요 · U 장비','equipment_worn':'채비 수명이 끝났어요 · U 장비','rod_break':'낚싯대가 부러졌어요 · U 장비','line_break':'원줄이 끊어졌어요 · U 장비',
	'slack_off':'줄이 느슨해져 놓쳤어요','spool_out':'스풀 줄이 다 풀렸어요'}

func _ready() -> void:
	_odd_dice.randomize()
	# A trial or a tool (run with --script) follows one fish from cast to net:
	# nothing else turns up in between unless it asks for that.
	by_chance=get_tree().get_script()==null
	var args:=OS.get_cmdline_user_args()
	rust_enabled=not args.has('--classic-fight') and (DisplayServer.get_name()!='headless' or args.has('--rust-fight'))
	if OS.get_cmdline_user_args().has('--tug-fight'):
		tug_mode=true
## Optional wallet adapter. Legacy callers still pick bait the old way and
## use the starter line. Only accepted launches may ask the wallet to spend.
func set_cast_resolver(resolver: Callable) -> void:
	_cast_resolver=resolver

func _resolve_cast_loadout() -> bool:
	_managed_cast=_cast_resolver.is_valid()
	_cast_loadout=ShopCatalog.free_loadout()
	if not _managed_cast:
		return true
	var decision: Variant=_cast_resolver.call()
	_free_bait=decision is Dictionary and decision.get('free_bait')==true
	if not decision is Dictionary:
		return true
	var allowed: Variant=decision.get('may_cast')
	if not allowed is bool:
		return true
	if not allowed:
		return false  # This is an explicit refused/replayed physical cast.
	var selected: Variant=decision.get('loadout')
	if selected is Dictionary:
		var bait_name: Variant=selected.get('bait')
		var line: Variant=selected.get('line')
		if bait_name is String and line is String and ShopCatalog.valid_bait(bait_name) and ShopCatalog.valid_line(line):
			# A premium bait selection alone is not proof of an actual debit.
			var debit: Variant=decision.get('shrimp_debited')
			if bait_name==ShopCatalog.SHRIMP and (decision.get('status')!='ok' or not debit is int or debit!=1):
				bait_name=ShopCatalog.WORM
			if selected.get('line_strength')==ShopCatalog.strength(line):
				_cast_loadout=ShopCatalog.loadout(bait_name,line)
	return true

## Relative odds per catalog row at the current place. Empty keeps every
## species at one share; a row past the end or at zero does not bite there.
var species_weights:=[]
## Named conditions for the next bite, such as time, weather or spot. The
## rig adds its own column on top. Empty, with the default rig, keeps the
## original draw. See BiteModel.
var bite_conditions:={}
const BiteModel=preload('res://scripts/fishing/BiteModel.gd')
const Rigs=preload('res://scripts/fishing/Rigs.gd')
const Baits:=preload('res://scripts/fishing/Baits.gd')
## The rig on the line. Z cycles it while idle; it is free and never saved.
var rig:=Rigs.DEFAULT
## 채비를 견지대로 바꾸기 전에 쓰던 채비. 견지를 거둘 때 이 채비로 돌아간다.
var _rig_before_gyeonji:=Rigs.DEFAULT
## What tells of a bite once this rod lies on its stand (BiteAlarm). X changes
## it on the rod in the hand; free and never saved, like the rig.
var alarm:='bell'
## This bite comes toward the angler and lets the line fall (LaidCast).
var drops:=false
## A fish that comes in with a weight leaves the line slack. Holding the button
## winds it up, 0 to 1, and the line coming tight sets the hook: a strike into
## slack would move nothing. Let go early, what is wound stays wound.
var taken_up:=0.0
const TAKE_UP_S:=.9
func weighed()->bool: return RigShape.kind(_cast_rig,_spot_place)==RigShape.WEIGHT
func slack_bite()->bool: return phase=='bite' and spin==null and drops and taken_up<1.0 and weighed()

const Hooked:=preload('res://scripts/fishing/Hooked.gd')
## A fish nobody struck may stay on the hook: the bite's clock when it was left,
## below zero for none, how much longer the hook holds it (s) and its own number.
var held_from:=-1.0
var held_for:=0.0
var held_own:=0.0
## Its own dice, so that the fish are drawn as they were without it.
var _hold_dice:=RandomNumberGenerator.new()
func on_the_hook()->bool: return phase=='bite' and spin==null and held_from>=0.0
## How hard that fish pulls now.
func held_tug()->float: return Hooked.tug(timer-held_from,held_own) if on_the_hook() else 0.0

## Line lying slack between the rod and the rig after a throw (m). Winding takes
## that up first: only a tight line moves the rig. With the bail shut the line
## also sinks and draws itself straighter.
const LOOSE_FLOAT:=.8
const LOOSE_WEIGHT:=1.3
const STRAIGHTENS:=.05
const LIES:=.3
var loose_line:=0.0
func taking_in()->bool: return phase=='wait' and spin==null and held and not bail_open and loose_line>0.0
## The same as a share, 0 tight to 1 as it fell.
func loose_share()->float: return clampf(loose_line/(LOOSE_WEIGHT if weighed() else LOOSE_FLOAT),0.0,1.0)
const LaidCast:=preload('res://scripts/fishing/LaidCast.gd')
const Spots=preload('res://scripts/fishing/Spots.gd')
const SightFish=preload('res://scripts/fishing/SightFish.gd')
const Styles=preload('res://scripts/fishing/Styles.gd')
const Groundbait=preload('res://scripts/fishing/Groundbait.gd')
const CatchLog=preload('res://scripts/records/CatchLog.gd')
const Requests=preload('res://scripts/records/Requests.gd')
## The angler's catch log (CatchLog), or null to keep none. Whoever owns the
## save folder sets it, so a test's catches never reach a player's log.
var catch_log=null
## The entry of the fish just landed, until the host logs it (log_landed).
var _landed_entry:={}
## The reservoir's household (HomeWater), or null, and the one of it on the
## line now ({} for any other fish).
const HomeWater:=preload('res://scripts/records/HomeWater.gd')
var home=null
var known:={}
## The bait this cast fishes with, fixed when the line lands.
var _cast_bait:=''
## Cache or lake session with dug worms (WormDig.Session), or null.
var worm_source=null
## Which dug bait this cast has reserved: '' none, 'whole' or 'fragment'.
var _dug_kind:=''
## Whether this cast's place reads spots (Spots), fixed when it is thrown.
var _cast_spotted:=false
const Feeding=preload('res://scripts/fishing/Feeding.gd')
const Tides=preload('res://scripts/fishing/Tides.gd')
## 노을 갯골에서 캔 갯지렁이(규칙은 WormDig, 통은 Session).
const WormDig:=preload('res://scripts/fishing/WormDig.gd')
## Who keeps which water here (Lake lays them out on arrival).
const Schools:=preload('res://scripts/fishing/Schools.gd')
var schools:=Schools.new()
## What feeds at the surface where the fish keep no place (Boils), null elsewhere.
const Boils:=preload('res://scripts/fishing/Boils.gd')
var boils:Boils=null
func read_sea(sea:Boils)->void:
	boils=sea
	if boils!=null: _bite_traits=Spots.merge_traits(_bite_traits,Boils.bite_traits())
var _bite_traits:=Spots.merge_traits(Spots.merge_traits(Spots.merge_traits(Spots.merge_traits(Rigs.bite_traits(),Spots.bite_traits()),Styles.bite_traits()),Feeding.bite_traits()),Tides.bite_traits())
## What the water is like where this cast lands (Spots), read when the cast
## is thrown. Empty at places without spots and in open water.
var spot_conditions:={}
## Only this cast's species multipliers. Camp reads the live school on pickup.
var _school_traits:={}
## Sight casting (Casimbu): the map's living fish and what this cast read at
## the splash. Null where the map offers no such feature.
var _sight_cast_state=null
var _sight_ahead_uid:=-1
var _sight_ahead_species:=''
var _sight_ahead_left:=0.0
var _sight_cast_alarm:=false
## The boil condition under a trolling lure when a fish took it (Camp.troll_boil):
## kept to the strike so a great-flock fish is measured where it was taken.
var troll_boil:={}
## Chummed water where bait keeps landing (Groundbait), one for the angler.
var ground=Groundbait.new()
## What the water gathered for this cast's wait (Groundbait), 0 to 1.
var gathered:=0.0
## Chum that runs with the tide (Chum), and what this cast met of it.
const Chum=preload('res://scripts/fishing/Chum.gd')
var chum=Chum.new()
var chum_read:={}

## Reads what earlier casts left here, then throws this one's own in after it.
func _chum_in(bait_name:String)->void:
	chum_read=chum.read(target)
	gathered=Chum.gathered(chum_read)
	if chum_read.get("kind", "")=="band" and float(chum_read.get("near", 0.0))>=1.0 and not chum_read.get("over", false):
		chum.synced.append(target)
	if bait_name!=Baits.CHUM_BAIT or not has_bait(bait_name): return
	chum.feed(target,Chum.at_feet(target,cast_from,reach_here(power)),chum_read)
	if purse==null: return
	purse.use(bait_name)
	_spent=bait_name
	if purse.left(bait_name)==0: notice.emit('%s 미끼를 다 썼어요' % Baits.WORDS[bait_name])
## The place this cast is fished at.
var _spot_place:=''
## The lure in the water (Spinning), null for every other rig and until it lands.
const Spinning=preload('res://scripts/fishing/Spinning.gd')
## A line being wound sets the hook this long after the take (s): time for it
## to be felt before the fight begins.
const TAKE_S:=.45
var spin=null
## What has just come up the line to the hand, for Lake to sound: a fish that
## knocked the lure (&'tap') or took it (&'take').
var felt:=StringName()
## The rig this cast actually fishes with, fixed when the line lands. It is
## the chosen rig unless a shop bait stood in for its lure, so the bite odds,
## the notice and the fight all describe the same tackle.
var _cast_rig:=Rigs.DEFAULT
## The hook on this rod (Hooks); free and never saved, like the rig.
const Hooks:=preload('res://scripts/fishing/Hooks.gd')
const Teeth:=preload('res://scripts/fishing/Teeth.gd')
var hook_size:=Hooks.DEFAULT
var _hooks_of:=0
var _tastes_of:=-1
var _wire_of:=-1
## How much of what lives where this cast landed takes this hook, 0 to 1.
var suits_hook:=1.0
## The smaller ones that came to the branched rig (Rigs.STRING) with the fish
## on the line, longest first: {cm, seed} each. Settled at the strike.
var strung: Array[Dictionary]=[]
## Their entries, waiting for the first to be logged (log_landed).
var _strung_entries: Array[Dictionary]=[]

## The hook this cast fishes with: the rod's own, or the branched rig's.
func hook_on()->int:
	return Rigs.STRING.hook if Rigs.strings(_cast_rig,_spot_place) else hook_size

## What the hook adds to the bite conditions. A lure wears its own. A cast that
## met no school leaves the first hook's bites as they were before hooks.
func _hook_condition(rig_id:String)->Dictionary:
	var size:int=Rigs.STRING.hook if Rigs.strings(rig_id,_spot_place) else hook_size
	if rig_id=='lure' or not catalog is Array or (size==Hooks.DEFAULT and spot_conditions.get('school','')!='here'):
		return {}
	if _hooks_of!=catalog.size():
		_hooks_of=catalog.size()
		_bite_traits=Spots.merge_traits(_bite_traits,Hooks.bite_traits(catalog))
	return {'hook':str(size)}

## Who cares for this bait (Baits), where the water has its schools.
func _taste_condition(bait_name:String,here:bool)->Dictionary:
	if not here or not catalog is Array or Baits._at(bait_name)<0: return {}
	if _tastes_of!=catalog.size():
		_tastes_of=catalog.size()
		_bite_traits=Spots.merge_traits(_bite_traits,Baits.bite_traits(catalog))
	return {'taste':bait_name}

## Whether each kind here takes each bait by its own share (Baits).
func _tells_baits()->bool:
	return not schools.stations.is_empty() or _spot_place in Baits.TOLD_AT

## The wire condition is only on maps whose teeth rule is enabled and while a
## wire leader is fitted; no other map's odds change. The trait table is
## merged once for the catalog, like the hook and taste tables.
func _wire_condition()->Dictionary:
	if not Teeth.enabled_place(_spot_place) or not wire_fitted() or not catalog is Array:
		return {}
	if _wire_of!=catalog.size():
		_wire_of=catalog.size()
		_bite_traits=Spots.merge_traits(_bite_traits,Teeth.bite_traits(catalog))
	return {'wire':'on'}

## The baits to be had at this place, by their place in `baits`.
func bait_count()->int:
	return Baits.EVERYWHERE if schools.stations.is_empty() and baits!=Baits.SEA else baits.size()

## What has been earned and bought (Purse), or null where everything is free.
var purse=null
## The bait this cast took from the purse; still on the hook when it was the last.
var _spent:=''

## Bait is counted only where each has its own takers; elsewhere it is free.
func counts_bait()->bool:
	return purse!=null and not schools.stations.is_empty()

## Whether this bait goes by the cast here. Krill and chum always do.
func counted(id:String)->bool:
	return purse!=null and id!=purse.FREE and (counts_bait() or id==Baits.CHUM_BAIT)

func has_bait(id:String)->bool:
	return not counted(id) or purse.has_bait(id) or (id==_spent and phase not in ['idle','charge','flight'])

func has_hook(size:int)->bool:
	return purse==null or purse.has_hook(size)

func has_wire()->bool:
	return purse!=null and purse.has_wire()

func wire_fitted()->bool:
	return purse!=null and purse.wire_fitted()

func set_wire(on:bool)->bool:
	if phase!='idle' or purse==null or not purse.has_wire(): return false
	return purse.set_wire(on)

## The bait B and N have chosen. One that this water or the purse does not
## have is a worm.
func chosen_bait()->String:
	var id:String=Baits.LIVE if minnow_equipped else (str(baits[bait]) if bait>=0 and bait<bait_count() else str(baits[0]))
	return id if has_bait(id) else str(baits[0])

## B: the next bait there is, or back from the live fish to the one before it.
func next_bait()->void:
	var from:=chosen_bait()
	var back:=minnow_equipped
	minnow_equipped=false
	if back and from!=chosen_bait(): return
	bait=baits.find(chosen_bait())
	for i in bait_count():
		bait=(bait+1)%bait_count()
		if has_bait(str(baits[bait])): return

## Another water has its own baits: the one that was on stays if it is had there.
func learn_baits(list:Array)->void:
	if list==baits: return
	bait=Baits.kept(baits,bait,list)
	baits=list

## Another hook and the leader that goes with it, with nothing in the water.
func set_hook(size:int)->bool:
	if phase!='idle' or not Hooks.valid(size) or not has_hook(size): return false
	hook_size=size
	tug_drag=mini(TugFight.DRAG_DEFAULT,Hooks.safe_drag(size))
	_reset_rated_drag()
	return true

## How readily each catalog row bites here and now on this bait, for telling
## the angler; nothing is drawn.
func odds_now(bait_name:String)->Array:
	# _bite_bait() settles the cast's rig; asking must not change it.
	var was:=_cast_rig
	var bite:=_bite_bait(bait_name)
	_cast_rig=was
	var conditions:=bite_conditions.duplicate()
	conditions.merge(_taste_condition(bite,_tells_baits()))
	conditions.merge(_wire_condition(),true)
	return _thin(BiteModel.odds(catalog,species_weights,bite,conditions,_bite_traits))

## Few bites are left of the kinds that are not about today (Schools).
func _thin(odds:Array)->Array:
	for i in odds.size():
		if odds[i]<=0.0: continue
		var pull: float=home.pull(str(catalog[i].species_id)) if home!=null and _spot_place==HomeWater.PLACE else 1.0
		if pull>1.0: odds[i]*=pull
		elif not schools.about(i,str(bite_conditions.get('time',''))): odds[i]*=Schools.AWAY
	return odds

func _species_pool(bait_name: String, rig_id: String='') -> Array:
	return BiteModel.pool(_species_odds(bait_name,rig_id,true))

## The weight of every catalog row for this cast; hooked leaves the hook out.
## with_wire=false asks what the odds would be without the wire condition, for
## the wait stretch (sum before / sum after).
func _species_odds(bait_name: String, rig_id: String, hooked: bool, with_wire: bool = true) -> Array:
	if rig_id.is_empty():
		rig_id=rig
	var conditions:=bite_conditions.duplicate()
	conditions.merge(spot_conditions,true)
	conditions.merge(Rigs.conditions(rig_id),true)
	# Shallow water is shallow at every depth, so no rig reaches a column there.
	if conditions.get('spot','')=='shallows':
		conditions.erase('column')
	conditions=Spots.with_rise_column(conditions)
	# Each place's own way of fishing (Styles) needs the column and spot together.
	var style:=Styles.condition(_spot_place,conditions)
	if not style.is_empty():
		conditions['style']=style
	if hooked:
		conditions.merge(_hook_condition(rig_id),true)
		conditions.merge(_taste_condition(bait_name,rig_id!='lure' and _tells_baits()),true)
	if with_wire:
		conditions.merge(_wire_condition(),true)
	var odds:Array=BiteModel.odds(catalog,species_weights,bait_name,conditions,_cast_traits())
	# A freshly dug ragworm is what gobies and mullet favour most (WormDig).
	if _dug_kind=='whole' and _spot_place==WormDig.PLACE and catalog is Array:
		for i in range(mini(odds.size(),catalog.size())):
			if float(odds[i])>0.0:
				odds[i]=float(odds[i])*WormDig.share_factor(str(catalog[i].get('species_id','')),_dug_kind)
	return _thin(Chum.weigh(odds,catalog,chum_read,conditions))

## Overlay only affected rows after hook, taste and wire rules have loaded.
## BiteModel still multiplies in condition order, before rounding the pool.
func _cast_traits()->Dictionary:
	if _school_traits.is_empty(): return _bite_traits
	var traits:=_bite_traits.duplicate()
	for id in _school_traits:
		var base:Dictionary=_bite_traits.get(id,{})
		traits[id]=base.merged(_school_traits[id],true)
	return traits

## How well hook and bait suit the fish about, 0 to 1: their odds against the
## odds were every one of them to take both gladly.
func _suits(odds:Array,bait_name:String,rig_id:String)->float:
	# A told taste stands in for the double share of a row's own baits.
	var judged:=_is_told(bait_name,rig_id)
	var free:=_species_odds('' if judged else bait_name,rig_id,false)
	var all:=0.0
	var fits:=0.0
	for i in odds.size():
		all+=float(free[i])
		fits+=float(odds[i])
	return clampf(fits/all,0.0,1.0) if all>0.0 else 1.0

## Whether this bait is told apart here (Baits).
func _is_told(bait_name:String,rig_id:String)->bool:
	return rig_id!='lure' and not _taste_condition(bait_name,_tells_baits()).is_empty()

## One species for this cast, or -1 when nothing at this place takes this
## bait and rig. Conditions only shift odds, so with none left the draw falls
## back to the place and bait alone before giving up.
func _draw_species(bait_name: String, rig_id: String='') -> int:
	if rig_id.is_empty():
		rig_id=rig
	suits_hook=1.0
	if not _hook_condition(rig_id).is_empty() or _is_told(bait_name,rig_id):
		# Drawn by the weights themselves: a pool of whole shares would lift the
		# one bite in a thousand far above its odds.
		var odds:=_species_odds(bait_name,rig_id,true)
		var fits:=0.0
		for weight in odds: fits+=float(weight)
		if fits>0.0:
			suits_hook=_suits(odds,bait_name,rig_id)
			var at:=randf()*fits
			for i in odds.size():
				at-=float(odds[i])
				if at<0.0: return i
	var choices:=_species_pool(bait_name,rig_id)
	if choices.is_empty():
		push_warning('BiteModel: no species for bait %s, rig %s; using place and bait only' % [bait_name,rig_id])
		choices=BiteModel.pool(BiteModel.odds(catalog,species_weights,bait_name))
	if choices.is_empty():
		push_warning('BiteModel: no species can bite here with bait %s' % bait_name)
		return -1
	return int(choices.pick_random())

## What the rig suits here is on its card of the tackle page (RigGuide). While
## a working shop hands out the bait, a rig with its own bait (the lure) is
## fished on the plain float (_bite_bait), and that is told as it is picked.
## 견지대처럼 자리와 장소를 가리는 채비는 Lake가 이 문으로 허락한다.
var rig_allowed: Callable

func set_rig(id: String) -> bool:
	if phase!='idle' or not Rigs.valid(id):
		return false
	if id=="gyeonji" and not (rig_allowed.is_valid() and rig_allowed.call(id)):
		return false
	if id!=rig and _guide_rig(id,str(Rigs.info(id).bait))!=id: notice.emit(SHOP_BAIT_ON_LURE)
	if id=="gyeonji" and rig!="gyeonji": _rig_before_gyeonji=rig
	rig=id
	return true

## 견지대를 거둔 뒤 돌아갈 채비(견지대로 바꾸기 전의 채비).
func restore_rig_before_gyeonji() -> void:
	if rig!="gyeonji": return
	var back:=_rig_before_gyeonji
	if back=="gyeonji" or not Rigs.valid(back): back=Rigs.DEFAULT
	rig=back
const SHOP_BAIT_ON_LURE:='상점 미끼라 이번에는 루어 대신 기본 찌로 낚아요'

## The rig the next cast will most likely be fished on, as _bite_bait picks it.
func _guide_rig(id: String, rig_bait: String) -> String:
	return Rigs.DEFAULT if _shop_bait_swaps(rig_bait) else id

## True when a working shop hands out the bait and the rig brings its own
## (rig_bait, read from Rigs.info by the caller; today the lure): that cast
## keeps the shop's bait and is fished on the plain float. The Z guide
## (_guide_rig) and the cast (_bite_bait) both ask this.
func _shop_bait_swaps(rig_bait: String) -> bool:
	return _managed_cast and not _free_bait and not rig_bait.is_empty()

## Whether what flies out is a lure: chosen, and not swapped for the float by
## the shop's bait. True to this cast from the moment its loadout is resolved.
func casts_lure() -> bool:
	return rig=='lure' and not (_managed_cast and not _free_bait)

## The bait the next cast will most likely fish with: the bait a working
## shop handed out on the last cast while it still decides, otherwise the
## bait B and N have chosen. The shop decides again when the line is thrown.
func _guide_bait() -> String:
	if _managed_cast and not _free_bait:
		return str(_cast_loadout.get('bait',''))
	return chosen_bait()

func cycle_rig() -> bool:
	return set_rig(Rigs.next(rig))

## Z opens the tackle page on the rig cell while nothing is thrown. Lake leaves
## Z unhandled, so this sees it only after Lake's own keys. K is kept for the
## weather switch (#75).
func _unhandled_input(e: InputEvent) -> void:
	var key:=e as InputEventKey
	if key==null or not key.pressed or key.echo:
		return
	if key.physical_keycode!=KEY_Z or key.ctrl_pressed or key.alt_pressed or key.meta_pressed:
		return
	var host:=get_parent()
	if host==null or host.get('screen')!='play' or phase not in ['idle','wait'] or (host.get('camp')!=null and host.camp.hand<0):
		return
	if host.open_gear(&"rig"):
		get_viewport().set_input_as_handled()

## The wheel sets the drag while a tug fight is on: up tightens, down
## loosens. Taken before the GUI, so a button under the cursor cannot eat it.
func _input(e: InputEvent) -> void:
	_tug_wheel_input(e)

func _tug_wheel_input(e: InputEvent) -> bool:
	var wheel:=e as InputEventMouseButton
	if wheel==null or not wheel.pressed or tug==null or phase!='fight':
		return false
	if wheel.button_index!=MOUSE_BUTTON_WHEEL_UP and wheel.button_index!=MOUSE_BUTTON_WHEEL_DOWN:
		return false
	var host:=get_parent()
	if host==null or host.get('screen')!='play':
		return false
	_tug_wheel+=1 if wheel.button_index==MOUSE_BUTTON_WHEEL_UP else -1
	get_viewport().set_input_as_handled()
	return true

## The bite bait for this cast, and the rig it is fished on. A lure rig
## replaces a free bait choice; a bait the shop handed out stays, so a paid
## bait is never spent unused, and that cast is fished on the plain float.
func _bite_bait(chosen: String) -> String:
	_cast_rig=rig
	chosen=Baits.on_hook(chosen)
	var rig_bait: String=Rigs.info(rig).bait
	if rig_bait.is_empty():
		return chosen
	if _shop_bait_swaps(rig_bait):
		_cast_rig=Rigs.DEFAULT
		return chosen
	return rig_bait

# Terrain-to-water estimate for the HUD, not rig depth or a fight input.
var cast_depth_m:=0.0
## How the tackle stands for the HUD: the pull and what it can still take, both
## in hundredths of what it holds new, so a fraying leader is seen to give way.
func strain_view()->Vector2:
	if tug is RustTug and phase!='land': return Vector2(tug.ratio,1.0)*tug.holds()*100.0
	var whole:float=maxf(1.0,minf(model.break_limit(_fight_data()),float(state.get('whole',INF))))
	return Vector2(float(state.tension),line_limit())/whole*100.0

## The tension that ends the fight, for the HUD: the line's, or the weakest
## part's where the fight names one ('break_limit').
func line_limit() -> float:
	var limit: float=model.break_limit(_fight_data())
	return minf(limit,float(state.get('break_limit',limit)))

## How tight the line is now, a fish on it or only a lure (N).
func line_tension() -> float:
	if phase in ['fight','land']: return float(state.get('tension',0.0))
	return line_limit()*lure_pull() if spin!=null and phase in ['wait','bite'] else 0.0

## The same for a lure, as a share of what the line holds: its own drag, a
## fish's knock on it, and the weight that comes on when one has it.
func lure_pull() -> float:
	if spin==null: return 0.0
	if phase=='bite': return lerpf(spin.load,.40+.05*sin(timer*37.0),smoothstep(0.0,.07,timer))
	return spin.load+.17*spin.tapped()

func _fight_data() -> Dictionary:
	var data:={'rod_tier':2,'line_strength':float(_cast_loadout['line_strength']),'line_control':1.0}
	data.merge(Rigs.info(_cast_rig).fight,true)
	return data

func release_actions():
	_settle_wind_scale=0.0
	_latch_at_splash=false
	wind_scale=1.0
	_tug_wheel=0
	held=false
	pulling=false
	tech.winding=false
	tech.grip=0.0
	line_delta=0.0

func toggle_bail() -> void:
	# The accepted flight already owns the spool until splash.
	if phase=='flight': return
	_settle_wind_scale=0.0
	bail_open=not bail_open
	held=false
	tech.winding=false
	tech.grip=0.0
	if phase=='charge':
		cancel('릴을 잠가 투척을 취소했어요')

## What the catch log keeps of this catch: the fish, its name and length, and
## where and how it was caught. The spot is kept only where the place reads
## spots, so a learned spot is one the angler really met. Time and weather
## come from the bite conditions the cast was thrown in. Read before
## cancel(), which clears the spot.
func _catch_entry(i:int,cm:float) -> Dictionary:
	if not catalog is Array or i<0 or i>=catalog.size() or not catalog[i] is Dictionary:
		return {}
	var entry:={'species':str(catalog[i].get('species_id','')),'name':str(catalog[i].get('name','')),'cm':cm,
		'rig':_cast_rig,'bait':_cast_bait,'place':_spot_place}
	if _cast_spotted:
		entry['spot']=str(spot_conditions.get('spot',Spots.OPEN))
	# The sea goes by under the boat, so a spot beside it is no place.
	if _spot_place!='open_sea' and target.is_finite():
		entry[CatchLog.AT]=CatchLog.GeoFrame.new().grid_code(Vector2(target.x,target.z))
	for key in ['time','weather','tide']:
		if bite_conditions.has(key):
			entry[key]=str(bite_conditions[key])
	return entry

## A fish scooped from a place's own trap (the stone weir): it takes the same
## landing result as one brought in on the rod, with its own length and look.
func catch_from_weir(row:int, cm:float, own_seed:int, place:='') -> bool:
	if phase!='idle' or not (catalog is Array) or catalog.is_empty() or row<0 or row>=catalog.size(): return false
	if not is_finite(cm) or cm<=0.0: return false
	index=row
	hooked_cm=cm
	appearance_seed=own_seed
	strung=[]
	_landed_entry=_catch_entry(row,cm)
	if not place.is_empty(): _landed_entry['place']=str(place)
	_strung_entries=[]
	landed.emit(row,cm)
	return true

## A fish brought in with the gyeonji rod: it takes the same landing result as
## one brought in on the cast, with its own length and look. The angler did
## not cast, so the catch keeps the gyeonji rig and its bait.
func catch_from_gyeonji(row:int, cm:float, own_seed:int, place:='') -> bool:
	if phase!='idle' or not (catalog is Array) or catalog.is_empty() or row<0 or row>=catalog.size(): return false
	if not is_finite(cm) or cm<=0.0: return false
	index=row
	hooked_cm=cm
	appearance_seed=own_seed
	strung=[]
	_cast_rig='gyeonji'
	_cast_bait='maggot'
	_spot_place=place if not place.is_empty() else 'mist_valley'
	_cast_spotted=false
	_landed_entry=_catch_entry(row,cm)
	_strung_entries=[]
	landed.emit(row,cm)
	return true

## A fish brought up on a spring reel (YoyoBayou), with no cast thrown:
## short pull to hand, then the same catch card and record as any fish. The
## entry is made by the reel (rig "yoyo") instead of a cast's conditions.
func yoyo_landed(row: int, cm: float, seed: int, entry: Dictionary) -> void:
	index = row
	hooked_cm = cm
	appearance_seed = seed
	strung = []
	_strung_entries = []
	_landed_entry = entry
	landed.emit(row, cm)

## Logs the fish just landed once the host keeps its record, so a fish let
## go without one is never logged. Only the landed fish itself counts: the
## species row and length must be the ones that were landed.
## Those that came up with it follow, one call each, in the order of `strung`.
func log_landed(i:int, cm:float) -> void:
	var entry:=_landed_entry
	_landed_entry={}
	if entry.is_empty() or not catalog is Array or i<0 or i>=catalog.size():
		return
	if str(entry.species)!=str(catalog[i].get('species_id','')) or snappedf(float(entry.cm),.1)!=snappedf(cm,.1):
		return
	if not _strung_entries.is_empty(): _landed_entry=_strung_entries.pop_front()
	_log_catch(entry)

## Keeps the catch in the log, if there is one, and tells a first catch, a
## new personal record or a newly learned condition in one line.
func _log_catch(entry:Dictionary) -> void:
	if catch_log==null or entry.is_empty():
		return
	var done_before:=Requests.done_ids(catch_log,catalog)
	var seen:Dictionary=catch_log.add(entry)
	var told:=CatchLog.news(seen,str(entry.get('name','')),float(entry.cm))
	if not told.is_empty():
		notice.emit(told)
	# A request done by this catch is its own line, after the record's.
	tell_requests(done_before)

## Tells of the requests done since `done_before`, and pays for them.
func tell_requests(done_before:PackedStringArray) -> void:
	if catch_log==null: return
	var finished:=Requests.news(done_before,catch_log,catalog)
	# Pay for these only; one done before there was a purse is the lodge's to tell.
	var now_done:=PackedStringArray(Array(Requests.done_ids(catch_log,catalog)).filter(func(id): return id not in done_before))
	var reward:int=0 if purse==null else purse.pay_requests(now_done)
	if not finished.is_empty():
		if reward>0: finished+='  +'+purse.won(reward)
		notice.emit(finished)
		request_done.emit()

func _clear_fray_marks() -> void:
	if state is Dictionary:
		state.erase('broken_part')
		state.erase('fray_from')


## A cut belongs only to a live fish still on the hand-held rod. A fish
## already secured in the net/hand is no longer under that line's load.
func can_cut_line() -> bool:
	var slot:=hand_slot()
	return phase in ['fight','land'] and not in_hand() and hands_full<=0.0 \
		and slot>=0 and slot<equipment.SLOTS \
		and (not tug is RustTug or (wear_slot==slot and tug.wear.size()==equipment.PARTS.size()))

## Explicit emergency cut: preserve the already accrued native wear and
## consume only the installed leader. Cancel is the existing single save and
## release authority; no catch, bait refund, second charge or landing event.
func cut_line() -> bool:
	if not can_cut_line(): return false
	if tug is RustTug:
		tug.wear[2]=1.0
		tug.broken_part='leader'
	else:
		wear_slot=hand_slot()
		state['broken_part']='leader'
	if tug!=null: tug.result='line_cut'
	state['result']='line_cut'
	state['tension']=0.0
	state['distance']=0.0
	state.erase('rod_curve')
	state.erase('drag_clicks')
	# One held leader can carry a string of fish; all still attached are lost.
	strung.clear()
	_spent='' # The accepted cast already consumed this bait; never refund it.
	felt=StringName()
	tech.praised=false
	cancel()
	return true

func cancel(msg=''):
	_clear_troll_handoff()
	_cast_gear_stages=Vector3i.ZERO
	_cast_rated_drag=-1
	_tug_visual.reset()
	_tug_legacy_bob=Vector3.INF
	_tug_near=false
	_native_hand_cast=false
	_bank_feet=Vector3.INF
	_sea_bank_path.clear()
	_sea_plan_wait=0.0
	_sea_terminal_escape=false
	_sea_terminal_guiding=false
	_sea_terminal_active=false
	_sea_terminal_path_valid=false
	_sea_net_terminal_route=false
	_latch_at_splash=false
	_manual_wind=false
	_settle_wind_scale=0.0
	_checked_cling=false
	_can_settle=false
	_saved_story=null
	save_wear()
	cover.active=false
	_drop_dug()
	phase='idle'
	held_from=-1.0
	loose_line=0.0
	# The last live fish is gone, so the bait before it is on again for good: one
	# kept later waits in the bucket for N.
	if minnow_equipped and not has_bait(Baits.LIVE): minnow_equipped=false
	spin=null
	release_actions()
	_tug_hud()
	cast_depth_m=0.0
	spot_conditions={}
	_school_traits={}
	_sight_cast_state=null
	_sight_ahead_uid=-1
	_sight_ahead_species=''
	_sight_ahead_left=0.0
	_sight_cast_alarm=false
	troll_boil={}
	gathered=0.0
	chum_read={}
	story=null
	visitor=null
	clung=null
	coming=0.0
	_startled=0
	robbed=false
	_settling=Vector3.ZERO
	if msg!='': notice.emit(msg)
	_clear_fray_marks()
func pull(pressed:bool,player,world):
	if phase=='wait' and spin!=null: spin.pull(pressed)
	# A lure is struck with the rod as well. A float is not: the right button only
	# looks closer, and must not tell a bite from a still float.
	if pressed and phase=='bite' and spin!=null:
		# Explicit right-rod strike is not the left crank's latch-only gesture.
		click(true,player,world,true)
		held=false
	pulling=pressed and phase in ['fight','land']

## A cast from the button's release to the splash. The rod swings forward
## first with the float at its tip; the float leaves it at RELEASE_S.
## A cast flies as long as its distance asks; none takes longer than FLIGHT_S.
const FLIGHT_S := 2.8
const RELEASE_S := .27
const GRAVITY := 9.8
## Where a cast drops, by power: a touch of the button only swings the float
## out in front, a full one is FAR_M, and a power cast goes past it.
const NEAR_M := 3.0
const FAR_M := 26.0
const PAST_M := 12.0
var cast_from:=Vector3.ZERO

static func reach_of(at_power: float) -> float:
	return NEAR_M+(FAR_M-NEAR_M)*pow(clampf(at_power,0.0,1.0),1.15)+PAST_M*maxf(0.0,at_power-1.0)

## The same for the rig that will fly, where rigs are told apart (RigShape).
var _aim_place:=''
func reach_here(at_power: float) -> float:
	if not RigShape.told_apart(_aim_place): return reach_of(at_power)
	return RigShape.reach(_guide_rig(rig,str(Rigs.info(rig).bait)),at_power,_aim_place)

## How far down a bottom rig's weight is, 0 at the surface to 1 on the bed.
## Nothing takes the bait before it lies there.
var sunk:=1.0
func sink_s() -> float: return maxf(.2,cast_depth_m)/RigShape.SINKS

## Seconds from the float leaving the tip to the water.
func air_s() -> float:
	var seconds:=.62+.055*Vector2(target.x-start.x,target.z-start.z).length()
	return seconds if RigShape.told_apart(_aim_place) else minf(seconds,FLIGHT_S-RELEASE_S)

func flown() -> float:
	return clampf((timer-RELEASE_S)/air_s(),0,1)

## The float's place that far through its flight: the air slows it, so most of
## the line goes out at first, and it falls as anything thrown does.
func aloft(part: float) -> Vector3:
	var along:=(1.0-exp(-.8*part))/(1.0-exp(-.8))
	var at:=start.lerp(target,along)
	at.y=lerpf(start.y,target.y,part)+GRAVITY*air_s()*air_s()*.5*part*(1.0-part)
	return at

## The nearest water a cast of this reach can be let down on. One that would
## fall short, on the bank, is carried to the water's edge and no further than
## an ordinary cast.
const SHORT_M := 14.0
func _open_water(from: Vector3, dir: Vector3, far: float, world) -> Vector3:
	var reach:=far
	while reach<=maxf(far,SHORT_M):
		var at:=from+dir*reach
		at.y=0
		if world.height(at.x,at.z)<=-.12 and not world.cast_blocked(at): return at
		reach+=.5
	# A long one over narrow water comes down short of the far bank.
	reach=far
	while RigShape.told_apart(_aim_place) and reach>SHORT_M*.5:
		reach-=.5
		var short:=from+dir*reach
		short.y=0
		if world.height(short.x,short.z)<=-.12 and not world.cast_blocked(short): return short
	var wide:=from+dir*far
	wide.y=0
	return wide

## Where the sea is shifted past the boat (open sea), a point of the world the
## angler sees in the sea's own coordinates; the same point elsewhere.
func _sea_at(world, at: Vector3) -> Vector3:
	if world != null and world.has_method('sea_at'):
		var p: Vector2 = world.call('sea_at', at.x, at.z)
		return Vector3(p.x, at.y, p.y)
	return at

## The boat carried the deck round the sea's origin by `turn` and shifted it
## past the sea by `shift`: the angler turns with the deck, and a cast out
## lies in the sea, so its places shift with it.
func carried(turn: float, shift: Vector2) -> void:
	if turn != 0.0 and phase in ['wait', 'bite', 'retrieve', 'fight', 'land']:
		stance = Basis(Vector3.UP, turn) * stance
		if phase=='land' and _bank_feet.is_finite(): _bank_feet=Basis(Vector3.UP, turn)*_bank_feet
		if phase=='land':
			# These are desired hull-relative water points, unlike the fish.
			if _moored_from.is_finite(): _moored_from=Basis(Vector3.UP,turn)*_moored_from
			for i in _sea_bank_path.size(): _sea_bank_path[i]=Basis(Vector3.UP,turn)*_sea_bank_path[i]
			if _sea_terminal_guiding: _moored_from=Vector3.INF
	if shift != Vector2.ZERO and phase in ['flight', 'wait', 'bite', 'retrieve', 'fight', 'land']:
		var d := Vector3(-shift.x, 0.0, -shift.y)
		start += d
		target += d
		bob += d
		hook += d
		in_from += d
		if phase in ['fight', 'land']: bank_at += d
		if phase=='land' and _sea_terminal_guiding:
			_moored_from=Vector3.INF

## Seconds until the hands have the rod again (Camp).
var hands_full:=0.0

## Whose water the line comes down in (Schools), whether it is among the
## smelt, which come at once, and whether a shoal is there at all.
func _read_schools(world,at:Vector3)->void:
	_school_traits={}
	spot_conditions.erase('school')
	spot_conditions.erase('local_school')
	spot_conditions.erase('shoal')
	spot_conditions.erase('smelt')
	var place:=str(world.get('place_id'))
	if not Schools.enabled(place): return
	if not Schools.stations_at(place) and schools.smelt==null and casts_lure(): return
	if not schools.tell(_school_traits,at.x,at.z,str(bite_conditions.get('time','day'))): return
	if schools.smelt != null:
		spot_conditions['smelt'] = 'among' if schools.among(at.x,at.z) else 'away'
		if spot_conditions['smelt'] == 'among': spot_conditions['shoal'] = 'here'
		return
	spot_conditions['school' if Schools.stations_at(place) else 'local_school']='here'

## Several small mouths at once: the rest of the string, shorter than the one
## that is fought and shown.
func _string_up()->void:
	strung=[]
	if not Rigs.strings(_cast_rig,_spot_place) or str(catalog[index].get('species_id',''))!=Rigs.STRING.species: return
	var all: Array[Dictionary]=[{'cm':hooked_cm,'seed':appearance_seed}]
	for n in Rigs.together(randf())-1:
		all.append({'cm':SizeClass.length_for(index,randf()),'seed':preload('res://scripts/data/Individual.gd').new_seed()})
	all.sort_custom(func(a:Dictionary,b:Dictionary)->bool: return a.cm>b.cm)
	hooked_cm=all[0].cm
	appearance_seed=all[0].seed
	strung=all.slice(1)

func click(pressed,player,world,rod_strike:=false,allow_continue:=true):
	if pressed: _settle_wind_scale=0.0
	if pressed and phase=='flight' and bail_open:
		# Let the accepted cast pay out unchanged. A turn made in flight
		# closes the bail at splash, even if already released.
		_latch_at_splash=true
		return
	if not pressed and held and not bail_open and phase=='retrieve' and _manual_wind and _can_settle and clung==null:
		# On dry ground or a blocked rock, keep the same crank moving only
		# until its first legal water point (or normal arrival at the rod).
		# A look gesture is not a deliberate release to leave the bait out.
		if not _settle_at_water(world) and allow_continue and world!=null:
			_settle_wind_scale=wind_scale
	if pressed and hands_full>0.0: return
	if pressed and phase=='idle' and not equipment.broken(hand_slot()).is_empty():
		var failed:=equipment.broken(hand_slot())
		notice.emit(failed+' 교체 필요 · U 장비')
		return
	if pressed and phase=='idle' and not bail_open:
		held=false
		notice.emit(OPEN_BAIL_HINT)
		return
	# An open bail consumes the first left contact only to close. It must
	# not wind or strike while that same contact stays down. The input
	# owner accepts a new contact only after release. A deliberate right
	# lure strike still uses the rod rather than the crank.
	if pressed and phase in ['wait','bite','retrieve','fight','land'] and bail_open:
		bail_open=false
		latched.emit()
		if not rod_strike:
			held=false
			tech.winding=false
			tech.grip=0.0
			return
	held=pressed and (phase=='idle' or not bail_open)
	if pressed and phase=='idle':
		_clear_fray_marks()
		phase='charge'
		_aim_place='' if world==null else str(world.get('place_id'))
		timer=0
		power=0
	elif not pressed and phase=='charge':
		if not bail_open:
			cancel(OPEN_BAIL_HINT)
			return
		start=player.eye.global_position
		var dir=-player.global_basis.z
		target=_open_water(start,dir,reach_here(power),world)
		var lure_far:=casts_lure()
		if lure_far: target=_lure_target(start,dir,world)
		target.y=0
		var bed_height: float=world.height(target.x,target.z)
		if bed_height>-.12 or world.shore(player.position.x,player.position.z)>6 or world.cast_blocked(target):
			cancel('물가에서 탁 트인 수면을 향해 던지세요')
			return
		if not _resolve_cast_loadout():
			cancel()
			return
		_cast_gear_stages=effective_gear_stages()
		_cast_rated_drag=_rated_drag_for(_cast_gear_stages)
		# The shop has only now said whose bait it is: a lure after all, or not.
		if casts_lure()!=lure_far:
			var again:Vector3=_lure_target(start,dir,world) if casts_lure() else _open_water(start,dir,reach_here(power),world)
			again.y=0
			var bed: float=world.height(again.x,again.z)
			if bed<=-.12 and not world.cast_blocked(again):
				target=again
				bed_height=bed
		cast_depth_m=-bed_height
		_tug_cast_m=Vector2(target.x-start.x,target.z-start.z).length()
		_native_hand_cast=hand_slot()>=0
		_sight_cast_state=Spots.sight_state(world)
		_sight_ahead_uid=-1
		_sight_ahead_species=''
		_sight_ahead_left=0.0
		_sight_cast_alarm=false
		spot_conditions=Spots.conditions(world,target,Time.get_ticks_msec(),str(bite_conditions.get('weather','clear')))
		_read_schools(world,target)
		_cast_spotted=Spots.enabled(world)
		_spot_place=str(world.get('place_id'))
		stance=player.position
		cast_from=start
		phase='flight'
		# What flies is what will be fished, from the moment it leaves the hand.
		_cast_rig=_guide_rig(rig,str(Rigs.info(rig).bait))
		sunk=0.0 if weighed() else 1.0
		_checked_cling=false
		casts_made+=1
		timer=0
		bob=start
	elif pressed and phase=='wait' and spin==null:
		if loose_line<=0.0: reel_up(false,true)
	elif pressed and slack_bite(): pass
	elif pressed and phase=='bite' and spin==null and timer<strike_window().x:
		# Too soon: the bait is pulled out of its lips.
		reel_up(true,true)
	elif pressed and phase=='bite':
		var nominal_cm := SanbitCatchProfile.nominal_cm_for(index)
		if nominal_cm<=0 or not catalog is Array or index>=catalog.size() or not catalog[index] is Dictionary or catalog[index].is_empty():
			cancel()
			return
		# The phase transition consumes the handoff, including a Classic strike.
		# Capture the validated real trolling take while it is still a bite.
		var native_troll:=_native_troll_start(player,world)
		if not native_troll.is_empty():
			var failed:=equipment.broken(hand_slot())
			if not failed.is_empty():
				cancel(failed+' 교체 필요 · U 장비')
				return
		held_from=-1.0
		phase='fight'
		if not native_troll.is_empty():
			_cast_loadout=native_troll.loadout
			_cast_gear_stages=native_troll.gear_stages
			_cast_rated_drag=native_troll.rated_drag
			_spot_place='open_sea'
			_cast_spotted=false
			# The take was drawn before pickup; HUD and catch entry use that
			# same time/weather/tide/run, not a later clock while hands were free.
			bite_conditions={}
			for key in ['time','weather','tide','run']:
				if native_troll.bite_conditions.has(key): bite_conditions[key]=native_troll.bite_conditions[key]
			cast_depth_m=native_troll.water_depth_m
			start=native_troll.strike_eye
			cast_from=start
			_tug_cast_m=native_troll.cast_m
		cast_yaw=atan2(cast_from.x-target.x,cast_from.z-target.z)
		hook=target
		# A bait hooked there also startles the fish behind the stone: its lie empties too.
		if spin==null and world!=null and world.has_method('taken'): world.taken(target.x,target.z)
		spin=null
		if player!=null: _last_eye=player.eye.global_transform
		hooked_cm=SizeClass.length_for(index,randf())
		# Landing the way Sanbit or Solgae is fished draws the size twice.
		if _size_reward():
			hooked_cm=maxf(hooked_cm,SizeClass.length_for(index,randf()))
		if boils!=null: hooked_cm=Boils.grown(str(catalog[index].species_id),hooked_cm,troll_boil if not troll_boil.is_empty() else spot_conditions)
		appearance_seed=preload("res://scripts/data/Individual.gd").new_seed()
		# One let go here before may be the one that took it.
		known=home.meets(str(catalog[index].species_id)) if home!=null and _spot_place==HomeWater.PLACE else {}
		if not known.is_empty():
			hooked_cm=known.cm
			appearance_seed=known.seed
		_string_up()
		tech=preload('res://Technique.gd').new()
		tug=null
		_bank_m=_bank_from(world,player)
		_sway=0.0
		_sunk=0.0
		var native:=not native_troll.is_empty() or _native_target(world)
		if tug_mode or native:
			# No strike window: the hook is set the same whenever it is pressed.
			_begin_tug(player if native else null,native_troll)
			if tug==null: return
		else:
			var fish_kg:float=CatchPressure.weight_kg(catalog[index],hooked_cm)
			tech.begin(catalog[index],timer<=.8,fish_kg,learning())
			initial=(26+power*22) if beginner else (36+power*36)
			state={'fish':catalog[index],'distance':initial,'slack':0.0,'tension':37.0,'stamina':100.0,'fish_depth':.8,'bait_depth':.65}
		timer=0
		struck.emit(initial)
## Where a lure comes down: a light throw drops it close by, and it is checked
## short of the far bank rather than flung up it.
func _lure_target(from:Vector3,dir:Vector3,world)->Vector3:
	var far: float=reach_here(power) if RigShape.told_apart(_aim_place) else 5.0+power*17.0
	var at:=from+dir*far
	var short:=far
	while short>maxf(3.0,far*.45):
		at=from+dir*short
		if world.height(at.x,at.z)<-.12 and not world.cast_blocked(at): return at
		short-=.4
	return from+dir*far

## Whether the fish judged ahead at the splash is still calm and within the
## 8 s window; it drops out when it is startled or the time is up.
func _sight_ahead_ok() -> bool:
	if _sight_ahead_species=='' or _sight_ahead_left<=0.0: return false
	if _sight_cast_state!=null and _sight_ahead_uid>=0 and not _sight_cast_state.ahead_alive(_sight_ahead_uid): return false
	return true

## Puts the remembered "ahead" on a fresh spot_conditions. A rain-soaked
## clearwater cast weighs it x2.8 instead of x4 through the same table.
func _apply_sight_ahead() -> void:
	if _sight_ahead_ok():
		spot_conditions['ahead']=_sight_ahead_species
		if str(bite_conditions.get('weather',''))=='rain': spot_conditions['ahead_rain']=_sight_ahead_species
	else:
		spot_conditions.erase('ahead')
		spot_conditions.erase('ahead_rain')

func _species_row(id:String)->int:
	if not catalog is Array: return -1
	for i in catalog.size():
		if catalog[i] is Dictionary and str(catalog[i].get('species_id',''))==id: return i
	return -1

## What sight casting does to a lure at `at`: a cast-alarmed fish slows the
## take to x.3 within its zone, a calm fish judged ahead and within 3 m raises
## it x1.5 and is the one that takes. Off a sight-casting map the multiplier
## stays 1 and nobody is forced.
func _sight_lure(at: Vector3) -> Dictionary:
	var out := {"mult": 1.0, "take": -1}
	var sight=_sight_cast_state
	if sight==null: return out
	out.mult=float(out.mult)*float(sight.cast_penalty(at))
	if _sight_ahead_ok():
		var ahead_row:=_species_row(_sight_ahead_species)
		if ahead_row>=0 and 'lure' in catalog[ahead_row].get('baits',[]) and sight.ahead_within(_sight_ahead_uid,at,3.0):
			out.mult=float(out.mult)*1.5
			out.take=ahead_row
	return out

## The lure's part of a step in the water: true once a fish has it.
func _work_lure(dt:float,player,world)->bool:
	var fast: bool=not player.wait_for_keys and Input.is_physical_key_pressed(KEY_SHIFT)
	var chance: float=spin.step(dt,held and not bail_open,player.position,world,fast,wind_percent*.01,bail_open)
	bob=spin.at
	if spin.home:
		cancel()
		return false
	if world.has_method('lie_at'):
		chance*=float(world.lie_at(bob.x,bob.z))
		# Every pass teaches them a little.
		world.disturb(bob.x,bob.z,.022*dt)
	var sight_lure:=_sight_lure(Vector3(bob.x,0,bob.z))
	chance*=float(sight_lure.mult)
	var ahead_take:=int(sight_lure.take)
	var sea: Dictionary={} if boils==null else boils.worked(_sea_at(world,bob),str(Rigs.info(_cast_rig).column),str(bite_conditions.get('time','day')))
	if boils!=null: chance*=Boils.eager(sea)
	if randf()>=chance: return false
	spot_conditions=Spots.conditions(world,bob,Time.get_ticks_msec(),str(bite_conditions.get('weather','clear')))
	# A lure strike uses the working lure's spot, without the splashdown school.
	_school_traits={}
	spot_conditions.merge(sea,true)
	_apply_sight_ahead()
	# Only a fish that hunts comes after a lure; the rest let it go by.
	var drawn:=-1
	if ahead_take>=0:
		drawn=ahead_take
	else:
		for look in 40:
			drawn=_draw_species(_cast_bait,_cast_rig)
			if drawn>=0 and 'lure' in catalog[drawn].baits: break
			drawn=-1
	# It has looked, and may not care for how the lure is worked or the hour.
	if drawn<0: return false
	# With no hunter about, one that is elsewhere seldom comes after all.
	if not schools.about(drawn,str(bite_conditions.get('time',''))) and randf()>=2.0*Schools.AWAY: return false
	var keen: float=Spinning.LureMoves.likes(catalog[drawn].species_id,spin.move)*Feeding.lure_hour(catalog[drawn].species_id,str(bite_conditions.get('time','')),_spot_place,str(spot_conditions.get('spot','')))
	if randf()>=keen:
		# Only a knock on it: there is a fish here, and this is not how it
		# wants the lure.
		if keen>0.0 and spin.knock(): felt=&'tap'
		return false
	index=drawn
	target=Vector3(bob.x,0,bob.z)
	if world.has_method('taken'): world.taken(bob.x,bob.z)
	return true

# Compare the same hook and rod shape under two camera transforms. The tip
# already moves with the walker's accepted step and aim, not key intent.
func _measure_line(dt:float,eye:Transform3D,tip:Vector3):
	var old_tip:=_last_eye*(eye.affine_inverse()*tip)
	line_delta=clampf(tip.distance_to(hook)-old_tip.distance_to(hook),-3.0*dt,3.0*dt)
	_last_eye=eye

## Seconds until the next bite. Sanbit's bottom rig rests longer on its
## stand, by the hour it was thrown, and chummed water shortens the wait.
const BOTTOM_WAIT_TIME := {'day': 1.3, 'dawn': 1.0, 'dusk': .9, 'night': .7}
## The way the fish now at the hook takes a float (FloatBite), null for a lure.
const RigShape=preload('res://scripts/fishing/RigShape.gd')
const FloatBite:=preload('res://scripts/fishing/FloatBite.gd')
var story=null
var _startled:=0
## Seconds of the story still to be added to the wait.
var coming:=0.0
## Casts made since the game began: tells one story in the same water from the next.
var casts_made:=0

## The hook has been picked bare. Nothing on the screen or in the water says so:
## the angler finds out by bringing it in.
var robbed:=false
## A bare hook waits for ever.
const NEVER:=1.0e6
## A strike that is this much late still holds; twice that for the first fish.
const GRACE:=1.15
## How fast an empty rig is wound in (m/s), and at least and at most how long that
## takes (s).
const WIND_IN:=7.0
const IN_S:=Vector2(.7,3.6)
var in_from:=Vector3.ZERO
var in_s:=1.0
const LATCH_S:=.18
var _latch_at_splash:=false
var _manual_wind:=false
var _can_settle:=false
# Positive only while a deliberate release waits for reachable water.
var _settle_wind_scale:=0.0
# A released crank samples the same swept path at normal 60 Hz or finer.
const SETTLE_STEP_S:=1.0/60.0
# A legal cast at the minimum wind rate finishes well within this bound.
const SETTLE_MAX_STEPS:=8192
var _saved_wait:=0.0
var _saved_coming:=0.0
var _saved_story=null
var _checked_cling:=false

## Nobody has landed a fish yet: the first ones are patient, and mean it.
func learning()->bool:
	return catch_log!=null and catch_log.species_count()==0

## The float is left alone for a while. Whole waves, so that it does not jump.
func _hush(seconds:float)->void:
	timer=-TAU/3.0*ceilf(seconds*3.0/TAU)
	coming=0.0

## Nobody struck: the fish has hooked itself, or let go with the bait or without.
func _left_alone(world)->void:
	var style:StringName=FloatBite.DRAG if story==null else story.style
	var how:=Hooked.left(style,_cast_rig=='bottom',bail_open,loose_share(),_hold_dice.randf(),_hold_dice.randf())
	# The first fish of all is not lost to a beginner's late hand.
	if learning(): how=Hooked.HELD
	if how==Hooked.HELD:
		held_from=timer
		held_for=Hooked.holds_for(_hold_dice.randf())
		held_own=_hold_dice.randf()
		# On a weight it mostly lies there with the line fallen slack.
		if weighed():
			drops=_hold_dice.randf()<.6
			taken_up=0.0
		return
	robbed=how==Hooked.BARE
	_let_be(world)

## A bait on its way in is still a bait. The fish that was coming comes: it
## takes on the go, and the line being wound sets the hook, or it shies.
const TAKES_FROM_M:=4.0
func _takes_moving(dt:float,player,world)->bool:
	if not _can_settle or not held or robbed or clung!=null or _saved_story==null or world==null: return false
	if _saved_coming>0.0:
		var back:=minf(_saved_coming,dt)
		_saved_coming-=back
		_saved_wait-=back
	_saved_wait+=dt
	if _saved_wait<0.0: return false
	var away:=Vector2(bob.x-start.x,bob.z-start.z).length()
	var takes:bool=_saved_story.ends==FloatBite.TAKE and away>TAKES_FROM_M and _hold_dice.randf()<float(Hooked.CHASES[_saved_story.style])
	if takes and _settle_at_water(world):
		_use_dug_for_bite()
		sunk=1.0
		coming=0.0
		phase='bite'
		drops=false
		held_from=-1.0
		timer=maxf(strike_window().x,.05)
		felt=&'take'
		click(true,player,world)
		return true
	_saved_wait=-_next_visit()
	_saved_story=_saved_story.next(Vector3(bob.x,0,bob.z))
	_saved_coming=_saved_story.lead
	return false

## The bait is gone, or this fish is: the float settles where it was let go.
func _let_be(world)->void:
	if robbed: _use_dug_for_bite()
	phase='wait'
	drops=false
	var by:Vector3=Vector3.ZERO if story==null else story.moved(maxf(0.0,timer))
	story=null
	_settling=Vector3(0,bob.y,0)
	var previous:Vector3=target
	if world!=null and Vector2(by.x,by.z).length()>.05:
		if world.height(bob.x,bob.z)<=-.12 and not world.cast_blocked(bob): target=Vector3(bob.x,0,bob.z)
		else: _settling=bob-Vector3(target.x,0,target.z)
	# A new float position has its own share. Smelt can move even if it hasn't.
	if world!=null and (target!=previous or (not robbed and schools.smelt!=null)):
		_read_schools(world,target)
	if robbed: _hush(NEVER)
	else:
		_hush(_next_visit())
		_apply_sight_ahead()
		var drawn:=_draw_species(_cast_bait,_cast_rig)
		if drawn>=0: index=drawn
		_tell_bite(_startled+1)
var _settling:=Vector3.ZERO

const Bycatch:=preload('res://scripts/fishing/Bycatch.gd')
## What is no fish: at the bait, and on the hook while the rig comes in.
var visitor:Bycatch=null
var clung:Bycatch=null
## Seconds until the visitor is there, and how long this bait has lain.
var _visit_in:=0.0
var _lain:=0.0
## The cast that last brought one, and the fish each kind of cast has kept
## waiting: {place, rig and bait: {index, left}}. The next such cast is that fish's.
var _odd_cast:=-Bycatch.APART
## One angler's, whichever rod is in the hand: it is had once.
var _owed:={}
## Its own dice: the fish are drawn as they were without it.
var _odd_dice:=RandomNumberGenerator.new()
## False: nothing but fish turns up of itself.
var by_chance:=true

func _odd_may()->bool:
	return by_chance and spin==null and not learning() and not spot_conditions.has('shoal') and casts_made-_odd_cast>=Bycatch.APART

func _cast_like()->String: return '%s/%s/%s'%[_spot_place,_cast_rig,_cast_bait]

## The bait is down: a fish that was kept waiting has it, in place of the one
## that was drawn, on the next cast like the one it was kept from; or something
## may be there before the fish is.
func _odd_lands()->void:
	visitor=null
	_lain=0.0
	var first: Dictionary=_owed.get(_cast_like(),{})
	if not first.is_empty():
		index=first.index
		timer=-minf(-timer,first.left)
		_owed.erase(_cast_like())
	if not _odd_may(): return
	visitor=Bycatch.walk(_spot_place,_cast_rig,_cast_bait,spot_conditions.get('spot',Spots.OPEN),-timer,_odd_dice)
	if visitor!=null: _visit_in=_odd_dice.randf_range(Bycatch.LIES,-timer-Bycatch.AHEAD)

## True while a visitor is at the bait: the fish's time stands still meanwhile.
func _visited(dt:float)->bool:
	_lain+=dt
	if visitor==null: return false
	_visit_in-=dt
	if _visit_in>0.0: return false
	timer-=dt
	visitor.t+=dt
	var sits:=RigShape.sits(_cast_rig,_spot_place)
	if visitor.t>=float(visitor.row().stays):
		_settling=bob-Vector3(target.x,sits.x+sin(timer*3)*sits.y,target.z)
		visitor=null
		return true
	var by:Vector3=visitor.moved()
	var across:Vector3=(target-start).cross(Vector3.UP).normalized()
	_settling=_settling.lerp(Vector3.ZERO,1.0-exp(-dt*2.6))
	bob=Vector3(target.x,minf(sits.x+sin(_lain*3)*sits.y+by.y,RigShape.highest(_cast_rig,_spot_place)),target.z)+across*by.x+_settling
	if visitor.t-dt<=0.0: felt=&'knock'
	return true

## What the rig brings in with no fish on it.
func _odd_takes()->void:
	clung=null
	if visitor!=null and _visit_in<=0.0:
		clung=visitor
		robbed=false
		_owed[_cast_like()]={'index':index,'left':maxf(4.0,-timer)}
	elif phase=='wait' and _odd_may(): clung=Bycatch.cling(_spot_place,_cast_rig,spot_conditions.get('spot',Spots.OPEN),_odd_dice)
	visitor=null
	if clung==null: return
	clung.t=0.0
	_odd_cast=casts_made

func _next_visit()->float:
	if spot_conditions.has('shoal'): return randf_range(SHOAL_WAIT.x,SHOAL_WAIT.y)
	return randf_range(9.0,26.0)*(1.0-.35*gathered)

## How long the fish at the hook can be struck, from and to.
func strike_window()->Vector2:
	if story==null: return Vector2(0.0,6.0)
	var hold:Array=story.hold()
	return Vector2(hold[0],hold[1]*(2.0 if learning() else GRACE))

## The rig comes in: after a strike that met nothing, or because it is wanted
## elsewhere. A hook picked bare is told of once it is in.
func reel_up(strike:=false, manual:=false)->void:
	_settle_wind_scale=0.0
	if phase=='retrieve' and _manual_wind and not manual:
		if bail_open:
			bail_open=false
			latched.emit()
		_manual_wind=false
		_can_settle=false
		in_from=bob
		in_s=clampf(bob.distance_to(start)/WIND_IN,IN_S.x,IN_S.y)
		if clung!=null: in_s=clampf(in_s/float(clung.row().pace),2.2,10.0)
		timer=0.0
		_led={}
		return
	if phase not in ['wait','bite'] or spin!=null: return
	if story!=null and phase=='wait' and story.trying(told()) and strike and randf()<.45: robbed=true
	if phase=='bite': robbed=_hold_dice.randf()>=Hooked.EARLY_LEAVES_BAIT
	held_from=-1.0
	loose_line=0.0
	_can_settle=manual and phase=='wait'
	_saved_wait=timer
	_saved_coming=coming
	_saved_story=story
	if not _checked_cling or visitor!=null:
		_odd_takes()
		_checked_cling=true
	phase='retrieve'
	timer=0.0
	story=null
	coming=0.0
	drops=false
	_manual_wind=manual
	held=manual
	in_from=bob
	_round=[0]
	_led={}
	in_s=clampf(Vector2(bob.x-start.x,bob.z-start.z).length()/WIND_IN,IN_S.x,IN_S.y)
	if manual:
		# Constant metres per turn, no duration cap that speeds up long casts.
		in_s=maxf(.12,(bob-start).length()/WINDS)
	if clung!=null:
		in_s=in_s/float(clung.row().pace) if manual else clampf(in_s/float(clung.row().pace),2.2,10.0)
	if bail_open:
		bail_open=false
		latched.emit()
	if strike: struck.emit(in_from.distance_to(start))

var _round:=[0]
## How a rig that a stone holds back is led on: 't' the crank's time it was last
## moved at, 'behind' while it is not where the crank would have it, 'near' the
## least way it has had left, 'stuck' how long it has come no nearer, 'over'
## once it is lifted clean over what it finds no way round.
var _led:={}
## So much quicker than it is wound it makes up what a stone cost it; so long
## without coming nearer it is lifted over, and so quickly (m/s).
const CATCH_UP:=1.6
const STUCK_S:=.9
const LIFT:=2.4
## Higher than any stone.
const HIGH:=60.0
## Longer than this after its time it is brought in however it lies.
const LATE_S:=8.0

## 0 out on the water to 1 at the rod's tip.
func brought_in()->float:
	var part:=clampf(timer/in_s,0.0,1.0)
	return part if _manual_wind else smoothstep(0.0,1.0,part)

## Leave this very cast out again: the bait, visiting fish and its clock
## were saved when the crank started, not rolled afresh at this point.
func _settle_at_water(world)->bool:
	if world==null or not world.height(bob.x,bob.z)<=-.12 or world.cast_blocked(bob): return false
	var previous:Vector3=target
	target=Vector3(bob.x,0,bob.z)
	if target!=previous: _read_schools(world,target)
	cast_depth_m=-world.height(bob.x,bob.z)
	_tug_cast_m=Vector2(target.x-start.x,target.z-start.z).length()
	phase='wait'
	timer=_saved_wait
	coming=_saved_coming
	story=_saved_story
	# Wound up off the bed, a weight goes down again where it is let go.
	if weighed():
		sunk=0.0
		timer-=sink_s()
	_settling=Vector3.ZERO
	_manual_wind=false
	_can_settle=false
	_settle_wind_scale=0.0
	return true

## Only the released crank subdivides a long tick. Keep using the real
## collision/crest/clear-step route, not a straight-line height probe.
## This finds the first legal sampled point, not every sub-sample island.
func _continue_to_water(dt:float,tip,world)->void:
	if dt<=0.0: return
	if not is_finite(dt) or not is_finite(wind_scale) or wind_scale<=0.0 or not is_finite(timer) or not is_finite(in_s):
		_settle_wind_scale=0.0
		return
	# Time past the rod cannot be spent winding. Preserve the last normal
	# advance (including its usual completion precedence) and bound work.
	var left:=minf(dt,maxf(0.0,(in_s-timer)/wind_scale)+SETTLE_STEP_S)
	for i in SETTLE_MAX_STEPS:
		# Absorb only floating-point dust into the final real segment. A
		# near-zero extra collision call can move a deflected line again.
		var final_step:=left<=SETTLE_STEP_S+1e-10
		var step:=left if final_step else SETTLE_STEP_S
		timer+=step*wind_scale
		_bring_in(tip,world)
		if phase!='retrieve' or _settle_wind_scale<=0.0 or final_step: return
		left-=step
	# Defensive cap: excess wall time is not replayed or jumped over.
	# Keep this valid pending crank at its last sampled point for next tick.

## A step of a rig that is being lifted over a stone: up first where it is, and
## on when nothing stands before it. A quay's face is a sheet with no top to be
## measured from above, so that it is past is told by the way being open. From
## under a stone's brow it first goes back out, and then higher than the brow.
func _lifted_over(was:Vector3,to:Vector3,rod:Vector3,pace:float,rise:float,stones)->Vector3:
	if not stones.clear_step(was,was+Vector3.UP*6.0).is_equal_approx(was+Vector3.UP*6.0):
		_led.brow=maxf(float(_led.get('brow',-INF)),stones.top(was.x,was.z)+.10)
		return stones.clear_step(was,was+((was-rod)*Vector3(1,0,1)).normalized()*pace)
	if was.y<float(_led.get('brow',-INF)): return stones.clear_step(was,was+Vector3.UP*rise)
	if was.y>=to.y-.02:
		var low:=Vector3(to.x,maxf(to.y,was.y-rise),to.z)
		if stones.clear_step(was,low)==low: return low
		var level:=Vector3(to.x,was.y,to.z)
		if stones.clear_step(was,level)==level: return level
	return stones.clear_step(was,was+Vector3.UP*rise)

func _bring_in(tip,world)->void:
	if _manual_wind and (bail_open or (not held and _settle_wind_scale<=0.0)): return
	var to:Vector3=tip if tip!=null else start
	var part:=brought_in()
	var was:Vector3=bob
	var flat:=Vector3(1,0,1)
	var whole:=((to-in_from)*flat).length()
	var spent:=maxf(0.0,timer-float(_led.get('t',0.0)))
	var pace:=whole/maxf(in_s,.05)*spent*CATCH_UP
	_led.t=minf(timer,in_s)
	bob=in_from.lerp(to,part)
	if clung!=null: bob+=(to-in_from).cross(Vector3.UP).normalized()*clung.aside()*sin(PI*part)
	var surface:=.02+.16*sin(PI*clampf(timer/.34,0.0,1.0))
	if world!=null: surface=maxf(surface,world.height(bob.x,bob.z)+.05)
	if clung!=null: surface-=.10*clung.load_now()
	# The rig is drawn up over a rock, and round what stands too high for that.
	var stones=world.get('blocks') if world!=null else null
	var over:=-INF
	var risen:=part
	if stones!=null:
		var wanted:Vector3=bob
		var lifted:bool=_led.get('over',false)
		# Behind its time it comes on by steps, never in one leap to where it
		# should have been: that would throw it from side to side of the rock.
		if _led.get('behind',false):
			bob=was+((wanted-was)*flat).limit_length(pace)
			bob.y=wanted.y
			risen=minf(part,1.0-((to-was)*flat).length()/maxf(whole,.01))
		bob=stones.along(was,bob,.10,_round,HIGH if lifted else stones.CLIMBS)
		over=stones.crest(bob,((to-bob)*flat).normalized(),HIGH if lifted else stones.CLIMBS)+.05
		_led.behind=((wanted-bob)*flat).length()>.02
	bob.y=maxf(over,lerpf(maxf(surface,over),to.y-.55,smoothstep(.80,1.0,risen)))
	if stones!=null:
		bob=_lifted_over(was,bob,to,pace,LIFT*spent,stones) if _led.get('over',false) else stones.clear_step(was,bob)
		_led.behind=_led.behind or ((in_from.lerp(to,part)-bob)*flat).length()>.02 and clung==null
		var left:float=((to-bob)*flat).length()
		if not _led.behind or left<float(_led.get('near',INF))-.03:
			_led.near=left
			_led.stuck=0.0
			if not _led.behind:
				_led.over=false
				_led.erase('brow')
		else: _led.stuck=float(_led.get('stuck',0.0))+spent
		if _led.stuck>STUCK_S: _led.over=true
		# Not in yet: the crank goes on for as long as the stones cost it.
		if timer>=in_s and _led.behind and left>.35 and float(_led.get('late',0.0))<LATE_S:
			_led.late=float(_led.get('late',0.0))+spent
			timer=in_s
			if _settle_wind_scale>0.0: _settle_at_water(world)
			return
	if clung!=null and part>=clung.goes:
		# It has let go; what is left comes in light.
		clung=null
		felt=&'slip'
		in_from=bob
		_led={}
		in_s=maxf(.12,bob.distance_to(to)/WINDS) if _manual_wind else clampf(Vector2(bob.x-to.x,bob.z-to.z).length()/WIND_IN,IN_S.x,IN_S.y)
		timer=0.0
		return
	if timer<in_s:
		if _settle_wind_scale>0.0: _settle_at_water(world)
		return
	if clung!=null:
		if not robbed: keep_bait()
		hauled.emit(clung)
		cancel()
		return
	var bare:=robbed
	if not bare: keep_bait()
	cancel('빈 바늘이에요. 미끼를 뺏겼어요' if bare else '')

## A dug worm was reserved for this cast; a cast brought in before a bite
## leaves it in the basket. After a bite the use() has already taken it.
func _drop_dug()->void:
	_dug_kind=''

## The fish took the bait: one dug worm is used (whole or torn piece).
func _use_dug_for_bite()->void:
	if _dug_kind!='' and worm_source!=null:
		worm_source.use(_dug_kind)
	_dug_kind=''

## The bait came back on the hook, so it is not used up.
func keep_bait()->void:
	if _spent!='' and purse!=null and not robbed: purse.give_back(_spent)
	_spent=''

## The story's clock: below zero until the take.
func told() -> float:
	return timer-coming if phase=='wait' and timer<0 else timer

func _tell_bite(again: int) -> void:
	_startled=again
	var row: Dictionary=catalog[index] if catalog is Array and index>=0 and index<catalog.size() and catalog[index] is Dictionary else {}
	story=FloatBite.of(str(row.get('species_id','')),SanbitCatchProfile.nominal_cm_for(index),target,again,casts_made,_spot_place)
	if learning(): story.ends=FloatBite.TAKE
	# One hook is picked bare; the next one up has it.
	elif story.ends==FloatBite.STRIP and Rigs.strings(_cast_rig,_spot_place): story.ends=FloatBite.TAKE
	else:
		# The fry in a chum band may be at the hook before the fish is.
		var robbing:=Chum.robbing(chum_read)
		if robbing>0.0 and randf()<robbing:
			story=FloatBite.of('jaridom',10.0,target,again,casts_made)
			story.ends=FloatBite.STRIP
	coming=story.lead

## The float on the water, and what the fish does to it.
func _ride(_world) -> void:
	var sits:=RigShape.sits(_cast_rig,_spot_place)
	var idle: float=sits.x+sin(timer*3)*sits.y
	if story==null:
		bob=Vector3(target.x,(idle if phase=='wait' else -.09+sin(timer*17)*.09),target.z)+_settling
		return
	var by: Vector3=story.moved(minf(told(),held_from) if on_the_hook() else told())
	var across: Vector3=(target-start).cross(Vector3.UP).normalized()
	if on_the_hook():
		# Left on the hook it rests, and the float comes up to lie where the
		# fish has drawn it, until it tugs again.
		var rests:=smoothstep(0.0,3.0,timer-held_from)
		bob=Vector3(target.x,0,target.z)+across*by.x+_settling
		bob.y=_settling.y+lerpf(sits.x+by.y,sin(timer*3)*.02-.012,rests)-.42*held_tug()
		return
	bob=Vector3(target.x,0,target.z)+across*by.x+_settling
	bob.y=_settling.y+(idle if timer<0 else lerpf(idle,sits.x,smoothstep(0.0,.3,timer)))+by.y
	bob.y=minf(bob.y,_settling.y+RigShape.highest(_cast_rig,_spot_place))

## A hook that fits few of the fish about waits this much longer at most.
const HOOK_WAIT:=.8
## Water with no school in it is waited on this much longer.
const EMPTY_WATER:=1.6
## Among the smelt nothing is waited for long (s).
const SHOAL_WAIT:=Vector2(1.5,5.0)
func _wait_for_bite() -> float:
	if spot_conditions.has('shoal'):
		return randf_range(SHOAL_WAIT.x,SHOAL_WAIT.y)*_wire_wait_scale()
	if learning():
		return randf_range(6.0,10.0)*_wire_wait_scale()
	# Only station water is waited on longer when its schools are empty.
	var quiet:=EMPTY_WATER if Schools.stations_at(_spot_place) and not spot_conditions.has('school') else 1.0
	if _spot_place in Groundbait.PLACES:
		if _cast_rig=='bottom':
			var hour := str(bite_conditions.get('time','day'))
			return randf_range(20.0,48.0)*(1.0-.6*gathered)*float(BOTTOM_WAIT_TIME.get(hour,1.0))*quiet*_wire_wait_scale()
		return randf_range(11.0,34.0)*(1.0-.35*gathered)*quiet*_wire_wait_scale()
	return randf_range(11.0,34.0)*quiet*Chum.wait_share(chum_read)*_wire_wait_scale()


## Seconds until the bite at this landing, with a dug whole ragworm shortening
## the wait by 8% (WormDig); a torn piece or free worm leaves it as it was.
func _bite_wait_seconds() -> float:
	if _spot_place != WormDig.PLACE: return _wait_for_bite()
	return _wait_for_bite()*WormDig.wait_scale(_dug_kind)

## The wire's wait stretch: the sum of the place's odds before the wire's
## cut divided by the sum after it. 1 off the enabled maps or without wire.
func _wire_wait_scale() -> float:
	if _wire_condition().is_empty(): return 1.0
	var before:=_species_odds(_cast_bait,_cast_rig,false,false)
	var after:=_species_odds(_cast_bait,_cast_rig,false,true)
	return Teeth.wait_factor(before,after)

## Places where landing a cast the place's way draws the fish's size twice.
const SIZE_REWARD_PLACES := ['sanbit_reservoir','solgae_bend']
func _size_reward() -> bool:
	if Chum.FLOWING.has(_spot_place): return Chum.big(chum_read,str(bite_conditions.get('tide','')),str(catalog[index].species_id),str(Rigs.info(_cast_rig).column))
	if _spot_place not in SIZE_REWARD_PLACES: return false
	var id: String=spot_conditions.get('spot',Spots.OPEN)
	var column: String='' if id=='shallows' else str(Rigs.info(_cast_rig).column)
	return not Styles.fit(_spot_place,column,id,str(bite_conditions.get('time','day')),str(bite_conditions.get('tide',''))).is_empty()

func tick(dt,player,tip=null,world=null):
	wind_scale=_wind_rate(player) if player!=null and (phase in ['fight','land','retrieve'] or (phase=='wait' and (spin!=null or taking_in()))) else wind_percent*.01
	hands_full=maxf(0.0,hands_full-dt)
	if _sight_ahead_left>0.0:
		_sight_ahead_left=maxf(0.0,_sight_ahead_left-dt)
		if _sight_ahead_left<=0.0:
			spot_conditions.erase('ahead')
			spot_conditions.erase('ahead_rain')
	# A deliberate release over blocked/dry ground continues the same
	# manual progress until water; an open bail or a menu never winds it.
	# Q is still an explicit gather-all, not this continuation.
	if phase=='retrieve' and _manual_wind:
		if bail_open or (not held and _settle_wind_scale<=0.0): return
		if _settle_wind_scale>0.0:
			if world==null:
				_settle_wind_scale=0.0
				return
			wind_scale=_settle_wind_scale
			_continue_to_water(dt,tip,world)
			_tug_hud()
			return
		timer+=dt*wind_scale
	else: timer+=dt
	# A bite waits until the rod is in the hand; a fish on the hook is on it.
	if phase=='bite' and hands_full>0.0 and held_from<0.0: timer=0.0
	match phase:
		'charge': power=minf(timer/CHARGE_S,power_limit())
		'flight':
			if timer<=RELEASE_S and tip!=null: start=tip
			var t=flown()
			bob=aloft(t)
			if timer>=RELEASE_S and timer-dt<RELEASE_S: felt=&'cast'
			if t>=1.0:
				if _latch_at_splash:
					_latch_at_splash=false
					bail_open=false
					latched.emit()
				phase='wait'
				held_from=-1.0
				loose_line=0.0 if _cast_rig=='lure' else (LOOSE_WEIGHT if weighed() else LOOSE_FLOAT)
				_spent=''
				robbed=false
				_settling=Vector3.ZERO
				# Sight casting is judged as the rig touches the water, before
				# the species is drawn or the wait is rolled.
				_sight_cast_alarm=false
				if _sight_cast_state!=null and world!=null:
					var sight_weather:=str(bite_conditions.get('weather','clear'))
					spot_conditions=Spots.conditions(world,target,Time.get_ticks_msec(),sight_weather)
					_read_schools(world,target)
					var sight:Dictionary=_sight_cast_state.landing(target)
					if not Array(sight.get('alarmed',[])).is_empty(): _sight_cast_alarm=true
					var ahead:=str(sight.get('ahead',''))
					if ahead!='':
						_sight_ahead_species=ahead
						_sight_ahead_uid=int(sight.get('ahead_uid',-1))
						_sight_ahead_left=SightFish.AHEAD_S
						_apply_sight_ahead()
				# A working shop decides bait; otherwise B and N choose it for free.
				var bait_name: String=_cast_loadout['bait'] if _managed_cast and not _free_bait else chosen_bait()
				var bite_bait:=_bite_bait(bait_name)
				_cast_bait=bite_bait
				_drop_dug()
				if worm_source!=null and _spot_place==WormDig.PLACE and bite_bait==WormDig.BAIT:
					_dug_kind=worm_source.reserve()
				if (_free_bait or not _managed_cast) and _cast_rig!='lure' and counts_bait() and bite_bait!=purse.FREE and purse.has_bait(bite_bait):
					purse.use(bite_bait)
					_spent=bite_bait
					if purse.left(bite_bait)==0: notice.emit('%s 미끼를 다 썼어요' % Baits.WORDS[bite_bait])
				# Chummed water: read what this cast gathered, then feed the spot.
				gathered=0.0
				if _spot_place in Groundbait.PLACES and _cast_rig!='lure':
					gathered=ground.gathered(target)
					ground.feed(target,float(Baits.CHUM.get(bite_bait,1.0)))
				elif Chum.FLOWING.has(_spot_place) and _cast_rig!='lure': _chum_in(bait_name)
				timer=-_bite_wait_seconds()
				if _sight_cast_alarm and _cast_rig!='lure': timer/=.3
				if boils!=null: spot_conditions.merge(boils.landed(_sea_at(world,target),_sea_at(world,start),str(Rigs.info(_cast_rig).column),_cast_rig=='lure',str(bite_conditions.get('time','day'))),true)
				var drawn:=_draw_species(bite_bait,_cast_rig)
				if drawn<0:
					keep_bait()
					cancel('여기서는 이 채비에 물 물고기가 없어요')
					return
				index=drawn
				timer*=1.0+HOOK_WAIT*(1.0-suits_hook)
				if weighed(): timer-=sink_s()
				spin=null
				story=null
				if _cast_rig=='lure' and world!=null:
					spin=Spinning.new()
					spin.drop(target)
					bob=spin.at
				else:
					_odd_lands()
					_tell_bite(0)
		'wait' when spin!=null:
			if _work_lure(dt,player,world):
				_use_dug_for_bite()
				phase='bite'
				timer=0.0
				drops=false
				felt=&'take'
		'wait' when _visited(dt): pass
		'wait':
			if sunk<1.0: sunk=minf(1.0,sunk+dt/sink_s())
			if taking_in():
				loose_line-=dt*WINDS*wind_scale
				if loose_line<=0.0:
					loose_line=0.0
					reel_up(false,true)
					return
			elif not bail_open and loose_line>LIES: loose_line=maxf(LIES,loose_line-dt*STRAIGHTENS)
			# The fish's time at the bait comes on top of the quiet wait.
			if timer<0 and coming>0.0:
				var held_back:=minf(coming,dt)
				coming-=held_back
				timer-=held_back
			_settling=_settling.lerp(Vector3.ZERO,1.0-exp(-dt*2.6))
			_ride(world)
			if story!=null and timer<0:
				var knock: float=story.begins(told()-dt,told())
				if knock>0.0: felt=&'knock'
			if timer>=0 and story!=null and story.ends!=FloatBite.TAKE:
				# It has had what it wanted, or not: the float says nothing of which.
				robbed=story.ends==FloatBite.STRIP
				_let_be(world)
			elif timer>=0:
				_use_dug_for_bite()
				phase='bite'
				drops=story!=null and (story.bottom_drops() if weighed() else story.style==FloatBite.LIFT)
				taken_up=0.0
				held_from=-1.0

		'bite' when spin!=null:
			# It pulls down and away; a line being wound sets the hook itself.
			bob=spin.at+Vector3(sin(timer*23.0)*.05,-.05-.05*sin(timer*17.0),cos(timer*19.0)*.05)
			if held and not bail_open and timer>TAKE_S: click(true,player,world)
			elif timer>(3.0 if beginner else 1.6):
				# It has let go; the lure is still out there.
				phase='wait'
				timer=0.0
		'bite':
			_ride(world)
			if held and slack_bite():
				taken_up=minf(1.0,taken_up+dt/TAKE_UP_S)
				if taken_up>=1.0:
					# It has had the bait for as long as this took, also where the
					# rod was laid down in between and its clock began again.
					timer=maxf(timer,maxf(strike_window().x,TAKE_UP_S))
					click(true,player,world)
			elif held_from>=0.0:
				if timer-held_from>held_for:
					robbed=true
					held_from=-1.0
					_let_be(world)
			elif timer>strike_window().y: _left_alone(world)
		'retrieve':
			_bring_in(tip,world)
			if phase=='retrieve' and _manual_wind: _takes_moving(dt,player,world)
		'land': _at_bank(dt,player,world)
		'fight':
			if tug!=null:
				_tug_tick(dt,player,world)
				_tug_hud()
				return
			var eye:Transform3D=player.eye.global_transform
			_measure_line(dt,eye,tip if tip!=null else eye.origin)
			var right:Vector3=(target-start).cross(Vector3.UP).normalized()
			var line:Vector3=hook-player.position
			line.y=0.0
			var aim=clampf(player.basis.x.dot(line.normalized())*3.0,-1.0,1.0)
			var steer=clampf(-player.basis.z.dot(right)*3.0+(player.position-start).dot(right),-1.0,1.0)
			var lift=pulling or (not player.wait_for_keys and Input.is_physical_key_pressed(KEY_SPACE))
			var yield_line=bail_open or (not held and not lift and tech.move=='run')
			var was_before: float=state.distance
			var reel=tech.resolve_pull(dt,state,held and not bail_open,beginner,steer,lift,yield_line,line_delta)
			# In the drowned trees the auto tension assist holds at 78 and the
			# strain does not build; the window's grace and slack are counted
			# below, after the fish and the reel have spoken this tick.
			if cover.freezes_strain(beginner):
				tech.strain=0.0
				state.tension=cover.assist(float(state.tension),true)
			_fray(dt)
			var pitch=clampf(player.eye.rotation.x+tech.lift*.85,-1,1)
			state=model.update_fight_state(state,{'time':timer,'reeling':reel,'wind_scale':wind_scale,'rod_aim':aim,'rod_pitch':pitch},_fight_data(),dt)
			if cover.active and beginner:
				tech.strain=0.0
				state.tension=cover.assist(float(state.tension),true)
			if cover.tick(dt,float(state.tension)):
				state.result='leader_break'
				state.broken_part='leader'
				cancel()
				return
			_pace(dt,was_before)
			# Spool progress is along the fixed cast, never a drag from the player.
			_sway=move_toward(_sway,float(state.fish_side)*.7+tech.offset,_swims()*.6*dt)
			_sunk=move_toward(_sunk,tech.dive,.55*dt)
			bob=start.lerp(target,clampf(state.distance/initial,0.0,1.25))+right*_sway
			if cover.active:
				bob+=cover.lean()
			bob.y=.02-.17*_sunk
			hook=bob
			if state.result=='' and state.distance*_per_unit()<=_bank_m: state.result='caught'
			match state.result:
				'caught':
					_to_bank(player,world)
					if phase=='land' and _spot_place in Groundbait.PLACES and _cast_rig!='lure': ground.landed(target)
					elif phase=='land' and Chum.FLOWING.has(_spot_place) and _cast_rig!='lure': chum.landed(target)
				'line_break': cancel('줄이 끊어졌어요. 장력이 높아지면 버튼을 놓아요')
				'slack_lost': cancel('줄이 느슨해져 놓쳤어요')
	_tug_hud()

## The leader's strength against the first hook's, where hooks are told apart.
func _leader_share()->float:
	return Hooks.LEADER[hook_size]/Hooks.LEADER[Hooks.DEFAULT] if Schools.stations_at(_spot_place) else 1.0

## A fish too heavy for its leader wears it as long as the line is worked hard;
## what is left shows as the end of the tension bar. Set at the strike
## (CatchPressure); easing off below FRAY_FROM spares it.
const FRAY_FROM:=45.0
const FRAY_PACE:=.75
func _fray(dt:float)->void:
	var rate:float=state.get('fray',0.0)
	if rate<=0.0: return
	var near:float=float(state.tension)/maxf(float(state.leader),1.0)
	# A fish comes in slower than its line units say (_pace), and is on for longer.
	state.leader=float(state.leader)-FRAY_PACE*rate*dt*clampf((float(state.tension)-FRAY_FROM)/33.0,0.0,1.0)*clampf(4.0*(1.08-near),.25,1.0)
	# Slower as it nears its end, so the strain is seen before it parts.
	if state.leader<float(state.break_limit):
		state.break_limit=state.leader
		state.weakest='leader'

## A tug fight starts where the float was taken, with the cast's line out.
func _begin_tug(native_player=null,native_troll:Dictionary={}) -> void:
	_tug_visual.reset()
	_tug_legacy_bob=Vector3.INF
	_tug_near=false
	if tug_length_cm>0.0:
		hooked_cm=tug_length_cm
	var row: Dictionary=catalog[index]
	var cm:float=hooked_cm
	var grams:float=float(row.get('grams_per_cm3',0.0))*cm*cm*cm
	tug=RustTug.new() if native_player!=null else TugFight.new()
	var fight_seed:int=tug_seed if tug_seed>=0 else randi()
	var leader:float=_leader_share()
	var stages:=Vector3i.ZERO
	var initial_drag:int=tug_drag
	var strength:float=float(_cast_loadout['line_strength'])*leader
	if native_player!=null:
		if RustTug.rated_available():
			stages=_cast_gear_stages if GearStages.valid(_cast_gear_stages) else effective_gear_stages()
			initial_drag=_cast_rated_drag if _cast_rated_drag>=0 else _rated_drag_for(stages)
			# Approved native hook rating, preserving any old reinforced-line
			# leader bonus rather than weakening a previously bought setup.
			strength=maxf(strength,float(Hooks.LEADER[hook_size])/.03)
		else:
			tug_drag=mini(tug_drag,Hooks.safe_drag(hook_size))
			initial_drag=tug_drag
	tug.setup(fight_seed,grams*.001,float(row.get('speed',1.0)),float(row.get('difficulty',24.0)),
		str(row.get('pattern','steady')),strength,maxf(_tug_cast_m,4.0),
		cast_depth_m if cast_depth_m>0.0 else 3.0,initial_drag)
	if not native_troll.is_empty():
		# v3 accepts a fixed sea column and exact initial submerged fish point.
		# Do not use the freshwater default .8 m or the 12 m Classic clamp.
		tug.fy=native_troll.cast_m
		tug.fz=native_troll.lure_depth_m
		tug.depth_max=native_troll.water_depth_m
	if native_player!=null:
		var away:=Vector3(target.x-start.x,0,target.z-start.z).normalized()
		var offset:Vector3=native_player.global_position-start
		var feet:=Vector2(offset.dot(away.cross(Vector3.UP)),offset.dot(away))
		wear_slot=hand_slot()
		if wear_slot<0 or not equipment.broken(wear_slot).is_empty():
			wear_slot=-1
			tug=null
			cancel('채비를 확인하세요 · U 장비')
			return
		tug.wear=equipment.rows[wear_slot].duplicate()
		var capacity:float=_native_capacity_m() if native_troll.is_empty() else native_troll.capacity_m
		if GearStages.valid(stages):
			# Recheck the retained drag for the actual cast's wound radius and
			# weakest remaining line. The wheel can deliberately exceed it later.
			var at:=Vector3(-feet.x,-tug.fz,feet.y-tug.fy)
			var length:=RustTug.initial_line_m(at)
			var remaining:=minf(tug.line_limit*(1.0-tug.wear[2]),GearStages.line_kgf(stages)*(1.0-tug.wear[1]))
			# For this fight only: a new leader gets the angler's own clicks back.
			tug.drag_step=mini(initial_drag,GearStages.safe_step(stages,remaining,capacity,length,.85))
		if not tug.begin_native(row.species_id,fight_seed,feet,Hooks.fray(hook_size,grams*.001),capacity,grams*.001,float(row.get('speed',1.0)),row,stages,not native_troll.is_empty()):
			wear_slot=-1
			tug=null
			cancel('채비를 초기화하지 못했어요')
			return
	_tug_wheel=0
	initial=tug.line
	state={'fish':row,'distance':tug.line,'slack':0.0,'tension':0.0,'stamina':100.0,'result':''}

## One step of a tug fight: the buttons, the wheel and where the angler
## stands and points the rod go in; the fish, the line and the rod come out.
func _tug_tick(dt:float,player,world=null) -> void:
	if tug is RustTug and tug.result=='landed':
		# A terminal native frame cannot be advanced again. If no reachable
		# bank was found, retain it while the player walks to a landing point.
		_tug_wheel=0
		_native_to_bank(player,world)
		return
	var away:Vector3=Vector3(target.x-start.x,0.0,target.z-start.z).normalized()
	var right:=away.cross(Vector3.UP)
	# Walker has already resolved the actual step against terrain, colliders and the cast leash.
	var moved:Vector3=player.global_position-start
	var feet:=Vector2(moved.dot(right),moved.dot(away))
	var line:Vector3=right*(tug.fx-feet.x)+away*(tug.fy-feet.y)
	# The rod points where the angler looks; looking past the fish to one side
	# pulls from the other.
	var aim:float=clampf(player.global_basis.x.dot(line.normalized())*3.0,-1.0,1.0) if line.length()>.01 else 0.0
	var lift:bool=pulling or (not player.wait_for_keys and Input.is_physical_key_pressed(KEY_SPACE))
	var reel:bool=held and not bail_open
	var notches:=_tug_wheel
	_tug_wheel=0
	if tug is RustTug:
		var facing:Vector3=-player.global_basis.z
		var yaw:=atan2(facing.dot(right),facing.dot(away))
		if not tug.advance_native(dt,reel,lift,notches,yaw,bail_open,feet,wind_scale):
			cancel('채비 동작이 중단됐어요')
			return
		state['rod_curve']=tug.curve
		state['drag_clicks']=tug.clicks
	else:
		tug.step(dt,reel,lift,notches,-aim*TugFight.ROD_SWEEP,bail_open,feet,wind_scale)
	if tug is RustTug and GearStages.valid(tug.gear_stages):
		if notches!=0:
			_rated_drag_hook=hook_size
			_rated_drag_gear=tug.gear_stages
			_rated_drag=tug.drag_step
	else:
		tug_drag=tug.drag_step
	var share:float=tug.tension/maxf(tug.limit(),.01)
	state.distance=tug.line
	state.tension=tug.ratio*line_limit() if tug is RustTug else share*92.0
	state.stamina=tug.stamina*100.0
	state.slack=tug.slack_time
	tech.winding=reel and tug.reel_rate>.05
	tech.grip=move_toward(tech.grip,1.0 if reel else 0.0,dt*7.5)
	tech.lift=tug.rod
	tech.side=0.0
	tech.brake=tug.slip>.05
	tech.dive=clampf(tug.fz/tug.depth_max,0.0,1.0)
	# Perspective only: resolve the actual visible water reach along the
	# live horizontal fish bearing, not merely the cast's longitudinal out.
	var out:float=tug.fy-feet.y
	var near:=maxf(_tug_cast_m,4.0)
	var drawn:Vector3=away*out+right*(tug.fx-feet.x)
	# Original scalar center is also the canonical pose input for the
	# existing Landing visual state machine. It must not inherit a held
	# projected center, because terminal retries use the original lip.
	var squeeze:=1.0 if out<=near else minf(near+.35*(out-near),near*1.6)/out
	var legacy_draw:=drawn*squeeze
	if legacy_draw.length()<_bank_m: legacy_draw=legacy_draw.normalized()*_bank_m
	_tug_legacy_bob=player.global_position+legacy_draw
	_tug_legacy_bob.y=.02-.17*tech.dive
	_tug_near=drawn.length()<=near
	if tug.result=='landed': bob=_tug_legacy_bob
	else: bob=_tug_visual.project(world,player.global_position,drawn,out,near,_bank_m,target,dt)
	bob.y=.02-.17*tech.dive
	hook=bob
	if tug.result.is_empty():
		return
	state.result='caught' if tug.result=='landed' else tug.result
	if tug.result=='landed':
		if tug is RustTug: _native_to_bank(player,world)
		else: _to_bank(player,world)
	else:
		# The wear vector is still the single save authority. A spool-out
		# records which actual component failed without another damage pass.
		if tug is RustTug and tug.result=='spool_out':
			state['spool_part']=tug.broken_part
		var frayed:bool=tug is RustTug and tug.result=='leader_break' and Hooks.outmatched(hook_size,tug.weight)>0.0
		cancel(FRAYED if frayed else TUG_LOST.get(tug.result,''))

func _native_to_bank(player,world) -> void:
	var nearest:=Vector3.INF
	var at_sea:bool=world!=null and world.has_method('boat_at') and player is Node3D and player.is_inside_tree()
	if at_sea:
		nearest=_sea_terminal_anchor(player.global_position,player.eye.global_position.y,world,player,hook)
		# Even if every route is currently blocked, enter the physical
		# landing stance at actual water and wait/replan safely.
		if not nearest.is_finite(): nearest=_sea_nearest_water(player.global_position,player.eye.global_position.y,world,player,hook,POLE_M)
	_to_bank(player,world,nearest)
	if phase=='land' and at_sea:
		_sea_begin_terminal_guide(player,world)
	if phase!='land' or _legacy_native_route(): return
	if _spot_place in Groundbait.PLACES: ground.landed(target)
	elif Chum.FLOWING.has(_spot_place): chum.landed(target)

# --- How fast a fish moves -------------------------------------------------------

## The ordinary fight counts line in its own units, with a cast's length as so
## many of them. In metres it used to run at five or six a second; nothing on a
## hand reel comes in like that, and no fish of these sizes keeps that up.
## Half a kilo and heavier keep this old pace; lighter fish come in faster.
const SLOWER:=.27
const SLOWER_LIGHT:=1.0
const SLOWER_FULL_KG:=.5
## Line a hand reel takes in at the ordinary crank (m/s).
const WINDS:=1.05
var _sway:=0.0
var _sunk:=0.0

func _fish_weight_kg()->float:
	if catalog is Array and index>=0 and index<catalog.size() and catalog[index] is Dictionary:
		return CatchPressure.weight_kg(catalog[index],hooked_cm)
	return 0.0

func _fish_slower()->float:
	return lerpf(SLOWER_LIGHT,SLOWER,clampf(_fish_weight_kg()/SLOWER_FULL_KG,0.0,1.0))

func _per_unit()->float:
	return Vector2(target.x-start.x,target.z-start.z).length()/maxf(initial,1.0)

## What a fish of this length can do with a line on it (m/s).
func _swims()->float:
	return clampf(.55+hooked_cm*.018,.6,1.9)

func _pace(dt:float,was:float)->void:
	var gone:float=(float(state.distance)-was)*_per_unit()*_fish_slower()
	gone=clampf(gone,-WINDS*sqrt(maxf(wind_scale,.5))*dt,_swims()*dt)
	state.distance=maxf(0.0,was+gone/maxf(_per_unit(),.001))
	if state.result=='caught': state.result=''

# --- At the bank -----------------------------------------------------------------

## A fish wound in is not yet a fish caught. It lies at the bank on a short
## line, resting and kicking by turns. A small one is lifted out with the rod
## and taken in the hand; one too heavy for that is netted. A fish that kicks
## as the net comes goes back out, and has to be wound in again.
const BANK_M:=.90
## A short physical reach, not a distance from a distant patch of water.
const NET_REACH:=1.75
## A sea wall's net draws out like the real ones (5 to 6 m), from this far up.
const HIGH_M:=1.1
const HIGH_REACH:=3.3
const LONG_POLE_M:=5.6
const HANDS_M:=1.25
const POLE_M:=3.25 # A downward net from a 2 m quay; lateral reach stays 1.75 m.
const NET_CM:=55.0
## Of what the leader holds, how much can be swung through the air: a fish that
## throws itself about pulls three times its weight.
const NET_SHARE:=.3
const LIFT_S:=.9
const HAND_S:=.55
const NET_S:=.62
const NET_UP_S:=1.0
## With the rod alone a heavy fish parts the leader in about this long (s):
## time to see the rod buckle, hear the line sing and let it back down.
const SNAP_S:=3.0
## How far off the bank it can still be lifted or netted from (m).
const WITHIN:=.35
var bank_at:=Vector3.ZERO
var _bank_m:=BANK_M
const BANK_SCAN_M:=9.0
## The nearest water along the cast a fish can lie in: farther out where the
## angler stands back from the edge.
func _bank_from(world,player=null)->float:
	var way:Vector3=((target-start)*Vector3(1,0,1)).normalized()
	var found:=_water_along(start,start.y,way,world,player)
	if found>0.0: return found
	if _spot_place!='sanbit_reservoir': return BANK_M
	# A legal cast can clear a whole pier. Only when the nearby scan missed,
	# find open water on the accepted cast, no farther than the splash.
	var cast_m:=Vector2(target.x-start.x,target.z-start.z).length()
	if cast_m<BANK_SCAN_M: return BANK_M
	var space=player.get_world_3d().direct_space_state if player is Node3D and player.is_inside_tree() else null
	var far:=BANK_SCAN_M
	var first:=-1.0
	var last_open:=-1.0
	while true:
		var at:Vector3=start+way*far
		if not world.cast_blocked(at) and _bank_water_at(at,start.y,world,space):
			if first<0.0: first=far
			last_open=far
			# Leave space for the fish's head and turn, not just its centre.
			if far-first>=.60: break
		elif first>=0.0: break
		if far>=cast_m: break
		far=minf(far+.15,cast_m)
	return last_open if last_open>0.0 else BANK_M

func _bank_water_at(at:Vector3,eye:float,world,space)->bool:
	if world.height(at.x,at.z)>-.08: return false
	if space==null: return true
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(at.x,eye+.4,at.z),Vector3(at.x,-.02,at.z))).is_empty()

## How far out from `from` along `way` open water in view begins, or -1 when
## none does within reach. `eye` is the eye's height over the water.
func _water_along(from:Vector3,eye:float,way:Vector3,world,player,maximum:=BANK_SCAN_M)->float:
	if world==null: return BANK_M
	var space=player.get_world_3d().direct_space_state if player is Node3D and player.is_inside_tree() else null
	var far:=BANK_M
	while far<maximum:
		if _bank_water_at(from+way*far,eye,world,space): return far
		far+=.15
	return -1.0
var bank_away:=Vector3.FORWARD
## Whether there is water before the feet to take it from.
var in_reach:=true
## Metres it has gone out again; 0 at the bank.
var gap:=0.0
var raised:=0.0
## Seconds since the net was put in, or since it had the fish; below zero, not.
var net_in:=-1.0
var netted:=-1.0
## Seconds since the hand went out for it, below zero before.
var reached:=-1.0
var kicking:=false
var _mood:=0.0
var _bank_dice:=RandomNumberGenerator.new()

func needs_net()->bool:
	var row:Dictionary=catalog[index]
	return hooked_cm>=NET_CM or float(row.get('grams_per_cm3',0.0))*pow(hooked_cm,3.0)*.001>=NET_SHARE*float(Hooks.LEADER[hook_on()])

## In the hand or in the net: nothing is left for the angler to do.
func in_hand()->bool: return phase=='land' and (reached>=0.0 or netted>=0.0)

## Where the angler stood when the fish's place at the bank was found.
var _moored_from:=Vector3.INF
# The last actual foot anchor used by the bank solver, not its transient
# mooring-search origin. Input may check the net between physics ticks.
var _bank_feet:=Vector3.INF
# Only the moving ocean boat uses a ray-confirmed route around its hull.
var _sea_bank_path:Array[Vector3]=[]
var _sea_plan_wait:=0.0
var _sea_terminal_escape:=false
var _sea_terminal_guiding:=false
var _sea_terminal_active:=false
var _sea_terminal_path_valid:=false
var _sea_net_terminal_route:=false
## Finds the fish its place in the water before these feet. False when there
## is none.
func _moor(feet:Vector3,world,player)->bool:
	var eye:float=player.eye.global_position.y if player!=null and player.get('eye') is Node3D and player.eye.is_inside_tree() else start.y
	var way:=((hook-feet)*Vector3(1,0,1)).normalized()
	if way==Vector3.ZERO: way=bank_away
	var far:=_water_along(feet,eye,way,world,player)
	if (world==null or not world.has_method('boat_at')) and far>=0.0 and far<=HIGH_REACH and not _pole_clear(feet,feet+way*far,player): far=-1.0
	# From a timber pier the closest open water can be beside the cast.
	# Search only within arm/net reach, not more nine-metre sight rays.
	var arm:=HIGH_REACH if feet.y>=HIGH_M else NET_REACH
	if world!=null and not world.has_method('boat_at') and (far<0.0 or far>arm):
		var forward:=way
		for degrees:float in [-30.,30.,-60.,60.,-90.,90.]:
			var aside:=forward.rotated(Vector3.UP,deg_to_rad(degrees))
			var side_m:=_water_along(feet,eye,aside,world,player,arm+.001)
			if side_m<0.0 or not _pole_clear(feet,feet+aside*side_m,player): continue
			var edge:=feet+aside*side_m
			# Never guide the line around to the opposite side through land
			# or a pier. A short swim towards the original fish must be open.
			var to_fish:=((hook-edge)*Vector3(1,0,1)).normalized()
			if _water_along(edge,eye,to_fish,world,player,BANK_M+.001)<0.0: continue
			if far<0.0 or side_m<far:
				way=aside
				far=side_m
	if far<0.0:
		_moored_from=feet # Wait for a real step before scanning this dry spot again.
		return false
	bank_at=feet+way*far
	bank_at.y=0
	_moored_from=feet
	return true

func _to_bank(player,world=null,terminal_bank:=Vector3.INF)->void:
	var feet:Vector3=player.global_position if is_instance_valid(player) and player is Node3D and player.is_inside_tree() else start
	_bank_feet=feet
	bank_away=((hook-feet)*Vector3(1,0,1)).normalized()
	if bank_away.length()<.5: bank_away=((target-start)*Vector3(1,0,1)).normalized()
	if terminal_bank.is_finite():
		bank_at=terminal_bank
		_moored_from=feet
	elif _bank_m>=BANK_SCAN_M and world!=null:
		# The fish waits beyond this long pier; the angler walks to it.
		# Use the measured cast line, not a new ray from moving feet.
		bank_at=start+((target-start)*Vector3(1,0,1)).normalized()*_bank_m
		bank_at.y=0.0
		_moored_from=feet
	elif not _moor(feet,world,player):
		# No water by the feet here to bring it to: it stays on the line.
		state.result=''
		return
	phase='land'
	_sea_bank_path.clear()
	_sea_plan_wait=0.0
	_sea_terminal_escape=false
	_sea_terminal_guiding=false
	_sea_terminal_active=false
	_sea_terminal_path_valid=false
	_sea_net_terminal_route=false
	timer=0.0
	# Retain the remaining line: entering this state is not an instant
	# teleport from the fish's position to the net.
	var to_fish:Vector3=(hook-bank_at)*Vector3(1,0,1)
	gap=to_fish.length()
	if gap>.01 or (terminal_bank.is_finite() and gap>0.0): bank_away=to_fish/gap
	in_reach=_bank_reachable(feet,player)
	bob=bank_at+bank_away*gap
	hook=bob
	if world!=null and world.has_method('boat_at') and not _sea_fish_wet(player,world): in_reach=false
	raised=0.0
	net_in=-1.0
	netted=-1.0
	reached=-1.0
	kicking=false
	pulling=false
	_bank_dice.seed=appearance_seed+1
	_mood=_bank_dice.randf_range(1.6,3.0)
	state.result=''
	state.tension=24.0
	state.erase('rod_curve')
	tech.lift=0.0
	tech.side=0.0
	tech.brake=false
	tech.move='rest'
	tech.dive=0.0

## The net goes in under it. Too far out, there is nothing to put it under.
# The rod is 2.16 m. It can lift a light fish up a low rock on the short
# leader; the net cannot telescope sideways or through a high bank.
const ROD_REACH:=2.16
const SHORT_LEADER:=1.2
func _reachable_at(feet:Vector3,at:Vector3,net:bool)->bool:
	var planar:=Vector2(at.x-feet.x,at.z-feet.z).length()
	var direct:=Vector2(planar,feet.y+.85-at.y).length()
	if planar<=(NET_REACH if net else ROD_REACH) and direct<=(POLE_M if net else ROD_REACH+SHORT_LEADER): return true
	# From a wall or a high rock the pole is drawn out to its full length, and
	# a light fish is wound up on the line. The boat's rail has its own rules.
	return _spot_place!='open_sea' and feet.y-at.y>=HIGH_M and planar<=HIGH_REACH and direct<=LONG_POLE_M

func _bank_reachable(feet:Vector3,player=null)->bool:
	return _reachable_at(feet,bank_at,needs_net()) and _pole_clear(feet,bank_at,player)

## The long pole goes out level from the hands, over a rail or the edge of the
## deck, and down to the water. A wall or a post as high as the hands stops it.
func _pole_clear(feet:Vector3,at:Vector3,player)->bool:
	# The boat's rail has its own rules, and its own net.
	if _spot_place=='open_sea' or Vector2(at.x-feet.x,at.z-feet.z).length()<=NET_REACH: return true
	if not player is CollisionObject3D or not player.is_inside_tree(): return true
	var hands:=feet+Vector3.UP*HANDS_M
	var ask:=PhysicsRayQueryParameters3D.create(hands,Vector3(at.x,hands.y,at.z),player.collision_mask,[player.get_rid()])
	return player.get_world_3d().direct_space_state.intersect_ray(ask).is_empty()

func _within_hand(net:=false)->bool:
	var fish_at:=bank_at+bank_away*gap
	return _bank_feet.is_finite() and in_reach and gap<=WITHIN and _reachable_at(_bank_feet,fish_at,net or needs_net())

func _sea_fish_wet(player,world)->bool:
	if not is_instance_valid(world) or not player is Node3D or not player.is_inside_tree(): return false
	return _bank_water_at(bank_at+bank_away*gap,player.eye.global_position.y,world,player.get_world_3d().direct_space_state)

## The scoop is above actual water for its entire motion, not just on
## the SPACE event. Check the current feet and logical centre each time.
func _sea_net_geometry_valid(player,world)->bool:
	if not is_instance_valid(world) or not player is Node3D or not player.is_inside_tree(): return false
	var feet:Vector3=player.global_position
	var fish_at:=bank_at+bank_away*gap
	if not _bank_reachable(feet) or not _reachable_at(feet,fish_at,true): return false
	return _bank_water_at(fish_at,player.eye.global_position.y,world,player.get_world_3d().direct_space_state)

func _sea_abort_net()->void:
	net_in=-1.0
	in_reach=false
	# Do not move the fish or grant the native hull exception to a Classic
	# rod. Only the terminal session that began this scoop can resume it.
	if _sea_net_terminal_route:
		_sea_terminal_guiding=true
		_sea_terminal_active=false
		_sea_terminal_path_valid=false
		_moored_from=Vector3.INF
		_sea_plan_wait=0.0
	_sea_net_terminal_route=false
	bob=bank_at+bank_away*gap
	hook=bob

func use_net(player=null,world=null)->void:
	if phase!='land' or not in_reach or net_in>=0.0 or netted>=0.0 or reached>=0.0 or not _within_hand(true) or raised>=.05: return
	# The moving boat's net must reach water, not pass through its hull.
	# Recheck on the input event: bank interpolation and the boat can move
	# between physics ticks. The visual lip (hook) is not the fish's centre.
	var game:=get_parent()
	var at_sea:bool=world!=null and world.has_method('boat_at')
	if is_instance_valid(game) and game.get('f')==self:
		at_sea=game.get('map_id')=='open_sea'
		if at_sea:
			player=game.get('p')
			world=game.get('w')
	if at_sea:
		if _sea_terminal_escape or not _sea_net_geometry_valid(player,world): return
		_sea_net_terminal_route=_sea_terminal_guiding
	net_in=0.0
	if at_sea: _sea_terminal_active=false

## A shore point can be wet while the path to it passes under the hull.
## Sample the whole segment, not just the seabed or its endpoint.
func _sea_water_segment(a:Vector3,b:Vector3,eye:float,world,space)->bool:
	var pieces:=maxi(1,ceili(a.distance_to(b)/.12))
	for i in pieces+1:
		if not _bank_water_at(a.lerp(b,float(i)/pieces),eye,world,space): return false
	return true

## A native terminal distance may be beside the feet but directly below
## the moving deck. The dry projection is admissible only beneath the
## actual boat's collision tree, never beneath an islet or another object.
func _sea_hull_at(at:Vector3,eye:float,world,player)->bool:
	if world.height(at.x,at.z)>-.08 or not player is Node3D or not player.is_inside_tree(): return false
	if not world.has_method('boat_at'): return false
	var ray:=PhysicsRayQueryParameters3D.create(Vector3(at.x,eye+.4,at.z),Vector3(at.x,-.02,at.z),0xffffffff,[player.get_rid()])
	var hit:Dictionary=player.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty(): return false
	var collider=hit.get('collider')
	return collider is Node and preload('res://maps/WaterBlocks.gd').boat_owns_collision(world,collider)

## A terminal native fish may swim below the real boat to the chosen
## outboard rail, even across a wet/hull/wet sequence. Never grant the
## exception to land, an islet, or a ray hitting a different collision tree.
func _sea_terminal_segment(a:Vector3,b:Vector3,eye:float,world,player)->bool:
	var space=player.get_world_3d().direct_space_state
	var pieces:=maxi(1,ceili(a.distance_to(b)/.12))
	for i in pieces+1:
		var at:=a.lerp(b,float(i)/pieces)
		if not _bank_water_at(at,eye,world,space) and not _sea_hull_at(at,eye,world,player): return false
	return true

func _sea_begin_terminal_guide(player,world)->void:
	var eye:float=player.eye.global_position.y
	var space=player.get_world_3d().direct_space_state
	var fish_at:=bank_at+bank_away*gap
	_sea_terminal_guiding=true
	_sea_terminal_path_valid=_bank_water_at(bank_at,eye,world,space) and _sea_terminal_segment(fish_at,bank_at,eye,world,player)
	_sea_terminal_active=_sea_terminal_path_valid and gap>.001
	_sea_terminal_escape=not _bank_water_at(fish_at,eye,world,space)
	if _sea_terminal_escape or not _sea_terminal_path_valid: in_reach=false
	if not _sea_terminal_path_valid: _moored_from=Vector3.INF

## The angler chooses a side by walking there. Do not steer the fish using
## the rendered specimen's lip: that point moves with the animation.
func _sea_nearest_water(feet:Vector3,eye:float,world,player,preferred:=Vector3.INF,maximum:=NET_REACH+.001)->Vector3:
	var best:=Vector3.INF
	var closest:=INF
	var old_distance:=INF
	for i in 24:
		var way:=Vector3.FORWARD.rotated(Vector3.UP,world.helm.yaw+i*TAU/24.0)
		var far:=_water_along(feet,eye,way,world,player,maximum)
		if far<0.0: continue
		var at:=feet+way*far
		at.y=0.0
		var from_old:=at.distance_squared_to(preferred if preferred.is_finite() else bank_at)
		if far<closest-.001 or (absf(far-closest)<.001 and from_old<old_distance):
			best=at
			closest=far
			old_distance=from_old
	return best

## Try candidates in increasing real horizontal foot distance, breaking
## a same-radius tie by proximity to the unchanged fish. A wet point with
## an obstructed route is not eligible, even if it was the closest ray.
## The radial/angle grid is finite; never bypass a nonboat obstruction.
func _sea_terminal_anchor(feet:Vector3,eye:float,world,player,fish_at:Vector3)->Vector3:
	var space=player.get_world_3d().direct_space_state
	if not _bank_water_at(fish_at,eye,world,space) and not _sea_hull_at(fish_at,eye,world,player): return Vector3.INF
	var far:=BANK_M
	while far<POLE_M:
		var candidates:Array[Vector3]=[]
		for i in 24:
			var way:=Vector3.FORWARD.rotated(Vector3.UP,world.helm.yaw+i*TAU/24.0)
			var at:=feet+way*far
			at.y=0.0
			if _bank_water_at(at,eye,world,space): candidates.append(at)
		candidates.sort_custom(func(a:Vector3,b:Vector3)->bool: return a.distance_squared_to(fish_at)<b.distance_squared_to(fish_at))
		for at in candidates:
			if _sea_terminal_segment(fish_at,at,eye,world,player): return at
		far+=.15
	return Vector3.INF

## Search the four outside corners of the real hull. A segment is admitted
## only after the same water rays used by the landing gate have confirmed it.
func _sea_route(goal:Vector3,eye:float,world,space)->Array[Vector3]:
	var route:Array[Vector3]=[]
	if _sea_water_segment(bank_at,goal,eye,world,space):
		route.append(goal)
		return route
	var corners:Array[Vector3]=[]
	for x in [-world.HALF_BEAM-.35,world.HALF_BEAM+.35]:
		for z in [world.BOW_Z-.35,world.STERN_Z+.35]:
			corners.append(Basis(Vector3.UP,world.helm.yaw)*Vector3(x,0,z))
	var length:=INF
	for a in corners:
		if not _sea_water_segment(bank_at,a,eye,world,space): continue
		if _sea_water_segment(a,goal,eye,world,space):
			var one:=bank_at.distance_to(a)+a.distance_to(goal)
			if one<length:
				length=one
				route.assign([a,goal])
		for b in corners:
			if a==b: continue
			var two:=bank_at.distance_to(a)+a.distance_to(b)+b.distance_to(goal)
			if two>=length: continue
			if _sea_water_segment(a,b,eye,world,space) and _sea_water_segment(b,goal,eye,world,space):
				length=two
				route.assign([a,b,goal])
	return route

## Re-anchoring is a coordinate change, not a fish movement. The physical
## centre is preserved exactly while its distance and bearing are reset.
func _sea_set_fish(at:Vector3)->void:
	var offset:=at-bank_at
	gap=offset.length()
	if gap>0.0: bank_away=offset/gap

## The terminal fish's actual centre swims to the nearest current rail.
## Every advance is bounded and ray-confirmed; changing rails changes the
## destination, never the logical fish position. The ordinary bank route
## below continues to require open water only.
func _sea_terminal_guide(dt:float,feet:Vector3,world,player)->void:
	if not player is Node3D or not player.is_inside_tree(): return
	var eye:float=player.eye.global_position.y
	var space=player.get_world_3d().direct_space_state
	var fish_at:=bank_at+bank_away*gap
	_sea_plan_wait=maxf(0.0,_sea_plan_wait-dt)
	if _sea_plan_wait<=0.0 and feet.distance_to(_moored_from)>.12:
		_sea_plan_wait=.16
		_moored_from=feet
		var nearest:=_sea_terminal_anchor(feet,eye,world,player,fish_at)
		_sea_terminal_path_valid=nearest.is_finite()
		if _sea_terminal_path_valid:
			bank_at=nearest
			_sea_set_fish(fish_at)
			_sea_terminal_active=gap>.001
		else:
			_sea_terminal_active=false
			_moored_from=Vector3.INF
			_sea_plan_wait=.32
	if _sea_terminal_active:
		var led:=fish_at.move_toward(bank_at,dt*2.2)
		if _bank_water_at(bank_at,eye,world,space) and _sea_terminal_segment(fish_at,led,eye,world,player):
			_sea_set_fish(led)
		else:
			_sea_terminal_path_valid=false
			_sea_terminal_active=false
			_moored_from=Vector3.INF
	var wet:=_bank_water_at(bank_at+bank_away*gap,eye,world,space)
	_sea_terminal_escape=not wet
	if gap<=.001 and wet and _sea_terminal_path_valid:
		_sea_terminal_active=false
		_moored_from=feet
	kicking=false
	in_reach=wet and _sea_terminal_path_valid and _bank_reachable(feet,player)
	bob=bank_at+bank_away*gap
	hook=bob

func _sea_remoor(dt:float,feet:Vector3,world,player)->void:
	if not player is Node3D or not player.is_inside_tree(): return
	var space=player.get_world_3d().direct_space_state
	var eye:float=player.eye.global_position.y
	_sea_plan_wait=maxf(0.0,_sea_plan_wait-dt)
	if feet.distance_to(_moored_from)>.12 and _sea_plan_wait<=0.0:
		_sea_plan_wait=.16
		_moored_from=feet
		var goal:=_sea_nearest_water(feet,eye,world,player)
		_sea_bank_path.clear()
		if goal.is_finite(): _sea_bank_path=_sea_route(goal,eye,world,space)
	if _sea_bank_path.is_empty(): return
	var goal:=_sea_bank_path[0]
	var led:=bank_at.move_toward(goal,dt*2.2)
	var fish_at:=bank_at+bank_away*gap
	var led_fish:=led+bank_away*gap
	if not _sea_water_segment(bank_at,led,eye,world,space):
		# A moving hull may close a route. The next bounded replan uses
		# its current actual orientation, not a stale waypoint.
		_moored_from=Vector3.INF
		return
	if not _sea_water_segment(fish_at,led_fish,eye,world,space) or not _sea_water_segment(led,led_fish,eye,world,space):
		# Keep the fish in its old water while winding removes the gap.
		return
	bank_at=led
	if bank_at.distance_to(goal)<.001: _sea_bank_path.pop_front()

func _at_bank(dt:float,player,world)->void:
	var winding:bool=held and not bail_open
	tech.winding=winding and gap>0.0
	tech.grip=move_toward(tech.grip,1.0 if winding else 0.0,dt*7.5)
	if reached>=0.0 or netted>=0.0:
		if reached>=0.0: reached+=dt
		else: netted+=dt
		state.tension=move_toward(float(state.tension),4.0,60.0*dt)
		if reached>=HAND_S or netted>=NET_UP_S: _landed_at_bank()
		return
	# The angler steps along the edge and the fish is led after; where there is
	# no water before the feet it cannot be lifted or netted.
	if is_instance_valid(player) and player is Node3D and player.is_inside_tree(): _bank_feet=player.global_position
	var feet:=_bank_feet
	var at_sea:bool=world!=null and world.has_method('boat_at')
	if at_sea and net_in>=0.0 and not _sea_net_geometry_valid(player,world):
		_sea_abort_net()
		return
	if not feet.is_finite():
		in_reach=false
		return
	if at_sea:
		if _sea_terminal_guiding and net_in<0.0 and raised<=.05 and (_sea_terminal_active or not _sea_terminal_path_valid or feet.distance_to(_moored_from)>.12):
			_sea_terminal_guide(dt,feet,world,player)
			return
		if not _sea_terminal_guiding and raised<=.05 and net_in<0.0: _sea_remoor(dt,feet,world,player)
	elif _bank_m>=BANK_SCAN_M:
		# Keep the verified outboard anchor. Leading it through the planks
		# toward approaching feet would give the net a dry shortcut.
		_moored_from=feet
	elif feet.distance_to(_moored_from)>.12 and raised<=.05 and net_in<0.0:
		var was:=bank_at
		var toward:Vector3=((bank_at-feet)*Vector3(1,0,1)).normalized()
		if toward!=Vector3.ZERO: bank_away=toward
		var found:=_moor(feet,world,player)
		if found:
			var led:=was.move_toward(bank_at,dt*2.2)
			if world==null or world.height(led.x,led.z)<=-.05:
				if led.distance_to(bank_at)>.02: _moored_from=Vector3.INF
				bank_at=led
			else: bank_at=was
		else: bank_at=was
	# A blocked search for *another* spot does not make the old fish
	# unreachable when it is still beside the angler in open water.
	in_reach=_bank_reachable(feet,player) and (not at_sea or _sea_fish_wet(player,world))
	_mood-=dt
	if _mood<=0.0 and raised<=.05:
		kicking=not kicking
		_mood=_bank_dice.randf_range(.7,1.3) if kicking else _bank_dice.randf_range(2.2,4.4)
	# A kick takes it out a little; left alone it stays there.
	if _bank_m>=BANK_SCAN_M and gap<=.001:
		# Once wound to the outboard edge, a kick goes back out along the
		# open cast, never towards the approaching feet through the deck.
		bank_away=((target-start)*Vector3(1,0,1)).normalized()
	if at_sea and gap<=.001 and _sea_bank_path.is_empty():
		var outward:=((bank_at-feet)*Vector3(1,0,1)).normalized()
		if outward!=Vector3.ZERO: bank_away=outward
	var old_gap:=gap
	if kicking and raised<=.05: gap=maxf(gap,minf(gap+_swims()*.8*dt,2.4))
	elif winding: gap=maxf(0.0,gap-.85*wind_scale*dt)
	if at_sea and gap!=old_gap and player is Node3D and player.is_inside_tree():
		var eye:float=player.eye.global_position.y
		if not _sea_water_segment(bank_at+bank_away*old_gap,bank_at+bank_away*gap,eye,world,player.get_world_3d().direct_space_state): gap=old_gap
	if at_sea and not _sea_fish_wet(player,world): in_reach=false
	if net_in>=0.0:
		if at_sea and not _sea_net_geometry_valid(player,world):
			_sea_abort_net()
			return
		net_in+=dt
		if kicking and net_in>NET_S*.45:
			net_in=-1.0
			_sea_net_terminal_route=false
			gap=maxf(gap,.6)
		elif net_in>=NET_S:
			net_in=-1.0
			_sea_net_terminal_route=false
			netted=0.0
			felt=&'net'
			return
	var lifting:bool=pulling and _within_hand() and net_in<0.0
	var heavy:=needs_net()
	if lifting:
		raised=minf(raised+dt/LIFT_S,.22 if heavy else 1.0)
		kicking=false
	else: raised=maxf(0.0,raised-dt/.45)
	tech.lift=raised if not heavy else raised*2.0
	var most:=line_limit()
	var wanted:=24.0+(30.0 if kicking else 0.0)+(26.0*raised if not heavy else 0.0)
	if lifting and heavy:
		state.tension=float(state.tension)+(most*1.02-24.0)/SNAP_S*dt
		if state.tension>=most:
			state.result='leader_break'
			cancel('무거워서 목줄이 끊어졌어요. 큰 물고기는 뜰채로 떠요')
			return
	else: state.tension=move_toward(float(state.tension),wanted,120.0*dt)
	if raised>=1.0: reached=0.0
	bob=bank_at+bank_away*gap
	hook=bob

func _landed_at_bank()->void:
	var entry:=_catch_entry(index,hooked_cm)
	var cm:float=hooked_cm
	var row:int=index
	if _sight_cast_state!=null and not entry.is_empty():
		_sight_cast_state.took(str(entry.get('species','')),target)
	cancel()
	_landed_entry=entry
	_strung_entries=[]
	for one in strung:
		var its:=entry.duplicate()
		its['cm']=one.cm
		_strung_entries.append(its)
	landed.emit(row,cm)

## In tug mode the bottom gauge (TugGauge) draws the fight; the HUD leaves
## out its ring, arrow, check and cards at the bite and in the fight, and the
## conditions pill in the fight (Hud.gd). The gauge is made at the first fight.
func _tug_hud() -> void:
	if tug==null or tug is RustTug or _tug_gauge!=null:
		return
	_tug_gauge=TugGauge.new()
	_tug_gauge.angling=self
	add_child(_tug_gauge)
