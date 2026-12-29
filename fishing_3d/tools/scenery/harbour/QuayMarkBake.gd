extends SceneTree
## Regenerate from the procedural source: godot --headless --audio-driver Dummy
## --script res://tools/scenery/harbour/QuayMarkBake.gd ++ write
## Without "write", check the artist-facing source against the shipping bytes.
const Marks:=preload("res://maps/photoreal/harbour/HarbourQuayMarks.gd")
const Baked:=preload("res://maps/Baked.gd")

func _initialize()->void:
	var src:=Marks.raster(Marks.BAKE_ANCHOR)
	var img:Image=src.image
	img.generate_mipmaps()
	var pack:={'anchor':src.oil_anchor,'size':img.get_size(),'format':img.get_format(),'mips':img.has_mipmaps(),'bytes':img.get_data(),'records':src.records}
	var path:=Baked.path_of(Marks.BAKE_ID)
	if 'write' in OS.get_cmdline_user_args():
		# The same size-prefixed zstd Variant representation as Baked.write,
		# but this local sidecar is not a place and has no entry in keys.json.
		var raw:=var_to_bytes(pack)
		var f:=FileAccess.open(path,FileAccess.WRITE)
		if f==null:printerr("Cannot write ",path);quit(1);return
		f.store_64(raw.size());f.store_buffer(raw.compress(FileAccess.COMPRESSION_ZSTD));f.close()
	var actual:=FileAccess.get_sha256(path)
	if actual!=Marks.BAKE_SHA:printerr('Quay mark SHA differs: ',actual,'. After inspecting the regenerated pack, update BAKE_SHA.');quit(1);return
	var read:=Baked.read(Marks.BAKE_ID)
	if read!=pack:printerr("Quay mark pixels/mips/64 records differ. Regenerate: ++ write");quit(1);return
	var hit:=Marks._ready_image(Marks.BAKE_ANCHOR)
	if hit.image.get_data()!=img.get_data() or hit.records!=src.records or hit.oil_anchor!=src.oil_anchor:printerr("Material source mismatch");quit(1);return
	print("QUAY_MARK_BAKE: RGB8 ",img.get_size(),"; ",img.get_mipmap_count()," mips; ",src.records.size()," records; source and cache identical")
	quit()
