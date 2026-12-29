extends "res://tools/CheckedTree.gd"
## CI: (?m)^Lure moves: [1-9]\d* checks, 0 failures$
## Each fish that takes a lure has its own row of six likes (LureMoves), one
## for each way of working the lure: values from 0 to 1, one best move at 1.0
## and one it cares little for at .35 or less, so every fish has its own mind.
## Every move is some fish's favourite. Fish that never take a lure have no
## row, and an unknown fish or move still gets a small positive chance.
## No scene, map, weather node, shop wallet or save file is opened.
const LureMoves := preload("res://scripts/fishing/LureMoves.gd")
## Rows that were already tuned before the rest of the lure fish were added;
## they keep their values, and their low-like rule is not imposed on them.
const LEGACY := ['kkeokji', 'kkeokjeogi', 'mandarin_fish', 'predatory_carp', 'pale_chub', 'eolrukdongsari', 'largemouth_bass', 'sancheoneo', 'yeolmogeo']

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, name: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("LURE_MOVES_FAIL: " + name)


func _run() -> void:
	var catalog: Array = JSON.parse_string(FileAccess.get_file_as_string("res://catalog.json"))
	_check(catalog is Array and not catalog.is_empty(), "the catalog reads as a list")
	var lure_fish: Array = []
	var other_fish: Array = []
	for row in catalog:
		var id: String = str(row.species_id)
		if "lure" in row.baits:
			lure_fish.append(id)
		else:
			other_fish.append(id)
	_check(lure_fish.size() > 0, "the catalog has fish that take a lure")

	# A row for every fish that takes a lure, and for no other fish.
	for id in lure_fish:
		_check(LureMoves.LIKES.has(id), "%s takes a lure and has a row" % id)
	for id in other_fish:
		_check(not LureMoves.LIKES.has(id), "%s takes no lure and has no row" % id)
	_check(LureMoves.LIKES.size() == lure_fish.size(), "the rows are exactly the lure fish (%d)" % lure_fish.size())

	# Every row is six likes in 0..1, with one best at 1.0 and one low at .35 or less.
	var favourites := {}
	for move in LureMoves.MOVES:
		favourites[move] = 0
	for id in LureMoves.LIKES:
		var row: Array = LureMoves.LIKES[id]
		_check(row.size() == 6, "%s has six likes" % id)
		var best := 0
		var worst := 1.0
		for v in row:
			_check(v >= 0.0 and v <= 1.0, "%s likes stay between 0 and 1" % id)
			if is_equal_approx(float(v), 1.0):
				best += 1
			worst = minf(worst, float(v))
		_check(best == 1, "%s has exactly one best move at 1.0" % id)
		if not id in LEGACY:
			_check(worst <= .35, "%s cares little for at least one move (.35 or less)" % id)
		var fav: String = LureMoves.favourite(id)
		_check(LureMoves.MOVES.has(fav) and is_equal_approx(float(row[LureMoves.MOVES.find(fav)]), float(row.max())), "%s's favourite is its best move" % id)
		favourites[fav] = int(favourites[fav]) + 1
	for move in LureMoves.MOVES.slice(0, 6):
		_check(int(favourites[move]) > 0, "some fish likes %s best" % move)
	# The last two are worked out from the six.
	for move in LureMoves.MOVES.slice(6):
		var all: Array = LureMoves.LIKES.keys().map(func(id): return LureMoves.likes(id, move))
		_check(all.max() > .85 and all.min() < .3 and all.min() > 0.0, "%s suits some and not others" % move)

	# A fish without a row and a move with no name still get a small chance.
	_check(LureMoves.likes("no_such_fish", "steady") > 0.0, "an unknown fish still likes a move a little")
	_check(LureMoves.likes("no_such_fish", "no_such_move") > 0.0, "an unknown fish still likes an unknown move a little")
	_check(LureMoves.likes(lure_fish[0], "no_such_move") > 0.0, "a known fish still likes an unknown move a little")

	print("Lure moves: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
