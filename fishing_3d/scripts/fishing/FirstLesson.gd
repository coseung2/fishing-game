extends RefCounted
## The first fishing lesson: until a player lands a first fish, one line at
## the top of the play screen says the next thing to do. The line follows
## the line's phase and the bail, so it never needs a save of its own: a
## missed bite or a broken line simply brings back the step that comes next.
## Mouse players read "왼쪽 버튼", touch players read "화면".

const STEPS := 5
const PREFIX := "처음 낚시 %d/%d  "
## The tug fight experiment (Angling.tug_mode) teaches its own controls in
## steps 4 and 5; everything else stays the same.
static var _tug := false


static func set_tug(on: bool) -> void:
	_tug = on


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
		"bite", "retrieve":
			return 4
		"fight":
			return 5
	return 0


## The lesson line for this moment, or "" when there is none.
## lure: a lure is wound back rather than watched. rises: this fish lifts the
## float instead of taking it down, and is struck once it has risen.
static func line(phase: String, bail_open: bool, touch: bool, lure := false, rises := false) -> String:
	var at := step(phase, bail_open)
	var press := "화면을" if touch else "왼쪽 버튼을"
	var bail := "화면의 릴 버튼으로" if touch else "V 키로"
	var said := ""
	match at:
		1:
			said = "%s 릴을 풀어요" % bail
		2:
			said = "물 쪽을 보고 %s 길게 눌렀다 떼면 던져요" % press
		3:
			said = ("루어가 물에 닿으면 %s 눌러 감아요" % press) if lure else "찌가 물에 닿으면 %s 릴을 잠가요" % bail
		4:
			if phase == "bite" and _tug:
				said = "찌가 들어갔어요. %s 눌러 챔질해요" % press
			elif lure:
				said = "%s 눌러 감아요. 감다가 잠깐 멈추면 더 잘 물어요" % press
			elif phase == "bite" and rises:
				said = "찌가 천천히 올라와요. 다 올라오면 %s 눌러 챔질해요" % press
			elif phase == "bite":
				said = "찌가 들어갔어요. 바로 %s 눌러 챔질해요" % press
			else:
				said = "찌가 쑥 들어가거나 쭉 올라오면 챔질해요. 오래 조용하면 거둬서 미끼를 봐요"
		5:
			if _tug:
				said = "왼쪽 버튼 감기, 오른쪽 버튼 대 들기, 휠 드랙. 장력이 흰 선에 닿기 전에 손을 떼요"
			else:
				said = "%s 누르고 있으면 감아요. 아래 막대가 붉어지면 손을 떼요" % press
		_:
			return ""
	return PREFIX % [at, STEPS] + said
