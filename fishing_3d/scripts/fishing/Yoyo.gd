extends RefCounted
## 요요 릴의 규칙과 상태. 씬이나 파일 없이 시험한다.
##
## 낙우송 호수의 낮은 가지에 용수철 릴을 걸어 두면, 시간이 지난 뒤 물고기가
## 문다. 어느 물고기가 무는지는 그 자리의 깊이와 나무 그늘(기존 Spots의
## 자리 분류)과 문 시각의 시간대를 기존 BiteModel에 넣어 정한다. 새 어종 표는
## 없다. 큰 가아는 줄을 끊는다. 물린 뒤 LATE_AFTER 게임 분이 지나면 물고기는
## 빠지고 빈 바늘만 남는다.
##
## 시간은 모두 장부(YoyoLog.clock)가 센 게임 분이다. 낚시하는 동안에만 가고
## 껐다 켜도 이어진다. 게임 안의 시각(GameClock)은 켤 때마다, 때를 고를 때마다
## 앞뒤로 뛰므로 기다린 시간을 재는 데 쓰지 않고, 물릴 때가 하루 중 언제인지
## 정하는 데만 쓴다.

const Baits := preload("res://scripts/fishing/Baits.gd")
const BiteModel := preload("res://scripts/fishing/BiteModel.gd")
const Feeding := preload("res://scripts/fishing/Feeding.gd")
const GameClock := preload("res://scripts/fishing/GameClock.gd")
const MapCatalog := preload("res://maps/MapCatalog.gd")
const Rigs := preload("res://scripts/fishing/Rigs.gd")
const SizeClass := preload("res://scripts/data/SizeClass.gd")
const Spots := preload("res://scripts/fishing/Spots.gd")
const Styles := preload("res://scripts/fishing/Styles.gd")
const Tides := preload("res://scripts/fishing/Tides.gd")

## 이 호수에서만 걸린다.
const PLACE := "cypress_bayou"
## 미끼는 가방에서 산 미끼(작은 물고기) 한 마리를 쓴다.
const BAIT := Baits.LIVE
## 요요 바늘이 앉는 물층. 낙우송의 기존 바닥 규칙과 맞춘다.
const COLUMN := "bottom"
## 한 번에 걸어 둘 수 있는 수.
const MAX_HUNG := 6
## 걸고 나서 물릴 때까지의 게임 분(제안). 실제 시간으로는 1분 40초~6분 15초.
const BITES_IN := Vector2(20.0, 75.0)
## 물린 뒤 이만큼(게임 분)이 지나면 물고기가 빠진다.
const LATE_AFTER := 90.0
## 미끼를 다시 달지 않고 이만큼(게임 분, 24시간)이 지나면 미끼가 없어진다.
const BAIT_LIFE := 1440.0
## 이만큼 큰 가아는 줄을 끊는다(종마다 cm).
const GAR_SNAP_CM := {"alligator_gar": 90.0, "spotted_gar": 40.0}
## 조과 일지에 남는 채비 이름.
const RIG := "yoyo"
## 이름표의 가짜 번호(6자리). 이름·면허 같은 개인정보가 아니다.
const TAG_DIGITS := 6

static var _traits := {}


## 기존 입질 비중에 쓰는 특성 표를 Angling과 같은 순서로 모은다.
static func traits() -> Dictionary:
	if _traits.is_empty():
		_traits = Spots.merge_traits(Spots.merge_traits(Spots.merge_traits(Spots.merge_traits(
			Rigs.bite_traits(), Spots.bite_traits()), Styles.bite_traits()), Feeding.bite_traits()), Tides.bite_traits())
	return _traits


## 이 호수의 어종 비중(MapCatalog.CYPRESS).
static func place_weights() -> Array:
	return MapCatalog.find(PLACE).get("species", [])


## 한 자리의 입질 조건: 시간대, 자리(깊이·그늘), 바닥 물층, 그리고 그 셋으로
## 정해지는 낙우송의 기존 방식(Styles).
static func conditions(spot_label: String, period: String) -> Dictionary:
	var out := {"time": period, "column": COLUMN}
	if not spot_label.is_empty():
		out["spot"] = spot_label
	var style := Styles.condition(PLACE, out)
	if not style.is_empty():
		out["style"] = style
	return out


## 카탈로그 행마다의 입질 무게. 기존 BiteModel.odds를 그대로 부른다.
static func bite_odds(catalog: Array, weights: Array, spot_label: String, period: String) -> Array:
	if catalog.is_empty():
		return []
	return BiteModel.odds(catalog, weights, BAIT, conditions(spot_label, period), traits())


## 걸고 나서 물릴 때까지의 게임 분. 자리와 시각으로 정해지므로 같은 자리·시각에는
## 늘 같다.
static func wait_minutes(spot_key: String, hung_at: float) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([spot_key, roundi(hung_at * 10.0), "yoyo-wait"])
	return snappedf(rng.randf_range(BITES_IN.x, BITES_IN.y), 0.1)


## 이 자리와 걸은 시각에 물릴 물고기 하나를 정한다.
## minute는 거는 순간의 하루 중 시각(자정부터의 게임 분)이다.
## {row, species, cm, seed, hung_at, bite_at, period, snap, spot} 또는 {}.
static func roll(spot_key: String, spot_label: String, hung_at: float, minute: float, catalog: Array, weights: Array) -> Dictionary:
	if catalog.is_empty() or not is_finite(hung_at) or hung_at < 0.0:
		return {}
	var debut := snappedf(hung_at, 0.1)
	var wait := wait_minutes(spot_key, debut)
	var bite_at := snappedf(debut + wait, 0.1)
	var period := GameClock.period_at(minute + wait)
	var odds := bite_odds(catalog, weights, spot_label, period)
	var total := 0.0
	for weight: Variant in odds:
		total += maxf(0.0, float(weight))
	if total <= 0.0:
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([spot_key, roundi(debut * 10.0), "yoyo-roll"])
	var at := rng.randf() * total
	var row := -1
	for i in odds.size():
		var weight := maxf(0.0, float(odds[i]))
		if weight <= 0.0:
			continue
		row = i
		at -= weight
		if at < 0.0:
			break
	if row < 0:
		return {}
	var cm := snappedf(SizeClass.length_for(row, rng.randf()), 0.1)
	if not is_finite(cm) or cm <= 0.0:
		return {}
	var species := str((catalog[row] as Dictionary).get("species_id", ""))
	if species.is_empty():
		return {}
	return {"row": row, "species": species, "cm": cm, "seed": rng.randi_range(1, 2147483646),
		"hung_at": debut, "bite_at": bite_at, "period": period, "snap": is_big_gar(species, cm), "spot": spot_label}


## 줄을 끊을 만큼 큰 가아인가.
static func is_big_gar(species_id: String, cm: float) -> bool:
	var limit := float(GAR_SNAP_CM.get(species_id, 0.0))
	return limit > 0.0 and is_finite(cm) and cm >= limit - 0.0001


## 걸어 둔 릴이 지금 어떤 상태인가: "wait"(아직 안 물림), "on"(물려 있음),
## "late"(빠짐), "snap"(큰 가아가 줄을 끊음), "eaten"(24시간이 지나 미끼가
## 없어짐). 한번 끊긴 줄은 늦게 와도 끊긴 채다.
static func outcome(entry: Dictionary, now: float) -> String:
	if entry.is_empty() or not is_finite(now):
		return "wait"
	var bite := float(entry.get("bite_at", INF))
	if not is_finite(bite) or now < bite:
		return "wait"
	if bool(entry.get("snap", false)):
		return "snap"
	if now >= float(entry.get("hung_at", INF)) + BAIT_LIFE:
		return "eaten"
	return "late" if now >= bite + LATE_AFTER else "on"


## 지금 물고기가 줄을 당기고 있는가. 큰 가아도 LATE_AFTER가 지나면 가고 없다.
static func pulling(entry: Dictionary, now: float) -> bool:
	return outcome(entry, now) in ["on", "snap"] and now < float(entry.get("bite_at", INF)) + LATE_AFTER


## 하나 더 걸 수 있는가.
static func may_hang(hung: Dictionary) -> bool:
	return hung.size() < MAX_HUNG


## 나무 이름표에 이 자리에서 잡은 종의 가장 큰 길이를 쌓는다. 더 크지 않으면
## false. tags는 자리 키 -> {species_id: cm}.
static func note_tag(tags: Dictionary, spot_key: String, species: String, cm: float) -> bool:
	if spot_key.is_empty() or species.is_empty() or not is_finite(cm) or cm <= 0.0:
		return false
	var here: Dictionary = tags.get(spot_key, {})
	if float(here.get(species, 0.0)) >= cm:
		return false
	here[species] = cm
	tags[spot_key] = here
	return true


## 한 나무의 이름표에 적을 가장 큰 물고기: {species, name, cm}, 없으면 {}.
static func best(tags_for_spot: Dictionary, catalog: Array) -> Dictionary:
	var best_id := ""
	var best_cm := 0.0
	var best_row := 1 << 30
	for id: Variant in tags_for_spot:
		var species := str(id)
		var cm := float(tags_for_spot[id])
		if not is_finite(cm) or cm <= 0.0:
			continue
		var row := _row_of(catalog, species)
		if cm > best_cm or (is_equal_approx(cm, best_cm) and row < best_row):
			best_id = species
			best_cm = cm
			best_row = row
	if best_id.is_empty():
		return {}
	var name := best_id
	if best_row >= 0 and best_row < catalog.size():
		name = str((catalog[best_row] as Dictionary).get("name", best_id))
	return {"species": best_id, "name": name, "cm": best_cm}


## 이름표에 함께 쓰는 6자리 가짜 번호. 세이브 경로처럼 플레이어 프로필을
## 가리키는 글자에서만 뽑고, 사람 이름이나 개인정보는 쓰지 않는다.
static func tag_number(seed_text: String) -> String:
	var h := stable_hash("yoyo-tag|" + seed_text)
	return "%06d" % (100000 + (h % 900000))


static func is_tag_number(text: String) -> bool:
	if text.length() != TAG_DIGITS:
		return false
	for ch in text:
		if ch < "0" or ch > "9":
			return false
	return true


## 같은 글자면 늘 같은 값(해시 시드에 기대지 않는다).
static func stable_hash(text: String) -> int:
	var h := 2166136261
	for b: int in text.to_utf8_buffer():
		h = ((h ^ b) * 16777619) & 0xffffffff
	return h


## 이름표에 쓴 글자: 번호와 가장 큰 물고기. 번호만 있으면 번호만, 둘 다
## 없으면 빈 문자열.
static func tag_text(best_one: Dictionary, number := "") -> String:
	var no := number.strip_edges()
	if best_one.is_empty():
		return no
	var fish := "%s %.1fcm" % [str(best_one.get("name", "")), float(best_one.get("cm", 0.0))]
	return fish if no.is_empty() else "%s\n%s" % [no, fish]


static func _row_of(catalog: Array, species_id: String) -> int:
	for i in catalog.size():
		if catalog[i] is Dictionary and str((catalog[i] as Dictionary).get("species_id", "")) == species_id:
			return i
	return 1 << 30
