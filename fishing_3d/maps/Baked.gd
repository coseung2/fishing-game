extends RefCounted
## What a place works out the same way every time (the shape of its ground, its
## far hills, where every stone lies), worked out once by tools/BakePlaces.gd
## and read back from maps/baked/<id>.bin.
##
## In the project the file only counts while the sources it was made from are
## unchanged; otherwise the place is worked out afresh and looks as its code
## says. An exported game carries no sources and trusts the file, so
## tests/BakedPlacesTrial.gd fails on one that is out of date.

const DIR := 'res://maps/baked/'
## The state of the sources each file was made from. Kept apart, so a file only
## changes when what is in it does.
const KEYS := DIR + 'keys.json'
const SHARED := ['res://maps/MapBase.gd', 'res://maps/photoreal/GroundPatch.gd', 'res://maps/photoreal/ScanDress.gd', 'res://maps/photoreal/ScanHills.gd',
	'res://maps/photoreal/ScanTrees.gd']

## And what one place alone is worked out from, beside its own script and look.
## Text only: bake a place again by hand when a model its parts stand on changes.
const ALSO := {'amazon_blackwater': ['res://maps/photoreal/IgapoTrees.gd', 'res://maps/photoreal/AmazonRidges.gd'],
	'tidal_flat': ['res://maps/photoreal/TidalShape.gd', 'res://maps/photoreal/TidalPlants.gd',
		'res://maps/photoreal/TidalWorks.gd', 'res://maps/photoreal/TidalNetMotor.gd', 'res://maps/photoreal/TidalNear.gd',
		'res://maps/photoreal/TidalOuter.gd', 'res://maps/photoreal/Ecotope.gd', 'res://maps/TidalWeir.gd', 'res://maps/photoreal/weir_wall.json',
		'res://maps/TidalWorms.gd', 'res://scripts/fishing/WormDig.gd', 'res://scripts/fishing/Weir.gd'],
	'mist_valley': ['res://maps/photoreal/mist/MistFallsMassif.gd', 'res://maps/photoreal/mist/MistFallsMeshLOD.gd',
		'res://maps/photoreal/mist/MistFallsFlow.gd', 'res://maps/photoreal/mist/MistFallsHalfShelf.gd',
		'res://maps/photoreal/Timber.gd', 'res://maps/photoreal/MistPavilionStone.gd', 'res://assets/AquariumMeshes.gd',
		'res://maps/photoreal/mist/MistGraniteLandform.gd', 'res://maps/photoreal/mist/MistPlantSeat.gd',
		'res://maps/photoreal/mist/MistCoverBudget.gd', 'res://maps/photoreal/ScanCover.gd',
		'res://maps/photoreal/MistWaterPlates.gd', 'res://maps/photoreal/BankFace.gd',
		'res://maps/photoreal/mist/MistLedgeRoots.gd', 'res://maps/photoreal/mist/MistWaterfallCliff.gd'],
	'solgae_bend': ['res://maps/photoreal/BankFace.gd'],
	'casimbu_riffle': ['res://maps/photoreal/CasimbuIslandShrubs.gd', 'res://maps/photoreal/CasimbuGrass.gd', 'res://maps/photoreal/CasimbuGround.gd',
		'res://maps/photoreal/CasimbuTrees.gd', 'res://maps/photoreal/CasimbuRootBase.gd', 'res://maps/photoreal/CasimbuLeaves.gd',
		'res://maps/photoreal/CasimbuLeafBlades.gd', 'res://maps/photoreal/CasimbuOuterRidges.gd', 'res://maps/photoreal/CasimbuRapidsBed.gd',
		'res://maps/photoreal/CasimbuTurtleBody.gd', 'res://maps/photoreal/WornStone.gd', 'res://assets/AquariumMeshes.gd',
		'res://maps/photoreal/CasimbuCanoe.gd', 'res://maps/photoreal/CasimbuFalls.gd', 'res://maps/photoreal/CasimbuForestLayers.gd',
		'res://maps/photoreal/CasimbuProps.gd', 'res://assets/Props.gd', 'res://maps/CasimbuSightView.gd',
		'res://assets/photoreal/tropical/casimbu_mid.json', 'res://assets/photoreal/tropical/sprays.json'],
	'cypress_bayou': ['res://maps/YoyoBayou.gd', 'res://scripts/fishing/Spots.gd', 'res://maps/photoreal/CypressGround.gd',
		'res://maps/photoreal/CypressTrees.gd', 'res://maps/photoreal/CypressRootShapes.gd',
		'res://maps/photoreal/CypressMossCurtain.gd', 'res://maps/photoreal/CypressProps.gd',
		'res://maps/photoreal/CypressDebris.gd', 'res://maps/photoreal/CypressOuterEcotopes.gd', 'res://maps/photoreal/CypressRidges.gd', 'res://maps/photoreal/Ecotope.gd',
		'res://maps/photoreal/CypressLooseRoots.gd', 'res://assets/photoreal/cypress/trees/sprays.json'],
	'estuary_breakwater': ['res://maps/photoreal/harbour/HarbourChannelLetters.gd',
		'res://maps/photoreal/harbour/HarbourHinterland.gd', 'res://maps/photoreal/ScanCover.gd',
		'res://assets/AquariumMeshes.gd', 'res://maps/photoreal/Harbour.gd',
		'res://maps/photoreal/harbour/HarbourDockGear.gd', 'res://maps/photoreal/harbour/HarbourFisheryModel.gd',
		'res://maps/photoreal/harbour/HarbourVillage.gd', 'res://assets/photoreal/harbour_village_facade_862/FacadeFit862.gd',
		'res://maps/photoreal/harbour/HarbourBake.gd', 'res://maps/photoreal/harbour/HarbourRailWeld.gd',
		'res://maps/photoreal/Timber.gd', 'res://maps/photoreal/harbour/HarbourConcreteWear.gd',
		'res://maps/photoreal/harbour/HarbourFacade.gd', 'res://maps/photoreal/harbour/HarbourFishingHull.gd',
		'res://maps/photoreal/harbour/HarbourParapet.gd']} # Solbaram geometry, placement and surface generators.

## Set by the tool: parts are kept for writing instead of read.
static var recording := false

var parts := {}
var _counts := {}


static func path_of(id: String) -> String:
	return DIR + id + '.bin'


## One number for everything a place's parts are worked out from. Line endings
## do not count: they differ between checkouts.
static func key_of(id: String, script_path: String) -> String:
	var all := ''
	for path: String in SHARED + [script_path, 'res://maps/photoreal/%s.json' % id] + ALSO.get(id, []):
		if not FileAccess.file_exists(path): continue
		all += FileAccess.get_file_as_string(path).replace('\r\n', '\n')
	return all.sha256_text()


static func read(id: String) -> Dictionary:
	if not FileAccess.file_exists(path_of(id)): return {}
	var file := FileAccess.open(path_of(id), FileAccess.READ)
	if file == null or file.get_length() < 8: return {}
	# Read the size prefix separately so the compressed map is never copied by slice().
	var size := file.get_64()
	var plain := file.get_buffer(file.get_length() - 8).decompress(size, FileAccess.COMPRESSION_ZSTD)
	var data: Variant = bytes_to_var(plain) if not plain.is_empty() else null
	return data if data is Dictionary else {}


static func keys() -> Dictionary:
	var all: Variant = JSON.parse_string(FileAccess.get_file_as_string(KEYS)) if FileAccess.file_exists(KEYS) else null
	return all if all is Dictionary else {}


static func write(id: String, script_path: String, made: Dictionary) -> int:
	DirAccess.make_dir_recursive_absolute(DIR)
	var all := keys()
	all[id] = key_of(id, script_path)
	FileAccess.open(KEYS, FileAccess.WRITE).store_string(JSON.stringify(all, '\t', true) + '\n')
	var plain := var_to_bytes(made)
	var out := PackedByteArray()
	out.resize(8)
	out.encode_s64(0, plain.size())
	out.append_array(plain.compress(FileAccess.COMPRESSION_ZSTD))
	var file := FileAccess.open(path_of(id), FileAccess.WRITE)
	file.store_buffer(out)
	return out.size()


static func for_place(id: String, script_path: String) -> RefCounted:
	var bake: RefCounted = new()
	if recording: return bake
	if FileAccess.file_exists(script_path) and keys().get(id, '') != key_of(id, script_path): return bake
	bake.parts = read(id)
	return bake


## The part, read back or worked out by `make`.
func keep(part: String, make: Callable) -> Variant:
	var nth: int = _counts.get(part, 0)
	_counts[part] = nth + 1
	var name := '%s_%d' % [part, nth]
	if parts.has(name): return parts[name]
	var made: Variant = make.call()
	# A copy: the place may go on working on what it was given.
	if recording: parts[name] = bytes_to_var(var_to_bytes(made))
	return made
