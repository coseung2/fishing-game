extends "res://tools/CheckedTree.gd"
## CI: (?m)^CARD_TEXTURE_MANIFEST_TRIAL: [1-9]\d* checks, 0 failures$
## The Python drift guard binds each image header to the source SHA. This
## hydrated test separately checks the real imported texture type/dimensions;
## it does not inspect GPU memory or instantiate a map, shader or material.
const Catalog = preload('res://maps/MapCatalog.gd')
const MANIFEST := 'res://maps/card_textures.json'
const CAP := 64 * 1024 * 1024
var checks := 0
var failures := 0

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr('CARD_TEXTURE_MANIFEST_FAIL ', why)

func _initialize() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	if parsed is not Dictionary or parsed.get('version') != 1 or not (parsed.get('maps') is Dictionary and parsed.get('assets') is Dictionary):
		check(false, 'manifest schema')
		finish()
		return
	var maps: Dictionary = parsed.maps
	var assets: Dictionary = parsed.assets
	var ids: Array = Catalog.ids()
	check(maps.size() == ids.size() and maps.keys().all(func(id): return id in ids), 'exact catalog IDs')
	for id: String in ids:
		var list: Variant = maps.get(id)
		if list is not Array or list.is_empty():
			check(false, id + ' has non-empty list')
			continue
		var seen := {}
		for item: Variant in list:
			if item is not Dictionary or item.get('path') is not String or not item.has('gpu_bytes'):
				check(false, id + ' valid entry')
				continue
			var path: String = item.path
			var size: int = int(item.gpu_bytes)
			check(path.begins_with('res://assets/photoreal/') and not '..' in path and path.get_extension() in ['webp', 'png'] and not seen.has(path) and assets.has(path) and size > 0 and size <= CAP, id + ' exact unique texture and cap ' + path)
			seen[path] = true
	for path: String in assets:
		var data: Variant = assets[path]
		if data is not Dictionary or not path.begins_with('res://assets/photoreal/') or '..' in path or not path.get_extension() in ['webp','png']:
			check(false, 'invalid asset receipt ' + path)
			continue
		# Ask for an imported texture only, and release it before the next.
		# No get_image/readback, setter, replacement, shader or scene loading.
		var texture := ResourceLoader.load(path, 'Texture2D') as Texture2D
		check(texture is CompressedTexture2D, 'actual imported Texture2D ' + path)
		if texture != null:
			check(texture.get_width() == int(data.width) and texture.get_height() == int(data.height), 'header/import dimension equality ' + path)
		texture = null
	finish()

func finish() -> void:
	print('CARD_TEXTURE_MANIFEST_TRIAL: %d checks, %d failures' % [checks, failures])
	quit(1 if failures else 0)
