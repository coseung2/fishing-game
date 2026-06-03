# scripts/data/SupabaseClient.gd
# Phase 6: bombombom Supabase REST API 연동
# Node 기반 — Main.gd에 붙여서 save/load 자동화
class_name SupabaseClient
extends Node

signal login_completed(success: bool, player_id: String, player_data: Dictionary)
signal save_player_completed(success: bool)
signal save_fish_completed(success: bool)
signal inventory_loaded(inventory: Array)
signal stats_saved(success: bool)

const SUPABASE_URL := "https://ujihbkilqpchkbnakpdh.supabase.co"
const ANON_KEY := "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InVqaWhia2lscXBjaGtibmFrcGRoIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzI1NDM2MDIsImV4cCI6MjA4ODExOTYwMn0.4M2rpbPH_XeOS_hiF6Pi6inq6s7s4rpV6O9j9YSLNvk"

enum ReqType { NONE, LOGIN, CREATE, SAVE_PLAYER, SAVE_FISH, LOAD_INVENTORY, SAVE_STATS }

var _http: HTTPRequest
var _pending_type: int = ReqType.NONE
var _pending_player_name: String = ""
var _pending_player_id: String = ""


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.name = "SupabaseHTTP"
	add_child(_http)
	_http.request_completed.connect(_on_response)


func _headers() -> PackedStringArray:
	return PackedStringArray([
		"apikey: " + ANON_KEY,
		"Authorization: Bearer " + ANON_KEY,
		"Content-Type: application/json",
		"Prefer: return=representation",
	])


func _url(path: String) -> String:
	return SUPABASE_URL + "/rest/v1/" + path


# ── 공개 API ───────────────────────────────────

func login(player_name: String) -> void:
	_pending_type = ReqType.LOGIN
	_pending_player_name = player_name
	var url := _url("fishing_players") + "?player_name=eq." + player_name.uri_encode()
	var err := _http.request(url, _headers(), HTTPClient.METHOD_GET)
	if err != OK:
		push_error("Supabase: GET login failed: ", err)
		login_completed.emit(false, "", {})


func save_player(player_id: String, data: Dictionary) -> void:
	_pending_type = ReqType.SAVE_PLAYER
	_pending_player_id = player_id
	var url := _url("fishing_players") + "?id=eq." + player_id.uri_encode()
	data["last_login"] = Time.get_datetime_string_from_system()
	var err := _http.request(url, _headers(), HTTPClient.METHOD_PATCH, JSON.stringify(data))
	if err != OK:
		push_error("Supabase: PATCH save failed: ", err)
		save_player_completed.emit(false)


func save_fish(player_id: String, fish_data: Dictionary) -> void:
	_pending_type = ReqType.SAVE_FISH
	_pending_player_id = player_id
	var url := _url("fishing_inventory")
	var body := {
		player_id = player_id,
		fish_name = fish_data.get("name", "Unknown"),
		fish_rarity = fish_data.get("rarity", "common"),
		fish_value = float(fish_data.get("value", 0)),
		fish_appeal = int(fish_data.get("appeal", 1)),
		spot_name = fish_data.get("spot_name", ""),
		caught_at = Time.get_datetime_string_from_system(),
	}
	var err := _http.request(url, _headers(), HTTPClient.METHOD_POST, JSON.stringify(body))
	if err != OK:
		push_error("Supabase: POST save fish failed: ", err)
		save_fish_completed.emit(false)


func load_inventory(player_id: String) -> void:
	_pending_type = ReqType.LOAD_INVENTORY
	_pending_player_id = player_id
	var url := _url("fishing_inventory") + "?player_id=eq." + player_id.uri_encode() + "&order=caught_at.desc"
	var err := _http.request(url, _headers(), HTTPClient.METHOD_GET)
	if err != OK:
		push_error("Supabase: GET inventory failed: ", err)
		inventory_loaded.emit([])


func save_stats(player_id: String, stats: Dictionary) -> void:
	_pending_type = ReqType.SAVE_STATS
	_pending_player_id = player_id
	var url := _url("fishing_stats") + "?player_id=eq." + player_id.uri_encode()
	var body := {
		player_id = player_id,
		total_catches = int(stats.get("total_catches", 0)),
		total_failed = int(stats.get("total_failed", 0)),
		total_gold_earned = float(stats.get("total_gold_earned", 0)),
		total_time_seconds = float(stats.get("total_time_seconds", 0)),
		updated_at = Time.get_datetime_string_from_system(),
	}
	var err := _http.request(url, _headers(), HTTPClient.METHOD_PUT, JSON.stringify(body))
	if err != OK:
		push_error("Supabase: PUT stats failed: ", err)
		stats_saved.emit(false)


# ── 응답 라우팅 ───────────────────────────────

func _on_response(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	var prev_type: int = _pending_type
	_pending_type = ReqType.NONE
	
	match prev_type:
		ReqType.LOGIN:
			_handle_login(result, code, body)
		ReqType.CREATE:
			_handle_create(result, code, body)
		ReqType.SAVE_PLAYER:
			save_player_completed.emit(result == HTTPRequest.RESULT_SUCCESS and code == 200)
		ReqType.SAVE_FISH:
			save_fish_completed.emit(result == HTTPRequest.RESULT_SUCCESS and (code == 200 or code == 201))
		ReqType.LOAD_INVENTORY:
			_handle_inventory(result, code, body)
		ReqType.SAVE_STATS:
			stats_saved.emit(result == HTTPRequest.RESULT_SUCCESS and (code == 200 or code == 201 or code == 204))


func _handle_login(result: int, code: int, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS:
		push_error("Supabase: login network error (", result, ")")
		login_completed.emit(false, "", {})
		return
	
	if code == 200:
		var json: Variant = JSON.parse_string(body.get_string_from_utf8())
		if json is Array and json.size() > 0:
			var player := json[0] as Dictionary
			login_completed.emit(true, str(player.get("id", "")), player)
			return
	
	_pending_type = ReqType.CREATE
	var url := _url("fishing_players")
	var create_body := {
		player_name = _pending_player_name,
		gold = 80.0,
		rod_tier = 1,
		line_setup = "light",
		drag_level = 5,
		bait_index = 0,
		last_login = Time.get_datetime_string_from_system(),
	}
	var err := _http.request(url, _headers(), HTTPClient.METHOD_POST, JSON.stringify(create_body))
	if err != OK:
		push_error("Supabase: create player request failed: ", err)
		login_completed.emit(false, "", {})


func _handle_create(result: int, code: int, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or (code != 200 and code != 201):
		push_error("Supabase: create player failed (code ", code, ")")
		login_completed.emit(false, "", {})
		return
	
	var json: Variant = JSON.parse_string(body.get_string_from_utf8())
	if json is Dictionary:
		login_completed.emit(true, str(json.get("id", "")), json)
	elif json is Array and json.size() > 0:
		login_completed.emit(true, str(json[0].get("id", "")), json[0])
	else:
		login_completed.emit(true, "", {})


func _handle_inventory(result: int, code: int, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		inventory_loaded.emit([])
		return
	var json: Variant = JSON.parse_string(body.get_string_from_utf8())
	if json is Array:
		inventory_loaded.emit(json)
	else:
		inventory_loaded.emit([])


func cleanup() -> void:
	if is_instance_valid(_http):
		_http.cancel_request()
