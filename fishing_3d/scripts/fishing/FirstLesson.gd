extends RefCounted
## The first fishing lesson: until a player lands a first fish, one key and a
## few words say the next thing to do. They follow the line's phase and the
## bail, so the lesson never needs a save of its own: a missed bite or a broken
## line simply brings back what comes next.
## A cue is a line of KeyGuide, [keys, words], or [] where there is nothing to
## press. A touch player sees the reel's picture for V and "화면" for the mouse.


## lure: a lure is wound back rather than watched. rises: this fish lifts the
## float instead of taking it down, and is struck once it has risen. strike:
## the words for a strike by this pointer (Lake.strike_words).
static func cue(phase: String, bail_open: bool, touch := false, lure := false, rises := false, strike := "챔질") -> Array:
	var press := ["화면" if touch else "icon:mouse_left"]
	var bail := ["icon:reel" if touch else "V"]
	match phase:
		"idle":
			return [press, "누르고 있다 떼서 던지기"] if bail_open else [bail, "릴 풀기"]
		"charge":
			return [press, "떼면 던지기"]
		"flight":
			return [press, "물에 닿으면 감기"] if lure else [bail, "물에 닿으면 릴 잠그기"]
		"wait", "bite":
			if lure: return [press, "감다가 잠깐 멈추기"]
			if phase == "bite": return [press, "다 올라오면 챔질" if rises else strike]
			return [bail, "릴 잠그기"] if bail_open else [press, "찌가 쑥 들어가면 챔질"]
		"fight":
			return [press, "누르면 감기, 붉어지면 놓기"]
	return []
