extends RefCounted
## 물안개 계곡의 견지낚시: 자리 규칙과 스침질 규칙. 씬과 저장은 없다.
## 숫자와 실제 근거·줄인 것은 docs/place-purpose/mist_valley.md의 "견지낚시" 장에 있다.
##
## 자리는 지형과 물살로 정한다(Gyeonji.site_rule): 물 깊이 0.25~0.55 m,
## 물살 0.40~0.55 m/s, 흰 물살 한가운데가 아니며, 물길을 따라 내려가면
## 바닥이 더 깊어지는 여울 끝·소머리. 카메라 좌표나 손으로 찍은 자리는 없다.
## 자리마다 물살의 박자는 0.8 m를 물살이 나르는 시간이다(1.45~2.0초).
##
## 스침질: 버튼을 누르면 대를 상류로 채고, 떼면 내리며 설장이 반 바퀴 돌아
## 줄이 0.35~0.5 m 풀린다(4 m에서 시작해 10 m까지). 한 박자가 물살의 박자보다
## 짧으면(fast) 채비가 떠 참갈겨니·버들치가, 조금 길면(right) 돌고기 같은 바닥
## 고기가 문다. 너무 길면(slow) 바닥에 걸린다. 입질은 대부분 5~8 m에서 오고
## 0.75초 안에 챈다. 힘겨루기는 기존 FightModel 식을 그대로 쓴다.

const MapCatalog := preload("res://maps/MapCatalog.gd")
const BiteModel := preload("res://scripts/fishing/BiteModel.gd")
const FightModel := preload("res://scripts/fishing/FightModel.gd")
const SizeClass := preload("res://scripts/data/SizeClass.gd")
const Groundbait := preload("res://scripts/fishing/Groundbait.gd")
const ShopCatalog := preload("res://scripts/shop/ShopCatalog.gd")

## 견지대 모델: assets/photoreal/gyeonji/ 아래의 두 씬. 없으면 기능을 끈다.
const MODEL_DIR := "res://assets/photoreal/gyeonji/"
const ROD_SCENE := MODEL_DIR + "GyeonjiRod.tscn"
const TACKLE_SCENE := MODEL_DIR + "GyeonjiTackle.tscn"

const PLACE := "mist_valley"
const RIG := "gyeonji"
const ROD_CM := 68.0
## 미끼는 이미 있는 구더기. 새 재화는 없다.
const BAIT := "maggot"
## 이 맵의 여울 밖에서는 쓸 수 없다: 자리 발자리에서 이만큼 안에 서 있어야 한다.
const STAND_REACH := 4.0

# --- 자리 규칙 -------------------------------------------------------------------
## 물 깊이(m). 무릎 아래 여울. 깊은 소는 들어갈 수 없다(MistValley.WADE).
const SITE_DEPTH := Vector2(0.25, 0.55)
## 물살(m/s). 흰 물살의 가운데(약 0.7~0.9 m/s)와 잔물결은 뺀다.
const SITE_FLOW := Vector2(0.40, 0.55)
## 물길을 따라 2 m 아래·위를 재어, 내려가며 깊어지는 곳(여울 끝·소머리)만 고른다.
const SITE_PROBE_M := 2.0
## 자리는 이 맵에 그려진 여울(MistValley.RIFFLES)의 아래쪽 끝에서만 고른다:
## 중심에서 하류 쪽 오프셋(m). 물살이 보이고 소리가 나는 여울 꼬리다.
const RIFFLE_FROM := 0.5
const RIFFLE_TO := 4.0
const SITE_DEEPEN_M := 0.06
const SITE_SLOPE_M := 0.12
const SITE_GRID_M := 1.0
## 자리 사이 최소 간격(m)과 최대 개수.
const SITE_GAP_M := 10.0
const SITE_MAX := 8
## 다리·바위·나무·발판과 띄울 거리(m).
const SITE_CLEAR_M := 0.6
const SITE_ROCK_PAD := 0.45
const EPS := 0.0001

# --- 채비·박자 -------------------------------------------------------------------
## 한 번의 박자에서 설장이 반 바퀴 돌아 풀리는 줄(m).
const SWEEP_MIN := 0.35
const SWEEP_MAX := 0.50
## 견지를 시작할 때 먼저 풀어 두는 줄(m).
const START_LINE := 4.0
## 최대로 흘리는 줄(m).
const MAX_LINE := 10.0
## 물살이 한 박자에 채비를 나르는 기준 거리(m). 자리 물살 0.40~0.55 m/s면
## 물살의 박자는 1.45~2.0초로, 시작 박자 1.5~2초와 겹친다.
const DRIFT_M := 0.8
## 물살의 박자보다 이만큼까지 길면 "알맞게 조금 느린" 박자, 더 길면 걸린다.
const RIGHT_SLOW := 1.30

# --- 입질·챔질 -------------------------------------------------------------------
## 입질은 이 거리부터 시작해, 대부분 5~8 m에서 온다.
const BITE_FROM := 5.0
const BITE_MAIN := Vector2(5.0, 8.0)
const BITE_FAR := Vector2(8.0, 10.0)
const BITE_MAIN_SHARE := 0.85
## 박자가 맞을 때 한 번의 박자마다 물릴 기회(기준 시간대·맑음·새 자리·밑밥 없음).
const BITE_CHANCE := 0.30
## 자리가 낡으면 이만큼까지 줄어든다.
const FRESH_FLOOR := 0.35
## 깻묵 한 줌(기존 Groundbait)이 입질 기회를 늘리는 비율. 0..1의 깻묵 세기에 곱한다.
const GATHER_BOOST := 0.5
## 입질 뒤 챌 수 있는 시간(s).
const STRIKE_S := 0.75

# --- 자리별로 기억하는 신선도(이번 실행 동안만) -----------------------------------
## 같은 실행 안에서 자리를 떠나 있는 동안에도 게임 시간으로 회복하고,
## 다시 그 자리에 서면 그 신선도로 시작한다. 세이브에는 쓰지 않는다.
static var _site_mem: Dictionary = {}

static func _mem_key(site_key: String) -> String:
	return PLACE + "|" + site_key

static func clear_site_memory() -> void:
	_site_mem.clear()

static func remember_site(site_key: String, fresh: float) -> void:
	_site_mem[_mem_key(site_key)] = clampf(fresh, 0.0, 1.0)

static func site_freshness(site_key: String, fallback := 1.0) -> float:
	var key := _mem_key(site_key)
	if not _site_mem.has(key):
		_site_mem[key] = clampf(fallback, 0.0, 1.0)
	return float(_site_mem[key])

## 지금 붙잡고 있지 않은 자리들도 게임 시간(dt)만큼 회복한다.
static func recover_sites(dt: float, active_key := "") -> void:
	var skip := _mem_key(active_key) if not active_key.is_empty() else ""
	for key: String in _site_mem.keys():
		if key == skip: continue
		_site_mem[key] = fresh_recover(float(_site_mem[key]), dt)

# --- 때와 날씨 -------------------------------------------------------------------
## 해가 오른 낮과 오후가 가장 낫고, 찬 새벽은 뜸하다(제안 숫자).
const ACTIVITY_TIME := {"dawn": 0.60, "day": 1.25, "dusk": 1.00, "night": 0.45}
## 비 온 뒤 흐린 물에서는 입질이 준다(제안 숫자).
const ACTIVITY_WEATHER := {"clear": 1.00, "overcast": 0.95, "rain": 0.55, "fog": 0.80}

# --- 어종 ------------------------------------------------------------------------
## 이 다섯만 견지에 문다. 열목어·어름치와 다른 계곡 어종은 물지 않는다.
## 비율은 이 맵의 기존 어종 몫(MapCatalog.MIST)에 대한 배수다. 결과는
## 참갈겨니 4 : 돌고기 4 : 버들치 2 : 쉬리 1 : 금강모치 1 이다.
const SPECIES_SHARE := {
	"nipponocypris_koreanus": 1.0,   # 참갈겨니 — 주
	"dolgogi": 1.0,                  # 돌고기 — 주
	"rhynchocypris_oxycephala": 0.5, # 버들치 — 가끔
	"shiri": 0.25,                   # 쉬리 — 드물게
	"geumgangmochi": 1.0 / 3.0,      # 금강모치 — 드물게
}
## 견지에서 거르는 종(이 맵에 사는 보호종). 다른 종도 위 다섯 밖이면 0이다.
const NO_BITE := ["yeolmogeo", "eoreumchi"]
## 박자에 따른 어종 배수. 빠르면 채비가 떠 참갈겨니·버들치, 조금 느리면 돌고기.
const TEMPO := {
	"fast": {"nipponocypris_koreanus": 2.0, "rhynchocypris_oxycephala": 2.0,
		"geumgangmochi": 1.5, "dolgogi": 0.5, "shiri": 0.4},
	"right": {"dolgogi": 2.0, "shiri": 1.5, "geumgangmochi": 1.2,
		"nipponocypris_koreanus": 0.8, "rhynchocypris_oxycephala": 0.6},
}

# --- 자리 신선도와 옮기기 ---------------------------------------------------------
## 자리마다 신선도 0..1. 시간이 지나면 이만큼(초)에 회복하고, 박자·걸림·놓침·
## 챈 고기로 깎인다. 솔개 강굽이의 자리 신선도와 같은 회복 시간.
const SITE_RECOVER_S := 240.0
const SWEEP_WEAR := 0.004
const TAKEN_WEAR := 0.35
const MISS_WEAR := 0.08
const SNAG_WEAR := 0.06
## 한 자리에서 이만큼(초) 소식이 없으면 옮긴다(5분).
const QUIET_MOVE_S := 300.0
## 소식이 더 없을수록 입질 확률이 이 값까지 서서히 준다.
const QUIET_FACTOR := 0.35
## 300초를 넘은 뒤 이만큼(초)에 걸쳐 0.35배까지 줄어든다.
const QUIET_FADE_S := 300.0

# --- 힘겨루기 --------------------------------------------------------------------
## 물고기를 끌어올리는 거리(m)와 기존 Angling._pace 상수.
const LAND_M := 1.2
const PACE := 0.27
const WINDS := 1.05
## FightModel 거리 단위. 기존 Angling의 보통 캐스트 시작값(36)을 쓴다.
const FIGHT_UNITS := 12.0
const FIGHT_ROD_TIER := 2
const FIGHT_LINE_CONTROL := 1.0

static var _traits := {}
## 시험용: -1이면 실제 모델 파일을 보고, 0/1이면 그 결과를 강제한다.
static var models_override := -1


## 견지대와 채비 모델이 모두 있을 때만 참. 없으면 기능을 켜지 않는다.
static func models_ready() -> bool:
	if models_override >= 0:
		return models_override == 1
	return ResourceLoader.exists(ROD_SCENE, "PackedScene") and ResourceLoader.exists(TACKLE_SCENE, "PackedScene")


## 이 자리에 서서 견지대를 쓸 수 있는가: 물안개 계곡의 여울 자리 근처.
static func can_equip(map_id: String, world: Object, at: Vector3) -> bool:
	if map_id != PLACE or world == null or not models_ready():
		return false
	for site in sites(world):
		if Vector2(site.stand.x - at.x, site.stand.z - at.z).length() <= STAND_REACH:
			return true
	return false


static func _site_cache(world: Object) -> Array:
	var meta := "_gyeonji_sites"
	if world.has_meta(meta):
		return world.get_meta(meta)
	var found := site_rule(world)
	world.set_meta(meta, found)
	return found


## 지도를 주면 그 지형·물살로 찾은 자리 목록(캐시). 자리를 찾는 동안에는
## 지도나 전역 난수열을 쓰지 않는다.
static func sites(world: Object) -> Array:
	if world == null:
		return []
	return _site_cache(world)


static func site_key(at: Vector2) -> String:
	return "%d:%d" % [roundi(at.x * 10.0), roundi(at.y * 10.0)]


## 지형과 물살로 자리를 고른다. world는 height, shore, current_at, walk_radius와
## kit_clear·set_boulders를 가진 지도. 다른 맵이나 필요한 함수가 없으면 [].
static func site_rule(world: Object) -> Array:
	var out: Array = []
	if world == null or str(world.get("place_id")) != PLACE:
		return out
	if not world.has_method("current_at") or not world.has_method("height"):
		return out
	var reach := minf(float(world.get("walk_radius")), 70.0) - 1.5
	var rocks: Array = []
	if world.has_method("set_boulders"):
		rocks = world.call("set_boulders")
	# 여울 꼬리 구간: 이 맵에 그려진 여울이 없으면 자리도 없다.
	var riffles: Array = world.call("riffle_centres") if world.has_method("riffle_centres") else []
	var tail: Vector2 = world.call("riffle_tail") if world.has_method("riffle_tail") else Vector2(RIFFLE_FROM, RIFFLE_TO)
	var cands: Array = []
	var grid := SITE_GRID_M
	var n := int(ceil(reach / grid))
	for zi in range(-n, n + 1):
		var z := float(zi) * grid
		if riffles.is_empty():
			continue
		var on_riffle := false
		for r: Variant in riffles:
			var tail_z := float(r)
			if z >= tail_z + tail.x - EPS and z <= tail_z + tail.y + EPS:
				on_riffle = true
				break
		if not on_riffle:
			continue
		for xi in range(-n, n + 1):
			var x := float(xi) * grid
			if Vector2(x, z).length() > reach:
				continue
			var depth := -float(world.call("height", x, z))
			if depth < SITE_DEPTH.x - EPS or depth > SITE_DEPTH.y + EPS:
				continue
			var flow: Vector2 = world.call("current_at", x, z)
			var speed := flow.length()
			if speed < SITE_FLOW.x - EPS or speed > SITE_FLOW.y + EPS:
				continue
			if world.has_method("kit_clear") and not bool(world.call("kit_clear", x, z, SITE_CLEAR_M)):
				continue
			var on_rock := false
			for s: Variant in rocks:
				if not s is Array or (s as Array).size() < 4:
					continue
				var one: Array = s
				if Vector2(x, z).distance_to(Vector2(float(one[1]), float(one[2]))) <= float(one[3]) * 0.72 + SITE_ROCK_PAD:
					on_rock = true
					break
			if on_rock:
				continue
			var way := flow / maxf(speed, EPS)
			var up := Vector2(x, z) - way * SITE_PROBE_M
			var down := Vector2(x, z) + way * SITE_PROBE_M
			var d_up := -float(world.call("height", up.x, up.y))
			var d_down := -float(world.call("height", down.x, down.y))
			if d_down < depth + SITE_DEEPEN_M - EPS or d_down - d_up < SITE_SLOPE_M - EPS:
				continue
			# 물살과 직각으로 서서 깊은 쪽(물길 안쪽)을 본다.
			var side := Vector2(-way.y, way.x)
			var d_left := -float(world.call("height", x + side.x * 1.5, z + side.y * 1.5))
			var d_right := -float(world.call("height", x - side.x * 1.5, z - side.y * 1.5))
			var face := side if d_left >= d_right else -side
			# 발자리와 기슭에서 들어오는 길에 돌이 없어야 걸어 들어가 설 수 있다.
			if world.has_method("site_blocked") and not bank_path_clear(world, x, z, -face):
				continue
			var score := absf(depth - 0.40) + absf(speed - 0.475) * 2.0 - (d_down - depth) * 1.5
			cands.append({"x": x, "z": z, "depth": depth, "speed": speed, "flow": flow,
				"face": face, "score": score, "deepen": d_down - depth})
	cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a.score), float(b.score)):
			return float(a.score) < float(b.score)
		if not is_equal_approx(float(a.z), float(b.z)):
			return float(a.z) < float(b.z)
		return float(a.x) < float(b.x))
	var picked: Array = []
	for c: Dictionary in cands:
		if picked.size() >= SITE_MAX:
			break
		var far := true
		for p: Dictionary in picked:
			if Vector2(float(c.x), float(c.z)).distance_to(Vector2(float(p.x), float(p.z))) < SITE_GAP_M:
				far = false
				break
		if far:
			picked.append(c)
	picked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a.z), float(b.z)):
			return float(a.z) < float(b.z)
		return float(a.x) < float(b.x))
	for c: Dictionary in picked:
		var at := Vector2(float(c.x), float(c.z))
		var face: Vector2 = c.face
		var stand_y := float(world.call("height", at.x, at.y))
		out.append({
			"key": site_key(at),
			"stand": Vector3(at.x, stand_y, at.y),
			"x": at.x, "z": at.y,
			"depth": float(c.depth),
			"speed": float(c.speed),
			"flow": (c.flow as Vector2),
			"deepen": float(c.deepen),
			# 앞(-Z)이 물길 안쪽을 향하는 yaw.
			"yaw": atan2(-face.x, -face.y),
		})
	return out


## 물속 자리에서 기슭 쪽(shore_dir)으로 .5 m씩 나가며, 물 밖으로 나서기까지
## 돌에 막히지 않는지 본다. 지도가 site_blocked()를 주지 않으면 거쳐 오지 않는다.
static func bank_path_clear(world: Object, x: float, z: float, shore_dir: Vector2) -> bool:
	if world.call("site_blocked", x, z):
		return false
	var at := Vector2(x, z)
	for k in 12:
		at += shore_dir * 0.5
		if world.has_method("shore") and float(world.call("shore", at.x, at.y)) >= 0.2:
			return true
		if world.call("site_blocked", at.x, at.y):
			return false
	return false


## 한 박자의 길이(초)로 그 자리 물살의 박자를 잰다.
static func water_period(speed: float) -> float:
	return DRIFT_M / maxf(speed, 0.05)


## 박자 판정: fast(빠름) / right(알맞게 조금 느림) / slow(너무 느림=걸림).
static func tempo(beat_period: float, speed: float) -> String:
	if not is_finite(beat_period) or beat_period <= 0.0:
		return "slow"
	var wp := water_period(speed)
	if beat_period < wp - EPS:
		return "fast"
	if beat_period <= wp * RIGHT_SLOW + EPS:
		return "right"
	return "slow"


## 그 박자에서 설장이 반 바퀴 돌며 풀리는 줄(m). 같은 자리·박자 번호면 늘 같다.
static func payout(key: String, beat: int) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([key, beat, "gyeonji-sweep"])
	return snappedf(rng.randf_range(SWEEP_MIN, SWEEP_MAX), 0.01)


## 어느 어종이 견지에 무는지와 그 비율. 이 맵의 몫에 SPECIES_SHARE를 곱한다.
static func bite_weights(catalog: Array) -> Array:
	var place := MapCatalog.find(PLACE)
	var base: Array = place.get("species", [])
	var out: Array = []
	for i in catalog.size():
		var row: Variant = catalog[i]
		var id := str((row as Dictionary).get("species_id", "")) if row is Dictionary else ""
		var w := 0.0
		if SPECIES_SHARE.has(id) and i < base.size():
			w = float(base[i]) * float(SPECIES_SHARE[id])
		out.append(w)
	return out


## BiteModel에 넣는 특성: 어종마다 박자 조건표(tempo).
static func traits() -> Dictionary:
	if _traits.is_empty():
		var made := {}
		for id: String in SPECIES_SHARE:
			var table := {}
			for style: String in TEMPO:
				table[style] = float((TEMPO[style] as Dictionary).get(id, 1.0))
			made[id] = {"tempo": table}
		_traits = made
	return _traits


## 그 박자에서의 어종별 입질 몫(기존 BiteModel.odds 그대로).
static func species_odds(catalog: Array, style: String) -> Array:
	if not TEMPO.has(style):
		return []
	return BiteModel.odds(catalog, bite_weights(catalog), BAIT, {"tempo": style}, traits())


## 입질 거리 상한(m). 85%는 5~8 m, 나머지는 8~10 m.
static func bite_cap(key: String, visit: int) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([key, visit, "gyeonji-bite"])
	var span := BITE_FAR if rng.randf() >= BITE_MAIN_SHARE else BITE_MAIN
	return snappedf(rng.randf_range(span.x, span.y), 0.1)


## 소식이 없는 시간이 길수록 1에서 0.35배까지 서서히 줄어드는 입질 배수.
## 5분이 지나면 줄기 시작해 다음 5분 동안 0.35배가 된다.
static func quiet_factor(quiet_s: float) -> float:
	var over := clampf((quiet_s - QUIET_MOVE_S) / QUIET_FADE_S, 0.0, 1.0)
	return lerpf(1.0, QUIET_FACTOR, over)


## 때와 날씨의 입질 활발함.
static func activity(period: String, weather: String) -> float:
	return float(ACTIVITY_TIME.get(period, 1.0)) * float(ACTIVITY_WEATHER.get(weather, 1.0))


## 박자 하나가 물릴 기회. fresh 0..1, gather는 기존 Groundbait의 세기 0..1.
static func bite_chance(fresh: float, gather: float, period: String, weather: String, quiet := 0.0) -> float:
	var f := FRESH_FLOOR + (1.0 - FRESH_FLOOR) * clampf(fresh, 0.0, 1.0)
	return BITE_CHANCE * activity(period, weather) * f * (1.0 + GATHER_BOOST * clampf(gather, 0.0, 1.0)) * quiet_factor(quiet)


## 이 박자에 물릴 물고기 하나를 정한다. 같은 값이면 늘 같다.
static func roll_fish(key: String, visit: int, beat: int, style: String, catalog: Array) -> Dictionary:
	var odds := species_odds(catalog, style)
	if odds.is_empty():
		return {}
	var total := 0.0
	for w: Variant in odds:
		total += maxf(0.0, float(w))
	if total <= 0.0:
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([key, visit, beat, style, "gyeonji-fish"])
	var at := rng.randf() * total
	var row := -1
	for i in odds.size():
		var w := maxf(0.0, float(odds[i]))
		if w <= 0.0:
			continue
		row = i
		at -= w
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
	return {"row": row, "species": species, "cm": cm, "seed": rng.randi_range(1, 2147483646), "tempo": style}


## 자리 신선도: 시간이 지나면 회복한다.
static func fresh_recover(fresh: float, elapsed_s: float) -> float:
	return clampf(fresh + maxf(0.0, elapsed_s) / SITE_RECOVER_S, 0.0, 1.0)


## 자리 신선도: 박자·걸림·놓침·챈 고기로 깎는다.
static func fresh_wear(fresh: float, amount: float) -> float:
	return clampf(fresh - maxf(0.0, amount), 0.0, 1.0)


## 한 자리에서 이만큼 소식이 없으면 옮긴다.
static func should_move(quiet_s: float) -> bool:
	return quiet_s >= QUIET_MOVE_S - EPS


# --- 스침질 한 자리의 상태 ---------------------------------------------------------
var site: Dictionary = {}
var catalog: Array = []
var period := "day"
var weather := "clear"
var freshness := 1.0
var ground := Groundbait.new()
var ground_at := Vector3.ZERO
var line_m := START_LINE
var beat_index := 0
var visit := 0
var bite_cap_m := 0.0
## "sweep" / "bite" / "fight" / "snag" / "done"
var phase := "sweep"
var quiet_s := 0.0
var bite_t := 0.0
var fish: Dictionary = {}
var last_event: Dictionary = {}

var fight_state: Dictionary = {}
var fight_time := 0.0
var fight_per_unit := 1.0
var fight_cm := 0.0
var _model = FightModel.new()


func setup(at_site: Dictionary, cat: Array, at_period := "day", at_weather := "clear", fresh := 1.0) -> void:
	site = at_site
	catalog = cat
	period = at_period
	weather = at_weather
	freshness = site_freshness(site_key_now(), fresh)
	ground_at = site.get("stand", Vector3.ZERO) as Vector3
	ground.clear()
	visit = 0
	_new_drift()


func site_key_now() -> String:
	return str(site.get("key", "site"))


func _new_drift() -> void:
	line_m = START_LINE
	beat_index = 0
	bite_t = 0.0
	quiet_s = 0.0
	fish = {}
	last_event = {}
	phase = "sweep"
	bite_cap_m = bite_cap(site_key_now(), visit)


## 미끼를 갈 때 깻묵 한 줌: 기존 Groundbait에 그 자리를 먹인다.
func rebait(throw_groundbait := true) -> void:
	if throw_groundbait:
		ground.feed(ground_at, 1.0)
	freshness = fresh_recover(freshness, 0.0)
	remember()


## 지금 자리의 신선도를 이번 실행의 자리 기억에 남긴다.
func remember() -> void:
	remember_site(site_key_now(), freshness)


## 한 박자(누른 뒤 뗀 시간, 초)를 처리한다. 결과: kind = tempo 또는 "bite"/"snag".
func beat(beat_period: float) -> Dictionary:
	if phase == "snag":
		return {"kind": "snag", "tempo": "slow", "line_m": line_m, "gain": 0.0}
	if phase != "sweep":
		return {"kind": "wait", "line_m": line_m}
	var style := tempo(beat_period, float(site.get("speed", 0.5)))
	if style == "slow":
		freshness = fresh_wear(freshness, SNAG_WEAR)
		phase = "snag"
		last_event = {"kind": "snag", "tempo": style, "line_m": line_m, "gain": 0.0, "beat_period": beat_period}
		remember()
		return last_event
	var gain := payout(site_key_now(), beat_index)
	beat_index += 1
	line_m = minf(MAX_LINE, line_m + gain)
	freshness = fresh_wear(freshness, SWEEP_WEAR)
	var event := {"kind": style, "tempo": style, "line_m": line_m, "gain": gain, "cap_m": bite_cap_m, "beat_period": beat_period}
	if line_m >= BITE_FAR.y - EPS:
		line_m = MAX_LINE
		event["line_m"] = line_m
	if line_m >= BITE_FROM - EPS:
		var cap_now := bite_cap_m
		var early := false
		if line_m >= cap_now - EPS:
			early = true
		else:
			var chance := bite_chance(freshness, ground.gathered(ground_at), period, weather, quiet_s)
			var rng := RandomNumberGenerator.new()
			rng.seed = hash([site_key_now(), visit, beat_index, "gyeonji-bite-roll"])
			early = rng.randf() < chance
		if early:
			if line_m > cap_now:
				line_m = minf(cap_now, MAX_LINE)
			_bite(style)
			event["kind"] = "bite"
			event["line_m"] = line_m
			event["fish"] = fish
	last_event = event
	remember()
	return event


func _bite(style: String) -> void:
	phase = "bite"
	bite_t = 0.0
	quiet_s = 0.0
	fish = roll_fish(site_key_now(), visit, beat_index, style, catalog)
	remember()


## 걸린 자리를 풀고 처음부터 다시 흘린다.
func free_snag() -> void:
	if phase != "snag":
		return
	visit += 1
	_new_drift()


## 줄을 거두고 새로 흘리기 시작한다(10 m를 다 흘렸거나 자리를 옮길 때).
func new_drift() -> void:
	if phase in ["fight", "bite"]:
		return
	visit += 1
	_new_drift()
	remember()


func tick(dt: float) -> void:
	var step := maxf(0.0, dt)
	freshness = fresh_recover(freshness, step)
	ground.tick(step)
	if phase == "sweep":
		quiet_s += step
	elif phase == "bite":
		bite_t += step
		if bite_t > STRIKE_S + EPS:
			freshness = fresh_wear(freshness, MISS_WEAR)
			visit += 1
			_new_drift()
	remember()


## 알맞은 때 챈다. 걸리면 물고기를 돌려주고 "fight"로 바뀐다.
func strike() -> Dictionary:
	if phase != "bite" or bite_t > STRIKE_S + EPS or fish.is_empty():
		return {}
	var hooked := fish.duplicate()
	phase = "fight"
	_start_fight(hooked)
	return hooked


func _start_fight(hooked: Dictionary) -> void:
	fight_cm = float(hooked.get("cm", 10.0))
	fight_per_unit = maxf(line_m, 0.5) / FIGHT_UNITS
	var depth := maxf(float(site.get("depth", 0.4)), 0.2)
	fight_time = 0.0
	fight_state = {"fish": catalog[int(hooked.get("row", 0))], "distance": FIGHT_UNITS, "slack": 0.0,
		"tension": 37.0, "stamina": 100.0, "fish_depth": depth, "bait_depth": depth, "bottom_depth": depth}
	phase = "fight"


## 화면 쪽 대 끝 거리가 한계에 닿기 전에 거둔 것으로 넘긴다.
func land_early() -> void:
	if phase != "fight": return
	fight_state["result"] = "caught"
	freshness = fresh_wear(freshness, TAKEN_WEAR)
	phase = "done"
	remember()


func _fight_data() -> Dictionary:
	return {"rod_tier": FIGHT_ROD_TIER, "line_strength": float(ShopCatalog.STARTER_STRENGTH), "line_control": FIGHT_LINE_CONTROL}


func _swims() -> float:
	# 작은 고기도 줄을 감아 끌어오는 속도 상한에 걸리지 않게(10 cm도 5~8 s).
	return clampf(0.85 + fight_cm * 0.025, 1.05, 2.0)


## 기존 FightModel 식을 그대로 한 걸음 쓴다. rod_up: 대를 세움(세우면 장력이
## 오른다), wind: 설장을 감음(멈추면 감고, 대가 휘면 놓아 줄이 풀리게 둔다).
## "" 또는 "caught" / "line_break" / "slack_lost".
func fight_step(dt: float, rod_up: bool, wind: bool) -> String:
	if phase != "fight" or dt <= 0.0:
		return ""
	fight_time += dt
	var was := float(fight_state.get("distance", FIGHT_UNITS))
	# 견지에는 좌우로 대를 이끄는 조작이 없다: 줄은 물고기를 따라가며 방향은 맞다.
	var input := {"time": fight_time, "reeling": wind, "rod_aim": clampf(float(fight_state.get("fish_side", 0.0)), -1.0, 1.0),
		"rod_pitch": 1.0 if rod_up else -1.0, "wind_scale": 1.0}
	fight_state = _model.update_fight_state(fight_state, input, _fight_data(), dt)
	# 작은 고기는 빨리, 큰 고기는 천천히 거둔다: 10 cm ~6 s, 20 cm ~14 s
	# (줄 6.5 m에서 정책 감기/놓기 기준). 기존 FightModel·표는 그대로 둔다.
	var pace_scale := clampf(10.2 - 0.36 * fight_cm, 2.5, 8.0)
	var gone := (float(fight_state.get("distance", was)) - was) * fight_per_unit * PACE * pace_scale
	gone = clampf(gone, -WINDS * dt, _swims() * dt)
	fight_state["distance"] = maxf(0.0, was + gone / maxf(fight_per_unit, 0.001))
	if str(fight_state.get("result", "")) == "" and float(fight_state.get("distance", 0.0)) * fight_per_unit <= LAND_M + EPS:
		fight_state["result"] = "caught"
		freshness = fresh_wear(freshness, TAKEN_WEAR)
		phase = "done"
	elif str(fight_state.get("result", "")) != "":
		phase = "done"
	remember()
	return str(fight_state.get("result", ""))
