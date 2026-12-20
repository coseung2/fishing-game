extends RefCounted
## What a player does in a tug fight, read only from what the gauge shows
## (the load, the weakest link, the drag, its heat, the line going out, the
## rod). The same policies as tug_model.py's Policy:
##   A  sensible: loose enough drag, reel while the load is moderate, pump
##      when the reel stalls, let go when the load nears the limit, keep the
##      rod up while the fish takes line, walk to pull from the other side.
##   B  over-reeling: drag screwed down, both buttons held all the time.
##   C1 neglect with the drag backed right off: no button, no walking.
##   C2 neglect: nothing at all.
## Used by tests/TugFightTrial.gd and tools/fight/fight_video.gd.

const TugFight := preload("res://scripts/fishing/TugFight.gd")

var kind := "A"
var pump_up := true
var wheel_wait := 0.0


func _init(policy: String = "A") -> void:
	kind = policy


## {reel, lift, wheel, side} for one step of fight f.
func act(f: TugFight, dt: float) -> Dictionary:
	var limit := f.limit()
	if kind == "A":
		var delta := 0
		wheel_wait -= dt
		var want := clampi(roundi((0.55 * limit - TugFight.DRAG_MIN) / TugFight.DRAG_PER_STEP), 0, TugFight.DRAG_STEPS)
		if f.heat > 0.7:
			want -= 1
		if wheel_wait <= 0.0 and want != f.drag_step:
			delta = 1 if want > f.drag_step else -1
			wheel_wait = 0.15
		var t := f.tension
		var side := -clampf(f.fx / 3.0, -1.0, 1.0) * 4.2
		if t > 0.8 * limit:
			return _out(false, false, delta, side)
		if f.slip > 0.05:
			return _out(false, true, delta, side)
		if t < 0.12 * limit:
			return _out(true, true, delta, side)
		if t < 0.75 * f.drag() and pump_up:
			return _out(true, false, delta, side)
		if pump_up and f.rod >= 0.95:
			pump_up = false
		elif not pump_up and f.rod <= 0.6:
			pump_up = true
		return _out(not pump_up, pump_up, delta, side)
	if kind == "B":
		return _out(true, true, 1 if f.drag_step < TugFight.DRAG_STEPS else 0, 0.0)
	if kind == "C1":
		return _out(false, false, -1 if f.drag_step > 0 else 0, 0.0)
	return _out(false, false, 0, 0.0)


static func _out(reel: bool, lift: bool, wheel: int, side: float) -> Dictionary:
	return {"reel": reel, "lift": lift, "wheel": wheel, "side": side}
