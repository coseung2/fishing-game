extends "res://tools/CheckedTree.gd"
## CI: (?m)^NEXT_GOAL PASS$
## What the resting screens say is next agrees with the purse and the requests.
const NextGoal := preload("res://scripts/records/NextGoal.gd")
const Purse := preload("res://scripts/shop/Purse.gd")
const CatchLog := preload("res://scripts/records/CatchLog.gd")
var bad := []


func check(got: Variant, want: Variant) -> void:
	if got != want: bad.append("%s, not %s" % [got, want])


func _initialize() -> void:
	var folder := DirAccess.create_temp("next-goal-XXXXXX")
	var purse := Purse.new(folder.get_current_dir().path_join("purse.json"))
	check(NextGoal.gear_words(purse, 0), "")
	purse.enable_gear(5)
	check(NextGoal.gear_words(purse, 0), "3호 원줄까지 6,000원 남았어요")
	purse.points = 20
	check(NextGoal.gear_words(purse, 0), "3호 원줄까지 4,000원 남았어요")
	check(NextGoal.gear_words(purse, 10), "3호 원줄까지 3,000원 남았어요")
	check(NextGoal.gear_words(purse, 40), "3호 원줄, 어망을 팔면 살 수 있어요")
	purse.points = 60
	check(NextGoal.gear_words(purse, 0), "3호 원줄, 이제 살 수 있어요")
	check(purse.buy_gear(&"line", 2), "")
	check(NextGoal.gear_words(purse, 0), "중경질 낚싯대까지 12,000원 남았어요")
	for step: Array in NextGoal.ROUTE:
		var id: Variant = step[1] if step[0] == &"hook" else "gear:%s:%d" % step
		check(NextGoal.offer(id)[1] > 0, true)
	var catalog: Array = JSON.parse_string(FileAccess.get_file_as_string("res://catalog.json"))
	var book := CatchLog.new(folder.get_current_dir().path_join("log.json"))
	check(NextGoal.request_words(book, catalog, "sanbit_reservoir"), "붕어 한 마리 낚기, 보상 2,000원")
	check(NextGoal.request_words(null, catalog, "sanbit_reservoir"), "")
	print("NEXT_GOAL ", "PASS" if bad.is_empty() else "FAIL %s" % [bad])
	quit(0 if bad.is_empty() else 1)
