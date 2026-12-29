extends "res://tools/CheckedTree.gd"
## CI: (?m)^HARBOUR_IMPORT_MEMO_TRIAL: [1-9]\d* checks, 0 failures$
const Baked:=preload("res://maps/Baked.gd")
const Memo:=preload("res://maps/photoreal/harbour/HarbourImportMemo.gd")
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
		"masonry":v._masonry_kit_active,"facade":v._facade862.assets if v._facade862!=null else {}})


func run()->void:
	var w:=Keeper.new()
	check(not Memo.stamp(PATH).is_empty(),"real imported GLB and its dependency bytes fingerprinted")
	check(Memo.stamp("res://absent_harbour_import_test.glb").is_empty(),"absent source has no cache stamp")
	Baked.recording=true
	var a:=Memo.checked(w,"trial",PATH,sample)
	Baked.recording=false
	var saved:Dictionary=bytes_to_var(var_to_bytes(w.bake.parts))
	check(saved.size()==1 and calls==1,"one extraction recorded")
	w.bake=Baked.new();w.bake.parts=saved
	check(Memo.checked(w,"trial",PATH,sample)==a and calls==1,"fresh holder has exact cache hit")
	w.bake=Baked.new();w.bake.parts=saved.duplicate(true)
	w.bake.parts.values()[0].proof.target="stale"
	check(Memo.checked(w,"trial",PATH,sample)==a and calls==2,"stale import stamp extracts again")
	w.bake=Baked.new();w.bake.parts=saved.duplicate(true)
	var payload:PackedByteArray=w.bake.parts.values()[0].blob
	payload[0]=payload[0]^1
	w.bake.parts.values()[0].blob=payload
	check(Memo.checked(w,"trial",PATH,sample)==a and calls==3,"damaged data extracts again")
	w.bake=Baked.new();w.bake.parts=saved;w.place_id="other"
	check(Memo.checked(w,"trial",PATH,sample)==a and calls==4,"separate map cannot reuse this cache")
	w.place_id="estuary_breakwater";w.bake=Baked.new()

	# Full kit, actual GLB imports: exact complete metadata/arrays and flags.
	var live:=Village.new()
	var t:=Time.get_ticks_usec()
	check(live.prepare(),"uncached actual hill kit")
	var live_us:=Time.get_ticks_usec()-t
	check(live._assets.size()==28 and live._facade862!=null and live._facade862.assets.size()==60,"all three authored kits active")
	var before:=kit_digest(live)
	var first:=Village.new();first.keeper=w
	Baked.recording=true
	check(first.prepare(),"record actual hill kit")
	Baked.recording=false
	check(kit_digest(first)==before,"recorded kit flags, transforms and arrays identical")
	var data:Dictionary=bytes_to_var(var_to_bytes(w.bake.parts))
	check(data.size()==88,"all 88 import entries retained")
	w.bake=Baked.new();w.bake.parts=data
	var hit:=Village.new();hit.keeper=w
	t=Time.get_ticks_usec()
	check(hit.prepare(),"fresh baked hill kit")
	var hit_us:=Time.get_ticks_usec()-t
	check(kit_digest(hit)==before,"cache hit: complete flags and arrays byte-equivalent")
	check(w.bake._counts.size()==88,"each actual import record consumed")
	print("HARBOUR_IMPORT_PROFILE live_us=",live_us," cache_us=",hit_us," keys=",data.size()," digest=",before.hex_encode())
	w.free()
	if "require_baked_imports" in OS.get_cmdline_user_args():
		var parts:=Baked.read("estuary_breakwater")
		var count:=0
		for k:String in parts:
			if k.begins_with("harbour_import_"):count+=1
		check(Baked.keys().get("estuary_breakwater","")==Baked.key_of("estuary_breakwater","res://maps/EstuaryBreakwater.gd"),"official place source key current")
		check(count==88,"shipping place contains 88 checked import records")
		var usable:=0
		# The freshly recorded key set above is also the exact current import
		# fingerprint authority. A stale platform import must not pass here.
		for k:String in data:
			var saved_part:Variant=parts.get(k)
			if not saved_part is Dictionary or saved_part.get("proof")!=data[k].get("proof"):continue
			if saved_part.get("size") is int and saved_part.get("blob") is PackedByteArray and saved_part.get("digest")==Memo.fingerprint({"proof":saved_part.proof,"size":saved_part["size"],"blob":saved_part.blob}):usable+=1
		check(usable==88,"actual shipping imports match all current files and payload digests")
	print("HARBOUR_IMPORT_MEMO_TRIAL: ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
