extends "res://tools/CheckedTree.gd"
## CI: (?m)^SCRIPT_ON_CARD_TRIAL: [1-9]\d* checks, 0 failures$
## One speculative reader, one explicit selected reader, no live join.
## Read shared game dependencies and two real destinations on owned threads.
## Then exercise actual Lake card, travel and quit paths in a temporary profile.
const Reader:=preload("res://maps/ScriptOnCard.gd")
const A:="res://maps/OldCard.gd"
const B:="res://maps/NewCard.gd"
const C:="res://maps/ThirdCard.gd"

class Fake extends RefCounted:
	var states:Dictionary={}
	var outputs:Dictionary={}
	var cached_items:Dictionary={}
	var asks:Array[String]=[]
	var joins:Array[String]=[]
	var rejected:Dictionary={}
	var queries:=0
	var invalid_joins:=0
	func cached(path:String)->Resource: return cached_items.get(path)
	func request(path:String)->Variant:
		asks.append(path)
		if rejected.has(path):return null
		states[path]=true
		return path
	func running(path:String)->bool:
		queries+=1
		return bool(states.get(path,true))
	func take(path:String)->Resource:
		joins.append(path)
		if not states.has(path) or states[path]:invalid_joins+=1
		states.erase(path)
		return outputs.get(path)
	func result(path:String,value:Resource)->void:
		states[path]=false
		outputs[path]=value
	func script()->Script:
		var s:=GDScript.new()
		s.source_code="extends RefCounted"
		s.reload()
		return s

# Observe the exact Resource that each real worker returned, before the stale
# result is discarded. Never repair or populate the cache with a second load.
class ObservedLoader extends Reader.Loader:
	var returned: Dictionary = {}
	var paths: Dictionary = {}
	func request(path: String) -> Variant:
		var worker: Variant = super(path)
		if worker != null: paths[worker] = path
		return worker
	func take(worker: Thread) -> Resource:
		var value: Resource = super(worker)
		returned[paths[worker]] = value
		paths.erase(worker)
		return value

# Record Lake's UI-to-reader boundary while retaining the real dwell state machine.
class BrowseProbe extends Reader:
	var seen: Array[String] = []
	var polls := 0
	func poll(frame: int = -1) -> void:
		polls += 1
		super(frame)
	func browse(path: String, now_ms: int, frame: int = -1, not_before_ms: int = 0) -> void:
		seen.append(path)
		super(path, now_ms, frame, not_before_ms)

var checks:=0
var failures:=0
func ck(ok:bool,detail:String)->void:
	checks+=1
	if not ok: failures+=1;printerr("SCRIPT_CARD_FAIL: ",detail)

func _initialize()->void: run.call_deferred()

func deterministic()->void:
	var fake:=Fake.new()
	var r:=Reader.new(fake)
	for t in [0,100,349]:
		r.browse(A,t,t)
		ck(fake.asks.is_empty(),"no speculative script before dwell %d"%t)
	r.browse(A,350,350)
	ck(fake.asks==[A] and r.pending_count()==1,"one speculative script at dwell")
	var q:=fake.queries
	r.poll(350)
	r.browse(A,350,350)
	ck(fake.queries==q,"submission frame never polls twice")
	r.browse(B,351,351)
	r.poll(701)
	r.browse(B,701,701)
	ck(fake.asks==[A],"changed browse waits for one speculative slot, no second hover")
	ck(not r.ready_for_travel(B,701) and fake.asks==[A,B] and r.pending_count()==2,"explicit selected script submitted while stale pending")
	ck(not r.ready_for_travel(B,701) and fake.joins.is_empty(),"selected still asynchronous, no live join")
	r.poll(701)
	ck(fake.joins.is_empty(),"no duplicate same-frame poll/join")
	ck(not r.ready_for_travel(C,702) and r.pending_count()==2 and fake.asks==[A,B],"third programmatic selection cannot exceed two tickets")
	fake.result(A,fake.script())
	r.poll(703)
	ck(fake.joins==[A] and r.held()==null,"stale terminal drained but not held")
	ck(not r.ready_for_travel(C,703) and fake.asks==[A,B,C],"new explicit selection starts in freed slot")
	fake.result(C,fake.script())
	r.poll(704)
	ck(not r.ready_for_travel(C,704) and r.held() is Script and r.pending_count()==1,"selected held, but builder must wait for stale join")
	fake.result(B,fake.script())
	r.poll(705)
	ck(fake.joins==[A,C,B] and r.held() is Script and r.ready_for_travel(C,705),"all readers joined before builder; old result cannot replace selected hold")
	r.cancel()
	ck(r.held()==null and r.pending_count()==0 and fake.invalid_joins==0,"cancel/arrival releases and no double get")

	fake=Fake.new()
	r=Reader.new(fake)
	r.browse(A,0,0)
	r.cancel()
	r.browse(A,200,200)
	r.browse(A,549,549)
	ck(fake.asks.is_empty(),"hidden then reopened restarts dwell")
	r.browse(A,550,550,560)
	ck(fake.asks.is_empty(),"existing Lake card deadline remains respected")
	r.browse(A,560,560,560)
	ck(fake.asks==[A],"reopened stable card reads")
	ck(not r.shutdown(560) and r.pending_count()==1 and fake.joins.is_empty(),"external teardown cannot abandon a live reader")
	fake.result(A,fake.script())
	ck(r.shutdown(561) and fake.joins==[A] and r.pending_count()==0,"terminal external cleanup joins once")
	ck(r.shutdown(562) and fake.joins==[A],"repeat terminal shutdown is idempotent")

	fake=Fake.new()
	r=Reader.new(fake)
	fake.cached_items[A]=fake.script()
	ck(r.ready_for_travel(A,0) and r.held()==fake.cached_items[A] and fake.joins.is_empty(),"cached Script requires no reader")
	r.cancel()
	fake.rejected[B]=true
	ck(r.ready_for_travel(B,3) and r.pending_count()==0,"Thread.start refusal allows original factory fallback")
	r.cancel()
	ck(not r.ready_for_travel(C,4),"error-path reader submitted")
	fake.result(C,null)
	r.poll(5)
	ck(r.ready_for_travel(C,5) and fake.joins==[C] and r.held()==null,"null result joined once and original fallback")
	r.cancel()
	ck(not r.ready_for_travel(A,6) or r.held()==fake.cached_items[A],"cached path remains unchanged")
	r.cancel()
	fake.cached_items.erase(A)
	ck(not r.ready_for_travel(A,7),"wrong-resource reader submitted")
	fake.result(A,Resource.new())
	r.poll(8)
	ck(r.ready_for_travel(A,8) and r.held()==null and fake.joins==[C,A],"non-Script result discarded and joined")
	r.cancel()
	ck(not r.ready_for_travel(C,9),"invalid-Script reader submitted")
	fake.result(C,GDScript.new())
	r.poll(10)
	ck(r.ready_for_travel(C,10) and r.held()==null and fake.joins==[C,A,C],"invalid Script discarded and joined")
	r.cancel()
	r.browse("res://maps/not_a_script.tscn",0,11)
	r.browse("res://maps/not_a_script.tscn",1000,12)
	ck(fake.asks==[B,C,A,C],"non-script path rejected")
	# A cached selected script, or start failure, must still wait for a live stale reader.
	fake=Fake.new()
	r=Reader.new(fake)
	r.browse(A,0,0)
	r.browse(A,350,1)
	r.cancel()
	fake.cached_items[B]=fake.script()
	ck(not r.ready_for_travel(B,2) and r.held()!=null and fake.asks==[A],"selected cached but stale still blocks builder")
	r.cancel()
	fake.rejected[C]=true
	ck(not r.ready_for_travel(C,3) and r.pending_count()==1,"start failure still waits stale before factory")
	fake.result(A,fake.script())
	r.poll(4)
	ck(r.ready_for_travel(C,4) and fake.joins==[A],"start failure fallback after stale join")
	r.cancel()
	ck(r.shutdown() and fake.invalid_joins==0,"all fake joins terminal and one-shot")

func native() -> void:
	# Neither is preloaded by this trial. Both preload Spots/Rigs before
	# construction; no renderer resource or map instance is made.
	var first:="res://scripts/fishing/Schools.gd"
	var chosen:="res://scripts/fishing/Styles.gd"
	var r:=Reader.new()
	var begin:=Time.get_ticks_usec()
	r.browse(first,0)
	r.browse(first,350)
	ck(r.pending_count()==1,"native speculative reader")
	r.cancel()
	var click:=Time.get_ticks_usec()
	ck(not r.ready_for_travel(chosen) and r.pending_count()==2,"two native root script readers submitted")
	var selected_at:=0
	var max_poll_us:=0
	var max_gap_us:=0
	var previous:=Time.get_ticks_usec()
	for i in 2400:
		await process_frame
		var now:=Time.get_ticks_usec()
		max_gap_us=maxi(max_gap_us,now-previous)
		previous=now
		var start_poll:=Time.get_ticks_usec()
		r.poll()
		max_poll_us=maxi(max_poll_us,Time.get_ticks_usec()-start_poll)
		if selected_at==0 and r.ready_for_travel(chosen):
			selected_at=Time.get_ticks_usec()
			ck(r.held() is Script and r.held().resource_path==chosen and r.pending_count()==0,"native selected script held and every reader joined before builder")
		if r.pending_count()==0:break
		OS.delay_msec(1)
	ck(selected_at>0 and r.pending_count()==0,"both real script readers joined")
	var got:=r.held()
	if got!=null:
		var shared: Resource=got.get_script_constant_map().get("Spots")
		ck(ResourceLoader.load(chosen,"Script",ResourceLoader.CACHE_MODE_REUSE)==got and shared!=null and ResourceLoader.get_cached_ref(shared.resource_path)==shared,"selected Script and common dependency share canonical REUSE")
	else: ck(false,"native selected script missing")
	ck(ResourceLoader.load_threaded_get_status(first)==ResourceLoader.THREAD_LOAD_INVALID_RESOURCE and ResourceLoader.load_threaded_get_status(chosen)==ResourceLoader.THREAD_LOAD_INVALID_RESOURCE,"no native asynchronous tokens created")
	print("SCRIPT_CARD_NATIVE_US old_submit=",click-begin," selected=",selected_at-click," all_done=",Time.get_ticks_usec()-click," max_poll=",max_poll_us," max_frame_gap=",max_gap_us)
	r.cancel()
	r.shutdown()
	# Native close with two outstanding root readers: keep frames pumping
	# until joined, then let the process exit without a detached Thread.
	var closing:=Reader.new()
	var close_path:="res://scripts/save/FishingPosition.gd"
	var close_selected:="res://scripts/save/Preferences.gd"
	closing.browse(close_path,0)
	closing.browse(close_path,350)
	closing.cancel()
	ck(not closing.ready_for_travel(close_selected) and closing.pending_count()==2,"native final close has selected and stale owned readers")
	closing.cancel()
	var close_start:=Time.get_ticks_usec()
	await closing.drain_before_quit(self)
	ck(closing.pending_count()==0 and closing.held()==null,"native close releases every owned script")
	ck(ResourceLoader.load_threaded_get_status(close_path)==ResourceLoader.THREAD_LOAD_INVALID_RESOURCE and ResourceLoader.load_threaded_get_status(close_selected)==ResourceLoader.THREAD_LOAD_INVALID_RESOURCE,"close did not issue native threaded loader token")
	closing.shutdown()
	print("SCRIPT_CARD_CLOSE_US ", Time.get_ticks_usec()-close_start)

	var empty:=Reader.new(Fake.new())
	var frame:=Engine.get_process_frames()
	await empty.drain_before_quit(self)
	ck(Engine.get_process_frames()==frame,"no pending ticket means no quit delay")
	var fake:=Fake.new()
	var timed:=Reader.new(fake)
	ck(not timed.ready_for_travel(A),"close test has an unresolved script")
	# Finish after two process frames. The close coroutine must not return
	# early or start another reader during this drain.
	_finish_during_close(fake,timed)
	await timed.drain_before_quit(self)
	ck(timed.pending_count()==0,"frame-pumped close waits for owned reader")
	ck(fake.joins==[A] and fake.invalid_joins==0 and fake.asks==[A],"quit joins once and never requests another script")
	ck(timed.shutdown(),"direct removal after drain has no reader to abandon")

func _finish_during_close(fake:Fake,reader:RefCounted)->void:
	await process_frame
	reader.browse(B,1000)
	ck(not reader.ready_for_travel(B) and fake.asks==[A] and fake.joins.is_empty(),"draining cannot issue new reader or join live thread")
	await process_frame
	fake.result(A,fake.script())

## Real places, with every script, shader and picture they preload: one looked
## at and left for another, as the cards are, then ready to be built.
func real_places() -> void:
	var skies: Script=load("res://maps/SkyShaders.gd")
	var looked:="res://maps/EstuaryBreakwater.gd"
	var chosen:="res://maps/JejuRocks.gd"
	ck(not ResourceLoader.has_cached(looked) and not ResourceLoader.has_cached(chosen),"places not read before")
	var observed := ObservedLoader.new()
	var r:=Reader.new(observed,func():skies.ready())
	r.browse(looked,0)
	r.browse(looked,350)
	ck(r.pending_count()==1,"a real place is read from its card")
	ck(not r.ready_for_travel(chosen) and r.pending_count()==2,"commit the second place before polling the looked-at worker")
	var there:=false
	for i in 6000:
		await process_frame
		r.poll()
		if not there and r.ready_for_travel(chosen):
			there=true
			ck(r.held() is Script and r.held().resource_path==chosen and r.held().can_instantiate(),"the chosen place can be built")
		if there and r.pending_count()==0: break
		OS.delay_msec(2)
	ck(there and r.pending_count()==0,"both places read and collected")
	var other := observed.returned.get(looked) as Script
	ck(other!=null and other.resource_path==looked and other.can_instantiate(),"looked-at worker itself returned a usable destination")
	ck(observed.returned.size()==2 and observed.paths.is_empty() and observed.returned.get(chosen)==r.held(),"both native workers joined and only the selected worker result held")
	ck(ResourceLoader.load_threaded_get_status(looked) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE and ResourceLoader.load_threaded_get_status(chosen) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE, "real destinations leave no native async request tokens")
	r.shutdown()

## Loaded only AFTER the two real-place reads: preloading Lake at parse
## time would prime many of the dependencies of those cold workers.
func lake_paths() -> void:
	var room := DirAccess.create_temp("script-card-lake-XXXXXX")
	var probe := load("res://tests/fixtures/CardTravelLake.gd") as Script
	if room == null or probe == null or not probe.can_instantiate():
		ck(false, "isolated Lake fixture available")
		return
	var lake = probe.new()
	var pressure = load("res://scripts/fishing/CatchPressure.gd").new()
	pressure.name = "CatchPressure"
	lake.add_child(pressure)
	lake.save_path = room.get_current_dir().path_join("save.json")
	lake.aquarium_save_path = room.get_current_dir().path_join("decor.json")
	lake._shop_profile_dir = room.get_current_dir()
	root.add_child(lake)
	lake.set_process(false)
	lake.set_physics_process(false)

	var fake := Fake.new()
	var reader := BrowseProbe.new(fake)
	lake._script_card = reader
	var old_map: String = lake.map_id
	var dest := "jeju_rocks"
	var chosen := "res://maps/JejuRocks.gd"
	lake.screen = "intro"
	lake._travel_to = dest
	lake._start_when_ready = false
	lake.chrome.travel_open = true
	lake.chrome.settings_open = false
	lake.picker.show()
	lake._tend_travel()
	ck(reader.seen == [chosen] and lake.built_ids.is_empty(), "visible destination browsed, not built")
	lake.picker.hide()
	lake._tend_travel()
	lake.picker.show()
	lake.chrome.settings_open = true
	lake._tend_travel()
	lake.chrome.settings_open = false
	lake.chrome.travel_open = false
	lake._tend_travel()
	ck(reader.seen == [chosen], "hidden picker, settings and closed travel do not browse")

	reader.browse(A, 0, 0)
	reader.browse(A, 350, 1)
	lake._start_when_ready = true
	lake._tend_travel()
	ck(fake.asks == [A, chosen] and lake.built_ids.is_empty(), "click starts selected read, not builder")
	ck(not lake.travel(dest) and lake.map_id == old_map and lake._travel_to == dest, "direct travel refused while readers own destination scripts")
	var chosen_script := fake.script()
	fake.result(chosen, chosen_script)
	await process_frame
	lake._process(0.0)
	ck(reader.held() == chosen_script and reader.pending_count() == 1 and lake.built_ids.is_empty(), "frame polls chosen and still gates builder on pending stale")
	fake.result(A, fake.script())
	await process_frame
	lake._process(0.0)
	ck(fake.joins == [chosen, A] and lake.built_ids == [dest] and lake._ahead_work != null, "last join unblocks exactly one destination builder on that frame")
	if lake._ahead_work == null:
		lake.free()
		return
	lake._forget_script_card()
	ck(reader.held() == chosen_script, "closing card cannot release chosen script while builder owns it")
	# A real close after the builder has begun cannot resubmit travel or
	# release the script until the thread has finished. No simultaneous
	# reader/builder state is manufactured here.
	lake.audible = true # assert the real mute transition without starting audio on CI
	lake.leave()
	ck(lake.leaving and lake._exit_saved and not lake.audible and lake.quit_visits == 0, "leave saves and mutes before waiting")
	var polls := reader.polls
	lake._process(0.0)
	ck(reader.polls == polls and lake.built_ids == [dest], "leaving suppresses the regular travel poll")
	await process_frame
	ck(lake.quit_visits == 0 and lake.map_id == old_map and reader.held() == chosen_script, "living builder blocks quit and retains the chosen script without arrival")
	lake.released.post()
	for i in 300:
		if lake.quit_visits > 0: break
		await process_frame
	ck(lake.quit_visits == 1 and lake.closing_on_map == old_map, "one terminal quit, no arrival after the builder finishes")
	root.remove_child(lake)
	ck(lake._ahead_work == null and lake._ahead == null and reader.held() == null and reader.pending_count() == 0, "external teardown joins builder and releases remaining ownership")
	lake.free()

func run()->void:
	deterministic()
	await native()
	await real_places()
	await lake_paths()
	print("SCRIPT_ON_CARD_TRIAL: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
