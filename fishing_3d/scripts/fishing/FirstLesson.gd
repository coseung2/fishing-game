extends RefCounted
## The first fishing lesson: until a player lands a first fish, one line at
## the top of the play screen says the next thing to do. The line follows
## the line's phase and the bail, so it never needs a save of its own: a
## missed bite or a broken line simply brings back the step that comes next.
## Mouse players read "왼쪽 버튼", touch players read "화면".

const STEPS := 5
const PREFIX := "처음 낚시 %d/%d  ·  "

## The step a lesson line belongs to, 1 to STEPS, or 0 for no line.
static func step(phase: String, bail_open: bool) -> int:
	match phase:
		"idle":
			return 2 if bail_open else 1
		"charge":
			return 2
		"flight":
			return 3
		"wait":
			return 3 if bail_open else 4
		"bite":
			return 4
		"fight":
			return 5
	return 0


## The lesson line for this moment, or "" when there is none.
static func line(phase: String, bail_open: bool, touch: bool) -> String:
	var at := step(phase, bail_open)
	var press := "화면을" if touch else "왼쪽 버튼을"
	var bail := "화면의 베일 버튼으로" if touch else "V 키나 베일 버튼으로"
	var said := ""
	match at:
		1:
			said = "%s 베일을 열어요" % bail
		2:
			said = "물 쪽을 보고 %s 길게 눌렀다 떼면 던져요" % press
		3:
			said = "찌가 물에 닿으면 %s 베일을 닫아요" % bail
		4:
			if phase == "bite":
				said = "찌가 들어갔어요. 바로 %s 눌러 챔질해요" % press
			else:
				said = "찌가 쑥 들어갈 때까지 기다려요"
		5:
			said = "%s 누르고 있으면 감아요. 왼쪽 장력계가 파단 위험에 닿으면 손을 떼요" % press
		_:
			return ""
	return PREFIX % [at, STEPS] + said
