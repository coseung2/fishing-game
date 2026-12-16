extends "res://scripts/shop/WebShopController.gd"
## The only bound launcher for the isolated, deliberate points preview.
## Never infer browser profile history from URL flags or a save directory.
const Profile := preload("res://scripts/save/WebSaveProfile.gd")
const POINTS_FEATURE := "sanbit_protected_points_v1"
const QA_ORIGIN := "http://127.0.0.1:18744"
const CANONICAL_CATCH := "user://reservoir_demo_v1.json"
const CANONICAL_ROOT := "/userfs/godot/app_userdata/Evening Angler"

var _profile: Profile
var _claimed := false
var _earned_port := false
var _choice_spent := false
var _retired := false
var _owner_lifetime := ""
var _binding_stamp := ""


## Only the game binds the exact already admitted object. No rebinding or
## externally supplied origin/profile/owner credentials. The separately
## approved isolated QA launcher supplies a fresh disposable browser profile.
func bind_profile(profile: Profile, catch_path: String) -> bool:
	if _claimed:
		return false
	_claimed = true
	if profile == null or not _qualifies(profile, catch_path):
		return false
	var random_id := Crypto.new().generate_random_bytes(16)
	if random_id.size() != 16:
		return false
	_owner_lifetime = random_id.hex_encode()
	_binding_stamp = (QA_ORIGIN + "\n" + CANONICAL_ROOT + "\nprotected-points-v1").sha256_text()
	_profile = profile
	return true


## Basic play on a live approved origin can still use its ordinary catch
## journal. Economic opt-out is separate from loss of the actual owner.
func permits_bound_records() -> bool:
	if _retired or _profile == null:
		return false
	if not _qualifies(_profile, CANONICAL_CATCH):
		retire()
		return false
	return true


func choose_points() -> bool:
	if _choice_spent or not permits_bound_records():
		return false
	_choice_spent = true
	_earned_port = true
	return start()


func choose_basic() -> void:
	_choice_spent = true
	_earned_port = false
	view()  # Drop any buffered read; do not replace this controller.


func retire() -> void:
	_retired = true
	_earned_port = false
	_profile = null
	_owner_lifetime = ""
	_binding_stamp = ""


func _owner_active() -> bool:
	return _earned_port and permits_bound_records()


func _scope_binding() -> String:
	return _binding_stamp


func _live_lease_id() -> String:
	return _owner_lifetime


func _first_origin_allowed() -> bool:
	# Not general-purpose hosting: root reserved this exact origin for the
	# isolated fresh-profile trial. Genesis still checks all five absent/zero
	# proofs and requires the separate explicit title action.
	return _owner_active()


func _request_wallet(seq_num: int, include_catch: bool, receiver: Callable) -> bool:
	return _owner_active() and _profile.request_wallet_witness(seq_num, include_catch, receiver)


func _request_genesis(seq_num: int, receiver: Callable) -> bool:
	return _owner_active() and _profile.request_genesis_witness(seq_num, receiver)


func _qualifies(profile: Profile, catch_path: String) -> bool:
	if (not OS.has_feature("web") or profile.mode != Profile.Mode.OWNER
			or not OS.is_userfs_persistent() or not profile.permits_game_records()):
		return false
	var location := JavaScriptBridge.get_interface("location")
	var origin: Variant = location.origin if location != null else null
	return (origin is String and allows_surface(OS.has_feature("web"),
		OS.has_feature(Profile.FEATURE), OS.has_feature(POINTS_FEATURE),
		profile.mode == Profile.Mode.OWNER, profile.permits_protected_points(), origin,
		OS.get_user_data_dir().trim_suffix("/"), ProjectSettings.globalize_path("user://").trim_suffix("/"),
		catch_path))


## Pure check for isolated negative controls; cannot bind or generate a lease.
static func allows_surface(web: bool, guarded: bool, points: bool, owner: bool,
		paired_shell: bool, origin: String, os_root: String, mapped_root: String, catch_path: String) -> bool:
	return (web and guarded and points and owner and paired_shell and origin == QA_ORIGIN
		and os_root == CANONICAL_ROOT and mapped_root == CANONICAL_ROOT and catch_path == CANONICAL_CATCH)
