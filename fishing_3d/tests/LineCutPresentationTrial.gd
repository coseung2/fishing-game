extends "res://tools/CheckedTree.gd"
## CI: (?m)^LINE_CUT_PRESENTATION_TRIAL: [1-9]\d* checks, 0 failures$
## Actual Hud CanvasItem calls with a narrow fake host; real RustTug inheritance,
## real TugGauge and real TackleSounds/PcmClip. No solver/hardware/pixel claim.
const Hud := preload("res://Hud.gd")
const RustTug := preload("res://scripts/fishing/RustTug.gd")
const TugFight := preload("res://scripts/fishing/TugFight.gd")
const TugGauge := preload("res://scripts/fishing/TugGauge.gd")
const TackleSounds := preload("res://scripts/audio/TackleSounds.gd")

class TraceHud extends "res://Hud.gd":
	var serial := 0
	var bars := 0
	var labels: Array[String] = []
	var text_geometry: Array[Dictionary] = []
	var geometry: Array[Dictionary] = []
	var bar_lines: Array[Dictionary] = []
	var tracing_bar := false
	func _draw() -> void:
		serial += 1
		bars = 0
		labels.clear()
		text_geometry.clear()
		geometry.clear()
		bar_lines.clear()
		super._draw()
	func text(c,s,px=20):
		labels.append(str(s))
		text_geometry.append({"center":[c.x,c.y],"text":str(s),"px":px,"color":[WHITE.r,WHITE.g,WHITE.b,WHITE.a]})
		super.text(c,s,px)
	func tension_bar(tension:float, limit:float, t:float, words:bool, only_lure:=false, whole:=0.0) -> void:
		bars += 1
		tracing_bar=true
		super.tension_bar(tension,limit,t,words,only_lure,whole)
		tracing_bar=false
	func line(a,b,col,w=2):
		if tracing_bar: bar_lines.append({"a":[a.x,a.y],"b":[b.x,b.y],"color":[col.r,col.g,col.b,col.a],"width":w})
		super.line(a,b,col,w)
	func _ring_arc(center:Vector2,radius:float,from:float,to:float,col:Color,width:float)->void:
		geometry.append({"type":"arc","center":[center.x,center.y],"radius":radius,"from":from,"to":to,"color":[col.r,col.g,col.b,col.a],"width":width})
		super._ring_arc(center,radius,from,to,col,width)
	func _ring_line(a:Vector2,b:Vector2,col:Color,width:float)->void:
		geometry.append({"type":"line","a":[a.x,a.y],"b":[b.x,b.y],"color":[col.r,col.g,col.b,col.a],"width":width})
		super._ring_line(a,b,col,width)
	func _ring_number(center:Vector2,label:String,px:int,col:Color,edge:Color)->void:
		geometry.append({"type":"number","center":[center.x,center.y],"text":label,"px":px,"color":[col.r,col.g,col.b,col.a],"edge":[edge.r,edge.g,edge.b,edge.a]})
		super._ring_number(center,label,px,col,edge)

class HostFight extends Node:
	var phase := "fight"
	var tug
	var tug_mode := false
	var spin
	var speed_until_ms := 0
	var wind_percent := 100
	var cast_depth_m := 0.0
	var bob := Vector3.ZERO
	var hand := false
	var strain_limit := 100.0
	func native_fight() -> bool: return phase in ["fight","land"] and tug is RustTug
	func strain_view() -> Vector2: return Vector2(38.0,strain_limit)
	func in_hand() -> bool: return hand
	func line_tension() -> float: return 22.0
	func line_limit() -> float: return strain_limit

class HostLake extends Node:
	var f := HostFight.new()
	var screen := "play"
	var chrome
	var expire := 0.0
	var active := false
	var progress := 0.0
	var generation := 0
	func needs_lesson() -> bool: return false
	func conditions_text() -> String: return "fixture"
	func place_title() -> String: return "fixture"
	func line_cut_active() -> bool: return active
	func line_cut_progress() -> float: return progress
	func line_cut_generation() -> int: return generation

var checks := 0
var failures := 0
var hud: TraceHud
var gauge: CanvasLayer
var lake: HostLake
var panel: Control
var native: RustTug

func _initialize() -> void: _run.call_deferred()
func check(ok:bool,label:String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("LINE_CUT_PRESENTATION_FAIL: ",label)
func _frames(n:int) -> void:
	for i in n: await process_frame

func tick(r, dt:=0.0, remain:=50.0, slip:=0.0, active:=false, progress:=0.0, gen:=0, live:=true, play:=true, valid:=true, capacity:=100.0)->void:
	r.advance(dt,play,live,valid,capacity,remain,slip,active,progress,gen)

func state_checks()->void:
	var r:=Hud.LineRing.new()
	tick(r,0,50,.05)
	check(r.mode=="none","at outgoing threshold hidden")
	tick(r,0,50,.051)
	check(r.mode=="number" and r.metres==50 and r.share==.5,"actual outgoing above threshold")
	tick(r,1.49,50,0)
	check(r.mode=="number" and r.opacity==1.0,"numeric hold at 1.49 s")
	tick(r,.16,50,0)
	check(r.mode=="number" and r.opacity>.0 and r.opacity<1.0,"smooth fade after 1.5 s")
	tick(r,.16,50,0)
	check(r.mode=="none","hidden after hold and fade")
	r.reset()
	tick(r,0,30)
	check(r.mode=="none","30 percent without payout hidden")
	tick(r,0,29.99)
	check(r.mode=="number" and r.metres==30 and r.share<.30,"remaining below 30 percent auto-shows; ceil")
	tick(r,0,15)
	check(r.brightness==1.0,"15 percent no pulse")
	tick(r,.45,14)
	var bright:float=r.brightness
	tick(r,.90,14)
	check(r.mode=="number" and r.brightness<bright and r.brightness>=.8,"slow brightness-only pulse below 15 percent")
	tick(r,0,.001)
	check(r.metres==1 and r.share>0.0,"positive residual never misleading zero")
	tick(r,0,0)
	check(r.metres==0 and r.share==0.0,"actual zero allowed")
	tick(r,0,50,1,false,0,0,true,true,false)
	check(r.mode=="none","unbound spool hidden despite outgoing")
	for invalid in [NAN,INF,-1.0,101.0]:
		tick(r,0,invalid,1)
		check(r.mode=="none","invalid remaining hidden")
	tick(r,0,50,1,false,0,0,true,true,true,0)
	check(r.mode=="none","zero capacity hidden")
	tick(r,0,50,1,true,0)
	check(r.mode=="cut" and r.share==0.0,"physical Q starts at zero; hides number")
	tick(r,0,50,1,true,.5)
	check(r.mode=="cut" and r.share==.5,"Q fill reads only actual normalized progress")
	tick(r,.075,50,1,false,0)
	check(r.mode=="cut" and r.share==.5,"release begins visual drain from previous value")
	tick(r,.075,50,1,false,0)
	check(r.mode=="cut" and is_equal_approx(r.share,.25),"visual drain halfway")
	tick(r,0,50,1,false,0)
	check(r.mode=="number" and r.share==.5,"drain finished in 0.15s; payout restores number")
	tick(r,0,50,0,true,.7)
	tick(r,.15,50,0,false,0,0,false)
	tick(r,0,50,0,false,0,0,false)
	check(r.mode=="none","no stale number after release outside fight")
	tick(r,0,50,0,true,.999,0)
	tick(r,.05,50,0,false,0,1,false)
	check(r.mode=="closed" and r.share==1.0,"only committed generation closes to 100 even at idle")
	tick(r,.19,0,0,false,0,1,false)
	tick(r,0,0,0,false,0,1,false)
	check(r.mode=="none","brief completed icon disappears; no repeated commit")
	tick(r,0,50,0,true,.5,1)
	tick(r,0,50,0,false,0,1,false,false)
	check(r.mode=="none","menu clears visuals without changing timer")
	tick(r,0,50,0,false,0,1)
	check(r.mode=="none","resume no stale ring")

func draw_case(label:String, mode:String, bars:int, share:float=-1.0, metres:int=-1, trace:=false)->void:
	var before:=hud.serial
	hud._update_line_ring(0)
	hud.queue_redraw()
	for i in 6:
		await process_frame
		if hud.serial>before: break
	check(hud.serial>before,label+" actual redraw")
	check(hud.bars==bars,label+" old single-bar policy")
	check(hud.labels.all(func(v): return not v.begins_with("풀린 줄")),label+" no old payout label")
	var got:Dictionary=hud.drawn.get("line_ring",{})
	check(str(got.get("mode","none"))==mode,label+" actual ring mode")
	if mode=="none":
		check(hud.geometry.is_empty(),label+" no ring draw primitives")
		return
	var expected:=Vector2(hud.size.x*.5+363.0,hud.size.y-52.0)
	check(Vector2(got.center).is_equal_approx(expected),label+" stable anchor")
	check(hud.geometry.size()>=2 and hud.geometry[0].type=="arc",label+" real arc commands")
	check(2.0*(float(hud.geometry[0].radius)+float(hud.geometry[0].width)*.5)<=34.0,label+" compact 32-ish logical px")
	check(expected.x-17.0>hud.size.x*.5+330.0 and expected.x-17.0>hud.size.x*.5+300.0,label+" clears max tension needle and legacy gauge panel")
	if share>=0.0: check(is_equal_approx(float(got.share),share),label+" actual ring fraction")
	var nums:=hud.geometry.filter(func(g):return g.type=="number")
	if mode=="number":
		check(nums.size()==1 and nums[0].text==str(metres),label+" integer centre only")
	else:
		var blades:=hud.geometry.filter(func(g):return g.type=="line")
		var handles:=hud.geometry.filter(func(g):return g.type=="arc" and is_equal_approx(float(g.radius),2.4))
		check(nums.is_empty() and blades.size()==4,label+" procedural scissors; no numeric")
		check(handles.size()==4,label+" two handle outlines and two ink contours")
		if blades.size()==4 and handles.size()==4:
			check(is_equal_approx(float(blades[0].width),4.03) and is_equal_approx(float(blades[1].width),4.03) and is_equal_approx(float(blades[2].width),1.69) and is_equal_approx(float(blades[3].width),1.69),label+" 1.3x blade strokes; both outlines before ink")
			check(is_equal_approx(float(handles[0].width),3.9) and is_equal_approx(float(handles[1].width),3.9) and is_equal_approx(float(handles[2].width),1.69) and is_equal_approx(float(handles[3].width),1.69),label+" 1.3x handle strokes")
			check(absf(float(handles[2].center[1])-float(handles[3].center[1]))>2.0*2.4+1.69,label+" handle ink contours separate")
			var tips:=absf(float(blades[2].b[1])-float(blades[3].b[1]))
			if mode=="closed":
				check(tips>1.69 and tips<4.0 and absf(float(blades[2].a[1])-float(blades[3].a[1]))>1.69,label+" closed twin blades remain individually legible")
			else:
				check(tips>10.0,label+" open blades stay spread apart")
	if trace:
		print("LINE_RING_GEOMETRY ",JSON.stringify({"label":label,"width":hud.size.x,"height":hud.size.y,"mode":mode,"ring":hud.geometry,"bar":hud.bar_lines,"texts":hud.text_geometry}))

func fake_spool()->RustTug:
	# On the integrated tree these properties already exist in the real bridge.
	# In the HUD-only candidate this script's run creates a test-only subclass.
	var r:=RustTug.new()
	if r.get("capacity_m")!=null: return r
	var script:=GDScript.new()
	script.source_code='extends "res://scripts/fishing/RustTug.gd"\nvar capacity_m:float=0.0\nvar remaining_m:float=0.0\nvar spool_bound:bool=false\n'
	var result:=script.reload()
	check(result==OK,"isolated HUD-only native field fixture")
	return script.new()

func _run() -> void:
	state_checks()
	lake=HostLake.new()
	root.add_child(lake)
	lake.add_child(lake.f)
	panel=Control.new()
	root.add_child(panel)
	panel.size=Vector2(1280,720)
	hud=TraceHud.new()
	hud.game=lake
	panel.add_child(hud)
	hud.set_process(false) # deterministic presentation-only tick; actual CanvasItem _draw runs.
	gauge=TugGauge.new()
	gauge.angling=lake.f
	root.add_child(gauge)
	await _frames(3)
	native=fake_spool()
	lake.f.tug=native
	native.set("capacity_m",100.0)
	native.set("remaining_m",100.0)
	native.set("spool_bound",false) # Normal native payout is not capacity-constrained.
	native.slip=0.0
	await draw_case("normal native no payout","none",1)
	native.slip=.06
	await draw_case("remaining100","number",1,1.0,100,true)
	native.set("remaining_m",50.0)
	native.drag_notice=1.2
	await draw_case("remaining50","number",1,.5,50,true)
	check(hud.labels.size()==1 and hud.labels[0].begins_with("드래그"),"drag-adjust text remains in its own slot")
	native.drag_notice=0.0
	native.set("remaining_m",10.0)
	native.slip=0.0
	await draw_case("remaining10","number",1,.1,10,true)
	# Real bridge semantics: a false spool_bound does not hide valid ordinary
	# payout/low reserve. True means constrained at maximum paid line.
	check(native.get("spool_bound")==false,"normal outgoing and low-reserve controls used false spool_bound")
	native.set("capacity_m",0.0)
	await draw_case("uninitialized native capacity hidden","none",1)
	native.set("capacity_m",100.0)
	native.set("remaining_m",0.0)
	native.set("spool_bound",true)
	await draw_case("actual full spool bound","number",1,0.0,0)
	native.set("remaining_m",10.0)
	native.set("spool_bound",false)
	lake.active=true;lake.progress=0.0
	await draw_case("Q initial","cut",1,0.0)
	lake.progress=.5
	await draw_case("scissors50","cut",1,.5,-1,true)
	panel.size=Vector2(1920,1080)
	await _frames(2)
	await draw_case("scissors50 larger logical viewport","cut",1,.5)
	panel.size=Vector2(1280,720)
	await _frames(2)
	lake.f.phase="land"
	await draw_case("native land Q","cut",1,.5)
	lake.f.phase="fight"
	lake.f.tug=null
	await draw_case("classic fight Q","cut",1,.5)
	lake.f.spin=RefCounted.new()
	await draw_case("lure fight Q","cut",1,.5)
	lake.f.phase="land"
	await draw_case("lure land Q","cut",1,.5)
	lake.f.phase="wait";lake.active=false; hud._line_ring.reset()
	await draw_case("lure wait","none",1)
	lake.f.phase="bite"
	await draw_case("lure bite","none",1)
	lake.f.spin=null
	await draw_case("float bite","none",0)
	lake.f.phase="fight"
	lake.active=true;lake.progress=.5
	var legacy:=TugFight.new()
	legacy.line_limit=1.6;legacy.line=12.0; legacy.tension=.75
	lake.f.tug=legacy
	lake.f.tug_mode=true
	await _frames(3)
	check(gauge.panel.visible,"actual experimental gauge draws")
	await draw_case("experimental Q overlay","cut",0,.5)
	check(gauge.marks.keys()==["line"],"legacy gauge unchanged")
	lake.active=false;hud._line_ring.reset()
	await draw_case("experimental no genuine capacity","none",0)
	lake.f.phase="land";lake.active=true;lake.progress=.7
	await _frames(3)
	check(not gauge.panel.visible,"experimental land gauge hidden")
	await draw_case("experimental land Q","cut",1,.7)
	lake.screen="pause"
	await draw_case("pause screen","none",1)
	lake.screen="settings"
	await draw_case("menu screen","none",1)
	lake.screen="play"
	paused=true
	await draw_case("actual tree paused","none",1)
	paused=false
	lake.f.hand=true;lake.active=false;hud._line_ring.reset()
	await draw_case("in hand","none",0)
	lake.f.hand=false
	# Actual completion generation reaches idle, no second gameplay timer.
	lake.active=true;lake.progress=.99
	await draw_case("before commit","cut",1,.99)
	lake.active=false;lake.progress=0;lake.generation+=1;lake.f.phase="idle"
	await draw_case("scissors100","closed",0,1.0,-1,true)
	hud._update_line_ring(.25)
	await draw_case("completed cleared","none",0)
	hud.hide()
	check(hud._line_ring.mode=="none","hidden HUD resets presentation state")
	clip_checks()
	gauge.free()
	panel.free()
	lake.free()
	print("LINE_CUT_PRESENTATION_TRIAL: %d checks, %d failures" %[checks,failures])
	quit(0 if failures==0 else 1)

func hash_bytes(bytes:PackedByteArray)->String:
	var h:=HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(bytes)
	return h.finish().hex_encode()

func peak(clip:AudioStreamWAV) -> int:
	var maximum := 0
	for i in range(0,clip.data.size(),2): maximum=maxi(maximum,absi(clip.data.decode_s16(i)))
	return maximum

func clip_checks() -> void:
	check(TackleSounds.CUT==&"cut","dedicated cut kind")
	var snip := TackleSounds.clip(TackleSounds.CUT)
	var snap := TackleSounds.clip(TackleSounds.SNAP)
	var button := TackleSounds.clip(TackleSounds.SWITCH)
	check(snip!=null,"cut clip exists")
	if snip==null: return
	check(snip.resource_name=="cut" and snip.format==AudioStreamWAV.FORMAT_16_BITS and snip.mix_rate==TackleSounds.RATE and not snip.stereo and snip.loop_mode==AudioStreamWAV.LOOP_DISABLED,"mono 16-bit one-shot")
	var seconds := snip.data.size()/2.0/snip.mix_rate
	var top := peak(snip)
	check(absf(seconds-0.10)<0.001 and snip.data.size()<snap.data.size(),"brief snip rather than snap tail")
	check(absf(top-0.28*32767.0)<2.0 and top<peak(button) and top<peak(snap),"quiet, non-clipped peak")
	check(snip.data.decode_s16(0)==0 and snip.data.decode_s16(snip.data.size()-2)==0,"silent first and last samples")
	var sum := 0.0
	var tail := 0
	var early := 0
	var close := 0
	for i in range(0,snip.data.size(),2):
		var v := snip.data.decode_s16(i)
		sum+=float(v)*float(v)
		var at := i/2.0/snip.mix_rate
		if at<0.038: early=maxi(early,absi(v))
		if at>=0.038 and at<0.065: close=maxi(close,absi(v))
		if at>0.095: tail=maxi(tail,absi(v))
	var rms := sqrt(sum/(snip.data.size()/2.0))
	check(is_finite(rms) and rms>100.0 and rms<top,"finite non-silent PCM energy")
	check(early>500 and close>1500 and tail<100,"blade rasp plus short closing transient; quiet tail")
	check(snip.data==TackleSounds.clip(TackleSounds.CUT).data,"same deterministic PCM every run")
	check(snip.data!=snap.data and snip.data!=button.data and TackleSounds.clip(&"not-a-cut")==null,"distinct from snap/button, unknown clip unchanged")
	print("LINE_CUT_WAV frames=",snip.data.size()/2," seconds=",seconds," peak=",top," rms=",rms," rasp_peak=",early," close_peak=",close," tail_peak=",tail," sha256=",hash_bytes(snip.data))
