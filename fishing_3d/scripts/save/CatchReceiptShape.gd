extends RefCounted
## Receipt rows piggyback on v1 without changing how ordinary catches load.
## JSON's game-facing parser is intentionally forgiving; a reward source isn't.
const HEX := "0123456789abcdef"
const FENCE := "receipt_fence_v1"

static func valid_id(value: Variant) -> bool:
	if not value is String or value.length() != 32:
		return false
	for c in value:
		if not c in HEX:
			return false
	return true


static func valid_appearance(row: Dictionary) -> bool:
	var value: Variant = row.get("appearance_seed", 1)
	return (value is int or value is float) and value >= 1 and value <= 2147483647 and floorf(value) == value


static func valid_row(row: Dictionary) -> bool:
	# Caller separately verifies the v1 species/length/weight checks.
	var grams: Variant = row.get("grams")
	var place: Variant = row.get("place")
	var keys := 6 if row.has(FENCE) else 5
	if row.has("appearance_seed"):
		keys += 1
	return (row.size() == keys and valid_appearance(row) and valid_fence(row) and valid_id(row.get("receipt_id"))
		and (grams is int or grams is float) and floorf(grams) == grams
		and place is String and place in ["bag", "tank"])


static func valid_fence(row: Dictionary) -> bool:
	return not row.has(FENCE) or (row[FENCE] is bool and row[FENCE])


static func carries_metadata(row: Dictionary) -> bool:
	return row.has("receipt_id") or row.has(FENCE)


static func same_row(a: Dictionary, b: Dictionary) -> bool:
	# JSON stores integrals as floats when decoded. Both inputs are typed rows.
	return (a["id"] == b["id"] and a["cm"] == b["cm"]
		and a["grams"] == b["grams"] and a["place"] == b["place"]
		and a.get("appearance_seed") == b.get("appearance_seed")
		and a["receipt_id"] == b["receipt_id"])


enum State { ROOT_VALUE, ROOT_END, FIRST_ITEM, ITEM, NEXT_ITEM, FIRST_KEY, KEY, COLON, FIELD, NEXT_FIELD }

static func unambiguous_json(text: String, decoded: Array) -> bool:
	# Exact normalized comparison proves ordinary writer output at native
	# speed. The built-in JSON parser exposes integral tokens as floats; only
	# normalize plain integer spelling OUTSIDE quoted strings for this shortcut.
	# Any other shape uses the full strict pass below, not a relaxed comparison.
	var encoded := JSON.stringify(decoded, "", true, true)
	if text == encoded:
		return true
	var integral := RegEx.new()
	var numbers := r'"(?:[^"\\]|\\.)*"(*SKIP)(*F)|(?<=[:,\[])(-?(?:0|[1-9][0-9]*))(?=[,}\]])'
	if integral.compile(numbers) == OK and integral.sub(text, "$1.0", true) == encoded:
		return true
	# The built-in parser already decoded the values. This lexical/structural
	# pass rules out duplicate/escaped-equivalent keys and loose syntax it can
	# silently normalize (e.g. trailing commas) before a reward can be granted.
	var lexer := RegEx.new()
	var pattern := r'\G[ \t\r\n]*(?:("(?:[^"\\\x00-\x1F]|\\(?:["\\/bfnrt]|u[0-9a-fA-F]{4}))*"|-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?|true|false|null|[\[\]{}:,])|\z)'
	if lexer.compile(pattern) != OK:
		return false
	var modes: Array[int] = [State.ROOT_VALUE]
	var keys: Array[Dictionary] = [{}]
	var position := 0
	while position < text.length():
		var token := lexer.search(text, position)
		if token == null or token.get_start() != position or token.get_end() <= position:
			return false
		position = token.get_end()
		var value := token.get_string(1)
		var top := modes.size() - 1
		var kind := modes[top]
		if value.is_empty():
			return kind == State.ROOT_END and position == text.length()
		match kind:
			State.ROOT_VALUE:
				if value != "[":
					return false
				modes[top] = State.ROOT_END
				modes.append(State.FIRST_ITEM)
				keys.append({})
				continue
			State.ROOT_END:
				return false
			State.FIRST_KEY, State.KEY:
				if kind == State.FIRST_KEY and value == "}":
					modes.pop_back()
					keys.pop_back()
					continue
				if not value.begins_with('"'):
					return false
				var key: Variant = JSON.parse_string(value)
				if not key is String or keys[top].has(key):
					return false
				keys[top][key] = true
				modes[top] = State.COLON
				continue
			State.COLON:
				if value != ":":
					return false
				modes[top] = State.FIELD
				continue
			State.NEXT_FIELD:
				if value == "}":
					modes.pop_back()
					keys.pop_back()
				elif value == ",":
					modes[top] = State.KEY
				else:
					return false
				continue
			State.NEXT_ITEM:
				if value == "]":
					modes.pop_back()
					keys.pop_back()
				elif value == ",":
					modes[top] = State.ITEM
				else:
					return false
				continue
			State.FIRST_ITEM:
				if value == "]":
					modes.pop_back()
					keys.pop_back()
					continue
		# The remaining states demand a value: a field or array item.
		modes[top] = State.NEXT_FIELD if kind == State.FIELD else State.NEXT_ITEM
		if value == "{":
			modes.append(State.FIRST_KEY)
			keys.append({})
		elif value == "[":
			modes.append(State.FIRST_ITEM)
			keys.append({})
		elif value in ["}", "]", ",", ":"]:
			return false
	return modes.size() == 1 and modes[0] == State.ROOT_END
