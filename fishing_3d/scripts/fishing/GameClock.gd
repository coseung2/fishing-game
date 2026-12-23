extends RefCounted
## The game's own time of day. It starts at an outing hour and runs slowly
## while the angler plays: one real minute is RATE x 60 game minutes. Only the
## play screen moves it, so menus, the tank and the shop stop the clock.
##
## The day has four periods, the "time" a bite condition speaks of:
##   dawn 05:00-07:00, day 07:00-17:30, dusk 17:30-19:30, night 19:30-05:00.
## Nothing here is saved; every outing starts at its own hour.

const MINUTES_PER_DAY := 1440.0
## Game minutes per real second (one real minute = 12 game minutes).
const RATE := 0.2
## The default outing hour, in game minutes after midnight: 09:00, in the day,
## so an outing that picks no hour starts with every species at its usual odds.
const START := 540.0
const DAWN := "dawn"
const DAY := "day"
const DUSK := "dusk"
const NIGHT := "night"
const PERIODS := [DAWN, DAY, DUSK, NIGHT]
## Where each period begins, in game minutes after midnight, in day order.
const STARTS := [[0.0, NIGHT], [300.0, DAWN], [420.0, DAY], [1050.0, DUSK], [1170.0, NIGHT]]
const WORDS := {DAWN: "새벽", DAY: "낮", DUSK: "저녁", NIGHT: "밤"}
## The hour an outing starts at when the angler picks a period on the place
## picker: early in each period, so the period lasts a while before it turns.
const OUTING_STARTS := {DAWN: 320.0, DAY: START, DUSK: 1070.0, NIGHT: 1260.0}

## An angler with nothing in the catch log yet sets out before sunrise: half an
## hour of play then runs from first light into the day.
const FIRST_OUTING := DAWN

## Game minutes after midnight, always within one day.
var minute := START


func _init(start: float = START) -> void:
	set_minute(start)


func set_minute(value: float) -> void:
	minute = fposmod(value, MINUTES_PER_DAY) if is_finite(value) else START


## Runs the clock by dt real seconds. Returns the game minutes that passed.
func advance(dt: float) -> float:
	if not is_finite(dt) or dt <= 0.0:
		return 0.0
	var passed := dt * RATE
	set_minute(minute + passed)
	return passed


static func period_at(value: float) -> String:
	var at := fposmod(value, MINUTES_PER_DAY)
	var found := NIGHT
	for start in STARTS:
		if at >= float(start[0]):
			found = str(start[1])
	return found


func period() -> String:
	return period_at(minute)


## The hour as a player reads it: 오전 9:05, 오후 6:30.
static func clock_text(value: float) -> String:
	var whole := int(floorf(fposmod(value, MINUTES_PER_DAY)))
	var hour := whole / 60
	var shown := hour % 12
	if shown == 0:
		shown = 12
	return "%s %d:%02d" % ["오전" if hour < 12 else "오후", shown, whole % 60]


func text() -> String:
	return clock_text(minute)


## The period an outing picker step lands on, in day order, wrapping around.
static func period_after(from: String, step: int) -> String:
	var at := PERIODS.find(from)
	if at < 0:
		at = PERIODS.find(DAY)
	return str(PERIODS[posmod(at + step, PERIODS.size())])


## Sets the clock to the start of an outing in the given period.
func start_outing(period_id: String) -> void:
	set_minute(float(OUTING_STARTS.get(period_id, START)))
