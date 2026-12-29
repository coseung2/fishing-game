extends RefCounted
const SOURCE_SHA := "4acde3a66a7b7959f3771fec862054b64243baa4"
## Isolated diagnosis only. No RS get_buffer/sync or logging during travel.
static var active := false
static var phase := "off"
static var started := 0
static var faded := 0
static var rows: Array = []
static var seen := {}
static var lock := Mutex.new()
static var meta := {}
static var disabled := false
static var quick := false
static var completed_sequence := 0
static var last_report := {}
# One dedicated map builder thread writes these counters. No per-part log or RS read.
static var builder_thread := -1
static var keep_depth := 0
static var keep_counts := {"hits":0,"misses":0,"hit_inclusive_us":0,"miss_inclusive_us":0,"outer_us":0}

static func worker_begin() -> void:
	if not active: return
	builder_thread = OS.get_thread_caller_id()
	keep_depth = 0
	keep_counts = {"hits":0,"misses":0,"hit_inclusive_us":0,"miss_inclusive_us":0,"outer_us":0}
	mark("worker_make_begin")

static func worker_end() -> void:
	if not active: return
	mark("worker_make_end")
	mark("bake_keep_aggregate", keep_counts.duplicate())
	builder_thread = -1

static func keep_begin() -> int:
	if not active or builder_thread < 0 or OS.get_thread_caller_id() != builder_thread: return -1
	keep_depth += 1
	return Time.get_ticks_usec()

static func keep_end(t: int, hit: bool) -> void:
	if t < 0: return
	var us := Time.get_ticks_usec() - t
	keep_counts["hits" if hit else "misses"] += 1
	keep_counts["hit_inclusive_us" if hit else "miss_inclusive_us"] += us
	keep_depth -= 1
	if keep_depth == 0: keep_counts["outer_us"] += us


static func begin(from_id: String, to_id: String) -> void:
	if active: return
	disabled = "--trace-disabled" in OS.get_cmdline_user_args()
	quick = false
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--trace-quick="): quick = true
	if disabled: return
	started = Time.get_ticks_usec()
	faded = 0
	meta = {"from": from_id, "to": to_id, "start_ticks_us": started, "start_unix_s": Time.get_unix_time_from_system(), "pid": OS.get_process_id(), "engine": Engine.get_version_info().get("string", ""), "source": SOURCE_SHA, "quick": quick}
	rows = []
	seen = {}
	phase = "covered_pending"
	active = true
	mark("travel_trigger")

static func mark(name: String, detail: Variant = null, once := false) -> void:
	if not active: return
	var t := Time.get_ticks_usec()
	lock.lock()
	if not once or not seen.has(name):
		rows.append({"name": name, "us": t - started, "detail": detail})
		seen[name] = true
	lock.unlock()

static func change_phase(next: String) -> void:
	if not active: return
	lock.lock()
	phase = next
	lock.unlock()

static func frame(which: String) -> void:
	if not active: return
	var t := Time.get_ticks_usec()
	lock.lock()
	var name := phase + "_" + which
	if not seen.has(name):
		rows.append({"name": name, "us": t - started, "detail": null})
		seen[name] = true
	lock.unlock()

static func fade_done() -> void:
	if not active: return
	faded = Time.get_ticks_usec()
	mark("fade_done")
	change_phase("uncovered")

static func should_finish() -> bool:
	if not active or faded == 0: return false
	lock.lock()
	var done := seen.has("uncovered_post_draw") and (quick or seen.has("first_w_move"))
	lock.unlock()
	return done or Time.get_ticks_usec() - faded > 5000000

static func finish(reason: String) -> void:
	if not active: return
	mark("trace_flush", reason)
	lock.lock()
	active = false
	meta["end_ticks_us"] = Time.get_ticks_usec()
	meta["end_unix_s"] = Time.get_unix_time_from_system()
	meta["events"] = rows.duplicate()
	last_report = meta.duplicate(true)
	completed_sequence += 1
	lock.unlock()
	print("FOREST_TRAVEL_TRACE " + JSON.stringify(meta))
