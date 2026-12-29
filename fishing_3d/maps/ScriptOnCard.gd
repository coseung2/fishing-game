extends RefCounted
## The stable card reads only its destination Script (normal REUSE). Explicit
## travel can start a second, selected read while the stale speculative one
## drains; it never waits for the stale path or adds a renderer/model job.
const DWELL_MS := 350
const SPECULATIVE_LIMIT := 1
const EXPLICIT_LIMIT := 2
const QUIT_DRAIN_MS := 2000

class Loader extends RefCounted:
	func status(path: String) -> int:
		return ResourceLoader.load_threaded_get_status(path)
	func cached(path: String) -> Resource:
		return ResourceLoader.get_cached_ref(path)
	func request(path: String) -> bool:
		return ResourceLoader.load_threaded_request(path, "Script", false, ResourceLoader.CACHE_MODE_REUSE) == OK
	func take(path: String) -> Resource:
		return ResourceLoader.load_threaded_get(path)

var _loader
var _prepare: Callable
var _wanted := ""
var _since := 0
var _held: Script
var _settled := false
var _committed := false
var _closed := false
var _draining := false
var _tickets: Dictionary = {} # paths -> process frame of last status query
# A lookup of a foreign ticket must also avoid repeated status calls in one
# frame, as Godot can promote work on repeated queries.
var _queried: Dictionary = {} # paths -> status (only current process frame)
var _query_frame := -1

func _init(loader: Variant = null, prepare := Callable()) -> void:
	_loader = Loader.new() if loader == null else loader
	_prepare = prepare

static func path_ok(path: String) -> bool:
	return path.begins_with("res://") and path.simplify_path()==path and not path.substr(6).contains("//") \
		and not path.contains("\\") and not path.substr(6).contains(":") and path.get_extension()=="gd"

func pending_count() -> int: return _tickets.size()
func held() -> Script: return _held

func _status(path: String, frame: int) -> int:
	if _query_frame != frame:
		_query_frame = frame
		_queried.clear()
	if not _queried.has(path):
		_queried[path] = _loader.status(path)
	return int(_queried[path])

## Poll only owned tokens, once per process frame. A terminal token is taken
## exactly once. A missing ticket is no longer observably owned.
func poll(frame: int = -1) -> void:
	if frame < 0: frame = Engine.get_process_frames()
	for path: String in _tickets.keys():
		if int(_tickets[path]) == frame: continue
		_tickets[path] = frame
		var status := _status(path, frame)
		if status==ResourceLoader.THREAD_LOAD_IN_PROGRESS: continue
		_tickets.erase(path)
		var got: Resource = null
		if status!=ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			got = _loader.take(path)
		# We consumed the token, so a later same-frame new selection can
		# request this path without a second status query.
		_queried[path]=ResourceLoader.THREAD_LOAD_INVALID_RESOURCE
		if not _closed and _wanted==path:
			_held = got as Script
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
## switched card cannot release an unfinished token, but drops its hold.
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
	if _closed or _draining or not path_ok(path): return true
	if frame<0: frame=Engine.get_process_frames()
	_choose(path, 0)
	_committed=true
	return _read(path, true, frame)

func _read(path: String, explicit: bool, frame: int) -> bool:
	if _settled: return true
	if _tickets.has(path): return false
	var status:=_status(path,frame)
	# Foreign owner must consume its own ticket. Wait only for the
	# *selected* path when it is already reading; no foreign get.
	if status==ResourceLoader.THREAD_LOAD_IN_PROGRESS: return false
	var cached: Resource = _loader.cached(path)
	if cached is Script:
		_held=cached
		_settled=true
		return true
	if status!=ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		# Externally owned terminal ticket: factory uses normal REUSE.
		_settled=true
		return true
	if _tickets.size()>=(EXPLICIT_LIMIT if explicit else SPECULATIVE_LIMIT): return false
	if _prepare.is_valid(): _prepare.call()
	if _loader.request(path):
		_tickets[path]=frame
		return false
	# Request refusal is not a ticket and must not strand the travel cover.
	_settled=true
	return true

## Normal menu/window quit has saved and muted already. Give our owned
## tickets a bounded chance to finish while the main thread keeps pumping
## frames. Godot 4.8 can leak a native load-token RefCounted at exit when a
## terminal token remains unclaimed, even after the read itself finishes.
## Never wait in load_threaded_get; a timeout still permits game exit.
func drain_before_quit(tree: SceneTree, limit_ms: int = QUIT_DRAIN_MS) -> bool:
	_draining=true
	var deadline:=Time.get_ticks_msec()+clampi(limit_ms,0,QUIT_DRAIN_MS)
	poll()
	while not _tickets.is_empty() and Time.get_ticks_msec()<deadline:
		await tree.process_frame
		poll()
	return _tickets.is_empty()

## Only terminal tokens can be drained at process teardown. Do not
## synchronously join unfinished speculative resource reads on close.
func shutdown(frame: int = -1) -> void:
	cancel()
	_closed=true
	poll(frame)
	_tickets.clear()
