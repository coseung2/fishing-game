extends Node
## Gets ready, out of sight, what play would otherwise stop to prepare the
## first time it is needed: the splash a float throws up, the fish on the
## line, the card a catch is shown on. Forward+ only; headless trials have
## nothing to draw and skip it.
##
## On arrival a splash and a fish are drawn for a few frames under the ground
## in front of the eye, so their pipelines exist before the first cast. While
## the float waits, the fish that has been drawn for it loads in the
## background; so does the fish that leaps at the place, from arrival.

const Fidelity := preload("res://maps/Fidelity.gd")
const Catalog := preload("res://scripts/data/SanbitCatchProfile.gd")
const SHEETS := ["res://ui/art/"]
## Metres under the lowest bed a place has, ahead of the eye.
const BELOW := 14.0
const FRAMES := 6
const KEPT := 3 # Fish whose textures stay loaded.

var game
var _held: Array[Resource] = [] # The interface's pictures stay in memory.
var _asked: PackedStringArray = []
var _fish: Array = [] # Of [index, loaded resources], newest last.
var _asked_for := -1
var _leaper: Node3D # The one whose files are on their way.
var _leaper_files: Array[String] = []
var _leaper_held: Array[Resource] = []
var _specimen: Node3D
var _left := 0
# Only reuse a completed draw, and only with the same viewport sample count.
var _fish_warmed_for := {}
var _warming_msaa := -1


func setup(lake) -> void:
	name = "Warmup"
	game = lake
	set_process(Fidelity.photoreal())
	if not Fidelity.photoreal(): return
	for folder in SHEETS:
		for file in ResourceLoader.list_directory(folder):
			# The large views of the way to a place are read one at a time (TravelCover).
			if file.get_extension() in ["webp", "png"] and not file.begins_with("arrival_"): _ask(folder + file)


## A place has just been built round the player.
func arrive() -> void:
	if not Fidelity.photoreal(): return
	_clear()
	var eye: Camera3D = game.p.eye
	var ahead := -eye.global_basis.z
	ahead.y = 0.0
	var at: Vector3 = eye.global_position + ahead.normalized() * 30.0
	at.y = -BELOW
	game.w.warm_splash(at)
	# What a place alone brings out later (the Amazon's boto).
	if game.w.has_method("warm_own"): game.w.warm_own(at)
	_expect_leap()
	_left = 0
	_warming_msaa = get_viewport().msaa_3d
	if _fish_warmed_for.has(_warming_msaa): return
	_specimen = game.gear.fish(self, 0, 30.0)
	_specimen.position = at
	_left = FRAMES


func _process(_dt: float) -> void:
	if _left > 0:
		_left -= 1
		if _left == 0:
			if is_instance_valid(_specimen) and get_viewport().msaa_3d == _warming_msaa:
				_fish_warmed_for[_warming_msaa] = true
			_clear()
	if not _asked.is_empty(): _collect()
	if not _leaper_files.is_empty(): _ready_leap()
	var line = game.f
	if line.phase in ["wait", "bite"] and line.index != _asked_for: _expect(line.index)


func _clear() -> void:
	if is_instance_valid(_specimen): _specimen.queue_free()
	_specimen = null


## The first leap at a place stopped the picture while its fish was loaded.
func _expect_leap() -> void:
	_leaper = null
	_leaper_files.clear()
	_leaper_held.clear()
	var jumper: Node = game.w.get("_jumper")
	if jumper == null: return
	for child in jumper.get_children():
		if not child.has_method("leaper"): continue
		var index: int = child.leaper()
		if index < 0: return
		_leaper = child
		_leaper_files = _files([Catalog.model_for(index)])
		for path in _leaper_files: _ask(path)


func _ready_leap() -> void:
	for path in _leaper_files:
		if path in _asked: return
	if is_instance_valid(_leaper): _leaper.make_ready()
	_leaper = null
	_leaper_files.clear()
	_leaper_held.clear() # The fish holds what it wears.


func _files(models: Array) -> Array[String]:
	var paths: Array[String] = []
	for model: String in models:
		if model == "": continue
		for part: String in [".glb", "_body.webp", "_fins.webp", "_normal.webp"]:
			var path := "res://catch/models/" + model + part
			if ResourceLoader.exists(path): paths.append(path)
	return paths


func _expect(index: int) -> void:
	_asked_for = index
	for known in _fish:
		if known[0] == index: return
	var paths := _files([Catalog.model_for(index), Catalog.young_model_for(index)])
	_fish.append([index, paths, []])
	if _fish.size() > KEPT: _fish.pop_front()
	for path: String in paths: _ask(path)


func _ask(path: String) -> void:
	if path in _asked: return
	if ResourceLoader.load_threaded_request(path) == OK: _asked.append(path)


## Takes in what has finished loading, one at a time.
func _collect() -> void:
	for path in _asked:
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS: continue
		var got := ResourceLoader.load_threaded_get(path)
		_asked.remove_at(_asked.find(path))
		if got == null: return
		if path in _leaper_files: _leaper_held.append(got)
		for known in _fish:
			if path in known[1]:
				known[2].append(got)
				return
		if not path.begins_with("res://catch/"): _held.append(got)
		return
