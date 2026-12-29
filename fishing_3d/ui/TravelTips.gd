extends RefCounted
## A line to read on the way to another place: about a fish that lives there,
## about the place, about the tackle, or only a joke. What is said of a fish is
## worked out from the same tables as its page in the book, so it stays true
## when they change. Each is [heading, words].

const MapCatalog := preload("res://maps/MapCatalog.gd")
const Baits := preload("res://scripts/fishing/Baits.gd")
const GameClock := preload("res://scripts/fishing/GameClock.gd")
const Weathers := preload("res://scripts/fishing/Weathers.gd")
const Teeth := preload("res://scripts/fishing/Teeth.gd")
const BookHints := preload("res://scripts/records/BookHints.gd")

## The kinds take turns in this order.
const TURNS := ["fish", "place", "fish", "joke", "fish", "tackle", "fish", "joke"]

const PLACES := {
	"sanbit_reservoir": ["여기서 놓아준 토종 물고기는 물에 남아 자라요. 며칠 뒤 더 커져서 다시 물기도 해요.",
		"밤에는 바닥 채비를 같은 자리에 거듭 던져 보세요. 물고기가 모여들어요."],
	"mist_valley": ["해 질 녘과 새벽에는 물고기가 날벌레를 먹으러 솟아요. 솟은 자리에 얕은 찌를 바로 얹어 보세요.",
		"깊은 소의 물 가운데쯤에는 꺽지가 있어요."],
	"solgae_bend": ["바위 뒤와 둑 밑에는 임자가 하나씩 있어요. 한 번 걸리면 그 자리는 비니 다음 굽이로 걸어가요.",
		"쏘가리는 낮에는 둑 밑에 숨고, 밤에는 여울로 나와요."],
	"estuary_breakwater": ["방파제 앞 깊어지는 골을 물 가운데 깊이로 노리면 농어가 잘 물어요.",
		"위판장 칠판에는 오늘 귀한 물고기가 적혀 있어요. 나가기 전에 한번 들러 보세요."],
	"cypress_bayou": ["해가 지면 낚싯대 세 대를 얕은 턱, 나무 곁, 깊은 물길에 하나씩 펴 보세요. 자리마다 다른 메기가 물어요.",
		"낮에는 나무 곁 깊은 찌에 크래피가 물어요."],
	"fuji_lake": ["빙어 떼는 한곳에 머물지 않아요. 잔물결이 이는 곳을 찾고, 떼가 떠나면 따라가요.",
		"떼 위에 빙어 채비를 내리면 한 번에 세 마리까지 올라와요."],
	"amazon_blackwater": ["큰 물고기는 걸리면 물에 잠긴 나무로 파고들어요. 줄을 늦추지 마세요.",
		"깊은 물길은 바닥 채비로, 물가 가장자리는 얕은 찌나 루어로 노려요."],
	"casimbu_riffle": ["물이 맑아 물고기가 보여요. 물고기도 여러분을 봐요. 천천히 걸으세요.",
		"새벽과 해 질 녘에는 여울 아래 깊은 소에 파야라가 나와요."],
	"tidal_flat": ["망둥어는 물을 따라다녀요. 들물에는 발 앞, 만조에는 멀리 던져 보세요.",
		"물이 빠지면 갯벌로 걸어 들어가 갯지렁이를 캘 수 있어요."],
	"open_sea": ["새들이 내리꽂는 곳에 물고기 떼가 있어요. 떼가 가는 앞쪽으로 루어를 던져요.",
		"새가 보이지 않으면 바닥을 노려 보세요. 옥돔이 잘 물어요."],
	"jeju_rocks": ["밑밥은 물살에 흘러가요. 30초쯤 뒤 밑밥이 닿아 있을 자리에 깊은 찌를 이어 던져요.",
		"벵에돔이 떠오르면 얕은 찌로 바꿔 보세요."],
}

const TACKLE := [
	"마우스 휠로 드래그를 조이거나 풀어요. 큰 물고기가 내달릴 때는 조금 풀어 주세요.",
	"릴의 줄이 다 풀려 나가면 물고기를 잃어요. 남은 줄을 눈여겨보세요.",
	"감당하기 힘든 물고기가 걸렸다면 Q를 누르고 있어 보세요. 줄을 잘라 보낼 수 있어요.",
	"어망에 오래 둔 물고기는 신선도가 떨어져 값이 내려가요.",
	"줄이 느슨해지면 바늘이 빠질 수 있어요. 달려오는 물고기는 빨리 감아 따라잡아요.",
	"큰 물고기는 Space를 눌러 뜰채로 떠요.",
	"지렁이는 무엇이든 무난하게 물어요. 새우는 더 큰 물고기를 노릴 때 써요.",
]

const JOKES := [
	"놓친 물고기는 집에 돌아가는 길에 10cm씩 자랍니다.",
	"“딱 한 번만 더 던지고 가자.” 낚시꾼이 가장 자주 하는 거짓말이에요.",
	"옆자리가 더 잘 물어 보이죠? 옆 사람도 그렇게 생각하고 있어요.",
	"못 잡은 날은 날씨 탓, 잘 잡은 날은 실력이에요.",
	"물고기의 기억력은 3초라고들 해요. 물고기들은 그 말을 아직도 기억하고 있어요.",
	"거북이 걸려 올라왔다면 놀라지 마세요. 거북이 더 놀랐어요.",
	"복섬은 화가 나면 부풀어요. 줄이 터진 낚시꾼도 그래요.",
	"미역을 낚으셨나요? 축하해요. 국거리가 생겼어요.",
	"물고기가 안 문다고 물을 노려보지 마세요. 물고기도 눈치가 있어요.",
	"낚시는 기다림의 미학이에요. 지금도 잘 기다리고 계시네요.",
	"장비를 새로 샀으니 이제 핑계가 하나 줄었어요.",
]

static var _turn := -1
static var _at := {}


## The next line for this place.
static func next(place: String, catalog: Array) -> Array:
	if _turn < 0: _turn = Time.get_ticks_usec() % TURNS.size()
	var kind: String = TURNS[_turn % TURNS.size()]
	_turn += 1
	return of(kind, place, catalog)


static func of(kind: String, place: String, catalog: Array) -> Array:
	match kind:
		"fish":
			var row := _fish(place, catalog)
			if not row.is_empty(): return about(row, place)
		"joke": return ["믿거나 말거나", _pick("joke", JOKES)]
		"tackle": return ["낚시 요령", _pick("tackle", TACKLE)]
	return [str(MapCatalog.find(place).get("title", "")), _pick(place, PLACES.get(place, TACKLE))]


## What to try for this fish: when and how deep, on what, and what it does once
## it is hooked.
static func about(row: Dictionary, place: String) -> Array:
	var id := str(row.species_id)
	var here := Baits.at_place(place)
	var baits := Baits.liked(row).filter(func(bait: String) -> bool: return bait in ["lure", Baits.LIVE] or bait in here)
	baits.sort_custom(func(a: String, b: String) -> bool: return _telling(id, a) > _telling(id, b))
	var said := baits.slice(0, 2).map(func(bait: String) -> String: return str(Baits.WORDS[bait]))
	if said.is_empty(): said = [str(Baits.WORDS.worm)]
	var last := str(said[-1])
	var words := "%s%s%s 잘 물어요." % [_with(said[0]) + " " if said.size() > 1 else "", last, _tail(last, "을", "를")]
	var times := BookHints.best_times(id)
	var layer := str({"물 위쪽": "수면 가까이에서", "물 가운데": "물 가운데에서", "바닥": "바닥에서"}.get(BookHints.rig_for(id).get("layer", ""), ""))
	if not times.is_empty() and times.size() < 3:
		words = "%s에는 " % (_with(times[0]) + " " + times[1] if times.size() > 1 else times[0]) + (layer + " " if not layer.is_empty() else "") + words
	elif not layer.is_empty(): words = layer + " " + words
	return [str(row.name).trim_prefix("중위도 "), words + " " + _hooked(row, place)]


## Worms and shrimps are taken by nearly all: what is its own is told first.
static func _telling(id: String, bait: String) -> float:
	return Baits.share(id, bait) + {"lure": .6, "paste": .5, "corn": .5, "maggot": .4, "minnow": .5}.get(bait, 0.0)


static func _hooked(row: Dictionary, place: String) -> String:
	if Teeth.enabled_place(place) and Teeth.toothed(str(row.species_id)): return "이빨이 날카로워 약한 목줄은 끊어 놓아요."
	if row.get("leaps", false): return "걸리면 물 위로 뛰어올라요."
	var skies := BookHints.best_weathers(str(row.species_id))
	if skies.size() == 1: return "%s 날에 더 잘 나와요." % {"맑음": "맑은", "흐림": "흐린", "비": "비 오는", "안개": "안개 낀"}[skies[0]]
	if float(row.get("nominal_cm", 0.0)) < 16.0: return "입이 작으니 작은 바늘이 좋아요."
	match str(row.get("pattern", "")):
		"dash": return "걸리면 순식간에 내달려요."
		"dive": return "걸리면 바닥으로 파고들어요."
		"pattern_shift": return "걸리면 어디로 튈지 몰라요."
	return "걸리면 묵직하게 버텨요."


static func _fish(place: String, catalog: Array) -> Dictionary:
	var odds: Array = MapCatalog.find(place).get("species", [])
	var living: Array = range(mini(odds.size(), catalog.size())).filter(func(i: int) -> bool: return float(odds[i]) > 0.0)
	return catalog[_pick("fish/" + place, living)] if not living.is_empty() else {}


## Goes through a list in a mixed order, and through all of it before any again.
static func _pick(key: String, from: Array) -> Variant:
	var n := from.size()
	if not _at.has(key): _at[key] = Time.get_ticks_usec() % n
	var step := maxi(1, int(n * .38))
	while _gcd(step, n) != 1: step += 1
	_at[key] = (int(_at[key]) + step) % n
	return from[_at[key]]


static func _gcd(a: int, b: int) -> int:
	return a if b == 0 else _gcd(b, a % b)


static func _closed(word: String) -> bool:
	var code := word.unicode_at(word.length() - 1)
	return code >= 0xAC00 and code <= 0xD7A3 and (code - 0xAC00) % 28 != 0


static func _tail(word: String, closed: String, open: String) -> String:
	return closed if _closed(word) else open


static func _with(word: String) -> String:
	return word + _tail(word, "과", "와")
