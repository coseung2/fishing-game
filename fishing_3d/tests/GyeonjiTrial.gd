extends SceneTree
## CI: (?m)^GYEONJI_TRIAL: [1-9]\d* checks, 0 failures$
## 물안개 계곡의 견지낚시: 자리 규칙(지형·물살), 스침질 박자와 어종 차이,
## 0.35~0.5 m·10 m 제한, 바닥 걸림, 5~8 m 입질과 챔질 창, 기존 FightModel
## 힘겨루기 시간·줄 터짐·줄 풀림, 때와 날씨·밑밥, 자리 신선도, 실제 Walker가
## 스캔 배치 지도에서 걸어 들어가 설 수 있는지와 깊은 소를 건널 수 없는지,
## 다른 맵에서 쓸 수 없는지, 모델이 없을 때 기능이 꺼지는지, 옛 세이브가
## 그대로인지 시험한다. 세이브는 user://의 새 임시 폴더에만 쓴다.

const Gyeonji := preload("res://scripts/fishing/Gyeonji.gd")
const GyeonjiView := preload("res://maps/GyeonjiView.gd")
const MapCatalog := preload("res://maps/MapCatalog.gd")
const MistValley := preload("res://maps/MistValley.gd")
const Walker := preload("res://Walker.gd")
const Angling := preload("res://Angling.gd")
const AnglerHands := preload("res://assets/AnglerHands.gd")
const AnglerHand := preload("res://assets/AnglerHand.gd")
const LAKE := preload("res://Lake.tscn")
const DT := 1.0 / 60.0
const SITE_KEYS := ["90:350", "-20:360", "40:630"]
## 이 지도의 지금 건설 난수 상태(seed 70421). 자리 찾기가 숫자를 쓰면 여기서 걸린다.
const GOLDEN_RNG_STATE := -3140837100792111293


class OtherPlace extends RefCounted:
	var place_id := "solgae_bend"
	var walk_radius := 71.0
	func height(_x: float, _z: float) -> float: return -0.4
	func shore(_x: float, _z: float) -> float: return -1.0
	func current_at(_x: float, _z: float) -> Vector2: return Vector2(0.0, 0.5)
	func kit_clear(_x: float, _z: float, _m: float) -> bool: return true
	func set_boulders() -> Array: return []


var checks := 0
var failures := 0
var catalog: Array = []


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("GYEONJI_FAIL: ", what)


func run() -> void:
	catalog = JSON.parse_string(FileAccess.get_file_as_string("res://catalog.json"))
	check(catalog is Array and catalog.size() >= 160, "catalog loads")
	rules()
	species_and_tempo()
	bites_and_strikes()
	fights()
	models_and_blocks()
	model_interface()
	await map_and_walker()
	freshness_rules()
	await controls_flow()
	await legacy_save()
	await scene_flow()
	print("GYEONJI_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _row_of(id: String) -> int:
	for i in catalog.size():
		if str(catalog[i].get("species_id", "")) == id:
			return i
	return -1


func _session(key: String, speed := 0.47, period := "day", weather := "clear", fresh := 1.0) -> Gyeonji:
	var g := Gyeonji.new()
	g.setup({"key": key, "speed": speed, "depth": 0.4, "stand": Vector3.ZERO}, catalog, period, weather, fresh)
	return g


## 맞는 박자로 물릴 때까지 한 박자씩 스친다: [박자 수, 입질 거리].
func _beats_to_bite(g: Gyeonji, speed := 0.47) -> Array:
	var beat_period := Gyeonji.water_period(speed) * 1.1
	var n := 0
	while g.phase == "sweep" and n < 80:
		g.beat(beat_period)
		n += 1
	return [n, g.line_m]


func _mean_beats(mode: String) -> float:
	var total := 0
	var count := 120
	for k in count:
		var g := _session("s%d" % k, 0.47, "day" if mode != "dawn" else "dawn", "rain" if mode == "rain" else "clear")
		if mode == "ground":
			g.rebait(true)
		total += int(_beats_to_bite(g)[0])
	return float(total) / float(count)


# --- 규칙의 숫자와 문장 ------------------------------------------------------------

func rules() -> void:
	check(Gyeonji.PLACE == "mist_valley" and Gyeonji.RIG == "gyeonji" and Gyeonji.ROD_CM == 68.0 and Gyeonji.BAIT == "maggot",
		"place, rig, 68 cm rod, existing maggot bait")
	check(Gyeonji.START_LINE == 4.0 and Gyeonji.MAX_LINE == 10.0 and Gyeonji.SWEEP_MIN == 0.35 and Gyeonji.SWEEP_MAX == 0.50,
		"4 m start, 10 m limit, 0.35-0.5 m a beat")
	check(is_equal_approx(Gyeonji.SITE_DEPTH.x, 0.25) and is_equal_approx(Gyeonji.SITE_DEPTH.y, 0.55)
		and is_equal_approx(Gyeonji.SITE_FLOW.x, 0.40) and is_equal_approx(Gyeonji.SITE_FLOW.y, 0.55),
		"sites stand in 0.25-0.55 m with 0.40-0.55 m/s flow")
	check(Gyeonji.BITE_MAIN.x == 5.0 and Gyeonji.BITE_MAIN.y == 8.0 and Gyeonji.BITE_MAIN_SHARE == 0.85 and Gyeonji.STRIKE_S == 0.75,
		"bites mostly 5-8 m, 0.75 s to strike")
	check(Gyeonji.QUIET_MOVE_S == 300.0, "five minutes without news is time to move")
	check(Gyeonji.water_period(0.5) == 1.6 and absf(Gyeonji.water_period(0.4) - 2.0) < 0.001 and absf(Gyeonji.water_period(0.55) - 1.4545) < 0.002,
		"water beats are 1.45-2.0 s at site flows")
	# 박자: 물살의 박자보다 짧으면 빠름, 조금 길면 알맞음, 너무 길면 걸림.
	check(Gyeonji.tempo(1.5, 0.5) == "fast" and Gyeonji.tempo(1.6, 0.5) == "right"
		and Gyeonji.tempo(2.0, 0.5) == "right" and Gyeonji.tempo(2.2, 0.5) == "slow",
		"tempo classes against a 1.6 s water beat")
	check(Gyeonji.tempo(0.0, 0.5) == "slow" and Gyeonji.tempo(NAN, 0.5) == "slow", "bad periods are slow")
	var pay_ok := true
	var seen_small := false
	var seen_large := false
	for i in 200:
		var pay := Gyeonji.payout("site:a", i)
		if pay < 0.35 - 0.0001 or pay > 0.50 + 0.0001: pay_ok = false
		if not is_equal_approx(pay, snappedf(pay, 0.01)): pay_ok = false
		if pay <= 0.36: seen_small = true
		if pay >= 0.49: seen_large = true
	check(pay_ok and seen_small and seen_large and Gyeonji.payout("site:a", 7) == Gyeonji.payout("site:a", 7),
		"each beat pays 0.35-0.5 m to 1 cm, deterministically")
	# 신선도와 옮기기.
	check(is_equal_approx(Gyeonji.fresh_recover(0.0, 240.0), 1.0) and is_equal_approx(Gyeonji.fresh_recover(0.5, 120.0), 1.0)
		and is_equal_approx(Gyeonji.fresh_wear(0.5, 0.35), 0.15) and Gyeonji.fresh_wear(0.02, 0.5) == 0.0,
		"site freshness recovers in four minutes and wears down no further than empty")
	check(not Gyeonji.should_move(299.0) and Gyeonji.should_move(300.0), "quiet at a spot reaches five minutes")
	# 다른 맵과 함수 없는 지도.
	var other := OtherPlace.new()
	check(Gyeonji.site_rule(other).is_empty() and not Gyeonji.can_equip("solgae_bend", other, Vector3.ZERO),
		"another place never yields gyeonji sites")
	check(Gyeonji.site_rule(null).is_empty() and not Gyeonji.can_equip(Gyeonji.PLACE, null, Vector3.ZERO), "no world means no sites")


# --- 어종과 박자, 때와 날씨 --------------------------------------------------------

func species_and_tempo() -> void:
	var allowed := ["nipponocypris_koreanus", "dolgogi", "rhynchocypris_oxycephala", "shiri", "geumgangmochi"]
	var weights: Array = Gyeonji.bite_weights(catalog)
	var nonzero := 0
	for i in weights.size():
		var id := str(catalog[i].get("species_id", ""))
		if float(weights[i]) > 0.0:
			nonzero += 1
			check(id in allowed, "only gyeonji kinds have weight (%s)" % id)
	check(nonzero == 5, "five kinds take the gyeonji")
	for id in ["yeolmogeo", "eoreumchi", "sancheoneo", "kkeokji", "tunggari", "miyugi"]:
		var row := _row_of(id)
		check(row >= 0 and float(weights[row]) == 0.0, "%s does not take the gyeonji" % id)
	var base := {}
	var base_total := 0.0
	for i in weights.size():
		if float(weights[i]) > 0.0:
			base[str(catalog[i].species_id)] = float(weights[i])
			base_total += float(weights[i])
	check(is_equal_approx(float(base.nipponocypris_koreanus) / base_total, 4.0 / 12.0)
		and is_equal_approx(float(base.dolgogi) / base_total, 4.0 / 12.0)
		and is_equal_approx(float(base.rhynchocypris_oxycephala) / base_total, 2.0 / 12.0)
		and is_equal_approx(float(base.shiri) / base_total, 1.0 / 12.0)
		and is_equal_approx(float(base.geumgangmochi) / base_total, 1.0 / 12.0),
		"base shares are chamjonggae/dolgogi 1/3 each, rhynchocypris 1/6, shiri/geumgangmochi 1/12")
	var fast: Dictionary = _shares("fast")
	var right: Dictionary = _shares("right")
	check(float(fast.nipponocypris_koreanus) > .4 and float(fast.rhynchocypris_oxycephala) > .2
		and float(fast.dolgogi) < .2, "fast tempo lifts chamjonggae and rhynchocypris: %s" % str(fast))
	check(float(right.dolgogi) > .4 and float(right.dolgogi) > float(right.nipponocypris_koreanus)
		and float(right.nipponocypris_koreanus) > float(right.rhynchocypris_oxycephala),
		"right tempo lifts dolgogi at the bottom: %s" % str(right))
	check(float(right.shiri) < .12 and float(right.geumgangmochi) < .12 and float(fast.shiri) < .06,
		"shiri and geumgangmochi stay rare")
	check(Gyeonji.species_odds(catalog, "slow").is_empty() and Gyeonji.species_odds(catalog, "").is_empty(), "a slow or unknown tempo has no odds")
	# BiteModel.odds를 그대로 쓰는지: 같은 인자로 직접 부른 값과 같다.
	var direct: Array = preload("res://scripts/fishing/BiteModel.gd").odds(catalog, weights, Gyeonji.BAIT, {"tempo": "right"}, Gyeonji.traits())
	var own: Array = Gyeonji.species_odds(catalog, "right")
	var same := direct.size() == own.size()
	if same:
		for i in own.size():
			if not is_equal_approx(float(direct[i]), float(own[i])): same = false
	check(same, "odds are the existing BiteModel's own")
	# 물고기 정하기: 같은 값이면 늘 같고, 다섯 중 하나다.
	var a: Dictionary = Gyeonji.roll_fish("site:a", 0, 3, "right", catalog)
	var b: Dictionary = Gyeonji.roll_fish("site:a", 0, 3, "right", catalog)
	check(not a.is_empty() and str(a) == str(b) and str(a.species) in allowed, "same roll gives the same fish")
	check(int(a.row) == _row_of(str(a.species)) and float(a.cm) > 0.0 and is_equal_approx(float(a.cm), snappedf(float(a.cm), 0.1))
		and int(a.seed) > 0 and str(a.tempo) == "right", "fish has row, 0.1 cm length, look seed and tempo")
	check(Gyeonji.roll_fish("site:a", 0, 3, "slow", catalog).is_empty(), "no fish on a slow tempo")
	# 때와 날씨: 낮 > 해 질 녘 > 새벽 > 밤, 맑음 > 비.
	check(Gyeonji.activity("day", "clear") > Gyeonji.activity("dusk", "clear")
		and Gyeonji.activity("dusk", "clear") > Gyeonji.activity("dawn", "clear")
		and Gyeonji.activity("dawn", "clear") > Gyeonji.activity("night", "clear"), "day and afternoon are best, cold dawn is sparse")
	check(Gyeonji.activity("day", "clear") > Gyeonji.activity("day", "rain")
		and Gyeonji.activity("day", "rain") < Gyeonji.activity("day", "fog")
		and Gyeonji.activity("day", "fog") < Gyeonji.activity("day", "clear"), "rain-swollen water bites less")
	var day_mean := _mean_beats("day")
	var dawn_mean := _mean_beats("dawn")
	var rain_mean := _mean_beats("rain")
	var ground_mean := _mean_beats("ground")
	check(day_mean < dawn_mean * 0.9, "day comes to a bite with fewer beats than dawn: %.2f vs %.2f" % [day_mean, dawn_mean])
	check(rain_mean > day_mean * 1.15, "rain waits longer than clear: %.2f vs %.2f" % [rain_mean, day_mean])
	check(ground_mean < day_mean and ground_mean > day_mean * 0.85, "a handful of groundbait shortens the wait a little: %.2f vs %.2f" % [ground_mean, day_mean])
	# 밑밥은 기존 Groundbait 방식 그대로다.
	var g := _session("ground")
	check(is_equal_approx(g.ground.gathered(g.ground_at), 0.0), "no chum before it is thrown")
	g.rebait(true)
	check(g.ground.gathered(g.ground_at) > 0.15 and g.ground.gathered(g.ground_at) < 0.3, "one handful feeds the spot")
	g.ground.tick(300.0)
	check(g.ground.gathered(g.ground_at) > 0.05 and g.ground.gathered(g.ground_at) < 0.15, "half gone after five minutes")
	check(Gyeonji.bite_chance(1.0, 0.5, "day", "clear") > Gyeonji.bite_chance(1.0, 0.0, "day", "clear")
		and Gyeonji.bite_chance(0.2, 0.0, "day", "clear") < Gyeonji.bite_chance(1.0, 0.0, "day", "clear"), "chum and a fresh spot raise the chance")


func _shares(style: String) -> Dictionary:
	var odds: Array = Gyeonji.species_odds(catalog, style)
	var total := 0.0
	for w: Variant in odds: total += float(w)
	var out := {}
	for i in odds.size():
		if float(odds[i]) > 0.0:
			out[str(catalog[i].species_id)] = float(odds[i]) / total
	return out


# --- 입질 거리·10 m·걸림·챔질 --------------------------------------------------------

func bites_and_strikes() -> void:
	var caps_ok := true
	var main := 0
	for k in 500:
		var cap := Gyeonji.bite_cap("cap:%d" % k, 0)
		if cap < 4.99 or cap > 10.0 + 0.0001 or not is_equal_approx(cap, snappedf(cap, 0.1)): caps_ok = false
		if cap <= 8.0 + 0.0001: main += 1
	check(caps_ok, "bite caps are 5-10 m to 0.1 m")
	check(main >= 400 and main <= 450, "about 85%% of bite caps are 5-8 m: %d of 500" % main)
	var lines: Array = []
	var in_range := true
	var within_eight := 0
	for k in 200:
		var g := _session("dist:%d" % k)
		var got: Array = _beats_to_bite(g)
		var at := float(got[1])
		lines.append(at)
		if at < 5.0 - 0.0001 or at > 10.0 + 0.0001: in_range = false
		if at <= 8.0 + 0.0001: within_eight += 1
	lines.sort()
	check(in_range, "every bite came between 5 and 10 m")
	check(within_eight >= 160, "most bites came by 8 m: %d of 200" % within_eight)
	check(float(lines[lines.size() / 2]) >= 5.0 and float(lines[lines.size() / 2]) <= 8.0, "the usual bite is 5-8 m (median %.1f)" % float(lines[lines.size() / 2]))
	# 한 박자는 0.35~0.50 m씩, 10 m를 넘지 않는다.
	var g2 := _session("limit", 0.4)
	g2.line_m = 9.8
	g2.bite_cap_m = 10.0
	g2.freshness = 0.1
	var at_most := 10.0
	var event := g2.beat(Gyeonji.water_period(0.4) * 1.1)
	check(str(event.kind) == "bite" and is_equal_approx(float(event.line_m), 10.0) and g2.line_m <= at_most,
		"the last beat stops at the 10 m line: %.2f" % g2.line_m)
	g2 = _session("limit2", 0.4)
	g2.bite_cap_m = 10.0
	var total := 0.0
	for k in 40:
		var e := g2.beat(Gyeonji.water_period(0.4) * 1.1)
		var gain := float(e.get("gain", 0.0))
		if gain > 0.0:
			check(gain >= 0.35 - 0.0001 and gain <= 0.50 + 0.0001 and g2.line_m <= 10.0 + 0.0001, "beat %d gains %.2f m" % [k, gain])
			total += gain
		if str(e.kind) == "bite": break
	check(total > 0.0 and g2.line_m <= 10.0001, "no beat pays past 10 m")
	# 너무 느리면 바닥에 걸린다: 줄이 늘지 않고, 풀면 4 m부터 다시.
	var g3 := _session("snag", 0.5)
	var slow := Gyeonji.water_period(0.5) * 1.5
	var fresh_before := g3.freshness
	var ev := g3.beat(slow)
	check(str(ev.kind) == "snag" and g3.phase == "snag" and is_equal_approx(g3.line_m, Gyeonji.START_LINE)
		and g3.freshness < fresh_before, "too slow snags the bottom without paying line")
	check(str(g3.beat(1.0).kind) == "snag", "a snagged rig stays snagged")
	var visit_before := g3.visit
	g3.free_snag()
	check(g3.phase == "sweep" and is_equal_approx(g3.line_m, Gyeonji.START_LINE) and g3.visit == visit_before + 1, "freeing it starts a fresh drift")
	var fast_ev := _session("fast", 0.5).beat(Gyeonji.water_period(0.5) * 0.8)
	check(str(fast_ev.kind) == "fast" and float(fast_ev.gain) >= 0.35, "a fast beat pays line")
	# 입질과 챔질: 제때 누르면 걸리고, 늦으면 놓친다.
	var g4 := _session("strike")
	var beat_period := Gyeonji.water_period(0.47) * 1.1
	var guard := 0
	while g4.phase == "sweep" and guard < 80:
		g4.beat(beat_period)
		guard += 1
	check(g4.phase == "bite" and not g4.fish.is_empty(), "a beat brings a bite")
	check(_session("early").strike().is_empty(), "nothing to strike without a bite")
	g4.tick(0.2)
	var hooked := g4.strike()
	check(not hooked.is_empty() and g4.phase == "fight" and str(hooked.species) in ["nipponocypris_koreanus", "dolgogi", "rhynchocypris_oxycephala", "shiri", "geumgangmochi"],
		"striking inside 0.75 s hooks the fish: %s %.1f cm" % [str(hooked.get("species", "")), float(hooked.get("cm", 0.0))])
	check(not g4.fight_state.is_empty() and float(g4.fight_state.get("distance", 0.0)) == Gyeonji.FIGHT_UNITS, "the fight begins with the existing FightModel state")
	var g5 := _session("late")
	guard = 0
	while g5.phase == "sweep" and guard < 80:
		g5.beat(beat_period)
		guard += 1
	var fresh5 := g5.freshness
	g5.tick(Gyeonji.STRIKE_S + 0.05)
	check(g5.phase == "sweep" and g5.fish.is_empty() and g5.strike().is_empty() and g5.freshness < fresh5,
		"waiting past the window misses the fish and the spot is a little more wary")
	check(g5.strike().is_empty(), "no strike after the bite has gone")


# --- 힘겨루기: 기존 식, 세우면 터지고 눕히면 줄이 나간다 -------------------------------

func _fight_fish(id: String, cm: float, policy: String, seed_value: int, rod_up := true, wind := true) -> Array:
	var row := _row_of(id)
	seed(seed_value)
	var g := _session("fight")
	g.phase = "fight"
	g.line_m = 6.5
	g._start_fight({"row": row, "species": id, "cm": cm, "seed": 5})
	var start_m := float(g.fight_state.distance) * g.fight_per_unit
	var max_m := start_m
	var t := 0.0
	var easing := false
	while t < 120.0 and g.phase == "fight":
		var tension := float(g.fight_state.get("tension", 0.0))
		var up := rod_up
		var wind_now := wind
		if policy == "ease":
			# 대가 휘면(장력이 높으면) 설장을 놓고, 멈추면 감고 대를 든다.
			wind_now = tension < 78.0
			up = tension < 50.0
		elif policy == "free":
			wind_now = false
			up = false
		g.fight_step(DT, up, wind_now)
		max_m = maxf(max_m, float(g.fight_state.distance) * g.fight_per_unit)
		t += DT
		if str(g.fight_state.get("result", "")) != "":
			break
	return [str(g.fight_state.get("result", "")), t, max_m - start_m, g.freshness]


func fights() -> void:
	for id in ["dolgogi", "nipponocypris_koreanus"]:
		for cm in [15.0, 20.0]:
			var times: Array = []
			var landed := 0
			for k in 4:
				var one := _fight_fish(id, cm, "ease", 200 + k)
				if str(one[0]) == "caught": landed += 1
				times.append(float(one[1]))
			check(landed == 4, "%s %.0f cm comes in when the reel gives on a bent rod: %s" % [id, cm, str(times)])
			check(times.min() >= 3.0 and times.max() <= 60.0, "%s %.0f cm takes seconds to tens of seconds: %.1f-%.1f s" % [id, cm, times.min(), times.max()])
		var held := _fight_fish(id, 18.0, "held", 301, true, true)
		check(str(held[0]) == "line_break" and float(held[1]) > 2.0 and float(held[1]) < 10.0, "%s breaks the line when held up: %.1f s" % [id, float(held[1])])
		var low := _fight_fish(id, 18.0, "free", 302, false, false)
		check(float(low[2]) > 1.0, "%s takes line when the rod is laid down: +%.2f m" % [id, float(low[2])])
	var small := _fight_fish("dolgogi", 10.0, "ease", 402)
	check(str(small[0]) == "caught" and float(small[1]) >= 5.0 and float(small[1]) <= 8.0,
		"a 10 cm fish comes in in 5-8 s: %.1f s" % float(small[1]))
	var big := _fight_fish("nipponocypris_koreanus", 20.0, "ease", 403)
	check(str(big[0]) == "caught" and float(big[1]) >= 12.0 and float(big[1]) <= 16.0,
		"a 20 cm fish comes in in 12-16 s: %.1f s" % float(big[1]))
	var taken := _fight_fish("dolgogi", 18.0, "ease", 401)
	check(float(taken[3]) < 1.0, "a landed fish wears the spot's freshness")
	var idle_fight := _session("idle")
	check(idle_fight.fight_step(DT, true, true) == "" and idle_fight.fight_step(NAN, true, true) == "", "no fight step without a fight or time")


# --- 모델이 없을 때와 다른 흐름 ----------------------------------------------------

func models_and_blocks() -> void:
	check(ResourceLoader.exists(Gyeonji.ROD_SCENE, "PackedScene") and ResourceLoader.exists(Gyeonji.TACKLE_SCENE, "PackedScene"),
		"the delivered rod and tackle scenes are at their paths")
	check(Gyeonji.models_ready(), "models are ready when both files are there")
	Gyeonji.models_override = 0
	check(not Gyeonji.models_ready() and not Gyeonji.can_equip(Gyeonji.PLACE, OtherPlace.new(), Vector3.ZERO), "without the models the feature is off")
	Gyeonji.models_override = -1
	check(Gyeonji.models_ready(), "and comes back with the files")
	# Angling의 채비 고르기: 허용되지 않은 곳에서는 거부되고, 허용하면 받는다.
	var a := Angling.new()
	check(not a.set_rig("gyeonji") and a.rig == "float", "gyeonji is refused without a place that allows it")
	a.rig_allowed = func(id: String) -> bool: return id == "gyeonji"
	check(a.set_rig("gyeonji") and a.rig == "gyeonji", "and accepted where it is allowed")
	check(not a.set_rig("lure") or a.rig == "lure", "other rigs still work")
	a.free()


# --- 모델 장착 인터페이스 -----------------------------------------------------------

func model_interface() -> void:
	var rod: Node3D = load(Gyeonji.ROD_SCENE).instantiate()
	root.add_child(rod)
	for name in ["grip", "spool", "spool/line_exit", "tip", "BodyL0", "BodyL1", "spool/WindingL0", "spool/WindingL1"]:
		check(rod.get_node_or_null(name) != null, "rod has %s" % name)
	check(rod.has_method("set_bend") and rod.has_method("set_spool_angle"), "rod moves only through set_bend and set_spool_angle")
	check(Gyeonji.ROD_CM >= 65.0 and Gyeonji.ROD_CM <= 70.0 and absf(rod.REST_TIP.y - 0.615) < 0.002,
		"rod is 68 cm with its ring centre near 0.615 m")
	var exit_local: Vector3 = (rod.get_node("spool/line_exit") as Node3D).position
	check(exit_local.distance_to(Vector3(0.0323753, 0.0592, 0.0007556)) < 0.001, "line exits at the spool's real line_exit")
	var rest_tip: Vector3 = (rod.get_node("tip") as Node3D).position
	rod.set_bend(0.5, Vector2(0.0, 1.0))
	var bent_tip: Vector3 = (rod.get_node("tip") as Node3D).position
	check(bent_tip.distance_to(rest_tip) > 0.05 and bent_tip.y < rest_tip.y, "set_bend bends the tip in the same arc as the shader")
	rod.set_bend(0.0)
	check((rod.get_node("tip") as Node3D).position.distance_to(rest_tip) < 0.0001, "zero bend rests the tip again")
	rod.set_spool_angle(PI)
	check(is_equal_approx((rod.get_node("spool") as Node3D).rotation.y, PI) and is_equal_approx((rod.get_node("spool/line_exit") as Node3D).position.x, exit_local.x),
		"a half turn of the spool leaves the grip and tip still")
	rod.queue_free()
	var tackle: Node3D = load(Gyeonji.TACKLE_SCENE).instantiate()
	root.add_child(tackle)
	for name in ["leader_in", "tube_out", "line_span", "hook", "hook/hook_tip", "SleeveL0", "SleeveL1", "line_span/MainlineL0", "line_span/MainlineL1", "hook/HookMetalL0", "hook/HookMetalL1"]:
		check(tackle.get_node_or_null(name) != null, "tackle has %s" % name)
	check((tackle.get_node("leader_in") as Node3D).position.length() < 0.0001
		and (tackle.get_node("tube_out") as Node3D).position.distance_to(Vector3(0, -0.08, 0)) < 0.001
		and (tackle.get_node("hook") as Node3D).position.distance_to(Vector3(0, -0.83, 0)) < 0.001
		and (tackle.get_node("hook/hook_tip") as Node3D).position.distance_to(Vector3(0.0046, -0.00682, 0)) < 0.0005,
		"rig markers are leader_in, 8 cm tube, 83 cm hook, hook tip as specified")
	tackle.queue_free()


# --- 지도(스캔 배치)의 자리와 실제 Walker -------------------------------------------

func _scanned_map() -> Node3D:
	var m: Node3D = MapCatalog.create("mist_valley")
	# 플레이어가 만나는 스캔 배치. 머리 없는 시험에는 스캔이 없어 먼 산 배경만
	# 뺀 같은 look을 쓴다: 강바닥·기슭 돌·나무 배치는 플레이어와 같다.
	var look: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://maps/photoreal/mist_valley.json"))
	(look["dress"] as Dictionary).erase("hills")
	m.look = look
	m.scanned = true
	return m


func _press_w(down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = KEY_W
	e.keycode = KEY_W
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func map_and_walker() -> void:
	var m: Node3D = _scanned_map()
	root.add_child(m)
	await process_frame
	await physics_frame
	check(m.wade == MistValley.WADE and m.wade > 0.55 and m.wade < 0.75, "the valley lets the angler wade knee-deep but not into the pool (%.2f m)" % m.wade)
	check(m._construction_rng.state == GOLDEN_RNG_STATE, "building the valley still consumes the same random numbers: %d" % m._construction_rng.state)
	check(-m.height(m.cx(-10.0), -10.0) > 2.0 and m.wade < 1.0, "the deep pool is deeper than the wade limit")
	# 물살은 물결 셰이더의 벌과 같다.
	var flow: Vector2 = m.current_at(m.cx(50.0), 50.0)
	check(flow.y > 0.5 and flow.x > -0.5 and flow.length() > 0.8, "current_at gives the downstream flow (%.2f m/s)" % flow.length())
	var sites: Array = Gyeonji.site_rule(m)
	var again: Array = Gyeonji.site_rule(m)
	check(sites.size() == SITE_KEYS.size() and str(sites) == str(again), "the rule finds the same %d sites twice" % sites.size())
	var keys: Array = sites.map(func(s: Dictionary) -> String: return str(s.key))
	check(keys == SITE_KEYS, "the sites on the scanned valley are where they were: %s" % str(keys))
	var riffles: Array = m.riffle_centres()
	var tail: Vector2 = m.riffle_tail()
	check(riffles.size() == 4 and tail.x > 0.0 and tail.y <= 4.0, "the valley names its four riffles and their lower ends: %s %s" % [str(riffles), str(tail)])
	for s: Dictionary in sites:
		var z := float(s.z)
		var on_tail := false
		for r: Variant in riffles:
			if z >= float(r) + tail.x - 0.0001 and z <= float(r) + tail.y + 0.0001:
				on_tail = true
				break
		check(on_tail, "%s stands on the lower end of a drawn riffle (z=%.1f)" % [str(s.key), z])
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261226
	var before := [rng.randf(), rng.randf()]
	check(str(sites) == str(Gyeonji.sites(m)) and str(Gyeonji.sites(m)) == str(sites), "the map caches the same sites")
	Gyeonji._site_cache(m)
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 20261226
	check(before == [rng2.randf(), rng2.randf()] and m._construction_rng.state == GOLDEN_RNG_STATE, "finding sites draws from neither random stream")
	var stand_ok := true
	var bank_ok := true
	for s: Dictionary in sites:
		var at: Vector2 = Vector2(float(s.x), float(s.z))
		var depth := -float(m.height(at.x, at.y))
		var speed := (s.flow as Vector2).length()
		var way := (s.flow as Vector2) / maxf(speed, 0.001)
		var d_down := -float(m.height(at.x + way.x * 2.0, at.y + way.y * 2.0))
		var d_up := -float(m.height(at.x - way.x * 2.0, at.y - way.y * 2.0))
		check(is_equal_approx(depth, float(s.depth)) and depth >= Gyeonji.SITE_DEPTH.x - 0.0001 and depth <= Gyeonji.SITE_DEPTH.y + 0.0001,
			"%s stands in 0.25-0.55 m (%.2f)" % [s.key, depth])
		check(speed >= Gyeonji.SITE_FLOW.x - 0.0001 and speed <= Gyeonji.SITE_FLOW.y + 0.0001, "%s has riffle flow, not white water (%.2f m/s)" % [s.key, speed])
		check(d_down >= depth + Gyeonji.SITE_DEEPEN_M - 0.0001 and d_down - d_up >= Gyeonji.SITE_SLOPE_M - 0.0001,
			"%s lies at a riffle's end where the water deepens: %.2f -> %.2f m" % [s.key, depth, d_down])
		var face := _face_of(s)
		check(not m.site_blocked(at.x, at.y) and Gyeonji.bank_path_clear(m, at.x, at.y, -face),
			"%s has clear water and a way in from the bank" % s.key)
		check((s.stand as Vector3).distance_to(Vector3(at.x, m.height(at.x, at.y), at.y)) < 0.01, "%s stands on the ground height" % s.key)
		var ahead := -float(m.height(at.x + face.x * 1.5, at.y + face.y * 1.5))
		var behind := -float(m.height(at.x - face.x * 1.5, at.y - face.y * 1.5))
		check(ahead > behind, "%s faces the deeper side across the current" % s.key)
		check(at.length() <= m.walk_radius - 1.0 and float(s.deepen) > 0.0, "%s is inside the walk boundary" % s.key)
		if depth < 0.25 - 0.01 or depth > 0.55 + 0.01 or speed < 0.40 - 0.01 or speed > 0.55 + 0.01: stand_ok = false
	check(stand_ok and bank_ok, "every site meets the depth and flow bands")
	for i in sites.size():
		for j in range(i + 1, sites.size()):
			check(Vector2(float(sites[i].x), float(sites[i].z)).distance_to(Vector2(float(sites[j].x), float(sites[j].z))) >= Gyeonji.SITE_GAP_M - 0.001,
				"sites %s and %s keep 10 m apart" % [str(sites[i].key), str(sites[j].key)])
	# 실제 Walker가 기슭에서 걸어 들어가 선다.
	var man: CharacterBody3D = Walker.new()
	root.add_child(man)
	await process_frame
	man.bound = m.walk_radius
	man.wade = m.wade
	man.set_physics_process(false)
	man.set_process(false)
	await physics_frame
	var reached := 0
	for s: Dictionary in sites:
		var stand: Vector3 = s.stand
		var flow_dir := (s.flow as Vector2).normalized()
		var across := Vector2(-flow_dir.y, flow_dir.x)
		var bank := Vector2.INF
		for side in [1.0, -1.0]:
			for k in range(1, 14):
				var at: Vector2 = Vector2(stand.x, stand.z) + across * side * float(k) * 0.5
				if m.shore(at.x, at.y) >= 0.3 and m.height(at.x, at.y) >= 0.0 and not m.site_blocked(at.x, at.y):
					bank = at
					break
			if bank != Vector2.INF: break
		check(bank != Vector2.INF, "%s has a dry bank footing beside it" % s.key)
		if bank == Vector2.INF: continue
		man.clear_walk_recovery()
		man.position = Vector3(bank.x, m.drawn_height(bank.x, bank.y) + 0.06, bank.y)
		man.velocity = Vector3.ZERO
		for i in 10:
			man.step(DT, false)
			await physics_frame
		_press_w(true)
		var there := false
		for i in 700:
			var d := Vector2(stand.x, stand.z) - Vector2(man.position.x, man.position.z)
			if d.length() < 0.28:
				there = true
				break
			man.rotation.y = atan2(-d.x, -d.y)
			man.step(DT, true)
			await physics_frame
		_press_w(false)
		var feet := float(m.height(man.position.x, man.position.z))
		check(there and man.is_on_floor() and Vector2(man.position.x - stand.x, man.position.z - stand.z).length() < 0.45,
			"the real Walker walks into the riffle and stands at %s (%.2f, %.2f)" % [s.key, man.position.x, man.position.z])
		check(man.position.y <= -0.08 and man.position.y >= -m.wade - 0.06, "%s stands in ankle-to-knee water (feet %.2f m)" % [s.key, man.position.y])
		if there: reached += 1
	check(reached == sites.size(), "all %d riffle sites can be stood in on foot: %d" % [sites.size(), reached])
	# 깊은 소는 건널 수 없다: 맞은편 서쪽 기슭으로 가지 못한다.
	man.clear_walk_recovery()
	man.position = Vector3(14.0, m.drawn_height(14.0, -6.2) + 0.06, -6.2)
	man.velocity = Vector3.ZERO
	for i in 20:
		man.step(DT, false)
		await physics_frame
	_press_w(true)
	var deepest := 0.0
	var min_x := 99.0
	for i in 600:
		var d := Vector2(-1.5, -6.5) - Vector2(man.position.x, man.position.z)
		man.rotation.y = atan2(-d.x, -d.y)
		man.step(DT, true)
		await physics_frame
		deepest = maxf(deepest, -man.position.y if man.position.y < 0.0 else 0.0)
		min_x = minf(min_x, man.position.x)
	_press_w(false)
	check(min_x > 8.0 and Vector2(man.position.x + 1.5, man.position.z + 6.5).length() > 8.0, "the deep pool cannot be crossed: stopped at x %.1f" % min_x)
	check(deepest <= m.wade + 0.12, "never stood deeper than the wade limit at the pool edge (%.2f m)" % deepest)
	# 견지를 켤 수 있는 곳: 자리 발자리 근처. 다른 맵에서는 안 된다.
	var at_site: Vector3 = (sites[0].stand as Vector3) + Vector3(0, 0.05, 0)
	check(Gyeonji.can_equip(Gyeonji.PLACE, m, at_site), "gyeonji can be picked up at a riffle site")
	check(not Gyeonji.can_equip(Gyeonji.PLACE, m, Vector3(40.0, 2.0, 40.0)), "and not far from every riffle site")
	check(not Gyeonji.can_equip("sanbit_reservoir", m, at_site), "and never in another place")
	_press_w(false)
	man.queue_free()
	await process_frame
	m.queue_free()
	await process_frame
	await process_frame


func _face_of(s: Dictionary) -> Vector2:
	var yaw := float(s.yaw)
	return Vector2(-sin(yaw), -cos(yaw))


# --- 레이크 안에서: 고르기·스침질·입질·힘겨루기·낚기 --------------------------------

func _mouse_left(g, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	e.position = Vector2(640, 360)
	e.global_position = e.position
	g._input(e)


func scene_flow() -> void:
	var folder := "user://gyeonji-scene-" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(folder)
	var g = LAKE.instantiate()
	g.save_path = folder.path_join("journal.json")
	g.aquarium_save_path = folder.path_join("tank.json")
	g._shop_profile_dir = folder
	root.add_child(g)
	await process_frame
	await process_frame
	g.menu("play")
	g.pointer.mode = "locked"
	# 스캔 배치 지도를 레이크에 넘겨 travel()이 그것을 쓰게 한다(YoyoTrial과 같은 방법).
	var m: Node3D = _scanned_map()
	g._ahead = m
	g._ahead_id = "mist_valley"
	g._ahead_work = null
	check(g.travel("mist_valley"), "the lake travels to mist_valley with the scanned valley")
	await process_frame
	await physics_frame
	check(g.gv != null and g.gv.sites.size() == SITE_KEYS.size(), "the view carries the rule's %d sites" % SITE_KEYS.size())
	check(g.f.rig == "float", "arriving starts with the ordinary float")
	check(not g.f.set_rig("gyeonji"), "gyeonji cannot be picked at the spawn, away from the riffle")
	var site: Dictionary = g.gv.sites[0]
	g.p.clear_walk_recovery()
	g.p.position = Vector3(site.stand.x, g.w.drawn_height(site.stand.x, site.stand.z) + 0.06, site.stand.z)
	g.p.velocity = Vector3.ZERO
	for i in 16:
		await physics_frame
		g.p.step(DT, false)
	check(Gyeonji.can_equip(Gyeonji.PLACE, g.w, g.p.position), "standing at the riffle allows the settlement")
	check(g.f.set_rig("gyeonji") and g.f.rig == "gyeonji", "the rig flow accepts the gyeonji rod at the riffle")
	for i in 6: await physics_frame
	check(g.gv.active() and g.gv.rod.visible and g.gv.tackle.visible and g.gv._line_node.visible, "the rod, rig and line appear in the angler's hands and the water")
	# 기존 낚싯대의 보이는 메시가 하나라도 되살아나면 실패한다: 오른손만 남아야 한다.
	var spin_seen: Array = []
	var right_hand: Node = g.gear.hands.right
	for node: Node in g.gear.rod.find_children("*", "GeometryInstance3D", true, false):
		if g.gv._hangs_under(node, right_hand) or g.gv._hangs_under(node, g.gv.rod): continue
		if (node as GeometryInstance3D).is_visible_in_tree(): spin_seen.append(str(node.name))
	check(spin_seen.is_empty(), "no mesh of the old spinning rod is visible while the gyeonji rod is held: %s" % str(spin_seen))
	check(g.gv._hangs_under(g.gear.rod.get_node("Handle"), g.gear.rod) and not (g.gear.rod.get_node("Handle") as Node3D).is_visible_in_tree(),
		"the old cork handle, reel seat and butt cap are hidden")
	check(right_hand.is_visible_in_tree() and g.gear.hands.has_method("grip_right"),
		"the right hand stays and closes round the 15 mm gyeonji grip")
	var palm_grip: Vector3 = g.gear.hands.right.global_transform * AnglerHands.GYEONJI_CENTRE
	var rod_grip: Vector3 = g.gv.rod.global_transform * Vector3.ZERO
	check(palm_grip.distance_to(rod_grip) < 0.003, "the gyeonji grip sits in the palm of the hand that held the old rod (%.3f m)" % palm_grip.distance_to(rod_grip))
	# 견지대 손잡이 축과 세 손가락 끝마디의 거리(반지름 0.75 cm + 1.2 cm 안).
	var hand_sk: Skeleton3D = g.gear.hands.right.skeleton
	var handle_origin: Vector3 = g.gv.rod.global_position
	var handle_axis: Vector3 = g.gv.rod.global_basis.y.normalized()
	var finger_out := ""
	for fname in ["Middle", "Ring", "Little"]:
		var bone_i := hand_sk.find_bone("%s_Distal_R" % fname)
		var tip_world: Vector3 = hand_sk.to_global(hand_sk.get_bone_global_pose(bone_i).origin)
		var rel := tip_world - handle_origin
		var axis_dist := (rel - handle_axis * rel.dot(handle_axis)).length()
		if axis_dist > GyeonjiView.HANDLE_RADIUS + 0.012:
			finger_out += "%s=%.3f " % [fname, axis_dist]
	check(finger_out == "", "middle, ring and little finger ends close round the handle axis (<= 0.0195 m): %s" % finger_out)
	var wrist_bend := _wrist_bend(g)
	check(wrist_bend <= 25.0, "the wrist bends at most 25 degrees between hand and forearm (%.1f)" % wrist_bend)
	var sleeve_gap := _sleeve_to_knuckle(g)
	check(sleeve_gap >= 0.07, "the sleeve ends at least 7 cm behind the middle knuckle (%.3f m)" % sleeve_gap)
	check(not g.bail_control.visible, "the spinning-reel icon is gone while the gyeonji rod is held")
	check(g.gv.rod.get_parent() == g.gear.rod and g.gv.rod.position.distance_to(Vector3(0, 0, AnglerHands.GRIP_AT)) < 0.001,
		"the gyeonji rod is mounted at the rod's grip")
	check(not (g.gv.tackle.get_node("line_span") as Node3D).visible, "the static sample line_span is hidden")
	# 줄: 기존 줄 재질·굵기, 물 위는 수면에서 끝나고 물속은 따로 흐린다.
	check(g.gv._line_mat == g.w.material("e5d2a6"), "the line uses the map's existing fishing-line material")
	check(is_zero_approx(g.gv._entry_pos.y) and g.gv._line_node.visible and g.gv._under_node.visible, "the bright line ends at the water surface and the dim line continues below it")
	var above_y := 99.0
	var under_y := -99.0
	var verts: PackedVector3Array = g.gv._line_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for v: Vector3 in verts: above_y = minf(above_y, v.y)
	verts = g.gv._under_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for v: Vector3 in verts: under_y = maxf(under_y, v.y)
	check(above_y > -0.01 and under_y < 0.01, "above-water line vertices stop at the surface (%.3f) and underwater ones stay below (%.3f)" % [above_y, under_y])
	var above_mat: Material = g.gv._line_node.material_override
	check(g.gv._under_mat.albedo_color.v < (above_mat as StandardMaterial3D).albedo_color.v if above_mat is StandardMaterial3D else true,
		"the underwater part is drawn darker than the line above the water")
	check(g._helm_key_spec() == [[["icon:mouse_left"]]], "the existing key guide row shows only the mouse key: %s" % str(g._helm_key_spec()))
	# LOD: 자동 전환을 끄고 같은 5 m 기준점 거리로 한꺼번에 바꾼다.
	var ranged := true
	for one in g.gv._rod_l0 + g.gv._rod_l1 + g.gv._tackle_l0 + g.gv._tackle_l1:
		if not is_zero_approx((one as MeshInstance3D).visibility_range_end): ranged = false
	check(ranged and is_equal_approx(g.gv.LOD_M, 5.0), "built-in 5 m LOD ranges are replaced by the view's 5 m rule")
	var only_one := true
	for one in g.gv._rod_l0: if not (one as MeshInstance3D).is_visible_in_tree(): only_one = false
	for one in g.gv._rod_l1: if (one as MeshInstance3D).is_visible_in_tree(): only_one = false
	for one in g.gv._tackle_l0: if not (one as MeshInstance3D).is_visible_in_tree(): only_one = false
	for one in g.gv._tackle_l1: if (one as MeshInstance3D).is_visible_in_tree(): only_one = false
	check(only_one, "exactly one LOD of the rod and of the rig is drawn, chosen together at the same rule")
	# 채비는 물속에 있고 줄은 풀리지 않았다: leader·hook이 수면 아래, 바닥 위.
	check(g.gv._leader_pos.y < -0.03 and g.gv._hook_pos.y < -0.03, "the rig hangs under the water (%.2f, %.2f)" % [g.gv._leader_pos.y, g.gv._hook_pos.y])
	check(g.gv._hook_pos.y > float(g.w.height(g.gv._hook_pos.x, g.gv._hook_pos.z)) + 0.01
		and g.gv._leader_pos.y > float(g.w.height(g.gv._leader_pos.x, g.gv._leader_pos.z)) + 0.01, "and neither leader nor hook goes through the bed")
	check(g.gv._trace.size() > 8 and g.gv._trace_d[g.gv._trace_d.size() - 1] > Gyeonji.START_LINE, "the bait's flow path reaches beyond the 4 m starting line")
	# 자리를 벗어나면 견지대를 놓친다.
	g.p.position = Vector3(40.0, 2.0, 40.0)
	g.p.velocity = Vector3.ZERO
	for i in 4: await physics_frame
	check(not g.gv.active() and g.f.rig == "float", "stepping out of the riffle puts the gyeonji rod away and restores the float")
	await physics_frame
	check(g.gear.rod.get_node("Handle").is_visible_in_tree() and g.gear.reel.is_visible_in_tree() and g.bail_control.visible,
		"stepping out restores the old spinning rod, its handle and the reel icon")
	# 다시 자리에 서서 마우스로 스침질·입질·챔질·힘겨루기·낚기까지.
	g.p.clear_walk_recovery()
	g.p.position = Vector3(site.stand.x, g.w.drawn_height(site.stand.x, site.stand.z) + 0.06, site.stand.z)
	g.p.velocity = Vector3.ZERO
	for i in 16:
		await physics_frame
		g.p.step(DT, false)
	check(g.f.set_rig("gyeonji"), "the rod can be taken again at the site")
	for i in 6: await physics_frame
	check(g.gv.active(), "the view turns on again")
	var beat_hold: float = clampf(Gyeonji.water_period(float(site.speed)) * 1.08, 0.6, 2.8)
	var beat_frames := int(beat_hold / DT)
	var guard := 0
	var drift_bad := 0
	var drift_frames := 0
	while g.gv.session.phase == "sweep" and guard < 12:
		_mouse_left(g, true)
		check(g.gv._held, "mouse down starts the upstream pull (%d)" % guard)
		for i in beat_frames:
			await physics_frame
			if _drift_order_bad(g): drift_bad += 1
			drift_frames += 1
		_mouse_left(g, false)
		check(not g.gv._held, "mouse up lowers the rod and pays out (%d)" % guard)
		await physics_frame
		if _drift_order_bad(g): drift_bad += 1
		drift_frames += 1
		guard += 1
		if g.gv.session.phase == "bite": break
	check(drift_bad == 0 and drift_frames > 30, "while drifting, the tube never sits upstream of the line and the hook stays downstream of the tube (%d bad of %d)" % [drift_bad, drift_frames])
	check(guard >= 1 and guard <= 10, "a bite arrives within ten beats: %d" % guard)
	check(g.gv.session.phase == "bite" and not g.gv.session.fish.is_empty(), "the bite takes the rod tip")
	var hooked: Dictionary = g.gv.session.fish.duplicate()
	_mouse_left(g, true)
	await physics_frame
	check(g.gv.session.phase == "fight" and g.gv.session.fish == hooked, "clicking on the bite sets the hook: %s %.1f cm" % [str(hooked.get("species", "")), float(hooked.get("cm", 0.0))])
	_mouse_left(g, false)
	var frames := 0
	var fish_far_hidden := true
	var saw_fish_near := false
	var fish_moved := false
	var first_fish_pos := Vector3.INF
	var min_angle := 180.0
	var min_tip_mouth := 99.0
	var fight_bad_order := 0
	var line_dev := 0.0
	var tail_samples: Array = []
	while g.gv.session.phase == "fight" and frames < 4000:
		var tension := float(g.gv.session.fight_state.get("tension", 0.0))
		var wind := tension < 78.0
		if wind and not g.gv._wind: _mouse_left(g, true)
		elif not wind and g.gv._wind: _mouse_left(g, false)
		g.gv.set_lift(tension < 50.0)
		await physics_frame
		frames += 1
		# 대 끝 - leader_in - hook 각과 거리, leader_in->tube_out->hook 순서.
		if g.gv.session == null or g.gv.session.phase != "fight":
			break
		var tip_w: Vector3 = (g.gv.rod.get_node("tip") as Node3D).global_position
		var leader_w: Vector3 = (g.gv.tackle.get_node("leader_in") as Node3D).global_position
		var tube_w: Vector3 = (g.gv.tackle.get_node("tube_out") as Node3D).global_position
		var hook_w: Vector3 = (g.gv.tackle.get_node("hook") as Node3D).global_position
		var va := (tip_w - leader_w).normalized()
		var vb := (hook_w - leader_w).normalized()
		var angle := rad_to_deg(acos(clampf(va.dot(vb), -1.0, 1.0)))
		min_angle = minf(min_angle, angle)
		min_tip_mouth = minf(min_tip_mouth, tip_w.distance_to(hook_w))
		var along_fight := (hook_w - leader_w).normalized()
		if (tube_w - leader_w).dot(along_fight) < 0.075 or (hook_w - tube_w).dot(along_fight) < 0.74:
			fight_bad_order += 1
		# 실제로 그린 물속 줄 꼭짓점도 tip-hook 직선 위에 있어야 한다(꺾임 방지).
		if g.gv._under_mesh.get_surface_count() > 0:
			var uverts: PackedVector3Array = g.gv._under_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var line_dir := (hook_w - tip_w).normalized()
			for v: Vector3 in uverts:
				var rel := v - tip_w
				line_dev = maxf(line_dev, (rel - line_dir * rel.dot(line_dir)).length())
		var live_m: float = float(g.gv.session.fight_state.get("distance", 0.0)) * float(g.gv.session.fight_per_unit)
		if g.gv.held_fish_visible() and g.gv._fish_model != null:
			var eye_cam: Camera3D = g.p.eye
			tail_samples.append([frames, _screen_frac(eye_cam, g.gv._fish_model.global_position),
				eye_cam.global_position.distance_to(g.gv._hook_pos), _screen_frac(eye_cam, g.gv._hook_pos)])
		if live_m > GyeonjiView.FISH_SHOW_M + 0.15 and g.gv.held_fish_visible(): fish_far_hidden = false
		if live_m <= GyeonjiView.FISH_SHOW_M and g.gv.session.phase == "fight":
			if g.gv.held_fish_visible():
				saw_fish_near = true
				if first_fish_pos == Vector3.INF: first_fish_pos = g.gv._fish_model.global_position
				elif g.gv._fish_model.global_position.distance_to(first_fish_pos) > 0.02: fish_moved = true
	check(min_angle > 170.0, "while fighting the line is straight: tip-leader_in-hook stays above 170 degrees (min %.1f)" % min_angle)
	check(min_tip_mouth > 0.83 and fight_bad_order == 0, "leader_in, tube_out and hook lie in order on that line and the fish lands before it comes nearer than 0.83 m to the tip (min %.2f m, %d bad)" % [min_tip_mouth, fight_bad_order])
	check(line_dev < 0.02, "the drawn line stays on that straight line, not bent at the surface (max %.3f m off)" % line_dev)
	var tail_bad := 0
	var tail_n := 0
	var tail_dist_min := 99.0
	var tail_dist_max := 0.0
	var tail_min := Vector2(9.0, 9.0)
	var tail_max := Vector2(-9.0, -9.0)
	for row: Array in tail_samples:
		if int(row[0]) <= frames - 120: continue
		tail_n += 1
		var sp: Vector2 = row[1]
		tail_min = Vector2(minf(tail_min.x, sp.x), minf(tail_min.y, sp.y))
		tail_max = Vector2(maxf(tail_max.x, sp.x), maxf(tail_max.y, sp.y))
		if sp.x < 0.35 or sp.x > 0.55 or sp.y < 0.60 or sp.y > 0.78: tail_bad += 1
		var mouth_sp: Vector2 = row[3]
		if mouth_sp.x < 0.35 or mouth_sp.x > 0.55 or mouth_sp.y < 0.60 or mouth_sp.y > 0.78: tail_bad += 1
		tail_dist_min = minf(tail_dist_min, float(row[2]))
		tail_dist_max = maxf(tail_dist_max, float(row[2]))
	check(tail_n >= 90 and tail_bad == 0, "during the last 2 s the fish is inside the screen box x 35-55%%, y 60-78%% (%d samples, %d bad, x %.2f-%.2f, y %.2f-%.2f)" % [tail_n, tail_bad, tail_min.x, tail_max.x, tail_min.y, tail_max.y])
	check(tail_n > 0 and tail_dist_min >= 1.4 and tail_dist_max <= 1.8, "in that pull the fish mouth stays 1.4-1.8 m ahead of the eye (%.2f-%.2f m)" % [tail_dist_min, tail_dist_max])
	check(fish_far_hidden, "the hooked fish stays out of sight beyond 3 m")
	check(saw_fish_near and fish_moved, "inside 3 m the hooked fish is shown at the hook and moves with the fight")
	check(frames > 60 and frames < 4000, "the real fight takes seconds to tens of seconds (%d frames)" % frames)
	check(g.gv.session.fight_state.get("result", "") == "caught" and g.screen == "lift", "the landed fish goes to the existing catch result (%s)" % g.screen)
	await process_frame
	check(g._landed_once and not g.pending.is_empty() and int(g.pending.get("id", -1)) == int(hooked.get("row", -2)), "the caught fish is the hooked one: %s" % str(g.pending))
	check(not g.gv.active(), "the rod is put down for the catch result")
	check(not g.gv.held_fish_visible(), "the fight fish is handed over to the existing catch screen")
	g.queue_free()
	await process_frame
	await process_frame
	_remove_tree(folder)
	check(not DirAccess.dir_exists_absolute(folder), "the scene trial folder is removed")


## 손목 굽힘(도): 손등/손목 뒤쪽(+Z) 축과 손목→팔꿈치 뼈 방향의 각.
func _wrist_bend(g) -> float:
	var hand = g.gear.hands.right
	var elbow_local: Vector3 = hand.elbow
	var fore := (elbow_local - AnglerHand.WRIST).normalized()
	return rad_to_deg(acos(clampf(fore.dot(Vector3.BACK), -1.0, 1.0)))


## 소매 끝(손목 쪽 소매 메시 표면)에서 가운뎃손가락 첫 마디(Proximal)까지 최단 거리(m).
## 소매는 뼈 가중치로 구부러지므로 실제 스키닝 위치를 계산한다.
func _sleeve_to_knuckle(g) -> float:
	var hand = g.gear.hands.right
	var sk: Skeleton3D = hand.skeleton
	var sleeve: MeshInstance3D = hand.sleeve
	# 소매는 손가락 뼈(glove)가 아니라 손의 팔 뼈(_arm)로 스키닝된다.
	var arm_sk: Skeleton3D = sleeve.get_node(sleeve.skeleton) as Skeleton3D
	if arm_sk == null: arm_sk = sleeve.get_parent() as Skeleton3D
	var bi := sk.find_bone("Middle_Proximal_R")
	var mcp: Vector3 = sk.to_global(sk.get_bone_global_pose(bi).origin)
	var arrays: Array = sleeve.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones = arrays[Mesh.ARRAY_BONES]
	var weights = arrays[Mesh.ARRAY_WEIGHTS]
	var skin: Skin = sleeve.skin
	var skx: Transform3D = arm_sk.global_transform
	var bpose: Array[Transform3D] = []
	var bbind: Array[Transform3D] = []
	for b in arm_sk.get_bone_count():
		bpose.append(arm_sk.get_bone_global_pose(b))
		bbind.append(skin.get_bind_pose(b) if skin != null and b < skin.get_bind_count() else Transform3D.IDENTITY)
	var nearest := INF
	var stride: int = 4 if bones.size() == verts.size() * 4 else (bones.size() / maxi(1, verts.size()))
	for i in verts.size():
		var v := verts[i]
		var acc := Vector3.ZERO
		for k in mini(4, stride):
			var bi_idx := int(bones[i * stride + k])
			var w := float(weights[i * stride + k])
			if w <= 0.0: continue
			var bone_i := clampi(bi_idx, 0, bpose.size() - 1)
			acc += w * (bpose[bone_i] * bbind[bone_i] * v)
		var wp: Vector3 = skx * acc
		nearest = minf(nearest, wp.distance_to(mcp))
	return nearest


## 화면 정규 좌표(0..1): 카메라 시야각과 1920x1080 비율로 투영한다.
func _screen_frac(cam: Camera3D, p: Vector3) -> Vector2:
	var cp: Vector3 = cam.global_transform.affine_inverse() * p
	var z := maxf(-cp.z, 0.01)
	var t := tan(deg_to_rad(cam.fov * 0.5))
	var nx := cp.x / (z * t * (1920.0 / 1080.0))
	var ny := cp.y / (z * t)
	return Vector2((nx + 1.0) * 0.5, (1.0 - ny) * 0.5)


## 흘리는 동안: 관(tube_out)이 원줄(leader_in)보다 상류·내 쪽으로 오지 않고,
## 목줄(hook)이 관보다 하류에 있는가. 물살 방향으로 투영해 확인한다.
func _drift_order_bad(g) -> bool:
	if g.gv.session == null or g.gv.session.phase == "fight": return false
	var leader_w: Vector3 = (g.gv.tackle.get_node("leader_in") as Node3D).global_position
	var tube_w: Vector3 = (g.gv.tackle.get_node("tube_out") as Node3D).global_position
	var hook_w: Vector3 = (g.gv.tackle.get_node("hook") as Node3D).global_position
	var flow: Vector2 = g.w.current_at(leader_w.x, leader_w.z)
	if flow.length() < 0.02: return false
	var way := flow.normalized()
	return (Vector2(tube_w.x - leader_w.x, tube_w.z - leader_w.z)).dot(way) < -0.001 \
		or (Vector2(hook_w.x - tube_w.x, hook_w.z - tube_w.z)).dot(way) < 0.70


## 신선도 회복·자리별 기억(틱과 새 세션).
func freshness_rules() -> void:
	var g := _session("fresh:recover", 0.47, "day", "clear", 1.0)
	g.freshness = 0.2
	g.tick(60.0)
	check(is_equal_approx(g.freshness, 0.45), "tick restores freshness with game time: %.3f" % g.freshness)
	g.tick(240.0)
	check(is_equal_approx(g.freshness, 1.0), "four quiet minutes restore a spot to fresh: %.3f" % g.freshness)
	var a := _session("fresh:memoryA", 0.47, "day", "clear", 1.0)
	a.freshness = 0.3
	a.tick(0.0)
	var b := _session("fresh:memoryB", 0.47, "day", "clear", 1.0)
	b.freshness = 0.6
	b.tick(0.0)
	var a2 := _session("fresh:memoryA", 0.47, "day", "clear", 1.0)
	check(is_equal_approx(a2.freshness, 0.3), "a new visit to a site remembers that site's freshness (%.3f)" % a2.freshness)
	var b2 := _session("fresh:memoryB", 0.47, "day", "clear", 1.0)
	check(is_equal_approx(b2.freshness, 0.6), "another site keeps its own freshness (%.3f)" % b2.freshness)
	# 자리를 떠나 있는 동안에도 게임 시간(dt)으로 회복한다(실제 시계 없음).
	a2.freshness = 0.2
	a2.tick(0.0)
	Gyeonji.recover_sites(60.0, "")
	var a3 := _session("fresh:memoryA", 0.47, "day", "clear", 1.0)
	check(is_equal_approx(a3.freshness, 0.45), "an unheld site recovers with game time while away (%.3f)" % a3.freshness)
	# 오래 소식이 없으면 입질 확률이 0.35배까지 서서히 준다.
	var base := Gyeonji.bite_chance(1.0, 0.0, "day", "clear")
	var q300 := Gyeonji.bite_chance(1.0, 0.0, "day", "clear", 300.0)
	var q450 := Gyeonji.bite_chance(1.0, 0.0, "day", "clear", 450.0)
	var q600 := Gyeonji.bite_chance(1.0, 0.0, "day", "clear", 600.0)
	check(is_equal_approx(base, q300), "up to five quiet minutes the bite chance is unchanged")
	check(q450 < q300 and q450 > q600, "after five quiet minutes the bite chance falls gradually")
	check(absf(q600 - base * 0.35) < 0.00001, "long quiet falls to 0.35x of the fresh chance (%.4f)" % (q600 / base))
	check(not Gyeonji.should_move(299.0) and Gyeonji.should_move(300.0), "should_move stays the five-minute threshold")


func _tap_key(g, code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	g._input(e)


func _hdist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _stand_at(g, site: Dictionary) -> void:
	g.p.clear_walk_recovery()
	g.p.position = Vector3(site.stand.x, g.w.drawn_height(site.stand.x, site.stand.z) + 0.06, site.stand.z)
	g.p.velocity = Vector3.ZERO
	for i in 16:
		await physics_frame
		g.p.step(DT, false)


func _activate_gyeonji(g) -> void:
	if g.camp.hand < 0:
		g.press_slot(0)
		await physics_frame
		await physics_frame
	check(g.camp.hand == 0, "rod 1 is in the hand")
	if g.f.rig != Gyeonji.RIG:
		g.f.set_rig(Gyeonji.RIG)
	for i in 8: await physics_frame
	check(g.gv != null and g.gv.active(), "the gyeonji rod is up")


func _walk_target(m: Node3D, site: Dictionary) -> Vector2:
	var base := Vector2(float(site.stand.x), float(site.stand.z))
	for r: float in [5.0, 4.6, 4.3, 4.1]:
		for i in 32:
			var ang: float = TAU * float(i) / 32.0
			var pt: Vector2 = base + Vector2(cos(ang), sin(ang)) * r
			if Vector2(pt.x, pt.y).length() > float(m.walk_radius) - 1.6: continue
			var ok := true
			for k in 20:
				var q := base.lerp(pt, float(k + 1) / 20.0)
				if float(m.height(q.x, q.y)) < -0.56 or m.site_blocked(q.x, q.y):
					ok = false
					break
			if ok: return pt
	for i in 32:
		var ang2: float = TAU * float(i) / 32.0
		var pt2: Vector2 = base + Vector2(cos(ang2), sin(ang2)) * 4.4
		if float(m.height(pt2.x, pt2.y)) >= -0.56: return pt2
	return base + Vector2(4.4, 0.0)


## 숫자키 내려놓기, Q 거두기, 실제 Walker 걷기, U 채비 바꾸기, 맵 이탈.
func controls_flow() -> void:
	var folder := "user://gyeonji-controls-" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(folder)
	var g = LAKE.instantiate()
	g.save_path = folder.path_join("journal.json")
	g.aquarium_save_path = folder.path_join("tank.json")
	g._shop_profile_dir = folder
	root.add_child(g)
	await process_frame
	await process_frame
	g.menu("play")
	g.pointer.mode = "locked"
	var m: Node3D = _scanned_map()
	g._ahead = m
	g._ahead_id = "mist_valley"
	g._ahead_work = null
	check(g.travel("mist_valley"), "controls: the lake travels to mist_valley")
	await process_frame
	await physics_frame
	var site: Dictionary = g.gv.sites[0]
	await _stand_at(g, site)
	var before_vis := {}
	for node: Node in g.gear.rod.find_children("*", "GeometryInstance3D", true, false):
		if g.gv._hangs_under(node, g.gear.hands.right): continue
		before_vis[node.get_path()] = (node as GeometryInstance3D).is_visible_in_tree()

	# --- 1. 숫자키 1·2·3 내려놓기와 다시 집기 ---
	# 미끼 키(B)로 구더기를 갈면 깻묵 한 줌이 들어간다. 새 화면 없이 그 자리에서.
	await _activate_gyeonji(g)
	var bsess = g.gv.session
	check(is_equal_approx(bsess.ground.gathered(bsess.ground_at), 0.0), "no groundbait before re-baiting")
	_tap_key(g, KEY_B)
	await process_frame
	check(g.gv.active() and g.screen == "play", "the bait key re-baits without opening a new screen")
	check(bsess.ground.gathered(bsess.ground_at) > 0.15 and bsess.ground.gathered(bsess.ground_at) < 0.3,
		"re-baiting grinds maggot and throws one handful of groundbait (%.2f)" % bsess.ground.gathered(bsess.ground_at))

	var keys := [KEY_1, KEY_2, KEY_3]
	for target in 3:
		if g.camp.hand != 0:
			g.press_slot(0)
			for i in 6: await physics_frame
		await _activate_gyeonji(g)
		g.gv.session.line_m = 6.5
		g.gv._held = true
		_tap_key(g, keys[target])
		for i in 6: await physics_frame
		check(not g.gv.active(), "number key %d puts the gyeonji rod down" % (target + 1))
		check(g.f.rig != Gyeonji.RIG and g.f.rig == "float", "after number key %d the rig is back to the previous float (%s)" % [target + 1, g.f.rig])
		check(g.gv.session == null, "after number key %d the gyeonji drift is ended" % (target + 1))
		if target == 0:
			check(g.camp.hand == -1, "pressing the held rod's own number lays it down")
		else:
			check(g.camp.hand == target, "number key %d takes that rod (%d)" % [target + 1, g.camp.hand])
			check(g.gear.rod.visible, "the newly taken rod is shown, not the gyeonji rod")
		var kept_bad := false
		for cast in g.camp.casts:
			if cast != null and str(cast.kept.get("rig", "")) == Gyeonji.RIG: kept_bad = true
		check(not kept_bad, "no laid or stowed rod keeps rig gyeonji after number key %d" % (target + 1))
		if target == 0:
			g.press_slot(0)
			for i in 10: await physics_frame
			check(g.camp.hand == 0 and g.f.rig == "float", "rod 1 can be taken back with the float rig")
			g.f.set_rig(Gyeonji.RIG)
			for i in 8: await physics_frame
			check(g.gv.active(), "the gyeonji rod can be taken again at the site")

	# --- 2. Q: sweep / snag / bite / fight ---
	for phase in ["sweep", "snag", "bite", "fight"]:
		if g.camp.hand != 0:
			g.press_slot(0)
			for i in 8: await physics_frame
		if g.f.rig != Gyeonji.RIG: g.f.set_rig(Gyeonji.RIG)
		for i in 10: await physics_frame
		if not g.gv.active():
			check(false, "Q %s: gyeonji did not turn on before the key" % phase)
			continue
		var sess = g.gv.session
		sess.line_m = 6.5
		if phase == "snag":
			sess.phase = "snag"
			sess.last_event = {"kind": "snag"}
		elif phase == "bite" or phase == "fight":
			sess.phase = "bite"
			sess.bite_t = 0.0
			sess.fish = Gyeonji.roll_fish(sess.site_key_now(), sess.visit, 0, "right", catalog)
			if sess.fish.is_empty(): sess.fish = Gyeonji.roll_fish(sess.site_key_now(), sess.visit + 1, 1, "fast", catalog)
			if phase == "fight":
				sess._start_fight(sess.fish)
		check(g.gv.line_out() == (phase in ["bite", "fight"]), "line_out locks the feet only in bite and fight, not %s" % phase)
		g.gv._held = true
		g.gv._wind = true
		g.gv._lift = true
		var fresh_before := float(sess.freshness)
		_tap_key(g, KEY_Q)
		for i in 6: await physics_frame
		check(not g.gv.active(), "Q in %s ends the gyeonji rod" % phase)
		check(g.gv.session == null, "Q in %s clears the active session" % phase)
		check(g.f.rig == "float", "Q in %s restores the previous float rig (%s)" % [phase, g.f.rig])
		check(not g.gv._held and not g.gv._wind and not g.gv._lift, "Q in %s lets go of pull, reel and lift" % phase)
		check(not g.gv.held_fish_visible(), "Q in %s leaves no fight fish on screen" % phase)
		if phase in ["bite", "fight"]:
			check(int(sess.fish.get("row", -1)) >= 0 and not sess.fish.is_empty() or phase == "fight", "the %s had a fish before Q" % phase)
			check(is_equal_approx(fresh_before - float(sess.freshness), Gyeonji.MISS_WEAR), "Q in %s wears the spot like a miss (%.3f -> %.3f)" % [phase, fresh_before, float(sess.freshness)])
		check(not g._landed_once and g.pending.is_empty(), "Q in %s takes no fish and shows no catch card" % phase)

	# --- 3. 실제 Walker: sweep 걷기, 0.35 m 새 흘림, 4 m 밖 찌 채비로 복귀 ---
	for i in 12: await physics_frame
	await _stand_at(g, site)
	await _activate_gyeonji(g)
	var walk_sess = g.gv.session
	walk_sess.line_m = 6.5
	var visit0: int = int(walk_sess.visit)
	var target := _walk_target(m, site)
	var start_pos: Vector3 = g.p.position
	var dir := target - Vector2(start_pos.x, start_pos.z)
	_press_w(true)
	var moved_restart := false
	var walked_far := false
	for i in 480:
		var d := target - Vector2(g.p.position.x, g.p.position.z)
		g.p.rotation.y = atan2(-d.x, -d.y)
		await physics_frame
		if g.gv.active() and g.gv.session != null:
			if int(g.gv.session.visit) == visit0 + 1 and is_equal_approx(float(g.gv.session.line_m), Gyeonji.START_LINE):
				moved_restart = true
			walked_far = walked_far or _hdist(g.p.position, start_pos) > 1.0
		else:
			break
	_press_w(false)
	check(moved_restart, "walking more than 0.35 m in sweep pays the line in and starts a fresh 4 m drift")
	check(walked_far, "the real Walker actually walks during sweep")
	check(not g.gv.active() and g.f.rig == "float", "walking beyond 4 m from the site restores the float rig")
	check(g.gv.session == null, "walking beyond 4 m ends the gyeonji drift")

	# --- 4. bite 와 fight 에서는 Walker 가 묶인다 ---
	for phase in ["bite", "fight"]:
		for i in 4: await physics_frame
		await _stand_at(g, site)
		if g.camp.hand != 0:
			g.press_slot(0)
			for i in 6: await physics_frame
		if g.f.rig != Gyeonji.RIG: g.f.set_rig(Gyeonji.RIG)
		for i in 8: await physics_frame
		check(g.gv.active(), "locked %s: gyeonji is up" % phase)
		if not g.gv.active(): continue
		var s2 = g.gv.session
		s2.phase = "bite"
		s2.bite_t = 0.0 if phase == "bite" else -10.0
		s2.fish = Gyeonji.roll_fish(s2.site_key_now(), s2.visit, 0, "right", catalog)
		if s2.fish.is_empty(): s2.fish = Gyeonji.roll_fish(s2.site_key_now(), s2.visit + 1, 1, "fast", catalog)
		if phase == "fight": s2._start_fight(s2.fish)
		check(g.gv.line_out(), "%s keeps the line out and the feet planted" % phase)
		var p0: Vector3 = g.p.position
		var dir2 := target - Vector2(p0.x, p0.z)
		g.p.rotation.y = atan2(-dir2.x, -dir2.y)
		_press_w(true)
		for i in 24: await physics_frame
		_press_w(false)
		check(_hdist(g.p.position, p0) < 1.3, "in %s the angler cannot walk away from the stance (%.2f m)" % [phase, _hdist(g.p.position, p0)])
		check(g.gv.active() and g.f.rig == Gyeonji.RIG, "in %s the gyeonji rod stays in the hand" % phase)
		# Q 로 정리해 다음 단계 준비.
		_tap_key(g, KEY_Q)
		for i in 6: await physics_frame

	# --- 5. U 로 채비를 바꿨다가 돌아오면 새 흘림 ---
	for i in 4: await physics_frame
	await _stand_at(g, site)
	if g.camp.hand != 0:
		g.press_slot(0)
		for i in 6: await physics_frame
	if g.f.rig != Gyeonji.RIG: g.f.set_rig(Gyeonji.RIG)
	for i in 10: await physics_frame
	check(g.gv.active(), "U switch: gyeonji is up")
	if g.gv.active():
		var old = g.gv.session
		old.line_m = 6.5
		old.phase = "bite"
		old.bite_t = 0.1
		old.fish = Gyeonji.roll_fish(old.site_key_now(), old.visit, 0, "right", catalog)
		old.freshness = 0.5
		old.tick(0.0)
		check(g.open_gear(&"rig"), "U opens the gear screen")
		await process_frame
		check(g.screen == "gear" and not g.gv.active(), "gear screen hides the held gyeonji rod")
		var opts: Array = g.tackle_bench.options()
		var float_at := -1
		for i in opts.size():
			var o: Dictionary = opts[i]
			if str(o.get("id", "")) == "float" and bool(o.get("selectable", false)): float_at = i
		check(float_at >= 0 and g.tackle_bench.choose_index(float_at), "gear screen changes to the float rig")
		await process_frame
		check(g.f.rig == "float", "changing rig leaves gyeonji behind (%s)" % g.f.rig)
		check(g.gv.session == null, "changing rig from gear reels the gyeonji drift up")
		check(absf(float(old.freshness) - (0.5 - Gyeonji.MISS_WEAR)) < 0.01, "reeling up a bite from the gear screen wears the spot like a miss (%.3f)" % float(old.freshness))
		g.menu("play")
		await process_frame
		await physics_frame
		check(g.screen == "play" and not g.gv.active() and g.f.rig == "float", "back on the water the float rig stays")
		# 다시 견지대를 고른다(장비 화면에서).
		check(g.open_gear(&"rig"), "gear screen opens again at the site")
		await process_frame
		var opts2: Array = g.tackle_bench.options()
		var gy_at := -1
		for i in opts2.size():
			var o2: Dictionary = opts2[i]
			if str(o2.get("id", "")) == Gyeonji.RIG and bool(o2.get("selectable", false)): gy_at = i
		check(gy_at >= 0 and g.tackle_bench.choose_index(gy_at), "gear screen picks the gyeonji rig again")
		await process_frame
		g.menu("play")
		await process_frame
		for i in 10: await physics_frame
		check(g.gv.active() and g.gv.session != null, "gyeonji is active again after the gear round trip")
		if g.gv.session != null:
			var fresh = g.gv.session
			check(is_equal_approx(float(fresh.line_m), Gyeonji.START_LINE) and int(fresh.visit) == 0 and fresh.phase == "sweep" and fresh.fish.is_empty(),
				"picking gyeonji again starts a fresh 4 m drift, not the old bite (line %.2f, visit %d, phase %s)" % [float(fresh.line_m), int(fresh.visit), fresh.phase])
			check(absf(float(fresh.freshness) - float(old.freshness)) < 0.03, "the site freshness carries across sessions (%.3f vs %.3f)" % [float(fresh.freshness), float(old.freshness)])

	# --- 6. 맵을 떠나면 옛 낚싯대가 모두 다시 보이고 견지 노드가 남지 않는다 ---
	check(g.gv != null and g.gv.active(), "map leave: gyeonji is active before leaving")
	check(g.travel("sanbit_reservoir"), "travel leaves mist_valley while holding gyeonji")
	for i in 4: await physics_frame
	check(g.map_id == "sanbit_reservoir" and g.f.rig != Gyeonji.RIG, "arriving elsewhere restores the previous rig (%s)" % g.f.rig)
	check(g.gv == null, "the old gyeonji view is dropped on map leave")
	var old_seen := false
	for node: Node in g.gear.rod.find_children("*", "GeometryInstance3D", true, false):
		var path := node.get_path()
		if before_vis.has(path) and (node as GeometryInstance3D).is_visible_in_tree() != bool(before_vis[path]):
			old_seen = true
	check(not old_seen, "the hidden spinning rod meshes are all shown again after leaving the map")
	var leftovers := 0
	for node: Node in g.find_children("*", "Node3D", true, false):
		var nm := str(node.name)
		if nm.begins_with("Gyeonji") or nm in ["GyeonjiView", "GyeonjiRod", "GyeonjiTackle", "GyeonjiLine"]: leftovers += 1
	check(leftovers == 0, "no gyeonji node remains after leaving the map (%d)" % leftovers)
	g.queue_free()
	await process_frame
	await process_frame
	_remove_tree(folder)
	check(not DirAccess.dir_exists_absolute(folder), "controls trial folder is removed")


# --- 옛 세이브 보존 ------------------------------------------------------------------

func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path): return
	for f in DirAccess.get_files_at(path): DirAccess.remove_absolute(path.path_join(f))
	for d in DirAccess.get_directories_at(path): _remove_tree(path.path_join(d))
	DirAccess.remove_absolute(path)


func legacy_save() -> void:
	var folder := "user://gyeonji-trial-" + Crypto.new().generate_random_bytes(8).hex_encode()
	DirAccess.make_dir_recursive_absolute(folder)
	var journal_path := folder.path_join("journal.json")
	var legacy := '[{"id":6,"cm":12.4,"future":{"skin":"청록","tags":[1,2]}}]'
	var file := FileAccess.open(journal_path, FileAccess.WRITE)
	file.store_string(legacy)
	file.close()
	var g = LAKE.instantiate()
	g.save_path = journal_path
	g.aquarium_save_path = folder.path_join("aquarium.json")
	g._shop_profile_dir = folder
	root.add_child(g)
	await process_frame
	await process_frame
	check(FileAccess.get_file_as_string(journal_path) == legacy, "an old save reads as it was and is not rewritten")
	check(g.travel(Gyeonji.PLACE), "the lake travels to mist_valley")
	await process_frame
	await process_frame
	check(g.map_id == Gyeonji.PLACE and g.f != null and g.f.rig == "float", "arriving there keeps the ordinary float rig")
	check(FileAccess.get_file_as_string(journal_path) == legacy, "the old save is still untouched after arriving")
	var beside := DirAccess.get_files_at(folder)
	var extra := false
	for name in beside:
		if not (name in ["journal.json", "aquarium.json"]): extra = true
	check(not extra, "gyeonji creates no side file beside the save: %s" % str(beside))
	g.queue_free()
	await process_frame
	await process_frame
	_remove_tree(folder)
	check(not DirAccess.dir_exists_absolute(folder), "the trial folder is removed")
