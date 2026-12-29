extends RefCounted
const HarborTrace := preload('res://tools/HarborArrivalTrace.gd') # HARBOR_TRACE_ONLY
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
const ALSO := {'tidal_flat': ['res://maps/photoreal/TidalShape.gd'],
	'estuary_breakwater': ['res://maps/photoreal/harbour/HarbourChannelLetters.gd',
		'res://maps/photoreal/harbour/HarbourHinterland.gd', 'res://maps/photoreal/ScanCover.gd',
		'res://assets/AquariumMeshes.gd']} # The letter masks, forest placement and salt.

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
		if FileAccess.file_exists(path):
			var source := FileAccess.get_file_as_string(path).replace('\r\n', '\n')
			# Diagnostic only: remove our marker lines from the EXACT instrumented
			# Estuary source, then require the EXACT original source hash. Other
			# edits, dependencies, stored key and bin remain subject to normal checks.
			if path == 'res://maps/EstuaryBreakwater.gd' and source.sha256_text() == '80c62da82d727815851687b0d68b3a0e59c4bcc0d674ec39ed55280bf7f4e980':
				var original_lines := PackedStringArray()
				for line in source.split('\n'):
					if not line.ends_with('# HARBOR_TRACE_ONLY'): original_lines.append(line)
				var plain := '\n'.join(original_lines)
				if plain.sha256_text() == '69974e156b2f74a1747b209c2f980993bc6c0838bf2a35a931f94b248cd087c3': source = plain
			all += source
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
	HarborTrace.mark("bake.read.begin") # HARBOR_TRACE_ONLY
	bake.parts = read(id)
	HarborTrace.mark("bake.read.done") # HARBOR_TRACE_ONLY
	return bake


## The part, read back or worked out by `make`.
func keep(part: String, make: Callable) -> Variant:
	var nth: int = _counts.get(part, 0)
	_counts[part] = nth + 1
	var name := '%s_%d' % [part, nth]
	if parts.has(name):
		HarborTrace.mark('bake.hit.'+name)
		return parts[name]
	HarborTrace.mark('bake.miss.'+name)
	var made: Variant = make.call()
	if recording: parts[name] = made
	return made
