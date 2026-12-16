extends SceneTree
const Port := preload("res://scripts/shop/WebShopProtectedPort.gd")
const Profile := preload("res://scripts/save/WebSaveProfile.gd")
const Catalog := preload("res://scripts/shop/ShopCatalog.gd")
const AUTH := "http://127.0.0.1:18744"
const ROOT := "/userfs/godot/app_userdata/Evening Angler"
const CATCH := "user://reservoir_demo_v1.json"
var _count := 0
var _failed := 0

func _initialize() -> void:
	_check(Port.QA_ORIGIN == AUTH and Port.allows_surface(true,true,true,true,true,AUTH,ROOT,ROOT,CATCH),
		"exact reserved feature pair, origin and mapped profile surface")
	for denied in ["http://localhost:18744", "http://127.0.0.1:18745", "https://127.0.0.1:18744",
		"http://127.0.0.1:18744?points=1", "http://127.0.0.1:18744/", "null",
		"http://[::1]:18744", "https://example.invalid"]:
		_check(not Port.allows_surface(true,true,true,true,true,denied,ROOT,ROOT,CATCH), "foreign spelling/scheme/port/query is never the exact origin")
	_check(not Port.allows_surface(false,true,true,true,true,AUTH,ROOT,ROOT,CATCH), "native has no port")
	_check(not Port.allows_surface(true,false,true,true,true,AUTH,ROOT,ROOT,CATCH), "Points feature alone denied")
	_check(not Port.allows_surface(true,true,false,true,true,AUTH,ROOT,ROOT,CATCH), "plain existing Web Protected is not Points")
	_check(not Port.allows_surface(true,true,true,false,true,AUTH,ROOT,ROOT,CATCH), "temporary or stale owner denied")
	_check(not Port.allows_surface(true,true,true,true,false,AUTH,ROOT,ROOT,CATCH), "exact compiled shell pair is also required")
	_check(not Port.allows_surface(true,true,true,true,true,AUTH,ROOT,ROOT.to_lower(),CATCH), "exact mount case")
	_check(not Port.allows_surface(true,true,true,true,true,AUTH,"/userfs/wrong",ROOT,CATCH), "exact engine data root")
	_check(not Port.allows_surface(true,true,true,true,true,AUTH,ROOT,ROOT,"user://else.json"), "no substituted catch journal")
	var ordinary := Profile.new()
	_check(ordinary.mode == Profile.Mode.NORMAL and ordinary.permits_game_records(), "headless ordinary profile unchanged")
	var no_owner := Port.new()
	_check(not no_owner.bind_profile(ordinary,CATCH) and not no_owner.permits_bound_records(), "inline ordinary profile never fabricates authority")
	_check(not no_owner.bind_profile(ordinary,CATCH) and not no_owner.choose_points(), "port cannot be rebound or force an opt-in")
	_check(not no_owner.request_first_activation() and not no_owner.request_line_purchase()
		and no_owner.view().cast_loadout==Catalog.free_loadout(), "wallet unchanged and fallback exact")
	no_owner.retire()
	_check(not no_owner.permits_bound_records() and not no_owner.request_next_grant(), "retired port has no stale record privilege")
	print("WEB_SHOP_PROTECTED_PORT_TRIAL: %d checks, %d failures (native denial; origin matrix)" % [_count,_failed])
	quit(0 if _failed==0 else 1)

func _check(ok: bool, label: String) -> void:
	_count+=1
	if not ok:
		_failed+=1
		push_error(label)
