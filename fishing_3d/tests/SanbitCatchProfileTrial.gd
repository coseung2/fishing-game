extends "res://tools/CheckedTree.gd"
## CI: (?m)^SANBIT_PROFILE_SOURCE_TRIAL \{"arm":"candidate","checks":[1-9]\d*,"failures":0,"trace_rows":[1-9]\d*,"trace_sha256":"[0-9a-f]{64}"\}$
## Real Angling methods with fixture-controlled initial phases/seeds.
## This is not a physical-input, Lake, renderer or save-loop assertion.
const PROFILE := "res://scripts/data/SanbitCatchProfile.gd"
const GOLDEN_COUNT := 9
const GOLDEN_CHECKS := 1490
const GOLDEN_TRACE_ROWS := 1012
const INVALID_ID_CHECKS := 26
const GOLDEN_TRACE_SHA256 := "4ec5a906f87f255a89fb6c02e6796076d8f3c0caee2710ce715568c4afdd32fc"
const CMS := [9,52,58,34,40,24,11,60,17]
const GRAMS_PER_CM3 := [.009,.017,.008,.012,.011,.018,.008,.009,.019]
const NAMES := ["mid_latitude_minnow","mid_latitude_carp","mid_latitude_catfish","mid_latitude_bass","mid_latitude_trout_or_salmon","crucian_carp","shiri","northern_snakehead","bluegill"]
const OLD_CHOICES := [[0,0,1,1,2,3,4,5,5,6,6,7,8,8],[0,0,1,1,2,2,3,4,5,5,6,7,7,8,8]]
const BAITS := ["worm","shrimp","minnow","lure"]

var checks := 0
var failures := 0
var trace: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, name: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error("SANBIT_PROFILE_FAIL: "+name)


func _bits(value: float) -> String:
	var bytes := PackedByteArray()
	bytes.resize(8)
	bytes.encode_double(0,value)
	return bytes.hex_encode()


func _run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.is_empty():
		args=PackedStringArray(["candidate"])
	if args.size()!=1 or args[0] not in ["stock","candidate"]:
		printerr("Pass stock or candidate for the private source trial.")
		quit(2)
		return
	var angling: GDScript = load("res://Angling.gd")
	if angling==null or not angling.can_instantiate():
		quit(3)
		return
	var typed: GDScript
	if args[0]=="candidate":
		typed=load(PROFILE)
		if typed==null:
			quit(3)
			return
	var actor=angling.new()
	var species_count: int = actor.catalog.size() if actor.catalog is Array else 0
	_expect(actor.catalog is Array and species_count>=GOLDEN_COUNT,"original catalog count")
	if not actor.catalog is Array or species_count<GOLDEN_COUNT:
		actor.free()
		quit(4)
		return
	var golden_rows: Array = actor.catalog.slice(0,GOLDEN_COUNT)
	var golden_ok: bool = actor.baits==["worm","shrimp","paste","maggot","corn"] and golden_rows.map(func(row):return row.species_id)==NAMES \
		and _bait_pool(golden_rows,"worm")==OLD_CHOICES[0] and _bait_pool(golden_rows,"shrimp")==OLD_CHOICES[1]
	if species_count==GOLDEN_COUNT:
		golden_ok=golden_ok and actor._species_pool("worm")==OLD_CHOICES[0] and actor._species_pool("shrimp")==OLD_CHOICES[1]
	_expect(golden_ok,"original numeric catalog/rig order, bait affinities and bait list")
	_validate_new_species(actor)
	_selection(actor)
	_hook(actor)
	_measurement_reference(typed,actor)
	_new_species_selection(actor)
	if typed!=null:
		_reject_bad_ids(typed,actor)
	var extra: int = species_count - GOLDEN_COUNT
	var base_checks: int = GOLDEN_CHECKS if typed!=null else GOLDEN_CHECKS - 2 * GOLDEN_COUNT - INVALID_ID_CHECKS
	var per_species: int = 140 if typed!=null else 138
	var expected_checks: int = base_checks + per_species * extra + (2 if extra > 0 else 0)
	var expected_rows: int = GOLDEN_TRACE_ROWS + 86 * extra
	var trace_sha := JSON.stringify(trace,"",true,true).sha256_text()
	if checks != expected_checks or trace.size() != expected_rows:
		failures+=1
		push_error("SANBIT_PROFILE_FAIL: check/trace count contract %d/%d != %d/%d" % [checks,trace.size(),expected_checks,expected_rows])
	if species_count == GOLDEN_COUNT and trace_sha != GOLDEN_TRACE_SHA256:
		failures+=1
		push_error("SANBIT_PROFILE_FAIL: golden 9-species trace hash changed")
	print("SANBIT_PROFILE_SOURCE_TRIAL ",JSON.stringify({"arm":args[0],"checks":checks,"failures":failures,
		"trace_rows":trace.size(),"trace_sha256":trace_sha}))
	actor.free()
	quit(0 if failures==0 else 1)


## The game's own bait draw: every species once, twice when it likes the bait.
## The first GOLDEN_COUNT entries are pinned to OLD_CHOICES in _run.
func _bait_pool(catalog: Array, bait_name: String) -> Array:
	var choices := []
	for i in catalog.size():
		choices.append(i)
		if bait_name in catalog[i].baits: choices.append(i)
	return choices


func _validate_new_species(actor) -> void:
	var seen := {}
	for i in GOLDEN_COUNT:
		seen[actor.catalog[i].species_id]=true
	for i in range(GOLDEN_COUNT,actor.catalog.size()):
		var row: Variant = actor.catalog[i]
		var identity_ok: bool = row is Dictionary and typeof(row.get("species_id"))==TYPE_STRING \
			and String(row.species_id)!="" and not seen.has(row.species_id) \
			and typeof(row.get("name"))==TYPE_STRING and String(row.name)!=""
		_expect(identity_ok,"new species identity %d"%i)
		if row is Dictionary and typeof(row.get("species_id"))==TYPE_STRING:
			seen[row.species_id]=true
		var nominal: Variant = row.get("nominal_cm") if row is Dictionary else null
		_expect(nominal is float and is_finite(nominal) and nominal>0.0 and nominal==floorf(nominal),
			"new species integer nominal_cm %d"%i)
		var density: Variant = row.get("grams_per_cm3") if row is Dictionary else null
		_expect(density is float and is_finite(density) and density>0.0,"new species density %d"%i)
		var baits: Variant = row.get("baits") if row is Dictionary else null
		var baits_ok: bool = baits is Array and not baits.is_empty()
		var listed := {}
		if baits_ok:
			for entry: Variant in baits:
				if not (entry is String) or not (String(entry) in BAITS) or listed.has(entry):
					baits_ok=false
					break
				listed[entry]=true
		_expect(baits_ok,"new species bait list %d"%i)


func _selection(actor) -> void:
	for bait in range(2):
		actor.bait=bait
		var pool := _bait_pool(actor.catalog,actor.baits[bait])
		if actor.catalog.size() > GOLDEN_COUNT:
			_expect(actor._species_pool(actor.baits[bait])==pool,"catalog bait pool %s"%actor.baits[bait])
		for round_no in range(128):
			var init := 143001 + bait * 2048 + round_no
			seed(init)
			var expected_pause := -randf_range(11.0,34.0)
			var expected_id: int = pool.pick_random()
			var expected_after := randi()
			seed(init)
			actor.phase="flight"
			actor.start=Vector3(0,2.3,36)
			actor.target=Vector3(0,0,18)
			actor.timer=actor.FLIGHT_S-.005
			actor.tick(.01,null)
			var actual_after := randi()
			_expect(actor.phase=="wait" and actor.index==expected_id and _bits(actor.timer)==_bits(expected_pause)
				and actual_after==expected_after, "actual flight→wait RNG/order %d/%d"%[bait,round_no])
			trace.append(["select",bait,round_no,actor.index,_bits(actor.timer),actual_after])


func _hook(actor) -> void:
	for i in range(actor.catalog.size()):
		var usual_cm: int
		if i < GOLDEN_COUNT:
			usual_cm = CMS[i]
		else:
			var row: Variant = actor.catalog[i]
			var nominal: Variant = row.get("nominal_cm") if row is Dictionary else null
			usual_cm = int(nominal) if nominal is float and is_finite(nominal) and nominal>0.0 else 0
		if usual_cm <= 0:
			_expect(false,"new species nominal_cm before hook %d"%i)
			continue
		for help in [true,false]:
			for when in [.799999,.8,.800001]:
				for n in range(8):
					var init := 90913 + i*8000 + n
					seed(init)
					var expected_cm := _length(randf(),usual_cm)
					var expected_tech_seed := randi()
					var next_global := randi()
					seed(init)
					actor.index=i
					actor.phase="bite"
					actor.timer=when
					actor.beginner=help
					actor.power=.72
					actor.held=false
					actor.click(true,null,null)
					var actual_next := randi()
					var initial: float = (26+.72*22) if help else (36+.72*36)
					_expect(actor.phase=="fight" and actor.held and actor.timer==0 and _bits(actor.hooked_cm)==_bits(expected_cm)
						and actor.tech.rng.seed==expected_tech_seed and actual_next==next_global,
						"actual same hook length, technique RNG and next global random value")
					_expect(_bits(actor.initial)==_bits(initial) and actor.state.fish==actor.catalog[i] and actor.state.fish_depth==.8
						and actor.state.bait_depth==.65 and actor.state.tension==37.0 and actor.state.slack==0.0,
						"legacy fight physics/nominal catalog selection retained")
					trace.append(["hook",i,help,_bits(when),n,_bits(actor.hooked_cm),str(actor.tech.rng.seed),
						str(actor.tech.rng.state),actor.tech.move,_bits(actor.tech.reserve),_bits(actor.tech.window),_bits(actor.initial),actual_next])


## Written out apart from SizeClass: 12% young, 64% adult, 19% big, 5% trophy.
func _length(roll: float,usual: int) -> float:
	var raw := _raw_length(roll, usual)
	# For tiny fish the last raw readings must stay below the next saved tenth.
	if usual < 9 and roll < .95 and roll != .12 and roll != .76:
		var boundary := .80 if roll < .12 else (1.12 if roll < .76 else 1.35)
		if snappedf(raw, .1) >= snappedf(usual * boundary, .1):
			return snappedf(usual * boundary, .1) - .050001
	return raw


func _raw_length(roll: float,usual: int) -> float:
	if roll<=.12: return usual*remap(roll,0.0,.12,.55,.80)
	if roll<=.76: return usual*remap(roll,.12,.76,.80,1.12)
	if roll<=.95: return usual*remap(roll,.76,.95,1.12,1.35)
	return usual*remap(roll,.95,1.0,1.35,1.70)


func _measurement_reference(typed: GDScript,actor) -> void:
	for i in range(actor.catalog.size()):
		var usual: int
		var ref: float
		if i < GOLDEN_COUNT:
			usual = CMS[i]
			ref = GRAMS_PER_CM3[i]
		else:
			var row: Variant = actor.catalog[i]
			var nominal: Variant = row.get("nominal_cm") if row is Dictionary else null
			var density: Variant = row.get("grams_per_cm3") if row is Dictionary else null
			usual = int(nominal) if nominal is float and is_finite(nominal) and nominal>0.0 and nominal==floorf(nominal) else 0
			ref = float(density) if density is float and is_finite(density) and density>0.0 else 0.0
		var weight := ref
		if typed!=null:
			var length: Variant = typed.call("nominal_cm_for",i)
			var coefficient: Variant = typed.call("grams_per_cm3_for",i)
			_expect(typeof(length)==TYPE_INT and length==usual and usual>0 and typeof(coefficient)==TYPE_FLOAT
				and _bits(coefficient)==_bits(ref) and ref>0.0,"the exact existing density (not float32) and integer size")
			weight=coefficient
			length=-4
			_expect(typed.call("nominal_cm_for",i)==usual and usual>0,"scalar values cannot mutate the held table")
		elif usual<=0 or ref<=0.0:
			_expect(false,"new species catalog measurement %d"%i)
		if ref<=0.0 or usual<=0:
			continue
		for nominal_grams in [1.5,23.5,132.5,2721.5]:
			for offset in [-.000000001,0.,.000000001]:
				for roll in [.93,1.0,1.07]:
					var cm := pow((nominal_grams + offset)/(ref*roll),1.0/3.0)
					var actual := maxi(1,roundi(pow(cm,3)*weight*roll))
					var expected := maxi(1,roundi(pow(cm,3)*ref*roll))
					_expect(actual==expected,"coefficient bit parity at gram rounding edge")
					trace.append(["weight-edge",i,_bits(cm),_bits(roll),actual,_bits(snappedf(cm,.1))])


func _new_species_selection(actor) -> void:
	for i in range(GOLDEN_COUNT,actor.catalog.size()):
		for bait in range(2):
			var pool: Array = actor._species_pool(actor.baits[bait])
			var init: int = _seed_selecting(pool,i)
			if init==0:
				_expect(false,"new species actual bait selection reachable %d/%s"%[i,actor.baits[bait]])
				continue
			seed(init)
			var expected_pause := -randf_range(11.0,34.0)
			var expected_id: int = pool.pick_random()
			var expected_after := randi()
			seed(init)
			actor.bait=bait
			actor.phase="flight"
			actor.start=Vector3(0,2.3,36)
			actor.target=Vector3(0,0,18)
			actor.timer=actor.FLIGHT_S-.005
			actor.tick(.01,null)
			var actual_after := randi()
			_expect(actor.phase=="wait" and actor.index==i and expected_id==i
				and _bits(actor.timer)==_bits(expected_pause) and actual_after==expected_after,
				"new species actual flight→wait draw %d/%s"%[i,actor.baits[bait]])
			trace.append(["new-select",i,actor.baits[bait],init,actor.index,_bits(actor.timer),actual_after])


func _seed_selecting(pool: Array,target: int) -> int:
	for k in range(100000):
		var init := 7000000 + target * 100003 + k
		seed(init)
		randf_range(11.0,34.0)
		if pool.pick_random()==target:
			return init
	return 0


func _reject_bad_ids(typed: GDScript,actor) -> void:
	var intact: Array = actor.catalog
	var count: int = intact.size()
	for value: Variant in [null, true, 0.0, 4.0, "0", &"4", -2,-1,count,count+1,maxi(100000,count+1)]:
		_expect(typed.call("nominal_cm_for",value)==0 and typed.call("grams_per_cm3_for",value)==0.0,
			"malformed/out-of-range ID must not select a fallback")
		_negative_hook(actor,value,intact)
	_negative_hook(actor,0,[])
	_negative_hook(actor,0,null)
	_negative_hook(actor,0,[{}])
	_negative_hook(actor,0,[0])


func _negative_hook(actor,value: Variant,catalog: Variant) -> void:
	actor.catalog=catalog
	actor.index=value
	actor.phase="bite"
	actor.timer=.6
	actor.held=false
	actor.hooked_cm=20.125
	actor.state={"sentinel":5}
	var tech_before: Variant=actor.tech
	seed(517)
	var expected_unconsumed := randi()
	seed(517)
	actor.click(true,null,null)
	_expect(actor.phase=="idle" and not actor.held and actor.hooked_cm==20.125 and actor.state=={"sentinel":5}
		and actor.tech==tech_before and randi()==expected_unconsumed,"invalid hook stops before fight or RNG")
