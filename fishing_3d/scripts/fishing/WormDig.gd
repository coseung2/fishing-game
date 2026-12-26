extends RefCounted
## 노을 갯골의 갯지렁이 캐기 규칙. 씬이나 파일 없이 시험한다.
##
## 화면(maps/TidalWorms.gd)은 자리를 찾고 모델을 보여 줄 뿐, 언제 캘 수 있는지·
## 얼마나 파는지·무엇이 드러나는지·당길 때 어떻게 되는지·언제 다시 드는지는
## 모두 여기와 Session이 정한다. 시간은 게임 분(Lake._day_out, GameClock,
## Tides) 그대로 쓴다.

const GameClock := preload("res://scripts/fishing/GameClock.gd")
const Tides := preload("res://scripts/fishing/Tides.gd")

## 이 기능이 있는 곳.
const PLACE := "tidal_flat"
## 캔 지렁이는 기존 지렁이 미끼(worm)로 단다.
const BAIT := "worm"
## 통에 담을 수 있는 수(온전한 것과 토막 합).
const MAX_KEPT := 12
## 흔적에서 손이 닿는 거리(m).
const REACH := 1.2
## 수면(0)보다 이만큼 넘게 높은 땅(유효 높이 2cm 초과)에서만 캘 수 있다.
const DRY_ABOVE := 0.02
## 흙을 뒤집는 데 누르고 있어야 하는 시간(s).
const DIG_S := 0.9
## 다시 메우는 시간(s).
const FILL_S := 0.8
## 드러난 지렁이가 스스로 흙 속으로 숨는 시간 범위(s).
const HIDE_S := Vector2(4.0, 7.0)
## 마우스를 아래로 내리는 속도의 경계(화면 높이/초). 이 사이가 제대로 당기는 힘이다.
const PULL_SLOW := 0.16
const PULL_FAST := 0.62
## 제대로 된 속도로 당기기 시작해 다 빠지는 시간(s).
const PULL_S := 1.15
## 너무 느리게 잡고 있으면 숨는 속도 배수.
const PULL_SLOW_TERROR := 3.0
## 온전한 캔 지렁이를 달면 입질까지의 시간이 이만큼으로 짧아진다(8% 짧음).
const WAIT_SHORTER := 0.92
## 온전한 캔 지렁이를 달면 이 종들의 몫이 이만큼 늘어난다.
const FAVOR_SHARE := 1.3
const FAVOR := ["munjeolmangduk", "pulmangduk", "nalmangduk", "sungeo", "gasungeo"]
## 메운 자리는 이만큼 지난 날에 다시 든다.
const READY_FILLED_DAYS := 1
## 안 메운 구덩이는 이만큼 비어 있다.
const READY_OPEN_DAYS := 3
## 간조 시작보다 이만큼 전부터 캘 수 있다(2시간).
const BEFORE_LOW := 120.0
## 간조는 이만큼 이어지고 들물이 시작된다.
const LOW_SPAN := 60.0
## 돌살(다른 작업의 바위살) 자리와 그 둘레에서 띄울 거리(m).
const WEIR_AT := Vector2(13.0, -10.0)
const WEIR_CLEAR := 10.2
## 지렁이 무리 수와 한 무리의 흔적 수, 반지름(cm → m).
const COLONIES_MIN := 14
const COLONIES_MAX := 20
const WANT_COLONIES := 18
const TRACES := Vector2i(8, 15)
const CLUSTER_RADIUS := Vector2(0.30, 0.50)
## 헛자리(게·짱뚱어 구멍)는 지렁이 무리의 이 배쯤 흩는다.
const DECOY_RATIO := 2.0
const PLACE_SEED := 20261227


static func low_at() -> float:
	return float(Tides.PLACES.get(PLACE, 0.0))


## 지금 캘 수 있는 때인가: 간조 2시간 전부터 들물이 시작될 때까지, 밤은 뺀다.
static func can_dig(minute: float) -> bool:
	return Session._can_dig(minute)


## 그 땅 높이가 수면(0)보다 2cm 넘게 높아 캘 수 있는가.
static func ground_dry(height: float) -> bool:
	return Session._ground_dry(height)


## 그 날(게임 시계의 날)에 이 자리를 다시 캘 수 있는가.
## record is {} for a place never dug, otherwise {dug_day, filled_day(-1 if open)}.
static func site_ready(record: Dictionary, day: int) -> bool:
	return Session._site_ready(record, day)


## 안 메운 구덩이가 아직 보이는가.
static func pit_visible(record: Dictionary, day: int) -> bool:
	if record.is_empty() or int(record.get("filled_day", -1)) >= 0:
		return false
	return day < int(record.get("dug_day", day)) + READY_OPEN_DAYS


## 메운 자리가 아직 보이는가.
static func fill_visible(record: Dictionary, day: int) -> bool:
	if record.is_empty():
		return false
	var filled := int(record.get("filled_day", -1))
	return filled >= 0 and day < filled + READY_FILLED_DAYS


## 이 자리·날에 드러나는 지렁이 수(0~2). 같은 자리·날이면 늘 같다.
static func dig_count(key: String, day: int) -> int:
	return Session._dig_count(key, day)


## 드러난 지렁이 하나가 스스로 숨기까지의 시간(s).
static func hide_seconds(key: String, day: int, index: int) -> float:
	return Session._hide_seconds(key, day, index)


## 캔 지렁이 종류("whole" 온전한 것, "fragment" 토막)에 따른 입질 대기 배수.
static func wait_scale(kind: String) -> float:
	return WAIT_SHORTER if kind == "whole" else 1.0


## 이 어종의 몫에 주는 배수.
static func share_factor(species: String, kind: String) -> float:
	return FAVOR_SHARE if kind == "whole" and species in FAVOR else 1.0


## 채비 표시 줄에 보이는 통의 글자.
static func basket_text(count: int) -> String:
	return "캔 갯지렁이 %d" % count


## 같은 글자면 늘 같은 값(해시 시드에 기대지 않는다).
static func stable_hash(text: String) -> int:
	return Session._stable_hash(text)


## 한 번의 출조/실행 동안의 통과 자리 상태. 저장하지 않는다.
class Session extends RefCounted:
	## Inner classes cannot call the outer script's static functions by name, so
	## the rules Session needs live here too; the outer ones delegate to them.
	static func _can_dig(minute: float) -> bool:
		if not is_finite(minute):
			return false
		if GameClock.period_at(minute) == GameClock.NIGHT:
			return false
		var since := fposmod(minute - float(Tides.PLACES.get(PLACE, 0.0)), Tides.CYCLE)
		return since >= Tides.CYCLE - BEFORE_LOW or since < LOW_SPAN

	static func _ground_dry(height: float) -> bool:
		return not is_nan(height) and height > DRY_ABOVE

	static func _site_ready(record: Dictionary, day: int) -> bool:
		if record.is_empty():
			return true
		var filled := int(record.get("filled_day", -1))
		if filled >= 0:
			return day >= filled + READY_FILLED_DAYS
		return day >= int(record.get("dug_day", day)) + READY_OPEN_DAYS

	static func _stable_hash(text: String) -> int:
		var h := 2166136261
		for b: int in text.to_utf8_buffer():
			h = ((h ^ b) * 16777619) & 0xffffffff
		return h

	static func _dig_count(key: String, day: int) -> int:
		var rng := RandomNumberGenerator.new()
		rng.seed = int(_stable_hash("worm-dig|%s|%d" % [key, day])) & 0x7fffffff
		var roll := rng.randf()
		if roll < 0.28:
			return 0
		if roll < 0.80:
			return 1
		return 2

	static func _hide_seconds(key: String, day: int, index: int) -> float:
		var rng := RandomNumberGenerator.new()
		rng.seed = int(_stable_hash("worm-hide|%s|%d|%d" % [key, day, index])) & 0x7fffffff
		return snappedf(rng.randf_range(HIDE_S.x, HIDE_S.y), 0.1)

	var whole := 0
	var torn := 0
	## 자리 키 -> {dug_day:int, filled_day:int(-1이면 안 메움)}
	var sites := {}
	## 자리 키 -> [{left:float, max:float, progress:float}]
	var reveals := {}
	var current_key := ""
	var current_kind := ""
	## idle, raised, digging, watch(드러난 지렁이), dug(흙만 뒤집힘), filling
	var phase := "idle"
	var hold := false
	## digging/filling는 남은 초, watch는 당긴 정도(0~1).
	var progress := 0.0
	## 마지막 update/interact가 낸 사건.
	var event := ""

	func reset() -> void:
		whole = 0
		torn = 0
		sites = {}
		reveals = {}
		current_key = ""
		current_kind = ""
		phase = "idle"
		hold = false
		progress = 0.0
		event = ""

	## 맵을 떠나거나 끌 때 통만 비운다. 자리 상태는 이 실행 동안 남는다.
	func clear_basket() -> void:
		whole = 0
		torn = 0

	func total() -> int:
		return whole + torn

	func add_whole() -> bool:
		if total() >= MAX_KEPT:
			return false
		whole += 1
		return true

	func add_torn() -> bool:
		if total() >= MAX_KEPT:
			return false
		torn += 1
		return true

	## 이번 던지기에 달 지렁이를 예약한다(빼지는 않는다). 온전한 것을 먼저.
	func reserve() -> String:
		if whole > 0:
			return "whole"
		if torn > 0:
			return "fragment"
		return ""

	## 입질을 받았을 때 한 마리 쓴다.
	func use(kind: String) -> void:
		if kind == "whole" and whole > 0:
			whole -= 1
			if whole == 0 and torn > 0:
				event = "last_whole"
		elif kind == "fragment" and torn > 0:
			torn -= 1

	func record(key: String) -> Dictionary:
		var r: Variant = sites.get(key, {})
		return (r as Dictionary).duplicate() if r is Dictionary else {}

	func worms_left(key: String) -> int:
		var list: Variant = reveals.get(key, [])
		return (list as Array).size() if list is Array else 0

	## 이 자리에서 E를 눌렀다. 무언가 시작했으면 true.
	## ground_height는 이 자리의 지면 높이(수면 0 기준). 2cm 넘게 높지 않으면
	## 물에 잠긴 자리라 아무것도 할 수 없다.
	func interact(key: String, kind: String, day: int, minute: float, ground_height := INF) -> bool:
		event = ""
		if key.is_empty() or not _can_dig(minute) or not _ground_dry(ground_height):
			return false
		if phase in ["digging", "filling"]:
			return false
		if phase in ["raised", "watch", "dug"] and current_key != key:
			return false
		var rec: Dictionary = sites.get(key, {})
		# 안 메운 구덩이는 다시 E를 누르면 메운다.
		if not rec.is_empty() and int(rec.get("filled_day", -1)) < 0 \
				and day < int(rec.get("dug_day", day)) + READY_OPEN_DAYS:
			current_key = key
			current_kind = kind
			return _start_fill(day)
		if not _site_ready(rec, day):
			return false
		phase = "raised"
		current_key = key
		current_kind = kind
		progress = 0.0
		hold = false
		event = "raise"
		return true

	func _start_fill(day: int) -> bool:
		if current_key.is_empty():
			return false
		var rec: Dictionary = sites.get(current_key, {})
		if rec.is_empty() or int(rec.get("filled_day", -1)) >= 0:
			# 아직 파지 않은 자리에서 E를 또 누르면 호미만 내린다.
			phase = "idle"
			current_key = ""
			current_kind = ""
			hold = false
			progress = 0.0
			event = "lower"
			return true
		var dug := int(rec.get("dug_day", day))
		if day < dug or day >= dug + READY_OPEN_DAYS:
			phase = "idle"
			current_key = ""
			hold = false
			event = "lower"
			return true
		phase = "filling"
		progress = 0.0
		hold = false
		reveals.erase(current_key)
		event = "fill_start"
		return true

	## 왼쪽 버튼을 눌렀다. 이 동작으로 받았으면 true.
	func mouse_down() -> bool:
		match phase:
			"raised":
				phase = "digging"
				progress = 0.0
				hold = true
				event = "dig_start"
				return true
			"digging":
				hold = true
				return true
			"watch":
				if worms_left(current_key) > 0:
					hold = true
					event = "pull_start"
					return true
		return false

	func mouse_up() -> void:
		hold = false
		if phase == "digging":
			phase = "raised"
			progress = 0.0

	## 때가 지나거나 자리를 떠났다. 자리와 흙 상태는 그대로 남는다.
	func leave() -> void:
		if phase == "idle":
			return
		if phase in ["raised", "digging", "filling", "watch", "dug"]:
			# 호미를 내리고 자리에서 물러난다. 드러난 지렁이는 제 시간에 숨는다.
			phase = "idle"
			hold = false
			progress = 0.0
			current_key = ""
			current_kind = ""
			event = "left"

	## 매 프레임. speed는 마우스를 아래로 내리는 속도(화면 높이/초).
	func update(dt: float, day: int, _minute: float, speed := 0.0) -> String:
		event = ""
		if dt <= 0.0 or not is_finite(dt):
			return event
		# 드러난 지렁이들의 숨기 시계.
		for k: Variant in reveals.keys():
			var list: Array = reveals[k]
			var active_here := phase == "watch" and str(k) == current_key
			var pulling_here := active_here and hold and worms_left(current_key) > 0
			var i := 0
			while i < list.size():
				var w: Dictionary = list[i]
				var held_good: bool = pulling_here and i == 0 and speed >= PULL_SLOW and speed <= PULL_FAST
				var slow_hold: bool = pulling_here and i == 0 and hold and speed > 0.0 and speed < PULL_SLOW
				if not held_good:
					var rate: float = PULL_SLOW_TERROR if slow_hold else 1.0
					w["left"] = float(w.get("left", 0.0)) - dt * rate
					if float(w["left"]) <= 0.0:
						list.remove_at(i)
						if active_here:
							progress = 0.0
							event = "hide"
						continue
				i += 1
			if list.is_empty():
				reveals.erase(k)
			else:
				reveals[k] = list
		if phase == "watch" and worms_left(current_key) == 0:
			phase = "dug"
			hold = false
			progress = 0.0
			if event.is_empty():
				event = "hide"
		match phase:
			"digging":
				if hold:
					progress += dt
					if event.is_empty():
						event = "digging"
					if progress >= DIG_S:
						_finish_dig(day)
			"filling":
				progress += dt
				if progress >= FILL_S:
					var rec: Dictionary = sites.get(current_key, {})
					rec["filled_day"] = day
					if not rec.has("dug_day"):
						rec["dug_day"] = day
					sites[current_key] = rec
					phase = "idle"
					hold = false
					progress = 0.0
					current_key = ""
					current_kind = ""
					event = "filled"
			"watch":
				if hold and worms_left(current_key) > 0:
					var list: Array = reveals[current_key]
					var w: Dictionary = list[0]
					if speed > PULL_FAST:
						if add_torn():
							event = "snap"
						else:
							event = "full"
						list.remove_at(0)
						progress = 0.0
						if list.is_empty():
							reveals.erase(current_key)
							phase = "dug"
							hold = false
						else:
							reveals[current_key] = list
					elif speed >= PULL_SLOW:
						progress += dt / PULL_S
						if event.is_empty():
							event = "pulling"
						if progress >= 1.0:
							if add_whole():
								event = "catch"
							else:
								event = "full"
							list.remove_at(0)
							progress = 0.0
							if list.is_empty():
								reveals.erase(current_key)
								phase = "dug"
								hold = false
							else:
								reveals[current_key] = list
		return event

	func _finish_dig(day: int) -> void:
		var rec := {"dug_day": day, "filled_day": -1}
		sites[current_key] = rec
		var n := 0
		if current_kind == "worm":
			n = _dig_count(current_key, day)
		var list: Array = []
		for i in n:
			var h: float = _hide_seconds(current_key, day, i)
			list.append({"left": h, "max": h, "progress": 0.0})
		if n > 0:
			reveals[current_key] = list
			phase = "watch"
			# A button still held from turning the soil starts pulling at once.
		else:
			reveals.erase(current_key)
			phase = "dug"
			hold = false
		progress = 0.0
		event = "dug"
