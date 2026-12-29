extends RefCounted
## Optional direct imported texture reads for a stable destination card.
## Only owns requests started here. The map still loads its usual resources
## with REUSE, and never waits on this speculative reader.
const FILE := "res://maps/card_textures.json"
const DWELL_MS := 350
# One of the eight speculative tickets is reserved for the script reader.
const MAX_TICKETS := 7
const MAX_BYTES := 64 * 1024 * 1024
const EXTENSIONS := ["webp", "png"]
const MAP_PREFIX := "res://assets/photoreal/"

class Loader extends RefCounted:
	func exists(path: String) -> bool:
		return ResourceLoader.exists(path, "CompressedTexture2D")
	func cached(path: String) -> bool:
		return ResourceLoader.has_cached(path)
	func status(path: String) -> int:
		return ResourceLoader.load_threaded_get_status(path)
	func request(path: String) -> bool:
		return ResourceLoader.load_threaded_request(path, "CompressedTexture2D", false, ResourceLoader.CACHE_MODE_REUSE) == OK
	func take(path: String) -> Resource:
		return ResourceLoader.load_threaded_get(path)

var _loader
var _manifest: Dictionary
var _manifest_read := false
var _id := ""
var _since := 0
var _generation := 0
var _attempted := false
var _committed := false
# Abandoned inflight requests still occupy the count and byte budgets.
var _tickets: Dictionary = {} # path -> {generation, gpu_bytes}
var _held: Dictionary = {} # path -> {texture, gpu_bytes}
var _closed := false

func _init(manifest: Variant = null, loader: Variant = null) -> void:
	_loader = Loader.new() if loader == null else loader
	if manifest is Dictionary:
		_manifest = manifest
		_manifest_read = true

static func _path_ok(path: String) -> bool:
	return path.begins_with(MAP_PREFIX) and path.simplify_path() == path and not path.contains("\\") \
		and not path.substr(6).contains(":") and not path.substr(6).contains("//") \
		and path.get_extension() in EXTENSIONS

func _entries(id: String) -> Array:
	if not _manifest_read:
		_manifest_read = true
		if FileAccess.file_exists(FILE):
			var json := JSON.new()
			if json.parse(FileAccess.get_file_as_string(FILE)) == OK and json.data is Dictionary:
				_manifest = json.data
	if _manifest.get("version") != 1 or not _manifest.get("maps") is Dictionary:
		return []
	var entries: Variant = _manifest.maps.get(id, [])
	return entries if entries is Array else []

func bytes_reserved() -> int:
	var total := 0
	for one: Dictionary in _tickets.values(): total += int(one.gpu_bytes)
	for one: Dictionary in _held.values(): total += int(one.gpu_bytes)
	return total

func pending_count() -> int:
	return _tickets.size()

func held_count() -> int:
	return _held.size()

## Main thread only: inspect each owned ticket once per frame. Never get an
## in-progress resource; it would stall this frame. Invalid means ownership
## is no longer observable, so forget rather than attempt a second get.
func poll(frame: int = -1) -> void:
	if frame < 0: frame = Engine.get_process_frames()
	for path: String in _tickets.keys():
		var one: Dictionary = _tickets[path]
		# Godot may promote progress on repeated polls in the same process
		# frame. One query per owned ticket per frame, including close.
		if one.polled_frame == frame: continue
		one.polled_frame = frame
		var status: int = _loader.status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS: continue
		_tickets.erase(path)
		if status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE: continue
		var got: Resource = _loader.take(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED and got is CompressedTexture2D and one.generation == _generation and not _id.is_empty() and not _closed:
			_held[path] = {"texture": got, "gpu_bytes": one.gpu_bytes}

## A changed or closed card forgets completed resources immediately. Work
## already submitted cannot be cancelled; it drains in later frames.
func cancel() -> void:
	if _id.is_empty() and not _committed: return
	_generation += 1
	_id = ""
	_held.clear()
	_attempted = false
	_committed = false

## Observed continuously by Lake, only while the actual card is visible.
## Other ticket owners (warmup, portraits) must finish before starting a
## speculative texture cohort. Script reader is separately reserved.
func tick(id: String, eligible: bool, now_ms: int, competing: bool = false, frame: int = -1) -> void:
	if _closed: return
	if frame < 0: frame = Engine.get_process_frames()
	poll(frame)
	if _committed: return
	if not eligible or id.is_empty():
		cancel()
		return
	if _id != id:
		cancel()
		_id = id
		_since = now_ms
	if _attempted or now_ms - _since < DWELL_MS or competing or _tickets.size() >= MAX_TICKETS or bytes_reserved() >= MAX_BYTES:
		return
	_attempted = true
	var seen:= {}
	for entry: Variant in _entries(id):
		if _tickets.size() >= MAX_TICKETS: break
		if not entry is Dictionary or not entry.get("path") is String: continue
		var path: String = entry.path
		if seen.has(path): continue
		seen[path]=true
		var estimate: Variant = entry.get("gpu_bytes")
		if typeof(estimate) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(estimate)) or float(estimate) != floorf(float(estimate)) or estimate < 1 or estimate > MAX_BYTES: continue
		var size := int(estimate)
		if not _path_ok(path) or _tickets.has(path) or _held.has(path) or bytes_reserved() + size > MAX_BYTES: continue
		if not _loader.exists(path) or _loader.cached(path) or _loader.status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE: continue
		if _loader.request(path):
			_tickets[path] = {"generation": _generation, "gpu_bytes": size, "polled_frame": frame}

## Only already-issued selected reads may finish during travel. A click never
## waits, and an earlier card's ticket can never become the new card's hold.
func commit(id: String) -> void:
	if _closed: return
	if _id != id:
		cancel()
		_id = id
	_committed = true
	_attempted = true

## Final scene teardown has no further polling frames. Consume terminal
## owned requests only; unfinished engine tasks are left to engine teardown,
## never synchronously joined here. Production has one Lake until exit.
func shutdown(frame: int = -1) -> void:
	cancel()
	_closed = true
	poll(frame)
	_tickets.clear()
