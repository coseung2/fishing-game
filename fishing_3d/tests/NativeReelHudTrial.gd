extends "res://tools/CheckedTree.gd"
## CI: (?m)^NATIVE_REEL_HUD_TRIAL: [1-9]\d* checks, 0 failures$
## Exercise actual Hud._draw via CanvasItem redraws, retaining its drawing calls.
## The former payout label is deliberately gone; drag notice keeps its only text slot.
## Real GDScript TugFight/RustTug fields drive the fake host, no native DLL or
## fish solver step. This verifies slot decisions and placement, not GPU pixels.

const RustTug := preload("res://scripts/fishing/RustTug.gd")
const TugFight := preload("res://scripts/fishing/TugFight.gd")

class TraceHud extends "res://Hud.gd":
	var serial := 0
	var reel_texts: Array[Dictionary] = []
	var bars := 0
	func _draw() -> void:
		serial += 1
		bars = 0
		reel_texts.clear()
		super._draw()
	func text(c,s,px=20):
		if s.begins_with("드래그") or s.begins_with("풀린 줄"):
			reel_texts.append({"value":s,"center":c,"font_size":px})
		super.text(c,s,px)
	func tension_bar(tension:float, limit:float, t:float, words:bool, only_lure:=false, whole:=0.0) -> void:
		bars += 1
		super.tension_bar(tension,limit,t,words,only_lure,whole)

class HostFight extends RefCounted:
	var phase := "fight"
	var tug
	var tug_mode := false
	var cast_depth_m := 0.0
	var spin
	var speed_until_ms := 0
	var wind_percent := 100
	var bob := Vector3.ZERO
	var hand := false
	func native_fight() -> bool:
		return phase in ["fight","land"] and tug is RustTug
	func strain_view() -> Vector2: return Vector2(38.0,92.0)
	func in_hand() -> bool: return hand
	func line_tension() -> float: return 22.0
	func line_limit() -> float: return 92.0

class HostLake extends Node:
	var f := HostFight.new()
	var screen := "play"
	var chrome
	var teach := false
	var expire := 0.0
	func needs_lesson() -> bool: return teach
	func conditions_text() -> String: return "fixture"
	func place_title() -> String: return "fixture"

var checks := 0
var failures := 0
var hud: TraceHud
var lake: HostLake
var panel: Control
var native := RustTug.new()
func _initialize() -> void:
	_run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("NATIVE_REEL_HUD_FAIL: ",label)
func draw_case(label:String, expected:String, bars:int) -> void:
	var before: int = hud.serial
	hud.queue_redraw()
	for i in 5:
		await process_frame
		if hud.serial>before: break
	check(hud.serial>before,label+" actual redraw")
	check(hud.bars==bars,label+" same single-bar policy")
	check(hud.reel_texts.size()==(0 if expected.is_empty() else 1),label+" exclusive readout")
	check(hud.reel_texts.all(func(v):return not str(v.value).begins_with("풀린 줄")),label+" no obsolete payout text")
	if not expected.is_empty() and not hud.reel_texts.is_empty():
		var got: Dictionary = hud.reel_texts[0]
		check(got.value==expected,label+" actual value: "+str(got.value))
		check(got.center==Vector2(hud.size.x*.5,hud.size.y-88) and got.font_size==18,label+" unchanged drag slot")
	if bars>0: check(bool(hud.drawn.get("line",false)),label+" base tension drawer ran")
	print("NATIVE_REEL_HUD ",label," bars=",hud.bars," texts=",hud.reel_texts)
func _run() -> void:
	lake=HostLake.new()
	root.add_child(lake)
	panel=Control.new()
	root.add_child(panel)
	panel.size=Vector2(1280,720)
	hud=TraceHud.new()
	hud.game=lake
	panel.add_child(hud)
	await process_frame
	check(hud.size==Vector2(1280,720),"1280x720 intended layout")
	lake.f.tug=native
	native.line=16.2
	native.slip=0.0
	await draw_case("no outgoing","",1)
	native.reel_rate=.9
	await draw_case("only retrieval","",1)
	native.reel_rate=0.0
	native.slip=0.05
	await draw_case("at cutoff","",1)
	native.slip=-1.0
	await draw_case("negative rate","",1)
	native.slip=.051
	await draw_case("actual outgoing","",1)
	check(hud._line_ring_center().is_equal_approx(Vector2(1003,668)),"1280x720 compact ring slot past full needle")
	panel.size=Vector2(1920,1080)
	await process_frame
	check(hud.size==Vector2(1920,1080),"1920x1080 intended layout")
	await draw_case("1080p same slot","",1)
	check(hud._line_ring_center().is_equal_approx(Vector2(1323,1028)),"1920x1080 compact ring slot past full needle")
	panel.size=Vector2(1280,720)
	await process_frame
	native.line=0.0
	await draw_case("finite zero length","",1)
	native.line=24.5
	native.reel_rate=.8
	await draw_case("outgoing while retrieving","",1)
	native.drag_notice=1.2
	await draw_case("drag priority","드래그 1.9 kgf",1)
	native.slip=0.0
	await draw_case("drag without outgoing","드래그 1.9 kgf",1)
	native.drag_notice=0.0
	await draw_case("drag expired and no outgoing","",1)
	native.slip=.7
	native.line=34.0
	lake.teach=true
	await draw_case("lesson native","",1)
	check(not bool(hud.drawn.get("ring",true)) and bool(hud.drawn.get("tug",false)),"native no lesson ring")
	lake.teach=false
	native.slip=INF
	await draw_case("nonfinite slip","",1)
	native.slip=.8
	native.line=NAN
	await draw_case("nonfinite line","",1)
	native.line=-.1
	await draw_case("negative line","",1)
	native.line=40.0
	native.drag_notice=1.2
	lake.f.phase="land"
	await draw_case("landing no readout","",1)
	lake.f.phase="idle"
	await draw_case("idle no readout","",0)
	lake.f.phase="wait"
	lake.f.spin=RefCounted.new()
	await draw_case("lure wait unchanged","",1)
	lake.f.spin=null
	lake.f.phase="bite"
	lake.f.tug_mode=true
	await draw_case("tug bite unchanged","",0)
	lake.f.phase="fight"
	lake.f.tug=TugFight.new()
	lake.f.tug.slip=.9
	lake.f.tug.line=50.0
	await draw_case("legacy tug unchanged","",0)
	lake.f.tug=null
	lake.f.tug_mode=false
	await draw_case("classic fight unchanged","",1)
	lake.f.tug=native
	native.drag_notice=0.0
	lake.f.hand=true
	await draw_case("in hand no draw","",0)
	lake.f.hand=false
	await draw_case("native before pause","",1)
	lake.screen="pause"
	hud.hide()
	var before:=hud.serial
	for i in 3: await process_frame
	check(not hud.is_visible_in_tree() and hud.serial==before,"paused HUD hidden, no new draw")
	native.slip=0.0
	lake.screen="play"
	hud.show()
	await draw_case("resumed without outgoing","",1)
	check(not bool(hud.drawn.get("ring",true)),"no new ring")
	panel.free()
	lake.free()
	print("NATIVE_REEL_HUD_TRIAL: %d checks, %d failures" %[checks,failures])
	quit(0 if failures==0 else 1)
