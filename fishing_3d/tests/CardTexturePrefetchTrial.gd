extends "res://tools/CheckedTree.gd"
## CI: (?m)^CARD_TEXTURE_PREFETCH_TRIAL: [1-9]\d* checks, 0 failures$
## Deterministic ticket ownership, dwell, memory estimate and cancellation.
const Reader := preload("res://maps/CardTexturePrefetch.gd")
const P := "res://assets/photoreal/"

class FakeLoader extends RefCounted:
	var states: Dictionary = {}
	var requests: Array[String] = []
	var takes: Array[String] = []
	var cache: Dictionary = {}
	var rejected: Dictionary = {}
	var wrong: Dictionary = {}
	var missing: Dictionary = {}
	var invalid_takes := 0
	var status_calls:=0
	func exists(path: String) -> bool: return not missing.has(path)
	func cached(path: String) -> bool: return cache.has(path)
	func status(path: String) -> int:
		status_calls+=1
		return int(states.get(path, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE))
	func request(path: String) -> bool:
		requests.append(path)
		if rejected.has(path): return false
		states[path] = ResourceLoader.THREAD_LOAD_IN_PROGRESS
		return true
	func take(path: String) -> Resource:
		if status(path) in [ResourceLoader.THREAD_LOAD_INVALID_RESOURCE, ResourceLoader.THREAD_LOAD_IN_PROGRESS]:
			invalid_takes += 1
		takes.append(path)
		var result: Resource = null
		if status(path) == ResourceLoader.THREAD_LOAD_LOADED:
			result = ImageTexture.new() if wrong.has(path) else CompressedTexture2D.new()
		states.erase(path)
		return result
	func complete(path: String, failed: bool = false) -> void:
		states[path] = ResourceLoader.THREAD_LOAD_FAILED if failed else ResourceLoader.THREAD_LOAD_LOADED

var checks := 0
var failures := 0
func ck(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("CARD_TEXTURE_PREFETCH_FAIL: ", what)

func entries(prefix: String, count: int, size: int = 1024) -> Array:
	var out := []
	for n in count:
		out.append({"path": P+prefix+str(n)+".webp", "gpu_bytes": size})
	return out

func plan(a: Array, b: Array = []) -> Dictionary:
	return {"version": 1, "maps": {"a": a, "b": b}}

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var loader := FakeLoader.new()
	var r := Reader.new(plan(entries("a", 12), entries("b", 12)), loader)
	for elapsed in [0, 100, 349]:
		r.tick("a", true, elapsed, false, elapsed)
		ck(loader.requests.is_empty(), "dwell under 350ms: %d" % elapsed)
	r.tick("a", true, 350, false, 350)
	var status_count:=loader.status_calls
	r.tick("a",true,350,false,350)
	ck(loader.status_calls==status_count,"same frame native ticket status not polled again")
	ck(loader.requests.size()==7 and r.pending_count()==7, "seven texture tickets plus one reserved script")
	for elapsed in [1000, 2000, 3000]:
		r.tick("a", true, elapsed, false, elapsed)
		ck(loader.requests.size()==7, "no repeated cohort at %dms" % elapsed)
	r.tick("b", true, 3001, false, 3001)
	r.tick("b", true, 3351, false, 3351)
	ck(loader.requests.size()==7 and r.pending_count()==7, "abandoned tickets still occupy budget")
	for path in loader.requests.duplicate(): loader.complete(path)
	r.tick("b", true, 3400, false, 3400)
	ck(loader.requests.size()==14 and loader.takes.size()==7 and r.held_count()==0, "old generation drained once, new cohort starts")
	loader.complete(P+"b0.webp")
	r.tick("b", true, 3401, false, 3401)
	ck(r.held_count()==1 and r.pending_count()==6, "selected completed resource held")
	r.commit("b")
	ck(r.held_count()==1 and loader.invalid_takes==0, "commit nonblocking, no in-progress get")
	loader.complete(P+"b1.webp")
	r.tick("", false, 3402, false, 3402)
	ck(r.held_count()==2 and r.pending_count()==5, "selected references survive covered travel")
	r.cancel()
	ck(r.held_count()==0 and r.pending_count()==5, "arrival/cancel drops holds immediately")
	for i in range(2, 7): loader.complete(P+"b"+str(i)+".webp")
	r.tick("", false, 3403, false, 3403)
	ck(r.pending_count()==0 and r.held_count()==0 and loader.takes.size()==14, "abandoned completion discarded")
	ck(loader.invalid_takes==0, "all gets were terminal")

	# A partial old generation can have both completed holds and pending
	# reservations. Flipping drops only holds, not the unfinished byte budget.
	var budget_loader:=FakeLoader.new()
	r=Reader.new(plan(entries("m",4,16*1024*1024),entries("n",4,16*1024*1024)),budget_loader)
	r.tick("a",true,0, false, 0)
	r.tick("a",true,350, false, 350)
	budget_loader.complete(P+"m0.webp")
	r.tick("a",true,351, false, 351)
	ck(r.held_count()==1 and r.pending_count()==3 and r.bytes_reserved()==Reader.MAX_BYTES,"held plus pending counts against budget")
	r.tick("b",true,352, false, 352)
	ck(r.held_count()==0 and r.bytes_reserved()==48*1024*1024,"abandoned pending still reserves bytes after flip")
	r.tick("b",true,702, false, 702)
	ck(budget_loader.requests.size()==5 and r.pending_count()==4 and r.bytes_reserved()==Reader.MAX_BYTES,"new cohort fills only freed 16MiB")
	for path:String in budget_loader.requests: budget_loader.complete(path)
	r.tick("b",true,703, false, 703)
	ck(r.held_count()==1 and r.bytes_reserved()==16*1024*1024 and r.pending_count()==0,"stale terminal drops reservations, selected hold remains")
	r.cancel()

	var skipped := FakeLoader.new()
	var candidates := [
		{"path": P+"cached.webp", "gpu_bytes": 1024},
		{"path": P+"foreign.webp", "gpu_bytes": 1024},
		{"path": P+"scene.glb", "gpu_bytes": 1024},
		{"path": P+"shader.gdshader", "gpu_bytes": 1024},
		{"path": P+"material.tres", "gpu_bytes": 1024},
		{"path": P+"photo.jpg", "gpu_bytes": 1024},
		{"path": "res://ui/art/cover.webp", "gpu_bytes": 1024},
		{"path": "res://catch/models/fish_body.webp", "gpu_bytes": 1024},
		{"path": "res://assets/models/name.png", "gpu_bytes": 1024},
		{"path": "res://assets/materials/excluded.webp", "gpu_bytes": 1024},
		{"path": "res://nature/excluded.png", "gpu_bytes": 1024},
		{"path": P+"double//alias.webp", "gpu_bytes": 1024},
		{"path": P+"bad.webp", "gpu_bytes": "32"},
		"corrupt entry",
		{"path": P+"../alias.webp", "gpu_bytes": 1024},
		{"path": "user://alias.webp", "gpu_bytes": 1024},
		{"path": P+"unknown.webp"},
		{"path": P+"fraction.webp", "gpu_bytes": 2.5},
		{"path": P+"missing.webp", "gpu_bytes": 1024},
		{"path": P+"reject.webp", "gpu_bytes": 1024},
		{"path": P+"reject.webp", "gpu_bytes": 1024},
		{"path": P+"large.webp", "gpu_bytes": Reader.MAX_BYTES+1},
		{"path": P+"good.webp", "gpu_bytes": 32*1024*1024},
		{"path": P+"good.webp", "gpu_bytes": 32*1024*1024},
		{"path": P+"too_many.webp", "gpu_bytes": 33*1024*1024},
		{"path": P+"failed.webp", "gpu_bytes": 16*1024*1024},
		{"path": P+"wrong.webp", "gpu_bytes": 16*1024*1024},
		{"path": P+"over.webp", "gpu_bytes": 1}
	]
	skipped.cache[P+"cached.webp"]=true
	skipped.states[P+"foreign.webp"]=ResourceLoader.THREAD_LOAD_LOADED
	skipped.missing[P+"missing.webp"]=true
	skipped.rejected[P+"reject.webp"]=true
	skipped.wrong[P+"wrong.webp"]=true
	r=Reader.new(plan(candidates),skipped)
	r.tick("a", true, 0, false, 0)
	r.tick("a", true, 350, true, 350)
	ck(skipped.requests.is_empty(), "competing warmup or portrait blocks cohort")
	r.tick("a", true, 351, false, 351)
	ck(skipped.requests==[P+"reject.webp",P+"good.webp",P+"failed.webp",P+"wrong.webp"] and r.pending_count()==3, "only known direct immutable textures within 64MiB")
	ck(r.bytes_reserved()==Reader.MAX_BYTES, "whole estimate reserved")
	skipped.complete(P+"good.webp")
	skipped.complete(P+"failed.webp", true)
	skipped.complete(P+"wrong.webp")
	r.tick("a", true, 1000, false, 1000)
	ck(r.held_count()==1 and r.pending_count()==0 and r.bytes_reserved()==32*1024*1024, "failed or non-compressed Texture2D rejected, read-only hold")
	ck(not skipped.takes.has(P+"foreign.webp") and skipped.invalid_takes==0, "foreign ticket untouched")
	r.tick("", false, 1001, false, 1001)
	ck(r.bytes_reserved()==0, "hidden/settings card drops all holds")
	r.tick("a", true, 1002, false, 1002)
	r.tick("a", true, 1351, false, 1351)
	ck(skipped.requests.size()==4, "reopening starts a new 350ms dwell")

	var click_loader := FakeLoader.new()
	r=Reader.new(plan(entries("x",2), entries("y",2)),click_loader)
	r.tick("a", true, 0, false, 0)
	r.tick("a", true, 350, false, 350)
	r.commit("b")
	ck(r.pending_count()==2 and r.held_count()==0 and click_loader.takes.is_empty(), "click on new card does not await stale tickets")
	click_loader.complete(P+"x0.webp")
	r.tick("", false, 351, false, 351)
	ck(r.held_count()==0 and click_loader.takes==[P+"x0.webp"], "stale ticket never transfers to selected generation")
	r.shutdown(351)
	ck(r.pending_count()==0 and click_loader.takes.size()==1, "shutdown leaves unfinished engine work alone")
	ck(click_loader.invalid_takes==0, "shutdown no blocking get")

	var blank := FakeLoader.new()
	r=Reader.new({"version":2,"maps":{"a":entries("v",1)}},blank)
	r.tick("a", true, 0, false, 0)
	r.tick("a", true, 1000, false, 1000)
	ck(blank.requests.is_empty(), "invalid manifest fails closed")
	r=Reader.new(plan(entries("v",1)),blank)
	r.tick("a", false, 0, false, 0)
	r.tick("a", false, 1000, false, 1000)
	ck(blank.requests.is_empty(), "headless/Compatibility/ineligible stays idle")
	# Guard the actual Lake boundary as well as the isolated queue: neither
	# programmatic entrypoint may replace a committed cohort on a live builder.
	var lake_source:=FileAccess.get_file_as_string("res://Lake.gd")
	ck(lake_source.contains("if _ahead_work==null: _card_textures.commit(_travel_to)") 		and lake_source.contains("if _ahead_work==null: _card_textures.commit(id)"), "both Lake commit entrypoints protect active builder holds")
	ck(lake_source.contains("func _cancel_card_reads() -> void:") 		and lake_source.contains("if _ahead_work!=null: return") 		and lake_source.contains("_cancel_card_reads() # attached resources now belong to the map"), "arrival release also protects an abandoned active builder")
	print("CARD_TEXTURE_PREFETCH_TRIAL: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
