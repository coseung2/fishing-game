extends "res://tools/CheckedTree.gd"
## Screen check for the tank room, needs real graphics output:
## godot --path fishing_3d --rendering-method forward_plus --audio-driver Dummy
##   --script res://tests/AquariumShot.gd ++ <out dir> [shot ...]
## Seeds throwaway saves under user:// (run with a disposable APPDATA) and
## saves the named shots (all by default) as PNGs.

const Catch := preload("res://scripts/save/CatchJournal.gd")
const Store := preload("res://scripts/save/ExtendedCollectionStore.gd")
const Decor := preload("res://scripts/aquarium/AquariumDecorJournal.gd")
const Tanks := preload("res://scripts/aquarium/AquariumTanks.gd")

## [catalog id, cm], oldest first. The last ten fill the first tank.
const FISH := [
	[10, 9.0], [20, 14.0], [16, 11.5], [22, 5.0], [29, 13.0], [26, 16.0], [83, 9.5], [80, 12.0],
	[97, 15.0], [85, 23.0], [46, 118.0], [40, 62.0], [36, 25.0], [39, 44.0],
	[5, 24.0], [1, 56.0], [8, 18.0], [3, 35.0], [13, 27.0], [4, 41.0], [2, 58.0], [7, 63.0],
	[12, 38.0], [0, 9.0],
]

var out := ""
var wanted := []
var lake
var room
var aquarium


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	wanted = Array(args.slice(1))
	DirAccess.make_dir_recursive_absolute(out)
	_size(Vector2i(1920, 1080))
	var stamp := str(Time.get_ticks_usec())
	var path := "user://aquarium-shot-%s.json" % stamp
	var decor := "user://aquarium-shot-decor-%s.json" % stamp
	_seed(path, decor)
	lake = load("res://Lake.tscn").instantiate()
	lake.save_path = path
	lake.aquarium_save_path = decor
	root.add_child(lake)
	await process_frame
	lake.menu("tank")
	aquarium = lake.aquarium
	room = aquarium.room

	await _shot("01-tank-species")
	aquarium.go(1)
	await _shot("02-neighbors")
	if _wants("03-sliding"):
		aquarium.go(1)
		room.set_process(false)
		for i in 9:
			room._process(1.0 / 60.0)
		await _frames(4)
		await _save("03-sliding")
		room.set_process(true)
		aquarium.go(-1)
		aquarium.settle()
	# A new, empty tank.
	if _wants("04-empty"):
		aquarium.add_tank()
		aquarium.settle()
		await _shot("04-empty")
		aquarium.remove_tank()
		aquarium.settle()
	while aquarium.current_index() > 0:
		aquarium.go(-1)
		aquarium.settle()
	if _wants("05-decorate"):
		lake.aquarium_decor.toggle_editing()
		aquarium.settle()
		await _shot("05-decorate")
		lake.aquarium_decor.toggle_editing()
		aquarium.settle()
	if _wants("06-close"):
		aquarium.look_closer()
		aquarium.settle()
		await _shot("06-close")
		aquarium._back()
		aquarium.settle()
	if _wants("07-fish"):
		aquarium.open_fish()
		aquarium._pick(aquarium._keys()[4])
		await _frames(60)
		await _shot("07-fish")
		aquarium.move_fish(aquarium._keys()[4], aquarium.shown().tanks[2].id)
		await _shot("07-moved")
		aquarium.undo_move()
		aquarium._unpick()
		aquarium.settle()
	if _wants("06-close-fish"):
		aquarium.look_closer()
		aquarium.settle()
		aquarium._pick(aquarium._keys()[5])
		await _frames(30)
		await _shot("06-close-fish")
		aquarium._back()
		aquarium._back()
		aquarium.settle()
	if _wants("08-rename"):
		aquarium.open_rename()
		await _shot("08-rename")
		aquarium._close_panel()
	if _wants("09-720p"):
		_size(Vector2i(1280, 720))
		await _frames(8)
		await _shot("09-720p")
	if _wants("10-tall"):
		_size(Vector2i(720, 1280))
		await _frames(8)
		await _shot("10-tall")
	if _wants("11-tall-fish"):
		_size(Vector2i(720, 1280))
		await _frames(8)
		aquarium.open_fish()
		await _frames(40)
		await _shot("11-tall-fish")
	if wanted.any(func(name: String) -> bool: return name.begins_with("book")):
		_size(Vector2i(1920, 1080))
		await _frames(8)
		lake.menu("play")
		lake.menu("book")
		await _frames(200)
		await _shot("book-1")
		lake.fish_book._pick(6)
		await _frames(120)
		await _shot("book-2")
		lake.fish_book.show_filter(&"met")
		await _frames(120)
		await _shot("book-3")
	print("AQUARIUM_SHOT done ", RenderingServer.get_current_rendering_method())
	quit(0)


func _size(size: Vector2i) -> void:
	DisplayServer.window_set_size(size)
	root.size = size


func _seed(path: String, decor: String) -> void:
	var catalog: Array = JSON.parse_string(FileAccess.get_file_as_string("res://catalog.json"))
	var journal = Catch.new(path, Store.LEGACY_CAP)
	var store = Store.new(Store.path_for(path), Store.keys_for(catalog))
	var order: Array = []
	for row: Array in FISH:
		var id: int = row[0]
		var cm: float = row[1]
		var grams := maxi(1, roundi(cm * cm * cm * 0.012))
		if Store.is_extended(id):
			store.append(store.row_for({"id": id, "cm": cm, "grams": grams, "appearance_seed": 1000 + id}, "tank"))
		else:
			journal.append({"id": id, "cm": cm, "grams": grams, "place": "tank", "appearance_seed": 1000 + id})
	var first := Decor.new(decor)
	first.place("wood", Vector2i(-3, 1), 0)
	first.place("stone", Vector2i(2, 2), 1)
	first.place("plant", Vector2i(3, 0), 0)
	first.place("plant", Vector2i(-1, -1), 2)
	first.place("stone", Vector2i(0, 2), 0)
	var second := Decor.new(Tanks.decor_path_for(decor, 2))
	second.place("plant", Vector2i(-2, 1), 0)
	second.place("wood", Vector2i(1, 2), 2)


func _wants(name: String) -> bool:
	return wanted.is_empty() or name in wanted


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _shot(name: String) -> void:
	if not _wants(name):
		return
	aquarium.settle()
	await _frames(45)
	await _save(name)


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("SHOT ", name)
