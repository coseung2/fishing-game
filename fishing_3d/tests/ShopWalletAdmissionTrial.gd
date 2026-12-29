extends "res://tools/CheckedTree.gd"
## CI: (?m)^Shop wallet admission: [1-9]\d* checks, 0 failures$
## Real-wallet admission tests; only private disposable user:// children.
const Admit := preload("res://scripts/shop/ShopWalletAdmission.gd")
const Wallet := preload("res://scripts/shop/ShopWallet.gd")
const Catalog := preload("res://scripts/shop/ShopCatalog.gd")
const FILES := [Wallet.FILE_A,Wallet.FILE_B,Admit.MARKER,Admit.TEMP]

class FailureAdmission extends Admit:
	var fault := 0
	func _write_marker_temporary(path: String, expected: PackedByteArray) -> bool:
		if fault == 1: return false
		if fault == 2:
			var f := FileAccess.open(path,FileAccess.WRITE)
			if f!=null:
				f.store_buffer(expected.slice(0,17))
				f.close()
			return false
		return super._write_marker_temporary(path,expected)
	func _promote_marker(source: String, target: String) -> Error:
		if fault == 3: return ERR_CANT_CREATE
		if fault == 4:
			super._promote_marker(source,target)
			return ERR_CANT_CREATE
		return super._promote_marker(source,target)

class MarkerAppears extends Admit:
	var probes := 0
	func _context(expect_this_temp := false) -> Dictionary:
		var state := super._context(expect_this_temp)
		probes+=1
		if probes==2 and state.get("status","")==Admit.READY:
			var f := FileAccess.open(str(state["path"]).path_join(Admit.MARKER),FileAccess.WRITE)
			f.store_string("newly observed marker, not safe to seed")
			f.close()
			return super._context(expect_this_temp)
		return state

var cases := 0
var misses := 0
var base := ""


func _initialize() -> void:
	run.call_deferred()


func expect(ok: bool, what: String) -> void:
	cases+=1
	if not ok:
		misses+=1
		push_error(what)


func room(label: String) -> String:
	var p := base.path_join(label)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(p))
	return p


func fingerprint(p: String) -> Array:
	var bits: Array=[]
	for f in FILES: bits.append(FileAccess.get_sha256(p.path_join(f)))
	return bits


func contents(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(path)


func bytes(path: String, value: PackedByteArray) -> void:
	var output:=FileAccess.open(path,FileAccess.WRITE)
	expect(output!=null,"Missing disposable file for test")
	if output!=null:
		output.store_buffer(value)
		output.close()


func denied(gate: Dictionary, status: String) -> bool:
	return gate["status"]==status and gate["wallet"]==null and not gate["can_write"] and not gate["can_activate"]


func destroy_slot(p: String, name_: String) -> void:
	expect(DirAccess.remove_absolute(ProjectSettings.globalize_path(p.path_join(name_)))==OK,
		"Failed to simulate deletion in QA child")


func run() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		isolated_process(OS.get_cmdline_user_args())
		return
	base="user://admission-regression-"+Crypto.new().generate_random_bytes(8).hex_encode()
	var home_path:=room("active")
	var no_owner:=Admit.new(home_path)
	expect(denied(no_owner.inspect(),Admit.UNOWNED) and denied(no_owner.establish(),Admit.UNOWNED),
			"No owner must never create or load a wallet")
	expect(fingerprint(home_path)==["","","",""],"Unowned actor touched profile")
	var owned:=Admit.new(home_path,true)
	var can_open:=owned.inspect()
	expect(can_open["status"]==Admit.FRESH and can_open["can_activate"] and can_open["wallet"]==null,
			"Authorized read did not separate activation from writing")
	expect(fingerprint(home_path)==["","","",""],"Read-only inspect wrote a first-run seed")
	seed(14)
	var permitted_rng:=randi()
	seed(14)
	var first:=owned.establish()
	expect(first["can_write"] and first["status"]==Admit.READY and first["wallet"] is Wallet,"Explicit owner could not start clean wallet")
	expect(randi()==permitted_rng,"Admission perturbed gameplay RNG")
	if not first["can_write"]:
		print("FIRST_FAILURE ",JSON.stringify(first));quit(1);return
	var first_bytes:=fingerprint(home_path)
	expect(first_bytes[0]==first_bytes[1] and first_bytes[0]!="" and first_bytes[2]!="" and first_bytes[3]=="",
			"Initial pair and immutable marker not fully read back")
	var wallet: Wallet=first["wallet"]
	expect(wallet.grant_receipt("%032x" % 1,"bag")["credited"]==8,"Admitted real wallet cannot make deliberate write")
	var after_catch:=Admit.new(home_path,true).inspect()
	expect(after_catch["can_write"] and after_catch["wallet"].snapshot()["balance"]==8, "Fresh admission cannot reopen exact receipt")
	expect(fingerprint(home_path)[2]==first_bytes[2],"Ordinary wallet changes the established marker")
	expect(denied(Admit.new(home_path).inspect(),Admit.UNOWNED),"Unowned reader was handed a mutation object")
	var stable:=fingerprint(home_path)
	expect(owned.establish()["can_write"] and fingerprint(home_path)==stable,"Established object repeats activation")
	destroy_slot(home_path,Wallet.FILE_A)
	expect(denied(owned.establish(),Admit.WALLET_MISSING),"One missing known slot permitted repair")
	destroy_slot(home_path,Wallet.FILE_B)
	expect(denied(owned.inspect(),Admit.WALLET_MISSING) and denied(owned.establish(),Admit.WALLET_MISSING),
			"Both absent known slots silently reinitialized")
	expect(fingerprint(home_path)==["","",first_bytes[2],""],"Both missing changed sentinel or file set")

	var partial:=room("seed-only")
	var partial_wallet:=Wallet.new(partial)
	expect(partial_wallet.initialize_empty()==Wallet.OK_STATUS,"Fixture stop before marker was not exact seed")
	var partial_before:=fingerprint(partial)
	var seed_gate:=Admit.new(partial,true).inspect()
	expect(seed_gate["status"]==Admit.SEED_ONLY and seed_gate["can_activate"] and not seed_gate["can_write"],
			"Exact interrupted gen0 was not recognized without granting mutation")
	expect(fingerprint(partial)==partial_before,"Read-only partial inspection changed any bytes")
	expect(denied(Admit.new(partial).establish(),Admit.UNOWNED),"Unowned helper wrote marker for orphan seed")
	expect(Admit.new(partial,true).establish()["can_write"],"Clean interrupted initial pair couldn't finalize")
	expect(fingerprint(partial).slice(0,2)==partial_before.slice(0,2),"Finalizing marker rewrote exact pending pair")

	var live:=room("unmarked-live")
	var old:=Wallet.new(live)
	expect(old.initialize_empty()==Wallet.OK_STATUS and old.grant_receipt("%032x" % 1,"tank")["credited"]==5,
			"Fixture did not create nonzero unmarked wallet")
	var old_bytes:=fingerprint(live)
	expect(denied(Admit.new(live,true).inspect(),Admit.LIVE_UNMARKED)
			and denied(Admit.new(live,true).establish(),Admit.LIVE_UNMARKED), "Live unmarked wallet was silently blessed")
	expect(fingerprint(live)==old_bytes,"Live unmarked ledger mutated")
	var format_only:=room("noncanonical-initial")
	expect(Wallet.new(format_only).initialize_empty()==Wallet.OK_STATUS,"QA initial pair unavailable")
	for name_: String in [Wallet.FILE_A,Wallet.FILE_B]:
		var path:=format_only.path_join(name_)
		bytes(path,(FileAccess.get_file_as_string(path)+"\n").to_utf8_buffer())
	expect(Wallet.new(format_only).snapshot()["status"]==Wallet.READY,"Whitespace variant was not still a healthy domain pair")
	expect(denied(Admit.new(format_only,true).establish(),Admit.LIVE_UNMARKED),"Noncanonical gen0 treated as exact initial record")

	var temp_room:=room("partial-marker")
	bytes(temp_room.path_join(Admit.TEMP),"unfinished marker".to_utf8_buffer())
	var marked:=fingerprint(temp_room)
	expect(denied(Admit.new(temp_room,true).inspect(),Admit.PARTIAL)
			and denied(Admit.new(temp_room,true).establish(),Admit.PARTIAL),"Stale temp was ignored/resumed automatically")
	expect(fingerprint(temp_room)==marked,"Unexpected cleanup of marker temp")
	var alt_temp:=room("wallet-partial")
	var leftover:=alt_temp.path_join("sanbit_shop_v1-stage-abandoned.tmp")
	bytes(leftover,"original interrupted wallet evidence".to_utf8_buffer())
	var left_sha:=FileAccess.get_sha256(leftover)
	expect(denied(Admit.new(alt_temp,true).establish(),Admit.PARTIAL),"Known wallet temp bypassed established guard")
	expect(FileAccess.get_sha256(leftover)==left_sha,"Wallet staging was cleaned without authorization")
	var invalid_marker:=room("corrupt-marker")
	bytes(invalid_marker.path_join(Admit.MARKER),"{}\n".to_utf8_buffer())
	marked=fingerprint(invalid_marker)
	expect(denied(Admit.new(invalid_marker,true).establish(),Admit.MARKER_INVALID),"Unreadable sentinel allowed first initialization")
	expect(fingerprint(invalid_marker)==marked,"Corrupt marker was reset")
	var other:=room("other-profile")
	expect(Wallet.new(other).initialize_empty()==Wallet.OK_STATUS,"Other profile seed failed")
	bytes(other.path_join(Admit.MARKER),contents(partial.path_join(Admit.MARKER)))
	expect(denied(Admit.new(other,true).establish(),Admit.MARKER_INVALID),"Foreign marker admitted an independent profile")
	expect(Admit.new(partial,true).inspect()["can_write"],"Action in another profile affected original")

	var delay_room:=room("write-denial")
	var fail:=FailureAdmission.new(delay_room,true)
	fail.fault=1
	expect(denied(fail.establish(),Admit.WRITE_REFUSED),"Marker write denial did not fail closed")
	var delay_bytes:=fingerprint(delay_room)
	expect(delay_bytes[0]!="" and delay_bytes[1]!="" and delay_bytes[2]=="" and delay_bytes[3]=="",
			"Definite denial unexpectedly allocated marker or lost the exact staged seed")
	expect(fail.inspect()["status"]==Admit.SEED_ONLY,"Definite denial did not leave inspectable seed")
	fail.fault=0
	expect(fail.establish()["can_write"] and fingerprint(delay_room).slice(0,2)==delay_bytes.slice(0,2),
			"Later explicit activation rewrote or failed to preserve interrupted seed")
	var cut:=room("truncated")
	var cut_fault:=FailureAdmission.new(cut,true)
	cut_fault.fault=2
	expect(denied(cut_fault.establish(),Admit.WRITE_REFUSED),"Truncated stage was blessed")
	var cut_bytes:=fingerprint(cut)
	expect(cut_bytes[2]=="" and cut_bytes[3]!="" and denied(cut_fault.establish(),Admit.PARTIAL)
			and fingerprint(cut)==cut_bytes,"Truncated marker stage was automatically deleted or promoted")
	var ambiguous:=room("rename-failed")
	var promote_fault:=FailureAdmission.new(ambiguous,true)
	promote_fault.fault=3
	expect(denied(promote_fault.establish(),Admit.COMMIT_UNKNOWN),"Rename error should block immediately")
	var strange:=fingerprint(ambiguous)
	expect(strange[2]=="" and strange[3]!="" and denied(promote_fault.establish(),Admit.PARTIAL)
			and fingerprint(ambiguous)==strange,"Unknown rename was retried or marker evidence touched")
	var restored:=room("rename-reported-error")
	var already_promoted:=FailureAdmission.new(restored,true)
	already_promoted.fault=4
	expect(denied(already_promoted.establish(),Admit.COMMIT_UNKNOWN),"An ambiguous return did not disarm the caller")
	expect(Admit.new(restored,true).inspect()["can_write"],"Fresh verified exact marker/pair was not readable")
	var race:=room("new-marker-appears")
	expect(denied(MarkerAppears.new(race,true).establish(),Admit.COMMIT_UNKNOWN),"Existing marker appeared but setup continued")
	expect(fingerprint(race)[0]=="" and fingerprint(race)[1]=="","Marker recheck failed to prevent seed")

	for unsafe in ["res://", "/tmp/fishing-take", "user:///escape", "user://x/../escape",
			"user://dir//folder","user://FOLDER/", "user://another\\fake","user://profile:2","user://CON",
			"user://LPT3","user://%2fpath","user://a b"]:
		expect(denied(Admit.new(unsafe,true).establish(),Admit.UNSAFE_PROFILE),"Accepted unsafe lexical profile "+unsafe)
	var ghost:=base.path_join("must-not-mkdir")
	expect(denied(Admit.new(ghost,true).establish(),Admit.PROFILE_UNAVAILABLE)
			and not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(ghost)),"Admission created a directory")
	if OS.get_name()=="Linux":
		var links:=room("links")
		var target:=room("innocent-target")
		var absolute:=ProjectSettings.globalize_path(links)
		var link := DirAccess.open(absolute)
		expect(link.create_link(ProjectSettings.globalize_path(target),absolute.path_join("redir"))==OK,
			"Failed to create Linux-only disposable symlink")
		expect(denied(Admit.new(links.path_join("redir"),true).establish(),Admit.PROFILE_UNAVAILABLE)
				and fingerprint(target)==["","","",""],"Followed a linked profile")
		expect(link.create_link(ProjectSettings.globalize_path(partial.path_join(Admit.MARKER)),absolute.path_join(Admit.MARKER))==OK,
			"Failed to make disposable marker symlink")
		expect(denied(Admit.new(links,true).establish(),Admit.UNSAFE_ENTRY),"Followed a linked established marker")
		expect(Admit.new(partial,true).inspect()["can_write"],"Symlink test touched original marker")
	print("Shop wallet admission: %d checks, %d failures" % [cases,misses])
	quit(0 if misses==0 else 1)


func isolated_process(arguments: PackedStringArray) -> void:
	if arguments.size()!=2 or arguments[1].length()!=12:
		quit(1);return
	for c in arguments[1]:
		if c not in "abcdef0123456789": quit(1);return
	var p:="user://admission-process-"+arguments[1]
	var mode:=arguments[0]
	if mode=="seed":
		if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(p)):
			quit(1);return
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(p))
		var admitted:=Admit.new(p,true).establish()
		expect(admitted["can_write"],"Separate activation couldn't write")
		if admitted["can_write"]: expect(admitted["wallet"].grant_receipt("%032x" % 7,"tank")["credited"]==5,"Separate fixture receipt failed")
	elif mode=="open":
		var admitted:=Admit.new(p,true).inspect()
		expect(admitted["can_write"] and admitted["wallet"].snapshot()["balance"]==5,"New process could not recover prior wallet")
	elif mode=="loss":
		destroy_slot(p,Wallet.FILE_A)
		destroy_slot(p,Wallet.FILE_B)
		var admitted:=Admit.new(p,true)
		expect(denied(admitted.inspect(),Admit.WALLET_MISSING) and denied(admitted.establish(),Admit.WALLET_MISSING),
			"New process silently reinitialized established wallet")
	else:
		quit(1);return
	print("Shop wallet admission process ",mode,": failures=",misses," marker=",FileAccess.get_sha256(p.path_join(Admit.MARKER)))
	quit(0 if misses==0 else 1)
