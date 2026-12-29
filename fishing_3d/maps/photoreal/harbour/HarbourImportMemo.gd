extends RefCounted
## Keep ONLY checked, object-free import results in the existing place bake.
## Bind to actual imported PackedScene bytes and exact dependency bytes. On
## a fresh hit, do not ask the renderer for mesh data OR open the PackedScene
## to re-enumerate unchanged dependencies. Any unsupported import, changed
## fingerprint, incomplete stamp or damaged payload runs the original reader.
const SCHEMA:=3 # Bump when the checked reader or proof format changes.
const Baked:=preload("res://maps/Baked.gd")
const Bake:=preload("res://maps/photoreal/harbour/HarbourBake.gd")

static func _target(path:String)->String:
	if not ResourceLoader.exists(path):return ""
	var info:=ConfigFile.new()
	if info.load(path+".import")!=OK or not info.has_section("remap"):return ""
	for k:String in info.get_section_keys("remap"):
		if k.begins_with("path."):return ""
	var target:=String(info.get_value("remap","path",""))
	if not target.begins_with("res://.godot/imported/") or not target.ends_with(".scn") or not FileAccess.file_exists(target):return ""
	return target

static func _proof(path:String)->Dictionary:
	var target:=_target(path)
	if target.is_empty():return {}
	var paths:Array[String]=[target]
	var i:=0
	while i<paths.size():
		for entry:String in ResourceLoader.get_dependencies(paths[i]):
			var dep:=entry.get_slice("::",entry.get_slice_count("::")-1)
			if dep.begins_with("uid://"):dep=ResourceUID.get_id_path(ResourceUID.text_to_id(dep))
			# A remapped external dependency could select a different import
			# in the export. Avoid caching rather than guessing its target.
			if not dep.begins_with("res://") or ".." in dep.split("/") or not FileAccess.file_exists(dep) or FileAccess.file_exists(dep+".import") or FileAccess.file_exists(dep+".remap"):return {}
			if not paths.has(dep):paths.append(dep)
		i+=1
	paths.sort()
	var hashes:Dictionary={}
	for p:String in paths:
		var digest:=FileAccess.get_sha256(p)
		if digest.is_empty():return {}
		hashes[p]=digest
	return {"schema":SCHEMA,"engine":Engine.get_version_info().get("hash",""),"target":target,"files":hashes}

static func stamp(path:String)->String:
	var p:=_proof(path)
	return "" if p.is_empty() else fingerprint(p).hex_encode()

static func _matches(path:String,proof:Variant)->bool:
	if not proof is Dictionary or proof.get("schema")!=SCHEMA or proof.get("engine")!=Engine.get_version_info().get("hash",""):return false
	var target:=_target(path)
	if target.is_empty() or proof.get("target")!=target or not proof.get("files") is Dictionary or not proof.files.has(target):return false
	for p:Variant in proof.files:
		if not p is String or not p.begins_with("res://") or ".." in p.split("/") or not FileAccess.file_exists(p):return false
		if p!=target and (FileAccess.file_exists(p+".import") or FileAccess.file_exists(p+".remap")):return false
		var digest:=FileAccess.get_sha256(p)
		if digest.is_empty() or proof.files[p]!=digest:return false
	return true

static func checked(world:Node,bucket:String,path:String,make:Callable)->Dictionary:
	if not Bake.available(world):return make.call()
	var live:=[null]
	var pack:=func()->Dictionary:
		var data:Dictionary=make.call()
		live[0]=data
		if not Baked.recording or data.is_empty():return {}
		var proof:=_proof(path)
		if proof.is_empty():return {}
		# Verify the compressed payload, rather than reserializing large vertex
		# arrays on every visit. Baked also keeps the compressed block opaque
		# until this specific import result is requested.
		var plain:=var_to_bytes(data)
		var blob:=plain.compress(FileAccess.COMPRESSION_ZSTD)
		return {"proof":proof,"size":plain.size(),"blob":blob,
			"digest":fingerprint({"proof":proof,"size":plain.size(),"blob":blob})}
	var part:Variant=world.keep("harbour_import_"+bucket+"_"+path.sha256_text(),pack)
	if live[0]!=null:return live[0]
	if part is Dictionary and part.get("size") is int and part["size"]>0 and part["size"]<=32*1024*1024 and part.get("blob") is PackedByteArray and _matches(path,part.get("proof")):
		if part.get("digest")==fingerprint({"proof":part.proof,"size":part["size"],"blob":part.blob}):
			var plain:PackedByteArray=part.blob.decompress(part["size"],FileAccess.COMPRESSION_ZSTD)
			if plain.size()==part["size"]:
				var data:Variant=bytes_to_var(plain)
				if data is Dictionary and not data.is_empty():return data
	return make.call()


static func fingerprint(data:Dictionary)->PackedByteArray:
	var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes(data))
	return h.finish()
