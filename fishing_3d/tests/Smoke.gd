extends SceneTree
## CI: CATCHES 50 TANK \d+
const Land := preload("res://tests/Land.gd")
var caught=0
func _initialize():
	check.call_deferred()
func check():
	var lake=load("res://Lake.tscn").instantiate()
	root.add_child(lake)
	await process_frame
	var f=lake.f
	if lake.audio.playing or lake.shore_audio.playing or lake.wind.playing or lake.splash.playing: quit(3);return
	f.landed.disconnect(lake.landed)
	f.landed.connect(func(i,cm):
		caught+=1
		lake.stock({"id":i,"cm":cm}))
	for run in 50:
		var i=run%f.catalog.size()
		f.toggle_bail()
		f.click(true,lake.p,lake.w)
		f.tick(run/35.0,lake.p)
		f.click(false,lake.p,lake.w)
		if f.phase!="flight": quit(2);return
		for j in 1800:
			f.tick(.016,lake.p)
			if f.phase=="wait" and f.timer < -0.1: Land.bite_soon(f)
			if f.phase=="bite": break
		if f.phase!="bite": print(i, " no bite ", f.phase); f.cancel(); continue
		f.index=i
		f.toggle_bail()
		Land.strike_ready(f)
		f.click(true,lake.p,lake.w)
		if f.phase!="fight": print(i, " no hook ", f.phase); f.cancel(); continue
		for j in 6000:
			if f.phase not in ["fight", "land"]: break
			f.held=f.phase=="fight"
			f.tick(.016,lake.p)
			lake.gear.update_gear(f)
		if f.phase=="land": Land.finish(f, lake.p, lake.w)
		if f.phase!="idle": print(i, " ", f.phase, " ", f.state.get("result"), " ", f.state.get("distance"))
		f.cancel()
	lake.menu("tank")
	await process_frame
	print("CATCHES ",caught," TANK ",lake.tank.get_child_count()-3)
	quit(0 if caught==50 else 1)
