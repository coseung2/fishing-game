extends RefCounted
## The stable card reads only its destination Script (normal REUSE). Explicit
## travel can start a second, selected read while the stale speculative one
## drains. Neither reader may overlap the builder; the cover keeps pumping
## frames until both have joined. No renderer/model job is added.
const DWELL_MS := 350
const SPECULATIVE_LIMIT := 1
const EXPLICIT_LIMIT := 2
# Godot #120661: the native load_threaded API can leak nested LoadTokens
# even after all results have been collected. Ordinary ResourceLoader.load
# on an owned Thread keeps its nested loads on that thread.
# Do not go back to load_threaded_request here, though it is a little faster:
# with four workers (a four-thread PC, the CI server) it goes on reading a
# place's preloads after saying it is done, and quitting then hangs or crashes.
class Loader extends RefCounted:
	func cached(path: String) -> Resource:
		return ResourceLoader.get_cached_ref(path)
	func request(path: String) -> Variant:
		var worker:=Thread.new()
		if worker.start(ResourceLoader.load.bind(path,"Script",ResourceLoader.CACHE_MODE_REUSE))!=OK: return null
		return worker
	func running(worker: Thread) -> bool:
		return worker.is_alive()
	func take(worker: Thread) -> Resource:
		return worker.wait_to_finish()

var _loader
var _prepare: Callable
var _wanted := ""
var _since := 0
var _held: Script
var _settled := false
var _committed := false
var _closed := false
var _draining := false
var _readers: Dictionary = {} # path -> [owned worker, last polled process frame]

func _init(loader: Variant = null, prepare := Callable()) -> void:
	_loader = Loader.new() if loader == null else loader
	_prepare = prepare

static func path_ok(path: String) -> bool:
	return path.begins_with("res://") and path.simplify_path()==path and not path.substr(6).contains("//") \
		and not path.contains("\\") and not path.substr(6).contains(":") and path.get_extension()=="gd"

func pending_count() -> int: return _readers.size()
func held() -> Script: return _held

## Main only: join exactly once, and only after is_alive is false. No result
## or scene object is touched by the reader except ordinary ResourceLoader.
func poll(frame: int = -1) -> void:
	if frame < 0: frame = Engine.get_process_frames()
	for path: String in _readers.keys():
		var entry: Array = _readers[path]
		if int(entry[1]) == frame: continue
		entry[1] = frame
		if _loader.running(entry[0]): continue
		var got: Resource = _loader.take(entry[0])
		_readers.erase(path)
		if not _closed and _wanted==path:
			_held = got as Script if got is Script and got.can_instantiate() else null
			_settled = true # failed read: original factory is the fallback

func _choose(path: String, now_ms: int) -> void:
	if _wanted==path: return
	_wanted=path
	_since=now_ms
	_held=null
	_settled=false

func cancel() -> void:
	_wanted=""
	_held=null
	_settled=false
	_committed=false

## Called continuously only for the visible stable card. A canceled or
## switched card cannot abandon an unfinished reader, but drops its hold.
func browse(path: String, now_ms: int, frame: int = -1, not_before_ms: int = 0) -> void:
	if _closed or _draining or _committed: return
	if not path_ok(path):
		cancel()
		return
	_choose(path, now_ms)
	if now_ms-_since<DWELL_MS or now_ms<not_before_ms: return
	if frame<0: frame=Engine.get_process_frames()
	_read(path, false, frame)

## Called beneath the loading cover, before creating the selected map.
## The first explicit click bypasses dwell but still reads asynchronously.
func ready_for_travel(path: String, frame: int = -1) -> bool:
	if _closed or _draining: return false
	if not path_ok(path): return _readers.is_empty()
	if frame<0: frame=Engine.get_process_frames()
	_choose(path, 0)
	_committed=true
	var settled:=_read(path, true, frame)
	# Even if the selected script is ready, its builder cannot overlap an
	# abandoned reader compiling shared dependencies.
	return settled and _readers.is_empty()

func _read(path: String, explicit: bool, frame: int) -> bool:
	if _settled: return true
	if _readers.has(path): return false
	var cached: Resource = _loader.cached(path)
	if cached is Script and cached.can_instantiate():
		_held=cached
		_settled=true
		return true
	if _readers.size()>=(EXPLICIT_LIMIT if explicit else SPECULATIVE_LIMIT): return false
	if _prepare.is_valid(): _prepare.call()
	var worker: Variant=_loader.request(path)
	if worker!=null:
		_readers[path]=[worker,frame]
		return false
	# Thread.start refusal is not a reader. The original factory is the
	# fallback, after any stale reader has joined.
	_settled=true
	return true

## Normal menu/window quit saves and mutes first. No finite timeout can
## guarantee completion of an ordinary ResourceLoader.load. Keep pumping
## main frames until all readers have finished and have been joined, without
## abandoning a Thread or joining it while alive.
func drain_before_quit(tree: SceneTree, on_wait := Callable()) -> void:
	_draining=true
	cancel()
	poll()
	while not _readers.is_empty():
		if on_wait.is_valid(): on_wait.call()
		await tree.process_frame
		poll()

## A normal quit has no owned readers by the time the scene exits.
## External scene teardown may still have readers; never abandon them.
func shutdown(frame: int = -1) -> bool:
	cancel()
	_closed=true
	poll(frame)
	return _readers.is_empty()
