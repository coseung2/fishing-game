extends RefCounted
## The first fishing lesson: until a player lands a first fish, one key and a
## few words say the next thing to do. They follow the line's phase and the
## bail, so the lesson never needs a save of its own: a missed bite or a broken
## line simply brings back what comes next.
## A cue is a line of KeyGuide, [keys, words], or [] where there is nothing to
## press. A touch player sees the reel's picture for V and "화면" for the mouse.


## lure: a lure is wound back rather than watched. rises: this fish lifts the
## float instead of taking it down, and is struck once it has risen. strike:
## the words for a strike by this pointer (Lake.strike_words). weight: a bottom
## rig, read at the rod's tip. slack: its line has fallen loose and is wound up.
static func cue(phase: String, bail_open: bool, touch := false, lure := false, rises := false, strike := "챔질", manual_retrieve := false, weight := false, slack := false) -> Array:
	var press := ["화면" if touch else "icon:mouse_left"]
	var bail := ["icon:reel" if touch else "V"]
	var watch := "초릿대가 휘면 챔질" if weight else "찌가 쑥 들어가면 챔질"
	match phase:
		"idle":
			return [press, "누르고 있다 떼서 던지기"] if bail_open else [bail, "릴 풀기"]
		"charge":
			return [press, "떼면 던지기"]
		"flight":
			# V cannot change an accepted flight. LMB queues a close at splash.
			if bail_open: return [press, "눌렀다 떼면 착수 때 잠김"]
			return [press, "착수 뒤 다시 눌러 감기"] if lure else [press, watch]
		"wait", "bite":
			# The first left contact only closes. Cue the release/new contact,
			# then use the normal bite timing or winding advice once closed.
			if bail_open:
				if phase == "bite": return [press, "잠그고 뗐다 챔질"]
				return [press, "잠그고 뗐다 다시 감기"] if lure else [press, "눌러 잠그고 떼기"]
			if phase == "bite" and slack: return [press, "누르고 늘어진 줄 감기"]
			if phase == "bite": return [press, "다 올라오면 챔질" if rises and not lure else strike]
			return [press, "감다가 잠깐 멈추기"] if lure else [press, watch]
		"fight":
			return [press, "잠그고 뗐다 다시 감기"] if bail_open else [press, "누르면 감기, 붉어지면 놓기"]
		"retrieve":
			# A robbed/early strike can stop here until a fresh crank or Q.
			# Q's explicit automatic return needs no crank cue.
			if not manual_retrieve: return []
			if bail_open: return [press, "잠그고 뗐다 다시 감기"]
			return [press, "누르고 감기" if touch else "누르고 감기 · Q 회수"]
	return []
