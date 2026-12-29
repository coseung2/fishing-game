extends "res://tools/CheckedTree.gd"
## CI: (?m)^HARBOUR_IMPORT_MEMO_TRIAL: [1-9]\d* checks, 0 failures$
## The default is a strict shipping-data check. Source-only review can run
## ++ allow_unbaked before the required official place rebake.
const Baked:=preload("res://maps/Baked.gd")
const Memo:=preload("res://maps/photoreal/harbour/HarbourImportMemo.gd")
const Fishery:=preload("res://maps/photoreal/harbour/HarbourFisheryModel.gd")
const Village:=preload("res://maps/photoreal/harbour/HarbourVillage.gd")
const PATH:="res://assets/photoreal/harbour_village_facade_862/equipment_corner_balcony_far.glb"

class Keeper extends Node3D:
	var place_id:="estuary_breakwater"
	var bake:=Baked.new()
	func keep(kind:String,make:Callable)->Variant: return bake.keep(kind,make)

var checks:=0
var failures:=0
var calls:=0
func _initialize()->void: run.call_deferred()
func check(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("HARBOUR_IMPORT_MEMO_FAIL ",what)

func sample()->Dictionary:
	calls+=1
	return {"pose":Transform3D.IDENTITY,"vertices":PackedVector3Array([Vector3.ZERO,Vector3.ONE])}

func kit_digest(v)->PackedByteArray:
	return Memo.fingerprint({"assets":v._assets,"room":v._room758_active,"window":v._window_kit_active,
		"masonry":v._masonry_kit_active,"inserts":v._window_insert_cache758,"facade":v._facade862.assets if v._facade862!=null else {}})

func rehash(row:Dictionary)->void:
	row.digest=Memo.fingerprint({"proof":row.proof,"size":row["size"],"blob":row.blob})

func source_controls()->void:
	var a:=ConfigFile.new();var b:=ConfigFile.new()
	var first:='[remap]\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\nuid="one"\npath="local-a"\n[params]\nmeshes/generate_lods=true\nnodes/root_scale=1.0\n'
	var second:='[remap]\ntype="PackedScene"\nimporter_version=1\nimporter="scene"\nuid="two"\npath="local-b"\n[params]\nnodes/root_scale=1.0\nmeshes/generate_lods=true\n'
	check(a.parse(first)==OK and b.parse(second.replace("\n","\r\n"))==OK,"normalization fixture")
	check(not Memo.settings_key(a).is_empty() and Memo.settings_key(a)==Memo.settings_key(b),"UID/path/CRLF/order don't affect import settings")
	b.set_value("params","meshes/generate_lods",false)
	check(Memo.settings_key(a)!=Memo.settings_key(b),"actual importer option changes identity")
	b.set_value("params","import_script/path","res://unknown.gd")
	check(Memo.settings_key(b).is_empty(),"custom importer is not trusted")

	var dir:="user://harbour_import_dependency_trial"
	DirAccess.make_dir_recursive_absolute(dir)
	var path:=dir+"/sample.glb"
	var j:=JSON.stringify({"asset":{"version":"2.0"},"buffers":[{"uri":"buffer.bin","byteLength":2}],"images":[{"uri":"texture.png"}]}).to_utf8_buffer()
	while j.size()%4:j.append(32)
	var f:=FileAccess.open(path,FileAccess.WRITE)
	f.store_32(0x46546c67);f.store_32(2);f.store_32(20+j.size());f.store_32(j.size());f.store_32(0x4e4f534a);f.store_buffer(j);f.close()
	FileAccess.open(dir+"/buffer.bin",FileAccess.WRITE).store_buffer(PackedByteArray([1,2]))
	FileAccess.open(dir+"/texture.png",FileAccess.WRITE).store_buffer(PackedByteArray([3,4,5]))
	var before:=Memo.source_files(path)
	check(before.size()==3,"GLB and two standard relative source dependencies")
	FileAccess.open(dir+"/buffer.bin",FileAccess.WRITE).store_buffer(PackedByteArray([1,3]))
	check(Memo.source_files(path)!=before,"external buffer bytes change identity")
	FileAccess.open(dir+"/buffer.bin",FileAccess.WRITE).store_buffer(PackedByteArray([1,2]))
	check(Memo.source_files(path)==before,"identical source dependency restored")
	FileAccess.open(dir+"/texture.png",FileAccess.WRITE).store_buffer(PackedByteArray([3,4,6]))
	check(Memo.source_files(path)!=before,"external image bytes change identity")
	DirAccess.remove_absolute(dir+"/texture.png")
	check(Memo.source_files(path).is_empty(),"missing source dependency fails closed")

# Same authored sources give a canonical baked result. Across OS/renderer,
# Godot normal and tangent decoding may differ at the final float ULP only.
# Observed max vector 1.333e-7, max scalar 5.96e-8. Do not tolerate any
# other field/array/vertex/UV/index/color/transform/bounds difference.
static func same_entry(a:Dictionary,b:Dictionary)->bool:
	if a.keys()!=b.keys():return false
	for k in a:
		if k!="slices":
			if a[k]!=b[k]:return false
			continue
		if a.slices.size()!=b.slices.size():return false
		for i in a.slices.size():
			var x:Dictionary=a.slices[i];var y:Dictionary=b.slices[i]
			if x.keys()!=y.keys():return false
			for field in x:
				if field!="arrays":
					if x[field]!=y[field]:return false
					continue
				if x.arrays.size()!=y.arrays.size():return false
				for slot in x.arrays.size():
					var xa:Variant=x.arrays[slot];var ya:Variant=y.arrays[slot]
					if xa==ya:continue
					if slot==Mesh.ARRAY_NORMAL and xa is PackedVector3Array and ya is PackedVector3Array and xa.size()==ya.size():
						for vi in xa.size():
							if not xa[vi].is_finite() or not ya[vi].is_finite() or xa[vi].distance_to(ya[vi])>1e-6:return false
					elif slot==Mesh.ARRAY_TANGENT and xa is PackedFloat32Array and ya is PackedFloat32Array and xa.size()==ya.size():
						for vi in xa.size():
							if not is_finite(xa[vi]) or not is_finite(ya[vi]) or absf(xa[vi]-ya[vi])>1e-6:return false
					else:return false
	return true

# The existing exact cache proof is still the only gate. Batch staging
# must not survive its owner, nor accept a record changed after the worker
# checked it. Use four actual shipping source records, not synthetic timing.
func prefetch_controls(parts:Dictionary)->void:
	var picked:Dictionary={}
	var requests:Array=[]
	for k:String in parts:
		if not k.begins_with("harbour_import_"):continue
		var part:Variant=parts[k]
		if not part is Dictionary or not part.get("proof") is Dictionary:continue
		var path:String=part.proof.path
		var suffix:="_"+path.sha256_text()+"_0"
		if not k.ends_with(suffix):continue
		var bucket:=k.trim_prefix("harbour_import_").trim_suffix(suffix)
		picked[k]=part.duplicate(true)
		requests.append([bucket,path,k])
		if requests.size()==4:break
	check(requests.size()==4,"four actual shipping records for staged controls")
	if requests.size()!=4:return
	var world:=Keeper.new()
	world.bake.parts=picked
	world.set_meta("harbour_import_probe",{"hits":0,"reads":0})
	Memo.prefetch(world,requests)
	check(world.has_meta(Memo.PREFETCH_META) and world.get_meta(Memo.PREFETCH_META).size()==4,"four actual records staged with exact proofs")
	# Mutate the actual holder after staging: the workers' private snapshots
	# must never be accepted in place of a changed/damaged live record.
	var bad:Dictionary=world.bake.parts[requests[0][2]]
	var blob:PackedByteArray=bad.blob
	blob[0]^=1;bad.blob=blob
	world.bake.parts.erase(requests[1][2])
	for row:Array in requests:
		Memo.checked(world,row[0],row[1],func()->Dictionary:return {"fallback":true})
	var probe:Dictionary=world.get_meta("harbour_import_probe")
	check(probe.hits==2 and probe.reads==2 and probe.get("prefetched",0)==2,"damaged and missing after-stage records fall back; other two staged hits")
	Memo.clear_prefetch(world)
	check(not world.has_meta(Memo.PREFETCH_META),"staged snapshot removed")
	world.free()
	world=Keeper.new()
	world.bake.parts={}
	for row:Array in requests:world.bake.parts[row[2]]=parts[row[2]].duplicate(true)
	bad=world.bake.parts[requests[0][2]]
	bad.proof.source="0".repeat(64)
	rehash(bad)
	world.set_meta("harbour_import_probe",{"hits":0,"reads":0})
	Memo.prefetch(world,requests)
	for row:Array in requests:
		Memo.checked(world,row[0],row[1],func()->Dictionary:return {"fallback":true})
	probe=world.get_meta("harbour_import_probe")
	check(probe.hits==3 and probe.reads==1 and probe.get("prefetched",0)==3,"stale source before staging rejects exact proof")
	Memo.clear_prefetch(world)
	world.free()

# Exactly the three near window inserts used by both production plans;
# far variants are on-demand live geometry, not shipping memo requirements.
func insert_keys()->Array:
	var out:=[]
	for style:String in ["linen_tasklamp","pantry_sconce","reed_pendant"]:
		var path:="res://assets/photoreal/harbour_window_inserts_758/"+style+"_near.glb"
		out.append(Memo._record_key("village_insert758",path)+"_0")
	return out

func fishery_keys()->Array:
	var out:=[]
	for kind:String in Fishery.SPECS:
		var path:=Fishery.ROOT+str(Fishery.SPECS[kind].file)
		out.append(Memo._record_key("fishery_"+kind,path)+"_0")
	return out

func same_fishery(a:Dictionary,b:Dictionary)->bool:
	if a.keys()!=b.keys():return false
	for tag:String in Fishery.TAGS:
		if not a.has(tag) or not b.has(tag):return false
		if not same_entry({"slices":[{"arrays":a[tag]}]},{"slices":[{"arrays":b[tag]}]}):return false
	return true

func fishery_build(w:Node3D,inputs:Array)->Dictionary:
	return Fishery._baked_surfaces(w,inputs[0],inputs[1],inputs[2],inputs[3],inputs[4],inputs[5])

func valid_fishery_inputs(a:Variant,kind:String)->bool:
	if not a is Array or a.size()!=6 or a[0]!=kind or not a[1] is Transform3D or not a[2] is Vector2 or not a[3] is int or not a[4] is float or not a[5] is Array:return false
	for opening:Variant in a[5]:
		if not opening is Dictionary or not opening.get("turn") is Transform3D:return false
		for field:String in ["x","mid","deep","width","height"]:
			if not opening.get(field) is float:return false
	return Fishery.can_place(kind,a[2],a[3],a[4])

func fishery_hit(parts:Dictionary,inputs:Array,expected:Dictionary,hits:int,reads:int,label:String)->void:
	var w:=Keeper.new()
	w.bake.parts=parts
	w.set_meta("harbour_import_probe",{"hits":0,"reads":0})
	var got:=fishery_build(w,inputs)
	var probe:Dictionary=w.get_meta("harbour_import_probe")
	check(not got.is_empty() and same_fishery(got,expected) and probe.hits==hits and probe.reads==reads,label)
	w.free()

# Independently rebuild both actual GLBs, including the full world-space
# placement and strip plan stored in the record. The same existing v4 source
# proof and digest are required; the hit path must never read the mesh again.
func fishery_records(parts:Dictionary={},shipping:=false)->void:
	for kind:String in Fishery.SPECS:
		var spec:Dictionary=Fishery.SPECS[kind]
		var path:=Fishery.ROOT+str(spec.file)
		var k:=Memo._record_key("fishery_"+kind,path)+"_0"
		var inputs:Array=[kind,Transform3D(Basis(Vector3.UP,PI),Vector3(17.4,4.78,41.4)),spec.size,spec.floors,spec.storey,[]]
		var windows:=Fishery.openings(inputs[1],inputs[2],inputs[3],inputs[4],0 if kind=="AuctionHall" else 1)
		inputs[5]=windows if kind=="AuctionHall" else windows.slice(0,1)
		var actual:Dictionary={}
		if shipping:
			var key:=Baked.key_of("estuary_breakwater","res://maps/EstuaryBreakwater.gd")
			actual=Memo._decoded(parts.get(k),path,key)
			check(valid_fishery_inputs(actual.get("input"),kind),"shipping "+kind+" exact v4 proof and inputs")
			if not valid_fishery_inputs(actual.get("input"),kind):continue
			inputs=actual.input
		var w:=Keeper.new()
		Baked.recording=true
		var fresh:=fishery_build(w,inputs)
		Baked.recording=false
		check(Fishery._part_valid({"input":inputs,"surfaces":fresh},inputs) and w.bake.parts.has(k),"fresh "+kind+" geometry and named memo record")
		if fresh.is_empty() or not w.bake.parts.has(k):
			w.free()
			continue
		var record:Dictionary=w.bake.parts[k]
		var saved:Dictionary=bytes_to_var(var_to_bytes(w.bake.parts))
		check(record.get("proof") is Dictionary and not record.proof.is_empty() and record.proof==Memo._proof(w,path),"fresh "+kind+" source/import/engine/place proof")
		if shipping:
			check(Fishery._part_valid(actual,inputs) and same_fishery(actual.surfaces,fresh) and parts[k].proof==record.proof,"shipping "+kind+" full actual geometry equals fresh")
			saved={k:parts[k]}
		w.free()
		fishery_hit(saved,inputs,fresh,1,0,kind+" valid memo, no geometry callback")
		if shipping:continue
		var changed:=inputs.duplicate(true)
		var tf:Transform3D=changed[1];tf.origin.x+=.025;changed[1]=tf
		var moved:=fishery_build(null,changed)
		check(not same_fishery(moved,fresh),kind+" pose control actually changes geometry")
		fishery_hit(saved,changed,moved,1,0,kind+" changed placement falls back to exact live geometry")
		changed=inputs.duplicate(true);changed[5]=[]
		var unstripped:=fishery_build(null,changed)
		check(not same_fishery(unstripped,fresh),kind+" strip control actually changes geometry")
		fishery_hit(saved,changed,unstripped,1,0,kind+" changed strip falls back to exact live geometry")
		var damaged:=saved.duplicate(true)
		var blob:PackedByteArray=damaged[k].blob;blob[0]^=1;damaged[k].blob=blob
		fishery_hit(damaged,inputs,fresh,0,1,kind+" damaged blob falls back")
		damaged=saved.duplicate(true);damaged[k].proof.source="0".repeat(64);rehash(damaged[k])
		fishery_hit(damaged,inputs,fresh,0,1,kind+" stale source falls back")
		fishery_hit({},inputs,fresh,0,1,kind+" missing memo falls back")
		damaged=saved.duplicate(true)
		var data:Dictionary=bytes_to_var(damaged[k].blob.decompress(damaged[k]["size"],FileAccess.COMPRESSION_ZSTD))
		data.surfaces.erase("wall")
		var plain:=var_to_bytes(data)
		damaged[k]["size"]=plain.size()
		damaged[k].blob=plain.compress(FileAccess.COMPRESSION_ZSTD)
		rehash(damaged[k])
		fishery_hit(damaged,inputs,fresh,1,0,kind+" valid envelope with malformed geometry falls back")
		print("HARBOUR_FISHERY_MEMO ",kind," raw=",record["size"]," packed=",record.blob.size()," old_serialized=",var_to_bytes({"key":PackedByteArray(),"surfaces":fresh}).size())

func strict_shipping(fresh:Dictionary)->void:
	var parts:=Baked.read("estuary_breakwater")
	var count:=0
	for k:String in parts:
		if k.begins_with("harbour_import_"):count+=1
	check(Baked.stored_key("estuary_breakwater")==Baked.key_of("estuary_breakwater","res://maps/EstuaryBreakwater.gd"),"official place source key current")
	check(count==93,"shipping place contains original 88, three near inserts and two fishery records")
	var named:=fresh.keys()+fishery_keys()
	var unknown:=0
	for k:String in parts:
		if k.begins_with("harbour_import_") and k not in named:unknown+=1
	check(unknown==0,"no unknown import memo records")
	for k:String in fishery_keys():check(parts.has(k),"exact shipping fishery record "+k)
	for k:String in insert_keys():check(parts.has(k),"exact shipping near insert record "+k)
	var usable:=0;var same:=0;var inserts:=0;var inserts_same:=0
	for k:String in fresh:
		var part:Variant=parts.get(k)
		if not part is Dictionary or part.get("proof")!=fresh[k].get("proof"):continue
		if not part.get("size") is int or part["size"]<=0 or part["size"]>32*1024*1024 or not part.get("blob") is PackedByteArray:continue
		if part.get("digest")!=Memo.fingerprint({"proof":part.proof,"size":part["size"],"blob":part.blob}):continue
		if k in insert_keys():inserts+=1
		else:usable+=1
		var a:Variant=bytes_to_var(part.blob.decompress(part["size"],FileAccess.COMPRESSION_ZSTD))
		var b:Variant=bytes_to_var(fresh[k].blob.decompress(fresh[k]["size"],FileAccess.COMPRESSION_ZSTD))
		if a is Dictionary and b is Dictionary and same_entry(a,b):
			if k in insert_keys():inserts_same+=1
			else:same+=1
	check(usable==88,"actual shipping proofs match current source/params/deps/engine/key and integrity")
	check(same==88,"actual shipping arrays semantically identical (only normal/tangent ULP tolerance)")
	check(inserts==3 and inserts_same==3,"all three shipping near inserts exact proof and geometry")
	fishery_records(parts,true)
	var w:=Keeper.new();w.bake.parts=parts;w.set_meta("harbour_import_probe",{"hits":0,"reads":0})
	var v:=Village.new();v.keeper=w
	check(v.prepare(),"actual shipping cache builds complete kit")
	var probe:Dictionary=w.get_meta("harbour_import_probe")
	print("HARBOUR_SHIPPING_PROBE hits=",probe.hits," reads=",probe.reads," proof=",usable," geometry=",same)
	check(probe.hits==91 and probe.reads==0,"actual shipping cache uses original 88 and all three near inserts")
	check(probe.get("prefetched",0)==91 and not w.has_meta(Memo.PREFETCH_META),"all 91 delivered by staged pure-data workers and stage fully cleared")
	w.free()
	prefetch_controls(parts)

func run()->void:
	source_controls()
	var w:=Keeper.new()
	check(not Memo.stamp(PATH).is_empty(),"real GLB source and current import settings fingerprinted")
	check(Memo.stamp("res://absent_harbour_import_test.glb").is_empty(),"absent source has no cache stamp")
	Baked.recording=true
	var a:=Memo.checked(w,"trial",PATH,sample)
	Baked.recording=false
	var saved:Dictionary=bytes_to_var(var_to_bytes(w.bake.parts))
	check(saved.size()==1 and calls==1,"one extraction recorded")
	w.bake=Baked.new();w.bake.parts=saved
	check(Memo.checked(w,"trial",PATH,sample)==a and calls==1,"fresh holder exact cache hit")
	for field:String in ["path","engine","place_key","schema","source"]:
		var prev:=calls
		w.bake=Baked.new();w.bake.parts=saved.duplicate(true)
		var part:Dictionary=w.bake.parts.values()[0]
		part.proof[field]="0".repeat(64) if field=="source" else (0 if field=="schema" else "stale")
		rehash(part)
		check(Memo.checked(w,"trial",PATH,sample)==a and calls==prev+1,"stale "+field+" extracts again")
	var prev:=calls
	w.bake=Baked.new();w.bake.parts=saved.duplicate(true)
	var payload:PackedByteArray=w.bake.parts.values()[0].blob
	payload[0]=payload[0]^1;w.bake.parts.values()[0].blob=payload
	check(Memo.checked(w,"trial",PATH,sample)==a and calls==prev+1,"damaged data extracts again")
	prev=calls
	w.bake=Baked.new();w.bake.parts=saved;w.place_id="other"
	check(Memo.checked(w,"trial",PATH,sample)==a and calls==prev+1,"separate map cannot reuse this cache")
	w.place_id="estuary_breakwater";w.bake=Baked.new()

	var live:=Village.new()
	var t:=Time.get_ticks_usec()
	check(live.prepare(),"uncached actual hill kit")
	var live_us:=Time.get_ticks_usec()-t
	check(live._assets.size()==28 and live._facade862!=null and live._facade862.assets.size()==60,"all three authored kits active")
	for style:String in ["linen_tasklamp","pantry_sconce","reed_pendant"]:
		check(live._remember_insert758(style+"_near",false),"live near insert "+style)
	var before:=kit_digest(live)
	var first:=Village.new();first.keeper=w
	Baked.recording=true
	check(first.prepare(),"record actual hill kit")
	Baked.recording=false
	check(kit_digest(first)==before,"recorded kit flags, transforms and arrays identical")
	var data:Dictionary=bytes_to_var(var_to_bytes(w.bake.parts))
	var original:=0
	for k:String in data:
		if k not in insert_keys():original+=1
	check(data.size()==91 and original==88,"all original 88 plus three near insert entries retained")
	for k:String in insert_keys():check(data.has(k),"named near insert recorded "+k)
	w.bake=Baked.new();w.bake.parts=data;w.set_meta("harbour_import_probe",{"hits":0,"reads":0})
	var hit:=Village.new();hit.keeper=w
	t=Time.get_ticks_usec()
	check(hit.prepare(),"fresh baked hill kit")
	var hit_us:=Time.get_ticks_usec()-t
	check(kit_digest(hit)==before,"fresh local cache hit: entire flags and arrays byte-equivalent")
	var probe:Dictionary=w.get_meta("harbour_import_probe")
	check(probe.hits==91 and probe.reads==0,"all 91 actual village import callbacks skipped")
	print("HARBOUR_IMPORT_PROFILE live_us=",live_us," cache_us=",hit_us," keys=",data.size()," digest=",before.hex_encode())
	w.free()
	fishery_records()
	if "allow_unbaked" not in OS.get_cmdline_user_args() or "require_baked_imports" in OS.get_cmdline_user_args():strict_shipping(data)
	print("HARBOUR_IMPORT_MEMO_TRIAL: ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
