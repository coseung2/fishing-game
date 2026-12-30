extends "res://tools/CheckedTree.gd"
## CI: (?m)^SCRIPT_ON_CARD_TRIAL: [1-9]\d* checks, 0 failures$
## One speculative reader, one explicit selected reader, no live join.
## The native trial uses game scripts with shared nested dependencies;
## no map instantiation, renderer assets or player save.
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
	ck(await closing.drain_before_quit(self),"native final close drains without a living-thread join")
	ck(closing.pending_count()==0 and closing.held()==null,"native close releases every owned script")
	ck(ResourceLoader.load_threaded_get_status(close_path)==ResourceLoader.THREAD_LOAD_INVALID_RESOURCE and ResourceLoader.load_threaded_get_status(close_selected)==ResourceLoader.THREAD_LOAD_INVALID_RESOURCE,"close did not issue native threaded loader token")
	closing.shutdown()
	print("SCRIPT_CARD_CLOSE_US ", Time.get_ticks_usec()-close_start)

	var empty:=Reader.new(Fake.new())
	var frame:=Engine.get_process_frames()
	ck(await empty.drain_before_quit(self) and Engine.get_process_frames()==frame,"no pending ticket means no quit delay")
	var fake:=Fake.new()
	var timed:=Reader.new(fake)
	ck(not timed.ready_for_travel(A),"close test has an unresolved script")
	# Finish after two process frames. The close coroutine must not return
	# early or start another reader during this drain.
	_finish_during_close(fake,timed)
	ck(await timed.drain_before_quit(self) and timed.pending_count()==0,"frame-pumped close waits for owned reader")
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
	var r:=Reader.new(null,func():skies.ready())
	r.browse(looked,0)
	r.browse(looked,350)
	ck(r.pending_count()==1,"a real place is read from its card")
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
	var other: Script=load(looked)
	ck(other!=null and other.can_instantiate(),"the place only looked at is whole")
	r.shutdown()

func run()->void:
	deterministic()
	await native()
	await real_places()
	# Production entrypoint contract, independent of executing the asset map.
	var lake:=FileAccess.get_file_as_string("res://Lake.gd")
	ck(lake.contains("if away and chrome.travel_open and not chrome.settings_open and picker.is_visible_in_tree():"),"hover requires actual visible card and no settings")
	ck(lake.contains("if not _script_card.ready_for_travel(MapCatalog.find(_travel_to).get('script','')): return"),"selected script terminal precedes builder creation")
	ck(lake.contains("if leaving: return\n\t_script_card.poll()\n\t_tend_travel()"),"poll after quit guard")
	ck(lake.contains("func _forget_script_card() -> void:\n\tif _ahead_work!=null: return\n\t_script_card.cancel()"),"active builder holds selected script through cancellation")
	ck(lake.contains("_save_before_exit()\n\t_drop_ahead()\n\tif not _script_card.shutdown():"),"safe save then builder join then external shutdown diagnostic")
	ck(lake.contains("_save_before_exit()\n\tset_audio(false)\n\t_quit_game()") and lake.contains("await _script_card.drain_before_quit(get_tree())"),"orderly exit saves and silences before frame-pumped asynchronous drain")
	ck(lake.contains("if id!=map_id and _script_card.pending_count()>0: return false"),"direct travel also forbids reader/builder overlap")
	ck(lake.contains("while _ahead_work!=null and _ahead_work.is_alive():\n\t\tawait get_tree().process_frame\n\tget_tree().quit()"),"normal close pumps frames before terminal builder join, without arrival")
	var implementation:=FileAccess.get_file_as_string("res://maps/ScriptOnCard.gd")
	ck(not implementation.contains("ResourceLoader.load_threaded_") and implementation.contains("ResourceLoader.load.bind(path,\"Script\",ResourceLoader.CACHE_MODE_REUSE)"),"ordinary REUSE only; no native async request/status/get")
	print("SCRIPT_ON_CARD_TRIAL: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
