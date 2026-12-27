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
const ALSO := {'tidal_flat': ['res://maps/photoreal/TidalShape.gd']}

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
		if FileAccess.file_exists(path): all += FileAccess.get_file_as_string(path).replace('\r\n', '\n')
	return all.sha256_text()


static func read(id: String) -> Dictionary:
	if not FileAccess.file_exists(path_of(id)): return {}
	var raw := FileAccess.get_file_as_bytes(path_of(id))
	if raw.size() < 8: return {}
	var plain := raw.slice(8).decompress(raw.decode_s64(0), FileAccess.COMPRESSION_ZSTD)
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


## One committed destination, only while its synchronous add_child runs. No
## long-lived cache and no decoded payload retained for another Lake.
static var _mount_id:=''
static var _mount_parts:Dictionary={}

static func install(id:String, parts_in:Dictionary, add:Callable)->void:
	var prior_id:=_mount_id
	var prior_parts:=_mount_parts
	_mount_id=id
	_mount_parts=parts_in
	add.call()
	_mount_id=prior_id
	_mount_parts=prior_parts

## Pure I/O + decompression + decoding; caller owns the returned dictionary.
static func read_current(id:String, script_path:String)->Dictionary:
	if FileAccess.file_exists(script_path) and keys().get(id,'')!=key_of(id,script_path): return {}
	return read(id)

static func for_place(id: String, script_path: String) -> RefCounted:
	var bake: RefCounted = new()
	if recording: return bake
	if OS.get_thread_caller_id()==OS.get_main_thread_id() and id==_mount_id:
		bake.parts=_mount_parts
		_mount_id=''
		_mount_parts={}
	else: bake.parts=read_current(id,script_path)
	return bake


## The part, read back or worked out by `make`.
func keep(part: String, make: Callable) -> Variant:
	var nth: int = _counts.get(part, 0)
	_counts[part] = nth + 1
	var name := '%s_%d' % [part, nth]
	if parts.has(name):
		var result:Variant=parts[name]
		# A numbered part is requested exactly once. Keep the key inventory
		# (BakePlaces verifies it) but don't retain a second whole terrain
		# on the active map or destroy all its CPU arrays during departure.
		if not recording: parts[name]=null
		return result
	var made: Variant = make.call()
	if recording: parts[name] = made
	return made
