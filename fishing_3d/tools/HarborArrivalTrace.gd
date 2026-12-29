extends RefCounted
## Diagnostic-only event buffer. No logging or rendering sync in timed calls.
static var active := false
static var zero := 0
static var utc_zero := 0.0
static var main_thread := 0
static var rows: Array = []
static var child_rows: Array = []
static var render_rows: Array = []
static var pipeline_rows: Array = []
static var pipeline_enabled := false
static var guard := Mutex.new()

static func begin() -> void:
	rows.clear()
	child_rows.clear()
	pipeline_rows.clear()
	guard.lock()
	render_rows.clear()
	utc_zero = Time.get_unix_time_from_system()
	zero = Time.get_ticks_usec()
	main_thread = OS.get_thread_caller_id()
	active = true
	guard.unlock()
	mark("input.begin")

static func mark(label: String) -> void:
	if not active: return
	rows.append([Time.get_ticks_usec() - zero, label])
	# Optional second cohort only: even a read-only server query may wait.
	if pipeline_enabled and (label.begins_with("travel.") or label.begins_with("build.") or label.begins_with("quay.") or label.begins_with("hall.") or label == "input.begin" or label == "input.return"):
		pipeline_snapshot(label)

static func pipeline_snapshot(label: String) -> void:
	if not active or not pipeline_enabled: return
	var began := Time.get_ticks_usec() - zero
	var counts := []
	for which in [
		RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS,
		RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
		RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
		RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
		RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
		counts.append(RenderingServer.get_rendering_info(which))
	pipeline_rows.append([began, Time.get_ticks_usec() - zero, label, counts])

## Called solely from the existing old-water render callback and its caller.
## Protect the buffer and shared start/stop gate; do not enqueue another call.
## A missing end means the trace closed before it was seen, not a zero cost.
static func thread_mark(label: String, card_id: int) -> void:
	guard.lock()
	if active:
		render_rows.append([Time.get_ticks_usec() - zero, label, card_id, OS.get_thread_caller_id()])
	guard.unlock()

## Extra signal detail is connected to direct children before entering the timed
## path. Labels are strings; no node/resource reference is retained by tracing.
static func child_mark(label: String, boundary: String) -> void:
	if active: child_rows.append([Time.get_ticks_usec() - zero, label, boundary])

static func finish() -> Array:
	guard.lock()
	active = false
	guard.unlock()
	return rows.duplicate(true)
