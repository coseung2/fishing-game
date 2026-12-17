extends SceneTree
## CI: (?m)^MAP81_TRAVEL_RANDOM: 26880 exact build samples, unchanged stock boot, audible Solgae pool and no writes$
## Detached QA only. This is a second gate, not a substitute for the natural
## Cypress cast, fight and saved-catch replay.
const LAKE := preload("res://Lake.tscn")
const WORLD := preload("res://maps/MapBase.gd")
const STOCK_BOOT_WORDS := [3493384332,279825692,3033379084,3165764811]
const STOCK := "sanbit_reservoir"
const CYPRESS := "cypress_bayou"
const SOLGAE := "solgae_bend"
const SOLGAE_WEIGHTS := [0,3,2,0,0,4,0,0,0]
const SOLGAE_WORM := [1,1,1,1,1,1,2,2,5,5,5,5,5,5,5,5]
const LAYOUT_SEEDS := [45678,1849,31337,3776,6015,70421,147070311]
const SAMPLE_CHOICES := [3,5,8,13]
const STOCK_PROFILE := '[{"id":4,"cm":31.2,"grams":473,"place":"tank"}]\n'
var lake
var failure := ""

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> bool:
	if not ok and failure.is_empty():
		failure=label
		printerr("MAP81_TRAVEL_RANDOM_FAIL: ",label)
	return failure.is_empty()

func _draws() -> PackedInt64Array:
	return PackedInt64Array([randi(),randi(),randi(),randi()])

func _compare_streams() -> bool:
	# No world is added. Compare exact float64 bytes plus the next PCG word,
	# alternating all authored operations, including negative/equal ranges.
	var probe:=WORLD.new()
	probe.enable_private_construction_rng()
	var checked:=0
	for value: int in LAYOUT_SEEDS:
		seed(value)
		var expected := PackedFloat64Array()
		for i in 768:
			var a:=float(i%59)*0.031-0.43
			var b:=a if i%11==0 else float(i%41)*(-0.04)+0.38
			expected.append(randf())
			expected.append(randf_range(-107.0,107.0))
			expected.append(randf_range(a,b))
			expected.append(float(randi_range(i%33,-11)))
			expected.append(float(SAMPLE_CHOICES.pick_random()))
		var next_word:=randi()
		seed(value+253019)
		var untouched:=_draws()
		seed(value+253019)
		probe._seed_construction(value)
		var actual := PackedFloat64Array()
		for i in 768:
			var a:=float(i%59)*0.031-0.43
			var b:=a if i%11==0 else float(i%41)*(-0.04)+0.38
			actual.append(probe._build_randf())
			actual.append(probe._build_randf_range(-107.0,107.0))
			actual.append(probe._build_randf_range(a,b))
			actual.append(float(probe._build_randi_range(i%33,-11)))
			actual.append(float(probe._build_pick(SAMPLE_CHOICES)))
		if actual.to_byte_array()!=expected.to_byte_array():
			for i in actual.size():
				if actual[i]!=expected[i]:
					_check(false,"construction seed %d mixed sample %d got %s expected %s" %
						[value,i,str(actual[i]),str(expected[i])])
					break
			_check(false,"construction sample bytes differed with seed %d" % value)
		if not _check(probe._construction_rng.randi()==next_word and _draws()==untouched,
			"local calculation differs in PCG consumption or touched the live stream"):
			break
		checked+=actual.size()
	probe.sun.free()
	probe.mirror.free()
	probe.reflection.free()
	probe.free()
	if not _check(checked==26880,"not all seven authored mixed sequences compared"):
		return false
	print("MAP81_BUILD_PARITY: ",checked," bit-exact sampled values and next-word controls")
	return true

func _tap(code: Key) -> void:
	var e:=InputEventKey.new()
	e.physical_keycode=code
	e.keycode=code
	e.pressed=true
	root.push_input(e,true)
	e=e.duplicate() as InputEventKey
	e.pressed=false
	root.push_input(e,true)

func _ticks(n: int) -> void:
	for _i in n:
		await physics_frame

func _audible_leg(target: String, arrow: Key, steps: int, probe: int, bed: String, shore: String) -> bool:
	var old_id: int=lake.w.get_instance_id()
	if not _check(lake.screen=="play" and lake.audible and lake.p.is_on_floor() and lake.sign_prompt.visible,
		"normal settled player is not beside the interactive sign"):
		return false
	seed(probe)
	var expected:=_draws()
	seed(probe)
	_tap(KEY_E)
	if not _check(lake.screen=="pause" and lake.picker.visible and lake._from_sign and lake.audible,
		"sign E did not open the ordinary audible picker"):
		return false
	for _i in steps:
		_tap(arrow)
	if not _check(lake.picker.chosen()==target and lake.w.get_instance_id()==old_id,
		"picker loaded an intermediate world or did not select the target"):
		return false
	_tap(KEY_ENTER)
	var observed:=_draws()
	if not _check(observed==expected,"audible %s leg changed shared RNG: %s versus %s" %
		[target,str(observed),str(expected)]):
		return false
	if not _check(lake.map_id==target and lake.screen=="play" and not lake._from_sign
		and lake.w.get_instance_id()!=old_id and not lake.pointer.down and lake.f.phase=="idle"
		and lake.audible and lake.audio.playing and lake.shore_audio.playing and lake.wind.playing
		and lake.audio.stream.resource_path==bed and lake.shore_audio.stream.resource_path==shore,
		"this did not exercise the real source/playing-state change in travel audio"):
		return false
	await _ticks(42)
	return true

func _bed_playback_refs() -> Array[WeakRef]:
	var refs: Array[WeakRef]=[]
	for layer: AudioStreamPlayer in [lake.audio,lake.wind,lake.shore_audio]:
		if layer.has_stream_playback():
			refs.append(weakref(layer.get_stream_playback()))
	return refs

func _live_playbacks(refs: Array[WeakRef]) -> int:
	var count:=0
	for reference: WeakRef in refs:
		if reference.get_ref()!=null:
			count+=1
	return count

func _retire_fixture(require_beds: bool) -> bool:
	# Prove teardown of the real active beds, not just player.playing=false:
	# Godot 4.6.1 retires stopped stream references on later mixer/main frames.
	var refs:=_bed_playback_refs()
	var scene_ref: WeakRef=weakref(lake)
	lake.set_audio(false)
	var deadline:=Time.get_ticks_msec()+1500
	var left:=_live_playbacks(refs)
	while left>0 and Time.get_ticks_msec()<deadline:
		await process_frame
		left=_live_playbacks(refs)
	lake.queue_free()
	lake=null
	await process_frame
	await process_frame
	var ok:=_check(not require_beds or refs.size()==3,"the three active bed playbacks were not witnessed")
	ok=_check(left==0,"audio mixer retained %d playback objects after the shutdown deadline"%left) and ok
	ok=_check(scene_ref.get_ref()==null,"the test-owned lake was not deleted") and ok
	if ok and require_beds:
		print("MAP81_AUDIO_TEARDOWN: 3 bed playbacks retired and test lake deleted")
	return ok

func _run() -> void:
	var home:=OS.get_environment("HOME")
	var data:=OS.get_environment("XDG_DATA_HOME")
	var args:=OS.get_cmdline_user_args()
	var manual:=home.get_file().begins_with("fishing-map-rng-") and args==PackedStringArray(["--fresh-map-rng-qa"])
	var ci:=home.get_file().begins_with("fishing-gate-") and args.is_empty()
	if (DisplayServer.get_name()!="headless" or not OS.has_feature("linux")
		or Engine.get_version_info().hex!=0x040601 or str(Engine.get_version_info().hash)!="14d19694e0c88a3f9e82d899a0400f27a24c176e"
		or Engine.physics_ticks_per_second!=60 or not home.is_absolute_path() or data!=home.path_join("data")
		or not OS.get_user_data_dir().begins_with(data+"/") or not (manual or ci)
		or ProjectSettings.globalize_path("res://project.godot")!=home.path_join("fishing_3d/project.godot")):
		printerr("MAP81_TRAVEL_RANDOM_FAIL: exact official Linux engine and owned CI HOME required")
		quit(2)
		return
	if not _compare_streams():
		quit(1)
		return
	var fixture:=home.path_join("map-build-rng-"+Crypto.new().generate_random_bytes(12).hex_encode())
	if DirAccess.make_dir_absolute(fixture)!=OK:
		quit(2)
		return
	var saved:=fixture.path_join("journal.json")
	var initial:=FileAccess.open(saved,FileAccess.WRITE)
	if initial==null:
		quit(2)
		return
	initial.store_string(STOCK_PROFILE)
	initial.close()
	lake=LAKE.instantiate()
	lake.save_path=saved
	lake.aquarium_save_path=fixture.path_join("decors.json")
	lake._shop_profile_dir=fixture # Destination only, not paid-owner admission.
	root.add_child(lake)
	var boot:=_draws()
	var ok:=_check(boot==PackedInt64Array(STOCK_BOOT_WORDS)
		and lake.map_id==STOCK and lake.records.size()==1 and lake.screen=="intro",
		"normal stock startup RNG/fixture changed: "+str(boot))
	if ok:
		_tap(KEY_ENTER)
		await _ticks(42)
		_tap(KEY_M)
		ok=await _audible_leg(SOLGAE,KEY_RIGHT,2,147072601,"res://birds.mp3","res://maps/audio/lapping.ogg")
	if ok:
		ok=_check(lake.w.get_script().resource_path=="res://maps/SolgaeBend.gd"
			and lake.f.species_weights==SOLGAE_WEIGHTS and lake.f._species_pool("worm")==SOLGAE_WORM,
			"real picker entry did not bind exact Solgae odds and worm tickets")
	if ok:
		ok=await _audible_leg(CYPRESS,KEY_RIGHT,2,260709,"res://maps/audio/bayou.ogg","res://maps/audio/lapping.ogg")
	if ok:
		ok=await _audible_leg(STOCK,KEY_LEFT,4,352417,"res://birds.mp3","res://nature/shore.mp3")
	var fixture_retired:=await _retire_fixture(ok)
	ok=fixture_retired and ok
	ok=_check(FileAccess.get_file_as_string(saved)==STOCK_PROFILE
		and DirAccess.get_files_at(fixture)==PackedStringArray(["journal.json"])
		and DirAccess.get_directories_at(fixture).is_empty(),"audio/RNG proof unexpectedly wrote game data") and ok
	if not ok:
		quit(1)
		return
	print("MAP81_TRAVEL_RANDOM: 26880 exact build samples, unchanged stock boot, audible Solgae pool and no writes")
	quit(0)
