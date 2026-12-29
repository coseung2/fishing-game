extends RefCounted
## One detached map build's small cohort of ordinary read-only resource loads.
## The caller requests known assets before doing independent CPU work, takes
## them at their original use sites, and closes at every exit. Never use this
## for an IGNORE/private mutable import or an asynchronous scene build.
const MAX_REQUESTS := 8
const ASSET_TYPES := ['glb', 'gltf', 'tscn', 'scn', 'tres', 'res', 'webp', 'png', 'jpg', 'jpeg', 'exr', 'ogg', 'wav']
var _pending := {}
var _seen := {}
var _held := {}
var _started := 0
var _closed := false

func request(paths: Array) -> void:
	if _closed: return
	for value: Variant in paths:
		if _started >= MAX_REQUESTS: break
		if not value is String: continue
		var path: String = value
		if _seen.has(path) or _held.has(path): continue
		_seen[path] = true
		# Use the same canonical path for request/get. Other paths still work
		# via take's ordinary synchronous fallback.
		if not path.begins_with('res://') or path.contains('::') or path != path.simplify_path() or path.get_extension().to_lower() not in ASSET_TYPES: continue
		if ResourceLoader.has_cached(path) or not ResourceLoader.exists(path): continue
		# A pre-existing user token might be an unrelated owner's private
		# IGNORE request. Leave it alone; original REUSE load is the fallback.
		# Callers must not race an IGNORE request for the same path.
		if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE: continue
		# Godot 4.8 counts one user reference for *each* successful request,
		# even when another owner has already requested the same resource.
		# Do not spawn nested subtasks. An OK request must always be collected.
		if ResourceLoader.load_threaded_request(path, '', false, ResourceLoader.CACHE_MODE_REUSE) == OK:
			_pending[path] = true
			_started += 1

func take(path: String) -> Resource:
	if _closed: return load(path)
	if _held.has(path): return _held[path]
	var resource: Resource
	if _pending.has(path):
		_pending.erase(path)
		# Also collect failed loads; checking status and skipping a failed get
		# would strand that request's engine user reference.
		resource = ResourceLoader.load_threaded_get(path)
	if resource == null: resource = load(path)
	if resource != null: _held[path] = resource
	return resource

func close() -> void:
	if _closed: return
	_closed = true
	# Drain unused successful requests once, even if the load itself failed.
	for path: String in _pending.keys():
		_pending.erase(path)
		ResourceLoader.load_threaded_get(path)
	_held.clear()
	_seen.clear()

func _notification(what: int) -> void:
	# Last-ref early discard is a defensive fallback. Normal builders must
	# still close explicitly on their own thread, before leaving the build.
	if what == NOTIFICATION_PREDELETE and not _closed:
		# The script instance is already being destroyed: call the server
		# directly, not a method on self.
		for path: String in _pending.keys():
			ResourceLoader.load_threaded_get(path)
		_pending.clear()
