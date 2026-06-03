class_name ServerWorld
extends Node

const GameStateScript := preload("res://scripts/shared/GameState.gd")
const NetworkConfigScript := preload("res://scripts/net/NetworkConfig.gd")
const ServerFishRollerScript := preload("res://scripts/server/ServerFishRoller.gd")
const ServerInventoryScript := preload("res://scripts/server/ServerInventory.gd")

var players: Dictionary = {} # peer_id -> Dictionary (GameState server defaults)
var tick_accum := 0.0
var snapshot_accum := 0.0

# Phase 4: DedicatedServer가 설정 — snapshot에 핫스팟 데이터 포함
var hotspot_data_provider: Callable = Callable()

# Phase 6: HotspotManager 직접 참조 (Interest Area 계산용)
var hotspot_manager  # HotspotManager

# Phase 5: DedicatedServer가 설정 — 서버 권위 전투
var fight_manager  # ServerFightManager

# Phase 9c: 서버 권위 캐스팅 — Fish Roller 인스턴스
var fish_roller: ServerFishRollerScript = null

# Phase 10: Per-player server inventory
var _inventory: Dictionary = {}  # peer_id -> ServerInventoryScript


func _process(delta: float) -> void:
	tick_accum += delta
	var step := 1.0 / NetworkConfigScript.SERVER_TICK_RATE
	while tick_accum >= step:
		tick_accum -= step
		_server_tick(step)

func spawn_player(peer_id: int, inventory: ServerInventoryScript = null) -> void:
	players[peer_id] = GameStateScript.server_defaults(peer_id)
	# Phase 10: Store inventory reference
	if inventory != null:
		_inventory[peer_id] = inventory
	print("[WORLD] spawned player %s" % peer_id)
	rpc_id(peer_id, "world_ready", {"your_peer_id": peer_id, "region_key": "base"})

func despawn_player(peer_id: int) -> void:
	players.erase(peer_id)
	_inventory.erase(peer_id)
	print("[WORLD] despawned player %s" % peer_id)

func get_inventory(peer_id: int) -> ServerInventoryScript:
	return _inventory.get(peer_id, null) as ServerInventoryScript

func get_all_player_ids() -> Array:
	return players.keys()

func get_player_state(peer_id: int) -> Dictionary:
	return players.get(peer_id, {})

# --- 입력 RPC ---

@rpc("any_peer", "unreliable")
func submit_input(command: Dictionary) -> void:
	var peer_id := multiplayer.get_remote_sender_id()
	if not players.has(peer_id):
		return
	var state: Dictionary = players[peer_id]
	var step := 1.0 / NetworkConfigScript.SERVER_TICK_RATE
	GameStateScript.server_apply_input(state, command, step)

	# Phase 5: 전투 입력 전달
	if fight_manager != null and command.has("fight"):
		fight_manager.apply_input(peer_id, command["fight"])


# Phase 9c: 서버 권위 캐스팅 요청
## Client → Server: Request to cast fishing line.
## Server validates position, rolls fish, starts fight.
@rpc("any_peer", "reliable")
func request_cast(_params: Dictionary = {}) -> void:
	var peer_id := multiplayer.get_remote_sender_id()
	if not players.has(peer_id):
		return
	# Validate player state
	var state: Dictionary = players[peer_id]
	var pos: Vector2 = state.get("pos", Vector2.ZERO)
	
	# 1. Validate: player must be near water
	var col := GameStateScript.collision
	if col == null or not col.is_ready():
		return  # collision not loaded — can't validate
	if not col.is_near_water(pos):
		return  # too far from water
	
	# 2. Validate: player must not already be fighting
	if fight_manager != null and fight_manager.fights.has(peer_id):
		return  # already in a fight
	
	# 3. Initialize fish roller lazily
	if fish_roller == null:
		fish_roller = ServerFishRollerScript.new()
	
	# 4. Set bait from player inventory
	var inv := get_inventory(peer_id)
	var bait_key: String = "worm"
	if inv != null:
		bait_key = inv.selected_bait
		if not inv.has_bait(bait_key):
			# Fallback to first available bait
			for bk in ServerInventoryScript.BAIT_KEYS:
				if inv.has_bait(bk):
					bait_key = bk
					break
	fish_roller.set_bait(bait_key)

	# 5. Check hotspot bonus
	var hotspot_mult: float = 1.0
	if hotspot_manager != null:
		var hotspots: Dictionary = hotspot_manager.hotspots
		for hid in hotspots.keys():
			var h: Dictionary = hotspots[hid]
			if not h.get("active", false):
				continue
			var hpos: Vector2 = h.get("world_pos", Vector2.ZERO)
			if pos.distance_to(hpos) < 192.0:
				hotspot_mult = float(h.get("spawn_rate_mult", 2.0))
				break

	# 6. Roll fish
	var fish_data: Dictionary = fish_roller.roll(hotspot_mult)
	if fish_data.is_empty():
		return

	# 7. Build tackle data from server inventory (or fallback defaults)
	var tackle: Dictionary
	if inv != null:
		tackle = inv.build_tackle_data()
	else:
		tackle = fish_roller.default_tackle()

	# 8. Start fight
	if fight_manager != null:
		fight_manager.start_fight(peer_id, fish_data, tackle)
		print("[WORLD] peer %d started fishing → %s (bait=%s tier=%d)" % [
			peer_id, fish_data.get("name", "?"), bait_key, tackle.get("rod_tier", 1)])

	# 9. Update player phase
	state["phase"] = GameStateScript.FishingPhase.WAITING


# --- Phase 10: Inventory RPCs (server-authoritative) ---

## Buy bait: server deducts gold, adds 5 bait
@rpc("any_peer", "reliable")
func request_buy_bait() -> void:
	var peer_id := multiplayer.get_remote_sender_id()
	if not players.has(peer_id):
		return
	var inv := get_inventory(peer_id)
	if inv == null:
		return
	var bait_key := inv.selected_bait
	if inv.buy_bait(bait_key):
		print("[INV] peer %d bought bait %s (gold=%.0f)" % [peer_id, bait_key, inv.gold])


## Cycle to next/prev bait
@rpc("any_peer", "reliable")
func request_cycle_bait(direction: int) -> void:
	var peer_id := multiplayer.get_remote_sender_id()
	if not players.has(peer_id):
		return
	var inv := get_inventory(peer_id)
	if inv == null:
		return
	inv.cycle_bait(direction)


## Cycle line setup
@rpc("any_peer", "reliable")
func request_cycle_line() -> void:
	var peer_id := multiplayer.get_remote_sender_id()
	if not players.has(peer_id):
		return
	var inv := get_inventory(peer_id)
	if inv == null:
		return
	inv.cycle_line()


## Cycle hook setup
@rpc("any_peer", "reliable")
func request_cycle_hook() -> void:
	var peer_id := multiplayer.get_remote_sender_id()
	if not players.has(peer_id):
		return
	var inv := get_inventory(peer_id)
	if inv == null:
		return
	inv.cycle_hook()


## Upgrade rod tier (if can afford)
@rpc("any_peer", "reliable")
func request_upgrade_rod() -> void:
	var peer_id := multiplayer.get_remote_sender_id()
	if not players.has(peer_id):
		return
	var inv := get_inventory(peer_id)
	if inv == null:
		return
	if inv.upgrade_rod():
		print("[INV] peer %d upgraded rod to tier %d (gold=%.0f)" % [peer_id, inv.rod_tier, inv.gold])


## Sell all bag fish. Returns gold earned via snapshot.
@rpc("any_peer", "reliable")
func request_sell_bag() -> void:
	var peer_id := multiplayer.get_remote_sender_id()
	if not players.has(peer_id):
		return
	var inv := get_inventory(peer_id)
	if inv == null:
		return
	var earned := inv.sell_bag()
	if earned > 0:
		print("[INV] peer %d sold bag for %d gold" % [peer_id, earned])

# --- 스냅샷 브로드캐스트 ---

func _server_tick(delta: float) -> void:
	# Phase 5: 서버 권위 전투 상태 업데이트
	if fight_manager != null:
		fight_manager.update_fights(delta)

	# Phase 10: Process fight results → inventory
	if fight_manager != null:
		for pid in fight_manager.fights.keys():
			var fstate: Dictionary = fight_manager.fights[pid]
			var result: String = fstate.get("_result", "")
			if result == "caught":
				_process_catch(pid, fstate)
			elif result != "" and result != "pending":
				_process_fail(pid, result)

	snapshot_accum += delta
	if snapshot_accum >= 1.0 / NetworkConfigScript.SNAPSHOT_RATE:
		snapshot_accum = 0.0
		_broadcast_snapshot()


func _process_catch(peer_id: int, fight_state: Dictionary) -> void:
	"""Handle a caught fish: add to inventory bag, track metrics."""
	var inv := get_inventory(peer_id)
	if inv == null:
		return
	var fish: Dictionary = fight_state.get("fish", {})
	if fish.is_empty():
		return

	# Add to bag
	inv.add_to_bag(fish)
	inv.record_discovery(fish.get("name", ""))
	inv.metrics["caught"] = inv.metrics.get("caught", 0) + 1
	if fish.get("rarity", "") in ["rare", "legend"]:
		inv.metrics["rare"] = inv.metrics.get("rare", 0) + 1


func _process_fail(peer_id: int, _result: String) -> void:
	"""Handle a failed fishing attempt: track metrics."""
	var inv := get_inventory(peer_id)
	if inv == null:
		return
	inv.metrics["failed"] = inv.metrics.get("failed", 0) + 1


func _broadcast_snapshot() -> void:
	var packed := {}
	var player_positions: Array = []
	for pid in players.keys():
		var st: Dictionary = players[pid]
		packed[str(pid)] = GameStateScript.server_to_wire(st)
		# Phase 10: Include server inventory profile for client HUD
		var inv := get_inventory(pid)
		if inv != null:
			packed[str(pid)]["_inv"] = inv.get_profile()
			packed[str(pid)]["_bag"] = inv.get_bag_counts()
		if st.has("pos") and st["pos"] is Vector2:
			player_positions.append(st["pos"])
	# Phase 4: 핫스팟 데이터를 snapshot에 포함
	if hotspot_data_provider.is_valid():
		var hs: Variant = hotspot_data_provider.call()
		if not hs.is_empty():
			packed["_hotspots"] = hs
	# Phase 6: Interest Area — 각 활성 hotspot의 zone 내 플레이어 수
	if hotspot_manager != null:
		var interest: Variant = hotspot_manager.get_interest_areas(player_positions)
		if not interest.is_empty():
			packed["_interest"] = interest
	# Phase 5: 전투 상태를 snapshot에 포함
	if fight_manager != null:
		var fight_data: Variant = fight_manager.get_snapshot_data()
		if not fight_data.is_empty():
			packed["_fight"] = fight_data
	rpc("receive_world_snapshot", packed)

# 서버 stub
@rpc("authority", "unreliable")
func receive_world_snapshot(_snapshot: Dictionary) -> void:
	pass
