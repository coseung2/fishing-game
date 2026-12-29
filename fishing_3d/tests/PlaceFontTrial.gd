extends SceneTree
## The font a place is written with is never the one the screen draws with while
## the place is built on its own thread (maps/PlaceFont.gd): two threads asking
## one FontFile broke the heap, and the game died at some later moment.
## --headless --path fishing_3d --script res://tests/PlaceFontTrial.gd
## CI: (?m)^PLACE_FONT PASS$

const PlaceFont := preload('res://maps/PlaceFont.gd')
## Where the shared font may be named: main-thread screens, and PlaceFont.
const MAY := {
	'res://maps/PlaceFont.gd': 'gives it to the main thread only',
	'res://maps/MapPicker.gd': 'the place cards, drawn on the main thread',
	'res://maps/photoreal/MarketStall.gd': 'the slate, written in _draw on the main thread',
}
var bad := []


func _init() -> void:
	var shared: Font = load('res://Gowun.ttf')
	if PlaceFont.font() != shared or PlaceFont.measure() != shared: bad.append('the main thread has a font of its own')
	var first := _ask()
	var second := _ask()
	for one: Array in [first, second]:
		if one[0] == shared or one[3] == shared: bad.append('a building thread was given the shared font')
		if one[0] != one[1]: bad.append('one build was given two fonts')
		if one[0] == one[3]: bad.append('labels and measuring share a font')
		if one[2] != shared.get_string_size('솔바람 7호', HORIZONTAL_ALIGNMENT_LEFT, -1, 40): bad.append('the font of a build measures otherwise')
	if first[0] == second[0]: bad.append('two builds were given one font')
	# Both threads at work at once, each in ever new weights: with one font for
	# both, the game is gone within a second here, and this trial with it.
	for round in 8:
		var thread := Thread.new()
		thread.start(func() -> void: _work(PlaceFont.measure(), .001))
		_work(shared, .0005)
		thread.wait_to_finish()
	var named := 0
	for path: String in _scripts('res://maps') + _scripts('res://assets'):
		if not FileAccess.get_file_as_string(path).contains('Gowun.ttf'): continue
		named += 1
		if not MAY.has(path): bad.append(path + ' names the shared font: use maps/PlaceFont.gd')
	if named < MAY.size(): bad.append('the search found only %d of %d known places' % [named, MAY.size()])
	for line: String in bad: print('PLACE_FONT ', line)
	print('PLACE_FONT %s' % ('PASS' if bad.is_empty() else 'FAIL'))
	quit(0 if bad.is_empty() else 1)


func _work(font: FontFile, off: float) -> void:
	for i in 60:
		var weight := FontVariation.new()
		weight.base_font = font
		weight.variation_embolden = .01 * i + off
		weight.get_string_size('솔바람 7호', HORIZONTAL_ALIGNMENT_LEFT, -1, 40)


func _ask() -> Array:
	var thread := Thread.new()
	thread.start(func() -> Array:
		var f := PlaceFont.measure()
		return [PlaceFont.font(), PlaceFont.font(), f.get_string_size('솔바람 7호', HORIZONTAL_ALIGNMENT_LEFT, -1, 40), f])
	return thread.wait_to_finish()


func _scripts(dir: String) -> Array:
	var out := []
	for file: String in DirAccess.get_files_at(dir):
		if file.ends_with('.gd'): out.append(dir + '/' + file)
	for sub: String in DirAccess.get_directories_at(dir): out += _scripts(dir + '/' + sub)
	return out
