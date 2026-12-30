extends RefCounted
## What a place works out the same way every time (the shape of its ground, its
## far hills, where every stone lies), worked out once by tools/BakePlaces.gd
## and read back from maps/baked/<id>.bin.
##
## In the project the file only counts while the sources it was made from are
## unchanged; otherwise the place is worked out afresh and looks as its code
## says. An exported game carries no sources and trusts the file, so
## tests/BakedPlacesTrial.gd fails on one that is out of date.
## The source fingerprint is kept in the accompanying <id>.key; baking one
## place never rewrites another place's key.

const DIR := 'res://maps/baked/'
const SHARED := ['res://maps/MapBase.gd', 'res://maps/photoreal/GroundPatch.gd', 'res://maps/photoreal/ScanDress.gd', 'res://maps/photoreal/ScanHills.gd',
	'res://maps/photoreal/ScanTrees.gd']

## And what one place alone is worked out from, beside its own script and look.
## Text only: bake a place again by hand when a model its parts stand on changes.
const ALSO := {'sanbit_reservoir': ['res://maps/photoreal/SanbitHeadland.gd',
		'res://maps/Fidelity.gd', 'res://assets/photoreal/sanbit_hills_dem.json'],
	'amazon_blackwater': ['res://maps/photoreal/IgapoTrees.gd', 'res://maps/photoreal/AmazonRidges.gd',
		'res://maps/Fidelity.gd'],
	'tidal_flat': ['res://maps/photoreal/TidalShape.gd', 'res://maps/photoreal/TidalPlants.gd',
		'res://maps/photoreal/TidalWorks.gd', 'res://maps/photoreal/TidalNetMotor.gd', 'res://maps/photoreal/TidalNear.gd',
		'res://maps/photoreal/Wetland.gd',
		'res://maps/photoreal/TidalOuter.gd', 'res://maps/photoreal/Ecotope.gd', 'res://maps/TidalWeir.gd', 'res://maps/photoreal/weir_wall.json',
		'res://maps/TidalWorms.gd', 'res://scripts/fishing/WormDig.gd', 'res://scripts/fishing/Weir.gd',
		'res://maps/Fidelity.gd', 'res://assets/AquariumMeshes.gd',
		'res://maps/photoreal/Timber.gd', 'res://assets/photoreal/tidal_worms/worm/ragworm_whole.tscn',
		'res://assets/photoreal/tidal_worms/worm/ragworm_fragment.tscn', 'res://assets/photoreal/tidal_worms/pit/cut_scoop.tscn',
		'res://assets/photoreal/tidal_worms/pit/cut_slump.tscn'],
	'mist_valley': ['res://maps/photoreal/mist/MistFallsMassif.gd', 'res://maps/photoreal/mist/MistFallsMeshLOD.gd',
		'res://maps/photoreal/mist/MistFallsFlow.gd', 'res://maps/photoreal/mist/MistFallsHalfShelf.gd',
		'res://maps/photoreal/Timber.gd', 'res://maps/photoreal/MistPavilionStone.gd', 'res://assets/AquariumMeshes.gd',
		'res://maps/photoreal/mist/MistGraniteLandform.gd', 'res://maps/photoreal/mist/MistPlantSeat.gd',
		'res://maps/photoreal/mist/MistCoverBudget.gd', 'res://maps/photoreal/ScanCover.gd',
		'res://maps/photoreal/MistWaterPlates.gd', 'res://maps/photoreal/BankFace.gd',
		'res://maps/photoreal/mist/MistLedgeRoots.gd', 'res://maps/photoreal/mist/MistWaterfallCliff.gd',
		'res://maps/Fidelity.gd', 'res://assets/photoreal/sanbit_hills_dem.json'],
	'jeju_rocks': ['res://maps/photoreal/JejuOffshoreIslands.gd', 'res://maps/photoreal/Columns.gd', 'res://maps/photoreal/Timber.gd',
		'res://maps/Fidelity.gd', 'res://maps/photoreal/JejuColumns.gd',
		'res://maps/photoreal/JejuSeaStacks.gd', 'res://maps/RockKit.gd',
		'res://maps/photoreal/DryWall.gd', 'res://maps/photoreal/SeaWaves.gd'],
	'fuji_lake': ['res://maps/photoreal/TreeFeet.gd',
		'res://maps/Fidelity.gd', 'res://maps/photoreal/ScanCover.gd'],
	'solgae_bend': ['res://maps/photoreal/BankFace.gd', 'res://maps/photoreal/SolgaeBankRoots.gd', 'res://maps/photoreal/SolgaeDress.gd',
		'res://maps/Fidelity.gd', 'res://maps/StreamCourse.gd',
		'res://assets/photoreal/sanbit_hills_dem.json'],
	'casimbu_riffle': ['res://maps/photoreal/CasimbuIslandShrubs.gd', 'res://maps/photoreal/ScanCover.gd', 'res://maps/photoreal/CasimbuGrass.gd', 'res://maps/photoreal/CasimbuGround.gd',
		'res://maps/photoreal/CasimbuTrees.gd', 'res://maps/photoreal/CasimbuRootBase.gd', 'res://maps/photoreal/CasimbuLeaves.gd',
		'res://maps/photoreal/CasimbuLeafBlades.gd', 'res://maps/photoreal/CasimbuOuterRidges.gd', 'res://maps/photoreal/CasimbuRapidsBed.gd',
		'res://maps/photoreal/CasimbuTurtleBody.gd', 'res://maps/photoreal/WornStone.gd', 'res://assets/AquariumMeshes.gd',
		'res://maps/photoreal/CasimbuCanoe.gd', 'res://maps/photoreal/CasimbuFalls.gd', 'res://maps/photoreal/CasimbuForestLayers.gd',
		'res://maps/photoreal/CasimbuProps.gd', 'res://assets/Props.gd', 'res://maps/CasimbuSightView.gd',
		'res://assets/photoreal/tropical/casimbu_mid.json', 'res://assets/photoreal/tropical/sprays.json',
		'res://maps/Fidelity.gd', 'res://maps/PlainShapes.gd',
		'res://scripts/fishing/SightFish.gd'],
	'cypress_bayou': ['res://maps/YoyoBayou.gd', 'res://scripts/fishing/Spots.gd', 'res://maps/photoreal/CypressGround.gd',
		'res://maps/photoreal/CypressTrees.gd', 'res://maps/photoreal/CypressRootShapes.gd',
		'res://maps/photoreal/CypressMossCurtain.gd', 'res://maps/photoreal/CypressProps.gd',
		'res://maps/photoreal/CypressDebris.gd', 'res://maps/photoreal/CypressOuterEcotopes.gd', 'res://maps/photoreal/CypressRidges.gd', 'res://maps/photoreal/Ecotope.gd',
		'res://maps/photoreal/CypressLooseRoots.gd', 'res://assets/photoreal/cypress/trees/sprays.json',
		'res://maps/Fidelity.gd', 'res://maps/WaterBlocks.gd',
		'res://maps/photoreal/NatureKit.gd', 'res://maps/photoreal/Wetland.gd',
		'res://maps/photoreal/ScanCover.gd', 'res://scripts/fishing/Yoyo.gd',
		'res://assets/photoreal/nature/kit.json'],
	'estuary_breakwater': ['res://maps/photoreal/harbour/HarbourChannelLetters.gd',
		'res://maps/photoreal/harbour/HarbourHinterland.gd', 'res://maps/photoreal/ScanCover.gd',
		'res://assets/AquariumMeshes.gd', 'res://maps/photoreal/Harbour.gd',
		'res://maps/photoreal/harbour/HarbourDockGear.gd', 'res://maps/photoreal/harbour/HarbourFisheryModel.gd',
		'res://maps/photoreal/harbour/HarbourVillage.gd', 'res://maps/photoreal/harbour/HarbourImportMemo.gd',
		'res://assets/photoreal/harbour_village_facade_862/FacadeFit862.gd',
		'res://assets/photoreal/harbour_shop_facade_887/ShopFit887.gd',
		'res://maps/photoreal/harbour/HarbourBake.gd', 'res://maps/photoreal/harbour/HarbourRailWeld.gd',
		'res://maps/photoreal/Timber.gd', 'res://maps/photoreal/harbour/HarbourConcreteWear.gd',
		'res://maps/photoreal/harbour/HarbourFacade.gd', 'res://maps/photoreal/harbour/HarbourFishingHull.gd',
		'res://maps/photoreal/harbour/HarbourParapet.gd',
		'res://maps/Fidelity.gd', 'res://maps/photoreal/SeaWaves.gd',
		'res://maps/photoreal/harbour/HarbourTetra.gd', 'res://maps/photoreal/MarketStall.gd',
		'res://maps/photoreal/harbour/HarbourAngler.gd', 'res://maps/photoreal/harbour/HarbourSkiff.gd',
		'res://maps/photoreal/harbour/HarbourFisheryArchitecture.gd',
		'res://maps/photoreal/harbour/HarbourQuayMarks.gd', 'res://maps/photoreal/Columns.gd'],
	'open_sea': ['res://maps/Fidelity.gd', 'res://maps/photoreal/SeaWaves.gd',
		'res://maps/photoreal/OffshoreRock.gd', 'res://maps/photoreal/CharterBoat.gd',
		'res://assets/AquariumMeshes.gd']} # Solbaram geometry, placement and surface generators.

## Set by the tool: parts are kept for writing instead of read.
static var recording := false

var parts := {}
var _counts := {}


static func path_of(id: String, dir: String = DIR) -> String:
	return dir.path_join(id + '.bin')


static func key_path_of(id: String, dir: String = DIR) -> String:
	return dir.path_join(id + '.key')


## One number for everything a place's parts are worked out from. Line endings
## do not count: they differ between checkouts.
static func key_of(id: String, script_path: String) -> String:
	var all := ''
	for path: String in SHARED + [script_path, 'res://maps/photoreal/%s.json' % id] + ALSO.get(id, []):
		if not FileAccess.file_exists(path): continue
		all += FileAccess.get_file_as_string(path).replace('\r\n', '\n')
	return all.sha256_text()


static func read(id: String, dir: String = DIR) -> Dictionary:
	if not FileAccess.file_exists(path_of(id, dir)): return {}
	var file := FileAccess.open(path_of(id, dir), FileAccess.READ)
	if file == null or file.get_length() < 8: return {}
	# Read the size prefix separately so the compressed map is never copied by slice().
	var size := file.get_64()
	var plain := file.get_buffer(file.get_length() - 8).decompress(size, FileAccess.COMPRESSION_ZSTD)
	var data: Variant = bytes_to_var(plain) if not plain.is_empty() else null
	return data if data is Dictionary else {}


## Read only the requested place's fingerprint on the arrival path.
## Missing or malformed files are never accepted, in either source or export.
static func stored_key(id: String, dir: String = DIR) -> String:
	if not id.is_valid_identifier(): return ""
	var path := key_path_of(id, dir)
	if not FileAccess.file_exists(path): return ""
	var value := FileAccess.get_file_as_string(path).strip_edges()
	if value.length() != 64: return ""
	for digit: int in value.to_utf8_buffer():
		if not (digit >= 48 and digit <= 57 or digit >= 97 and digit <= 102): return ""
	return value


## Inventory for the bake verification tools, not a shared update file.
static func keys(dir: String = DIR) -> Dictionary:
	var all := {}
	if not DirAccess.dir_exists_absolute(dir): return all
	for filename: String in DirAccess.get_files_at(dir):
		if not filename.ends_with('.key'): continue
		var id := filename.trim_suffix('.key')
		var value := stored_key(id, dir)
		if not value.is_empty(): all[id] = value
	return all


## The optional directory is used by isolated tests with synthetic parts.
static func write(id: String, script_path: String, made: Dictionary, dir: String = DIR) -> int:
	if not id.is_valid_identifier() or DirAccess.make_dir_recursive_absolute(dir) != OK: return 0
	var plain := var_to_bytes(made)
	var out := PackedByteArray()
	out.resize(8)
	out.encode_s64(0, plain.size())
	out.append_array(plain.compress(FileAccess.COMPRESSION_ZSTD))
	var file := FileAccess.open(path_of(id, dir), FileAccess.WRITE)
	if file == null: return 0
	file.store_buffer(out)
	file.flush()
	if file.get_error() != OK: return 0
	file.close()
	# Publish the source fingerprint only after its own binary was written.
	var receipt := FileAccess.open(key_path_of(id, dir), FileAccess.WRITE)
	if receipt == null: return 0
	receipt.store_line(key_of(id, script_path))
	receipt.flush()
	return out.size() if receipt.get_error() == OK else 0


static func for_place(id: String, script_path: String, dir: String = DIR) -> RefCounted:
	var bake: RefCounted = new()
	if recording: return bake
	var key := stored_key(id, dir)
	if key.is_empty(): return bake
	if FileAccess.file_exists(script_path) and key != key_of(id, script_path): return bake
	bake.parts = read(id, dir)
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
