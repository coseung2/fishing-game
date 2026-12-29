extends RefCounted
## Diagnostic-only event buffer. No logging or rendering sync in timed calls.
static var active := false
static var zero := 0
static var rows: Array = []

static func begin() -> void:
	rows.clear()
	zero = Time.get_ticks_usec()
	active = true
	mark("input.begin")

static func mark(label: String) -> void:
	if not active: return
	rows.append([Time.get_ticks_usec() - zero, label])

static func finish() -> Array:
	active = false
	return rows.duplicate(true)
