extends "res://tools/CheckedTree.gd"
## CI: (?m)^SHADER_STOCK_TRIAL: \d+ checks, 0 failures$
## FSR 2.2 and TAA need a second set of the game's shaders; it is made once for
## each graphics card. Headless: --script tests/ShaderStockTrial.gd
const Stock := preload("res://scripts/save/ShaderStock.gd")
const Graphics := preload("res://scripts/save/Graphics.gd")
var checks := 0
var failures := 0


func check(ok: bool, what: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	push_error("SHADER_STOCK_TRIAL: " + what)


func _initialize() -> void:
	var g := Graphics.new()
	check(not Stock.wanted(g), "the default choice needs no second set")
	g.set_option("upscale", "fsr", false)
	check(not Stock.wanted(g), "nor does FSR 1.0")
	g.set_option("upscale", "fsr2", false)
	check(Stock.wanted(g), "FSR 2.2 does")
	g.set_option("upscale", "off", false)
	g.set_option("aa", "taa", false)
	check(Stock.wanted(g), "and TAA")
	check(not Stock.due(g), "a headless run makes none")
	var note := "user://stock-%d.txt" % OS.get_process_id()
	check(not Stock.ready("card A", note), "not made yet")
	Stock.note_ready("card A", note)
	check(Stock.ready("card A", note) and not Stock.ready("card B", note), "made for this card only")
	DirAccess.remove_absolute(note)
	var paths := Stock.files()
	check(paths.size() > 180, "it knows the game's shaders: %d" % paths.size())
	for one: String in ["res://maps/photoreal/WaterReal.gdshader", "res://Skin.gdshader"]:
		check(one in paths, "among them " + one)
	print("SHADER_STOCK_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
