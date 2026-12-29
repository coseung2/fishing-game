extends RefCounted
## Canonical source identity for the desktop pipeline. The release PCK omits
## GLB sources; its immutable baked records have already passed strict CI.
## Manual export bypassing CI is not an equivalent stale-data guarantee.
const SCHEMA:=4
const ID:="estuary_breakwater"
const MAP_SOURCE:="res://maps/EstuaryBreakwater.gd"
const Baked:=preload("res://maps/Baked.gd")
const Bake:=preload("res://maps/photoreal/harbour/HarbourBake.gd")

static func _target(path:String)->String:
	if not ResourceLoader.exists(path):return ""
	var info:=ConfigFile.new()
	if info.load(path+".import")!=OK or not info.has_section("remap"):return ""
	for k:String in info.get_section_keys("remap"):
		if k.begins_with("path."):return ""
	var target:=String(info.get_value("remap","path",""))
	if not target.begins_with("res://.godot/imported/") or ".." in target.split("/") or not target.ends_with(".scn") or not FileAccess.file_exists(target):return ""
	return target

static func _canonical(value:Variant)->Variant:
	if value is Dictionary:
		var result:Dictionary={}
		var keys:Array=value.keys();keys.sort()
		for k in keys:result[k]=_canonical(value[k])
		return result
	if value is Array:
		var result:Array=[]
		for v in value:result.append(_canonical(v))
		return result
	return value

static func _plain(value:Variant)->bool:
	if typeof(value) in [TYPE_OBJECT,TYPE_RID,TYPE_CALLABLE,TYPE_SIGNAL]:return false
	if value is Dictionary:
		for k in value:
			if not k is String and not k is StringName:return false
			if not _plain(value[k]):return false
	if value is Array:
		for item in value:
			if not _plain(item):return false
	return true

static func settings_key(info:ConfigFile)->String:
	if not info.has_section("params") or info.get_value("remap","importer","")!="scene" or info.get_value("remap","type","")!="PackedScene":return ""
	# Custom importer scripts, extracted materials and per-node overrides can
	# have arbitrary extra dependencies. Unsupported inputs use the live reader.
	if info.get_value("params","nodes/root_script",false)!=false or String(info.get_value("params","import_script/path",""))!="" or int(info.get_value("params","materials/extract",0))!=0  :return ""
	var subs:Variant=info.get_value("params","_subresources",{})
	if not subs is Dictionary or not subs.is_empty():return ""
	var values:Dictionary={}
	for k:String in info.get_section_keys("params"):
		var v:Variant=info.get_value("params",k,false)
		if not _plain(v):return ""
		values[k]=null if k=="nodes/root_script" else v
	return fingerprint({"importer":info.get_value("remap","importer"),"version":info.get_value("remap","importer_version",-1),"type":info.get_value("remap","type"),"params":_canonical(values)}).hex_encode()

static func source_files(path:String)->Dictionary:
	var io:=FileAccess.open(path,FileAccess.READ)
	if io==null or io.get_length()<20 or io.get_32()!=0x46546c67 or io.get_32()!=2 or io.get_32()!=io.get_length():return {}
	var n:=io.get_32()
	if io.get_32()!=0x4e4f534a or n<2 or n>2*1024*1024 or n>io.get_length()-20:return {}
	var json:Variant=JSON.parse_string(io.get_buffer(n).get_string_from_utf8())
	if not json is Dictionary:return {}
	for k:String in ["extensionsUsed","extensionsRequired"]:
		var extension:Variant=json.get(k,[])
		if not extension is Array or not extension.is_empty():return {}
	var primary:=FileAccess.get_sha256(path)
	if primary.is_empty():return {}
	var hashes:Dictionary={path:primary}
	# Standard GLB may reference raw image/buffer files, or embed them all.
	# These dependencies are leaves; unknown extensions / URI schemes / custom
	# import scripts are deliberately not cached. Never guess transitive paths.
	for kind:String in ["buffers","images"]:
		var records:Variant=json.get(kind,[])
		if not records is Array:return {}
		for row:Variant in records:
			if not row is Dictionary:return {}
			if not row.has("uri"):continue
			if not row.uri is String:return {}
			var uri:String=row.uri
			if uri.begins_with("data:"):continue # bytes already belong to GLB hash.
			if uri.is_empty() or uri.begins_with("/") or ":" in uri or "\\" in uri or "%" in uri or "?" in uri or "#" in uri or ".." in uri.split("/"):return {}
			var dep:=path.get_base_dir().path_join(uri)
			if dep.get_extension().to_lower() in ["glb","gltf","gd","tscn","scn","res","tres"]:return {}
			var sha:=FileAccess.get_sha256(dep)
			if sha.is_empty():return {}
			hashes[dep]=sha
	return _canonical(hashes)

static func stamp(path:String)->String:
	var target:=_target(path)
	if target.is_empty() or not FileAccess.file_exists(path):return ""
	var info:=ConfigFile.new()
	if info.load(path+".import")!=OK:return ""
	var settings:=settings_key(info)
	if settings.is_empty():return ""
	if info.get_value("deps","source_file","")!=path:return ""
	var dest:Variant=info.get_value("deps","dest_files",[])
	if dest.size()!=1 or dest[0]!=target:return ""
	var hashes:=source_files(path)
	if hashes.is_empty():return ""
	# Ensure the editor's actual imported scene belongs to the current source
	# and its destination checksum. Import option equality is checked above.
	var freshness:=ConfigFile.new()
	var receipt:=target.trim_suffix(".scn")+".md5"
	if freshness.load(receipt)==OK:
		# Godot's import checksum file stores root-level names.
		if freshness.get_value("","source_md5","")!=FileAccess.get_md5(path) or freshness.get_value("","dest_md5","")!=FileAccess.get_md5(target):return ""
	else:return ""
	return fingerprint({"files":hashes,"settings":settings,"engine":Engine.get_version_info().get("hash","")}).hex_encode()

static func _place_key(world:Node)->String:
	if world.has_meta("harbour_import_current_key"):return String(world.get_meta("harbour_import_current_key"))
	var key:=Baked.key_of(ID,MAP_SOURCE) if FileAccess.file_exists("res://project.godot") else Baked.stored_key(ID)
	world.set_meta("harbour_import_current_key",key)
	return key

static func _valid_key(key:String)->bool:
	if key.length()!=64:return false
	for c:int in key.to_utf8_buffer():
		if not (c>=48 and c<=57 or c>=97 and c<=102):return false
	return true

static func _proof(world:Node,path:String)->Dictionary:
	var source:=stamp(path)
	var target:=_target(path)
	# The source GLB closure owns the arrays; any external imported resource
	# not represented by those source bytes is unsupported, so don't cache.
	if source.is_empty() or target.is_empty() or not ResourceLoader.get_dependencies(target).is_empty():return {}
	return {"schema":SCHEMA,"engine":Engine.get_version_info().get("hash",""),"path":path,"source":source,"place_key":_place_key(world)}

static func _matches(world:Node,path:String,proof:Variant)->bool:
	if not proof is Dictionary or proof.get("schema")!=SCHEMA or proof.get("engine")!=Engine.get_version_info().get("hash","") or proof.get("path")!=path:return false
	var place_key:=_place_key(world)
	if not _valid_key(place_key) or proof.get("place_key")!=place_key or not _valid_key(String(proof.get("source",""))):return false
	if FileAccess.file_exists(path):
		return proof.source==stamp(path)
	# A missing source in an editor is never a hit. A packaged release is
	# immutable and its source identity is verified by the strict CI trial.
	if FileAccess.file_exists("res://project.godot") or not FileAccess.file_exists("res://project.binary"):return false
	return not _target(path).is_empty()

static func _note(world:Node,is_hit:bool)->void:
	if world!=null and world.has_meta("harbour_import_probe"):
		var stats:Dictionary=world.get_meta("harbour_import_probe")
		var field:="hits" if is_hit else "reads"
		stats[field]=int(stats.get(field,0))+1

static func checked(world:Node,bucket:String,path:String,make:Callable)->Dictionary:
	if not Bake.available(world):return make.call()
	var live:=[null]
	var pack:=func()->Dictionary:
		_note(world,false)
		var data:Dictionary=make.call()
		live[0]=data
		if not Baked.recording or data.is_empty():return {}
		var proof:=_proof(world,path)
		if proof.is_empty():return {}
		var plain:=var_to_bytes(data)
		var blob:=plain.compress(FileAccess.COMPRESSION_ZSTD)
		return {"proof":proof,"size":plain.size(),"blob":blob,"digest":fingerprint({"proof":proof,"size":plain.size(),"blob":blob})}
	var part:Variant=world.keep("harbour_import_"+bucket+"_"+path.sha256_text(),pack)
	if live[0]!=null:return live[0]
	if part is Dictionary and part.get("size") is int and part["size"]>0 and part["size"]<=32*1024*1024 and part.get("blob") is PackedByteArray and _matches(world,path,part.get("proof")):
		if part.get("digest")==fingerprint({"proof":part.proof,"size":part["size"],"blob":part.blob}):
			var plain:PackedByteArray=part.blob.decompress(part["size"],FileAccess.COMPRESSION_ZSTD)
			if plain.size()==part["size"]:
				var data:Variant=bytes_to_var(plain)
				if data is Dictionary and not data.is_empty():
					_note(world,true)
					return data
	_note(world,false)
	return make.call()

static func fingerprint(data:Dictionary)->PackedByteArray:
	var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes(data))
	return h.finish()
