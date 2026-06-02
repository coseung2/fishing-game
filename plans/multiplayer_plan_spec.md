# Fishing Aquarium Tycoon 온라인 멀티플레이 구현 계획명세

> 목적: 현재 싱글플레이 Godot 낚시 게임을 “접속하면 항상 사람이 있는 낚시 월드”로 확장한다. 방 생성형이 아니라 Persistent World 기반이며, 핵심 재미는 숨겨진 핫스팟 생성 → 플레이어 탐색 → 발견 → 몰림 → 소진 → 재생성 루프다.

## 0. 현재 기준점

프로젝트 루트:
- `/mnt/c/Users/심보승/Desktop/Projects/fishing game`

Godot 프로젝트:
- `/mnt/c/Users/심보승/Desktop/Projects/fishing game/godot_fishing_aquarium`

현재 확인된 구조:
- `scripts/Main.gd`
  - 싱글플레이 메인 루프
  - `player_pos`, `player_move_dir`, `current_map_key`, `current_region_map`, `current_fishing_context`, `gold`, `bait`, `save_path` 보유
  - `save_game()`, `load_game()`, `_build_save_state()` 존재
  - `load_map_selection(key: String) -> bool`
  - `get_free_fishing_context() -> Dictionary`
  - `start_fishing()`, `begin_cast_charge()`, `release_cast()`, `start_fishing_with_cast()`, `update_fight(delta)` 존재
- `scripts/world/RegionMap.gd`
  - `setup_from_entry(entry: Dictionary) -> bool`
  - `get_fishing_context(player_pos: Vector2, facing_dir: Vector2, time_band: String) -> Dictionary`
  - `is_water(pos: Vector2) -> bool`
  - `is_walkable(pos: Vector2) -> bool`
  - 내부 `detector.water_cells` 사용 가능
- `scripts/fishing/FishingDetector.gd`
  - `water_cells`, `shore_cells`, `region_habitats` 보유
  - 서버 핫스팟 좌표 풀로 재사용 가능
- `scripts/fishing/FishSpawner.gd`
  - `roll(spot, bait_key, bait_depth, bottom_depth, cast_distance, fish_catalog, hook_setup, rod_tier) -> Dictionary`
- `scripts/fishing/FightModel.gd`
  - `update_fight_state(state, input, data, delta) -> Dictionary`
  - 서버 authoritative 전투 판정에 적합
- `scripts/data/SaveManager.gd`
  - JSON 파일 세이브/로드 담당
  - 향후 DB 저장 레이어의 로컬 fallback으로 유지 가능

엔진:
- Godot 4.6
- `gl_compatibility`
- 1366×768
- `_draw()` 기반 렌더링 유지

---

## 1. 최종 아키텍처

### 1.1 전체 구조

```text
[Godot Client]
  - 렌더링 / UI / 입력 / 예측 이동
  - 서버에 입력 전송
  - 서버 snapshot 수신 후 보정
  - 로컬 SaveManager는 오프라인/싱글플레이 fallback

        ENet UDP / Godot MultiplayerAPI
                 ↓↑

[Godot Dedicated Server - headless]
  - 월드 tick
  - 플레이어 위치 권한
  - 핫스팟 생성/소진/브로드캐스트
  - 낚시 전투 판정
  - 보상 지급
  - DB 저장 요청

        HTTP REST or Postgres client
                 ↓↑

[Supabase PostgreSQL]
  - accounts
  - player_profiles
  - inventories
  - fish_instances
  - aquarium_states
  - world_hotspots
  - tournament_results
```

### 1.2 권한 원칙

클라이언트가 절대 직접 결정하면 안 되는 것:
- 어떤 물고기가 걸렸는지
- 희귀도/크기/가격
- 전투 승패
- 핫스팟 위치/남은 자원량
- 골드/인벤토리 증가

클라이언트가 해도 되는 것:
- 입력 수집
- 로컬 캐릭터 이동 예측
- 애니메이션/이펙트
- UI 표시
- 서버 응답 전 임시 연출

---

## 2. 신규 디렉터리 구조

기존 클라 프로젝트 안에 서버 코드를 같이 두되, entry scene을 분리한다.

```text
godot_fishing_aquarium/
├── scenes/
│   ├── Main.tscn                       # 기존 클라이언트
│   └── server/
│       └── DedicatedServer.tscn        # 신규 서버 entry
├── scripts/
│   ├── Main.gd                         # 기존 클라이언트, 점진 수정
│   ├── net/
│   │   ├── NetworkConfig.gd            # 포트/틱레이트/프로토콜 상수
│   │   ├── NetworkClient.gd            # ENet 클라이언트 접속/송수신
│   │   ├── NetworkServer.gd            # ENet 서버 시작/peer 관리
│   │   ├── NetProtocol.gd              # RPC payload key 상수
│   │   └── SnapshotInterpolator.gd     # 원격 플레이어 보간
│   ├── server/
│   │   ├── DedicatedServer.gd          # 서버 root
│   │   ├── ServerWorld.gd              # 월드 tick/region 관리
│   │   ├── ServerPlayer.gd             # 서버상 플레이어 상태
│   │   ├── ServerFishingSession.gd     # 낚시 세션/전투 상태
│   │   ├── HotspotManager.gd           # 핵심 핫스팟 루프
│   │   ├── AccountService.gd           # Steam/Supabase 인증 어댑터
│   │   └── PersistenceService.gd       # DB 저장/로드
│   ├── shared/
│   │   ├── GameState.gd                # 클라/서버 공용 상태 DTO
│   │   ├── PlayerState.gd              # 위치/방향/상태 DTO
│   │   ├── HotspotState.gd             # 핫스팟 DTO
│   │   └── FishingProtocol.gd          # 낚시 RPC payload 생성/검증
│   └── world/
│       └── RegionMap.gd                # 기존 재사용
```

---

## 3. Phase 1 — 서버 뼈대와 접속 확인

목표:
- headless Godot 서버가 뜬다.
- 클라이언트 2개가 접속한다.
- 서버가 peer id를 관리한다.
- 아직 게임플레이는 없음.

### Task 1.1: 네트워크 상수 추가

Create: `scripts/net/NetworkConfig.gd`

```gdscript
class_name NetworkConfig
extends RefCounted

const DEFAULT_HOST := "127.0.0.1"
const DEFAULT_PORT := 24515
const MAX_CLIENTS := 200
const SERVER_TICK_RATE := 20.0
const SNAPSHOT_RATE := 10.0
const PROTOCOL_VERSION := 1
```

### Task 1.2: 서버 entry scene 추가

Create: `scenes/server/DedicatedServer.tscn`

```text
[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://scripts/server/DedicatedServer.gd" id="1"]

[node name="DedicatedServer" type="Node"]
script = ExtResource("1")
```

### Task 1.3: 서버 root 구현

Create: `scripts/server/DedicatedServer.gd`

```gdscript
extends Node

const NetworkConfigScript := preload("res://scripts/net/NetworkConfig.gd")
const NetworkServerScript := preload("res://scripts/net/NetworkServer.gd")
const ServerWorldScript := preload("res://scripts/server/ServerWorld.gd")

var network: NetworkServer
var world: ServerWorld

func _ready() -> void:
	print("[SERVER] boot")
	world = ServerWorldScript.new()
	add_child(world)

	network = NetworkServerScript.new()
	add_child(network)
	network.peer_joined.connect(_on_peer_joined)
	network.peer_left.connect(_on_peer_left)
	network.start_server(NetworkConfigScript.DEFAULT_PORT, NetworkConfigScript.MAX_CLIENTS)

func _on_peer_joined(peer_id: int) -> void:
	world.spawn_player(peer_id)

func _on_peer_left(peer_id: int) -> void:
	world.despawn_player(peer_id)
```

### Task 1.4: NetworkServer 구현

Create: `scripts/net/NetworkServer.gd`

```gdscript
class_name NetworkServer
extends Node

signal peer_joined(peer_id: int)
signal peer_left(peer_id: int)

func start_server(port: int, max_clients: int) -> bool:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, max_clients)
	if err != OK:
		push_error("[SERVER] create_server failed: %s" % err)
		return false
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	print("[SERVER] listening on %s max=%s" % [port, max_clients])
	return true

func _on_peer_connected(peer_id: int) -> void:
	print("[SERVER] peer joined: %s" % peer_id)
	peer_joined.emit(peer_id)

func _on_peer_disconnected(peer_id: int) -> void:
	print("[SERVER] peer left: %s" % peer_id)
	peer_left.emit(peer_id)
```

### Task 1.5: 클라이언트 접속 모듈

Create: `scripts/net/NetworkClient.gd`

```gdscript
class_name NetworkClient
extends Node

signal connected_to_server()
signal connection_failed()
signal disconnected_from_server()

func connect_to_server(host: String, port: int) -> bool:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(host, port)
	if err != OK:
		push_error("[CLIENT] create_client failed: %s" % err)
		return false
	multiplayer.multiplayer_peer = peer
	multiplayer.connected_to_server.connect(func(): connected_to_server.emit())
	multiplayer.connection_failed.connect(func(): connection_failed.emit())
	multiplayer.server_disconnected.connect(func(): disconnected_from_server.emit())
	return true
```

### 검증 명령

서버 실행:

```bash
rtk powershell.exe -NoProfile -ExecutionPolicy Bypass -Command '& "C:\Users\심보승\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.6.2-stable_win64_console.exe" --headless --path "C:\Users\심보승\Desktop\Projects\fishing game\godot_fishing_aquarium" "res://scenes/server/DedicatedServer.tscn"'
```

예상:

```text
[SERVER] boot
[SERVER] listening on 24515 max=200
```

---

## 4. Phase 2 — GameState / PlayerState 분리

목표:
- `Main.gd`의 네트워크 동기화 대상 상태를 DTO로 분리한다.
- 서버와 클라이언트가 같은 payload shape을 쓴다.

### Task 2.1: PlayerState 추가

Create: `scripts/shared/PlayerState.gd`

```gdscript
class_name PlayerState
extends RefCounted

static func make(peer_id: int, account_id: String = "") -> Dictionary:
	return {
		"peer_id": peer_id,
		"account_id": account_id,
		"region_key": "base",
		"pos": Vector2(260, 420),
		"move_dir": Vector2.DOWN,
		"is_moving": false,
		"phase": "idle",
		"display_name": "Guest%s" % peer_id,
		"updated_at_ms": Time.get_ticks_msec(),
	}

static func to_wire(state: Dictionary) -> Dictionary:
	return {
		"peer_id": int(state.get("peer_id", 0)),
		"account_id": String(state.get("account_id", "")),
		"region_key": String(state.get("region_key", "base")),
		"pos": _vec2_to_arr(state.get("pos", Vector2.ZERO)),
		"move_dir": _vec2_to_arr(state.get("move_dir", Vector2.DOWN)),
		"is_moving": bool(state.get("is_moving", false)),
		"phase": String(state.get("phase", "idle")),
		"display_name": String(state.get("display_name", "")),
		"updated_at_ms": int(state.get("updated_at_ms", 0)),
	}

static func from_wire(data: Dictionary) -> Dictionary:
	return {
		"peer_id": int(data.get("peer_id", 0)),
		"account_id": String(data.get("account_id", "")),
		"region_key": String(data.get("region_key", "base")),
		"pos": _arr_to_vec2(data.get("pos", [0, 0])),
		"move_dir": _arr_to_vec2(data.get("move_dir", [0, 1])),
		"is_moving": bool(data.get("is_moving", false)),
		"phase": String(data.get("phase", "idle")),
		"display_name": String(data.get("display_name", "")),
		"updated_at_ms": int(data.get("updated_at_ms", 0)),
	}

static func _vec2_to_arr(v: Variant) -> Array:
	if v is Vector2:
		return [v.x, v.y]
	return [0.0, 0.0]

static func _arr_to_vec2(v: Variant) -> Vector2:
	if v is Array and v.size() >= 2:
		return Vector2(float(v[0]), float(v[1]))
	return Vector2.ZERO
```

### Task 2.2: ServerWorld 추가

Create: `scripts/server/ServerWorld.gd`

```gdscript
class_name ServerWorld
extends Node

const PlayerStateScript := preload("res://scripts/shared/PlayerState.gd")
const NetworkConfigScript := preload("res://scripts/net/NetworkConfig.gd")

var players: Dictionary = {} # peer_id -> PlayerState Dictionary
var tick_accum := 0.0

func _process(delta: float) -> void:
	tick_accum += delta
	var step := 1.0 / NetworkConfigScript.SERVER_TICK_RATE
	while tick_accum >= step:
		tick_accum -= step
		_server_tick(step)

func spawn_player(peer_id: int) -> void:
	players[peer_id] = PlayerStateScript.make(peer_id)
	print("[WORLD] spawn player %s" % peer_id)

func despawn_player(peer_id: int) -> void:
	players.erase(peer_id)
	print("[WORLD] despawn player %s" % peer_id)

func _server_tick(delta: float) -> void:
	# Phase 3에서 입력 처리, Phase 4에서 hotspot tick 추가
	pass
```

### Task 2.3: Main.gd에서 로컬 상태 추출 함수 추가

Modify: `scripts/Main.gd`

추가 함수:

```gdscript
func _build_local_player_state() -> Dictionary:
	return {
		"peer_id": multiplayer.get_unique_id(),
		"region_key": current_map_key,
		"pos": player_pos,
		"move_dir": player_move_dir,
		"is_moving": player_is_moving,
		"phase": _phase_to_network_string(),
		"updated_at_ms": Time.get_ticks_msec(),
	}

func _phase_to_network_string() -> String:
	match phase:
		FishingPhase.NONE:
			return "idle"
		FishingPhase.AIMING:
			return "aiming"
		FishingPhase.BITE:
			return "bite"
		FishingPhase.FIGHT:
			return "fight"
		FishingPhase.RESULT:
			return "result"
		_:
			return "unknown"
```

---

## 5. Phase 3 — 플레이어 위치/상태 동기화

목표:
- 2명 접속 시 서로 보인다.
- 서버가 위치 권한을 가진다.
- 클라이언트는 입력만 보낸다.

### 권장 방식

처음부터 완전한 rollback/prediction은 하지 않는다. 50~200명 목표면 아래로 충분하다.

- 클라 → 서버: 20Hz input command
- 서버 → 클라: 10Hz snapshot
- 클라: 자기 캐릭터는 즉시 움직이고, 서버 snapshot으로 부드럽게 보정
- 타 플레이어는 보간 렌더링

### Task 3.1: 입력 payload 정의

Create: `scripts/shared/GameState.gd`

```gdscript
class_name GameState
extends RefCounted

static func make_input_command(move_dir: Vector2, action: String = "") -> Dictionary:
	return {
		"move_dir": [move_dir.x, move_dir.y],
		"action": action,
		"client_time_ms": Time.get_ticks_msec(),
	}
```

### Task 3.2: 서버 RPC 수신

Modify: `scripts/server/ServerWorld.gd`

```gdscript
@rpc("any_peer", "unreliable")
func submit_input(command: Dictionary) -> void:
	var peer_id := multiplayer.get_remote_sender_id()
	if not players.has(peer_id):
		return
	_apply_input(peer_id, command)

func _apply_input(peer_id: int, command: Dictionary) -> void:
	var state: Dictionary = players[peer_id]
	var raw_dir: Array = command.get("move_dir", [0, 0])
	var dir := Vector2(float(raw_dir[0]), float(raw_dir[1]))
	if dir.length() > 1.0:
		dir = dir.normalized()

	var speed := 150.0
	var next_pos: Vector2 = state.get("pos", Vector2.ZERO) + dir * speed * (1.0 / NetworkConfigScript.SERVER_TICK_RATE)
	# Phase 3에서는 base만, Phase 4부터 RegionMap.is_walkable 사용
	state["pos"] = next_pos
	state["move_dir"] = dir if dir.length() > 0.001 else state.get("move_dir", Vector2.DOWN)
	state["is_moving"] = dir.length() > 0.001
	state["updated_at_ms"] = Time.get_ticks_msec()
	players[peer_id] = state
```

### Task 3.3: 서버 snapshot broadcast

Modify: `scripts/server/ServerWorld.gd`

```gdscript
var snapshot_accum := 0.0

func _server_tick(delta: float) -> void:
	snapshot_accum += delta
	if snapshot_accum >= 1.0 / NetworkConfigScript.SNAPSHOT_RATE:
		snapshot_accum = 0.0
		_broadcast_snapshot()

func _broadcast_snapshot() -> void:
	var packed := {}
	for peer_id in players.keys():
		packed[String(peer_id)] = PlayerStateScript.to_wire(players[peer_id])
	rpc("receive_world_snapshot", packed)

@rpc("authority", "unreliable")
func receive_world_snapshot(_snapshot: Dictionary) -> void:
	# 서버 파일에 stub만 둔다. 클라 Main.gd 또는 NetworkClient에서 동일 RPC명 구현.
	pass
```

### Task 3.4: 클라이언트 원격 플레이어 렌더러

Create: `scripts/net/SnapshotInterpolator.gd`

```gdscript
class_name SnapshotInterpolator
extends RefCounted

var remote_players: Dictionary = {} # peer_id -> {from, to, t}

func apply_snapshot(snapshot: Dictionary) -> void:
	for key in snapshot.keys():
		var state := PlayerState.from_wire(snapshot[key])
		var peer_id := int(state.get("peer_id", 0))
		if peer_id == multiplayer.get_unique_id():
			continue
		var current := remote_players.get(peer_id, {})
		remote_players[peer_id] = {
			"from": current.get("to", state.get("pos", Vector2.ZERO)),
			"to": state.get("pos", Vector2.ZERO),
			"state": state,
			"t": 0.0,
		}

func update(delta: float) -> void:
	for peer_id in remote_players.keys():
		remote_players[peer_id]["t"] = min(1.0, float(remote_players[peer_id].get("t", 0.0)) + delta * 10.0)

func get_render_pos(peer_id: int) -> Vector2:
	var item: Dictionary = remote_players.get(peer_id, {})
	return Vector2(item.get("from", Vector2.ZERO)).lerp(Vector2(item.get("to", Vector2.ZERO)), float(item.get("t", 1.0)))
```

---

## 6. Phase 4 — HotspotManager: 게임의 핵심 루프

목표:
- 서버가 각 지역의 물 타일을 기준으로 숨겨진 핫스팟을 생성한다.
- 핫스팟은 처음엔 클라에 정확히 공개하지 않는다.
- 플레이어가 근처에서 낚시하거나 탐색하면 발견된다.
- 발견된 핫스팟은 주변 플레이어에게 소문/지도 핑으로 퍼진다.
- 많이 잡히면 자원이 소진되고 사라진다.

### 6.1 핫스팟 상태 모델

Create: `scripts/shared/HotspotState.gd`

```gdscript
class_name HotspotState
extends RefCounted

static func make(region_key: String, pos: Vector2, habitat: String, strength: float, lifetime_sec: float) -> Dictionary:
	return {
		"id": "%s_%d" % [region_key, Time.get_ticks_msec() + randi()],
		"region_key": region_key,
		"pos": pos,
		"habitat": habitat,
		"strength": strength,        # 0.0~1.0, 입질/희귀도 보정
		"stock": int(40 + strength * 80),
		"discovered": false,
		"discovered_by": [],
		"created_at_ms": Time.get_ticks_msec(),
		"expires_at_ms": Time.get_ticks_msec() + int(lifetime_sec * 1000.0),
		"radius_px": 96.0 + strength * 64.0,
	}

static func to_public_wire(h: Dictionary, reveal_exact: bool) -> Dictionary:
	var pos: Vector2 = h.get("pos", Vector2.ZERO)
	var public_pos := pos
	if not reveal_exact:
		public_pos += Vector2(randf_range(-180, 180), randf_range(-180, 180))
	return {
		"id": String(h.get("id", "")),
		"region_key": String(h.get("region_key", "base")),
		"hint_pos": [public_pos.x, public_pos.y],
		"habitat": String(h.get("habitat", "")),
		"strength_label": _strength_label(float(h.get("strength", 0.0))),
		"discovered": bool(h.get("discovered", false)),
		"radius_hint_px": 180.0 if reveal_exact else 320.0,
	}

static func _strength_label(v: float) -> String:
	if v >= 0.8:
		return "폭발적"
	if v >= 0.55:
		return "강함"
	if v >= 0.3:
		return "보통"
	return "약함"
```

### 6.2 HotspotManager 구현

Create: `scripts/server/HotspotManager.gd`

```gdscript
class_name HotspotManager
extends Node

const HotspotStateScript := preload("res://scripts/shared/HotspotState.gd")

signal hotspot_discovered(hotspot: Dictionary, discoverer_peer_id: int)
signal hotspot_depleted(hotspot_id: String)

var region_maps: Dictionary = {} # region_key -> RegionMap
var hotspots: Dictionary = {}    # hotspot_id -> Dictionary
var spawn_accum := 0.0

func setup(regions: Dictionary) -> void:
	region_maps = regions

func tick(delta: float) -> void:
	spawn_accum += delta
	if spawn_accum >= 30.0:
		spawn_accum = 0.0
		_maintain_hotspots()
	_expire_old_hotspots()

func _maintain_hotspots() -> void:
	for region_key in region_maps.keys():
		var active_count := _count_region_hotspots(region_key)
		if active_count < 3:
			_spawn_hotspot(region_key)

func _spawn_hotspot(region_key: String) -> void:
	var region: RegionMap = region_maps.get(region_key)
	if region == null or region.detector == null or region.detector.water_cells.is_empty():
		return
	var water_cell: Dictionary = region.detector.water_cells.pick_random()
	var pos: Vector2 = water_cell.get("world_pos", Vector2.ZERO)
	var habitat := ""
	if not region.detector.region_habitats.is_empty():
		habitat = String(region.detector.region_habitats.pick_random())
	var strength := randf_range(0.35, 1.0)
	var hotspot := HotspotStateScript.make(region_key, pos, habitat, strength, randf_range(240.0, 720.0))
	hotspots[String(hotspot["id"])] = hotspot
	print("[HOTSPOT] spawned %s %s" % [region_key, pos])

func evaluate_cast(peer_id: int, region_key: String, cast_pos: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var best_score := 0.0
	for hotspot in hotspots.values():
		if String(hotspot.get("region_key", "")) != region_key:
			continue
		var dist := cast_pos.distance_to(hotspot.get("pos", Vector2.ZERO))
		var radius := float(hotspot.get("radius_px", 96.0))
		if dist <= radius:
			var score := 1.0 - dist / radius
			if score > best_score:
				best_score = score
				best = hotspot
	if best.is_empty():
		return {"has_hotspot": false, "bite_bonus": 0.0, "rarity_bonus": 0.0}
	_discover_if_needed(best, peer_id)
	return {
		"has_hotspot": true,
		"hotspot_id": String(best.get("id", "")),
		"bite_bonus": 0.25 + float(best.get("strength", 0.5)) * 0.45,
		"rarity_bonus": 0.10 + float(best.get("strength", 0.5)) * 0.25,
		"stock_multiplier": clampf(float(best.get("stock", 1)) / 80.0, 0.25, 1.25),
	}

func consume_stock(hotspot_id: String, amount: int = 1) -> void:
	if not hotspots.has(hotspot_id):
		return
	var h: Dictionary = hotspots[hotspot_id]
	h["stock"] = int(h.get("stock", 0)) - amount
	if int(h["stock"]) <= 0:
		hotspots.erase(hotspot_id)
		hotspot_depleted.emit(hotspot_id)
	else:
		hotspots[hotspot_id] = h

func _discover_if_needed(hotspot: Dictionary, peer_id: int) -> void:
	if bool(hotspot.get("discovered", false)):
		return
	hotspot["discovered"] = true
	hotspot["discovered_by"] = [peer_id]
	hotspots[String(hotspot["id"])] = hotspot
	hotspot_discovered.emit(hotspot, peer_id)

func _count_region_hotspots(region_key: String) -> int:
	var count := 0
	for hotspot in hotspots.values():
		if String(hotspot.get("region_key", "")) == region_key:
			count += 1
	return count

func _expire_old_hotspots() -> void:
	var now := Time.get_ticks_msec()
	for id in hotspots.keys():
		if now > int(hotspots[id].get("expires_at_ms", 0)):
			hotspots.erase(id)
```

### 6.3 서버 월드에 RegionMap 로드

Modify: `scripts/server/ServerWorld.gd`

서버는 렌더러가 필요 없으므로, 장기적으로 `RegionDataLoader`를 분리하는 것이 좋다. 단기 MVP는 기존 `RegionMap`을 headless에서 로드하되, renderer 의존을 제거해야 한다.

권장 선행 리팩토링:

Create: `scripts/world/RegionDataLoader.gd`

```gdscript
class_name RegionDataLoader
extends RefCounted

static func load_json_map(map_path: String) -> Dictionary:
	var file := FileAccess.open(map_path, FileAccess.READ)
	if file == null:
		push_error("RegionDataLoader: cannot open %s" % map_path)
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed is Dictionary:
		return parsed
	return {}
```

그 다음 `RegionMap.setup_from_entry()`는 렌더러가 없어도 `map_data`와 `FishingDetector`를 만들 수 있게 바꾼다.

Modify: `scripts/world/RegionMap.gd`

```gdscript
func setup_server_from_entry(entry: Dictionary) -> bool:
	if entry.is_empty():
		return false
	region_key = String(entry.get("key", region_key))
	map_path = String(entry.get("map_path", map_path))
	map_data = RegionDataLoader.load_json_map(map_path)
	if map_data.is_empty():
		return false
	_resolve_tile_size()
	detector = FishingDetector.new()
	detector.setup(map_data)
	ready_for_play.emit(region_key)
	return detector.is_ready()
```

주의:
- `map_path`가 `res://...`인 경우 `FileAccess.open()` 가능
- 서버 headless에서도 `Node2D`는 사용 가능하지만 렌더러 setup은 피한다.

---

## 7. Phase 5 — 낚시 전투 RPC: 서버 authoritative

목표:
- 클라가 F/Space/rod aim/depth 입력만 보낸다.
- 서버가 FishSpawner와 FightModel로 전투를 판정한다.
- 보상 지급은 서버만 한다.

### 7.1 낚시 세션 상태

Create: `scripts/server/ServerFishingSession.gd`

```gdscript
class_name ServerFishingSession
extends RefCounted

static func make(peer_id: int, spot: Dictionary, fish: Dictionary, data: Dictionary) -> Dictionary:
	return {
		"peer_id": peer_id,
		"spot": spot,
		"fish": fish,
		"data": data,
		"state": {
			"fish": fish,
			"tension": 42.0,
			"distance": 120.0,
			"stamina": 100.0,
			"slack": 0.0,
			"bait_depth": float(data.get("bait_depth", 0.5)),
			"bottom_depth": float(data.get("bottom_depth", 2.0)),
			"rod_aim": 0.0,
			"rod_pitch": 0.0,
		},
		"created_at_ms": Time.get_ticks_msec(),
		"hotspot_id": String(data.get("hotspot_id", "")),
	}
```

### 7.2 서버 낚시 시작 RPC

Modify: `scripts/server/ServerWorld.gd`

```gdscript
const FishSpawnerScript := preload("res://scripts/fishing/FishSpawner.gd")
const FightModelScript := preload("res://scripts/fishing/FightModel.gd")
const ServerFishingSessionScript := preload("res://scripts/server/ServerFishingSession.gd")

var fish_spawner := FishSpawnerScript.new()
var fight_model := FightModelScript.new()
var fishing_sessions: Dictionary = {} # peer_id -> session Dictionary
var hotspot_manager: HotspotManager
var fish_catalog: Array = [] # DataDB에서 로드

@rpc("any_peer", "reliable")
func request_cast(payload: Dictionary) -> void:
	var peer_id := multiplayer.get_remote_sender_id()
	if not players.has(peer_id):
		return
	var player: Dictionary = players[peer_id]
	var region_key := String(player.get("region_key", "base"))
	var cast_pos := _array_to_vec2(payload.get("cast_pos", [0, 0]))
	var spot := _build_server_fishing_context(region_key, cast_pos)
	if spot.is_empty():
		rpc_id(peer_id, "cast_rejected", {"reason": "not_fishable"})
		return

	var hotspot_eval := hotspot_manager.evaluate_cast(peer_id, region_key, cast_pos)
	var bait_key := String(payload.get("bait_key", "worm"))
	var bait_depth := float(payload.get("bait_depth", 0.5))
	var bottom_depth := float(spot.get("depth_m", 2.0))
	var fish := fish_spawner.roll(spot, bait_key, bait_depth, bottom_depth, float(payload.get("cast_distance", 40.0)), fish_catalog, int(payload.get("hook_setup", 0)), int(player.get("rod_tier", 1)))
	if fish.is_empty():
		rpc_id(peer_id, "cast_rejected", {"reason": "no_fish"})
		return

	var data := {
		"bait_key": bait_key,
		"bait_depth": bait_depth,
		"bottom_depth": bottom_depth,
		"rod_tier": int(player.get("rod_tier", 1)),
		"hotspot_id": String(hotspot_eval.get("hotspot_id", "")),
	}
	fishing_sessions[peer_id] = ServerFishingSessionScript.make(peer_id, spot, fish, data)
	rpc_id(peer_id, "cast_accepted", {"session_started": true, "fish_hint": _fish_hint(fish), "spot": spot})

func _build_server_fishing_context(region_key: String, cast_pos: Vector2) -> Dictionary:
	var region: RegionMap = region_maps.get(region_key)
	if region == null or not region.is_ready():
		return {}
	# cast_pos 기준 가장 가까운 water cell을 context로 구성한다.
	return region.detector.get_fishing_context(cast_pos, Vector2.DOWN, region_key, "day")
```

### 7.3 전투 입력 RPC

Modify: `scripts/server/ServerWorld.gd`

```gdscript
@rpc("any_peer", "unreliable")
func submit_fight_input(input: Dictionary) -> void:
	var peer_id := multiplayer.get_remote_sender_id()
	if not fishing_sessions.has(peer_id):
		return
	var session: Dictionary = fishing_sessions[peer_id]
	session["last_input"] = input
	fishing_sessions[peer_id] = session

func _update_fishing_sessions(delta: float) -> void:
	for peer_id in fishing_sessions.keys():
		var session: Dictionary = fishing_sessions[peer_id]
		var input: Dictionary = session.get("last_input", {})
		var state: Dictionary = session.get("state", {})
		var data: Dictionary = session.get("data", {})
		var next := fight_model.update_fight_state(state, input, data, delta)
		session["state"] = next
		fishing_sessions[peer_id] = session
		rpc_id(peer_id, "receive_fight_state", _fight_state_wire(next))
		var result := String(next.get("result", ""))
		if result != "":
			_finish_fishing_session(peer_id, result)

func _finish_fishing_session(peer_id: int, result: String) -> void:
	var session: Dictionary = fishing_sessions.get(peer_id, {})
	fishing_sessions.erase(peer_id)
	if result == "caught":
		var fish: Dictionary = session.get("fish", {})
		var data: Dictionary = session.get("data", {})
		var hotspot_id := String(data.get("hotspot_id", ""))
		if hotspot_id != "":
			hotspot_manager.consume_stock(hotspot_id, 1)
		_grant_fish(peer_id, fish)
		rpc_id(peer_id, "fishing_result", {"result": "caught", "fish": fish})
	else:
		rpc_id(peer_id, "fishing_result", {"result": result})
```

중요:
- 클라 `update_fight(delta)`는 온라인 모드에서 직접 판정하지 않고 서버 상태 표시만 해야 한다.
- 싱글플레이 모드에서는 기존 `update_fight(delta)` 유지.

---

## 8. Phase 6 — SaveManager를 DB 저장으로 확장

목표:
- 기존 JSON 저장은 싱글플레이/오프라인 fallback으로 유지한다.
- 온라인 모드는 Supabase PostgreSQL에 저장한다.
- Steam 출시 우선이면 Steamworks 인증을 계정 키로 사용한다.

### 8.1 DB 테이블 초안

```sql
create table public.accounts (
  id uuid primary key default gen_random_uuid(),
  steam_id text unique,
  display_name text not null default 'angler',
  created_at timestamptz not null default now(),
  last_login_at timestamptz
);

create table public.player_profiles (
  account_id uuid primary key references public.accounts(id) on delete cascade,
  gold integer not null default 80,
  selected_bait text not null default 'worm',
  rod_tier integer not null default 1,
  current_region_key text not null default 'base',
  last_pos jsonb not null default '[260,420]'::jsonb,
  updated_at timestamptz not null default now()
);

create table public.player_bait (
  account_id uuid references public.accounts(id) on delete cascade,
  bait_key text not null,
  amount integer not null default 0,
  primary key (account_id, bait_key)
);

create table public.fish_instances (
  id uuid primary key default gen_random_uuid(),
  account_id uuid references public.accounts(id) on delete cascade,
  species_id text not null,
  fish_data jsonb not null,
  caught_at timestamptz not null default now(),
  source_region_key text,
  source_hotspot_id text
);

create table public.world_hotspots (
  id text primary key,
  region_key text not null,
  pos jsonb not null,
  habitat text,
  strength real not null,
  stock integer not null,
  discovered boolean not null default false,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null
);
```

### 8.2 PersistenceService

Create: `scripts/server/PersistenceService.gd`

```gdscript
class_name PersistenceService
extends Node

# MVP에서는 HTTPRequest로 Supabase REST 호출.
# 운영 단계에서는 서버 사이드 환경변수의 service_role key 사용.

var supabase_url := ""
var service_role_key := ""

func setup(url: String, key: String) -> void:
	supabase_url = url
	service_role_key = key

func save_player_profile(account_id: String, state: Dictionary) -> void:
	# TODO: HTTP PATCH /rest/v1/player_profiles?account_id=eq.xxx
	pass

func grant_fish(account_id: String, fish: Dictionary) -> void:
	# TODO: HTTP POST /rest/v1/fish_instances
	pass
```

주의:
- service_role key는 클라이언트에 절대 넣지 않는다.
- 클라이언트는 Supabase anon key도 최소화하고, 가능하면 인증 토큰만 서버로 전달한다.
- 서버가 DB 쓰기 권한을 독점한다.

### 8.3 Steamworks 인증 흐름

MVP:
1. 클라이언트가 Steam ID / session ticket 획득
2. 서버에 `request_login(ticket)` RPC
3. 서버가 Steam Web API로 ticket 검증
4. 서버가 Supabase `accounts.steam_id` 조회/생성
5. 서버가 `account_id`를 peer에 연결

서버 상태:

```gdscript
var peer_accounts: Dictionary = {} # peer_id -> account_id
```

---

## 9. Phase 7 — 소셜/이벤트/라이브 운영

### 9.1 채팅

MVP 채팅:
- 지역 채팅만
- 서버 검열/쿨다운
- peer_id → display_name 매핑

RPC:

```gdscript
@rpc("any_peer", "reliable")
func send_chat(text: String) -> void:
	var peer_id := multiplayer.get_remote_sender_id()
	if text.length() > 120:
		return
	rpc("receive_chat", {
		"peer_id": peer_id,
		"name": players[peer_id].get("display_name", ""),
		"text": text,
		"time_ms": Time.get_ticks_msec(),
	})
```

### 9.2 핫스팟 소문 시스템

핫스팟이 발견되면 전체 공개가 아니라 “소문”으로 퍼지게 한다.

규칙:
- 발견자에게는 정확한 핫스팟 표시
- 같은 화면/근처 플레이어에게는 강한 힌트
- 같은 지역 전체에는 흐릿한 힌트
- 월드 전체에는 “북쪽 호수에 입질이 좋다더라” 수준

### 9.3 낚시 대회

서버 예약 이벤트:
- 매일 20:00 대회 시작
- 30분간 특정 지역 핫스팟 강화
- 가장 큰 물고기/희귀도/총 가치 랭킹

DB:
- `tournaments`
- `tournament_entries`

---

## 10. 인프라 계획

### MVP 서버

목표: 동시 50~200명

추천:
- VPS 1대: 2 vCPU / 4GB RAM / Ubuntu 22.04
- 월 $10~20급
- Godot headless server 1 process
- Supabase Free/Pro
- systemd로 서버 프로세스 관리

실행 예:

```bash
rtk ./FishingServer.x86_64 --headless --server --port 24515
```

systemd 예:

```ini
[Unit]
Description=Fishing Aquarium Dedicated Server
After=network.target

[Service]
WorkingDirectory=/opt/fishing-server
ExecStart=/opt/fishing-server/FishingServer.x86_64 --headless --server --port 24515
Restart=always
RestartSec=5
Environment=SUPABASE_URL=https://xxxx.supabase.co
EnvironmentFile=/etc/fishing-server/secrets.env

[Install]
WantedBy=multi-user.target
```

### 포트

- ENet UDP: 24515
- SSH: 22
- HTTP status endpoint는 있으면 좋지만 필수 아님

### 백업

- Supabase daily backup
- 서버 로그 rotate
- 핫스팟은 복구 필수 아님, 재생성 가능
- 플레이어 인벤토리/계정은 반드시 영구 저장

---

## 11. 기존 싱글플레이 유지 전략

`Main.gd`에 모드 분기를 둔다.

```gdscript
enum OnlineMode { OFFLINE, CLIENT, SERVER }
var online_mode := OnlineMode.OFFLINE
```

원칙:
- OFFLINE: 기존 로직 그대로 사용
- CLIENT: 입력 전송, 서버 snapshot 반영, 전투 결과 수신
- SERVER: `Main.gd` 사용하지 않음. `DedicatedServer.gd` entry 사용

낚시 시작 분기:

```gdscript
func start_fishing_with_cast(spot: Dictionary, target_screen: Vector2, power: float, skip_phase_timer: bool = false) -> void:
	if online_mode == OnlineMode.CLIENT:
		_request_online_cast(spot, target_screen, power)
		return
	# 기존 싱글플레이 로직 유지
```

전투 업데이트 분기:

```gdscript
func update_fight(delta: float) -> void:
	if online_mode == OnlineMode.CLIENT:
		# 서버가 보내준 fight_state를 화면에 반영만 한다.
		_update_fight_view_from_server_state(delta)
		return
	# 기존 FightModel 로컬 판정 유지
```

---

## 12. 위험과 우회책

### 위험 1: Main.gd가 아직 크다

문제:
- 온라인 분기를 직접 넣으면 다시 모놀리스화된다.

해결:
- 온라인 코드는 `scripts/net`, `scripts/server`, `scripts/shared`에 둔다.
- `Main.gd`는 브리지 함수만 둔다.

### 위험 2: RegionMap이 renderer에 묶여 있음

문제:
- 서버는 렌더링이 필요 없는데 `setup_from_entry()`가 renderer를 요구한다.

해결:
- `RegionDataLoader.gd` 추가
- `RegionMap.setup_server_from_entry()` 추가
- 장기적으로 `RegionMapData` RefCounted로 분리

### 위험 3: ENet은 모바일/웹에서 제약 가능

현재 목표가 Steam PC 우선이라 ENet OK.
모바일 확장 시:
- ENet 유지 가능하나 네트워크 환경 이슈 증가
- 필요하면 WebSocket server transport 추가 검토

### 위험 4: 치팅

치팅 가능 지점:
- 클라가 희귀 물고기 조작
- cast_pos 조작
- fight 입력 자동화

방어:
- 서버가 FishSpawner/FightModel 독점
- cast_pos는 서버 위치 기준 최대 거리 검증
- 입력 rate limit
- 비정상 perfect input 패턴 탐지

### 위험 5: 200명 한 화면 렌더링

서버는 가능해도 클라가 부담될 수 있음.

우회:
- 관심 영역(AOI)만 snapshot 전송
- 같은 지역이라도 800px 반경 플레이어만 렌더
- 먼 플레이어는 점/이름만 표시

---

## 13. 단계별 로드맵

### Milestone A — 2인 접속 MVP

목표:
- 서버 실행
- 클라 2개 접속
- 서로 위치 보임

작업:
1. `NetworkConfig.gd`
2. `NetworkServer.gd`
3. `NetworkClient.gd`
4. `DedicatedServer.tscn/gd`
5. `ServerWorld.gd`
6. `PlayerState.gd`
7. Main.gd에 접속 테스트 버튼/단축키 추가

완료 기준:
- 서버 로그에 peer 2명 join
- 두 클라 화면에 원격 플레이어 점 표시

### Milestone B — 서버 권한 이동/낚시 시작

목표:
- 서버가 위치를 판정한다.
- 서버에 cast 요청을 보낸다.
- 서버가 fish를 선택한다.

작업:
1. RegionDataLoader 추가
2. RegionMap server setup 추가
3. ServerWorld region map 로드
4. request_cast RPC
5. cast_accepted/cast_rejected UI 반영

완료 기준:
- 클라가 F를 누르면 서버 로그에 cast 기록
- 서버가 FishSpawner로 fish 결정

### Milestone C — 서버 권한 전투

목표:
- FightModel이 서버에서 돈다.
- 클라는 입력만 보낸다.
- 결과는 서버가 확정한다.

작업:
1. ServerFishingSession 추가
2. submit_fight_input RPC
3. receive_fight_state RPC
4. fishing_result RPC
5. 보상 지급 stub

완료 기준:
- 클라에서 물고기 잡기 가능
- 서버 로그에 caught/line_break/slack_lost 기록

### Milestone D — 핫스팟 핵심 루프

목표:
- 핫스팟 생성/발견/몰림/소진 루프 구현

작업:
1. HotspotState 추가
2. HotspotManager 추가
3. ServerWorld tick 연결
4. cast_pos 기반 hotspot bonus 적용
5. 발견/소진 broadcast UI
6. 지도 힌트 표시

완료 기준:
- 같은 장소에서 입질/희귀도가 높아짐
- 여러 명이 잡으면 stock 감소
- stock 0이면 핫스팟 사라짐

### Milestone E — 계정/DB 저장

목표:
- Steam/Supabase 계정 연결
- 인벤토리/골드 영구 저장

작업:
1. DB migration 작성
2. PersistenceService 추가
3. AccountService 추가
4. 로그인 RPC
5. fish_instances 저장
6. player_profiles 저장

완료 기준:
- 서버 재시작 후에도 물고기/골드 유지

### Milestone F — 소셜/운영

목표:
- 채팅/친구/대회/이벤트

작업:
1. 지역 채팅
2. 친구 목록
3. 수족관 방문
4. 서버 대회 tick
5. 랭킹 UI

완료 기준:
- 실제 “넥슨식 접속 월드” 느낌 형성

---

## 14. 추천 실행 순서

바로 구현한다면 순서는 이게 가장 안전하다.

1. 서버 뼈대부터 만든다.
2. 2인 위치 동기화만 성공시킨다.
3. RegionMap을 서버에서 렌더러 없이 로드하게 만든다.
4. 서버 cast 판정을 붙인다.
5. FightModel을 서버로 옮긴다.
6. HotspotManager를 붙인다.
7. DB/계정을 붙인다.

핵심은 DB부터 시작하지 않는 것.
먼저 “서버에 접속해서 사람 보임”을 만들어야 방향이 맞다.

---

## 15. 첫 구현 PR/커밋 범위 제안

첫 커밋은 작게:

```text
feat: add dedicated server skeleton

- Add NetworkConfig
- Add NetworkServer
- Add DedicatedServer scene/script
- Add ServerWorld peer spawn/despawn
- Add PlayerState DTO
```

두 번째 커밋:

```text
feat: add client ENet connection and remote player snapshots
```

세 번째 커밋:

```text
feat: load RegionMap data on headless server
```

네 번째 커밋:

```text
feat: add server-authoritative hotspot manager
```

---

## 16. 결론

이 프로젝트는 이미 온라인화에 유리한 분리가 일부 되어 있다.

재사용 핵심:
- `RegionMap.detector.water_cells` → 핫스팟 좌표 풀
- `FishSpawner.roll()` → 서버 물고기 결정
- `FightModel.update_fight_state()` → 서버 전투 판정
- `SaveManager` → 오프라인 fallback 및 DB 저장 payload 참고

가장 먼저 만들 것은 “계정/DB”가 아니라:

```text
Godot headless Dedicated Server + ENet 접속 + 2인 위치 동기화
```

그 다음에 핫스팟을 붙이면, 사용자가 말한 핵심 재미:

```text
포인트 찾기 → 사람 몰림 → 자원 소진 → 새 포인트 찾기
```

이 루프가 가장 빨리 검증된다.
