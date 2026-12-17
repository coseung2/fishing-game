extends SceneTree
## CI: (?m)^SANBIT_PROFILE_SOURCE_TRIAL \{"arm":"candidate","checks":1490,"failures":0,"trace_rows":1012,"trace_sha256":"[0-9a-f]{64}"\}$
## Real Angling methods with fixture-controlled initial phases/seeds.
## This is not a physical-input, Lake, renderer or save-loop assertion.
const PROFILE := "res://scripts/data/SanbitCatchProfile.gd"
const CMS := [9,52,58,34,40,24,11,60,17]
const GRAMS_PER_CM3 := [.009,.017,.008,.012,.011,.018,.008,.009,.019]
const NAMES := ["mid_latitude_minnow","mid_latitude_carp","mid_latitude_catfish","mid_latitude_bass","mid_latitude_trout_or_salmon","crucian_carp","shiri","northern_snakehead","bluegill"]
const OLD_CHOICES := [[0,0,1,1,2,3,4,5,5,6,6,7,8,8],[0,0,1,1,2,2,3,4,5,5,6,7,7,8,8]]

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
	_expect(actor.catalog is Array and actor.catalog.size()==9,"original catalog count")
	if not actor.catalog is Array or actor.catalog.size()!=9:
		actor.free()
		quit(4)
		return
	_expect(actor.catalog.map(func(row):return row.species_id)==NAMES and actor.baits==["worm","shrimp"],"original numeric catalog/rig order and bait list")
	_selection(actor)
	_hook(actor)
	_measurement_reference(typed)
	if typed!=null:
		_reject_bad_ids(typed,actor)
	print("SANBIT_PROFILE_SOURCE_TRIAL ",JSON.stringify({"arm":args[0],"checks":checks,"failures":failures,
		"trace_rows":trace.size(),"trace_sha256":JSON.stringify(trace,"",true,true).sha256_text()}))
	actor.free()
	quit(0 if failures==0 else 1)


func _selection(actor) -> void:
	for bait in range(2):
		actor.bait=bait
		for round_no in range(128):
			var init := 143001 + bait * 2048 + round_no
			seed(init)
			var expected_pause := -randf_range(2.6,5.5)
			var expected_id: int = OLD_CHOICES[bait].pick_random()
			var expected_after := randi()
			seed(init)
			actor.phase="flight"
			actor.start=Vector3(0,2.3,36)
			actor.target=Vector3(0,0,18)
			actor.timer=.635
			actor.tick(.01,null)
			var actual_after := randi()
			_expect(actor.phase=="wait" and actor.index==expected_id and _bits(actor.timer)==_bits(expected_pause)
				and actual_after==expected_after, "actual flight→wait RNG/order %d/%d"%[bait,round_no])
			trace.append(["select",bait,round_no,actor.index,_bits(actor.timer),actual_after])


func _hook(actor) -> void:
	for i in range(9):
		for help in [true,false]:
			for when in [.799999,.8,.800001]:
				for n in range(8):
					var init := 90913 + i*8000 + n
					seed(init)
					var expected_cm := _length(randf(),CMS[i])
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
	if roll<=.12: return usual*remap(roll,0.0,.12,.55,.80)
	if roll<=.76: return usual*remap(roll,.12,.76,.80,1.12)
	if roll<=.95: return usual*remap(roll,.76,.95,1.12,1.35)
	return usual*remap(roll,.95,1.0,1.35,1.70)


func _measurement_reference(typed: GDScript) -> void:
	for i in range(9):
		var ref: float = GRAMS_PER_CM3[i]
		var weight := ref
		if typed!=null:
			var length: Variant = typed.call("nominal_cm_for",i)
			var coefficient: Variant = typed.call("grams_per_cm3_for",i)
			_expect(typeof(length)==TYPE_INT and length==CMS[i] and typeof(coefficient)==TYPE_FLOAT
				and _bits(coefficient)==_bits(ref),"the exact existing density (not float32) and integer size")
			weight=coefficient
			length=-4
			_expect(typed.call("nominal_cm_for",i)==CMS[i],"scalar values cannot mutate the held table")
		for nominal_grams in [1.5,23.5,132.5,2721.5]:
			for offset in [-.000000001,0.,.000000001]:
				for roll in [.93,1.0,1.07]:
					var cm := pow((nominal_grams + offset)/(ref*roll),1.0/3.0)
					var actual := maxi(1,roundi(pow(cm,3)*weight*roll))
					var expected := maxi(1,roundi(pow(cm,3)*ref*roll))
					_expect(actual==expected,"coefficient bit parity at gram rounding edge")
					trace.append(["weight-edge",i,_bits(cm),_bits(roll),actual,_bits(snappedf(cm,.1))])


func _reject_bad_ids(typed: GDScript,actor) -> void:
	var intact: Array = actor.catalog
	for value: Variant in [null, true, 0.0, 4.0, "0", &"4", -2,-1,9,10,100000]:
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
