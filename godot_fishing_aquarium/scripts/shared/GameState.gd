class_name GameState
extends RefCounted
##
# GameState — Canonical player state facade
# 
# Defines the network-sync contract between client (Main.gd) and server (ServerWorld).
# Both sides use the same key constants and serialization format.
#
# Phase 2: Position/movement/region sync
# Phase 5+: Fishing phase, equipment, inventory sync
# Phase 9b: ServerCollision walkable check (set by DedicatedServer)
##

enum OnlineMode { OFFLINE, CLIENT, SERVER }
enum FishingPhase { NONE, AIMING, CASTING, WAITING, HOOK, FIGHT, LANDING }

# ---- Network wire keys (short = compact bandwidth) ----
const K_POS       := "p"
const K_FACING    := "f"
const K_MOVE_DIR  := "m"
const K_MOVING    := "mv"
const K_REGION    := "r"
const K_MAP       := "mp"
const K_PHASE     := "ph"
const K_GOLD      := "g"
const K_BAIT      := "b"
const K_ROD       := "rd"
const K_LINE      := "l"
const K_HOOK      := "h"
const K_DRAG      := "d"
const K_FLOAT_DEPTH := "fd"
const K_BAG_CNT   := "bc"
const K_AQ_CNT    := "ac"
const K_DISPLAY_NAME := "dn"

# ---- Client → Server: input command ----
const C_MOVE_DIR := "md"
const C_ACTIONS  := "ac"

# ---- Server tick defaults ----
const DEFAULT_POS := Vector2(260.0, 420.0)
const DEFAULT_SPEED := 150.0

# Phase 9b: Optional collision checker for server-side walkable validation
const ServerCollisionScript := preload("res://scripts/server/ServerCollision.gd")
static var collision: ServerCollisionScript = null

# ======================================================================
# NETWORK SNAPSHOT: Client ↔ Server
# ======================================================================

## Build compact network sync snapshot from Main.gd state
static func to_network(main) -> Dictionary:
	var s: Dictionary = {}
	s[K_POS] = _v2a(main.player_pos)
	s[K_FACING] = main.player_facing
	s[K_MOVE_DIR] = _v2a(main.player_move_dir)
	s[K_MOVING] = main.player_is_moving
	s[K_REGION] = main.active_region_key
	s[K_MAP] = main.current_map_key
	s[K_PHASE] = main.phase
	return s

## Parse network snapshot into a flat Dictionary that Main.gd can apply
static func from_network(data: Dictionary) -> Dictionary:
	var s: Dictionary = {}
	s["player_pos"] = _a2v(data.get(K_POS))
	s["player_facing"] = float(data.get(K_FACING, 1.0))
	s["player_move_dir"] = _a2v(data.get(K_MOVE_DIR, [0.0, 1.0]))
	s["player_is_moving"] = bool(data.get(K_MOVING, false))
	s["active_region_key"] = str(data.get(K_REGION, "base"))
	s["current_map_key"] = str(data.get(K_MAP, "base"))
	s["phase"] = int(data.get(K_PHASE, 0))
	return s

## Apply a network snapshot directly to Main.gd instance vars
static func apply_network(main, data: Dictionary) -> void:
	var parsed := from_network(data)
	for key in parsed.keys():
		if main.has(key):
			main.set(key, parsed[key])

## Build a render-friendly remote-player dict from a snapshot bundle
static func remote_player_from_snapshot(peer_id: int, data: Dictionary) -> Dictionary:
	var s := from_network(data)
	return {
		"peer_id": peer_id,
		"pos": s.get("player_pos", DEFAULT_POS),
		"facing": s.get("player_facing", 1.0),
		"move_dir": s.get("player_move_dir", Vector2.DOWN),
		"is_moving": s.get("player_is_moving", false),
		"region_key": s.get("active_region_key", "base"),
		"map_key": s.get("current_map_key", "base"),
		"phase": s.get("phase", 0),
		"display_name": str(data.get(K_DISPLAY_NAME, "Angler_%d" % peer_id)),
		"updated_at_ms": Time.get_ticks_msec(),
	}

# ======================================================================
# SERVER STATE (used by ServerWorld)
# ======================================================================

## Create default server-side player state for a newly joined peer
static func server_defaults(peer_id: int) -> Dictionary:
	return {
		"peer_id": peer_id,
		"display_name": "Angler_%d" % peer_id,
		"region_key": "base",
		"map_key": "base",
		"pos": DEFAULT_POS,
		"move_dir": Vector2.DOWN,
		"is_moving": false,
		"phase": 0,
		"facing": 1.0,
		"updated_at_ms": 0,
	}

## Apply a client-submitted input command to server-side player state.
## Returns Dictionary of changed fields (for delta sync later).
static func server_apply_input(state: Dictionary, command: Dictionary, delta: float) -> Dictionary:
	var dir := _parse_move_dir(command.get(C_MOVE_DIR))
	var speed := DEFAULT_SPEED
	var next_pos: Vector2 = state.get("pos", DEFAULT_POS) + dir * speed * delta
	
	# Phase 9b: Walkable collision check (anti-cheat)
	if collision != null and collision.is_ready():
		if not collision.is_walkable(next_pos):
			# Blocked — revert to current position, stop movement
			next_pos = state.get("pos", DEFAULT_POS)
			dir = Vector2.ZERO

	state["pos"] = next_pos
	state["move_dir"] = dir
	state["is_moving"] = dir.length() > 0.001
	state["facing"] = 1.0 if dir.x >= 0 else -1.0 if abs(dir.x) > 0.001 else state.get("facing", 1.0)
	state["updated_at_ms"] = Time.get_ticks_msec()

	# Phase 5+: process actions (cast, hook, reel, etc.) — Phase 9c: casting stub
	var actions: Array = command.get(C_ACTIONS, [])
	if actions.size() > 0:
		pass  # Stub for Phase 9c — casting RPC will go here

	return state

## Serialize server player state to wire format (for broadcast)
static func server_to_wire(state: Dictionary) -> Dictionary:
	return {
		K_POS: _v2a(state.get("pos", DEFAULT_POS)),
		K_FACING: state.get("facing", 1.0),
		K_MOVE_DIR: _v2a(state.get("move_dir", Vector2.DOWN)),
		K_MOVING: state.get("is_moving", false),
		K_REGION: String(state.get("region_key", "base")),
		K_MAP: String(state.get("map_key", "base")),
		K_PHASE: int(state.get("phase", 0)),
		K_DISPLAY_NAME: String(state.get("display_name", "")),
	}

## Deserialize wire format back to server player state
static func server_from_wire(data: Dictionary) -> Dictionary:
	return {
		"pos": _a2v(data.get(K_POS)),
		"facing": float(data.get(K_FACING, 1.0)),
		"move_dir": _a2v(data.get(K_MOVE_DIR, [0.0, 1.0])),
		"is_moving": bool(data.get(K_MOVING, false)),
		"region_key": str(data.get(K_REGION, "base")),
		"map_key": str(data.get(K_MAP, "base")),
		"phase": int(data.get(K_PHASE, 0)),
		"display_name": str(data.get(K_DISPLAY_NAME, "")),
	}

# ======================================================================
# HELPERS
# ======================================================================

static func _v2a(v: Variant) -> Array:
	if v is Vector2:
		return [v.x, v.y]
	return [0.0, 0.0]

static func _a2v(a: Variant) -> Vector2:
	if a is Array and a.size() >= 2:
		return Vector2(float(a[0]), float(a[1]))
	if a != null:
		push_warning("GameState._a2v: expected Array[2], got %s" % typeof(a))
	return Vector2.ZERO

static func _parse_move_dir(raw: Variant) -> Vector2:
	if raw is Array and raw.size() >= 2:
		var d := Vector2(float(raw[0]), float(raw[1]))
		return d.normalized() if d.length() > 1.0 else d
	return Vector2.ZERO
