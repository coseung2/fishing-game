extends RefCounted
## The hand-written font for what is written in a place: boat names, signs,
## tags. A place is built on a thread of its own while the main thread goes on
## drawing the travel picture's words, and a FontFile must not be asked by two
## threads at once: each may grow its list of sizes and styles
## (FontFile._ensure_rid), and the heap is broken without a word. The game then
## died a second or a minute later, about one first trip in thirty. So a
## building thread gets fonts read for it alone, and the main thread the one
## everything on screen shares.
const SHARED := preload('res://Gowun.ttf')

static var _own := []
static var _thread := -1


## For a Label3D. The label is shaped on the main thread even when it is made
## on another: setting its words asks for that at the next frame, in the tree
## or not. Never measure with this one.
static func font() -> FontFile:
	return _fonts()[0]


## For get_string_size() and the like, never to be given to a label.
static func measure() -> FontFile:
	return _fonts()[1]


static func _fonts() -> Array:
	var me := OS.get_thread_caller_id()
	if me == OS.get_main_thread_id(): return [SHARED, SHARED]
	# One place is built at a time, and every build has a new thread. The last
	# place, still in sight, keeps the font it was built with.
	if me != _thread:
		_own = [_read(), _read()]
		_thread = me
	return _own


static func _read() -> FontFile:
	var font: FontFile = ResourceLoader.load('res://Gowun.ttf', 'FontFile', ResourceLoader.CACHE_MODE_IGNORE)
	# Never the shared one instead: a sign in the engine's own font is better than a dead game.
	if font == null: push_error('PlaceFont could not read its own Gowun.ttf')
	return font if font != null else FontFile.new()
